{ config, pkgs, lib, ... }:

let
  llamaCppWrapped = pkgs.symlinkJoin {
    name = "llama-cpp-cuda-wsl";
    paths = [ pkgs.llama-cpp-cuda ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      for bin in $out/bin/*; do
        if [ -f "$bin" ] && [ -x "$bin" ]; then
          wrapProgram "$bin" \
            --prefix LD_LIBRARY_PATH : "/run/opengl-driver/lib"
        fi
      done
    '';
  };
in
{
  nixpkgs.config.allowUnfree = true;

  nix.settings = {
    substituters = [ "https://cache.nixos-cuda.org" ];
    trusted-public-keys = [ "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M=" ];
  };

  # Ensure CUDA/WSL runtime libraries are accessible to dynamically linked tools.
  programs.nix-ld.enable = true;
  programs.nix-ld.libraries = [
    pkgs.stdenv.cc.cc.lib
  ];

  # Keep WSL driver libraries in the system profile without polluting global LD_LIBRARY_PATH.
  environment.systemPackages = [
    llamaCppWrapped
    (pkgs.llama-cpp.override { cudaSupport = true; })
  ];

  # Optional: expose CUDA path for interactive shells/builds that inspect CUDA_PATH.
  environment.variables = {
    CUDA_PATH = "${pkgs.cudaPackages.cudatoolkit}";
  };
}
