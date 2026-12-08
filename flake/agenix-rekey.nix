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
    # recipients. master.skagent.pub is skagent's age identity on the YubiKey
    # (`skagent age identity`), decrypting through the agent with a touch, or one
    # touch for many files: `skagent batch -- agenix rekey`. backup.pq.pub is an
    # offline `age-keygen -pq` key.
    secretsConfig = {
      masterIdentities = [ ../secrets/master.skagent.pub ];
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
