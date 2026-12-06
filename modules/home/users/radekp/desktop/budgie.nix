{
  lib,
  pkgs,
  ...
}: {
  # WORKAROUND: GTK3 on Wayland has no primary monitor. Budgie 10.10 puts the
  # panel, the notifications, and the popups on the monitor at position 0,0.
  # Tested 2026-12-01: the order of the outputs does not matter. The old script
  # switched HDMI-A-1 off and on to change the order. It failed, because the
  # panel stayed on HDMI-A-1 at 0,0. The script now puts the LG DP-2 at 0,0 and
  # the Samsung HDMI-A-1 at x=-1920. The left-right order of the screens does
  # not change. The panel follows the change at run time, so no race exists.
  # The connector names and the positions are specific to this desktop.
  # Remove this file when Budgie gets real primary monitor support.
  #
  # WORKAROUND: Xwayland has no primary monitor. A game, for example a Proton
  # game, then picks the first monitor at 0,0. This is the 1080p Samsung
  # HDMI-A-1, so the game offers no 1440p mode. Set DP-2 as primary in Xwayland.
  # Xwayland starts on demand and stops 10 seconds after the last X client
  # exits. It loses the primary setting at each stop. The loop below sets the
  # primary again when the Xwayland PID changes. The loop connects to Xwayland
  # only when the PID changes. A connection at each poll would keep Xwayland
  # alive and use RAM. Polling is suboptimal. Xwayland has no start event.
  xdg.configFile."budgie-desktop/labwc/autostart" = {
    executable = true;
    text = ''
      (sleep 1; ${pkgs.wlr-randr}/bin/wlr-randr --output DP-2 --pos 0,0 --output HDMI-A-1 --pos -1920,0) &
      (last=; while sleep 3; do pid=$(${pkgs.procps}/bin/pgrep -x Xwayland) || continue; [ "$pid" = "$last" ] || { ${pkgs.xrandr}/bin/xrandr --output DP-2 --primary && last=$pid; }; done) &
      systemctl --user --no-block start labwc-session.target
    '';
  };

  # budgie-session runs with --builtin, so it does not start
  # graphical-session.target. User services that need the session (for
  # example the foot server) then do not start. labwc ships
  # labwc-session.target, which binds graphical-session.target. The autostart
  # above starts it, and this file stops it when labwc exits. labwc imports
  # WAYLAND_DISPLAY into systemd before it runs the autostart. See labwc(1).
  xdg.configFile."budgie-desktop/labwc/shutdown" = {
    executable = true;
    text = ''
      systemctl --user stop graphical-session.target
    '';
  };

  # Budgie 10.10 writes the labwc rc.xml itself, so Home Manager cannot link the
  # file. The Budgie template has an empty action for the four move-to-monitor
  # keys (Super+Shift+Arrow, the GNOME keys). Replace each empty action with the
  # labwc MoveToOutput action. The bridge keeps the user actions and changes
  # only the key attributes. The sed pattern matches only the empty action, so
  # a second run changes nothing. The file does not exist before the first
  # Budgie login. Activate again after that login.
  # RACE: The running Budgie bridge keeps the old rc.xml in memory. It writes
  # the file again at each relevant dconf change. A rebuild that changes a key
  # in the dconf block below, while you are logged in, undoes this patch. The
  # next boot activation applies the patch again, before the bridge starts.
  # WORKAROUND: Budgie has no action for these keys. A Budgie update that
  # changes the rc.xml version replaces the keyboard section. Then run the
  # activation again.
  home.activation.budgieMoveToMonitor = lib.hm.dag.entryAfter ["writeBoundary"] ''
    rc="$HOME/.config/budgie-desktop/labwc/rc.xml"
    if [ -f "$rc" ]; then
      for d in left right up down; do
        run ${pkgs.gnused}/bin/sed -i \
          "/bridge=\"wm.keybindings\\/move-to-monitor-$d\"/{n;s|<action name=\"\" command=\"\" />|<action name=\"MoveToOutput\" direction=\"$d\" wrap=\"no\" />|}" \
          "$rc"
      done
    fi
  '';

  # Panel, applets, window manager, and Raven, copied from the dconf dump of
  # 2026-11-30. The applet and the panel IDs are fixed UUIDs, so the references
  # between the keys stay valid. Home Manager resets these keys at each
  # activation. A change in the Budgie GUI lasts only until the next activation.
  # An applet that you add in the GUI is not listed here. Add it to this file.
  dconf.settings = {
    "com/solus-project/budgie-panel" = {
      builtin-theme = false;
      dark-theme = true;
      # Level 1 stops Budgie from rebuilding the default panel layout.
      migration-level = 1;
      panels = ["00305552-ed01-11f1-af03-0c9d9282bb17"];
    };

    "com/solus-project/budgie-panel/panels/{00305552-ed01-11f1-af03-0c9d9282bb17}" = {
      applets = [
        "0048c010-ed01-11f1-af03-0c9d9282bb17"
        "003e8ece-ed01-11f1-af03-0c9d9282bb17"
        "003076f4-ed01-11f1-af03-0c9d9282bb17"
        "00487dbc-ed01-11f1-af03-0c9d9282bb17"
        "003d5e8c-ed01-11f1-af03-0c9d9282bb17"
        "003d999c-ed01-11f1-af03-0c9d9282bb17"
        "003dd4a2-ed01-11f1-af03-0c9d9282bb17"
      ];
      enable-shadow = true;
      location = "bottom";
      size = 36;
      spacing = 2;
      transparency = "none";
    };

    "com/solus-project/budgie-panel/applets/{003076f4-ed01-11f1-af03-0c9d9282bb17}" = {
      alignment = "start";
      name = "Budgie Menu";
      position = 0;
    };
    "com/solus-project/budgie-panel/applets/{003d5e8c-ed01-11f1-af03-0c9d9282bb17}" = {
      alignment = "start";
      name = "Icon Task List";
      position = 1;
    };
    "com/solus-project/budgie-panel/applets/{003d999c-ed01-11f1-af03-0c9d9282bb17}" = {
      alignment = "end";
      name = "System Tray";
      position = 0;
    };
    "com/solus-project/budgie-panel/applets/{003dd4a2-ed01-11f1-af03-0c9d9282bb17}" = {
      alignment = "end";
      name = "Notifications";
      position = 1;
    };
    "com/solus-project/budgie-panel/applets/{003e8ece-ed01-11f1-af03-0c9d9282bb17}" = {
      alignment = "end";
      name = "Status Indicator";
      position = 2;
    };
    "com/solus-project/budgie-panel/applets/{00487dbc-ed01-11f1-af03-0c9d9282bb17}" = {
      alignment = "end";
      name = "Clock";
      position = 3;
    };
    "com/solus-project/budgie-panel/applets/{0048c010-ed01-11f1-af03-0c9d9282bb17}" = {
      alignment = "end";
      name = "Raven Trigger";
      position = 4;
    };

    "com/solus-project/budgie-panel/instance/icon-tasklist/{003d5e8c-ed01-11f1-af03-0c9d9282bb17}" = {
      pinned-launchers = [
        "nemo.desktop"
        "vlc.desktop"
        "foot-server.desktop"
        "firefox-esr.desktop"
      ];
    };

    # labwc rejects the key name "Super" (log: "Invalid keybind: Super"), so
    # the Super key never opened the Budgie Menu. Super_L is a valid key name.
    # The bridge turns this key into a labwc keybind that fires on release.
    # Then Super+Tab, Super+Shift+Arrow, and the other Super combinations
    # still work.
    "org/gnome/mutter".overlay-key = "Super_L";

    "com/solus-project/budgie-wm" = {
      button-layout = "appmenu:minimize,maximize,close";
      button-style = "traditional";
      center-windows = true;
      disable-night-light-on-fullscreen = false;
    };

    "org/buddiesofbudgie/budgie-desktop-view" = {
      icon-size = "normal";
      show = true;
      show-active-mounts = true;
      show-home-folder = true;
      show-trash-folder = true;
    };

    # Raven side panel: calendar, sound output, sound input, media controls.
    "org/buddiesofbudgie/budgie-desktop/raven/widgets" = {
      initialized = true;
      uuids = [
        "e1e4ba84-96cf-487b-92b8-e1b6f36b39bd"
        "1db4c814-c205-4f04-b929-d88d3a667087"
        "a26c5d33-10b4-4afa-8b29-b0bd1d24fab4"
        "aa72fd5e-a789-41aa-9ecb-28d72f6a5978"
      ];
    };
    "org/buddiesofbudgie/budgie-desktop/raven/widgets/instance-info/e1e4ba84-96cf-487b-92b8-e1b6f36b39bd".module = "org.buddiesofbudgie.budgie-desktop.raven.widget.Calendar.so";
    "org/buddiesofbudgie/budgie-desktop/raven/widgets/instance-info/1db4c814-c205-4f04-b929-d88d3a667087".module = "org.buddiesofbudgie.budgie-desktop.raven.widget.SoundOutput.so";
    "org/buddiesofbudgie/budgie-desktop/raven/widgets/instance-info/a26c5d33-10b4-4afa-8b29-b0bd1d24fab4".module = "org.buddiesofbudgie.budgie-desktop.raven.widget.SoundInput.so";
    "org/buddiesofbudgie/budgie-desktop/raven/widgets/instance-info/aa72fd5e-a789-41aa-9ecb-28d72f6a5978".module = "org.buddiesofbudgie.budgie-desktop.raven.widget.MediaControls.so";
  };
}
