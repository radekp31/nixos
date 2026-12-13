#!@shell@
# The bell on waybar. It shows a yellow crossed bell when do-not-disturb is
# on. waybar runs it at start and on signal 8, so it needs no poll.
if @mako@/bin/makoctl mode | @gnugrep@/bin/grep -qx do-not-disturb; then
  echo "<span color='#e5c07b'>@bellSlash@</span>"
else
  echo '@bell@'
fi
