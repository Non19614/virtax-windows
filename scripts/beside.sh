# The same Windows, put to sleep and woken over and over by Cloud Hypervisor, with no virtax anywhere: does it fall silent there too?
# runner.sh runs it on AMD in place of its R2. The marks are in results/PASS-WINDOWS.md, "the silent wake, beside Cloud Hypervisor".
# Windows' own Sashcord calls 10.64.255.200 once a second. Here a few lines of Node answer, and write down when.
part "V0 Cloud Hypervisor, and Windows in it"
sudo apt-get update -qq; sudo apt-get install -y -qq dnsmasq-base >/dev/null; cd /mnt/image; release=v55.0
for f in cloud-hypervisor-static ch-remote-static; do curl -fsSL --retry 3 -o "$f" "https://github.com/cloud-hypervisor/cloud-hypervisor/releases/download/$release/$f"; chmod +x "$f"; done; ./cloud-hypervisor-static --version | tee -a "$OUT/computer.txt"
curl -fsSL --retry 3 -o firmware.fd https://github.com/cloud-hypervisor/edk2/releases/download/ch-97eeb7b09/CLOUDHV.fd || cp "$HERE/vmm/CLOUDHV.fd" firmware.fd; sha256sum firmware.fd
sudo ip tuntap add ch0 mode tap user "$USER"; sudo ip addr add 10.64.0.1/16 dev ch0; sudo ip addr add 10.64.255.200/32 dev ch0; sudo ip link set ch0 up; sudo chmod a+rw /dev/kvm /dev/net/tun
sudo dnsmasq --interface=ch0 --bind-interfaces --except-interface=lo --port=0 --dhcp-range=10.64.0.50,10.64.0.60,255.255.0.0,12h --pid-file=/tmp/dnsmasq.pid
sudo node -e 'const fs=require("fs");require("http").createServer((q,s)=>{fs.appendFileSync("/tmp/calls",Date.now()+"\n");q.resume();q.on("end",()=>s.writeHead(503).end())}).listen(80,"10.64.255.200")' & sleep 1; sudo touch /tmp/calls; sudo chmod a+rw /tmp/calls
calls() { awk -v t="$1" '$1 > t' /tmp/calls | wc -l; } # since a time
heard() { local end=$(($(date +%s) + $2)); while [ "$(date +%s)" -lt "$end" ]; do [ "$(calls "$1")" -ge 3 ] && return 0; kill -0 $vmm 2>/dev/null || return 1; sleep 0.2; done; return 1; } # three calls after that time, within so many seconds
api=/tmp/ch.sock; to=/dev/shm/saved; remote() { ./ch-remote-static --api-socket $api "$@"; }
began=$(date +%s%3N); ./cloud-hypervisor-static --api-socket $api --kernel firmware.fd --disk path=windows.raw,image_type=raw --cpus boot=2,kvm_hyperv=on --memory size=2G --net tap=ch0,mac=52:54:00:64:00:02 --serial "file=$OUT/console.txt" --console off > "$OUT/ch.log" 2>&1 & vmm=$!
heard "$began" 300; ok=$?; say $ok "V0 $(./cloud-hypervisor-static --version) starts the same Windows, and its Sashcord calls ($(($(date +%s%3N) - began)) ms)"; [ $ok = 0 ] || { tail -20 "$OUT/ch.log"; exit; }; sleep 30

part "V1 asleep and awake, over and over"
until=$(($(date +%s) + ${MINUTES:-60} * 60)); wakes=0; silent=0; again=0
keep() { rm -rf $to; mkdir $to; remote pause && remote snapshot "file://$to"; }
while [ "$(date +%s)" -lt "$until" ]; do
  keep > /tmp/keep 2>&1 || { cat /tmp/keep; tail -5 "$OUT/ch.log"; say 1 "V1 a state could not be saved after $wakes wakes"; break; }
  for try in 1 2 3; do
    kill -9 $vmm 2>/dev/null; wait $vmm 2>/dev/null; rm -f $api; sleep $((RANDOM % 3)).$((RANDOM % 10)); now=$(date +%s%3N); wakes=$((wakes + 1))
    ./cloud-hypervisor-static --api-socket $api --restore source_url="file://$to" >> "$OUT/ch.log" 2>&1 & vmm=$!
    for i in $(seq 100); do [ -S $api ] && remote resume >/dev/null 2>&1 && break; kill -0 $vmm 2>/dev/null || break; sleep 0.1; done
    heard "$now" 20 && break; kill -0 $vmm 2>/dev/null || { wakes=$((wakes - 1)); ended="Cloud Hypervisor itself ended"; break; } # which is no silent Windows
    silent=$((silent + 1)); echo "  wake $wakes, try $try: nothing heard in 20 s, $(calls "$now") calls"; tail -3 "$OUT/ch.log"; if heard "$now" 120; then again=$((again + 1)); echo "    and then it called again: it was slow, or had started again"; fi
  done
  [ -z "${ended:-}" ] || { tail -8 "$OUT/ch.log"; say 1 "V1 $ended after $wakes wakes"; break; }
  [ "$try" = 3 ] && ! heard "$now" 1 && { echo "three tries from one save said nothing"; break; }
  [ $((wakes % 10)) != 0 ] || { echo "$wakes wakes: $silent silent, $again of them called again later" | tee "$OUT/compare.txt"; bash "$HERE/scripts/keep.sh" "$OUT" "$ARM" >/dev/null 2>&1; }
done
echo "$wakes wakes: $silent silent, $again of them called again later" | tee "$OUT/compare.txt"; [ $wakes -ge 200 ]; say $? "V1 counted: $(cat "$OUT/compare.txt")"
whole=yes
