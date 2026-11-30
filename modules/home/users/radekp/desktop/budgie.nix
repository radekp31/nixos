{pkgs, ...}: {
  # WORKAROUND: Budgie 10.10 puts the panels on GDK monitor 0, because GTK3 on
  # Wayland has no primary monitor. The first output that labwc announces is
  # HDMI-A-1. This script switches HDMI-A-1 off and on, so the LG DP-2 comes
  # first. The connector names and the positions are specific to this desktop.
  # Remove this file when Budgie gets real primary monitor support.
  xdg.configFile."budgie-desktop/labwc/autostart" = {
    executable = true;
    text = ''
      (sleep 1; ${pkgs.wlr-randr}/bin/wlr-randr --output HDMI-A-1 --off; sleep 1; ${pkgs.wlr-randr}/bin/wlr-randr --output HDMI-A-1 --on --mode 1920x1080@60 --pos 0,0 --output DP-2 --pos 1920,0) &
    '';
  };
}
