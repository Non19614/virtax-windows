# How often does a copy freeze while it works? Three copies at once, each with a third of Python's tests to run, again and again.
# The marks are in results/PASS-WINDOWS.md, N2.
. "$HERE/scripts/helpers.sh"
part "W2 the image, onto a disk of virtax's"
sashcord load /mnt/image/windows.raw windows; ok=$?; say $ok "W2 the image is on a disk of virtax's"; [ $ok = 0 ] || exit
use "$HERE/vmm/virtax-vmm"

part "N2 copies at work"
at=/mnt/image/python-3.14.11-amd64.exe; curl -fsSL --retry 3 -o "$at" https://www.python.org/ftp/python/3.14.11/python-3.14.11-amd64.exe
echo "6151191bc5710e215e92edd214056313415330105e563c8028b78054539dabae  $at" | sha256sum -c || exit
sashcord create windows first --memory 3 --network "$net" && sashcord put "$at" first 'C:\python.exe' && in_windows first 'C:\python.exe' /quiet InstallAllUsers=1 'TargetDir=C:\Python' Include_test=1 Include_doc=0 Include_tcltk=0 Include_launcher=0 Shortcuts=0
sashcord template first ready || { say 1 "N2 the first Windows was not prepared"; exit; }; vx machine stop "$(vx machine list | grep -w first | id mch)" --force
sets=("test_winreg test_os test_shutil test_zipfile test_sqlite3 test_io test_json" "test_winapi test_subprocess test_pathlib test_tarfile test_ssl test_threading test_logging" "test_ntpath test_tempfile test_socket test_ctypes test_mmap test_email test_unittest")
copies=0; frozen=0; other=0; until=$(($(date +%s) + ${MINUTES:-50} * 60)); round=0
told() { echo "$copies copies at work, in $round rounds of three: $frozen froze, $other ended otherwise"; }
while [ "$(date +%s)" -lt "$until" ]; do
  round=$((round + 1)); sashcord start ready w1 w2 w3 > /tmp/started 2>&1 || cat /tmp/started; grep "another is put back" /tmp/started
  waits=(); for i in 1 2 3; do (read -ra files <<< "${sets[$((i - 1))]}"; sashcord exec "w$i" --timeout 1500 -- 'C:\Python\python.exe' -m test --timeout 600 "${files[@]}" > "/tmp/w$i" 2>&1 </dev/null; echo "code $?" >> "/tmp/w$i") & waits+=($!); done; wait "${waits[@]}"
  for i in 1 2 3; do
    copies=$((copies + 1)); grep -q 'Total tests: run=' "/tmp/w$i" && continue
    echo "round $round, w$i: $(tail -4 "/tmp/w$i" | cut -c1-300)"
    if grep -qE 'said nothing for|not answering|did not answer' "/tmp/w$i"; then frozen=$((frozen + 1)); [ $frozen -le 3 ] && silent "w$i" "frozen-$round-$i.txt" > /dev/null; else other=$((other + 1)); fi
  done
  for i in 1 2 3; do sashcord remove "w$i" >/dev/null 2>&1; done; echo "$(date +%T) $(told)"; told > "$OUT/compare.txt"; bash "$HERE/scripts/keep.sh" "$OUT" "$ARM" >/dev/null 2>&1
done
say 0 "N2 counted: $(told)"; whole=yes
