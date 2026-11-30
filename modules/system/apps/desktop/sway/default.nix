# Minimal sway session. greetd with tuigreet lists this session (the tuigreet module reads sessionData).
{pkgs, ...}: {
  programs.sway = {
    enable = true;
    wrapperFeatures.gtk = true;
    extraOptions = ["--unsupported-gpu"];
    extraSessionCommands = ''
      export SDL_VIDEODRIVER=wayland
      export WLR_NO_HARDWARE_CURSORS=1 # Prevents invisible cursor on NVIDIA
    '';
  };

  environment.systemPackages = with pkgs; [
    wl-clipboard
    slurp
  ];
}
