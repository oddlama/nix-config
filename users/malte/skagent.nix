{
  config,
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
  services.skagent = lib.mkMerge [
    {
      enable = nixosConfig.graphical.enable;
      popup.appearance = "dark";

      # age on a host reached with ssh -A decrypts with the YubiKey here: every
      # file a touch (a batch never covers a remote host), the prompt names the
      # host by its host key, but it can't say which file the host asks for.
      age.forwarding = true;

      # By serial, as `ykman list --serials` shows it: the name, and the emoji
      # that is the YubiKey's picture in the popup
      securityKeys = {
        "15209174" = {
          name = "Personal";
          emoji = "🫪";
        };
        "12764721" = {
          name = "Personal Backup";
          emoji = "🧿";
        };
      };
    }
    # The work YubiKey's, which would identify it
    config.userSecrets.skagent
  ];

  # What skagent learned: the keys it offers (keys.toml), which YubiKey holds
  # them (bindings.toml) and its age identities (age.toml). Nothing secret.
  # Without it the agent starts empty after every boot, and ssh has no key to
  # offer until `skagent load`.
  home.persistence."/persist".directories = lib.mkIf nixosConfig.graphical.enable [
    ".local/state/skagent"
  ];
}
