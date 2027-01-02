# Windows 11 with a TPM and Secure Boot, on virtax. runner.sh runs it, with the image of Windows 11 built. The marks are in results/PASS-WINDOWS.md.
. "$HERE/scripts/helpers.sh"
sudo cp /usr/local/bin/virtax-vmm "$HERE/vmm/released"
tpm() { in_windows "$1" powershell -NoProfile -ExecutionPolicy Bypass -File 'C:\tpm.ps1' "$2"; }
all='present=True ready=True secureboot=True key=Microsoft Platform Crypto Provider signs=True'
part "E1 how it was installed"
grep -a "asked of it" "$OUT/build.log" | tail -1; grep -aq "asked of it: True for a ready TPM, True for Secure Boot, and 0 checks turned off" "$OUT/build.log"; say $? "E1 Windows 11 installed itself on a computer with a TPM and Secure Boot, with none of its checks turned off"
part "W2 the image, onto a disk of virtax's"
began=$(date +%s); sashcord load /mnt/image/windows.raw windows; ok=$?; say $ok "W2 the image is on a disk of virtax's ($(($(date +%s) - began)) s)"; [ $ok = 0 ] || exit

part "E2 Windows 11 on virtax, and its TPM"
use "$HERE/vmm/virtax-vmm"; began=$(date +%s%N); sashcord create windows pc-1 --memory 4 --network "$net"; ok=$?; took=$(since "$began")
m=$(vx machine list | grep -w pc-1 | id mch); watch "$m" 20 "$OUT/pc-1-console.txt"; only "$HERE/vmm/virtax-vmm" && [ $ok = 0 ]; ok=$?
is=$(in_windows pc-1 powershell -NoProfile -Command '(Get-CimInstance Win32_OperatingSystem).Caption + ", build " + [Environment]::OSVersion.Version.Build'); [ $ok = 0 ] && [[ $is == *"Windows 11"* ]]; ok=$?
say $ok "E2 $is started on virtax and answered Sashcord ($took ms)"
if [ $ok != 0 ]; then tail -c 3000 "$OUT/pc-1-console.txt" | tr -d '\000\033'; . "$HERE/scripts/asked.sh"; asked stuck.txt 5; head -60 "$OUT/stuck.txt"; exit; fi
sashcord put "$HERE/windows/tpm.ps1" pc-1 'C:\tpm.ps1'; in_windows pc-1 powershell -NoProfile -Command 'Get-Tpm; tpmtool getdeviceinformation' | tee "$OUT/tpm.txt"
said=$(tpm pc-1 make); echo "$said"; [ "$said" = "$all" ]; say $? "E3 Windows says its TPM is there and ready and that Secure Boot is on, and a key that stays in the TPM signs: $said"

part "E4 after a sleep"
sashcord sleep pc-1; sleep 30; sashcord wake pc-1 | tee "$OUT/wake.txt"; said=$(tpm pc-1 ask); echo "$said"; [ "$said" = "$all" ]; say $? "E4 after a sleep the same key signs: $said ($(cat "$OUT/wake.txt"))"

part "E5 in a copy"
sashcord template pc-1 ready
# What each try at a copy says on its console, for one that says nothing to Sashcord.
(seen=; while [ ! -f /tmp/copied ]; do for i in $(vx machine list | grep -w pc-2 | grep -oE 'mch_[0-9a-f]+'); do [[ $seen == *$i* ]] || { seen+=" $i"; watch "$i" 100 "$OUT/copy-$i.txt" & }; done; sleep 1; done) & looking=$!
began=$(date +%s%N); sashcord start ready pc-2; touch /tmp/copied; took=$(since "$began"); said=$(tpm pc-2 ask); first=$(tpm pc-1 ask); name=$(in_windows pc-2 hostname); echo "$name: $said"; echo "the first: $first"
[ "$said" = "$all" ] && [ "$first" = "$all" ] && [ "$name" = PC-2 ]; say $? "E5 a copy, ready after $took ms and called $name, has the key in a TPM of its own, and so has the first"
random='$r = New-Object byte[] 16; Add-Type -Name T -Namespace N -MemberDefinition "[DllImport(\"bcrypt.dll\")] public static extern int BCryptGenRandom(IntPtr a, byte[] b, int c, int d);"; [void][N.T]::BCryptGenRandom([IntPtr]::Zero, $r, 16, 2); [BitConverter]::ToString($r)'
echo "numbers drawn: $(in_windows pc-1 powershell -NoProfile -Command "$random") and $(in_windows pc-2 powershell -NoProfile -Command "$random")"; sashcord remove pc-2

if [ "${ONLY:-}" = copies ]; then
part "E9 why a copy of Windows 11 is slow, and whether it has to be"
# A copy gets a network card of its own, which Windows takes for a new device. What did it do until it spoke?
told() { # a name: what Windows wrote down of its first two minutes as a copy
  echo "## $1"; in_windows "$1" cmd /c 'type C:\Sashcord\sashcord.log' | tail -4
  in_windows "$1" powershell -NoProfile -Command 'Get-Content C:\Windows\INF\setupapi.dev.log -Tail 260 | Select-String "Section start|Section end|>>>|<<<|!!!|Windows Update|Selected Driver|finished|dvi: {"'
  in_windows "$1" powershell -NoProfile -Command '$since = (Get-Date).AddMinutes(-5); "System","Microsoft-Windows-Dhcp-Client/Admin","Microsoft-Windows-DeviceSetupManager/Admin","Microsoft-Windows-Kernel-PnP/Configuration","Microsoft-Windows-NetworkProfile/Operational" | ForEach-Object { Get-WinEvent -FilterHashtable @{LogName=$_; StartTime=$since} -ErrorAction SilentlyContinue } | Sort-Object TimeCreated | ForEach-Object { "$($_.TimeCreated.ToUniversalTime().ToString("HH:mm:ss.fff")) $($_.ProviderName) $($_.Id): $("$($_.Message)".Split("`n")[0])" }'
}
slow() { # a template, a name: a copy that is given 200 seconds at its first try
  cat > "$HERE/slow.mjs" <<'J'
import { connect } from "virtax"; import { Sashcord } from "./dist/sdk/index.js";
const [template, name] = process.argv.slice(2), client = await connect(), s = new Sashcord(client);
const point = (await client.point.list()).find((each) => each.kind === "efi" && each.name === template);
const began = Date.now();
await s.start(point, name, { patience: 200, onSilent: () => console.log("silent") }); console.log(Date.now() - began); process.exit(0);
J
  (cd "$HERE" && node slow.mjs "$1" "$2"); }
sashcord template pc-1 as-it-is; was=$(slow as-it-is slow-1); echo "a copy as Windows is: $was ms"; told slow-1 > "$OUT/slow.txt"; cat "$OUT/slow.txt"; sashcord remove slow-1
# What I think: Windows 11 looks for a driver for the new card at Windows Update, though it has one. So it is told to look only at home.
in_windows pc-1 powershell -NoProfile -Command 'New-Item -Force HKLM:\SOFTWARE\Policies\Microsoft\Windows\DriverSearching | Out-Null; Set-ItemProperty HKLM:\SOFTWARE\Policies\Microsoft\Windows\DriverSearching SearchOrderConfig 0 -Type DWord; Set-ItemProperty HKLM:\SOFTWARE\Policies\Microsoft\Windows\DriverSearching DontSearchWindowsUpdate 1 -Type DWord; Set-ItemProperty HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching SearchOrderConfig 0 -Type DWord; New-Item -Force "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Device Metadata" | Out-Null; Set-ItemProperty "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Device Metadata" PreventDeviceMetadataFromNetwork 1 -Type DWord; "told"'
sashcord template pc-1 at-home; times=; for i in 1 2 3; do t=$(slow at-home "home-$i"); times+="$t "; echo "a copy that looks at home: $t ms"; [ $i = 1 ] && told home-1 > "$OUT/home.txt"; sashcord remove "home-$i"; done; cat "$OUT/home.txt"
most=$(echo "$times" | tr ' ' '\n' | sort -n | tail -1); [[ $most =~ ^[0-9]+$ ]] && [ "$most" -lt 30000 ]; say $? "E9 a copy answered after $was ms as Windows is, and after ${times}ms when it looks for drivers at home"
whole=yes; exit
fi

part "E6 after a restart of its own"
up() { in_windows pc-1 powershell -NoProfile -Command '(Get-CimInstance Win32_OperatingSystem).LastBootUpTime.Ticks'; }
before=$(up); timeout 300 node "$HERE/dist/sdk/cli.js" exec pc-1 -- cmd /c 'shutdown /r /t 0 & ping -n 300 127.0.0.1 > nul' </dev/null 2>&1 | tee "$OUT/restart.txt"; sleep 5; answers pc-1 240; after=$(up); said=$(tpm pc-1 ask); echo "$before, then $after: $said"; [ "$before" != "$after" ] && [ "$said" = "$all" ]; say $? "E6 after Windows restarted itself the same key signs: $said"; grep -q "started again" "$OUT/restart.txt"; say $? "D16 the command that restarted Windows ended, and said why: $(tail -1 "$OUT/restart.txt")"

part "E8 after Windows has changed Secure Boot's keys"
# The task Windows has for it, which changes the firmware's keys while Windows runs. 0x40 asks for the signer of 2023 in db, and 0x10 for its revocations.
in_windows pc-1 powershell -NoProfile -Command 'Set-ItemProperty HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot AvailableUpdates 0x40 -Type DWord; Start-ScheduledTask -TaskPath "\Microsoft\Windows\PI\" -TaskName "Secure-Boot-Update"; Start-Sleep 60; "left to do: " + (Get-ItemProperty HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot).AvailableUpdates; Get-WinEvent -FilterHashtable @{LogName="System"; ProviderName="Microsoft-Windows-TPM-WMI"} -MaxEvents 12 -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Id) $($_.LevelDisplayName): $($_.Message.Split("`n")[0])" }' | tee "$OUT/keys.txt"
sleep 30; now=$(up); said=$(tpm pc-1 ask); [ "$now" = "$after" ] && [ "$said" = "$all" ]; say $? "E8 Windows changed the firmware's keys while it ran, and went on running: $(grep "left to do" "$OUT/keys.txt")"
whole=yes
