# custom1: a full stacking desktop on labwc. One import gives the login
# screen, the session, the panel, the launcher, the lock screen, and the
# notifications. This module is self-contained. It replaced Budgie on
# 2026-12-12.
# It does not use Home Manager, so it never collides with the files that
# sway.nix writes to ~/.config. All config files live in /etc/xdg.
{
  config,
  pkgs,
  ...
}: let
  # Waybar "memory" computes used = MemTotal - MemAvailable. MemAvailable
  # subtracts about 0.4 GB of kernel reserve that nothing uses, so the number
  # reads too high. This script uses the htop formula instead.
  # The output is JSON. The custom module has no states, so the script sets
  # the state itself: alt picks the icon, and class gives the CSS class.
  # The warning starts at 75 % and the critical state at 90 %.
  ramScript = pkgs.writeShellScript "waybar-ram" ''
    ${pkgs.gawk}/bin/awk '
      /^MemTotal:/ {t=$2} /^MemFree:/ {f=$2} /^Buffers:/ {b=$2}
      /^Cached:/ {c=$2} /^SReclaimable:/ {r=$2}
      END {
        p = int((t-f-b-c-r) * 100 / t + 0.5)
        s = p >= 90 ? "critical" : p >= 75 ? "warning" : "default"
        printf "{\"text\":\"%.2fG\",\"alt\":\"%s\",\"class\":\"%s\"}\n", (t-f-b-c-r)/1048576, s, s
      }' /proc/meminfo
  '';

  # Gives a status icon a color with Pango markup. Waybar shows the markup in
  # the format strings. A warning or critical state uses the plain icon, so
  # the CSS color of the state applies to the icon and to the value.
  tint = color: glyph: "<span color='${color}'>${glyph}</span>";

  # The status lists. A click on a waybar item runs an info script and pipes
  # the lines to listMenu. The lists are read-only. They use no daemon, so the
  # idle cost is 0 MB. No script needs root.
  # A call that can hang runs under t2. t2 stops the call after 2 s and kills
  # it 1 s later if it ignores SIGTERM. That covers nvidia-smi after a
  # driver failure, bluetoothctl while bluetooth.service is down, sensors,
  # nmcli, systemctl and df. A failed call gives n/a or none. No script uses
  # set -e, so one failure never hides the other rows.
  t2 = "${pkgs.coreutils}/bin/timeout -k 1 2";
  nmcli = "${config.networking.networkmanager.package}/bin/nmcli";
  systemctl = "${config.systemd.package}/bin/systemctl";
  bluetoothctl = "${config.hardware.bluetooth.package}/bin/bluetoothctl";
  nvidiaSmi = "${config.hardware.nvidia.package.bin}/bin/nvidia-smi";

  # Shows the lines from stdin in fuzzel. fuzzel needs a line count, so the
  # window fits the list: at least 1 line, at most 20. The selection is not
  # used, so Enter and Escape both close the list.
  listMenu = pkgs.writeShellScript "list-menu" ''
    items=$(${pkgs.coreutils}/bin/cat)
    n=$(printf '%s\n' "$items" | ${pkgs.coreutils}/bin/wc -l)
    [ "$n" -ge 1 ] || n=1
    [ "$n" -le 20 ] || n=20
    printf '%s\n' "$items" \
      | ${pkgs.fuzzel}/bin/fuzzel --dmenu --config=/etc/xdg/custom1/fuzzel.ini --width 72 --lines "$n" --prompt "$1" \
      > /dev/null
  '';

  # The system list: uptime, load, CPU, GPU, memory, failed units and the five
  # biggest processes. The CPU use needs two samples of /proc/stat, so the
  # script waits 0.3 s. The RAM row uses the same htop formula as ramScript.
  # One nvidia-smi call gives the GPU and the VRAM rows. Each row has a label
  # of 12 characters. A continuation row has an empty label.
  sysInfo = pkgs.writeShellScript "sys-info" ''
    row() { printf '%-12s%s\n' "$1" "$2"; }
    up=$(${pkgs.procps}/bin/uptime -p)
    row Uptime "''${up#up }"
    read -r l1 l5 l15 _ < /proc/loadavg
    row Load "$l1 $l5 $l15"

    read -r _ u1 n1 s1 i1 w1 q1 z1 _ < /proc/stat
    ${pkgs.coreutils}/bin/sleep 0.3
    read -r _ u2 n2 s2 i2 w2 q2 z2 _ < /proc/stat
    total=$(( u2 + n2 + s2 + i2 + w2 + q2 + z2 - u1 - n1 - s1 - i1 - w1 - q1 - z1 ))
    idle=$(( i2 + w2 - i1 - w1 ))
    cpu=$(( total > 0 ? 100 * (total - idle) / total : 0 ))
    temp=$(${t2} ${pkgs.lm_sensors}/bin/sensors -u k10temp-pci-00c3 \
      | ${pkgs.gawk}/bin/awk '/^Tctl:/ {f=1} f && /temp1_input/ {printf "%.0f", $2; exit}')
    row CPU "$cpu%  ''${temp:-n/a}''${temp:+°C}"

    gpu=$(${t2} ${nvidiaSmi} --query-gpu=name,utilization.gpu,temperature.gpu,memory.used,memory.total \
      --format=csv,noheader,nounits \
      | ${pkgs.gawk}/bin/awk -F', ' 'NF == 5 {
          printf "%-12s%s  %s%%  %.0f°C\n%-12s%s / %s MiB\n", "GPU", $1, $2, $3, "VRAM", $4, $5}')
    if [ -n "$gpu" ]; then
      printf '%s\n' "$gpu"
    else
      row GPU n/a
      row VRAM n/a
    fi

    ${pkgs.gawk}/bin/awk '
      /^MemTotal:/ {t=$2} /^MemFree:/ {f=$2} /^Buffers:/ {b=$2}
      /^Cached:/ {c=$2} /^SReclaimable:/ {r=$2}
      /^SwapTotal:/ {st=$2} /^SwapFree:/ {sf=$2}
      END {
        printf "%-12s%.2f / %.2f GiB\n", "RAM", (t-f-b-c-r)/1048576, t/1048576
        printf "%-12s%s\n", "Swap", (st ? sprintf("%.2f / %.2f GiB", (st-sf)/1048576, st/1048576) : "none")
      }' /proc/meminfo

    failed=$({
      ${t2} ${systemctl} --failed -o json | ${pkgs.jq}/bin/jq -r '.[].unit'
      ${t2} ${systemctl} --user --failed -o json | ${pkgs.jq}/bin/jq -r '"user:" + .[].unit'
    } 2>/dev/null)
    printf '%s\n' "''${failed:-none}" | ${pkgs.gawk}/bin/awk '{printf "%-12s%.60s\n", (NR == 1 ? "Failed" : ""), $0}'

    ${pkgs.procps}/bin/ps -eo rss=,comm= --sort=-rss | ${pkgs.coreutils}/bin/head -n 5 \
      | ${pkgs.gawk}/bin/awk '{kb=$1; $1=""; sub(/^ +/, "")
          printf "%-12s%-20.20s %6.2f GiB\n", (NR == 1 ? "Top RAM" : ""), $0, kb/1048576}'
  '';

  # The storage list. btrfs shows one device for many subvolume mounts, so
  # the script groups the mounts by device: one row for each device. The
  # values of all mounts of a device are the same. The row is cut at 72
  # characters, the width of the fuzzel window.
  diskInfo = pkgs.writeShellScript "disk-info" ''
    ${t2} ${pkgs.coreutils}/bin/df -h -x tmpfs -x devtmpfs -x efivarfs -x overlay -x squashfs -x ramfs \
      --output=source,used,size,pcent,target \
      | ${pkgs.gawk}/bin/awk 'NR > 1 {
          k = split($1, a, "/"); d = a[k]
          if (d in v) m[d] = m[d] " " $5
          else {order[++n] = d; v[d] = $2 " / " $3 "  " $4; m[d] = $5}
        }
        END {for (i = 1; i <= n; i++) printf "%-12s%.60s\n", order[i], v[order[i]] "  " m[order[i]]}'
  '';

  # The network list. It shows the connectivity, then each ethernet or wifi
  # device in any state, then each other connected device, then Bluetooth.
  # Loopback never shows. A device with the cable out shows its state, for
  # example unavailable, and none for the address, the gateway and the DNS. multi prints one value on each row. It
  # prints none for no value, so a missing gateway or DNS never shows an
  # empty row. The label field has 13 characters, because the label
  # Connectivity has 12. nmcli runs without escapes (-e no), so the IPv6
  # colons stay.
  netInfo = pkgs.writeShellScript "net-info" ''
    multi() { ${pkgs.gawk}/bin/awk -v l="$1" 'NF {printf "%-13s%s\n", (n++ ? "" : l), $0} END {if (!n) printf "%-13s%s\n", l, "none"}'; }
    row() { printf '%s\n' "$2" | multi "$1"; }

    row Connectivity "$(${t2} ${nmcli} networking connectivity 2>/dev/null || echo n/a)"

    ${t2} ${nmcli} -t -e no -f DEVICE,TYPE,STATE device | while IFS=: read -r dev type state; do
      [ "$type" != loopback ] || continue
      case $type in
        ethernet | wifi) ;;
        *) case $state in connected*) ;; *) continue ;; esac ;;
      esac
      show=$(${t2} ${nmcli} -t -e no \
        -f GENERAL.CONNECTION,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,IP6.ADDRESS,IP6.GATEWAY,IP6.DNS \
        device show "$dev")
      get() { printf '%s\n' "$show" | ${pkgs.gawk}/bin/awk -F: -v k="$1" '$1 == k || index($1, k "[") == 1 {sub(/^[^:]*:/, ""); print}'; }
      row Interface "$dev ($type, $state)"
      get GENERAL.CONNECTION | multi Connection
      get IP4.ADDRESS | multi IPv4
      get IP6.ADDRESS | multi IPv6
      { get IP4.GATEWAY; get IP6.GATEWAY; } | multi Gateway
      { get IP4.DNS; get IP6.DNS; } | multi DNS

      speed=$(${pkgs.coreutils}/bin/cat "/sys/class/net/$dev/speed" 2>/dev/null)
      [ "$speed" -gt 0 ] 2>/dev/null || speed=
      row Speed "''${speed:+$speed Mb/s}"
      rx=$(${pkgs.coreutils}/bin/cat "/sys/class/net/$dev/statistics/rx_bytes" 2>/dev/null)
      tx=$(${pkgs.coreutils}/bin/cat "/sys/class/net/$dev/statistics/tx_bytes" 2>/dev/null)
      if [ -n "$rx" ] && [ -n "$tx" ]; then
        row Traffic "down $(${pkgs.coreutils}/bin/numfmt --to=iec "$rx")  up $(${pkgs.coreutils}/bin/numfmt --to=iec "$tx")"
      else
        row Traffic ""
      fi
    done

    case $(${t2} ${bluetoothctl} show 2>/dev/null | ${pkgs.gawk}/bin/awk '/Powered:/ {print $2}') in
      yes) bt=on ;;
      no) bt=off ;;
      *) bt=n/a ;;
    esac
    row Bluetooth "$bt"
    if [ "$bt" != n/a ]; then
      devs=$(${t2} ${bluetoothctl} devices Connected 2>/dev/null \
        | ${pkgs.gawk}/bin/awk '{$1 = ""; $2 = ""; sub(/^ +/, ""); print}')
      row Device "''${devs:-none connected}"
    fi
  '';

  # The key bind, the idle timer, and the sleep hook use the same lock command.
  # WORKAROUND: gtklock -d forks before the lock is active, so a suspend can
  # start before the screen is locked. gtklock runs the -L command after the
  # lock is active. The script waits for that signal, then exits, so
  # swayidle -w and the keybind behave as with swaylock -f. If gtklock fails,
  # it exits and wait returns, so the script never blocks for good.
  lockCmd = "${pkgs.writeShellScript "lock" ''
    trap 'exit 0' USR1
    ${config.programs.gtklock.package}/bin/gtklock -c /etc/xdg/gtklock/config.ini -L "${pkgs.coreutils}/bin/kill -USR1 $$" &
    wait
  ''}";

  # The layout of the lock screen. gtklock reads it as a GtkBuilder file and
  # looks up the widgets by id. The card shows a lock icon, the title, the
  # user name, a password box with one dot for each character, an unlock
  # button, and the hint. The clock and the date sit above the card. The
  # user name is static: this host has no AccountsService, and tuigreet also
  # uses a fixed name.
  # GtkBuilder reads the invisible-char value as a character, not as a number,
  # so the file uses the entity for the dot.
  gtklockLayout = pkgs.writeText "gtklock.ui" ''
    <?xml version="1.0" encoding="UTF-8"?>
    <interface>
      <object class="GtkBox" id="window-box">
        <property name="name">window-box</property>
        <property name="halign">center</property>
        <property name="valign">center</property>
        <property name="orientation">vertical</property>
        <property name="spacing">36</property>
        <child>
          <object class="GtkBox" id="info-box">
            <property name="name">info-box</property>
            <property name="halign">center</property>
            <property name="orientation">vertical</property>
            <child>
              <object class="GtkBox" id="time-box">
                <property name="name">time-box</property>
                <property name="halign">center</property>
                <property name="orientation">vertical</property>
                <child>
                  <object class="GtkLabel" id="clock-label">
                    <property name="name">clock-label</property>
                    <property name="halign">center</property>
                  </object>
                </child>
                <child>
                  <object class="GtkLabel" id="date-label">
                    <property name="name">date-label</property>
                    <property name="halign">center</property>
                  </object>
                </child>
              </object>
            </child>
          </object>
        </child>
        <child>
          <object class="GtkRevealer" id="body-revealer">
            <property name="transition-type">crossfade</property>
            <property name="transition-duration">200</property>
            <property name="reveal-child">0</property>
            <child>
              <object class="GtkBox" id="card">
                <property name="name">card</property>
                <property name="halign">center</property>
                <property name="orientation">vertical</property>
                <property name="spacing">6</property>
                <child>
                  <object class="GtkLabel">
                    <property name="name">lock-icon</property>
                    <property name="label">&#xF023;</property>
                  </object>
                </child>
                <child>
                  <object class="GtkLabel">
                    <property name="name">lock-title</property>
                    <property name="label">LOCKED</property>
                  </object>
                </child>
                <child>
                  <object class="GtkLabel">
                    <property name="name">user-label</property>
                    <property name="label">radekp</property>
                  </object>
                </child>
                <child>
                  <object class="GtkGrid" id="body-grid">
                    <property name="name">body-grid</property>
                    <property name="row-spacing">8</property>
                    <child>
                      <object class="GtkEntry" id="input-field">
                        <property name="name">input-field</property>
                        <property name="width-request">320</property>
                        <property name="hexpand">1</property>
                        <property name="visibility">0</property>
                        <property name="invisible-char">&#x25CF;</property>
                        <property name="invisible-char-set">1</property>
                        <property name="caps-lock-warning">0</property>
                        <property name="input-purpose">password</property>
                        <property name="placeholder-text">Password</property>
                        <property name="secondary-icon-name">view-reveal-symbolic</property>
                        <signal name="icon-release" handler="window_pw_toggle_vis"/>
                        <signal name="activate" handler="window_pw_check"/>
                      </object>
                      <packing><property name="left-attach">0</property><property name="top-attach">0</property></packing>
                    </child>
                    <child>
                      <object class="GtkButton" id="unlock-button">
                        <property name="name">unlock-button</property>
                        <property name="label">&#xF061;</property>
                        <signal name="clicked" handler="window_pw_check"/>
                      </object>
                      <packing><property name="left-attach">1</property><property name="top-attach">0</property></packing>
                    </child>
                    <child>
                      <object class="GtkRevealer" id="message-revealer">
                        <property name="transition-type">none</property>
                        <property name="no-show-all">1</property>
                        <child>
                          <object class="GtkScrolledWindow" id="message-scrolled-window">
                            <property name="hscrollbar-policy">never</property>
                            <property name="max-content-height">256</property>
                            <property name="propagate-natural-height">1</property>
                            <child>
                              <object class="GtkViewport">
                                <child>
                                  <object class="GtkBox" id="message-box">
                                    <property name="orientation">vertical</property>
                                    <property name="homogeneous">1</property>
                                  </object>
                                </child>
                              </object>
                            </child>
                          </object>
                        </child>
                      </object>
                      <packing><property name="left-attach">0</property><property name="top-attach">1</property><property name="width">2</property></packing>
                    </child>
                    <child>
                      <object class="GtkBox">
                        <property name="halign">center</property>
                        <property name="spacing">8</property>
                        <child><object class="GtkLabel" id="warning-label"><property name="name">warning-label</property></object></child>
                        <child><object class="GtkLabel" id="error-label"><property name="name">error-label</property></object></child>
                      </object>
                      <packing><property name="left-attach">0</property><property name="top-attach">2</property><property name="width">2</property></packing>
                    </child>
                    <child>
                      <object class="GtkLabel" id="input-label">
                        <property name="name">input-label</property>
                        <property name="label">Type the password and press Enter</property>
                      </object>
                      <packing><property name="left-attach">0</property><property name="top-attach">3</property><property name="width">2</property></packing>
                    </child>
                  </object>
                </child>
              </object>
            </child>
          </object>
        </child>
      </object>
    </interface>
  '';

  # The Super key and the launcher button on waybar use the same command.
  launcherCmd = "${pkgs.fuzzel}/bin/fuzzel --config=/etc/xdg/custom1/fuzzel.ini";

  # labwc window theme. labwc reads themes from share/themes. This copies only
  # labCombine-xbm from the labwc-themes repo. nixpkgs has no package for it.
  # The folder also holds a small GTK3 theme for gsimplecal. It imports
  # Adwaita-dark and sets the labCombine-xbm colors.
  labCombineTheme = pkgs.runCommand "labcombine-xbm-theme" {} ''
    mkdir -p $out/share/themes
    cp -r ${pkgs.fetchFromGitHub {
      owner = "labwc";
      repo = "labwc-themes";
      rev = "d3f1ba669c0596aca95a6044183b70d2185fb1b3";
      hash = "sha256-CHIlYtWb0piy4tXYcadsTIY3VJ5AIyXNCYi1FV6K40k=";
    }}/labCombine-xbm $out/share/themes/
    chmod -R u+w $out/share/themes
    mkdir -p $out/share/themes/labCombine-xbm/gtk-3.0
    cp ${pkgs.writeText "labcombine-gtk.css" ''
      /* GTK3 theme for gsimplecal only: Adwaita-dark with the labCombine-xbm colors. */
      @import url("resource:///org/gtk/libgtk/theme/Adwaita/gtk-contained-dark.css");

      window, .background { background-color: #1d1f23; color: #dddddd; }
      window { border: 1px solid #363840; }
      calendar, calendar.view { background-color: #1d1f23; color: #dddddd; border: none; }
      calendar:backdrop { color: #dddddd; }
      calendar.header { border-bottom: 1px solid #363840; }
      calendar.highlight, calendar.highlight:backdrop { color: #888888; }
      calendar.button, calendar.button:backdrop { color: #bbbbbb; }
      calendar.button:hover { color: #3f8ee8; }
      calendar:indeterminate { color: #4d5066; }
      calendar:selected, calendar:selected:backdrop { background-color: #3f8ee8; color: #1d1f23; border-radius: 0; }
    ''} $out/share/themes/labCombine-xbm/gtk-3.0/gtk.css
  '';

  # The Print key runs this script. labwc Execute does not use a shell, so the
  # pipe needs a script. Escape in slurp exits non-zero, so nothing is copied.
  screenshot = pkgs.writeShellScript "screenshot" ''
    g=$(${pkgs.slurp}/bin/slurp) || exit 0
    ${pkgs.grim}/bin/grim -g "$g" - | ${pkgs.wl-clipboard}/bin/wl-copy --type image/png
  '';

  # The volume keys call wpctl. It is a binary of the WirePlumber package.
  wpctl = "${config.services.pipewire.wireplumber.package}/bin/wpctl";

  # The power button on waybar opens this menu. fuzzel has no daemon, so the
  # idle cost is 0 MB. The menu is also the confirmation step. Escape returns
  # an empty string, so nothing happens.
  powerMenu = pkgs.writeShellScript "power-menu" ''
    case $(printf '%s\n' Lock Suspend Logout Reboot 'Power off' \
      | ${pkgs.fuzzel}/bin/fuzzel --dmenu --config=/etc/xdg/custom1/fuzzel.ini --lines 5 --prompt 'Session: ') in
      Lock) ${lockCmd} ;;
      Suspend) systemctl suspend ;;
      Logout) ${pkgs.labwc}/bin/labwc --exit ;;
      Reboot) systemctl reboot ;;
      'Power off') systemctl poweroff ;;
    esac
  '';

  # The Material Design bell (U+F009A) and the crossed bell (U+F009B) of the
  # Nerd Font. Nix strings have no \u escape, so fromJSON makes the
  # characters. These code points are above U+FFFF, so the JSON string holds
  # a surrogate pair.
  bell = builtins.fromJSON ''"\uDB80\uDC9A"'';
  bellSlash = builtins.fromJSON ''"\uDB80\uDC9B"'';

  # The Nerd Font Material Design icons of the status items. These code points
  # are above U+FFFF, so the JSON string holds a surrogate pair.
  iconMemory = builtins.fromJSON ''"\uDB80\uDF5B"'';
  iconDisk = builtins.fromJSON ''"\uDB80\uDECA"'';
  iconEthernet = builtins.fromJSON ''"\uDB80\uDE00"'';
  iconWifi = builtins.fromJSON ''"\uDB81\uDDA9"'';
  iconNoNetwork = builtins.fromJSON ''"\uDB80\uDF18"'';
  iconBtOn = builtins.fromJSON ''"\uDB80\uDCAF"'';
  iconBtOff = builtins.fromJSON ''"\uDB80\uDCB2"'';
  iconBtConnected = builtins.fromJSON ''"\uDB80\uDCB1"'';
  iconPower = builtins.fromJSON ''"\uDB81\uDC25"'';
  iconVolLow = builtins.fromJSON ''"\uDB81\uDD7F"'';
  iconVolMed = builtins.fromJSON ''"\uDB81\uDD80"'';
  iconVolHigh = builtins.fromJSON ''"\uDB81\uDD7E"'';
  iconVolMuted = builtins.fromJSON ''"\uDB81\uDF5F"'';

  # The bell on waybar. It shows a yellow crossed bell when do-not-disturb is
  # on. waybar runs it at start and on signal 8, so it needs no poll.
  notifyState = pkgs.writeShellScript "notify-state" ''
    if ${pkgs.mako}/bin/makoctl mode | ${pkgs.gnugrep}/bin/grep -qx do-not-disturb; then
      echo "${tint "#e5c07b" bellSlash}"
    else
      echo '${bell}'
    fi
  '';

  # The bell menu. The first line turns do-not-disturb on or off. The other
  # lines show the current notifications, then the history. They are only
  # for reading. mako keeps a short history (max-history, default 5).
  notifyMenu = pkgs.writeShellScript "notify-menu" ''
    mk=${pkgs.mako}/bin/makoctl
    if $mk mode | ${pkgs.gnugrep}/bin/grep -qx do-not-disturb; then
      dnd='Do not disturb: on (select to turn off)'
    else
      dnd='Do not disturb: off (select to turn on)'
    fi
    items=$({ $mk list -j; $mk history -j; } \
      | ${pkgs.jq}/bin/jq -rs 'add | .[] | "\(.app_name // "?"): \(.summary | gsub("\n"; " "))"')
    [ -n "$items" ] || items='No notifications'
    n=$(printf '%s\n' "$items" | ${pkgs.coreutils}/bin/wc -l)
    lines=$(( n + 1 > 10 ? 10 : n + 1 ))
    choice=$(printf '%s\n%s\n' "$dnd" "$items" \
      | ${pkgs.fuzzel}/bin/fuzzel --dmenu --config=/etc/xdg/custom1/fuzzel.ini --lines "$lines" --width 60 --prompt 'Notifications: ')
    case $choice in
      'Do not disturb'*)
        $mk mode -t do-not-disturb
        ${pkgs.procps}/bin/pkill -RTMIN+8 waybar
        ;;
    esac
  '';

  # The desktop and the lock screen use the same image. It is the 1920x1080
  # original, upscaled to 2560x1440 for the LG DP-2. See the README.
  wallpaper = ../../../../../extra/wallpapers/23970563-nixos-wallpapers-2560x1440.png;
in {
  # The ter-v22b font makes the greeter text large and readable on the 1440p
  # screen. This module sets the font. No other module sets it.
  console = {
    earlySetup = true;
    font = "ter-v22b"; # Terminus bold, 22px; try ter-v24b or ter-v28b on a 4K screen
    packages = [pkgs.terminus_font];
    # The 16 console colors, based on the labCombine-xbm theme. tuigreet can
    # use only these 16 colors, so its theme below refers to them by name.
    # The palette applies to all text consoles. The kernel reads it at boot,
    # so a change needs a reboot.
    # Slots: black red green yellow blue magenta cyan gray, then the light
    # versions: darkgray lightred ... lightcyan white.
    colors = [
      "1d1f23" # black: theme background
      "f0544c" # red: theme OSD highlight
      "98c379" # green
      "e5c07b" # yellow
      "3f8ee8" # blue: theme accent
      "c678dd" # magenta
      "56b6c2" # cyan
      "bbbbbb" # gray: theme inactive text
      "4d5066" # darkgray: theme OSD inactive
      "f47067" # lightred
      "b5d99c" # lightgreen
      "f0d08a" # lightyellow
      "6aa8f0" # lightblue
      "d499e8" # lightmagenta
      "7fcfd8" # lightcyan
      "dddddd" # white: theme text
    ];
  };

  services.greetd = {
    enable = true;
    # Keeps boot and kernel messages from drawing over tuigreet.
    useTextGreeter = true;
    settings.default_session.command = builtins.concatStringsSep " " [
      "${pkgs.tuigreet}/bin/tuigreet"
      "--remember"
      "--remember-session"
      # One bullet for each typed character. The console font ter-v22b has
      # U+2022 but not U+25CF.
      "--asterisks"
      "--asterisks-char '•'"
      "--sessions ${config.services.displayManager.sessionData.desktops}/share/wayland-sessions"
      # greetd connects the session output to tty1. systemd-cat sends it to
      # the journal.
      "--session-wrapper '${config.systemd.package}/bin/systemd-cat -t gnome-session'"
    ];
  };

  environment.etc."tuigreet/config.toml".text = ''
    [display]
    show_time = true
    greeting = "radekp"
    align_greeting = "center"

    # The color names refer to the console palette above.
    [theme]
    text = "white"
    time = "gray"
    container = "black"
    border = "darkgray"
    title = "blue"
    greet = "white"
    prompt = "blue"
    input = "white"
    action = "gray"
    button = "blue"
  '';

  # The nixpkgs module sets polkit, dconf, Xwayland, the portals, the swaylock
  # PAM service, and the labwc session file. Xwayland stays on for Steam.
  programs.labwc.enable = true;

  # Makes labwc-session.target visible to systemd. The autostart starts it.
  systemd.packages = [pkgs.labwc];

  # PipeWire loads its X11 bell module when DISPLAY is set. labwc sets DISPLAY,
  # so the module connected to Xwayland and kept it running all the time.
  # Without the module, Xwayland starts only for X11 apps (Steam) and stops
  # 10 seconds after the last one exits. This applies to all sessions.
  services.pipewire.extraConfig.pipewire."90-no-x11-bell" = {
    "context.properties"."module.x11.bell" = false;
  };

  # Only the programs that you call by name in a terminal. The session
  # programs use store paths.
  environment.systemPackages = with pkgs; [
    pavucontrol
    wl-clipboard
    labCombineTheme
    adwaita-icon-theme
    # A monitor GUI. Start it by hand from fuzzel. The wlr-randr line in the
    # autostart resets its changes at each login.
    wdisplays
  ];

  # The user dconf database names the icon theme and the cursor theme
  # Qogir-Dark, and that theme is gone. A system default cannot override a
  # user value, but a lock can. Trade-off: a GUI cannot change these two keys.
  #
  # The second entry hides the tray icon of blueman-applet. The applet stays
  # in the autostart, because it is the pairing agent. The StatusNotifierItem
  # plugin draws the old tray icon, so the "!" turns that plugin off. The user
  # database has no plugin-list key, so a default without a lock works.
  programs.dconf.profiles.user.databases = [
    {
      settings."org/gnome/desktop/interface" = {
        icon-theme = "Adwaita";
        cursor-theme = "Adwaita";
      };
      locks = [
        "/org/gnome/desktop/interface/icon-theme"
        "/org/gnome/desktop/interface/cursor-theme"
      ];
    }
    {
      settings."org/blueman/general".plugin-list = ["!StatusNotifierItem"];
    }
  ];

  # labwc reads /etc/xdg/labwc when ~/.config/labwc does not exist.
  # This is the NVIDIA setting from the sway module: it prevents an invisible
  # cursor.
  # labwc and the X11 apps read the cursor variables. GTK apps read the dconf
  # key above.
  environment.etc."xdg/labwc/environment".text = ''
    WLR_NO_HARDWARE_CURSORS=1
    XCURSOR_THEME=Adwaita
    XCURSOR_SIZE=24
  '';

  # The default keybinds stay, because <default /> comes first. This covers
  # Alt+Tab and the window snapping. A keybind below with the same key
  # replaces the default one.
  # labwc rejects the key name "Super". Super_L is a valid key name. The
  # launcher starts when you release the key, so Super+Tab and the other
  # Super combinations still work.
  environment.etc."xdg/labwc/rc.xml".text = ''
    <?xml version="1.0"?>
    <labwc_config>
      <theme>
        <name>labCombine-xbm</name>
        <!-- No place attribute: title bars, menus and the window switcher.
             The labwc default is "sans" at 10 px, too small on a 1440p screen. -->
        <font>
          <name>Noto Sans</name>
          <size>14</size>
        </font>
      </theme>
      <keyboard>
        <default />
        <keybind key="Super_L" onRelease="yes">
          <action name="Execute" command="${launcherCmd}" />
        </keybind>
        <keybind key="W-Return">
          <action name="Execute" command="footclient" />
        </keybind>
        <keybind key="W-Escape">
          <action name="Execute" command="${lockCmd}" />
        </keybind>
        <keybind key="W-S-Left">
          <action name="MoveToOutput" direction="left" wrap="no" />
        </keybind>
        <keybind key="W-S-Right">
          <action name="MoveToOutput" direction="right" wrap="no" />
        </keybind>
        <keybind key="W-S-Up">
          <action name="MoveToOutput" direction="up" wrap="no" />
        </keybind>
        <keybind key="W-S-Down">
          <action name="MoveToOutput" direction="down" wrap="no" />
        </keybind>
        <keybind key="Print">
          <action name="Execute" command="${screenshot}" />
        </keybind>
        <!-- The default volume keys call pactl, which is not installed. These
             keybinds replace them and call wpctl from WirePlumber. -->
        <keybind key="XF86AudioRaiseVolume">
          <action name="Execute" command="${wpctl} set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+" />
        </keybind>
        <keybind key="XF86AudioLowerVolume">
          <action name="Execute" command="${wpctl} set-volume @DEFAULT_AUDIO_SINK@ 5%-" />
        </keybind>
        <keybind key="XF86AudioMute">
          <action name="Execute" command="${wpctl} set-mute @DEFAULT_AUDIO_SINK@ toggle" />
        </keybind>
      </keyboard>
      <mouse>
        <default />
        <!-- A left press on the desktop opened the root menu. This binding
             replaces that default. The right and middle press still open
             the menu.
             WORKAROUND: a click on the desktop does not take the keyboard
             focus, so fuzzel does not see it as a focus loss. The binding
             closes fuzzel by name. The fuzzel binary is not wrapped, so
             pkill -x matches it. -->
        <context name="Root">
          <mousebind button="Left" action="Press">
            <action name="Execute" command="${pkgs.procps}/bin/pkill -x fuzzel" />
          </mousebind>
        </context>
      </mouse>
      <windowRules>
        <!-- The calendar opens at the mouse pointer, so it sits above the clock.
             It does not show in the taskbar and has no title bar. -->
        <windowRule identifier="gsimplecal" skipTaskbar="yes" serverDecoration="no">
          <action name="AutoPlace" policy="cursor" />
        </windowRule>
      </windowRules>
    </labwc_config>
  '';

  # WORKAROUND: The monitor positions follow the physical order. The Samsung
  # HDMI-A-1 is on the left at 0,0. The LG DP-2 is on the right at 1920,0.
  # X11 rejects negative positions. With HDMI-A-1 at x=-1920, xrandr --primary
  # failed with BadValue, and the X screen did not cover HDMI-A-1. Waybar is
  # pinned to DP-2 (see waybar.json), so it does not need position 0,0. The
  # connector names and the positions are specific to this desktop.
  #
  # WORKAROUND: Xwayland has no primary monitor. A game, for example a Proton
  # game, then picks monitor 0. Without a primary, this is the 1080p Samsung
  # HDMI-A-1, so the game offers no 1440p mode. The loop sets DP-2 as primary
  # in Xwayland. Xwayland starts on demand and stops 10 seconds after the last
  # X client exits. It loses the primary setting at each stop. The loop sets
  # the primary again when the Xwayland PID changes. It connects to Xwayland
  # only when the PID changes. A connection at each poll would keep Xwayland
  # alive and use RAM. Polling is suboptimal. Xwayland has no start event.
  # Tested on 2026-12-12: without the primary, games offered only 1080p.
  #
  # labwc-session.target binds graphical-session.target. User services that
  # need the session start from it, for example the foot server.
  # labwc imports WAYLAND_DISPLAY into systemd before it runs this file.
  # See labwc(1).
  #
  # labwc has no DPMS command. wlopm switches the outputs off and on.
  environment.etc."xdg/labwc/autostart" = {
    mode = "0755";
    text = ''
      (
        sleep 1
        ${pkgs.wlr-randr}/bin/wlr-randr --output HDMI-A-1 --pos 0,0 --output DP-2 --pos 1920,0
        last=
        while sleep 3; do
          pid=$(${pkgs.procps}/bin/pgrep -x Xwayland) || continue
          [ "$pid" = "$last" ] && continue
          ${pkgs.xrandr}/bin/xrandr --output DP-2 --primary && last=$pid
        done
      ) &
      systemctl --user --no-block start labwc-session.target
      ${pkgs.waybar}/bin/waybar -c /etc/xdg/custom1/waybar.json -s /etc/xdg/custom1/waybar.css &
      ${pkgs.mako}/bin/mako --config /etc/xdg/custom1/mako.conf &
      ${pkgs.swaybg}/bin/swaybg -i ${wallpaper} -m fill -c '#1a1b26' &
      ${pkgs.swayidle}/bin/swayidle -w \
        timeout 600 '${lockCmd}' \
        timeout 900 '${pkgs.wlopm}/bin/wlopm --off "*"' \
        resume '${pkgs.wlopm}/bin/wlopm --on "*"' \
        before-sleep '${lockCmd}' &
      ${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1 &
      ${pkgs.blueman}/bin/blueman-applet &
    '';
  };

  # The autostart file starts labwc-session.target. This file stops it when
  # labwc exits.
  environment.etc."xdg/labwc/shutdown" = {
    mode = "0755";
    text = ''
      systemctl --user stop graphical-session.target
    '';
  };

  # Waybar: one bar on the main monitor. It lists the windows, shows the clock
  # in the center, and shows the tray and the status on the right.
  environment.etc."xdg/custom1/waybar.json".text = builtins.toJSON {
    layer = "top";
    position = "bottom";
    output = "DP-2";
    # 48 px is the height of the Windows 11 taskbar at 100% scale.
    height = 48;
    modules-left = ["custom/launcher" "wlr/taskbar"];
    modules-center = ["clock"];
    modules-right = ["tray" "custom/sys" "disk" "network" "bluetooth" "pulseaudio" "custom/notification" "custom/power"];

    "wlr/taskbar" = {
      on-click = "activate";
      on-click-middle = "close";
      icon-size = 28;
    };
    tray.icon-size = 20;
    # The NixOS logo from the Nerd Fonts (U+F313). It opens fuzzel. Nix strings
    # have no \u escape, so fromJSON makes the character.
    "custom/launcher" = {
      format = builtins.fromJSON ''""'';
      tooltip = false;
      on-click = launcherCmd;
    };
    "custom/power" = {
      format = iconPower;
      tooltip = false;
      on-click = "${powerMenu}";
    };
    # waybar starts the click command and does not wait for it. With
    # exec-on-event, the state script can run first and show the old state.
    # The click command no longer toggles. It opens a menu. The menu sends
    # signal 8 after a toggle. The signal runs the state script. The Nix
    # wrapper names the process .waybar-wrapped, so the pattern must not use
    # -x.
    "custom/notification" = {
      exec = "${notifyState}";
      exec-on-event = false;
      signal = 8;
      tooltip = false;
      on-click = "${notifyMenu}";
      on-click-right = "${pkgs.mako}/bin/makoctl restore";
    };
    clock = {
      format = "{:%Y-%m-%d %H:%M}";
      # A click opens gsimplecal. A second click closes it. It has no daemon,
      # so the idle cost is 0 MB. GTK_THEME applies the labCombine-xbm colors
      # to gsimplecal only. Other GTK apps keep Adwaita.
      tooltip = false;
      on-click = "GTK_THEME=labCombine-xbm ${pkgs.gsimplecal}/bin/gsimplecal";
    };
    pulseaudio = {
      format = "{icon} {volume}%";
      format-muted = iconVolMuted;
      format-icons.default = map (tint "#d499e8") [iconVolLow iconVolMed iconVolHigh];
      on-click = "${pkgs.pavucontrol}/bin/pavucontrol";
    };
    # A click on one of the next four items opens a read-only list in fuzzel.
    # The bluetooth item opens the network list, which ends with Bluetooth.
    "custom/sys" = {
      exec = "${ramScript}";
      interval = 2;
      return-type = "json";
      format = "{icon} {text}";
      # The alt value of the script picks the icon. The warning and critical
      # states use the plain icon.
      format-icons = {
        default = tint "#c678dd" iconMemory;
        warning = iconMemory;
        critical = iconMemory;
      };
      tooltip = false;
      on-click = "${sysInfo} | ${listMenu} 'System: '";
    };
    disk = {
      path = "/";
      interval = 30;
      format = "${tint "#56b6c2" iconDisk} {percentage_used}%";
      format-warning = "${iconDisk} {percentage_used}%";
      format-critical = "${iconDisk} {percentage_used}%";
      states = {
        warning = 80;
        critical = 90;
      };
      tooltip = false;
      on-click = "${diskInfo} | ${listMenu} 'Storage: '";
    };
    network = {
      format-ethernet = tint "#98c379" iconEthernet;
      format-wifi = "${tint "#98c379" iconWifi} {essid}";
      format-disconnected = iconNoNetwork;
      format-linked = iconNoNetwork;
      format-disabled = iconNoNetwork;
      tooltip = false;
      on-click = "${netInfo} | ${listMenu} 'Network: '";
    };
    bluetooth = {
      format-on = tint "#3f8ee8" iconBtOn;
      format-off = iconBtOff;
      format-disabled = iconBtOff;
      format-connected = tint "#3f8ee8" iconBtConnected;
      tooltip = false;
      on-click = "${netInfo} | ${listMenu} 'Network: '";
    };
  };

  environment.etc."xdg/custom1/waybar.css".text = ''
    /* Noto Sans is a proportional UI font. The Nerd Font icons come from the
       fontconfig fallback. "tnum" gives the digits equal width, so the clock
       and the RAM value do not move the other modules. */
    * { font-family: "Noto Sans", sans-serif; font-size: 15px; font-feature-settings: "tnum"; border: none; border-radius: 0; }
    /* The colors come from the labCombine-xbm theme (themerc). The top border
       comes after the * rule, so the rule does not remove it. */
    window#waybar { background: #1d1f23; color: #dddddd; border-top: 1px solid #363840; }
    #taskbar button { padding: 0 8px; color: #888888; }
    #taskbar button.active { color: #ffffff; background: #363840; }
    #clock, #pulseaudio, #network, #custom-sys, #disk, #bluetooth, #tray, #custom-power, #custom-launcher, #custom-notification { padding: 0 10px; }
    #custom-sys:hover, #disk:hover, #network:hover, #bluetooth:hover, #pulseaudio:hover, #custom-notification:hover, #custom-power:hover { background: #363840; }
    #custom-power:hover { color: #f0544c; }
    /* Only an alarm uses yellow or red. A warning or critical module takes the
       color for the icon and the value. In the normal state only the icon has
       a color (Pango markup in waybar.json). */
    #custom-sys.warning, #disk.warning { color: #e5c07b; }
    #custom-sys.critical, #disk.critical, #network.disconnected, #network.linked { color: #f0544c; }
    #bluetooth.off, #bluetooth.disabled, #network.disabled, #pulseaudio.muted { color: #888888; }
    tooltip { background: #1d1f23; border: 1px solid #363840; }
    tooltip label { color: #dddddd; }
    #custom-power, #custom-launcher { font-size: 18px; }
    /* The divider uses the window border color of the theme. The top and
       bottom margins make the line shorter than the bar. */
    /* The Nerd Font logo is wider than its cell, so the right padding is larger. */
    #custom-launcher { margin: 10px 12px 10px 0; padding-right: 18px; border-right: 1px solid #363840; }
  '';

  # Fuzzel has no daemon. labwc starts it on demand, so the idle cost is 0 MB.
  # The colors and the flat 1 px border match the labCombine-xbm theme
  # (themerc). The format is RRGGBBAA.
  # With keyboard-focus=on-demand, a click on another window takes the keyboard
  # focus, and fuzzel exits. The default exclusive mode never gives it away.
  environment.etc."xdg/custom1/fuzzel.ini".text = ''
    [main]
    font=JetBrains Mono:size=12
    keyboard-focus=on-demand

    [colors]
    background=1d1f23ff
    text=ddddddff
    message=ddddddff
    prompt=ccccccff
    placeholder=bbbbbbff
    input=ddddddff
    match=3f8ee8ff
    selection=3f8ee8ff
    selection-text=1d1f23ff
    selection-match=f5f5f0ff
    counter=bbbbbbff
    border=363840ff

    [border]
    width=1
    radius=0
    selection-radius=0
  '';

  # gtklock replaces swaylock. It shows a card with a password box, a wallpaper
  # and a power bar. The module writes /etc/xdg/gtklock/config.ini and the PAM
  # service. The idle-hide option hides the card and the power bar after 20 s
  # without input. The colors come from the labCombine-xbm theme.
  programs.gtklock = {
    enable = true;
    # WORKAROUND: gtklock 4.0.0 crashes when the focused monitor goes away
    # last, for example at resume. Upstream fixed it in v5. The powerbar
    # module is 4.0.0, so this adds only the fix. Remove this when nixpkgs
    # has gtklock 5. gtklock 4.0.0 also applies monitor-priority only at start.
    # After a resume, labwc gives the keyboard to the first lock window that
    # maps, and only the card has a password box. The second patch moves the
    # card to the window with the keyboard. It then builds the other window
    # again once, so labwc moves the keyboard to the priority monitor.
    package = pkgs.gtklock.overrideAttrs (old: {
      patches =
        (old.patches or [])
        ++ [
          (pkgs.fetchpatch {
            url = "https://github.com/jovanlanik/gtklock/commit/ae43dc2df2.patch";
            hash = "sha256-Bv+YURLoWdL1VmyzqNU46dbmD06CWtQJ00mAKd3juxs=";
          })
          ./gtklock-priority-on-hotplug.patch
        ];
    });
    modules = [pkgs.gtklock-powerbar-module];
    config = {
      main = {
        gtk-theme = "Adwaita-dark";
        layout = "${gtklockLayout}";
        time-format = "%H:%M";
        date-format = "%A, %-d %B";
        idle-hide = true;
        idle-timeout = 20;
        monitor-priority = "DP-2";
      };
      powerbar.show-labels = true;
    };
    style = ''
      window {
        background-color: #1d1f23;
        background-image: linear-gradient(rgba(17, 18, 21, 0.55), rgba(17, 18, 21, 0.55)), url("${wallpaper}");
        background-size: cover;
        background-position: center;
        background-repeat: no-repeat;
        color: #dddddd;
        font-family: "Noto Sans", sans-serif;
      }
      #clock-label { font-size: 112px; font-weight: 300; color: #f5f5f0; }
      #date-label { font-size: 22px; color: #bbbbbb; }
      #card {
        background-color: rgba(29, 31, 35, 0.94);
        border: 1px solid #363840;
        border-top: 3px solid #3f8ee8;
        padding: 28px 40px 24px 40px;
      }
      #lock-icon { font-family: "JetBrainsMono Nerd Font Propo"; font-size: 36px; color: #3f8ee8; }
      #lock-title { font-size: 12px; font-weight: 600; letter-spacing: 4px; color: #bbbbbb; }
      #user-label { font-size: 26px; font-weight: 600; margin-bottom: 14px; }
      #input-field {
        min-height: 44px;
        padding: 0 12px;
        font-size: 20px;
        letter-spacing: 6px;
        color: #dddddd;
        background: #15161a;
        border: 1px solid #363840;
        border-right: none;
        border-radius: 0;
        box-shadow: none;
        caret-color: #3f8ee8;
      }
      #input-field:focus { border-color: #3f8ee8; }
      #unlock-button {
        min-width: 46px;
        min-height: 44px;
        font-family: "JetBrainsMono Nerd Font Propo";
        font-size: 18px;
        color: #1d1f23;
        background: #3f8ee8;
        background-image: none;
        border: 1px solid #3f8ee8;
        border-radius: 0;
        box-shadow: none;
        text-shadow: none;
      }
      #unlock-button:hover { background: #6aa8f0; border-color: #6aa8f0; }
      #error-label { color: #f0544c; font-weight: 600; }
      #warning-label { color: #e5c07b; }
      #input-label { font-size: 12px; color: #888888; margin-top: 4px; }
      #powerbar-revealer { margin-bottom: 48px; }
      #powerbar-box button {
        min-height: 40px;
        padding: 0 16px;
        margin: 0 4px;
        color: #dddddd;
        background: rgba(29, 31, 35, 0.9);
        background-image: none;
        border: 1px solid #363840;
        border-radius: 0;
        box-shadow: none;
        text-shadow: none;
      }
      #powerbar-box button:hover { color: #3f8ee8; border-color: #3f8ee8; }
      #powerbar-box #poweroff-button:hover { color: #f0544c; border-color: #f0544c; }
    '';
  };

  # The colors match the bar of waybar and the labCombine-xbm theme. The
  # do-not-disturb mode hides new notifications. They stay in the history.
  environment.etc."xdg/custom1/mako.conf".text = ''
    font=monospace 11
    anchor=bottom-right
    default-timeout=5000
    background-color=#1d1f23
    text-color=#dddddd
    border-color=#363840

    [mode=do-not-disturb]
    invisible=1
  '';
}
