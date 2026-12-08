{
  inputs,
  lib,
  nixosConfig,
  ...
}:
{
  imports = [ inputs.skagent.homeModules.default ];

  # Where the YubiKey gets plugged in. Elsewhere ssh and git signing use the
  # agent forwarded from there (ssh -A).
  # popup.enable defaults to true: skagent-pinentry shows PIN, touch and
  # result in one layer-shell window on niri. setSshAuthSock defaults to true:
  # skagent is the ssh agent everywhere.
  services.skagent.enable = nixosConfig.graphical.enable;

  # What skagent learned: the keys it offers (keys.toml), which YubiKey holds
  # them (bindings.toml) and its age identities (age.toml). Nothing secret.
  # Without it the agent starts empty after every boot, and ssh has no key to
  # offer until `skagent load`.
  home.persistence."/persist".directories = lib.mkIf nixosConfig.graphical.enable [
    ".local/state/skagent"
  ];
}
