{
  inputs,
  self,
  ...
}:
{
  imports = [
    inputs.agenix-rekey.flakeModule
  ];

  flake = {
    # The identities that are used to rekey agenix secrets and to
    # decrypt all repository-wide secrets. Both are post-quantum (age1pq1, an
    # mlkem768x25519 stanza each), and a file can't mix them with classic
    # recipients. The master identity names skagent's age identities on two
    # YubiKeys, by serial in its name (`skagent age identity RECIPIENT…`): files
    # are encrypted to both, and decrypt through the agent with whichever is
    # plugged in, a touch each, or one touch for many files:
    # `skagent batch -- agenix rekey`. It has to stay one file: rage stops at
    # the first identity whose key is missing. backup.pq.pub is an offline
    # `age-keygen -pq` key.
    secretsConfig = {
      masterIdentities = [ ../secrets/master-yk12764721-yk15209174.skagent.pub ];
      extraEncryptionPubkeys = [ ../secrets/backup.pq.pub ];
    };
  };

  perSystem =
    { config, ... }:
    {
      agenix-rekey.nixosConfigurations = self.nodes;
      devshells.default = {
        commands = [
          {
            inherit (config.agenix-rekey) package;
            help = "Edit, generate and rekey secrets";
          }
        ];
        env = [
          {
            # Always add files to git after agenix rekey and agenix generate.
            name = "AGENIX_REKEY_ADD_TO_GIT";
            value = "true";
          }
        ];
      };
    };
}
