{
  inputs,
  pkgs,
  ...
}:
{
  # iets in front of Nix: `nix`, `nix-build`, `nix-shell`, `nix-instantiate`
  # and `nix-eval-jobs` are iets, which runs the real Nix (the daemon and the
  # store tools stay Nix) for anything it doesn't handle. That includes
  # evaluating this repository's hosts, which needs builtins.exec.
  imports = [ inputs.iets.nixosModules.default ];
  iets = {
    classic.enable = true;
    # nixpkgs' release builds, from the binary cache
    package = pkgs.iets;
  };

  environment.etc."nixos/configuration.nix".source = pkgs.writeText "configuration.nix" ''
    assert builtins.trace "This is a dummy config, please deploy via the flake!" false;
    { }
  '';

  nix = {
    settings = {
      auto-optimise-store = true;
      allowed-users = [ "@wheel" ];
      trusted-users = [ "root" ];
      substituters = [
        "https://cache.nixos.org"
        "https://nix-community.cachix.org"
        "https://cache.nixos-cuda.org"
        "https://cache.numtide.com"
        "https://ros.cachix.org"
      ];
      trusted-public-keys = [
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
        "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
        "ros.cachix.org-1:dSyZxI8geDCJrwgvCOHDoAfOm5sV1wCPjBkKL+38Rvo="
      ];
    };
    daemonCPUSchedPolicy = "batch";
    daemonIOSchedPriority = 5;
    distributedBuilds = true;
    extraOptions = ''
      builders-use-substitutes = true
      experimental-features = nix-command flakes
      flake-registry = /etc/nix/registry.json
    '';
    nixPath = [ "nixpkgs=/run/current-system/nixpkgs" ];
    optimise.automatic = true;
    gc = {
      automatic = true;
      dates = "monthly";
      options = "--delete-older-than 90d";
    };
    # Define global flakes for this system
    registry = rec {
      nixpkgs.flake = inputs.nixpkgs;
      p = nixpkgs;
    };
  };

  system = {
    systemBuilderCommands = ''
      ln -sv ${inputs.nixpkgs} $out/nixpkgs
    '';
    stateVersion = "24.11";
  };
}
