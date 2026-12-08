{
  config,
  lib,
  pkgs,
  ...
}:
let
  # The initrd's ssh host keys, as agenix secrets initrd_host_<name>_key: their
  # ssh-keygen type, and the agenix generator (ssh-ed25519 is agenix-rekey's,
  # ssh-mldsa44-ed25519 is in secrets.nix).
  initrdHostKeys = {
    ed25519 = {
      type = "ed25519";
      generator = "ssh-ed25519";
    };
    mldsa44_ed25519 = {
      type = "ssh-mldsa44-ed25519";
      generator = "ssh-mldsa44-ed25519";
    };
  };
  initrdHostKeyPath = name: config.age.secrets."initrd_host_${name}_key".path;
in
{
  config = lib.mkMerge [
    {
      services.openssh = {
        enable = true;
        # In containers, this is true by default, but we don't want that
        # because we rely on ssh key generation for agenix. So we need
        # the service to start eagerly
        startWhenNeeded = lib.mkForce false;
        authorizedKeysFiles = lib.mkForce [ "/etc/ssh/authorized_keys.d/%u" ];
        sftpServerExecutable = "internal-sftp";
        settings = {
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
          PermitRootLogin = "yes";
        };
        # The post-quantum key next to ed25519, which stays until clients prefer
        # the new one (TODO.md). sshd-keygen creates it through impermanence's
        # symlink into /persist on the first deploy.
        hostKeys = [
          {
            path = "/etc/ssh/ssh_host_ed25519_key";
            type = "ed25519";
          }
          {
            path = "/etc/ssh/ssh_host_mldsa44_ed25519_key";
            type = "ssh-mldsa44-ed25519";
          }
        ];
      };
    }
    # Enable initrd-ssh unlock for non-virtualized hosts
    (lib.mkIf (config.node.type == "host") {
      age.secrets = lib.mapAttrs' (
        name: key: lib.nameValuePair "initrd_host_${name}_key" { generator.script = key.generator; }
      ) initrdHostKeys;

      boot.initrd.network.enable = true;
      boot.initrd.network.ssh = {
        enable = true;
        port = 4;
        hostKeys = map initrdHostKeyPath (lib.attrNames initrdHostKeys);
      };

      # Make sure that there is always a valid initrd hostkey available that can be installed into
      # the initrd. When bootstrapping a system (or re-installing), agenix cannot succeed in decrypting
      # whatever is given, since the correct hostkey doesn't even exist yet. We still require
      # a valid hostkey to be available so that the initrd can be generated successfully.
      # The correct initrd host-key will be installed with the next update after the host is booted
      # for the first time, and the secrets were rekeyed for the the new host identity.
      system.activationScripts.agenixEnsureInitrdHostkey = {
        text = lib.concatStrings (
          lib.mapAttrsToList (name: key: ''
            [[ -e ${initrdHostKeyPath name} ]] \
              || ${pkgs.openssh}/bin/ssh-keygen -t ${key.type} -N "" -f ${initrdHostKeyPath name}
          '') initrdHostKeys
        );
        deps = [
          "agenixInstall"
          "users"
        ];
      };
      system.activationScripts.agenixChown.deps = [ "agenixEnsureInitrdHostkey" ];
    })
  ];
}
