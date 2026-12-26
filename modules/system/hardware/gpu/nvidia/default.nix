{
  config,
  pkgs,
  lib,
  ...
}: let
  isWSL = config.networking.hostName == "dt-wsl-nix";
in {
  #Accept NVIDIA licence
  #nixpkgs.config.nvidia.acceptLicense = true; # moved to configurations.nix

  # Enable OpenGL
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    # This list becomes /run/opengl-driver. It takes driver libraries only.
    # A compiler, a toolchain, or CUDA does no work here, and every FHS
    # environment (steam, steam-run) mounts this path and carries the weight.
    extraPackages = with pkgs; [
      libvdpau-va-gl
      nvidia-vaapi-driver
      libva-vdpau-driver
      vulkan-validation-layers
      libglvnd
      libdrm
      dxvk
      mesa

      # OpenGL helper libraries
      libGLU
      libGL
      libXi
      libXmu
      freeglut
      libXext
      libX11
      libXv
      libXrandr
    ];
  };

  boot = {
    kernelParams = [
      "nvidia_drm.fbdev=1"
      "modprobe.blacklist=nouveau"
      "nouveau.modeset=0"
      "nvme_core.default_ps_max_latency_us=0"
      "pcie_aspm=off"
      "pcie_port_pm=off"
      # Turn off the kernel allocation profiler. It saves about 85 MB of RAM.
      # It also removes /proc/allocinfo. Remove this line to get it back.
      "sysctl.vm.mem_profiling=never"
    ];
    supportedFilesystems = [
      "ntfs"
      "vfat"
      "ext4"
    ];
    initrd = {
      # nixosConfigurations.dt-wsl-nix.config.networking.hostName
      enable = lib.mkForce (
        if isWSL
        then false
        else true
      );
      supportedFilesystems = [
        "ntfs"
        "vfat"
        "ext4"
      ];
      availableKernelModules = [
        "nvidia"
        "nvidia_modeset"
        "nvidia_uvm"
        "nvidia_drm"
      ];
    };
  };

  # CUDA drivers
  #hardware.nvidia.datacenter.enable = true;

  # Load nvidia driver for Xorg and Wayland
  services.xserver.videoDrivers = ["nvidia"];

  #systemd.services.nvidia-powerd.enable = false;
  systemd.services.nvidia-powerd.enable = lib.mkForce (
    if isWSL
    then false
    else true
  );

  hardware.nvidia = {
    # Modesetting is required.
    modesetting.enable = true;

    # Nvidia power management. Experimental, and can cause sleep/suspend to fail.
    # Enable this if you have graphical corruption issues or application crashes after waking
    # up from sleep. This fixes it by saving the entire VRAM memory to /tmp/ instead
    # of just the bare essentials.
    powerManagement.enable = true;

    # Fine-grained power management. Turns off GPU when not in use.
    # Experimental and only works on modern Nvidia GPUs (Turing or newer).
    powerManagement.finegrained = false;

    # Persistence mode
    # Required for power limit to stay
    nvidiaPersistenced = true;

    # Ampere and newer (RTX 30xx) :(
    dynamicBoost.enable = false;

    # Use the NVidia open source kernel module (not to be confused with the
    # independent third-party "nouveau" open source driver).
    # Support is limited to the Turing and later architectures. Full list of
    # supported GPUs is at:
    # https://github.com/NVIDIA/open-gpu-kernel-modules#compatible-gpus
    # Only available from driver 515.43.04+
    # The open kernel modules are in use (open = true).
    open = true;

    # Enable DRM kernel mode setting
    forceFullCompositionPipeline = true;

    # Enable the Nvidia settings menu,
    # accessible via `nvidia-settings`.
    nvidiaSettings = true;

    # Optionally, you may need to select the appropriate driver version for your specific GPU.
    #package = config.boot.kernelPackages.nvidiaPackages.production;
    #package = config.boot.kernelPackages.nvidiaPackages.beta;

    # Pin specific driver version
    #package = config.boot.kernelPackages.nvidiaPackages.mkDriver {
    #  version = "595.45.04";
    #  sha256_64bit = "sha256-zUllSSRsuio7dSkcbBTuxF+dN12d6jEPE0WgGvVOj14=";
    #  sha256_aarch64 = "sha256-jl6lQWsgF6ya22sAhYPpERJ9r+wjnWzbGnINDpUMzsk=";
    #  openSha256 = "sha256-uqNfImwTKhK8gncUdP1TPp0D6Gog4MSeIJMZQiJWDoE=";
    #  settingsSha256 = "sha256-Y45pryyM+6ZTJyRaRF3LMKaiIWxB5gF5gGEEcQVr9nA=";
    #  persistencedSha256 = "sha256-5FoeUaRRMBIPEWGy4Uo0Aho39KXmjzQsuAD9m/XkNpA=";
    #};

    package = config.boot.kernelPackages.nvidiaPackages.mkDriver {
      version = "620.73.04";
      sha256_64bit = "sha256-tfLi1dqENbMlOTBAFbib9+si/grsjNaQW3puip+bjxs=";
      sha256_aarch64 = "sha256-45QZFS3Hs9hN4tKRrfmripADVpZQqksB7pAEZaS+XkA=";
      openSha256 = "sha256-+GPU2bXC/QWZTt0eH3dTvI0bMAta1GCdU2WFI4E4LWE=";
      settingsSha256 = "sha256-Wrv0F7Eo9X/0Xv5DclI9aIe3FcRtbu9okQJuWBjL8es=";
      persistencedSha256 = "sha256-QOndl1q7veD5aB6AfEe0/K2QHR8+ftLsei/aQrUCN3Q=";
    };
  };
  #Packages related to NVIDIA
  environment.systemPackages = with pkgs; [
    clinfo
    # The full variant also shows the Intel card (xe driver).
    nvtopPackages.full
    virtualglLib
    vulkan-tools
    vulkan-loader
    lm_sensors
  ];

  programs.coolercontrol.enable = true;

  #Create power limit service
  systemd.services.nv-power-limit = {
    #enable = true;
    enable = lib.mkForce (
      if isWSL
      then false
      else true
    );
    path = with pkgs; [
      "${config.hardware.nvidia.package.bin}/bin/nvidia-smi"
      bash
    ];
    wantedBy = ["multi-user.target"];
    description = "Nvidia-smi power limit setting";
    serviceConfig = {
      Type = "oneshot";
    };
    script = ''
      ${config.hardware.nvidia.package.bin}/bin/nvidia-smi -i 0 -pl 130
    '';
  };
}
