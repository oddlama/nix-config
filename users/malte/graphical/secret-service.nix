{ pkgs, ... }:
{
  # Secret service (org.freedesktop.secrets, used by libsecret/secret-tool, Chromium,
  # gh, ...) from gnome-keyring, only that part of it: skagent is the ssh agent.
  # Autologin doesn't unlock the login keyring, so the first secret after boot asks
  # for its password. skagent may become the keyring one day, unlocked by a touch
  # (docs/keyring.md in skagent).
  services.gnome-keyring = {
    enable = true;
    components = [ "secrets" ];
  };

  xdg.portal = {
    config.niri."org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
    extraPortals = [ pkgs.gnome-keyring ];
  };

  home.persistence."/persist".directories = [
    ".local/share/keyrings"
  ];
}
