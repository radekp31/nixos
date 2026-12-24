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
  ramScript = pkgs.replaceVarsWith {
    src = ./waybar/ram.sh;
    isExecutable = true;
    replacements = {
      shell = pkgs.runtimeShell;
      inherit (pkgs) gawk;
    };
  };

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

  listMenu = pkgs.replaceVarsWith {
    src = ./waybar/list-menu.sh;
    isExecutable = true;
    replacements = {
      shell = pkgs.runtimeShell;
      inherit (pkgs) coreutils fuzzel;
    };
  };

  sysInfo = pkgs.replaceVarsWith {
    src = ./waybar/sys-info.sh;
    isExecutable = true;
    replacements = {
      shell = pkgs.runtimeShell;
      inherit (pkgs) procps coreutils lm_sensors gawk jq;
      inherit t2 nvidiaSmi systemctl;
    };
  };

  diskInfo = pkgs.replaceVarsWith {
    src = ./waybar/disk-info.sh;
    isExecutable = true;
    replacements = {
      shell = pkgs.runtimeShell;
      inherit (pkgs) coreutils gawk;
      inherit t2;
    };
  };

  netInfo = pkgs.replaceVarsWith {
    src = ./waybar/net-info.sh;
    isExecutable = true;
    replacements = {
      shell = pkgs.runtimeShell;
      inherit (pkgs) gawk coreutils;
      inherit t2 nmcli bluetoothctl;
    };
  };

  # The key bind, the idle timer, and the sleep hook use the same lock command.
  lockCmd = "${pkgs.replaceVarsWith {
    src = ./gtklock/lock.sh;
    isExecutable = true;
    replacements = {
      shell = pkgs.runtimeShell;
      gtklock = config.programs.gtklock.package;
      inherit (pkgs) coreutils;
    };
  }}";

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
    cp ${./theme/labcombine-gtk.css} $out/share/themes/labCombine-xbm/gtk-3.0/gtk.css
  '';

  # The Print key runs this script.
  screenshot = pkgs.replaceVarsWith {
    src = ./labwc/screenshot.sh;
    isExecutable = true;
    replacements = {
      shell = pkgs.runtimeShell;
      inherit (pkgs) slurp grim;
      wlClipboard = pkgs.wl-clipboard;
    };
  };

  # The volume keys call wpctl. It is a binary of the WirePlumber package.
  wpctl = "${config.services.pipewire.wireplumber.package}/bin/wpctl";

  powerMenu = pkgs.replaceVarsWith {
    src = ./waybar/power-menu.sh;
    isExecutable = true;
    replacements = {
      shell = pkgs.runtimeShell;
      inherit (pkgs) fuzzel labwc;
      inherit lockCmd;
    };
  };

  # The Material Design bell (U+F009A) and the crossed bell (U+F009B) of the
  # Nerd Font. Nix strings have no \u escape, so fromJSON makes the
  # characters. These code points are above U+FFFF, so the JSON string holds
  # a surrogate pair.
  bell = builtins.fromJSON ''"\uDB80\uDC9A"'';
  bellSlash = builtins.fromJSON ''"\uDB80\uDC9B"'';

  notifyState = pkgs.replaceVarsWith {
    src = ./waybar/notify-state.sh;
    isExecutable = true;
    replacements = {
      shell = pkgs.runtimeShell;
      inherit (pkgs) mako gnugrep;
      inherit bell bellSlash;
    };
  };

  notifyMenu = pkgs.replaceVarsWith {
    src = ./waybar/notify-menu.sh;
    isExecutable = true;
    replacements = {
      shell = pkgs.runtimeShell;
      inherit (pkgs) mako gnugrep jq coreutils fuzzel procps;
    };
  };

  # The waybar layout item and the Win+Space keybind use this script.
  kblayoutMenu = pkgs.replaceVarsWith {
    src = ./waybar/keyboard-layout.sh;
    isExecutable = true;
    replacements = {
      shell = pkgs.runtimeShell;
      inherit (pkgs) coreutils gnugrep fuzzel labwc procps;
    };
  };

  # The desktop and the lock screen use the same image. It is the 1920x1080
  # original, upscaled to 2560x1440 for the LG DP-2.
  wallpaper = ../../../../../extra/wallpapers/23970563-nixos-wallpapers-2560x1440.png;
in {
  # The ter-v22b font makes the greeter text large and readable on the 1440p
  # screen. This module sets the font. No other module sets it.
  console = {
    earlySetup = true;
    font = "ter-v22b"; # Terminus bold, 22px; try ter-v24b or ter-v28b on a 4K screen
    packages = [pkgs.terminus_font];
    # The 16 console colors, based on the labCombine-xbm theme. tuigreet can
    # use only these 16 colors, so tuigreet/config.toml refers to them by name.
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

  environment.etc."tuigreet/config.toml".source = ./tuigreet/config.toml;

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

  services.xserver.xkb = {
    # 1st: US QWERTY | 2nd: US Colemak-DHm | 3rd: Czech (QWERTZ)
    layout = "us,us,cz"; # or "us,de", etc.
    variant = ",colemak_dh_ortho,";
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
  environment.etc."xdg/labwc/environment".source = ./labwc/environment;

  environment.etc."xdg/labwc/rc.xml".source = pkgs.replaceVars ./labwc/rc.xml {
    inherit launcherCmd lockCmd screenshot wpctl kblayoutMenu;
    inherit (pkgs) procps;
    DEFAULT_AUDIO_SINK = null;
  };

  environment.etc."xdg/labwc/autostart" = {
    mode = "0755";
    source = pkgs.replaceVars ./labwc/autostart {
      inherit (pkgs) procps xrandr waybar mako swaybg swayidle wlopm polkit_gnome blueman;
      wlrRandr = pkgs.wlr-randr;
      inherit wallpaper lockCmd;
    };
  };

  environment.etc."xdg/labwc/shutdown" = {
    mode = "0755";
    source = ./labwc/shutdown;
  };

  # Waybar: one bar on each monitor, because waybar.json has no "output" key.
  # It lists the windows, shows the clock in the center, and shows the tray
  # and the status on the right.
  # waybar.json has no comments, because jq must read it. The notes are here.
  # The bar height is 48 px, the height of the Windows 11 taskbar at 100% scale.
  # custom/launcher: the NixOS logo from the Nerd Fonts (U+F313). It opens fuzzel.
  # custom/notification: waybar starts the click command and does not wait for
  # it. With exec-on-event, the state script can run first and show the old
  # state. The click command no longer toggles. It opens a menu. The menu sends
  # signal 8 after a toggle. The signal runs the state script. The Nix wrapper
  # names the process .waybar-wrapped, so the pattern must not use -x.
  # clock: a click opens gsimplecal. A second click closes it. It has no
  # daemon, so the idle cost is 0 MB. GTK_THEME applies the labCombine-xbm
  # colors to gsimplecal only. Other GTK apps keep Adwaita.
  # custom/sys, disk, network, bluetooth: a click on one of these four items
  # opens a read-only list in fuzzel. The bluetooth item opens the network
  # list, which ends with Bluetooth.
  environment.etc."xdg/custom1/waybar.json".source = pkgs.replaceVars ./waybar/waybar.json {
    inherit launcherCmd powerMenu notifyState notifyMenu ramScript sysInfo diskInfo netInfo listMenu kblayoutMenu;
    inherit (pkgs) mako gsimplecal pavucontrol;
  };

  environment.etc."xdg/custom1/waybar.css".source = ./waybar/waybar.css;

  # Fuzzel has no daemon. labwc starts it on demand, so the idle cost is 0 MB.
  # The colors and the flat 1 px border match the labCombine-xbm theme
  # (themerc). The border, the prompt, the match and the selection use the blue
  # accent of the theme. All fuzzel menus, the status lists too, use this blue
  # accent. The format is RRGGBBAA.
  # With keyboard-focus=on-demand, a click on another window takes the keyboard
  # focus, and fuzzel exits. The default exclusive mode never gives it away.
  environment.etc."xdg/custom1/fuzzel.ini".source = ./fuzzel/fuzzel.ini;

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
        layout = "${./gtklock/layout.ui}";
        style = "${pkgs.replaceVars ./gtklock/style.css {inherit wallpaper;}}";
        time-format = "%H:%M";
        date-format = "%A, %-d %B";
        idle-hide = true;
        idle-timeout = 20;
        monitor-priority = "DP-2";
      };
      powerbar.show-labels = true;
    };
  };

  # The colors match the bar of waybar and the labCombine-xbm theme. The
  # do-not-disturb mode hides new notifications. They stay in the history.
  environment.etc."xdg/custom1/mako.conf".source = ./mako/mako.conf;
}
