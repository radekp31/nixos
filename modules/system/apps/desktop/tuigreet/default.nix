# tuigreet: a text greeter for greetd. It draws on the kernel console.
# This module sets the console font to ter-v22b.
{
  config,
  pkgs,
  ...
}: {
  # The ter-v22b font makes the greeter text large and readable on the 1440p
  # screen. This module sets the font. No other module sets it.
  console = {
    earlySetup = true;
    font = "ter-v22b"; # Terminus bold, 22px; try ter-v24b or ter-v28b on a 4K screen
    packages = [pkgs.terminus_font];
    #colors = [
    #  "1a1b26" "f7768e" "9ece6a" "e0af68"
    #  "7aa2f7" "bb9af7" "7dcfff" "a9b1d6"
    #  "414868" "f7768e" "9ece6a" "e0af68"
    #  "7aa2f7" "bb9af7" "7dcfff" "c0caf5"
    #];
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

    [theme]
    border = "blue"
    text = "cyan"
    prompt = "green"
    time = "blue"
  '';
}
