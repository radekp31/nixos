{
  inputs,
  pkgs,
  ...
}: let
  # The Nix package is only the first launcher and the fallback. Upstream
  # updates come from "strata-<gpu> update". It installs the newest Control
  # (with its own Python) and engine in the components folder. Then this
  # launcher hands each command over to that Control. nixpkgs turns the
  # handover off with STRATA_NO_HANDOVER=1, so remove that line. If the
  # downloaded Control is broken, the handover prints a warning and this
  # package runs the command.
  strata-cli = inputs.nixpkgs_unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.strata-cli.overrideAttrs (old: {
    postInstall =
      (old.postInstall or "")
      + ''
        sed -i '/STRATA_NO_HANDOVER/d' $out/bin/strata
        ! grep -q STRATA_NO_HANDOVER $out/bin/strata
      '';
  });

  # strata downloads a prebuilt engine that runs through nix-ld. nix-ld does
  # not see the driver libraries, so each command sets LD_LIBRARY_PATH.
  # STRATA_ENGINE_BACKEND stops the probe of nvidia-smi, which picks CUDA first.
  # "update --feed URL" saves URL as the feed for later updates. The variable
  # STRATA_UPDATE_FEED wins over the saved URL, so updates always use the
  # newest release.
  wrap = name: libPath: extra:
    pkgs.writeShellScriptBin name ''
      export LD_LIBRARY_PATH=${libPath}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
      export STRATA_UPDATE_FEED=https://github.com/Niko1221/Strata/releases/latest/download/strata-feed.json
      ${extra}
      exec ${strata-cli}/bin/strata "$@"
    '';
in {
  environment.systemPackages = [
    # RTX 2070. Uses the default folders: ~/.config/strata,
    # ~/.local/share/strata and ~/.local/state/strata. Port 8080.
    # Without /run/opengl-driver/lib, libcudart cannot load libcuda.so.1 and
    # reports "CUDA driver version is insufficient".
    (wrap "strata-cuda" "/run/opengl-driver/lib" "export STRATA_ENGINE_BACKEND=cuda")

    # Arc Pro B70. Run configs, tuning results and engine settings depend on
    # the card, so this command uses separate XDG folders (a "strata" folder
    # inside each). Then the two commands do not share or change each other's
    # state. The components folder also keeps one active engine, so each
    # command updates its own Control and engine.
    # Give "launch --port 8085" to run both at the same time.
    # Programs that strata starts, such as a browser for --open, also get
    # these XDG values.
    # The library path holds only the Intel libraries, not the whole
    # /run/opengl-driver/lib. If strata can load the NVIDIA NVML library, it
    # reads the RTX 2070 for the card name, temperature and VRAM, also with
    # the SYCL engine (serve/telemetry.py gpu_reader). Without NVML it reads
    # the B70. These are the same packages as in hardware.graphics.
    # The prebuilt SYCL engine also links libOpenCL.so.1 (ocl-icd). The
    # loader reads the vendor files in /run/opengl-driver/etc/OpenCL/vendors.
    (wrap "strata-sycl" (pkgs.lib.makeLibraryPath (with pkgs; [level-zero intel-compute-runtime ocl-icd])) ''
      export STRATA_ENGINE_BACKEND=sycl
      export XDG_CONFIG_HOME="$HOME/.config/strata-sycl"
      export XDG_DATA_HOME="$HOME/.local/share/strata-sycl"
      export XDG_STATE_HOME="$HOME/.local/state/strata-sycl"
    '')
  ];
}
