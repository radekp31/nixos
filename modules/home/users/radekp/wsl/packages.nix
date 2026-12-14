{
  pkgs,
  lib,
  inputs,
  osConfig,
  ...
}: let
  azcli = inputs.nixpkgs_azcli_pin.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  aztfexport = import ../../../../devShells/derivations/aztfexport.nix {inherit pkgs;};

  # workaround: private repo, nix cannot fetch it. Add the tarball to the store first:
  #   gh release download v<version> -R Dynatrace-Internal/junoctl -p 'junoctl_<version>_linux_amd64.tar.gz'
  #   nix-store --add-fixed sha256 junoctl_<version>_linux_amd64.tar.gz
  # Take sha256 from junoctl_<version>_checksums.txt in the release.
  junoctl = pkgs.stdenvNoCC.mkDerivation rec {
    pname = "junoctl";
    version = "0.56.0";
    src = pkgs.requireFile {
      name = "junoctl_${version}_linux_amd64.tar.gz";
      url = "https://github.com/Dynatrace-Internal/junoctl/releases/tag/v${version}";
      sha256 = "9e62afb6e6d1dd6ce6b0793c76335ecd81c8ebcd2040b54893f425f3dd15021c";
    };
    sourceRoot = ".";
    installPhase = "install -Dm755 junoctl $out/bin/junoctl";
  };

  # Define python-tss-sdk from GitHub
  python-tss-sdk = pkgs.python313Packages.buildPythonPackage {
    pname = "python-tss-sdk";
    version = "git-2025-01-01"; # or any label you like

    src = pkgs.fetchFromGitHub {
      owner = "DelineaXPM";
      repo = "python-tss-sdk";
      # You MUST pin to a commit or tag; use `nix-prefetch-git` to get these:
      rev = "f483f8148447a9da7bbca3f973f3280560f81e91";
      sha256 = "1i36qwh9z6hh9b3s02qqs0f0ln3a462slasr9palgsjd5nmvwhxd";
    };

    # If the project uses pyproject.toml, you may need:
    # format = "pyproject";
    # nativeBuildInputs = [ pkgs.python313Packages.setuptools pkgs.python313Packages.wheel ];

    # This tells Nix to use the PEP 517/518 pyproject build backend
    format = "pyproject";

    # Build-system: [ "setuptools" ]
    nativeBuildInputs = with pkgs.python313Packages; [
      flit-core
    ];

    # If tests fail or pull in huge deps:
    doCheck = false;

    # Add any runtime deps if needed, e.g. requests:
    propagatedBuildInputs = with pkgs.python313Packages; [
      requests
    ];
  };
in {
  xdg.configFile."containers/containers.conf".text = ''
    [engine]
    helper_binaries_dir = ["${pkgs.gvproxy}/bin", "${pkgs.netavark}/bin", "${pkgs.aardvark-dns}/bin", "${pkgs.passt}/bin", "${pkgs.podman}/libexec/podman"]
  '';

  home.packages = with pkgs;
    [
      nixos-icons
      alejandra
      wl-clipboard
      shellcheck

      #Python
      uv # package manager
      (python313.withPackages (ps:
        with ps; [
          openpyxl
          collections-extended
          pandas
          numpy
          pip
          autopep8
          hy
          requests
          pyyaml
          pydantic
          sysctl
          thefuzz
          websocket-client
          pyperclip
          openssh
          rapidfuzz
          beautifulsoup4
          lxml
          pdfminer-six
          pdfplumber
          jsonschema

          python-tss-sdk
        ]))

      microsoft-edge
      chromium

      gh

      bruno
      cheat
      nvd
      nvdtools
      netcat
      ripgrep-all
      fd
      inetutils

      sops
      age
      inxi

      #tmux

      # Claude tools
      bubblewrap
      socat
      claude-code
      libseccomp
      cmake
      openspec
      nodejs-slim_latest

      # Juno tools
      terminator

      # azure-cli comes from the pinned nixpkgs input nixpkgs_azcli_pin.
      azcli.azure-cli
      azcli.azure-cli-extensions.ad
      azcli.azure-cli-extensions.fzf
      azcli.azure-cli-extensions.ssh
      azcli.azure-cli-extensions.nsp
      azcli.azure-cli-extensions.kusto
      azcli.azure-cli-extensions.zones
      azcli.azure-cli-extensions.quota
      azcli.azure-cli-extensions.portal

      kubectl
      awscli2
      google-cloud-sdk
      terraformer
      aztfexport
      dig

      openshift
      terraform
      ansible
      powershell

      firefox
      litemdview # lite text preview - for .md

      gvisor

      vault

      zstd
    ]
    ++ lib.optional osConfig.my.privatePackages junoctl;

  programs.zsh.envExtra = ''
    export PATH="$HOME/.local/bin:$PATH"
  '';

  home.activation.installTerminatorCtl = lib.hm.dag.entryAfter ["writeBoundary"] ''
    VENV="$HOME/.juno-ape-venv"
    if ! "$VENV/bin/terminator-ctl" --version >/dev/null 2>&1; then
      ${pkgs.python3}/bin/python3 -m venv "$VENV"
      PIP_CONFIG_FILE=/etc/nixos/local/pip.conf "$VENV/bin/pip" install --quiet terminator-ctl
    fi
    mkdir -p "$HOME/.local/bin"
    install -m755 ${pkgs.writeShellScript "terminator-ctl" ''
      source "$HOME/.juno-ape-venv/bin/activate"
      exec terminator-ctl "$@"
    ''} "$HOME/.local/bin/terminator-ctl"
  '';
}
