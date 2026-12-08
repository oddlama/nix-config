{ inputs, self, ... }:
{
  perSystem =
    { lib, pkgs, ... }:
    let
      # wg-quick configs for peers in globals.wireguard that aren't nodes of this
      # flake (phones, ...), from their generated keys. Decrypting them takes the
      # master identity: one touch each, or `skagent batch --files 2 -- …` for both.
      wgQuickConfig = import (inputs.nixos-extra-modules + "/apps/wg-quick-config.nix") {
        inherit inputs pkgs;
        inherit (self) globals;
        nixosConfigurations = self.nodes;
        decryptIdentity = builtins.head self.secretsConfig.masterIdentities;
      };
    in
    {
      apps.wg-quick-config = wgQuickConfig;

      # The same config as a QR code for the WireGuard app, only on the terminal.
      apps.wg-quick-qr = {
        type = "app";
        program = lib.getExe (
          pkgs.writeShellApplication {
            name = "wg-quick-qr";
            runtimeInputs = [ pkgs.qrencode ];
            text = ''
              config=$(${wgQuickConfig.program} "$@")
              qrencode --type ansiutf8 <<< "$config"
            '';
          }
        );
      };
    };
}
