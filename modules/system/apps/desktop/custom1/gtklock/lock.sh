#!@shell@
# WORKAROUND: gtklock -d forks before the lock is active, so a suspend can
# start before the screen is locked. gtklock runs the -L command after the
# lock is active. The script waits for that signal, then exits, so
# swayidle -w and the keybind behave as with swaylock -f. If gtklock fails,
# it exits and wait returns, so the script never blocks for good.
trap 'exit 0' USR1
@gtklock@/bin/gtklock -c /etc/xdg/gtklock/config.ini -L "@coreutils@/bin/kill -USR1 $$" &
wait
