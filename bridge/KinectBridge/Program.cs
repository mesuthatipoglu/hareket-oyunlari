// KinectBridge: reads Kinect v2 body frames and streams them to the game over local UDP.
//
// Packet (one JSON object per datagram, UTF-8):
// {"v":1,"t":<ms since start>,"s":<1 sensor available / 0 not>,
//  "fl":[a,b,c,d],                      // floor clip plane, or [0,0,0,0] if unknown
//  "b":[{"id":"<tracking id>","hl":<hand state>,"hr":<hand state>,
//        "j":[x,y,z,st, x,y,z,st, ...]  // 25 joints in JointType order, camera space metres
//       }]}
// Hand state: 0 unknown, 1 not tracked, 2 open, 3 closed, 4 lasso.
// Joint tracking state: 0 not tracked, 1 inferred, 2 tracked.
//
// Usage: KinectBridge.exe [--port 7777] [--host 127.0.0.1] [--record file.jsonl] [--quiet]
//                         [--preview-port N]   (default port+1, 0 = off)
//                         [--parent-pid N]     exit when that process (the game) is gone
//
// Preview (for the game's "what the camera sees" view), ~10 per second to the preview port:
//   "HOPV" <len><src ascii> 'K' <w:uint16 LE> <h:uint16 LE> <w*h bytes>
//   byte 0 = no depth, 1..199 = depth (brighter = nearer), 200 + 8*i = pixel of body i (0..5).
//   The image is a mirror view (the player's right hand on the right).

using System;
using System.Globalization;
using System.IO;
using System.Net.Sockets;
using System.Text;
using System.Threading;
using Microsoft.Kinect;

namespace KinectBridge
{
    internal static class Program
    {
        private const int JointCount = 25;

        private static UdpClient _udp;
        private static string _host = "127.0.0.1";
        private static int _port = 7777;
        private static StreamWriter _recorder;
        private static bool _quiet;
        private static readonly DateTime Start = DateTime.UtcNow;
        private static Body[] _bodies;
        private static KinectSensor _sensor;
        private static long _framesSent;
        private static volatile bool _running = true;
        private static int _previewPort = -1;
        private static int _parentPid;
        private static MultiSourceFrameReader _previewReader;
        private static ushort[] _depth;
        private static byte[] _bodyIndex;
        private static byte[] _previewPacket;
        private static long _lastPreview;
        // Whether the depth image must be flipped to become a mirror view (learned from the body).
        private static volatile bool _flipPreview;
        private const int PreviewStep = 2;  // 512x424 -> 256x212

        private static int Main(string[] args)
        {
            for (int i = 0; i < args.Length; i++)
            {
                switch (args[i])
                {
                    case "--port": _port = int.Parse(args[++i], CultureInfo.InvariantCulture); break;
                    case "--host": _host = args[++i]; break;
                    case "--record": _recorder = new StreamWriter(args[++i], false, new UTF8Encoding(false)); break;
                    case "--quiet": _quiet = true; break;
                    case "--preview-port": _previewPort = int.Parse(args[++i], CultureInfo.InvariantCulture); break;
                    case "--parent-pid": _parentPid = int.Parse(args[++i], CultureInfo.InvariantCulture); break;
                    case "--help":
                        Console.WriteLine("KinectBridge [--port 7777] [--host 127.0.0.1] [--record file.jsonl] [--quiet] [--preview-port N]");
                        return 0;
                }
            }

            if (_previewPort < 0) _previewPort = _port + 1;
            Console.CancelKeyPress += (s, e) => { e.Cancel = true; _running = false; };
            _udp = new UdpClient();

            _sensor = KinectSensor.GetDefault();
            if (_sensor == null)
            {
                Log("Kinect bulunamadi. Kinect for Windows SDK 2.0 kurulu mu?");
            }
            else
            {
                _bodies = new Body[_sensor.BodyFrameSource.BodyCount];
                var reader = _sensor.BodyFrameSource.OpenReader();
                reader.FrameArrived += OnFrame;
                _sensor.IsAvailableChanged += (s, e) => Log(e.IsAvailable ? "Kinect hazir." : "Kinect baglantisi yok.");
                if (_previewPort > 0)
                {
                    try
                    {
                        _previewReader = _sensor.OpenMultiSourceFrameReader(FrameSourceTypes.Depth | FrameSourceTypes.BodyIndex);
                        _previewReader.MultiSourceFrameArrived += OnPreviewFrame;
                    }
                    catch (Exception ex)
                    {
                        Log("Onizleme acilamadi: " + ex.Message);
                        _previewReader = null;
                    }
                }
                _sensor.Open();
                Log("Kinect aciliyor... UDP " + _host + ":" + _port);
            }

            // Heartbeat so the game can show sensor status even with no bodies in view.
            var lastStatus = DateTime.UtcNow;
            while (_running)
            {
                Thread.Sleep(500);
                bool available = _sensor != null && _sensor.IsAvailable;
                Send("{\"v\":1,\"t\":" + Ms() + ",\"s\":" + (available ? 1 : 0) + ",\"hb\":1}");
                if (_parentPid > 0 && !ParentAlive())
                {
                    Log("Oyun kapandi, cikiliyor.");
                    break;
                }
                if (!_quiet && (DateTime.UtcNow - lastStatus).TotalSeconds >= 5)
                {
                    lastStatus = DateTime.UtcNow;
                    Log("Gonderilen kare: " + Interlocked.Read(ref _framesSent) + (available ? "" : " (sensor yok)"));
                }
            }

            _sensor?.Close();
            _recorder?.Dispose();
            return 0;
        }

        private static void OnFrame(object sender, BodyFrameArrivedEventArgs e)
        {
            using (var frame = e.FrameReference.AcquireFrame())
            {
                if (frame == null) return;
                frame.GetAndRefreshBodyData(_bodies);
                var fl = frame.FloorClipPlane;
                if (_previewReader != null) LearnPreviewMirror();

                var sb = new StringBuilder(4096);
                sb.Append("{\"v\":1,\"t\":").Append(Ms()).Append(",\"s\":1,\"fl\":[");
                AppendF(sb, fl.X).Append(','); AppendF(sb, fl.Y).Append(',');
                AppendF(sb, fl.Z).Append(','); AppendF(sb, fl.W).Append("],\"b\":[");

                bool first = true;
                foreach (var body in _bodies)
                {
                    if (body == null || !body.IsTracked) continue;
                    if (!first) sb.Append(',');
                    first = false;
                    sb.Append("{\"id\":\"").Append(body.TrackingId.ToString(CultureInfo.InvariantCulture))
                      .Append("\",\"hl\":").Append((int)body.HandLeftState)
                      .Append(",\"hr\":").Append((int)body.HandRightState)
                      .Append(",\"j\":[");
                    for (int j = 0; j < JointCount; j++)
                    {
                        var joint = body.Joints[(JointType)j];
                        if (j > 0) sb.Append(',');
                        AppendF(sb, joint.Position.X).Append(',');
                        AppendF(sb, joint.Position.Y).Append(',');
                        AppendF(sb, joint.Position.Z).Append(',');
                        sb.Append((int)joint.TrackingState);
                    }
                    sb.Append("]}");
                }
                sb.Append("]}");
                Send(sb.ToString());
                Interlocked.Increment(ref _framesSent);
            }
        }

        // The preview should look like a mirror: the player's right hand (Kinect HandRight) on the
        // right of the image. Instead of relying on the SDK's image orientation, check it with a body.
        private static void LearnPreviewMirror()
        {
            try
            {
                foreach (var body in _bodies)
                {
                    if (body == null || !body.IsTracked) continue;
                    var r = body.Joints[JointType.HandRight];
                    var l = body.Joints[JointType.HandLeft];
                    if (r.TrackingState != TrackingState.Tracked || l.TrackingState != TrackingState.Tracked) continue;
                    var dr = _sensor.CoordinateMapper.MapCameraPointToDepthSpace(r.Position);
                    var dl = _sensor.CoordinateMapper.MapCameraPointToDepthSpace(l.Position);
                    if (float.IsInfinity(dr.X) || float.IsInfinity(dl.X)) continue;
                    if (Math.Abs(dr.X - dl.X) < 40) continue;
                    _flipPreview = dr.X < dl.X;
                    return;
                }
            }
            catch (Exception) { /* preview orientation is cosmetic */ }
        }

        private static void OnPreviewFrame(object sender, MultiSourceFrameArrivedEventArgs e)
        {
            try
            {
                long now = Ms();
                if (now - _lastPreview < 95) return;
                var ms = e.FrameReference.AcquireFrame();
                if (ms == null) return;
                int w, h;
                using (var df = ms.DepthFrameReference.AcquireFrame())
                using (var bf = ms.BodyIndexFrameReference.AcquireFrame())
                {
                    if (df == null || bf == null) return;
                    w = df.FrameDescription.Width;
                    h = df.FrameDescription.Height;
                    if (bf.FrameDescription.Width != w || bf.FrameDescription.Height != h) return;
                    if (_depth == null || _depth.Length != w * h)
                    {
                        _depth = new ushort[w * h];
                        _bodyIndex = new byte[w * h];
                    }
                    df.CopyFrameDataToArray(_depth);
                    bf.CopyFrameDataToArray(_bodyIndex);
                }
                _lastPreview = now;
                int pw = w / PreviewStep, ph = h / PreviewStep;
                const int header = 4 + 1 + 6 + 1 + 4;
                if (_previewPacket == null || _previewPacket.Length != header + pw * ph)
                {
                    _previewPacket = new byte[header + pw * ph];
                    Encoding.ASCII.GetBytes("HOPV").CopyTo(_previewPacket, 0);
                    _previewPacket[4] = 6;
                    Encoding.ASCII.GetBytes("kinect").CopyTo(_previewPacket, 5);
                    _previewPacket[11] = (byte)'K';
                    _previewPacket[12] = (byte)(pw & 0xff); _previewPacket[13] = (byte)(pw >> 8);
                    _previewPacket[14] = (byte)(ph & 0xff); _previewPacket[15] = (byte)(ph >> 8);
                }
                bool flip = _flipPreview;
                int o = header;
                for (int y = 0; y < ph; y++)
                {
                    int row = y * PreviewStep * w;
                    for (int x = 0; x < pw; x++)
                    {
                        int sx = (flip ? (pw - 1 - x) : x) * PreviewStep;
                        int i = row + sx;
                        byte bi = _bodyIndex[i];
                        byte v;
                        if (bi < 6) v = (byte)(200 + bi * 8);
                        else
                        {
                            int d = _depth[i];
                            if (d == 0) v = 0;
                            else
                            {
                                int g = 199 - (d - 500) * 190 / 4000;
                                v = (byte)(g < 1 ? 1 : (g > 199 ? 199 : g));
                            }
                        }
                        _previewPacket[o++] = v;
                    }
                }
                try { _udp.Send(_previewPacket, _previewPacket.Length, _host, _previewPort); }
                catch (SocketException) { }
            }
            catch (Exception ex)
            {
                // The preview is optional: never let it disturb body tracking.
                Log("Onizleme hatasi: " + ex.Message);
            }
        }

        private static bool ParentAlive()
        {
            try
            {
                using (var p = System.Diagnostics.Process.GetProcessById(_parentPid))
                    return !p.HasExited;
            }
            catch (ArgumentException) { return false; }  // no such process
            catch (Exception) { return true; }           // cannot tell: keep running
        }

        private static void Send(string json)
        {
            var bytes = Encoding.UTF8.GetBytes(json);
            try { _udp.Send(bytes, bytes.Length, _host, _port); }
            catch (SocketException) { /* game not listening yet */ }
            if (_recorder != null && json.IndexOf("\"hb\"", StringComparison.Ordinal) < 0)
            {
                lock (_recorder) _recorder.WriteLine(json);
            }
        }

        private static StringBuilder AppendF(StringBuilder sb, float v)
        {
            if (float.IsNaN(v) || float.IsInfinity(v)) v = 0f;
            return sb.Append(v.ToString("0.####", CultureInfo.InvariantCulture));
        }

        private static long Ms() => (long)(DateTime.UtcNow - Start).TotalMilliseconds;

        private static void Log(string msg)
        {
            if (!_quiet) Console.WriteLine("[KinectBridge] " + msg);
        }
    }
}
