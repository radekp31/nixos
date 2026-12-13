# modules/home/apps/foot/default.nix
{pkgs, ...}: {
  programs.foot = {
    enable = true;
    settings = {
      main = {
        term = "xterm-256color";
        dpi-aware = "yes";
        font = "JetBrains Mono:size=14.5";
        initial-window-size-chars = "130x35";

        # Launch tmux directly on foot startup
        shell = "${pkgs.tmux}/bin/tmux new-session -A -s main";
      };
      csd.preferred = "none";

      mouse = {
        hide-when-typing = "yes";
      };
    };
  };

  home.packages = with pkgs; [
    jetbrains-mono
  ];

  # The foot server (foot.service) starts with graphical-session.target.
  # labwc does not start this target itself. The labwc autostart in
  # modules/system/apps/desktop/custom1 starts it.
  programs.foot.server.enable = true;
}
