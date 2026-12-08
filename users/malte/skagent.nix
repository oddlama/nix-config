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

      # By serial, as `ykman list --serials` shows it
      securityKeys = {
        "15209174".name = "Personal";
        "12764721".name = "Personal Backup";
      };

      # skagent shows an emoji for an SSH key, not for a YubiKey, so each key has
      # its YubiKey's.
      keys = {
        # ssh:personal, on Personal
        "SHA256:iAoIT3NQh+AVNzeeKhJ84I8JVvzhGLsQ0Ra5z4EJuGQ".emoji = "🫪";
        # ssh:personal, on Personal Backup
        "SHA256:3WbrWtDONPeyfyiKJAsW1cBhwaQQj0DKXWDesyaaPrk".emoji = "🧿";
      };
    }
    # The work YubiKey's and its key's, which would identify them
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
