#!@shell@
# The Print key runs this script. labwc Execute does not use a shell, so the
# pipe needs a script. Escape in slurp exits non-zero, so nothing is copied.
g=$(@slurp@/bin/slurp) || exit 0
@grim@/bin/grim -g "$g" - | @wlClipboard@/bin/wl-copy --type image/png
