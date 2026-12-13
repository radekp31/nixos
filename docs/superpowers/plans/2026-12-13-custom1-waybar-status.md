# custom1 waybar status buttons Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Status buttons on the right side of the custom1 waybar. Each button opens a read-only fuzzel list (system, storage, network). The bar gets thin Material Design icons and the labCombine-xbm colors. nm-applet goes away. blueman-applet stays as the pairing agent with no tray icon. gtklock gets the upstream fix for the crash at resume.

**Architecture:** Each list is a `writeShellScript` that prints aligned lines to stdout. A shared `listMenu` script reads stdin and opens `fuzzel --dmenu`. The waybar `on-click` string pipes one into the other (waybar runs `on-click` through `sh -c`). All code stays in the one custom1 module, as the module does now.

**Tech Stack:** NixOS module, waybar 0.16.0, fuzzel 1.15.0, POSIX sh, coreutils, gawk, jq, nmcli, bluetoothctl, nvidia-smi, lm_sensors.

**Spec:** `docs/superpowers/specs/2026-12-13-custom1-waybar-status-design.md`

## Global Constraints

- Branch `light-desktop`. Host `nixos-desktop`. File `modules/system/apps/desktop/custom1/default.nix`.
- No new daemon. The idle RAM must not go up. Each list runs only on a click.
- No command that needs root. No sudo in a script.
- Each external call that can hang (`nvidia-smi`, `bluetoothctl`, `sensors`) runs under `timeout 2`. On failure the line shows `n/a`. The script never exits early (no `set -e`).
- Every binary uses a full Nix store path, as the module does now (`${pkgs.x}/bin/x`). nmcli comes from `config.networking.networkmanager.package`.
- Nix strings have no `\u` escape. Make each icon with `builtins.fromJSON ''"\uXXXX"''` for BMP code points. For code points above U+FFFF use the JSON surrogate pair, for example U+F035B = `"󰍛"`.
- Colors: background `#1d1f23`, text `#dddddd`, border and hover `#363840`, accent `#3f8ee8`, warning `#f0544c`, dim `#888888`.
- Comments follow the module style: they say why, in Simplified Technical English.
- `nix flake check` formatting (alejandra, deadnix, prettier) must pass. Run `nix fmt` before each commit.
- Commit messages in ASD-STE100, imperative, with the Co-Authored-By trailer.
- The user runs `sudo nixos-rebuild switch`. The agent does not run sudo.

## Icons (Nerd Font Material Design, all present on this host)

| Use                 | Code point                |
| ------------------- | ------------------------- |
| memory (system)     | U+F035B                   |
| harddisk (storage)  | U+F02CA                   |
| ethernet            | U+F0200                   |
| wifi                | U+F05A9                   |
| lan disconnect      | U+F0318                   |
| bluetooth on        | U+F00AF                   |
| bluetooth off       | U+F00B2                   |
| bluetooth connected | U+F00B1                   |
| volume low/med/high | U+F057F, U+F0580, U+F057E |
| volume muted        | U+F075F                   |
| bell, bell off      | U+F009A, U+F009B          |
| power               | U+F0425                   |

## Review Focus

1. The NVIDIA driver fails or hangs (after a kernel update): the system list still opens within about 3 s, with `GPU  n/a`.
2. `bluetooth.service` stops or the controller is off: `bluetoothctl` waits for the daemon for ever without a timeout. The network list must still open, with `Bluetooth  n/a` or `off`.
3. The cable is out (no default route, no DNS): the network list shows `Connectivity  none` and `Gateway  none`. It does not show an empty value or a shell error.
4. btrfs subvolumes: five mounts on `/dev/nvme0n1p2` must show as one storage line, not five.
5. A long process name or many failed units: no line is wider than the fuzzel window (`--width 72`). Cut the name at 20 characters.

`check-status.sh` tests items 4 and 5. The scripts use fixed store paths, so a test cannot fake a failed `nvidia-smi` or `bluetoothctl`. Task 1 Step 6 checks items 1, 2 and 3 by a code read and one live test.

---

### Task 1: The three lists and their buttons

**Files:**

- Modify: `modules/system/apps/desktop/custom1/default.nix` (the `let` block near `ramScript`; the `waybar.json` attribute set near line 554)
- Create: `modules/system/apps/desktop/custom1/check-status.sh`

**Interfaces:**

- Produces (let bindings in the module):
  - `listMenu`: `writeShellScript "list-menu"`. Argument `$1` = the prompt. Reads lines on stdin. Runs `fuzzel --dmenu --config=/etc/xdg/custom1/fuzzel.ini --width 72 --lines N --prompt "$1"`, with N = the line count, at least 1, at most 20. Discards the selection.
  - `sysInfo`: `writeShellScript "sys-info"`, no arguments, prints the system list.
  - `diskInfo`: `writeShellScript "disk-info"`, prints the storage list.
  - `netInfo`: `writeShellScript "net-info"`, prints the network list.
- Produces (waybar.json keys): `custom/sys`, `disk`, `network`, `bluetooth`. Each `on-click` = `"${xInfo} | ${listMenu} '<Title>: '"`. Titles: `System: `, `Storage: `, `Network: `. `bluetooth` uses `netInfo`.

**Line format:** `printf '%-12s%s\n' LABEL VALUE`. A continuation row has an empty label.

**List rows (exact labels, in this order):**

- System: `Uptime`, `Load`, `CPU` (use % from two `/proc/stat` samples 0.3 s apart, then `k10temp` `Tctl` °C), `GPU` (name, use %, °C rounded), `VRAM` (`used / total MiB`), `RAM` (the `ramScript` htop formula, `used / total GiB`), `Swap`, `Failed` (`none`, or the unit names of `systemctl --failed` and `systemctl --user --failed`, user units with the prefix `user:`), `Top RAM` (5 rows, process name cut at 20 chars, RSS in GiB with 2 decimals).
- Storage: one row for each source device of `df` (exclude tmpfs, devtmpfs, efivarfs, overlay, squashfs, ramfs). Label = the device base name (`nvme0n1p2`). Value = `USED / SIZE  PCT  MOUNTS`, mounts joined by a space.
- Network: `Connectivity` (`nmcli networking connectivity`). Then, for each connected device except loopback: `Interface` (`name (type)`), `Connection`, `IPv4`, `IPv6`, `Gateway`, `DNS`, `Speed` (`/sys/class/net/DEV/speed` Mb/s), `Traffic` (`down X  up Y`, `numfmt --to=iec`). Missing value = `none`. Then `Bluetooth` (`on`, `off` or `n/a`) and one `Device` row for each connected device, or `none connected`.

**Bar formats:**

- `custom/sys`: `exec = ramScript`, `interval = 2`, `format = "<memory> {}"`, `tooltip = false`. Replaces `custom/ram`.
- `disk`: `path = "/"`, `interval = 30`, `format = "<harddisk> {percentage_used}%"`, `states.warning = 90`, `tooltip = false`.
- `network`: `format-ethernet = "<ethernet>"`, `format-wifi = "<wifi> {essid}"`, `format-disconnected = "<lan disconnect>"`, `tooltip = false`.
- `bluetooth`: `format-on = "<bt on>"`, `format-off = "<bt off>"`, `format-disabled = "<bt off>"`, `format-connected = "<bt connected>"`, `tooltip = false`.
- `modules-right = ["tray" "custom/sys" "disk" "network" "bluetooth" "pulseaudio" "custom/notification" "custom/power"]`.

- [ ] **Step 1: Write the failing check `check-status.sh`**

The script builds `waybar.json`, reads the `on-click` of each key, runs the part before `|`, and checks the output. It exits non-zero on the first failure.

```sh
#!/usr/bin/env bash
# Checks the custom1 status lists on the running host. Run from the repo root.
set -u
json=$(nix build --no-link --print-out-paths \
  '.#nixosConfigurations.nixos-desktop.config.environment.etc."xdg/custom1/waybar.json".source') || exit 1
fail() { echo "FAIL: $*"; exit 1; }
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
echo PASS
```

- [ ] **Step 2: Run the check and see it fail**

Run: `bash modules/system/apps/desktop/custom1/check-status.sh`
Expected: `FAIL: custom/sys: no script in on-click`

- [ ] **Step 3: Add `listMenu`, `sysInfo`, `diskInfo`, `netInfo` and the four bar entries**

Put the scripts in the `let` block after `ramScript`. Give each one a comment that says what it shows and why it has the timeouts. Remove `custom/ram`.

- [ ] **Step 4: Run the check and see it pass**

Run: `git add -N modules/system/apps/desktop/custom1/check-status.sh && bash modules/system/apps/desktop/custom1/check-status.sh`
Expected: the three lists, then `PASS`.

- [ ] **Step 5: Build the system**

Run: `nix build --no-link .#nixosConfigurations.nixos-desktop.config.system.build.toplevel`
Expected: exit 0.

- [ ] **Step 6: Check the failure paths by hand (Review Focus 1-3)**

- Read each built script with `cat`. Confirm that each `nvidia-smi`, `bluetoothctl` and `sensors` call has `timeout 2` and an `n/a` fallback.
- Confirm in the network script that an empty gateway, DNS or address prints `none`.
- Live test: ask the user to run `sudo systemctl stop bluetooth`. Run the network script. Ask the user to run `sudo systemctl start bluetooth`.

Expected: each call has a timeout and a fallback. With bluetooth stopped, the network list prints `Bluetooth  n/a` in under 3 s.

- [ ] **Step 7: Format and commit**

```bash
nix fmt
git add modules/system/apps/desktop/custom1/default.nix modules/system/apps/desktop/custom1/check-status.sh
git commit -m "Add status lists for the system, the storage and the network to waybar

A click on the RAM, disk, network or Bluetooth item opens a fuzzel list.
The lists show the system health for an administrator. They use no daemon.
check-status.sh checks the lists on the running host.

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 2: The look, the applets and the docs

**Files:**

- Modify: `modules/system/apps/desktop/custom1/default.nix` (`bell`, `bellSlash`; `custom/power`; `pulseaudio`; `waybar.css`; `mako.conf`; `programs.nm-applet.enable`; `programs.dconf.profiles.user.databases`)
- Modify: `modules/system/apps/desktop/custom1/README.md`
- Add: `docs/superpowers/specs/2026-12-13-custom1-waybar-status-design.md`, `docs/superpowers/plans/2026-12-13-custom1-waybar-status.md`

**Interfaces:**

- Consumes: the waybar keys from Task 1 (`custom/sys`, `disk`, `network`, `bluetooth`).

- [ ] **Step 1: Write the failing check**

Run:

```sh
json=$(nix build --no-link --print-out-paths '.#nixosConfigurations.nixos-desktop.config.environment.etc."xdg/custom1/waybar.css".source')
grep -q 'background: #1d1f23' "$json" && grep -q '#disk.warning' "$json" \
  && ! nix eval .#nixosConfigurations.nixos-desktop.config.programs.nm-applet.enable | grep -q true \
  && nix eval --json '.#nixosConfigurations.nixos-desktop.config.programs.dconf.profiles.user.databases' | grep -q '!StatusNotifierItem' \
  && echo PASS || echo FAIL
```

Expected: `FAIL`.

- [ ] **Step 2: Make the changes**

- `bell`, `bellSlash`: U+F009A, U+F009B.
- `custom/power` format: U+F0425.
- `pulseaudio`: `format = "{icon} {volume}%"`, `format-muted = "<muted>"`, `format-icons.default = [low med high]`, keep `on-click`.
- `waybar.css`: `window#waybar { background: #1d1f23; color: #dddddd; border-top: 1px solid #363840; }`. Add `#custom-sys`, `#disk`, `#bluetooth` to the padding rule; remove `#custom-ram`. Hover on each right-side module and the active taskbar button: background `#363840`. `#disk.warning, #network.disconnected { color: #f0544c; }`. `#bluetooth.off, #bluetooth.disabled { color: #888888; }`. Keep the `* {}` rule (border none) and set the top border on `window#waybar` after it.
- `mako.conf`: `background-color=#1d1f23`, `border-color=#363840`, `text-color=#dddddd`. Update its comment.
- Remove `programs.nm-applet.enable = true;` and its comment. Keep the `blueman-applet` autostart line. Add a second entry to `programs.dconf.profiles.user.databases`: `settings."org/blueman/general".plugin-list = ["!StatusNotifierItem"]`, no lock (the user database has no `plugin-list`). Comment: the applet stays as the pairing agent; the plugin draws the old tray icon.
- README: Components table: remove the nm-applet row, change the blueman row to "pairing agent, no tray icon", add a "Status lists" row (`waybar` custom/sys, disk, network, bluetooth; `listMenu` and the three info scripts; 0 MB). Keys and mouse: one row for each new click. Decisions: nm-applet went away (old icon, 8 MB); blueman-applet stays hidden because it is the pairing agent (user choice A, 2026-12-13). Goal table: add a row "2026-12-13, not yet, nm-applet removed, expected about 8 MB less". Mention `check-status.sh`.

- [ ] **Step 3: Run the check and see it pass**

Run: the Step 1 command. Expected: `PASS`. Then `bash modules/system/apps/desktop/custom1/check-status.sh` again. Expected: `PASS`.

- [ ] **Step 4: Build, format and run the flake check**

Run: `nix fmt && nix build --no-link .#nixosConfigurations.nixos-desktop.config.system.build.toplevel && nix flake check`
Expected: exit 0.

- [ ] **Step 5: Commit**

```bash
git add modules/system/apps/desktop/custom1/default.nix modules/system/apps/desktop/custom1/README.md docs/superpowers
git commit -m "Use the labCombine colors and flat icons on waybar and hide the applets

The bar and mako use the labCombine-xbm colors. All bar items use the
Material Design icons of the Nerd Font. nm-applet is removed. It saves
about 8 MB of idle RAM. blueman-applet stays as the pairing agent, but it
shows no tray icon.

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

- [ ] **Step 6: Ask the user to apply and test**

The user runs `sudo nixos-rebuild switch --flake /etc/nixos#nixos-desktop`, then logs out and in. The user checks: each click opens its list, the icons show, the colors match the window frames, the tray has no network or Bluetooth icon, `pgrep -f blueman-applet` finds the applet, and `journalctl --user -b | grep -i blueman` shows no error.

---

### Task 3: gtklock crash when the monitors go away (resume)

**Files:**

- Modify: `modules/system/apps/desktop/custom1/default.nix` (`programs.gtklock`)
- Create: `modules/system/apps/desktop/custom1/check-lock-hotplug.sh`
- Modify: `modules/system/apps/desktop/custom1/README.md` (Known workarounds)

**Interfaces:** none with Tasks 1 and 2.

**Root cause (confirmed):** gtklock 4.0.0 `monitors_removed` (`src/source.c:96-108`) reads slot 1 of the window array with no length check. After the first window is freed, the slot holds a stale pointer. Upstream fix: commit `ae43dc2df2`.

- [ ] **Step 1: Write the failing check `check-lock-hotplug.sh`**

The script builds `config.programs.gtklock.package` and `environment.etc."gtklock/config.ini".source` of `nixos-desktop`. It writes a copy of the config with `monitor-priority=WL-2`. It starts a nested labwc (`WLR_BACKENDS=wayland WLR_WL_OUTPUTS=2 WLR_RENDERER=pixman`, an empty `rc.xml` in a temp `-C` dir, `timeout 30`). Inside, it starts gtklock with that config, waits 1.5 s, then runs `wlr-randr --output WL-1 --off`, `wlr-randr --output WL-2 --off`, `wlr-randr --output WL-1 --on --output WL-2 --on`, with 0.5 s between them. Then it tests `kill -0` on gtklock. It prints `PASS` when gtklock is alive and the log has no `CRITICAL`. Else it prints `FAIL` and exits 1. Tools come from `nix shell nixpkgs#wlr-randr`. A working version of this test is in `/tmp/claude-1000/-etc-nixos/53f649ee-174a-43b5-bd02-9ccc49bd5f98/scratchpad/locktest/hotplug.sh`. Note: the nested labwc opens a small window on the screen for about 5 s.

- [ ] **Step 2: Run it and see it fail**

Run: `bash modules/system/apps/desktop/custom1/check-lock-hotplug.sh`
Expected: `FAIL`, and the log shows `gtk_revealer_set_reveal_child: assertion 'GTK_IS_REVEALER (revealer)' failed`.

- [ ] **Step 3: Add the patch**

In `programs.gtklock`, set:

```nix
# WORKAROUND: gtklock 4.0.0 crashes when the focused monitor goes away last,
# for example at resume. Upstream fixed it in v5. The powerbar module is
# 4.0.0, so this adds only the fix. Remove this when nixpkgs has gtklock 5.
package = pkgs.gtklock.overrideAttrs (old: {
  patches = (old.patches or []) ++ [
    (pkgs.fetchpatch {
      url = "https://github.com/jovanlanik/gtklock/commit/ae43dc2df2.patch";
      hash = "sha256-Bv+YURLoWdL1VmyzqNU46dbmD06CWtQJ00mAKd3juxs=";
    })
  ];
});
```

Check first that `programs.gtklock.package` exists as an option (`nix eval .#nixosConfigurations.nixos-desktop.options.programs.gtklock.package.type.name`). If not, stop and report BLOCKED.

- [ ] **Step 4: Run the check and see it pass**

Run: `bash modules/system/apps/desktop/custom1/check-lock-hotplug.sh`
Expected: `PASS`.

- [ ] **Step 5: README and build**

Known workarounds: add "gtklock patch" (cause, commit, remove when gtklock 5 is in nixpkgs, the card can move to the first monitor that comes back). Run `nix fmt && nix build --no-link .#nixosConfigurations.nixos-desktop.config.system.build.toplevel`. Expected: exit 0.

- [ ] **Step 6: Commit**

```bash
git add modules/system/apps/desktop/custom1/default.nix modules/system/apps/desktop/custom1/check-lock-hotplug.sh modules/system/apps/desktop/custom1/README.md
git commit -m "Patch gtklock to stop the crash when the monitors go away at resume

At resume, NVIDIA removes both monitors. gtklock 4.0.0 then read a freed
window and crashed, and the screen stayed locked. Add the upstream fix
ae43dc2df2. check-lock-hotplug.sh reproduces the fault in a nested labwc.

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```
