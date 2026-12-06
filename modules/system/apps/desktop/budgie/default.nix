# Budgie on Wayland with labwc. gtklock locks the screen, so GDM is not needed. tuigreet lists the session.
{
  services.desktopManager.budgie.enable = true;

  # The Budgie module enables nm-applet. budgie-session starts nm-applet through
  # XDG autostart. The Budgie session also starts graphical-session.target
  # (see the labwc autostart in the Home Manager budgie.nix). Do not start a
  # second nm-applet from this service in Budgie.
  systemd.user.services.nm-applet.unitConfig.ConditionEnvironment = "!XDG_CURRENT_DESKTOP=Budgie";
}
