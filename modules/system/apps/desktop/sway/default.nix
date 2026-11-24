{pkgs, ...}: {
  # Enable Sway and required XDG portals/polkit
  programs.sway = {
    enable = true;
    wrapperFeatures.gtk = true;
    extraOptions = ["--verbose" "--debug" "--unsupported-gpu"];
    extraSessionCommands = ''
      export SWAY_UNSUPPORTED_GPU=true
      export SDL_VIDEODRIVER=wayland
    '';
  };

  environment.etc."sway/config".text = ''
    set $mod Mod4

    # Start Waybar and Tray Applets
    exec waybar
    exec nm-applet --indicator
    exec /run/current-system/sw/libexec/polkit-gnome-authentication-agent-1

    # Focus follows mouse (Standard i3/Sway behavior)
    focus_follows_mouse yes

    #bindsym $mod+Space exec ${pkgs.wofi}/bin/wofi --show drun
    bindsym $mod+Shift+c reload
    bindsym $mod+Return exec ${pkgs.foot}/bin/foot
    bindsym $mod+Shift+q kill
    bindsym $mod+Shift+e exec swaymsg exit

    # Optional: include default sway gaps/borders if you want it to look less 'raw'
    default_border pixel 2
    gaps inner 5
  '';
  # 4. Sway Window Manager

  boot.kernelParams = ["quiet" "loglevel=3"];

  services.greetd = {
    enable = true;
    settings = {
      default_session = {
        command = builtins.concatStringsSep " " [
          "${pkgs.tuigreet}/bin/tuigreet"
          "--time"
          "--asterisks"
          "--remember"
          "--cmd 'dbus-run-session sway --unsupported-gpu'" # --config /etc/sway/config
        ];
        user = "greeter";
      };
    };
  };

  # Ensure greetd does not clash with systemd-getty on tty1
  systemd.services.greetd.serviceConfig = {
    Type = "idle";
    StandardInput = "tty";
    StandardOutput = "tty";
    StandardError = "journal";
    TTYReset = true;
    TTYVHangup = true;
    TTYVTDisallocate = true;
  };

  # Required for screen sharing, file pickers, and keyring
  xdg.portal = {
    enable = true;
    wlr.enable = true;
    extraPortals = [pkgs.xdg-desktop-portal-gtk];
  };

  security.pam.services.swaylock = {};

  # Install system-wide dependencies
  environment.systemPackages = with pkgs; [
    wl-clipboard
    grim
    slurp
    brightnessctl
  ];
}
