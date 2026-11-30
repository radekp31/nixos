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

  systemd.user.services.foot-server = {
    Unit = {
      Description = "Foot Terminal Server";
      After = ["graphical-session-pre.target"];
      PartOf = ["graphical-session.target"];
    };
    Service = {
      ExecStart = "${pkgs.foot}/bin/foot --server";
      Restart = "always";
    };
    Install = {
      WantedBy = ["graphical-session.target"];
    };
  };
}
