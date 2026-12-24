# Christmas quiz server. Serves the quiz page to phones on the same network and
# passes each player's answers between them. It serves quiz.html to the
# network. Photos in the Faces folder are only ever sent to this laptop's own browser.
param([switch]$NoBrowser)
$ErrorActionPreference = 'Stop'
$code = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
public class QuizServer {
  class Peer { public string Data; public DateTime Seen; }
  static Dictionary<string, Peer> peers = new Dictionary<string, Peer>();
  static byte[] page; static string faces;
  static string[] kinds = new string[] { ".jpg", ".jpeg", ".png", ".webp", ".gif", ".bmp", ".avif" };
  static TcpListener listener;
  static Regex idOk = new Regex("^[a-z0-9]{6,24}$"), bodyOk = new Regex("^[A-Za-z0-9%\\-_.!~*'()]*$");
  public static int Listen(int first) {
    for (int p = first; p < first + 20; p++) {
      try { listener = new TcpListener(IPAddress.Any, p); listener.Start(50); return p; } catch (SocketException) { }
    }
    return 0;
  }
  public static void Begin(string html, string folder) {
    faces = folder;
    page = Encoding.UTF8.GetBytes(html);
    Thread t = new Thread(Loop); t.IsBackground = true; t.Start();
  }
  static void Loop() {
    while (true) {
      try { TcpClient c = listener.AcceptTcpClient(); Thread t = new Thread(Handle); t.IsBackground = true; t.Start(c); }
      catch (Exception) { Thread.Sleep(50); }
    }
  }
  static void Reply(Stream s, string status, string type, byte[] body) {
    byte[] h = Encoding.ASCII.GetBytes("HTTP/1.1 " + status + "\r\nContent-Type: " + type + "\r\nContent-Length: " + body.Length + "\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n\r\n");
    s.Write(h, 0, h.Length); s.Write(body, 0, body.Length); s.Flush();
  }
  static void Handle(object o) {
    TcpClient c = (TcpClient)o;
    try {
      c.ReceiveTimeout = 10000; c.SendTimeout = 10000; c.NoDelay = true;
      Stream s = c.GetStream();
      byte[] buf = new byte[40000]; int n = 0, end = -1;
      while (end < 0) {
        if (n >= 16000) return;
        int r = s.Read(buf, n, 16000 - n); if (r <= 0) return;
        n += r; end = Encoding.ASCII.GetString(buf, 0, n).IndexOf("\r\n\r\n", StringComparison.Ordinal);
      }
      string head = Encoding.ASCII.GetString(buf, 0, end); string[] first = head.Split('\r')[0].Split(' ');
      if (first.Length < 2) return;
      byte[] none = new byte[0];
      if (first[0] == "GET" && (first[1] == "/" || first[1].StartsWith("/?"))) { Reply(s, "200 OK", "text/html; charset=utf-8", page); return; }
      if (first[0] == "GET" && first[1].StartsWith("/face")) {
        bool here = IPAddress.IsLoopback(((IPEndPoint)c.Client.RemoteEndPoint).Address) && Regex.IsMatch(head, "\r\nHost: *(127\\.0\\.0\\.1|localhost)(:[0-9]+)?(\r|$)", RegexOptions.IgnoreCase);
        string[] files = here && Directory.Exists(faces) ? Directory.GetFiles(faces) : new string[0];
        if (here && first[1] == "/faces") {
          StringBuilder j = new StringBuilder("{\"f\":["); int skip = 0; bool any = false;
          foreach (string f in files) {
            string ext = Path.GetExtension(f).ToLowerInvariant();
            if (Array.IndexOf(kinds, ext) >= 0) { if (any) j.Append(','); any = true; j.Append('"').Append(Uri.EscapeDataString(Path.GetFileName(f))).Append('"'); }
            else if (ext == ".heic" || ext == ".heif" || ext == ".tif" || ext == ".tiff" || ext == ".jfif") skip++;
          }
          j.Append("],\"skip\":").Append(skip).Append('}');
          Reply(s, "200 OK", "application/json", Encoding.ASCII.GetBytes(j.ToString())); return;
        }
        if (here && first[1].StartsWith("/face?n=")) {
          string want = Uri.UnescapeDataString(first[1].Substring(8));
          foreach (string f in files) {
            string ext = Path.GetExtension(f).ToLowerInvariant();
            if (Path.GetFileName(f) != want || Array.IndexOf(kinds, ext) < 0) continue;
            string type = ext == ".jpg" ? "jpeg" : ext.Substring(1);
            Reply(s, "200 OK", "image/" + type, File.ReadAllBytes(f)); return;
          }
        }
        Reply(s, "404 Not Found", "text/plain", none); return;
      }
      if (first[0] == "POST" && first[1].StartsWith("/s?id=")) {
        string id = first[1].Substring(6); int len = 0;
        Match m = Regex.Match(head, "\r\nContent-Length: *([0-9]{1,6})", RegexOptions.IgnoreCase);
        if (m.Success) len = int.Parse(m.Groups[1].Value);
        if (len > 20000) { Reply(s, "413 Too Large", "text/plain", none); return; }
        int start = end + 4;
        while (n < start + len) { int r = s.Read(buf, n, start + len - n); if (r <= 0) return; n += r; }
        string body = Encoding.ASCII.GetString(buf, start, len);
        if (!idOk.IsMatch(id) || !bodyOk.IsMatch(body)) { Reply(s, "400 Bad Request", "text/plain", none); return; }
        StringBuilder b = new StringBuilder("{");
        lock (peers) {
          DateTime t = DateTime.UtcNow; List<string> old = new List<string>();
          foreach (KeyValuePair<string, Peer> k in peers) if ((t - k.Value.Seen).TotalSeconds > 6) old.Add(k.Key);
          foreach (string k in old) peers.Remove(k);
          if (peers.ContainsKey(id) || peers.Count < 60) { Peer p = new Peer(); p.Data = body; p.Seen = t; peers[id] = p; }
          foreach (KeyValuePair<string, Peer> k in peers) {
            if (b.Length > 1) b.Append(',');
            b.Append('"').Append(k.Key).Append("\":\"").Append(k.Value.Data).Append('"');
          }
        }
        b.Append('}');
        Reply(s, "200 OK", "application/json", Encoding.ASCII.GetBytes(b.ToString())); return;
      }
      Reply(s, "404 Not Found", "text/plain", none);
    } catch (Exception) { } finally { c.Close(); }
  }
}
'@
Add-Type -TypeDefinition $code

# Find this laptop's address on the home network: adapters that have a router, Wi-Fi and cable first.
$found = @()
foreach ($nic in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
  if ($nic.OperationalStatus.ToString() -ne 'Up') { continue }
  $type = $nic.NetworkInterfaceType.ToString()
  if ($type -eq 'Loopback' -or $type -eq 'Tunnel') { continue }
  $ip = $nic.GetIPProperties()
  $gate = @($ip.GatewayAddresses | Where-Object { $_.Address.AddressFamily.ToString() -eq 'InterNetwork' -and $_.Address.ToString() -ne '0.0.0.0' }).Count
  foreach ($a in $ip.UnicastAddresses) {
    $s = $a.Address.ToString()
    if ($a.Address.AddressFamily.ToString() -ne 'InterNetwork' -or $s.StartsWith('169.254.')) { continue }
    $score = 0
    if ($gate) { $score += 10 }
    if ($type -like 'Wireless*') { $score += 3 } elseif ($type -like '*Ethernet*') { $score += 2 }
    if ("$($nic.Name) $($nic.Description)" -match 'virtual|vmware|vEthernet|hyper-v|vpn|tap|wsl') { $score -= 8 }
    $found += New-Object PSObject -Property @{ Ip = $s; Score = $score }
  }
}
$ips = @($found | Sort-Object Score -Descending | Select-Object -ExpandProperty Ip)

$port = [QuizServer]::Listen(8080)
if (-not $port) { Write-Host 'Could not open a port. Restart the computer and try again.'; return }
$urls = @($ips | ForEach-Object { "http://${_}:$port" })
$html = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot 'quiz.html'), [System.Text.Encoding]::UTF8)
$html = $html.Replace('@@URLS@@', ($urls -join ','))
[QuizServer]::Begin($html, (Join-Path $PSScriptRoot 'Faces'))
Write-Host ''
Write-Host '  The quiz is running.'
Write-Host ''
if ($urls.Count) { Write-Host "  Phones on the same Wi-Fi join at:  $($urls[0])" } else { Write-Host '  This computer is not on a network. Connect to Wi-Fi, close this window and start again.' }
if ($urls.Count -gt 1) { Write-Host "  If that will not open, try:        $($urls[1..($urls.Count-1)] -join '  ')" }
Write-Host ''
Write-Host '  Keep this window open while you play. Close it to stop the quiz.'
if (-not $NoBrowser) { Start-Process "http://127.0.0.1:$port/" }
while ($true) { Start-Sleep -Seconds 3600 }
