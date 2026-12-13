#!/usr/bin/env bash
# Reproduces the gtklock crash at resume: NVIDIA removes both monitors.
# Run from the repo root in a Wayland session. A nested labwc opens a small
# window for about 5 s. Prints PASS when gtklock survives, else FAIL.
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
echo '<?xml version="1.0"?><labwc_config></labwc_config>' >"$dir/rc.xml"
cat >"$dir/run.sh" <<RUN
#!/bin/sh
$gtklock -c $dir/gtklock.ini >$dir/gtklock.log 2>&1 &
pid=\$!
sleep 1.5
wlr-randr --output WL-1 --off; sleep 0.5
wlr-randr --output WL-2 --off; sleep 0.5
wlr-randr --output WL-1 --on --output WL-2 --on; sleep 1
if kill -0 \$pid 2>/dev/null; then echo ALIVE >$dir/result; kill \$pid; else echo CRASHED >$dir/result; fi
labwc --exit
RUN
chmod +x "$dir/run.sh"
nix shell nixpkgs#labwc nixpkgs#wlr-randr -c env WLR_BACKENDS=wayland WLR_WL_OUTPUTS=2 WLR_RENDERER=pixman \
  timeout 30 labwc -C "$dir" -s "$dir/run.sh" >"$dir/labwc.log" 2>&1
if [ "$(cat "$dir/result" 2>/dev/null)" = ALIVE ] && ! grep -q CRITICAL "$dir/gtklock.log"; then
  echo PASS
else
  echo FAIL
  cat "$dir/gtklock.log" "$dir/labwc.log" 2>/dev/null | tail -20
  exit 1
fi
