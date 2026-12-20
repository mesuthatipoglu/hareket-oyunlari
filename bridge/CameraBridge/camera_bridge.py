"""CameraBridge: webcam body tracking (MediaPipe Pose) -> Kinect-style UDP packets.

Each selected camera runs in its own thread and sends packets in the same format as
KinectBridge, with an extra "src" field ("cam0", "cam1", ...). The game fuses sources.

Usage:
    camera_bridge.py --list                      # print available cameras as JSON
    camera_bridge.py --cams 0,1 [--port 7777]    # track with cameras 0 and 1
    camera_bridge.py --video file.mp4 [--record out.jsonl] [--no-send]   # offline / tests
Options:
    --hfov 70      horizontal field of view of the camera in degrees (typical laptop: 65-78)
    --width 640 --height 480
    --complexity -1   MediaPipe model: 0 lite, 1 full, -1 auto (full, lite if it cannot keep 30 fps)
    --smooth          also use MediaPipe's landmark smoothing (off: the game filters, less delay)
    --preview-port N  small JPEG previews (mirror view + detected skeleton) for the game's camera
                      view go here; default port+1, 0 = off

Latency: a separate grabber thread always keeps only the newest camera frame, so a slow PC
drops frames instead of falling behind (OpenCV/DirectShow otherwise queue frames, which
caused seconds of delay).
"""

from __future__ import annotations

import argparse
import json
import math
import socket
import sys
import threading
import time

import numpy as np

# MediaPipe Pose landmark indices.
NOSE, L_EYE, R_EYE, L_EAR, R_EAR = 0, 2, 5, 7, 8
L_SH, R_SH, L_EL, R_EL, L_WR, R_WR = 11, 12, 13, 14, 15, 16
L_PINKY, R_PINKY, L_INDEX, R_INDEX, L_THUMB, R_THUMB = 17, 18, 19, 20, 21, 22
L_HIP, R_HIP, L_KNEE, R_KNEE, L_ANK, R_ANK = 23, 24, 25, 26, 27, 28
L_HEEL, R_HEEL, L_FOOT, R_FOOT = 29, 30, 31, 32

# Kinect JointType order (see game/core/kinect/kj.gd).
KINECT_COUNT = 25

START = time.monotonic()


def ms() -> int:
    return int((time.monotonic() - START) * 1000)


def parent_alive(pid: int) -> bool:
    """True while the game process that started us is still running (stale bridges exit)."""
    if pid <= 0:
        return True
    if sys.platform == "win32":
        import ctypes

        k = ctypes.windll.kernel32
        h = k.OpenProcess(0x1000, False, pid)  # PROCESS_QUERY_LIMITED_INFORMATION
        if not h:
            return False
        code = ctypes.c_ulong()
        ok = k.GetExitCodeProcess(h, ctypes.byref(code))
        k.CloseHandle(h)
        return (not ok) or code.value == 259  # STILL_ACTIVE
    import os

    try:
        os.kill(pid, 0)
        return True
    except OSError:
        return False


def list_cameras(max_index: int = 6) -> list[dict]:
    """Returns [{"index": i, "name": str}]. Uses DirectShow names on Windows when available."""
    names: list[str] = []
    if sys.platform == "win32":
        try:
            from pygrabber.dshow_graph import FilterGraph  # type: ignore

            names = FilterGraph().get_input_devices()
        except Exception:
            names = []
    import cv2

    cams = []
    if names:
        for i, n in enumerate(names):
            cams.append({"index": i, "name": n})
        return cams
    for i in range(max_index):
        backend = cv2.CAP_DSHOW if sys.platform == "win32" else cv2.CAP_ANY
        cap = cv2.VideoCapture(i, backend)
        ok = cap.isOpened() and cap.read()[0]
        cap.release()
        if ok:
            cams.append({"index": i, "name": f"Kamera {i + 1}"})
    return cams


class Converter:
    """Converts MediaPipe results to 25 Kinect-style joints in camera space (metres).

    Kinect camera space: x grows to the sensor's left (= the player's right), y up, z away.
    Absolute position comes from the 2D image position and a distance estimated from the
    apparent body size; the body shape comes from MediaPipe's metric world landmarks.
    """

    def __init__(self, width: int, height: int, hfov_deg: float):
        self.w = width
        self.h = height
        self.f = (width * 0.5) / math.tan(math.radians(hfov_deg) * 0.5)
        self.z_smooth: float | None = None
        self.floor_y: float | None = None

    def convert(self, img_lm, world_lm):
        """img_lm: (33,4) normalized x,y,z,visibility. world_lm: (33,4) metres (hip-centred, y down)."""
        W = world_lm[:, :3].copy()
        vis = img_lm[:, 3]
        # Metric size: mean shoulder-hip distance (both sides) from world landmarks,
        # pixel size from image landmarks; distance = f * metric / pixels.
        def px(i):
            return np.array([img_lm[i, 0] * self.w, img_lm[i, 1] * self.h])

        metric = (np.linalg.norm(W[L_SH] - W[L_HIP]) + np.linalg.norm(W[R_SH] - W[R_HIP])) * 0.5
        pixels = (np.linalg.norm(px(L_SH) - px(L_HIP)) + np.linalg.norm(px(R_SH) - px(R_HIP))) * 0.5
        if pixels < 5 or metric < 0.05:
            return None
        z = self.f * metric / pixels
        # Distance changes slowly in reality; smooth it so jumps do not look like walking.
        self.z_smooth = z if self.z_smooth is None else self.z_smooth * 0.85 + z * 0.15
        z = self.z_smooth
        hip_px = (px(L_HIP) + px(R_HIP)) * 0.5
        cx, cy = self.w * 0.5, self.h * 0.5
        hip_cam = np.array([-(hip_px[0] - cx) * z / self.f, -(hip_px[1] - cy) * z / self.f, z])
        # World landmarks -> Kinect axes (mirror x, flip y; z already "away from camera").
        P = np.stack([-W[:, 0], -W[:, 1], W[:, 2]], axis=1) + hip_cam

        def mid(a, b):
            return (P[a] + P[b]) * 0.5

        def v(i):
            return float(vis[i])

        J = np.zeros((KINECT_COUNT, 3))
        S = np.zeros(KINECT_COUNT, dtype=int)
        hip_c = mid(L_HIP, R_HIP)
        sh_c = mid(L_SH, R_SH)
        ear_c = mid(L_EAR, R_EAR)
        J[0] = hip_c                                  # SpineBase
        J[1] = hip_c + (sh_c - hip_c) * 0.45          # SpineMid
        J[20] = hip_c + (sh_c - hip_c) * 0.95         # SpineShoulder
        J[2] = sh_c + (ear_c - sh_c) * 0.35           # Neck
        J[3] = ear_c + (P[NOSE] - ear_c) * 0.3 + np.array([0, 0.03, 0])  # Head
        J[4], J[5], J[6] = P[L_SH], P[L_EL], P[L_WR]
        J[8], J[9], J[10] = P[R_SH], P[R_EL], P[R_WR]
        J[7] = (P[L_WR] + P[L_INDEX] + P[L_PINKY]) / 3.0
        J[11] = (P[R_WR] + P[R_INDEX] + P[R_PINKY]) / 3.0
        J[21], J[22] = P[L_INDEX], P[L_THUMB]
        J[23], J[24] = P[R_INDEX], P[R_THUMB]
        J[12], J[13], J[14], J[15] = P[L_HIP], P[L_KNEE], P[L_ANK], P[L_FOOT]
        J[16], J[17], J[18], J[19] = P[R_HIP], P[R_KNEE], P[R_ANK], P[R_FOOT]
        src = {0: (L_HIP, R_HIP), 1: (L_HIP, R_SH), 20: (L_SH, R_SH), 2: (L_SH, R_SH), 3: (NOSE, NOSE),
               4: (L_SH,), 5: (L_EL,), 6: (L_WR,), 7: (L_WR,), 8: (R_SH,), 9: (R_EL,), 10: (R_WR,),
               11: (R_WR,), 21: (L_INDEX,), 22: (L_THUMB,), 23: (R_INDEX,), 24: (R_THUMB,),
               12: (L_HIP,), 13: (L_KNEE,), 14: (L_ANK,), 15: (L_FOOT,),
               16: (R_HIP,), 17: (R_KNEE,), 18: (R_ANK,), 19: (R_FOOT,)}
        for k, ids in src.items():
            m = min(v(i) for i in ids)
            S[k] = 2 if m > 0.65 else (1 if m > 0.3 else 0)
        # Floor estimate: lowest tracked foot while standing, adapting slowly.
        if S[15] and S[19]:
            fy = min(J[15][1], J[19][1])
            if self.floor_y is None:
                self.floor_y = fy
            else:
                self.floor_y = self.floor_y + (fy - self.floor_y) * (0.2 if fy < self.floor_y else 0.01)
        return J, S

    def floor_plane(self):
        if self.floor_y is None:
            return [0, 0, 0, 0]
        # Level camera assumed: y_world = y_cam - floor_y  ->  plane (0,1,0,-floor_y).
        return [0.0, 1.0, 0.0, -self.floor_y + 0.02]


def packet(src: str, conv: Converter, joints, states, hand_states=(2, 2)) -> str:
    fl = conv.floor_plane()
    bodies = ""
    if joints is not None:
        flat = ",".join(f"{p[0]:.4f},{p[1]:.4f},{p[2]:.4f},{int(s)}" for p, s in zip(joints, states))
        bodies = f'{{"id":"{src}-1","hl":{hand_states[0]},"hr":{hand_states[1]},"j":[{flat}]}}'
    return (f'{{"v":1,"src":"{src}","t":{ms()},"s":1,'
            f'"fl":[{fl[0]:.4f},{fl[1]:.4f},{fl[2]:.4f},{fl[3]:.4f}],"b":[{bodies}]}}')


class LatestFrame(threading.Thread):
    """Reads the camera as fast as it delivers and keeps only the newest frame.

    Without this, cap.read() returns frames from the driver's queue: when pose estimation is
    slower than the camera (common on laptops), the queue fills up and every frame is seconds old.
    """

    def __init__(self, cap):
        super().__init__(daemon=True)
        self.cap = cap
        self.cond = threading.Condition()
        self.frame = None
        self.stamp = 0.0
        self.seq = 0
        self.running = True
        self.failed = 0

    def run(self):
        while self.running:
            ok, frame = self.cap.read()
            if not ok:
                self.failed += 1
                time.sleep(0.02)
                continue
            self.failed = 0
            with self.cond:
                self.frame = frame
                self.stamp = time.monotonic()
                self.seq += 1
                self.cond.notify_all()

    def latest(self, last_seq: int, timeout: float = 0.5):
        """Waits for a frame newer than last_seq. Returns (seq, frame, capture_time) or (last_seq, None, 0)."""
        with self.cond:
            if self.seq == last_seq:
                self.cond.wait(timeout)
            if self.seq == last_seq or self.frame is None:
                return last_seq, None, 0.0
            return self.seq, self.frame, self.stamp


PREVIEW_W, PREVIEW_H = 320, 240
PREVIEW_INTERVAL = 0.1


def preview_packet(src: str, frame, landmarks) -> bytes | None:
    """Small mirrored JPEG of what the camera sees, with the detected skeleton drawn on it."""
    import cv2

    small = cv2.resize(frame, (PREVIEW_W, PREVIEW_H), interpolation=cv2.INTER_AREA)
    if landmarks is not None:
        import mediapipe as mp

        pts = [(int(l[0] * PREVIEW_W), int(l[1] * PREVIEW_H), l[3]) for l in landmarks]
        for a, b in mp.solutions.pose.POSE_CONNECTIONS:
            if a > 10 and b > 10 and pts[a][2] > 0.3 and pts[b][2] > 0.3:
                cv2.line(small, pts[a][:2], pts[b][:2], (30, 20, 20), 6, cv2.LINE_AA)
                cv2.line(small, pts[a][:2], pts[b][:2], (60, 200, 255), 3, cv2.LINE_AA)
        for i in (NOSE, L_WR, R_WR):
            if pts[i][2] > 0.3:
                cv2.circle(small, pts[i][:2], 7, (60, 220, 60), -1, cv2.LINE_AA)
    small = cv2.flip(small, 1)  # mirror view, like the game
    ok, jpg = cv2.imencode(".jpg", small, [int(cv2.IMWRITE_JPEG_QUALITY), 60])
    if not ok:
        return None
    name = src.encode("ascii")
    return b"HOPV" + bytes([len(name)]) + name + b"J" + jpg.tobytes()


class Tracker(threading.Thread):
    def __init__(self, src: str, capture, args, sock, recorder=None, realtime=True):
        super().__init__(daemon=True)
        self.src = src
        self.cap = capture
        self.args = args
        self.sock = sock
        self.recorder = recorder
        self.realtime = realtime
        self.running = True
        self.frames = 0

    def _make_pose(self, complexity: int):
        import mediapipe as mp

        # MediaPipe's own landmark smoothing is off by default: the game filters every joint
        # (adapting to the measured jitter), and a second filter here only adds delay.
        return mp.solutions.pose.Pose(
            static_image_mode=False,
            model_complexity=complexity,
            smooth_landmarks=self.args.smooth,
            enable_segmentation=False,
            min_detection_confidence=0.5,
            min_tracking_confidence=0.5,
        )

    def _send(self, data: bytes, port: int):
        if self.sock is None or port <= 0:
            return
        try:
            self.sock.sendto(data, (self.args.host, port))
        except OSError:
            pass

    def run(self):
        import cv2

        auto = self.args.complexity < 0
        complexity = 1 if auto else self.args.complexity
        pose = self._make_pose(complexity)
        grabber = None
        if self.realtime:
            grabber = LatestFrame(self.cap)
            grabber.start()
        conv = None
        last_hb = 0.0
        last_pv = 0.0
        seq = 0
        proc_avg = None
        lat_avg = None
        preview_port = self.args.preview_port
        self.stats = {"m": complexity}
        n_frames, cam_seq0, t_stats = 0, 0, time.monotonic()
        while self.running:
            captured = 0.0
            if grabber is not None:
                seq, frame, captured = grabber.latest(seq)
                if frame is None:
                    if not grabber.is_alive():
                        break
                    last_hb = self._heartbeat(last_hb)
                    continue
            else:
                ok, frame = self.cap.read()
                if not ok:
                    break
            t0 = time.monotonic()
            h, w = frame.shape[:2]
            if conv is None:
                conv = Converter(w, h, self.args.hfov)
            rgb = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
            rgb.flags.writeable = False
            res = pose.process(rgb)
            out = None
            img = None
            if res.pose_landmarks is not None and res.pose_world_landmarks is not None:
                img = np.array([[l.x, l.y, l.z, l.visibility] for l in res.pose_landmarks.landmark])
                wld = np.array([[l.x, l.y, l.z, l.visibility] for l in res.pose_world_landmarks.landmark])
                out = conv.convert(img, wld)
            msg = packet(self.src, conv, *(out if out else (None, None)))
            self.frames += 1
            self._send(msg.encode("utf-8"), self.args.port)
            if self.recorder is not None:
                self.recorder.write(msg + "\n")
            now = time.monotonic()
            # Auto model: if the full model cannot keep up with the camera (30 fps), use the lite
            # one - it is about twice as fast and a fresh frame matters more than fine detail.
            dt = now - t0
            proc_avg = dt if proc_avg is None else proc_avg * 0.9 + dt * 0.1
            if captured > 0.0:
                age = now - captured
                lat_avg = age if lat_avg is None else lat_avg * 0.9 + age * 0.1
            if auto and complexity == 1 and self.frames > 30 and proc_avg > 0.030:
                pose.close()
                complexity = 0
                pose = self._make_pose(0)
                print(f"[CameraBridge] {self.src}: hafif modele geçildi ({proc_avg * 1000:.0f} ms)", file=sys.stderr)
            n_frames += 1
            if now - t_stats >= 1.0:
                cam_n = (grabber.seq - cam_seq0) if grabber is not None else n_frames
                cam_seq0 = grabber.seq if grabber is not None else 0
                self.stats = {"cf": round(cam_n / (now - t_stats), 1), "pf": round(n_frames / (now - t_stats), 1),
                              "pm": round((proc_avg or 0) * 1000), "lm": round((lat_avg or 0) * 1000), "m": complexity}
                n_frames, t_stats = 0, now
            if self.realtime and preview_port > 0 and now - last_pv >= PREVIEW_INTERVAL:
                last_pv = now
                try:
                    pv = preview_packet(self.src, frame, img)
                    if pv is not None and len(pv) < 65000:
                        self._send(pv, preview_port)
                except Exception as e:  # preview must never stop tracking
                    print(f"[CameraBridge] preview: {e}", file=sys.stderr)
                    preview_port = 0
            last_hb = self._heartbeat(last_hb)
        if grabber is not None:
            grabber.running = False
        pose.close()
        self.cap.release()

    def _heartbeat(self, last_hb: float) -> float:
        now = time.monotonic()
        if self.sock is not None and now - last_hb > 0.5:
            st = json.dumps(getattr(self, "stats", {}), separators=(",", ":"))
            hb = f'{{"v":1,"src":"{self.src}","t":{ms()},"s":1,"hb":1,"st":{st}}}'
            self._send(hb.encode(), self.args.port)
            return now
        return last_hb


def main(argv=None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--cams", default="0")
    ap.add_argument("--video", default=None)
    ap.add_argument("--record", default=None)
    ap.add_argument("--no-send", action="store_true")
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=7777)
    ap.add_argument("--hfov", type=float, default=70.0)
    ap.add_argument("--width", type=int, default=640)
    ap.add_argument("--height", type=int, default=480)
    ap.add_argument("--complexity", type=int, default=-1)
    ap.add_argument("--preview-port", type=int, default=-1)
    ap.add_argument("--parent-pid", type=int, default=0)
    ap.add_argument("--smooth", action="store_true", help="enable MediaPipe's own landmark smoothing")
    args = ap.parse_args(argv)
    if args.preview_port < 0:
        args.preview_port = args.port + 1

    if args.list:
        print(json.dumps(list_cameras(), ensure_ascii=False))
        return 0

    import cv2

    if sys.platform == "win32":
        # Keep tracking smooth while the game renders: a fresh skeleton matters more than a frame.
        try:
            import ctypes

            k = ctypes.windll.kernel32
            k.SetPriorityClass(k.GetCurrentProcess(), 0x00008000)  # ABOVE_NORMAL_PRIORITY_CLASS
        except Exception:
            pass

    sock = None if args.no_send else socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    recorder = open(args.record, "w", encoding="utf-8") if args.record else None
    trackers = []
    if args.video:
        cap = cv2.VideoCapture(args.video)
        trackers.append(Tracker("cam0", cap, args, sock, recorder, realtime=False))
    else:
        for n, idx in enumerate(int(c) for c in args.cams.split(",") if c.strip() != ""):
            backend = cv2.CAP_DSHOW if sys.platform == "win32" else cv2.CAP_ANY
            cap = cv2.VideoCapture(idx, backend)
            # MJPG lets most USB cameras deliver 30 fps at 640x480; a 1-frame driver buffer keeps
            # latency low (not every backend honours it - the grabber thread handles the rest).
            cap.set(cv2.CAP_PROP_FOURCC, cv2.VideoWriter_fourcc(*"MJPG"))
            cap.set(cv2.CAP_PROP_FRAME_WIDTH, args.width)
            cap.set(cv2.CAP_PROP_FRAME_HEIGHT, args.height)
            cap.set(cv2.CAP_PROP_FPS, 30)
            cap.set(cv2.CAP_PROP_BUFFERSIZE, 1)
            if not cap.isOpened():
                print(f"[CameraBridge] Kamera {idx} açılamadı", file=sys.stderr)
                continue
            trackers.append(Tracker(f"cam{idx}", cap, args, sock, recorder))
    if not trackers:
        return 2
    for t in trackers:
        t.start()
    try:
        last_check = time.monotonic()
        while any(t.is_alive() for t in trackers):
            time.sleep(0.2)
            if time.monotonic() - last_check > 2.0:
                last_check = time.monotonic()
                if not parent_alive(args.parent_pid):
                    break
    except KeyboardInterrupt:
        pass
    for t in trackers:
        t.running = False
    for t in trackers:
        t.join(timeout=2.0)
    if recorder:
        recorder.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
