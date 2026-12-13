{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  # This node's own post-quantum age identity, which agenix decrypts with next to
  # the ssh host key. Created on the node, so it never leaves it. Its recipient
  # goes into <secretsDir>/host.pq.pub (`nix run .#collect-host-recipients`), and
  # from then on the node's copies are encrypted to it. See TODO.md for the rest.
  hostPqKey = "/persist/etc/age/host.pq.key";
  hostPqPub = "/persist/etc/age/host.pq.pub";
  hostPqRecipient = config.node.secretsDir + "/host.pq.pub";
  hostSshPub = config.node.secretsDir + "/host.pub";
in
{
  # Define local repo secrets
  repo.secretFiles =
    let
      local = config.node.secretsDir + "/local.nix.age";
    in
    lib.optionalAttrs (lib.pathExists local) { inherit local; };

  # Setup secret rekeying parameters
  age.rekey = {
    inherit (inputs.self.secretsConfig)
      masterIdentities
      extraEncryptionPubkeys
      ;
    # age-plugin-skagent for the master identity, age-plugin-pq (age >= 1.3) for
    # rage to encrypt to the backup's age1pq1 recipient. Plugins on the PATH come
    # first, so the plugin next to the running agent answers, as skagent requires.
    agePlugins = [
      inputs.skagent.packages.${pkgs.stdenv.hostPlatform.system}.default
      pkgs.age
    ];

    # A new node has neither until it first booted: agenix-rekey's dummy until
    # then, so its first deploy works (without its secrets) and makes the key.
    hostPubkey = lib.mkIf (lib.pathExists hostPqRecipient || lib.pathExists hostSshPub) (
      if lib.pathExists hostPqRecipient then hostPqRecipient else hostSshPub
    );
    storageMode = "local";
    generatedSecretsDir = inputs.self.outPath + "/secrets/generated/${config.node.name}";
    localStorageDir = inputs.self.outPath + "/secrets/rekeyed/${config.node.name}";
  };

  age.identityPaths = [ hostPqKey ];
  warnings = lib.optional (!(lib.pathExists hostPqRecipient || lib.pathExists hostSshPub)) ''
    ${config.node.name} has no host.pq.pub or host.pub yet, so its secrets are encrypted to
    a dummy key. Deploy it once, then `nix run .#collect-host-recipients`, rekey and deploy again.
  '';

  # Like agenix-rekey's ssh-ed25519, for the initrd's post-quantum host key (ssh.nix)
  age.generators.ssh-mldsa44-ed25519 =
    { name, pkgs, ... }:
    ''(exec 3>&1; ${pkgs.openssh}/bin/ssh-keygen -q -t ssh-mldsa44-ed25519 -N "" -C ${lib.escapeShellArg "${config.node.name}:${name}"} -f /proc/self/fd/3 <<<y >/dev/null 2>&1; true)'';

  age.generators.basic-auth =
    {
      pkgs,
      lib,
      decrypt,
      deps,
      ...
    }:
    lib.flip lib.concatMapStrings deps (
      {
        name,
        host,
        file,
      }:
      let
        # agenix-rekey prefixes hosts with their configuration type (e.g. nixos:envoy),
        # but the username must be the plain node name and can't contain a colon.
        nodeName = lib.last (lib.splitString ":" host);
      in
      ''
        echo " -> Aggregating [32m"${lib.escapeShellArg host}":[m[33m"${lib.escapeShellArg name}"[m" >&2
        ${decrypt} ${lib.escapeShellArg file} \
          | ${pkgs.apacheHttpd}/bin/htpasswd -niBC 12 ${lib.escapeShellArg nodeName}"+"${lib.escapeShellArg name} \
          || die "Failure while aggregating basic auth hashes"
      ''
    );

  age.generators.argon2id =
    {
      pkgs,
      lib,
      decrypt,
      deps,
      ...
    }:
    let
      dep = builtins.head deps;
    in
    ''
      echo " -> Deriving argon2id hash from [32m"${lib.escapeShellArg dep.host}":[m[33m"${lib.escapeShellArg dep.name}"[m" >&2
      ${decrypt} ${lib.escapeShellArg dep.file} \
        | tr -d '\n' \
        | ${pkgs.libargon2}/bin/argon2 "$(${pkgs.openssl}/bin/openssl rand -base64 16)" -id -e \
        || die "Failure while generating argon2id hash"
    '';

  # Just before switching, remove the agenix directory if it exists.
  # This can happen when a secret is used in the initrd because it will
  # then be copied to the initramfs under the same path. This materializes
  # /run/agenix as a directory which will cause issues when the actual system tries
  # to create a link called /run/agenix. Agenix should probably fail in this case,
  # but doesn't and instead puts the generation link into the existing directory.
  # TODO See https://github.com/ryantm/agenix/pull/187.
  system.activationScripts = lib.mkMerge [
    {
      # The host's post-quantum age identity (hostPqKey above)
      agenixEnsureHostPqIdentity = {
        text = ''
          if [[ ! -s ${hostPqKey} ]]; then
            mkdir -p ${dirOf hostPqKey}
            (umask 077 && ${lib.getExe' pkgs.age "age-keygen"} -pq -o ${hostPqKey}.tmp 2>/dev/null)
            mv ${hostPqKey}.tmp ${hostPqKey}
          fi
          if [[ ! -s ${hostPqPub} ]]; then
            ${lib.getExe' pkgs.age "age-keygen"} -y ${hostPqKey} > ${hostPqPub}.tmp
            mv ${hostPqPub}.tmp ${hostPqPub}
          fi
        '';
        deps = [ "specialfs" ];
      };
    }
    (lib.mkIf (config.age.secrets != { }) {
      # agenix skips identities that don't exist (yet), so make it first
      agenixInstall.deps = [ "agenixEnsureHostPqIdentity" ];
      removeAgenixLink.text = "[[ ! -L /run/agenix ]] && [[ -d /run/agenix ]] && rm -rf /run/agenix";
      agenixNewGeneration.deps = [ "removeAgenixLink" ];
    })
  ];
}
