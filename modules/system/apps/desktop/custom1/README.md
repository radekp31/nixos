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

| Date       | Idle RAM | Note                                                                                     |
| ---------- | -------- | ---------------------------------------------------------------------------------------- |
| 2026-12-12 | ~730 MB  | Budgie still imported, Xwayland kept alive by PipeWire                                   |
| 2026-12-12 | not yet  | Budgie off, PipeWire X11 bell off. Expected 670-700 MB, wallpaper added (+20-25 MB est.) |
| 2026-12-13 | not yet  | nm-applet removed, expected about 8 MB less                                              |

Measure 1 minute after login. Use the memory value on the bar (the chip icon). It uses the
htop formula: `MemTotal - MemFree - Buffers - Cached - SReclaimable`.
Close terminals and other apps first.

## Components

| Part                | Program                                              | Where                                                         | Idle cost            |
| ------------------- | ---------------------------------------------------- | ------------------------------------------------------------- | -------------------- |
| Login               | greetd + tuigreet (bullets for the password)         | `services.greetd`                                             | 0 MB                 |
| Console colors      | kernel palette                                       | `console.colors`                                              | 0 MB                 |
| Compositor          | labwc (nixpkgs)                                      | `/etc/xdg/labwc/rc.xml`                                       | ~26 MB               |
| Window theme        | labCombine-xbm                                       | `share/themes`, pinned commit                                 | 0 MB                 |
| Panel               | waybar                                               | `/etc/xdg/custom1/waybar.*`                                   | ~12 MB               |
| Launcher            | fuzzel                                               | `/etc/xdg/custom1/fuzzel.ini`                                 | 0 MB                 |
| Power menu          | fuzzel `--dmenu`                                     | `powerMenu` script (Lock, Suspend, Logout, Reboot, Power off) | 0 MB                 |
| Notifications       | mako                                                 | `/etc/xdg/custom1/mako.conf`                                  | ~1 MB                |
| Lock and idle       | gtklock + powerbar module, swayidle, wlopm           | `/etc/xdg/gtklock/config.ini`                                 | 0 MB                 |
| Background          | swaybg, NixOS wallpaper (same as the lock screen)    | autostart                                                     | ~20-25 MB (estimate) |
| Polkit agent        | polkit_gnome                                         | autostart                                                     | ~6 MB                |
| Bluetooth applet    | blueman-applet (pairing agent, no tray icon)         | autostart, dconf default                                      | ~15 MB               |
| Calendar            | gsimplecal, opened by a click on the clock           | `waybar.json`, `rc.xml` window rule                           | 0 MB                 |
| Notification button | waybar `custom/notification`, fuzzel menu, `makoctl` | `waybar.json`, `notifyMenu` script, `mako.conf`               | 0 MB                 |
| Status lists        | waybar `custom/sys`, `disk`, `network`, `bluetooth`  | `listMenu` and the three info scripts                         | 0 MB                 |
| Monitor GUI         | wdisplays, started by hand                           | `systemPackages`                                              | 0 MB                 |

### Keys and mouse

| Input                       | Action                                                                 |
| --------------------------- | ---------------------------------------------------------------------- |
| Super (release)             | Open fuzzel                                                            |
| Super+Return                | Open foot (`footclient`)                                               |
| Super+Escape                | Lock the screen                                                        |
| Super+Shift+Arrow           | Move the window to the next monitor                                    |
| Super+A                     | Maximize or restore (labwc default)                                    |
| Super+Left/Right/Up/Down    | Snap to a half of the screen (labwc default)                           |
| Alt+Tab                     | Next window (labwc default)                                            |
| Alt+F4                      | Close the window (labwc default)                                       |
| Print                       | Select an area, copy the PNG to the clipboard                          |
| Volume keys                 | Raise, lower, mute with `wpctl` (5% steps, 100% maximum)               |
| Click outside a fuzzel menu | Close the menu (a window or the desktop)                               |
| Left click on desktop       | Close fuzzel, if open. The right and middle click open the root menu.  |
| Left click on the bell      | Open the notification menu (do-not-disturb and the last notifications) |
| Right click on the bell     | Show the last notification again                                       |
| Left click on the clock     | Open or close the calendar                                             |
| Left click on RAM           | Open the system list (uptime, load, CPU, GPU, RAM, top processes)      |
| Left click on the disk      | Open the storage list (one line for each file system)                  |
| Left click on network       | Open the network list (all devices, address, gateway, DNS, Bluetooth)  |
| Left click on Bluetooth     | Open the same network list                                             |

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
- **Volume keys use wpctl, not pactl.** The labwc default keybinds call
  `pactl`. The package for `pactl` brings a second sound server binary and
  an autospawn risk. `wpctl` comes with WirePlumber, which is already
  installed.
- **The icon and cursor theme use a dconf lock.** The user dconf database
  names `Qogir-Dark`, and that theme is gone. A system default cannot
  override a user value, but a lock can. The trade-off: a GUI cannot change
  these two keys.
- **gtklock replaces swaylock.** gtklock shows a traditional card with a
  password box that shows one dot for each character. swaylock has only a
  ring. The card hides when idle, and a power bar gives Suspend, Reboot and
  Power off. gtklock runs only while the screen is locked, so the idle cost is
  0 MB. The user name on the card is static, because this host has no
  AccountsService.
- **The desktop shows a wallpaper image.** It costs about 20-25 MB of idle
  RAM (one decoded buffer for each monitor), and possibly the same in VRAM.
  The user chose it on 2026-12-12. Use `-c` only to get the RAM back.
- **The wallpaper is upscaled.** The original
  `extra/wallpapers/23970563-nixos-wallpapers.png` is 1920x1080. The
  2560x1440 copy came from `realesrgan-ncnn-vulkan -n realesrgan-x4plus`
  (4x), then a Lanczos resize to 2560x1440 and `oxipng`. The anime model drew
  dark halos on the edges.
- **The calendar has its own GTK3 theme.** The waybar click sets
  `GTK_THEME=labCombine-xbm` for gsimplecal only. The theme is a GTK3 folder
  inside the labCombine-xbm folder. Other GTK apps keep Adwaita.
- **nm-applet is removed.** It showed an old icon and used about 8 MB. The
  network item of waybar shows the state. A click opens the network list.
  Use `nmcli` or `nmtui` to join a network.
- **blueman-applet stays, without a tray icon.** It is the Bluetooth pairing
  agent, so a device cannot pair without it (user choice A, 2026-12-13). The
  dconf default `org/blueman/general/plugin-list = ["!StatusNotifierItem"]`
  turns off the tray icon. It has no lock, so the blueman GUI can change it.
- **The status lists run only on a click.** Each list is a script that
  `listMenu` shows in fuzzel. No daemon runs, so the idle cost is 0 MB. Every
  external call that can hang runs under `timeout 2`. A failed call shows
  `n/a`.
- **The bar and mako use the labCombine-xbm colors.** The icons are the
  Material Design icons of the Nerd Font.
- **The status icons are white, and only an alarm uses yellow or red.** The
  icon and the value keep the bar text color in the normal state. Yellow
  means warning and red means critical. Then the icon and the value take the
  state color. RAM warns at 75 % and is critical at 90 %. The disk warns at
  80 % and is critical at 90 %. The `custom/sys` module has no states in
  waybar, so `ramScript` prints JSON with a `class` for the state. A muted
  volume, a Bluetooth that is off and a disabled network are grey. A network
  without a link is red. Do not disturb shows a yellow bell. The power
  button turns red on hover. The user rejected colored icons on 2026-12-13.
- **The fuzzel lists have an accent color.** `listMenu` takes the accent as
  its second argument. It sets the border, the prompt, the matches and the
  selection. The system list is magenta (`c678dd`), the storage list is
  cyan (`56b6c2`), and the network list is green (`98c379`). The launcher,
  the power menu and the bell menu use the blue accent (`3f8ee8`) of
  `fuzzel.ini`. The selection text and the matches in the selection are
  dark (`1d1f23`), because white is not readable on the light accents.
- **custom1 owns greetd.** The `tuigreet` module import is commented out. Both
  together conflict on the greetd command.

## Known workarounds

- **Monitor positions.** The autostart puts the Samsung HDMI-A-1 at 0,0 and
  the LG DP-2 at 1920,0 with `wlr-randr`. This follows the physical order. Do
  not use negative positions, because X11 rejects them. The connector names
  are specific to this machine.
- **Xwayland primary monitor loop.** The loop is on. It sets DP-2 as the
  primary monitor in Xwayland, so Proton games offer 1440p. Without it, games
  pick HDMI-A-1 (1080p). It runs after the `wlr-randr` line in one subshell.
  Polling every 3 s is suboptimal, because Xwayland has no start event.
- **Fuzzel closes on a click away.** The fuzzel config sets
  `keyboard-focus=on-demand`, so a click on another window takes the keyboard
  focus and fuzzel exits. A click on the desktop does not take the keyboard
  focus. The Root left press in `rc.xml` runs `pkill -x fuzzel` instead. The
  fuzzel binary is not wrapped, so `-x` matches it.
- **Launcher logo width.** The Nerd Font logo is wider than its cell. The
  button has a larger right padding, so it does not touch the divider.
- **Lock wrapper.** `gtklock -d` forks before the lock is active, so a
  suspend can start before the screen is locked. The `lockCmd` script starts
  gtklock with `-L`. gtklock runs that command after the lock is active, and
  the script exits then. swayidle and the key bind wait for the lock, as they
  did with `swaylock -f`.
- **gtklock patch.** gtklock 4.0.0 reads a freed window in
  `monitors_removed`. At resume NVIDIA removes both monitors, so gtklock
  crashed and the screen stayed locked. The package adds the upstream commit
  `ae43dc2df2`. Remove the patch when nixpkgs has gtklock 5. A second patch,
  `gtklock-priority-on-hotplug.patch`, fixes the typing at resume. labwc
  gives the keyboard to the first lock surface that maps, and it moves the
  keyboard only when that surface goes away. At resume the Samsung maps first
  and the LG maps much later. The card is the only password box, so the card
  follows the keyboard. Then gtklock builds the window of the Samsung again
  once, so labwc gives the keyboard to DP-2. Workaround, complex: the other
  monitor flashes black for a moment. If the move fails, the card stays where
  the keys are, and typing works. The patch allows two rebuilds for each
  monitors-changed signal, so it cannot loop. With several priority monitors,
  it picks the first one by display index.
- **Console palette.** tuigreet can use only the 16 console colors. The
  palette applies to all text consoles and needs a reboot.

## To do

Sorted by priority. The cost is the idle RAM.

### 1. Things Budgie had

| Item           | Recommendation                                                                                                            | Cost  |
| -------------- | ------------------------------------------------------------------------------------------------------------------------- | ----- |
| Night light    | `wlsunset`, started from the autostart                                                                                    | ~3 MB |
| Secret storage | Add gnome-keyring back only if an app fails to save a password. `~/.local/share/keyrings/login.keyring` is still on disk. | ~5 MB |
| Desktop icons  | Not planned                                                                                                               | -     |

### 2. Clean-up and polish

| Item                                       | Recommendation                                                                                                                                                                                                                                   |
| ------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Right-click desktop menu                   | It shows the labwc default menu. Write a short `menu.xml`, or remove the binding.                                                                                                                                                                |
| Super+Up and Super+Down                    | Open decision. Windows-style Maximize and UnMaximize replace the half-screen snap.                                                                                                                                                               |
| Clipboard history                          | `cliphist` (~3 MB). Add it only if you want a history.                                                                                                                                                                                           |
| Budgie user data                           | Run `rm -r ~/.config/budgie-desktop`, `dconf reset -f /com/solus-project/` and `dconf reset -f /org/buddiesofbudgie/`.                                                                                                                           |
| Lock screen drops keys after the idle hide | Open fault, parked on 2026-12-13. Not reproduced in headless labwc. The same cause is possible: labwc gives the keyboard to the first surface that maps. Needs a live test. Next step: a short lock test, then a keyboard log with no key codes. |
| Measure idle RAM again                     | After the next reboot. Update the table in Goal.                                                                                                                                                                                                 |

Recommended next step: run `sudo nixos-rebuild switch`, then log in again.
Run these open live tests:

1. Click each bar item. Each click opens its list.
2. Look at the tray. It shows no Bluetooth or network icon.
   `pgrep -f blueman-applet` finds the applet. `pgrep -x Xwayland` finds
   nothing while no X11 app is open.
3. Run `sudo systemctl stop bluetooth`. Click the Bluetooth item. The list
   opens in less than 3 s and shows `Bluetooth n/a`. Then run
   `sudo systemctl start bluetooth`.
4. Lock the screen, suspend and resume. The lock screen survives and unlocks.

Then test the volume keys, the Print key and the icons. Then measure the
idle RAM.

## Checks

`check-status.sh` tests the status lists on the running host. Run
`bash modules/system/apps/desktop/custom1/check-status.sh` from the repo
root. It builds the config, runs the three info scripts, and checks the rows,
the run time and the line width. It prints `PASS` at the end.

`check-lock-hotplug.sh` tests the two gtklock patches. Run
`bash modules/system/apps/desktop/custom1/check-lock-hotplug.sh` from the repo
root. It starts labwc with the headless backend and two outputs, so it opens
no window. It has two scenarios. In scenario `both`, the outputs go off and
come back one at a time, HEADLESS-1 first and HEADLESS-2 (the priority
monitor) later. In scenario `one`, only HEADLESS-1 comes back. Each scenario
types `abc` with `wtype`. The script takes a screenshot of each output and
measures the red card and the blue dots. In `both`, the card and the dots must
show on HEADLESS-2 only. In `one`, they must show on HEADLESS-1. gtklock must
survive. The script prints `PASS` at the end.
