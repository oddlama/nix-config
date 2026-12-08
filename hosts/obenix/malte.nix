{
  config,
  lib,
  minimal,
  ...
}:
{
  # The normal user, without the desktop (no graphical.enable here)
  imports = [ ../../users/malte ];
}
// lib.optionalAttrs (!minimal) {
  # Same keys as root (the YubiKeys), to log in to work here, and herdr's mobile client
  users.users.malte.openssh.authorizedKeys.keys =
    config.users.users.root.openssh.authorizedKeys.keys
    ++ [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOo3GQKLaxmHTeaHcFXc0/pAG/jrY0NqovdfC/FRtSss herdr-mobile"
    ];

  # This is just a space to work in, so keep everything in it
  environment.persistence."/persist".directories = [
    {
      directory = config.users.users.malte.home;
      user = "malte";
      group = "malte";
      mode = "0700";
    }
  ];

  # The whole home is persisted already, so persisting single directories in
  # /persist again would only bind mount them onto themselves. Disposable
  # state (caches etc.) still goes to /state.
  home-manager.users.malte.home.persistence."/persist" = lib.mkForce { };
}
