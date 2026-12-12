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
  ramScript = pkgs.writeShellScript "waybar-ram" ''
    ${pkgs.gawk}/bin/awk '
      /^MemTotal:/ {t=$2} /^MemFree:/ {f=$2} /^Buffers:/ {b=$2}
      /^Cached:/ {c=$2} /^SReclaimable:/ {r=$2}
      END {printf "%.2fG\n", (t-f-b-c-r)/1048576}' /proc/meminfo
  '';

  # The key bind, the idle timer, and the sleep hook use the same lock command.
  lockCmd = "${pkgs.swaylock}/bin/swaylock -f -C /etc/xdg/custom1/swaylock.conf";

  # The Super key and the launcher button on waybar use the same command.
  launcherCmd = "${pkgs.fuzzel}/bin/fuzzel --config=/etc/xdg/custom1/fuzzel.ini";

  # labwc window theme. labwc reads themes from share/themes. This copies only
  # labCombine-xbm from the labwc-themes repo. nixpkgs has no package for it.
  labCombineTheme = pkgs.runCommand "labcombine-xbm-theme" {} ''
    mkdir -p $out/share/themes
    cp -r ${pkgs.fetchFromGitHub {
      owner = "labwc";
      repo = "labwc-themes";
      rev = "d3f1ba669c0596aca95a6044183b70d2185fb1b3";
      hash = "sha256-CHIlYtWb0piy4tXYcadsTIY3VJ5AIyXNCYi1FV6K40k=";
    }}/labCombine-xbm $out/share/themes/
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

  # The network applet runs as a systemd user service in graphical-session.target.
  # It shows in the tray of waybar. The host config enables NetworkManager.
  programs.nm-applet.enable = true;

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
  ];

  # The user dconf database names the icon theme and the cursor theme
  # Qogir-Dark, and that theme is gone. A system default cannot override a
  # user value, but a lock can. Trade-off: a GUI cannot change these two keys.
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
        <!-- A left press on the desktop opened the root menu. "None" removes
             only this default binding. The right and middle press still
             open the menu. -->
        <context name="Root">
          <mousebind button="Left" action="Press">
            <action name="None" />
          </mousebind>
        </context>
      </mouse>
    </labwc_config>
  '';

  # WORKAROUND: GTK3 on Wayland has no primary monitor. A GTK3 panel or popup
  # lands on the monitor at position 0,0. The Budgie panel needed this. Waybar is pinned
  # to DP-2 (see waybar.json), so the panel does not need it. The popups of
  # other GTK3 programs still follow the monitor at 0,0. The script puts the
  # LG DP-2 at 0,0 and the Samsung HDMI-A-1 at x=-1920. The left-right order of
  # the screens does not change. The connector names and the positions are
  # specific to this desktop.
  #
  # WORKAROUND: Xwayland has no primary monitor. A game, for example a Proton
  # game, then picks the first monitor at 0,0. This is the 1080p Samsung
  # HDMI-A-1, so the game offers no 1440p mode. Set DP-2 as primary in Xwayland.
  # Xwayland starts on demand and stops 10 seconds after the last X client
  # exits. It loses the primary setting at each stop. The loop below sets the
  # primary again when the Xwayland PID changes. The loop connects to Xwayland
  # only when the PID changes. A connection at each poll would keep Xwayland
  # alive and use RAM. Polling is suboptimal. Xwayland has no start event.
  # TEST: The loop is off. The wlr-randr line puts DP-2 at 0,0, and that is
  # possibly enough. Start a Proton game. If it offers 1440p, delete the loop.
  # If it does not, remove the "#" from the loop line.
  #
  # labwc-session.target binds graphical-session.target. User services that
  # need the session start from it, for example the foot server and nm-applet.
  # labwc imports WAYLAND_DISPLAY into systemd before it runs this file.
  # See labwc(1).
  #
  # labwc has no DPMS command. wlopm switches the outputs off and on.
  environment.etc."xdg/labwc/autostart" = {
    mode = "0755";
    text = ''
      (sleep 1; ${pkgs.wlr-randr}/bin/wlr-randr --output DP-2 --pos 0,0 --output HDMI-A-1 --pos -1920,0) &
      #(last=; while sleep 3; do pid=$(${pkgs.procps}/bin/pgrep -x Xwayland) || continue; [ "$pid" = "$last" ] || { ${pkgs.xrandr}/bin/xrandr --output DP-2 --primary && last=$pid; }; done) &
      systemctl --user --no-block start labwc-session.target
      ${pkgs.waybar}/bin/waybar -c /etc/xdg/custom1/waybar.json -s /etc/xdg/custom1/waybar.css &
      ${pkgs.mako}/bin/mako --config /etc/xdg/custom1/mako.conf &
      ${pkgs.swaybg}/bin/swaybg -c '#1a1b26' &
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
    modules-right = ["tray" "pulseaudio" "network" "custom/ram" "custom/power"];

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
      format = "⏻";
      tooltip = false;
      on-click = "${powerMenu}";
    };
    clock.format = "{:%Y-%m-%d %H:%M}";
    pulseaudio.on-click = "${pkgs.pavucontrol}/bin/pavucontrol";
    network = {
      format-wifi = "WIFI: {essid}";
      format-disconnected = "OFFLINE";
    };
    "custom/ram" = {
      exec = "${ramScript}";
      interval = 2;
      format = "RAM: {}";
      tooltip = false;
    };
  };

  environment.etc."xdg/custom1/waybar.css".text = ''
    /* Noto Sans is a proportional UI font. The Nerd Font icons come from the
       fontconfig fallback. "tnum" gives the digits equal width, so the clock
       and the RAM value do not move the other modules. */
    * { font-family: "Noto Sans", sans-serif; font-size: 15px; font-feature-settings: "tnum"; border: none; border-radius: 0; }
    window#waybar { background: #111111; color: #eeeeee; }
    #taskbar button { padding: 0 8px; color: #888888; }
    #taskbar button.active { color: #ffffff; background: #333333; }
    #clock, #pulseaudio, #network, #custom-ram, #tray, #custom-power, #custom-launcher { padding: 0 10px; }
    #custom-power, #custom-launcher { font-size: 18px; }
    /* The divider uses the window border color of the theme. The top and
       bottom margins make the line shorter than the bar. */
    /* The Nerd Font logo is wider than its cell, so the right padding is larger. */
    #custom-launcher { margin: 10px 12px 10px 0; padding-right: 18px; border-right: 1px solid #363840; }
  '';

  # Fuzzel has no daemon. labwc starts it on demand, so the idle cost is 0 MB.
  # The colors and the flat 1 px border match the labCombine-xbm theme
  # (themerc). The format is RRGGBBAA.
  environment.etc."xdg/custom1/fuzzel.ini".text = ''
    [main]
    font=JetBrains Mono:size=12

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

  # The colors come from the labCombine-xbm theme. They no longer match
  # sway.nix.
  environment.etc."xdg/custom1/swaylock.conf".text = ''
    color=1d1f23
    font=Noto Sans
    font-size=16
    indicator-radius=60
    show-failed-attempts
    line-uses-inside
    inside-color=1d1f23
    inside-clear-color=1d1f23
    inside-ver-color=1d1f23
    inside-wrong-color=1d1f23
    ring-color=363840
    ring-clear-color=363840
    ring-ver-color=3f8ee8
    ring-wrong-color=f0544c
    key-hl-color=3f8ee8
    bs-hl-color=f0544c
    text-color=dddddd
    text-clear-color=dddddd
    text-ver-color=dddddd
    text-wrong-color=dddddd
  '';

  # The colors match the dark bar of waybar.
  environment.etc."xdg/custom1/mako.conf".text = ''
    font=monospace 11
    anchor=bottom-right
    default-timeout=5000
    background-color=#111111
    text-color=#eeeeee
    border-color=#333333
  '';
}
