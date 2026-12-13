#!/usr/bin/env bash
# Reproduces the gtklock problems at resume: NVIDIA removes both monitors and
# gives them back one at a time. Run from the repo root in a Wayland session.
# A nested labwc opens a small window for about 6 s. Prints PASS when gtklock
# survives and the card shows on WL-2, the priority monitor. Else prints FAIL.
set -u
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
host='.#nixosConfigurations.nixos-desktop.config'
gtklock=$(nix build --no-link --print-out-paths "$host.programs.gtklock.package")/bin/gtklock || exit 1
conf=$(nix build --no-link --print-out-paths "$host.environment.etc.\"xdg/gtklock/config.ini\".source") || exit 1
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
# The nested outputs are WL-1 and WL-2, so the copy moves the priority there.
sed 's/^monitor-priority=.*/monitor-priority=WL-2/' "$conf" >"$dir/gtklock.ini"
if ! grep -q '^monitor-priority=WL-2$' "$dir/gtklock.ini"; then
  echo "FAIL: no monitor-priority line in the gtklock config"
  exit 1
fi
# A red card on a black window shows which output has the card.
cat >"$dir/test.css" <<'CSS'
window { background: #000000; background-image: none; }
#card { background-color: #ff0000; }
#clock-label, #date-label, label { color: #000000; }
CSS
sed -i "s|^style=.*|style=$dir/test.css|" "$dir/gtklock.ini"
if ! grep -q "^style=$dir/test.css\$" "$dir/gtklock.ini"; then
  echo "FAIL: no style line in the gtklock config"
  exit 1
fi
echo '<?xml version="1.0"?><labwc_config></labwc_config>' >"$dir/rc.xml"
cat >"$dir/run.sh" <<RUN
#!/bin/sh
$gtklock -c $dir/gtklock.ini >$dir/gtklock.log 2>&1 &
pid=\$!
sleep 1.5
wlr-randr --output WL-1 --off; sleep 0.5
wlr-randr --output WL-2 --off; sleep 0.5
wlr-randr --output WL-1 --on; sleep 0.5
wlr-randr --output WL-2 --on; sleep 1
for o in WL-1 WL-2; do
  grim -o \$o $dir/\$o.png
  magick $dir/\$o.png -format '%[fx:mean.r-mean.g]' info: >$dir/\$o.red
done
if kill -0 \$pid 2>/dev/null; then echo ALIVE >$dir/result; kill \$pid; else echo CRASHED >$dir/result; fi
labwc --exit
RUN
chmod +x "$dir/run.sh"
nix shell nixpkgs#labwc nixpkgs#wlr-randr nixpkgs#grim nixpkgs#imagemagick -c env WLR_BACKENDS=wayland WLR_WL_OUTPUTS=2 WLR_RENDERER=pixman \
  timeout 30 labwc -C "$dir" -s "$dir/run.sh" >"$dir/labwc.log" 2>&1
red1=$(cat "$dir/WL-1.red" 2>/dev/null || echo 1)
red2=$(cat "$dir/WL-2.red" 2>/dev/null || echo 0)
echo "red on WL-1: $red1, red on WL-2: $red2"
if [ "$(cat "$dir/result" 2>/dev/null)" = ALIVE ] && ! grep -q CRITICAL "$dir/gtklock.log" &&
  awk -v a="$red1" -v b="$red2" 'BEGIN { exit !(a < 0.01 && b > 0.02) }'; then
  echo PASS
else
  echo FAIL
  cat "$dir/gtklock.log" "$dir/labwc.log" 2>/dev/null | tail -20
  exit 1
fi
