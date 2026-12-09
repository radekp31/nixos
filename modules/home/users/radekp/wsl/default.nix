{osConfig, ...}: {
  imports = [
    ./packages.nix
    ../../../shells/zsh
    ../../../colorschemes/taerminal
    ../../../apps/tmux
  ];
  home.username = osConfig.my.user.name;
  home.homeDirectory = osConfig.my.user.home;

  programs.git = {
    enable = true;
    includes = [
      {path = "/etc/nixos/local/work.gitconfig";}
    ];
    settings = {
      user = {
        name = osConfig.my.user.fullName;
      };
      init.defaultBranch = "main";
      safe.directory = "/etc/nixos";
      pull.rebase = true;
    };
  };

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    includes = ["/etc/nixos/local/work-ssh.config"];
    settings = {
      # Personal GitHub account
      "github.com" = {
        hostname = "github.com";
        user = "git";
        identityFile = "~/.ssh/github_personal";
      };
    };
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  xdg.configFile."wezterm/wezterm.lua".source = ../../../apps/wezterm/wezterm.lua;

  # This value determines the Home Manager release that your
  # configuration is compatible with. This helps avoid breakage
  # when a new Home Manager release introduces backwards
  # incompatible changes.
  #
  # You can update Home Manager without changing this value. See
  # the Home Manager release notes for a list of state version
  # changes in each release.
  home.stateVersion = "25.05";
}
