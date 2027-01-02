// Sashcord inside Windows. It asks the worker's Sashcord, once a second, who this machine is now and what time it is, and puts the
// computer's name and clock right when they are wrong: after a copy, and after a sleep. It takes its calls from there too, so it
// opens no port of its own. Windows brings the compiler for it (csc, C# 5).
using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.ServiceProcess;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;
using Microsoft.Win32;

class Sashcord : ServiceBase
{
    static string service = "http://10.64.255.200";
    static string log;
    static string machine = "";
    static string booted = "";
    static string edition = "";
    static readonly string run = Guid.NewGuid().ToString("N");
    static HttpWebRequest waiting;
    static readonly object one = new object();
    static readonly Dictionary<string, Process> running = new Dictionary<string, Process>();
    static readonly HashSet<string> gone = new HashSet<string>();
    static readonly Dictionary<string, TcpClient> links = new Dictionary<string, TcpClient>();

    static void Main(string[] args)
    {
        if (args.Length > 0) service = args[0].TrimEnd('/');
        log = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "sashcord.log");
        ServicePointManager.DefaultConnectionLimit = 256;
        ServicePointManager.Expect100Continue = false;
        ServicePointManager.UseNagleAlgorithm = false; // a word said over a connection is not to wait for the next
        WebRequest.DefaultWebProxy = null;
        if (args.Length > 1 && args[1] == "here") { Begin(); Thread.Sleep(Timeout.Infinite); }
        else ServiceBase.Run(new Sashcord { ServiceName = "Sashcord" });
    }

    protected override void OnStart(string[] args) { Begin(); }

    static void Begin()
    {
        // "Client" is Windows 10 or 11, which has far more to do in its first minutes than "Server" and "Server Core".
        if (IsWindows) edition = Uri.EscapeDataString("" + Registry.GetValue(@"HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion", "InstallationType", ""));
        booted = DateTime.UtcNow.AddMilliseconds(-Uptime()).ToString("s", CultureInfo.InvariantCulture) + "Z";
        new Thread(Beat) { IsBackground = true, Priority = ThreadPriority.AboveNormal }.Start();
        new Thread(Take) { IsBackground = true }.Start();
    }

    static long Uptime() { return IsWindows ? (long)GetTickCount64() : Environment.TickCount; }
    static bool IsWindows { get { return Environment.OSVersion.Platform == PlatformID.Win32NT; } }

    static void Say(string what)
    {
        try { File.AppendAllText(log, DateTime.UtcNow.ToString("s", CultureInfo.InvariantCulture) + "Z " + what + "\r\n"); } catch (Exception) { }
    }

    static long Now() { return (long)(DateTime.UtcNow - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalMilliseconds; }

    static HttpWebRequest Ask(string method, string path, int timeout)
    {
        var request = (HttpWebRequest)WebRequest.Create(service + path);
        request.Method = method;
        request.Timeout = timeout;
        request.ReadWriteTimeout = Timeout.Infinite;
        // A copied machine wakes with connections whose other end was never told of it: none is used twice.
        request.KeepAlive = false;
        return request;
    }

    static Dictionary<string, object> Read(WebResponse response)
    {
        using (var reader = new StreamReader(response.GetResponseStream(), Encoding.UTF8))
            return Json().Deserialize<Dictionary<string, object>>(reader.ReadToEnd());
    }

    static JavaScriptSerializer Json() { return new JavaScriptSerializer { MaxJsonLength = int.MaxValue }; }

    // Who am I, and what time is it?
    static void Beat()
    {
        string corrected = "", computer = Environment.MachineName;
        for (; ; )
        {
            var again = false;
            try
            {
                var request = Ask("GET", "/me?computer=" + Uri.EscapeDataString(computer) + "&booted=" + Uri.EscapeDataString(booted) + "&run=" + run + "&edition=" + edition + "&clock=" + Now() + corrected, 2000);
                request.ReadWriteTimeout = 2000;
                var sent = Stopwatch.StartNew();
                Dictionary<string, object> me;
                using (var response = request.GetResponse()) me = Read(response);
                var off = Now() - (Convert.ToInt64(me["now"]) + sent.ElapsedMilliseconds / 2);
                corrected = "";
                if (Math.Abs(off) > 200 && SetClock(-off))
                {
                    corrected = "&corrected=" + off;
                    again = true;
                    Say("the clock was " + off + " ms wrong");
                }
                var now = (string)me["machine"];
                if (now != machine)
                {
                    Say("this is machine " + now + (machine == "" ? "" : ", copied from " + machine));
                    machine = now;
                    // So are its connections: whoever held their other end is with the first machine.
                    lock (one) { foreach (var link in links.Values) HangUp(link); links.Clear(); }
                    // The wait for a call is still that of the machine this was copied from.
                    var old = waiting;
                    if (old != null) old.Abort();
                }
                var name = (string)me["computer"];
                if (name != computer && Rename(name)) { Say("the computer is now called " + name + ", not " + computer); computer = name; again = true; }
                foreach (var id in (ArrayList)me["gone"]) End((string)id);
            }
            catch (Exception) { } // no address yet, or no worker for a moment: the next beat asks again
            if (!again) Thread.Sleep(1000);
        }
    }

    static bool SetClock(long by)
    {
        if (!IsWindows) return false;
        var right = DateTime.UtcNow.AddMilliseconds(by);
        var time = new SystemTime
        {
            Year = (ushort)right.Year, Month = (ushort)right.Month, Day = (ushort)right.Day,
            Hour = (ushort)right.Hour, Minute = (ushort)right.Minute, Second = (ushort)right.Second, Milliseconds = (ushort)right.Millisecond
        };
        return SetSystemTime(ref time);
    }

    // Windows takes a new name at its next start. What asks for the name now reads these two keys, so they are set too.
    static bool Rename(string name)
    {
        if (!IsWindows) return true;
        if (!SetComputerNameEx(5, name)) { Say("Windows does not take the name " + name + ": " + Marshal.GetLastWin32Error()); return false; }
        const string control = @"HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\";
        Registry.SetValue(control + @"Control\ComputerName\ActiveComputerName", "ComputerName", name);
        Registry.SetValue(control + @"Services\Tcpip\Parameters", "Hostname", name);
        Environment.SetEnvironmentVariable("COMPUTERNAME", name);
        return true;
    }

    // What should I do?
    static void Take()
    {
        for (; ; )
        {
            try
            {
                waiting = Ask("GET", "/next", 30000);
                using (var response = (HttpWebResponse)waiting.GetResponse())
                {
                    if (response.StatusCode == HttpStatusCode.NoContent) continue;
                    var call = Read(response);
                    new Thread(() => Do(call)) { IsBackground = true }.Start();
                }
            }
            catch (WebException error)
            {
                // Given up because the machine is another now: ask at once, as that one.
                if (error.Status != WebExceptionStatus.RequestCanceled) Thread.Sleep(250);
            }
            catch (Exception error) { Say(error.ToString()); Thread.Sleep(250); }
        }
    }

    static void Do(Dictionary<string, object> call)
    {
        var id = (string)call["id"];
        var end = new Dictionary<string, object>();
        try
        {
            switch ((string)call["kind"])
            {
                case "exec": end["code"] = Exec(id, call); break;
                case "read":
                    using (var file = new FileStream((string)call["path"], FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) Send(id, "out", file);
                    break;
                case "write": Write(id, (string)call["path"]); break;
                case "connect": Connect(id, Convert.ToInt32(call["port"])); break;
                default: throw new Exception("this Sashcord does not know how to " + call["kind"]);
            }
        }
        catch (Exception error) { end.Clear(); end["error"] = error.Message; }
        try
        {
            var request = Ask("POST", "/calls/" + id + "/end", 10000);
            var body = Encoding.UTF8.GetBytes(Json().Serialize(end));
            request.ContentLength = body.Length;
            using (var to = request.GetRequestStream()) to.Write(body, 0, body.Length);
            request.GetResponse().Close();
        }
        catch (Exception) { } // nobody waits for it any more
        lock (one) gone.Remove(id);
    }

    static int Exec(string id, Dictionary<string, object> call)
    {
        var words = (ArrayList)call["command"];
        if (words.Count == 0) throw new Exception("no command was given");
        var line = new StringBuilder();
        for (var each = 1; each < words.Count; each++) { if (each > 1) line.Append(' '); Quote(line, (string)words[each]); }
        var start = new ProcessStartInfo((string)words[0], line.ToString())
        {
            UseShellExecute = false, CreateNoWindow = true,
            RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true
        };
        object value;
        if (call.TryGetValue("cwd", out value)) start.WorkingDirectory = (string)value;
        if (call.TryGetValue("env", out value))
            foreach (var each in (Dictionary<string, object>)value) start.EnvironmentVariables[each.Key] = (string)each.Value;
        using (var process = Process.Start(start))
        {
            lock (one) { running[id] = process; if (gone.Contains(id)) Kill(process); }
            Timer timer = null;
            var late = false;
            if (call.TryGetValue("timeout", out value)) timer = new Timer(_ => { late = true; Kill(process); }, null, (long)(Convert.ToDouble(value) * 1000), Timeout.Infinite);
            try
            {
                bool[] outBusy = { false }, errBusy = { false };
                var output = new Thread(() => Pour(id, "out", process.StandardOutput.BaseStream, outBusy));
                var errors = new Thread(() => Pour(id, "err", process.StandardError.BaseStream, errBusy));
                output.Start(); errors.Start();
                new Thread(() => Feed(id, process)) { IsBackground = true }.Start();
                process.WaitForExit();
                // What the command left running may hold its output open for ever.
                // So it is waited for while some of it is on its way, however slow the reader, and for two seconds of silence after.
                Drain(output, outBusy); Drain(errors, errBusy);
                if (late) throw new Exception("the command took longer than it was given, and was ended");
                return process.ExitCode;
            }
            finally { if (timer != null) timer.Dispose(); lock (one) running.Remove(id); }
        }
    }

    static void Feed(string id, Process process)
    {
        try
        {
            using (var response = Ask("GET", "/calls/" + id + "/in", 30000).GetResponse())
            using (var from = response.GetResponseStream())
            using (var to = process.StandardInput.BaseStream)
            {
                var bytes = new byte[65536];
                for (int read; (read = from.Read(bytes, 0, bytes.Length)) > 0;) { to.Write(bytes, 0, read); to.Flush(); }
            }
        }
        catch (Exception) { try { process.StandardInput.Close(); } catch (Exception) { } } // it ended without reading it all
    }

    static void Drain(Thread pour, bool[] busy)
    {
        for (var idle = 0; idle < 4 && !pour.Join(500);) idle = Volatile.Read(ref busy[0]) ? 0 : idle + 1;
    }

    // Each piece as it comes, so that whoever waits sees it at once.
    static void Pour(string id, string to, Stream from, bool[] busy)
    {
        try
        {
            var bytes = new byte[65536];
            for (int read; (read = from.Read(bytes, 0, bytes.Length)) > 0;)
            {
                Volatile.Write(ref busy[0], true);
                var request = Ask("POST", "/calls/" + id + "/out?to=" + to, 600000);
                request.ContentLength = read;
                using (var stream = request.GetRequestStream()) stream.Write(bytes, 0, read);
                request.GetResponse().Close();
                Volatile.Write(ref busy[0], false);
            }
        }
        catch (Exception) { End(id); }
    }

    static void Send(string id, string to, Stream from)
    {
        var request = Ask("POST", "/calls/" + id + "/out?to=" + to, Timeout.Infinite);
        request.AllowWriteStreamBuffering = false;
        request.SendChunked = true;
        using (var stream = request.GetRequestStream()) from.CopyTo(stream, 65536);
        request.GetResponse().Close();
    }

    // Joins whoever asked to a program that listens in this Windows. It is reached from the inside, so its port needs no opening.
    static void Connect(string id, int port)
    {
        using (var link = new TcpClient { NoDelay = true })
        {
            try { link.Connect(IPAddress.Loopback, port); }
            catch (SocketException) { throw new Exception("nothing in Windows answers on port " + port); }
            lock (one) { if (gone.Contains(id)) return; links[id] = link; }
            HttpWebRequest from = null;
            var left = false;
            try
            {
                from = Ask("GET", "/calls/" + id + "/in", 30000);
                new Thread(() =>
                {
                    try
                    {
                        using (var response = from.GetResponse())
                        using (var stream = response.GetResponseStream()) Pass(stream, link.GetStream());
                        link.Client.Shutdown(SocketShutdown.Send); // it may still have much to say
                    }
                    catch (Exception) { left = true; HangUp(link); }
                }) { IsBackground = true }.Start();
                var request = Ask("POST", "/calls/" + id + "/out", Timeout.Infinite);
                request.AllowWriteStreamBuffering = false;
                request.SendChunked = true;
                using (var to = request.GetRequestStream()) Pass(link.GetStream(), to);
                request.GetResponse().Close();
            }
            catch (Exception) { if (!left) throw; }
            finally { lock (one) links.Remove(id); if (from != null) from.Abort(); }
        }
    }

    // Both ways at once, so that a thread that reads from it stops too. On a thread of its own: the one that keeps this Windows'
    // word with its worker calls this, and may wait for nothing.
    static void HangUp(TcpClient link)
    {
        new Thread(() =>
        {
            try { link.Client.Shutdown(SocketShutdown.Both); } catch (Exception) { }
            try { link.Close(); } catch (Exception) { }
        }) { IsBackground = true }.Start();
    }

    // Each piece as it comes.
    static void Pass(Stream from, Stream to)
    {
        var bytes = new byte[65536];
        for (int read; (read = from.Read(bytes, 0, bytes.Length)) > 0;) { to.Write(bytes, 0, read); to.Flush(); }
    }

    static void Write(string id, string path)
    {
        var whole = Path.GetFullPath(path);
        Directory.CreateDirectory(Path.GetDirectoryName(whole));
        var part = whole + "." + id + ".sashcord";
        try
        {
            using (var response = (HttpWebResponse)Ask("GET", "/calls/" + id + "/in", 30000).GetResponse())
            using (var from = response.GetResponseStream())
            using (var to = new FileStream(part, FileMode.Create, FileAccess.Write))
                from.CopyTo(to, 65536);
            lock (one) if (gone.Contains(id)) throw new Exception("whoever sent the file left before its end");
            if (File.Exists(whole)) File.Replace(part, whole, null); else File.Move(part, whole);
        }
        finally { if (File.Exists(part)) File.Delete(part); }
    }

    static void End(string id)
    {
        lock (one)
        {
            gone.Add(id);
            Process process;
            if (running.TryGetValue(id, out process)) Kill(process);
            TcpClient link;
            if (links.TryGetValue(id, out link)) HangUp(link);
        }
    }

    static void Kill(Process process)
    {
        try
        {
            if (IsWindows) using (var kill = Process.Start(new ProcessStartInfo("taskkill", "/T /F /PID " + process.Id) { UseShellExecute = false, CreateNoWindow = true })) kill.WaitForExit(5000);
            if (!process.HasExited) process.Kill();
        }
        catch (Exception) { } // it has ended by itself
    }

    // One argument as Windows' programs take a command line apart.
    static void Quote(StringBuilder line, string word)
    {
        if (word.Length > 0 && word.IndexOfAny(new[] { ' ', '\t', '\n', '\v', '"' }) < 0) { line.Append(word); return; }
        line.Append('"');
        for (var at = 0; ; at++)
        {
            var slashes = 0;
            while (at < word.Length && word[at] == '\\') { at++; slashes++; }
            if (at == word.Length) { line.Append('\\', slashes * 2); break; }
            if (word[at] == '"') line.Append('\\', slashes * 2 + 1); else line.Append('\\', slashes);
            line.Append(word[at]);
        }
        line.Append('"');
    }

    [StructLayout(LayoutKind.Sequential)]
    struct SystemTime { public ushort Year, Month, DayOfWeek, Day, Hour, Minute, Second, Milliseconds; }
    [DllImport("kernel32", SetLastError = true)] static extern bool SetSystemTime(ref SystemTime time);
    [DllImport("kernel32", SetLastError = true, CharSet = CharSet.Unicode)] static extern bool SetComputerNameEx(int which, string name);
    [DllImport("kernel32")] static extern ulong GetTickCount64();
}
