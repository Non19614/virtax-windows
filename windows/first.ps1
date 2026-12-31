# Runs once, at the end of Windows' setup: the drivers, the serial console, and the page that shows it runs.
$port = New-Object IO.Ports.SerialPort COM1, 115200; $port.Open()
function Say($text) { $port.WriteLine("$text"); Write-Host $text }
trap { Say "FAILED $_"; continue }
$cd = Split-Path -Parent $MyInvocation.MyCommand.Path; Say "first.ps1 from $cd"
# Windows asks whether to trust who signed a driver, unless its certificate is already trusted.
$trusted = New-Object Security.Cryptography.X509Certificates.X509Store 'TrustedPublisher', 'LocalMachine'; $trusted.Open('ReadWrite')
Get-ChildItem "$cd\drivers" -Recurse -Filter *.cat | ForEach-Object { $by = (Get-AuthenticodeSignature $_.FullName).SignerCertificate; Say "$($_.Name) is signed by $($by.Subject)"; $trusted.Add($by) }
$trusted.Close()
Get-ChildItem "$cd\drivers" -Recurse -Filter *.inf | ForEach-Object { Say ((pnputil /add-driver $_.FullName /install) -join ' ') }
Start-Sleep 10
foreach ($name in 'viostor', 'netkvm') { Say "$name starts at $((Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\$name").Start)" }
# The disk's driver has to be there from the very start.
Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\viostor' Start 0
# virtax gives a machine one serial port and no screen, and a clock in UTC.
Say ((bcdedit /ems '{current}' on) -join ' '); Say ((bcdedit /emssettings EMSPORT:1 EMSBAUDRATE:115200) -join ' ')
Say ((bcdedit /set '{current}' bootstatuspolicy ignoreallfailures) -join ' ')
Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\TimeZoneInformation' RealTimeIsUniversal 1 -Type DWord
powercfg /h off
Copy-Item "$cd\said.ps1" C:\said.ps1
New-NetFirewallRule -DisplayName said -Direction Inbound -Protocol TCP -LocalPort 80 -Action Allow -Profile Any | Out-Null
$what = New-ScheduledTaskAction -Execute powershell.exe -Argument '-NoProfile -ExecutionPolicy Bypass -File C:\said.ps1'
Register-ScheduledTask said -Action $what -Trigger (New-ScheduledTaskTrigger -AtStartup) -User SYSTEM -RunLevel Highest -Settings (New-ScheduledTaskSettingsSet -ExecutionTimeLimit 0) | Out-Null
if (-not (Get-ScheduledTask said)) { throw 'the page was not set up' }
Say "READY $((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').ProductName)"
$port.Close(); Stop-Computer -Force
