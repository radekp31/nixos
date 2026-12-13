#!@shell@
# The system list: uptime, load, CPU, GPU, memory, failed units and the five
# biggest processes. The CPU use needs two samples of /proc/stat, so the
# script waits 0.3 s. The RAM row uses the same htop formula as ram.sh.
# One nvidia-smi call gives the GPU and the VRAM rows. Each row has a label
# of 12 characters. A continuation row has an empty label.
row() { printf '%-12s%s\n' "$1" "$2"; }
up=$(@procps@/bin/uptime -p)
row Uptime "${up#up }"
read -r l1 l5 l15 _ < /proc/loadavg
row Load "$l1 $l5 $l15"

read -r _ u1 n1 s1 i1 w1 q1 z1 _ < /proc/stat
@coreutils@/bin/sleep 0.3
read -r _ u2 n2 s2 i2 w2 q2 z2 _ < /proc/stat
total=$(( u2 + n2 + s2 + i2 + w2 + q2 + z2 - u1 - n1 - s1 - i1 - w1 - q1 - z1 ))
idle=$(( i2 + w2 - i1 - w1 ))
cpu=$(( total > 0 ? 100 * (total - idle) / total : 0 ))
temp=$(@t2@ @lm_sensors@/bin/sensors -u k10temp-pci-00c3 \
  | @gawk@/bin/awk '/^Tctl:/ {f=1} f && /temp1_input/ {printf "%.0f", $2; exit}')
row CPU "$cpu%  ${temp:-n/a}${temp:+°C}"

gpu=$(@t2@ @nvidiaSmi@ --query-gpu=name,utilization.gpu,temperature.gpu,memory.used,memory.total \
  --format=csv,noheader,nounits \
  | @gawk@/bin/awk -F', ' 'NF == 5 {
      printf "%-12s%s  %s%%  %.0f°C\n%-12s%s / %s MiB\n", "GPU", $1, $2, $3, "VRAM", $4, $5}')
if [ -n "$gpu" ]; then
  printf '%s\n' "$gpu"
else
  row GPU n/a
  row VRAM n/a
fi

@gawk@/bin/awk '
  /^MemTotal:/ {t=$2} /^MemFree:/ {f=$2} /^Buffers:/ {b=$2}
  /^Cached:/ {c=$2} /^SReclaimable:/ {r=$2}
  /^SwapTotal:/ {st=$2} /^SwapFree:/ {sf=$2}
  END {
    printf "%-12s%.2f / %.2f GiB\n", "RAM", (t-f-b-c-r)/1048576, t/1048576
    printf "%-12s%s\n", "Swap", (st ? sprintf("%.2f / %.2f GiB", (st-sf)/1048576, st/1048576) : "none")
  }' /proc/meminfo

failed=$({
  @t2@ @systemctl@ --failed -o json | @jq@/bin/jq -r '.[].unit'
  @t2@ @systemctl@ --user --failed -o json | @jq@/bin/jq -r '"user:" + .[].unit'
} 2>/dev/null)
printf '%s\n' "${failed:-none}" | @gawk@/bin/awk '{printf "%-12s%.60s\n", (NR == 1 ? "Failed" : ""), $0}'

@procps@/bin/ps -eo rss=,comm= --sort=-rss | @coreutils@/bin/head -n 5 \
  | @gawk@/bin/awk '{kb=$1; $1=""; sub(/^ +/, "")
      printf "%-12s%-20.20s %6.2f GiB\n", (NR == 1 ? "Top RAM" : ""), $0, kb/1048576}'
