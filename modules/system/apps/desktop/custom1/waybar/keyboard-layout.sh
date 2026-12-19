#!@shell@
# Keyboard layout switch for labwc. labwc has no command to set or read the
# layout, so this script owns it. It writes the layout into
# ~/.config/labwc/environment and runs labwc --reconfigure. That file hides
# /etc/xdg/labwc/environment, so the script copies the other lines from it.
# Usage: keyboard-layout status | menu | next
# status: JSON for waybar. menu: a fuzzel list (waybar click). next: the
# next layout (Win+Space).
# WORKAROUND: after a rebuild changes /etc/xdg/labwc/environment, the old
# copy stays in effect until the next switch.
# Each layout: label, xkb layout, xkb variant.
layouts='US us -
DHm us colemak_dh_ortho
CZ cz -'
sys=/etc/xdg/labwc/environment
env=${XDG_CONFIG_HOME:-$HOME/.config}/labwc/environment

current() {
  l=$(@gnugrep@/bin/grep -s '^XKB_DEFAULT_LAYOUT=' "$env" | @coreutils@/bin/cut -d= -f2)
  v=$(@gnugrep@/bin/grep -s '^XKB_DEFAULT_VARIANT=' "$env" | @coreutils@/bin/cut -d= -f2)
  printf '%s\n' "$layouts" | while read -r label xl xv; do
    [ "$xv" = - ] && xv=
    [ "$xl" = "${l:-us}" ] && [ "$xv" = "$v" ] && echo "$label"
  done
}

set_layout() {
  line=$(printf '%s\n' "$layouts" | @gnugrep@/bin/grep "^$1 ") || return
  set -- $line
  [ "$3" = - ] && set -- "$1" "$2" ""
  @coreutils@/bin/mkdir -p "${env%/*}"
  {
    @gnugrep@/bin/grep -v '^XKB_DEFAULT_\(LAYOUT\|VARIANT\)=' "$sys"
    echo "XKB_DEFAULT_LAYOUT=$2"
    echo "XKB_DEFAULT_VARIANT=$3"
  } > "$env.tmp" && @coreutils@/bin/mv "$env.tmp" "$env"
  @labwc@/bin/labwc --reconfigure
  # Signal 9 runs the status command of custom/kblayout again.
  @procps@/bin/pkill -RTMIN+9 -x .waybar-wrapped
}

labels=$(printf '%s\n' "$layouts" | @coreutils@/bin/cut -d' ' -f1)
case $1 in
  status) printf '{"text":"%s"}\n' "$(current)" ;;
  menu)
    set_layout "$(printf '%s\n' "$labels" \
      | @fuzzel@/bin/fuzzel --dmenu --config=/etc/xdg/custom1/fuzzel.ini --lines 3 --prompt 'Keyboard: ')"
    ;;
  next)
    cur=$(current)
    nxt=$(printf '%s\n%s\n' "$labels" "$labels" | @gnugrep@/bin/grep -A1 -x -m1 "${cur:-US}" | @coreutils@/bin/tail -1)
    set_layout "$nxt"
    ;;
esac
