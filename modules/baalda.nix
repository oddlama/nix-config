{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib)
    literalExpression
    mkDefault
    mkEnableOption
    mkIf
    mkOption
    mkPackageOption
    types
    ;

  cfg = config.services.baalda;

  toEnv = value: if lib.isBool value then lib.boolToString value else toString value;

  # Baalda reads its secrets from the environment only: export each credential
  # under its own name, then run the command.
  withSecrets = pkgs.writeShellScript "baalda-with-secrets" ''
    set -euo pipefail
    ${lib.concatMapStrings (name: ''
      ${name}=$(< "$CREDENTIALS_DIRECTORY/${name}")
      export ${name}
    '') (lib.attrNames cfg.secretFiles)}
    exec "$@"
  '';

  # Restart when an agenix secret behind secretFiles changes (the encrypted
  # file, never the plaintext).
  usedAgeSecrets = lib.filter (secret: lib.elem secret.path (lib.attrValues cfg.secretFiles)) (
    lib.attrValues (config.age.secrets or { })
  );
in
{
  options.services.baalda = {
    enable = mkEnableOption "the Baalda sync server";
    package = mkPackageOption pkgs "baalda-server" { };

    url = mkOption {
      type = types.str;
      example = "https://notes.example.org";
      description = ''
        Public URL of the server, as the desktop apps use it (BETTER_AUTH_URL):
        auth links, invitations and the /open/connect page.
      '';
    };

    host = mkOption {
      type = types.str;
      default = "127.0.0.1";
      description = ''
        Address the HTTP port and the legacy Hocuspocus port (HOCUSPOCUS_PORT,
        3011) bind to. Serve it only through a TLS reverse proxy that sets
        X-Real-IP to the client's address: the per-address limits on sign-in,
        sign-up and join codes trust that header.
      '';
    };

    port = mkOption {
      type = types.port;
      default = 3010;
      description = "HTTP port: the API and the /sync and /vault-sync WebSockets.";
    };

    database.createLocally = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Create a local PostgreSQL database `baalda`, reached over the Unix
        socket with peer authentication. Otherwise set DATABASE_URL, in
        `secretFiles` if it holds a password.
      '';
    };

    secretFiles = mkOption {
      type = types.attrsOf types.path;
      default = { };
      example = literalExpression ''
        {
          JWT_SECRET = config.age.secrets.baalda-jwt-secret.path;
          ACCOUNT_KEY_PEPPER = config.age.secrets.baalda-account-key-pepper.path;
          SMTP_URL = config.age.secrets.baalda-smtp-url.path;
        }
      '';
      description = ''
        Environment variables read from files, loaded as systemd credentials
        (so agenix files can stay root-only). JWT_SECRET is required: at
        least 32 random bytes, base64. Rotating it signs everyone out.

        Others: ACCOUNT_KEY_PEPPER (never change or remove it once used),
        VAULT_MASTER_KEY, SMTP_URL, RESEND_API_KEY, GOOGLE_CLIENT_SECRET,
        MICROSOFT_CLIENT_SECRET, S3_SECRET_ACCESS_KEY, DATABASE_URL. See
        docs/DEPLOY.md upstream.
      '';
    };

    settings = mkOption {
      type = types.submodule {
        freeformType = types.attrsOf (
          types.oneOf [
            types.str
            types.int
            types.bool
          ]
        );
      };
      default = { };
      example = {
        DISABLE_PASSWORD_SIGNUP = true;
        EMAIL_FROM = "Baalda <baalda@example.org>";
        RELEASE_MANIFEST_URL = "off";
      };
      description = ''
        Further environment variables, see docs/DEPLOY.md upstream. Secrets
        belong in `secretFiles`. By default the server polls the release
        manifest on GitHub every 5 minutes to tell the apps about updates;
        RELEASE_MANIFEST_URL = "off" stops that.
      '';
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.secretFiles ? JWT_SECRET;
        message = "services.baalda.secretFiles.JWT_SECRET is required.";
      }
      {
        assertion = cfg.settings ? DATABASE_URL || cfg.secretFiles ? DATABASE_URL;
        message = "services.baalda: set DATABASE_URL (in settings or secretFiles) or database.createLocally.";
      }
      {
        assertion = lib.intersectLists (lib.attrNames cfg.settings) (lib.attrNames cfg.secretFiles) == [ ];
        message = "services.baalda: a variable is set in both settings and secretFiles.";
      }
    ];

    services.baalda.settings = {
      BAALDA_DEPLOYMENT = mkDefault "self-hosted";
      BETTER_AUTH_URL = cfg.url;
      HOST = cfg.host;
      PORT = cfg.port;
      NODE_ENV = "production";
      # Like upstream's image: a bounded heap gets collected instead of growing
      # toward the host's memory. Uploads to Postgres take ~3.7x their size, so
      # raise it together with MAX_BLOB_BYTES.
      NODE_OPTIONS = mkDefault "--max-old-space-size=512";
      DATABASE_URL = mkIf cfg.database.createLocally "postgresql://baalda@/baalda?host=/run/postgresql";
    };

    services.postgresql = mkIf cfg.database.createLocally {
      enable = true;
      ensureDatabases = [ "baalda" ];
      ensureUsers = [
        {
          name = "baalda";
          ensureDBOwnership = true;
        }
      ];
    };

    systemd.services.baalda = {
      description = "Baalda sync server";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      requires = lib.optional cfg.database.createLocally "postgresql.target";
      after = [ "network-online.target" ] ++ lib.optional cfg.database.createLocally "postgresql.target";
      restartTriggers = map (secret: secret.file) usedAgeSecrets;
      environment = lib.mapAttrs (_: toEnv) cfg.settings;

      serviceConfig = {
        Type = "exec";
        # Idempotent, and only forward; a failing migration stops the start.
        ExecStartPre = "${withSecrets} ${lib.getExe' cfg.package "baalda-server-migrate"}";
        ExecStart = "${withSecrets} ${lib.getExe cfg.package}";
        LoadCredential = lib.mapAttrsToList (name: file: "${name}:${file}") cfg.secretFiles;
        Restart = "on-failure";
        RestartSec = 5;
        SyslogIdentifier = "baalda";

        # Everything lives in Postgres (or S3); the server writes no files.
        DynamicUser = true;
        User = "baalda";
        Group = "baalda";
        UMask = "0077";

        CapabilityBoundingSet = "";
        NoNewPrivileges = true;
        PrivateDevices = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        ProtectClock = true;
        ProtectControlGroups = true;
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectProc = "invisible";
        ProcSubset = "pid";
        RestrictAddressFamilies = [
          "AF_UNIX"
          "AF_INET"
          "AF_INET6"
        ];
        RestrictNamespaces = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        LockPersonality = true;
        SystemCallArchitectures = "native";
        SystemCallFilter = [ "@system-service" ];
        # No MemoryDenyWriteExecute: V8's JIT needs writable executable memory.
      };
    };
  };
}
