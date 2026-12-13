# custom1 waybar: status buttons with admin lists

Date: 2026-12-13. Branch: `light-desktop`. Size: small change.
File: `modules/system/apps/desktop/custom1/default.nix`, and its `README.md`.

## Intent

The user wants one quick place to see the overall health of the system as
an administrator. The right side of the bar gets status buttons. A click on a
button opens a read-only fuzzel list, the same model as the bell button.
The old applet icons go away. The style is simple, light and modern, in the
labCombine-xbm colors.

## Goals

- Status buttons for system, storage, network and Bluetooth, with thin
  Material Design icons from the Nerd Font.
- A click opens a fuzzel `--dmenu` list for that area. Escape closes it.
- Remove nm-applet. This saves about 8 MB of idle RAM.
- Keep blueman-applet as the pairing agent, but hide its tray icon with a
  dconf default: `org/blueman/general/plugin-list = ["!StatusNotifierItem"]`.
  The user chose this on 2026-12-13 (option A).
- Fix the gtklock crash at resume (see below).
- The bar uses the labCombine-xbm colors.

## Non-goals

- No live update in the lists. Each list is a snapshot at the click.
- No "Settings" lines in the lists yet. The user may add them later.
- No data that needs root (btrfs error counters, SMART).
- No new daemon. The idle cost of the lists is 0 MB.

## Anti-goals

- A higher idle RAM than now.
- A list that the user must scroll for the main facts.

## Approaches

- **A. One button for each area (chosen by the user).** Each button opens
  the list for its area. The system list is the overall health view.
- B. One admin button with one long list. Rejected: the list is long, and
  fuzzel cannot jump to a section.
- Rich hover tooltips and eww panels were rejected earlier. The user wants
  a button with a script, as for the launcher and the bell.

## Bar layout (right side)

```
[tray] [󰍛 2.10G] [󰋊 39%] [󰈀] [󰂯] [󰕾 40%] [󰂚] [󰐥]
```

| Item      | Waybar module                   | Bar content                                                     | Click                   |
| --------- | ------------------------------- | --------------------------------------------------------------- | ----------------------- |
| System    | `custom/sys` (was `custom/ram`) | memory icon + the RAM value of `ramScript`, every 2 s           | system list             |
| Storage   | `disk` (native), path `/`       | disk icon + used percent, every 30 s                            | storage list            |
| Network   | `network` (native)              | ethernet icon, Wi-Fi icon + ESSID, or a crossed icon            | network list            |
| Bluetooth | `bluetooth` (native)            | off, on, or connected icon                                      | network list            |
| Volume    | `pulseaudio`                    | volume icon + percent, muted icon                               | pavucontrol (no change) |
| Bell      | `custom/notification`           | Material bell and crossed bell (replace the FontAwesome glyphs) | no change               |
| Power     | `custom/power`                  | Material power icon (replaces ⏻)                                | no change               |

The NixOS launcher logo stays.

## List content

All lists use two aligned columns (fuzzel uses JetBrains Mono).

- **System:** uptime, load, CPU use and temperature, GPU use, temperature
  and VRAM (`nvidia-smi`), RAM (htop formula) and swap, failed systemd
  units (system and user, the names or "none"), the top 5 processes by RAM.
- **Storage:** one line for each real block device: the mount points, used,
  size and percent. btrfs subvolumes on one partition show as one line.
- **Network:** interface, state, IPv4 and IPv6 addresses, gateway, DNS,
  link speed, traffic since boot, NetworkManager connectivity state. Then
  Bluetooth: powered or not, and the connected devices.

## Colors

- Bar: background `#1d1f23`, text `#dddddd`, a 1 px top border `#363840`.
- Hover and the active taskbar button: background `#363840`.
- Warning (disk over 90%, network down): `#f0544c`. Bluetooth off: `#888888`.
- My call: mako changes to `#1d1f23` and `#363840` too. Its comment says it
  matches the bar.

## Risks and trade-offs

- **Not tested yet:** blueman-applet must run with no tray icon. Verify after
  the switch.
- **Suboptimal:** nm-applet is also the agent for Wi-Fi and VPN passwords.
  This host uses Ethernet only, so the effect is small.
- **Suboptimal:** the lists do not update live.

## gtklock crash at resume

At resume, NVIDIA removes both monitors. gtklock 4.0.0 frees the first window,
then reads the freed window in `monitors_removed` (`src/source.c:96-108`). It
crashes, and labwc keeps the screen locked for good. The journal of
2026-12-13 17:40:11 shows the assertion `GTK_IS_REVEALER` and SIGSEGV.
Upstream commit `ae43dc2df2` fixes it (in v5.0.x). Fix: add that commit as a
patch to gtklock 4.0.0. Do not upgrade to v5: the powerbar module is 4.0.0.
A nested labwc test reproduces the crash and shows the fix.
**Suboptimal:** after the monitors return, the card shows on the first monitor
that comes back, not always on DP-2. Input still works.

## Not in scope yet

- The gtklock idle input fault. Nested labwc does not reproduce it. It waits
  for the user's description.

## Left to the builder

- The exact Nerd Font code points.
- The CPU temperature sensor name (read `sensors -j` on this host).
- The README update: components, keys and mouse, decisions, idle RAM.
