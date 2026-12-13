#!@shell@
# The power button on waybar opens this menu. fuzzel has no daemon, so the
# idle cost is 0 MB. The menu is also the confirmation step. Escape returns
# an empty string, so nothing happens.
case $(printf '%s\n' Lock Suspend Logout Reboot 'Power off' \
  | @fuzzel@/bin/fuzzel --dmenu --config=/etc/xdg/custom1/fuzzel.ini --lines 5 --prompt 'Session: ') in
  Lock) @lockCmd@ ;;
  Suspend) systemctl suspend ;;
  Logout) @labwc@/bin/labwc --exit ;;
  Reboot) systemctl reboot ;;
  'Power off') systemctl poweroff ;;
esac
