{
  inputs,
  nixosConfig,
  pkgs,
  ...
}:
{
  # iets in front of Nix for malte: in this profile, which comes before the
  # system's in PATH, `nix`, `nix-build`, `nix-shell`, `nix-instantiate` and
  # `nix-eval-jobs` are iets, which runs the system's Nix for anything it doesn't
  # handle (like evaluating this repository's hosts, which needs builtins.exec).
  # Not system-wide: iets maps a 4 GiB evaluator stack up front, which hosts with
  # less RAM and swap refuse (sentinel), and then every Nix command panics.
  home.packages = [
    # nixpkgs' release build, from the binary cache; `iets` itself, for direnv
    pkgs.iets
    (inputs.iets.lib.mkClassic pkgs pkgs.iets nixosConfig.nix.package)
  ];
}
