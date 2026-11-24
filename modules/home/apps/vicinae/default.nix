{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}: {
  # Vicinae launcher. It replaces KRunner on Plasma. The catppuccin module
  # themes it, because catppuccin.enable is on.
  programs.vicinae = {
    enable = true;
    systemd.enable = true; # starts with graphical-session.target
    # Set all settings here, not in the vicinae GUI. A GUI change replaces the
    # Home Manager link with a file, and the next activation then fails.
    settings = {
      # catppuccin sets iconTheme to "Catppuccin <Flavor> <Accent>". No package
      # installs a theme with that name, so vicinae shows no app icons. Use the
      # GTK icon theme (catppuccin Papirus) instead.
      #theme.light.iconTheme = lib.mkForce config.gtk.iconTheme.name;
      #theme.dark.iconTheme = lib.mkForce config.gtk.iconTheme.name;
      # The GUI choice. mkForce overrides the catppuccin theme for dark mode only.
      theme.dark.name = lib.mkForce "vicinae-dark";
      keybinds = {
        "navigation.down" = "alt+TAB";
        "navigation.up" = "alt+shift+?";
      };
      providers.shortcuts.enabled = true;
    };
  };

  # Start the vicinae server only in GNOME. Sway uses fuzzel, which has no
  # daemon. The server, its Node runtime and its file indexer use about 250 MB.
  systemd.user.services.vicinae.Unit.ConditionEnvironment = "XDG_CURRENT_DESKTOP=GNOME";

  # GNOME: Super+Tab opens vicinae, Alt+Tab opens the vicinae window list.
  # GNOME binds both keys to its app switcher by default. A shortcut that is in
  # both lists conflicts, so the GNOME app switcher keeps only Super+comma.
  # This replaces the whole custom-keybindings list. Add other custom
  # shortcuts here too.
  dconf.settings = let
    vicinae = lib.getExe config.programs.vicinae.package;
    path = "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings";
  in {
    "org/gnome/desktop/wm/keybindings".switch-applications = ["<Super>comma"];
    # Lock screen without Super. The user dconf database wins over the system
    # one, so this lives here and not in the system dconf profile.
    "org/gnome/settings-daemon/plugins/media-keys".screensaver = ["<Control><Alt>l"];
    "org/gnome/settings-daemon/plugins/media-keys".custom-keybindings = [
      "${path}/custom0/"
      "${path}/custom1/"
    ];
    "${lib.removePrefix "/" path}/custom0" = {
      name = "Vicinae launcher";
      binding = "<Super>Tab";
      command = "${vicinae} open";
    };
    "${lib.removePrefix "/" path}/custom1" = {
      name = "Vicinae window list";
      binding = "<Alt>Tab";
      command = "${vicinae} cmd launch wm:switch-windows";
    };
  };

  # Plasma: move Alt+Space and Alt+F2 from KRunner to "vicinae toggle".
  # kglobalaccel separates shortcuts with a tab. kglobalshortcutsrc is mutable
  # Plasma state that kglobalaccel also writes, so set only these two keys. The
  # change applies at the next Plasma login. Runs only on hosts with Plasma.
  home.activation.vicinaeShortcut = lib.mkIf osConfig.services.desktopManager.plasma6.enable (
    lib.hm.dag.entryAfter ["writeBoundary"] ''
      rc=${config.xdg.configHome}/kglobalshortcutsrc
      kw=${pkgs.kdePackages.kconfig}/bin/kwriteconfig6
      run $kw --file "$rc" --group services --group org.kde.krunner.desktop --key _launch ""
      run $kw --file "$rc" --group services --group vicinae.desktop --key toggle $'Alt+Space\tAlt+F2'
    ''
  );
}
