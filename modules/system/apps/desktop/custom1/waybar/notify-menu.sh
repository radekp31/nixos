#!@shell@
# The bell menu. The first line turns do-not-disturb on or off. The other
# lines show the current notifications, then the history. They are only
# for reading. mako keeps a short history (max-history, default 5).
mk=@mako@/bin/makoctl
if $mk mode | @gnugrep@/bin/grep -qx do-not-disturb; then
  dnd='Do not disturb: on (select to turn off)'
else
  dnd='Do not disturb: off (select to turn on)'
fi
items=$({ $mk list -j; $mk history -j; } \
  | @jq@/bin/jq -rs 'add | .[] | "\(.app_name // "?"): \(.summary | gsub("\n"; " "))"')
[ -n "$items" ] || items='No notifications'
n=$(printf '%s\n' "$items" | @coreutils@/bin/wc -l)
lines=$(( n + 1 > 10 ? 10 : n + 1 ))
choice=$(printf '%s\n%s\n' "$dnd" "$items" \
  | @fuzzel@/bin/fuzzel --dmenu --config=/etc/xdg/custom1/fuzzel.ini --lines "$lines" --width 60 --prompt 'Notifications: ')
case $choice in
  'Do not disturb'*)
    $mk mode -t do-not-disturb
    @procps@/bin/pkill -RTMIN+8 waybar
    ;;
esac
