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
                    case "--help":
                        Console.WriteLine("KinectBridge [--port 7777] [--host 127.0.0.1] [--record file.jsonl] [--quiet]");
                        return 0;
                }
            }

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
