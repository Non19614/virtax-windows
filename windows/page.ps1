# A web server inside Windows, for the checks of the tunnel. It listens on Windows' own address only.
# GET / says which computer this is, GET /file gives C:\data\page.bin, and POST /sum says the SHA-256 of what it is sent.
$server = New-Object Net.HttpListener; $server.Prefixes.Add('http://127.0.0.1:8080/'); $server.Start()
while ($true) {
    $at = $server.GetContext()
    try {
        $path = $at.Request.Url.AbsolutePath
        if ($path -eq '/file') {
            $file = [IO.File]::OpenRead('C:\data\page.bin'); $at.Response.ContentLength64 = $file.Length; $file.CopyTo($at.Response.OutputStream); $file.Close()
        } else {
            $said = (hostname) # asked anew each time: a copy has a name of its own
            if ($path -eq '/sum') { $said = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($at.Request.InputStream)).Replace('-', '').ToLower() }
            $bytes = [Text.Encoding]::ASCII.GetBytes("$said`n"); $at.Response.OutputStream.Write($bytes, 0, $bytes.Length)
        }
        $at.Response.Close()
    } catch { $at.Response.Abort() }
}
