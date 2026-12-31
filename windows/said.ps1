# A page that says which Windows this is, and counts. The count is only in memory: a copy that goes on counting was not started again.
$ErrorActionPreference = 'Continue'
$began = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime().ToString('s')
$windows = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').ProductName
$id = [guid]::NewGuid().ToString('N').Substring(0, 8); $asked = 0
$page = [Net.HttpListener]::new(); $page.Prefixes.Add('http://+:80/'); $page.Start()
while ($true) {
  $call = $page.GetContext(); $asked++
  $at = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object InterfaceAlias -NotLike 'Loopback*').IPAddress -join ' '
  $text = @{ name = $env:COMPUTERNAME; windows = $windows; started = $began; process = $id; asked = $asked; address = $at; now = [DateTime]::UtcNow.ToString('s') } | ConvertTo-Json -Compress
  $bytes = [Text.Encoding]::UTF8.GetBytes($text)
  try { $call.Response.ContentType = 'application/json'; $call.Response.OutputStream.Write($bytes, 0, $bytes.Length); $call.Response.Close() } catch { }
}
