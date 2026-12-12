# CPU-only protocol tests: no CUDA device, model download, or real credentials.
{ pkgs, omnivoice }:
(pkgs.callPackage "${omnivoice}/package.nix" { }).overrideAttrs (old: {
  patches = (old.patches or [ ]) ++ [ ../omnivoice-loopback-no-auth.patch ];
  # Like hosts/sire/ai.nix: nixpkgs' cargo hook makes onig_sys link the system
  # oniguruma. TODO: move into omnivoice-rs's package.nix
  buildInputs = old.buildInputs ++ [ pkgs.oniguruma ];
  cargoBuildFlags = [
    "-p"
    "omnivoice-server"
  ];
  cargoTestFlags = [
    "-p"
    "omnivoice-server"
    "--lib"
    "--test"
    "openai_server"
    "--test"
    "wyoming_server"
  ];
  doCheck = true;
})
