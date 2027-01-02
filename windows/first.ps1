# Runs once, at the end of Windows' setup: the drivers, the serial console, and Sashcord.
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
# Sashcord, built here by the compiler Windows brings, and started with Windows.
New-Item -ItemType Directory -Force C:\Sashcord | Out-Null; Copy-Item "$cd\Sashcord.cs" C:\Sashcord\
$net = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319"
Say ((& "$net\csc.exe" /nologo /optimize /out:C:\Sashcord\sashcord.exe /r:System.ServiceProcess.dll /r:System.Web.Extensions.dll C:\Sashcord\Sashcord.cs) -join ' ')
if (-not (Test-Path C:\Sashcord\sashcord.exe)) { throw 'Sashcord was not built' }
New-Service -Name Sashcord -DisplayName Sashcord -BinaryPathName 'C:\Sashcord\sashcord.exe http://10.64.255.200' -StartupType Automatic | Out-Null
Say ((sc.exe failure Sashcord reset= 60 actions= restart/1000/restart/1000/restart/5000) -join ' ')
# Sashcord keeps the clock. Windows' own time service would fight it, with the time of a server it may not reach.
Set-Service w32time -StartupType Disabled
# A screen, for who wants one: through `sashcord tunnel`. Windows' firewall stays shut to the network.
Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' fDenyTSConnections 0
if ((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').InstallationType -eq 'Client') {
    # Windows 11 puts itself to sleep when nobody is at it, and updates and starts again when it likes.
    powercfg /change standby-timeout-ac 0; powercfg /change monitor-timeout-ac 0
    New-Item -Force 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' | Out-Null
    Set-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' NoAutoUpdate 1 -Type DWord
    # What it does on its own in its first minutes, which a copy would wait behind: an index of files for search, a survey of its
    # programs for updates, files read ahead, and pictures of devices from the internet.
    foreach ($name in 'WSearch', 'SysMain', 'DiagTrack', 'InventorySvc') { Set-Service $name -StartupType Disabled -ErrorAction SilentlyContinue }
    Get-ScheduledTask -TaskPath '\Microsoft\Windows\Application Experience\' -ErrorAction SilentlyContinue | Disable-ScheduledTask | Out-Null
    New-Item -Force 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Device Metadata' | Out-Null
    Set-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Device Metadata' PreventDeviceMetadataFromNetwork 1 -Type DWord
    Say "asked of it: $((Get-Tpm).TpmReady) for a ready TPM, $(Confirm-SecureBootUEFI) for Secure Boot, and $((Get-ItemProperty 'HKLM:\SYSTEM\Setup\LabConfig' -ErrorAction SilentlyContinue | Measure-Object).Count) checks turned off"
}
Say "READY $((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').ProductName)"
$port.Close(); Stop-Computer -Force
