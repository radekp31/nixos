#!@shell@
# Waybar "memory" computes used = MemTotal - MemAvailable. MemAvailable
# subtracts about 0.4 GB of kernel reserve that nothing uses, so the number
# reads too high. This script uses the htop formula instead.
# The output is JSON. The custom module has no states, so the script sets
# the state itself: class gives the CSS class.
# The warning starts at 75 % and the critical state at 90 %.
@gawk@/bin/awk '
  /^MemTotal:/ {t=$2} /^MemFree:/ {f=$2} /^Buffers:/ {b=$2}
  /^Cached:/ {c=$2} /^SReclaimable:/ {r=$2}
  END {
    p = int((t-f-b-c-r) * 100 / t + 0.5)
    s = p >= 90 ? "critical" : p >= 75 ? "warning" : "default"
    printf "{\"text\":\"%.2fG\",\"class\":\"%s\"}\n", (t-f-b-c-r)/1048576, s
  }' /proc/meminfo
