# custom1: the labwc desktop

A light stacking desktop on [labwc](https://github.com/labwc/labwc). One import
in `hosts/nixos-desktop/configuration.nix` gives the whole desktop: the login
screen, the session, the panel, the launcher, the lock screen and the
notifications.

The module does not use Home Manager. All config files go to `/etc/xdg`, and
the autostart starts each tool with its own config file. It never collides
with the files that `modules/home/users/radekp/desktop/sway.nix` writes to
`~/.config`.

custom1 replaced Budgie on 2026-12-12. The Budgie modules are still in the
repo as an unused fallback.

## Goal

The goal is the lowest idle RAM for a usable stacking desktop. The target is
about 600 MB. The kernel and the NVIDIA driver alone use about 520 MB, so the
desktop has little room.

| Date       | Idle RAM | Note                                                   |
| ---------- | -------- | ------------------------------------------------------ |
| 2026-12-12 | ~730 MB  | Budgie still imported, Xwayland kept alive by PipeWire |
| 2026-12-12 | not yet  | Budgie off, PipeWire X11 bell off. Expected 670-700 MB |

Measure 1 minute after login. Use the **RAM:** value on the bar. It uses the
htop formula: `MemTotal - MemFree - Buffers - Cached - SReclaimable`.
Close terminals and other apps first.

## Components

| Part           | Program                   | Where                            | Idle cost |
| -------------- | ------------------------- | -------------------------------- | --------- |
| Login          | greetd + tuigreet         | `services.greetd`                | 0 MB      |
| Console colors | kernel palette            | `console.colors`                 | 0 MB      |
| Compositor     | labwc (nixpkgs)           | `/etc/xdg/labwc/rc.xml`          | ~26 MB    |
| Window theme   | labCombine-xbm            | `share/themes`, pinned commit    | 0 MB      |
| Panel          | waybar                    | `/etc/xdg/custom1/waybar.*`      | ~12 MB    |
| Launcher       | fuzzel                    | `/etc/xdg/custom1/fuzzel.ini`    | 0 MB      |
| Power menu     | fuzzel `--dmenu`          | `powerMenu` script               | 0 MB      |
| Notifications  | mako                      | `/etc/xdg/custom1/mako.conf`     | ~1 MB     |
| Lock and idle  | swaylock, swayidle, wlopm | `/etc/xdg/custom1/swaylock.conf` | ~1 MB     |
| Background     | swaybg, one color         | autostart                        | ~1 MB     |
| Polkit agent   | polkit_gnome              | autostart                        | ~6 MB     |
| Network applet | nm-applet                 | systemd user service             | ~8 MB     |

### Keys and mouse

| Input                    | Action                                                  |
| ------------------------ | ------------------------------------------------------- |
| Super (release)          | Open fuzzel                                             |
| Super+Return             | Open foot (`footclient`)                                |
| Super+Escape             | Lock the screen                                         |
| Super+Shift+Arrow        | Move the window to the next monitor                     |
| Super+A                  | Maximize or restore (labwc default)                     |
| Super+Left/Right/Up/Down | Snap to a half of the screen (labwc default)            |
| Alt+Tab                  | Next window (labwc default)                             |
| Alt+F4                   | Close the window (labwc default)                        |
| Left click on desktop    | Nothing. The right and middle click open the root menu. |

The rc.xml starts the `<keyboard>` and `<mouse>` sections with `<default />`,
so all other labwc defaults stay.

### Idle timers

| Time       | Action              |
| ---------- | ------------------- |
| 10 minutes | Lock the screen     |
| 15 minutes | Switch monitors off |
| Suspend    | Lock before sleep   |

## Decisions

- **No Home Manager.** Approach A of the design. Home Manager options such as
  `programs.waybar` would merge with `sway.nix` and break both bars.
- **Xwayland stays on.** Steam needs it. labwc starts it only for X11 apps.
- **PipeWire X11 bell is off.** The module connected to `DISPLAY` and kept
  Xwayland running all the time. This applies to all sessions.
- **NetworkManager lives in the host config.** Only the Budgie module enabled
  it before. The network must not depend on the desktop module.
- **custom1 owns greetd.** The `tuigreet` module import is commented out. Both
  together conflict on the greetd command.

## Known workarounds

- **Monitor positions.** The autostart puts the LG DP-2 at 0,0 and the
  Samsung HDMI-A-1 at x=-1920 with `wlr-randr`. The connector names are
  specific to this machine.
- **Xwayland primary monitor loop.** It is commented out for a test. Start a
  Proton game. If the game offers 1440p, delete the loop. If it does not,
  remove the `#` from the loop line.
- **Launcher logo width.** The Nerd Font logo is wider than its cell. The
  button has a larger right padding, so it does not touch the divider.
- **Console palette.** tuigreet can use only the 16 console colors. The
  palette applies to all text consoles and needs a reboot.

## To do

Sorted by priority. The cost is the idle RAM.

### 1. Broken or missing basics

| Item                | State now                                                  | Recommendation                                                                                                                                                                     | Cost   |
| ------------------- | ---------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------ |
| Lock screen theme   | Works, but black with a plain white ring                   | Set the swaylock colors and font from the labCombine-xbm theme: background `1d1f23`, ring `363840`, key highlight `3f8ee8`, wrong password `f0544c`, text `dddddd`, font Noto Sans | 0 MB   |
| Volume keys         | labwc calls `pactl`, which is not installed                | Add `pulseaudio` to custom1 for `pactl` only. Do not enable the PulseAudio server.                                                                                                 | 0 MB   |
| Bluetooth tray icon | blueman is installed, but labwc does not run XDG autostart | Start `blueman-applet` from the autostart                                                                                                                                          | ~15 MB |
| Screenshots         | `grim` and `slurp` went away with Budgie                   | Bind Print to `grim -g "$(slurp)"` and copy the image with `wl-copy`                                                                                                               | 0 MB   |
| Suspend             | The power menu has no Suspend item                         | Add `systemctl suspend` to `powerMenu`                                                                                                                                             | 0 MB   |

### 2. Things Budgie had

| Item                                 | Recommendation                                                                                                            | Cost  |
| ------------------------------------ | ------------------------------------------------------------------------------------------------------------------------- | ----- |
| Calendar on the clock                | waybar `clock` tooltip with `calendar`                                                                                    | 0 MB  |
| Night light                          | `wlsunset`, started from the autostart                                                                                    | ~3 MB |
| Secret storage                       | Add gnome-keyring back only if an app fails to save a password. `~/.local/share/keyrings/login.keyring` is still on disk. | ~5 MB |
| Monitor settings GUI                 | `wdisplays`, started by hand only when needed                                                                             | 0 MB  |
| Notification history, do-not-disturb | A waybar button that runs `makoctl`                                                                                       | 0 MB  |
| Desktop icons, wallpaper image       | Not planned                                                                                                               | -     |

### 3. Clean-up and polish

| Item                     | Recommendation                                                                                                         |
| ------------------------ | ---------------------------------------------------------------------------------------------------------------------- |
| Icon theme               | dconf still names `Qogir-Dark`, which is gone. Set Adwaita explicitly.                                                 |
| Cursor theme             | Not set. Set Adwaita through `XCURSOR_THEME` and the labwc environment file.                                           |
| Right-click desktop menu | It shows the labwc default menu. Write a short `menu.xml`, or remove the binding.                                      |
| Super+Up and Super+Down  | Open decision. Windows-style Maximize and UnMaximize replace the half-screen snap.                                     |
| Xwayland primary loop    | Finish the Proton game test (see Known workarounds).                                                                   |
| Clipboard history        | `cliphist` (~3 MB). Add it only if you want a history.                                                                 |
| Budgie user data         | Run `rm -r ~/.config/budgie-desktop`, `dconf reset -f /com/solus-project/` and `dconf reset -f /org/buddiesofbudgie/`. |
| Measure idle RAM again   | After the next reboot. Update the table in Goal.                                                                       |

Recommended next step: do the lock screen theme, the volume keys, the
Bluetooth applet, the screenshots, Suspend, the icon theme and the cursor
theme in one change. Together they cost about 15 MB, all for the Bluetooth
applet.
