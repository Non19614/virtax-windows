# What windows.sh and hunt.sh share. runner.sh has made $HERE, $OUT, $net and vx by then.
sashcord() { node "$HERE/dist/sdk/cli.js" "$@"; }
address() { vx machine get "$1" | grep -oE '\b10\.[0-9]+\.[0-9]+\.[0-9]+\b' | head -1; }
since() { echo $((($(date +%s%N) - $1) / 1000000)); }
use() { # a build of virtax's hypervisor, for every machine started from now on
  for i in $(vx machine list | awk '/running/ {print $1}'); do vx machine stop "$i" --force; vx machine wait "$i" stopped; done
  if [ "$1" = "$HERE/vmm/virtax-vmm" ]; then bash "$HERE/scripts/install-vmm.sh" "$1" "$HERE/vmm/CLOUDHV.fd"; else bash "$HERE/scripts/install-vmm.sh" "$1"; fi # the firmware with a TPM belongs to the hypervisor with one
  for i in $(seq 30); do vx node list 2>/dev/null | grep -q worker-0 && break; sleep 2; done; vx node list
}
only() { # a build: whether every hypervisor that runs is this one
  local want got; want=$(sha256sum "$1" | cut -d' ' -f1); got=$(for i in $(pgrep -x virtax-vmm); do sudo sha256sum "/proc/$i/exe" | cut -d' ' -f1; done | sort | uniq -c); echo "$want is wanted, and these run:"; echo "$got"
  [ "$(echo "$got" | awk '{print $2}')" = "$want" ]
}
answers() { # name, seconds: whether Windows in it answers Sashcord
  local end=$(($(date +%s) + $2)); while [ "$(date +%s)" -lt "$end" ]; do sashcord exec "$1" -- hostname </dev/null >/dev/null 2>&1 && return 0; sleep 0.5; done; return 1
}
start() { # name, seconds: starts Windows from a new copy of the image, in $m
  local d; d=$(vx disk copy "$win" --name "$1" | id dsk); began=$(date +%s%N)
  m=$(vx machine create "$d" --kind efi --name "$1" --cpus 2 --memory 3G --net "eth0=$net" | tee /dev/stderr | id mch); vx machine wait "$m" running
  watch "$m" "$2" "$OUT/$1-console.txt" & answers "$1" "$2"
}
in_windows() { local name=$1; shift; sashcord exec "$name" -- "$@" </dev/null 2>&1 | tr -d '\r'; }
program() { in_windows "$1" powershell -NoProfile -Command '(Start-Process ping -ArgumentList "-t","127.0.0.1" -WindowStyle Hidden -PassThru).Id'; }
why() { sashcord put "$HERE/scripts/why.ps1" "$1" 'C:\why.ps1' && in_windows "$1" powershell -NoProfile -ExecutionPolicy Bypass -File 'C:\why.ps1'; }

# silent NAME FILE: a machine woke and says nothing. Everything that can be seen of it from outside, and then what Windows itself has on record.
silent() {
  local m at pid kvm; m=$(vx machine list | grep -w "$1" | id mch); at=$(address "$m")
  { echo "## the machine"; vx machine get "$m"; echo "the host service says: $(curl -s -m 5 http://10.64.255.200/me)"; free -m | head -2
    echo "## does its network answer?"; ping -c 3 -W 1 "$at"; ip neigh | grep -w "$at"
    echo "## its hypervisor"; pid=$(pgrep -x virtax-vmm | while read -r i; do echo "$(ps -o rss= -p "$i") $i"; done | sort -rn | head -1 | awk '{print $2}'); top -b -H -n 2 -d 3 -p "$pid" | tail -25
    kvm=$(sudo sh -c "ls -d /sys/kernel/debug/kvm/$pid-*" | head -1); for i in 1 2; do sudo sh -c "cd $kvm && grep -H . vcpu*/{tsc-offset,lapic_timer_advance_ns} 2>/dev/null; grep -H . exits halt_exits irq_injections irq_exits request_irq_exits mmio_exits io_exits insn_emulation hypercalls nmi_injections 2>/dev/null"; sleep 5; done
    echo "## what it said"; sudo sh -c 'ls -t $(find /run/virtax /var/log/virtax /var/lib/virtax -name "vmm.*.log" 2>/dev/null) | head -4 | xargs tail -n 40'
  } > "$OUT/$2" 2>&1
  . "$HERE/scripts/asked.sh"; asked "asked-$2" 5
  { echo "## another sleep"; vx machine hibernate "$m"; vx machine wait "$m" hibernated; vx machine wake "$m"; vx machine wait "$m" running; answers "$1" 40 && echo "another sleep woke it" || echo "another sleep did not wake it"
    echo "## started again from its disk"; vx machine stop "$m" --force; vx machine wait "$m" stopped; vx machine start "$m"; vx machine wait "$m" running; answers "$1" 240 && why "$1" || echo "it does not answer after a start from its disk either"
  } >> "$OUT/$2" 2>&1
  cat "$OUT/$2"
}

# Does Windows live through every sleep? A program started before the first has to be there after the last. A machine that was lost is
# put on its feet before the next sleep, so that each one is a test of its own.
naps() { # machine, how many
  local pid i crashed=0 dumb=0 slowest=0 now; pid=$(program "$1"); in_windows "$1" wevtutil cl System
  for i in $(seq "$2"); do
    sashcord sleep "$1" >/dev/null; sleep $((i % 4 * 15 + 2)); now=$(date +%s%N); timeout 90 node "$HERE/dist/sdk/cli.js" wake "$1" > /tmp/woke 2>&1; now=$(since "$now"); [ "$now" -gt "$slowest" ] && slowest=$now
    sleep 12 # it fell over 9 seconds after it woke, when it did
    grep -q 'said nothing' /tmp/woke && echo "  sleep $i: $(tail -1 /tmp/woke)"
    if ! in_windows "$1" tasklist /FI "PID eq $pid" | grep -qi ping; then
      echo "  sleep $i: $(cat /tmp/woke)"; [ -n "${FIRST:-}" ] && { echo "lost at sleep $i of at most $2"; return; }
      if answers "$1" 90; then crashed=$((crashed + 1)); echo "  sleep $i: Windows started again"; why "$1"
      else dumb=$((dumb + 1)); echo "  sleep $i: Windows says nothing"; silent "$1" "silent-$1-$i.txt"; fi
      pid=$(program "$1"); in_windows "$1" wevtutil cl System
    fi
  done
  [ -n "${FIRST:-}" ] && { echo "not lost in $2 sleeps"; return; }
  echo "$((crashed + dumb)) of $2 sleeps lost it ($crashed started again, $dumb said nothing); the slowest wake took $slowest ms"
}
