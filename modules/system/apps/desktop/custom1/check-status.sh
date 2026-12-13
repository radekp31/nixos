#!/usr/bin/env bash
# Checks the custom1 status lists on the running host. Run from the repo root.
set -u
json=$(nix build --no-link --print-out-paths \
  '.#nixosConfigurations.nixos-desktop.config.environment.etc."xdg/custom1/waybar.json".source') || exit 1
fail() { echo "FAIL: $*" >&2; exit 1; }
run() { cmd=$(jq -r --arg k "$1" '.[$k]["on-click"]' "$json"); info=${cmd%% | *}
  [ -x "$info" ] || fail "$1: no script in on-click"
  s=$(date +%s%N); out=$("$info"); ms=$(( ($(date +%s%N) - s) / 1000000 ))
  [ "$ms" -lt 4000 ] || fail "$1: took $ms ms"
  printf '%s\n' "$out" | awk 'length > 72 {exit 1}' || fail "$1: a line is wider than 72"
  printf '%s\n' "$out"; }
sys=$(run custom/sys) || exit 1
for l in Uptime Load CPU GPU VRAM RAM Swap Failed 'Top RAM'; do
  grep -q "^$l " <<<"$sys" || fail "system: no $l row"; done
[ "$(grep -c '^Top RAM\|^            ' <<<"$sys")" -ge 5 ] || fail "system: fewer than 5 process rows"
disk=$(run disk) || exit 1
[ "$(grep -c '^nvme0n1p2 ' <<<"$disk")" -eq 1 ] || fail "storage: nvme0n1p2 is not one row"
grep -q ' /boot$' <<<"$disk" || fail "storage: no /boot"
net=$(run network) || exit 1
for l in Connectivity Interface IPv4 Gateway DNS Speed Traffic Bluetooth; do
  grep -q "^$l " <<<"$net" || fail "network: no $l row"; done
[ "$(jq -r '.bluetooth["on-click"]' "$json")" = "$(jq -r '.network["on-click"]' "$json")" ] || fail "bluetooth click differs"
printf '%s\n\n' "$sys" "$disk" "$net"
echo PASS
