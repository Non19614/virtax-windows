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
part "E10 ten copies of Windows 11, one after another"
sashcord template pc-1 ten 2>&1 | tail -1; good=0; : > "$OUT/ten.txt"
for i in $(seq 10); do b=$(date +%s%N); sashcord start ten "ten-$i" > /tmp/ten 2>&1; t=$(since "$b"); again=$(grep -c "another is put back" /tmp/ten); name=$(in_windows "ten-$i" hostname); ok=$(tpm "ten-$i" ask); [ "$name" = "TEN-$i" ] && [ "$again" = 0 ] && [ "$ok" = "$all" ] && good=$((good + 1)); echo "$t $again $name" | tee -a "$OUT/ten.txt"; sashcord remove "ten-$i"; done
[ $good = 10 ]; say $? "E10 $good of 10 copies answered at their first try under their own name, each with a TPM that is ready and the key in it, after $(cut -d' ' -f1 "$OUT/ten.txt" | sort -n | tr '\n' ' ')ms"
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
