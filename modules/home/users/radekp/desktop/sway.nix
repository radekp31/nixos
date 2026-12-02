{pkgs, ...}: let
  # Waybar "memory" computes used = MemTotal - MemAvailable. MemAvailable
  # subtracts about 0.4 GB of kernel reserve that nothing uses, so the number
  # reads too high. This script uses the htop formula instead.
  ramScript = pkgs.writeShellScript "waybar-ram" ''
    ${pkgs.gawk}/bin/awk '
      /^MemTotal:/ {t=$2} /^MemFree:/ {f=$2} /^Buffers:/ {b=$2}
      /^Cached:/ {c=$2} /^SReclaimable:/ {r=$2}
      END {printf "%.2fG\n", (t-f-b-c-r)/1048576}' /proc/meminfo
  '';
in {
  # Luakit is the light browser for the sway session (WebKitGTK).
  home.packages = [pkgs.luakit];

  # Default browser in sway only. The desktop-specific file ranks above
  # ~/.config/mimeapps.list when XDG_CURRENT_DESKTOP is sway. GNOME keeps
  # Firefox. Do not use xdg.mimeApps: it replaces the mutable mimeapps.list.
  xdg.configFile."sway-mimeapps.list".text = ''
    [Default Applications]
    x-scheme-handler/http=luakit.desktop
    x-scheme-handler/https=luakit.desktop
    text/html=luakit.desktop
    application/xhtml+xml=luakit.desktop
  '';

  # Fuzzel has no daemon. Sway starts it on demand, so the idle cost is 0 MB.
  programs.fuzzel = {
    enable = true;
    settings.main.font = "JetBrains Mono:size=12";
  };

  programs.swaylock = {
    enable = true;
    settings = {
      color = "000000";
      font-size = 16;
      indicator-idle-visible = false;
      indicator-radius = 60;
      line-color = "ffffff";
      show-failed-attempts = true;
    };
  };

  # Waybar: minimal single bar
  programs.waybar = {
    enable = true;
    settings = {
      mainBar = {
        layer = "top";
        position = "top";
        height = 24;
        modules-left = ["sway/workspaces" "sway/mode"];
        modules-center = ["clock"];
        modules-right = ["pulseaudio" "network" "custom/ram" "battery"];

        clock.format = "{:%Y-%m-%d %H:%M}";
        "custom/ram" = {
          exec = "${ramScript}";
          interval = 2;
          format = "RAM: {}";
          tooltip = false;
        };
        battery.format = "BAT: {capacity}%";
        network.format-wifi = "WIFI: {essid}";
        network.format-disconnected = "OFFLINE";
      };
    };
    style = ''
      * { font-family: monospace; font-size: 12px; border: none; border-radius: 0; }
      window#waybar { background: #111111; color: #eeeeee; }
      #workspaces button { padding: 0 6px; color: #888888; }
      #workspaces button.focused { color: #ffffff; background: #333333; }
      #clock, #pulseaudio, #network, #custom-ram, #battery { padding: 0 8px; }
    '';
  };

  wayland.windowManager.sway = {
    enable = true;
    # Use the system sway wrapper from programs.sway. The Home Manager copy
    # hid it in PATH and lost --unsupported-gpu.
    package = null;
    # Required with a null package: the config check needs the sway binary.
    checkConfig = false;
    config = rec {
      modifier = "Mod4"; # Super key
      terminal = "foot";
      menu = "fuzzel";

      bars = [{command = "waybar";}];

      keybindings = pkgs.lib.mkOptionDefault {
        "${modifier}+Escape" = "exec swaylock -f";
      };

      gaps = {
        inner = 4;
        outer = 0;
      };

      window.border = 1;
    };
  };
}
