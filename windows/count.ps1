# Says a number and the time, five times a second, over one connection, for the check of a move.
$door = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Any), 7000; $door.Start(); $to = New-Object IO.StreamWriter $door.AcceptTcpClient().GetStream(); $to.AutoFlush = $true
$clock = [Diagnostics.Stopwatch]::StartNew(); for ($n = 1; ; $n++) { $to.WriteLine("$n $($clock.ElapsedMilliseconds)"); Start-Sleep -Milliseconds 200 }
