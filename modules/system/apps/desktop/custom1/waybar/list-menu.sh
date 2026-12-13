#!@shell@
# Shows the lines from stdin in fuzzel. fuzzel needs a line count, so the
# window fits the list: at least 1 line, at most 20. The selection is not
# used, so Enter and Escape both close the list.
items=$(@coreutils@/bin/cat)
n=$(printf '%s\n' "$items" | @coreutils@/bin/wc -l)
[ "$n" -ge 1 ] || n=1
[ "$n" -le 20 ] || n=20
printf '%s\n' "$items" \
  | @fuzzel@/bin/fuzzel --dmenu --config=/etc/xdg/custom1/fuzzel.ini --width 72 --lines "$n" --prompt "$1" \
  > /dev/null
