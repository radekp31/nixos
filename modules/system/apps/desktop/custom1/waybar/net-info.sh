#!@shell@
# The network list. It shows the connectivity, then each ethernet or wifi
# device in any state, then each other connected device, then Bluetooth.
# Loopback never shows. A device with the cable out shows its state, for
# example unavailable, and none for the address, the gateway and the DNS. multi prints one value on each row. It
# prints none for no value, so a missing gateway or DNS never shows an
# empty row. The label field has 13 characters, because the label
# Connectivity has 12. nmcli runs without escapes (-e no), so the IPv6
# colons stay.
multi() { @gawk@/bin/awk -v l="$1" 'NF {printf "%-13s%s\n", (n++ ? "" : l), $0} END {if (!n) printf "%-13s%s\n", l, "none"}'; }
row() { printf '%s\n' "$2" | multi "$1"; }

row Connectivity "$(@t2@ @nmcli@ networking connectivity 2>/dev/null || echo n/a)"

@t2@ @nmcli@ -t -e no -f DEVICE,TYPE,STATE device | while IFS=: read -r dev type state; do
  [ "$type" != loopback ] || continue
  case $type in
    ethernet | wifi) ;;
    *) case $state in connected*) ;; *) continue ;; esac ;;
  esac
  show=$(@t2@ @nmcli@ -t -e no \
    -f GENERAL.CONNECTION,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,IP6.ADDRESS,IP6.GATEWAY,IP6.DNS \
    device show "$dev")
  get() { printf '%s\n' "$show" | @gawk@/bin/awk -F: -v k="$1" '$1 == k || index($1, k "[") == 1 {sub(/^[^:]*:/, ""); print}'; }
  row Interface "$dev ($type, $state)"
  get GENERAL.CONNECTION | multi Connection
  get IP4.ADDRESS | multi IPv4
  get IP6.ADDRESS | multi IPv6
  { get IP4.GATEWAY; get IP6.GATEWAY; } | multi Gateway
  { get IP4.DNS; get IP6.DNS; } | multi DNS

  speed=$(@coreutils@/bin/cat "/sys/class/net/$dev/speed" 2>/dev/null)
  [ "$speed" -gt 0 ] 2>/dev/null || speed=
  row Speed "${speed:+$speed Mb/s}"
  rx=$(@coreutils@/bin/cat "/sys/class/net/$dev/statistics/rx_bytes" 2>/dev/null)
  tx=$(@coreutils@/bin/cat "/sys/class/net/$dev/statistics/tx_bytes" 2>/dev/null)
  if [ -n "$rx" ] && [ -n "$tx" ]; then
    row Traffic "down $(@coreutils@/bin/numfmt --to=iec "$rx")  up $(@coreutils@/bin/numfmt --to=iec "$tx")"
  else
    row Traffic ""
  fi
done

case $(@t2@ @bluetoothctl@ show 2>/dev/null | @gawk@/bin/awk '/Powered:/ {print $2}') in
  yes) bt=on ;;
  no) bt=off ;;
  *) bt=n/a ;;
esac
row Bluetooth "$bt"
if [ "$bt" != n/a ]; then
  devs=$(@t2@ @bluetoothctl@ devices Connected 2>/dev/null \
    | @gawk@/bin/awk '{$1 = ""; $2 = ""; sub(/^ +/, ""); print}')
  row Device "${devs:-none connected}"
fi
