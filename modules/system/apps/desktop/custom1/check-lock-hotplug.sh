#!/usr/bin/env bash
# Reproduces the gtklock problems at resume: NVIDIA removes both monitors and
# gives them back one at a time. Run from the repo root in a Wayland session.
# The test runs a labwc with the wlroots headless backend. It opens no window.
# Scenario both: HEADLESS-1 returns first, then HEADLESS-2, the priority
# monitor. The test types "abc". The card (red) and the dots (blue) must show
# on HEADLESS-2 only.
# Scenario one: only HEADLESS-1 returns. The card and the dots must show on
# HEADLESS-1, because the card goes where the keyboard is.
# Prints PASS when gtklock survives and both scenarios pass. Else prints FAIL.
set -u
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
host='.#nixosConfigurations.nixos-desktop.config'
gtklock=$(nix build --no-link --print-out-paths "$host.programs.gtklock.package")/bin/gtklock || exit 1
conf=$(nix build --no-link --print-out-paths "$host.environment.etc.\"xdg/gtklock/config.ini\".source") || exit 1
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
# The outputs are HEADLESS-1 and HEADLESS-2, so the copy moves the priority there.
sed 's/^monitor-priority=.*/monitor-priority=HEADLESS-2/' "$conf" >"$dir/gtklock.ini"
if ! grep -q '^monitor-priority=HEADLESS-2$' "$dir/gtklock.ini"; then
  echo "FAIL: no monitor-priority line in the gtklock config"
  exit 1
fi
# A red card on a black window shows which output has the card. Blue text in
# the password box shows which output got the typed keys.
cat >"$dir/test.css" <<'CSS'
window { background: #000000; background-image: none; }
#card { background-color: #ff0000; }
#clock-label, #date-label, label { color: #000000; }
#input-field { background: #000000; background-image: none; color: #0000ff; caret-color: #000000; }
CSS
sed -i "s|^style=.*|style=$dir/test.css|" "$dir/gtklock.ini"
if ! grep -q "^style=$dir/test.css\$" "$dir/gtklock.ini"; then
  echo "FAIL: no style line in the gtklock config"
  exit 1
fi
echo '<?xml version="1.0"?><labwc_config></labwc_config>' >"$dir/rc.xml"
# An output that comes back needs its position, or it overlaps the other one.
# The argument is the scenario name. The script writes the results to $dir/$1.
cat >"$dir/run.sh" <<RUN
#!/bin/sh
d=$dir/\$1
mkdir -p \$d
$gtklock -c $dir/gtklock.ini >\$d/gtklock.log 2>&1 &
pid=\$!
sleep 1.5
wlr-randr --output HEADLESS-1 --off; sleep 0.5
wlr-randr --output HEADLESS-2 --off; sleep 0.5
wlr-randr --output HEADLESS-1 --on --pos 1280,0; sleep 0.5
[ \$1 = both ] && { wlr-randr --output HEADLESS-2 --on --pos 0,0; sleep 1; }
wtype abc; sleep 0.5
for o in HEADLESS-1 HEADLESS-2; do
  grim -o \$o \$d/\$o.png
  magick \$d/\$o.png -format '%[fx:mean.r-mean.g]' info: >\$d/\$o.red
  magick \$d/\$o.png -format '%[fx:mean.b-mean.g]' info: >\$d/\$o.blue
done
if kill -0 \$pid 2>/dev/null; then echo ALIVE >\$d/result; kill \$pid; else echo CRASHED >\$d/result; fi
labwc --exit
RUN
chmod +x "$dir/run.sh"
run_scenario() {
  nix shell nixpkgs#labwc nixpkgs#wlr-randr nixpkgs#grim nixpkgs#imagemagick nixpkgs#wtype -c env WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=2 WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 \
    timeout 30 labwc -C "$dir" -s "$dir/run.sh $1" >"$dir/labwc.log" 2>&1
}
status=0
for s in both one; do
  run_scenario $s
  # The labwc sometimes dies before the first screenshot. Run it once more.
  [ -s "$dir/$s/result" ] || run_scenario $s
  val() { v=$(cat "$dir/$s/$1" 2>/dev/null); echo "${v:-$2}"; }
  red1=$(val HEADLESS-1.red 0) red2=$(val HEADLESS-2.red 0) blue1=$(val HEADLESS-1.blue 0) blue2=$(val HEADLESS-2.blue 0)
  echo "scenario $s: red on HEADLESS-1: $red1, on HEADLESS-2: $red2. blue on HEADLESS-1: $blue1, on HEADLESS-2: $blue2"
  if [ "$s" = both ]; then
    # The card and the dots must be on HEADLESS-2 only.
    expect="a < 0.01 && b > 0.02 && d > 0.0003"
  else
    # The card and the dots must be on HEADLESS-1. HEADLESS-2 is off, so it has no screenshot.
    expect="a > 0.02 && c > 0.0003"
  fi
  if [ "$(cat "$dir/$s/result" 2>/dev/null)" = ALIVE ] && ! grep -q CRITICAL "$dir/$s/gtklock.log" &&
    awk -v a="$red1" -v b="$red2" -v c="$blue1" -v d="$blue2" "BEGIN { exit !($expect) }"; then
    echo "scenario $s: ok"
  else
    echo "scenario $s: failed"
    tail -20 "$dir/$s/gtklock.log" "$dir/labwc.log" 2>/dev/null
    status=1
  fi
done
if [ $status = 0 ]; then echo PASS; else echo FAIL; fi
exit $status
