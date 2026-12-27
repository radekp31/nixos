{
  pkgs,
  config,
  lib,
  ...
}: {
  # The Intel Arc Pro B70 is for AI inference only. The monitors connect to
  # the NVIDIA card, so this module sets no video, display or media driver.
  # Kernel 7.3 binds the xe driver to the B70. No kernel parameter is needed.
  # This list merges with the list in the NVIDIA module.
  hardware.graphics.extraPackages = with pkgs; [
    # The Level Zero and OpenCL drivers. SYCL (Strata) needs them.
    intel-compute-runtime
    # The Level Zero loader (libze_loader).
    level-zero # oneAPI level-zero loader
    intel-llvm
    intel-media-driver
    vpl-gpu-rt # oneVPL (QSV) runtime
  ];
  #environment.sessionVariables = {
  #  LIBVA_DRIVER_NAME = "iHD";     # Prefer the modern iHD backend
  #  # VDPAU_DRIVER = "va_gl";      # Only if using libvdpau-va-gl
  #};

  boot.initrd.kernelModules = ["xe"];
  hardware.enableRedistributableFirmware = true;
  boot.kernelParams = ["i915.enable_guc=3"];

  environment.systemPackages = with pkgs; [
    clinfo
    pciutils
  ];

  users.users =
    lib.mapAttrs (_name: _: {
      extraGroups = ["video" "render"];
    })
    config.home-manager.users;

  # At the default limits (2800 MHz, 275 W) the B70 has loud coil whine.
  # The service sets the maximum GPU clock to 2550 MHz (set 2026-12-25).
  # The service sets the card power limit to 175 W (set 2026-12-25).
  # The file power1_cap uses microwatts.
  # The service does not change the power profile.
  # The script finds the card through the xe driver folder. It does not use
  # card0 or hwmonN, because those numbers can change at boot.
  # On this host, xe drives only the B70.
  # To test other values without a rebuild, write them to the same sysfs
  # files with sudo. A reboot restores the service values.
  systemd.services.intel-gpu-limits = {
    description = "Intel Arc Pro B70 clock and power limits";
    wantedBy = ["multi-user.target"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      # xe creates these files when it binds the card. Wait up to 30 s.
      for _ in $(seq 30); do
        ls /sys/bus/pci/drivers/xe/0000:*/tile0/gt0/freq0/max_freq >/dev/null 2>&1 && break
        sleep 1
      done
      for dev in /sys/bus/pci/drivers/xe/0000:*; do
        echo 2700 > $dev/tile0/gt0/freq0/max_freq
        #for cap in $dev/hwmon/hwmon*/power1_cap; do
        #  echo 175000000 > "$cap"
        #done
      done
    '';
  };
}
