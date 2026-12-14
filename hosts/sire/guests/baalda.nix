{
  config,
  globals,
  lib,
  ...
}:
let
  baaldaDomain = "baalda.${globals.domains.me}";
  inherit (config.services.baalda) port;

  # Both proxies: /sync and /vault-sync are WebSockets that keep their
  # connection busy (30 s heartbeats), so nginx's default timeouts are fine.
  # Uploads up to the attachment limit below.
  vhost = extraConfig: {
    forceSSL = true;
    useACMEWildcardHost = true;
    locations."/" = {
      proxyPass = "http://baalda";
      proxyWebsockets = true;
    };
    extraConfig = ''
      client_max_body_size 128M;
    ''
    + extraConfig;
  };
  upstream = address: {
    servers."${address}:${toString port}" = { };
    extraConfig = ''
      zone baalda 64k;
      keepalive 2;
    '';
    monitoring = {
      enable = true;
      path = "/health";
      expectedBodyRegex = ''"ok":true'';
    };
  };
in
{
  microvm.mem = 1024 * 4;
  microvm.vcpu = 4;

  globals.wireguard.proxy-sentinel.hosts.${config.node.name}.firewallRuleForNode.sentinel.allowedTCPPorts =
    [ port ];
  globals.wireguard.proxy-home.hosts.${config.node.name}.firewallRuleForNode.ward-web-proxy.allowedTCPPorts =
    [ port ];

  globals.services.baalda.domain = baaldaDomain;
  globals.monitoring.http.baalda = {
    url = "https://${baaldaDomain}/health";
    expectedBodyRegex = ''"ok":true'';
    network = "internet";
  };

  # Both base64 of 32 random bytes. Keep the pepper as long as the database:
  # the server refuses to start without it once it peppered a login.
  age.secrets.baalda-jwt-secret.generator.script = "base64";
  age.secrets.baalda-account-key-pepper.generator.script = "base64";

  services.baalda = {
    enable = true;
    url = "https://${baaldaDomain}";
    # Reached over the proxies' wireguard: only they may connect (above), and
    # they set X-Real-IP. That includes the legacy port, which stays closed.
    host = "0.0.0.0";
    secretFiles = {
      JWT_SECRET = config.age.secrets.baalda-jwt-secret.path;
      ACCOUNT_KEY_PEPPER = config.age.secrets.baalda-account-key-pepper.path;
    };
    settings = {
      # Attachments up to 128 MiB instead of 25. The per-type caps still apply:
      # images 25 MB, documents 50, PDFs 100.
      MAX_BLOB_BYTES = 128 * 1024 * 1024;
      # Postgres storage holds an upload about 3.7 times in the heap, and admits
      # twice the limit at once: ~950 MB at the peak.
      NODE_OPTIONS = "--max-old-space-size=1536";
    };
  };

  nodes.sentinel.services.nginx = {
    upstreams.baalda = upstream globals.wireguard.proxy-sentinel.hosts.${config.node.name}.ipv4;
    # New accounts only from home: the apps sign in from anywhere, but nobody
    # out there should be able to make an account on this server. The app is a
    # webview on another origin, so the refusal must pass CORS for the app to
    # read it: the preflight goes to Baalda, which answers it, and the sign-up
    # gets a 403 with CORS headers like Baalda's and a message the app shows.
    virtualHosts.${baaldaDomain} = lib.mkMerge [
      (vhost "")
      {
        locations."/api/auth/sign-up/" = {
          proxyPass = "http://baalda";
          extraConfig = ''
            limit_except OPTIONS {
              deny all;
            }
            error_page 403 = @sign-up-home-only;
          '';
        };
        # Only the app's origins (Linux and macOS, Windows) get CORS headers.
        locations."@sign-up-home-only".extraConfig = ''
          set $baalda_app_origin "";
          if ($http_origin = "tauri://localhost") {
            set $baalda_app_origin $http_origin;
          }
          if ($http_origin = "http://tauri.localhost") {
            set $baalda_app_origin $http_origin;
          }
          add_header Access-Control-Allow-Origin $baalda_app_origin always;
          add_header Access-Control-Allow-Credentials true always;
          add_header Vary Origin always;
          default_type application/json;
          return 403 '{"code":"SIGN_UP_HOME_ONLY","message":"Accounts can only be created from the home network."}';
        '';
      }
    ];
  };

  nodes.ward-web-proxy.services.nginx = {
    upstreams.baalda = upstream globals.wireguard.proxy-home.hosts.${config.node.name}.ipv4;
    virtualHosts.${baaldaDomain} = vhost ''
      allow ${globals.net.home-lan.vlans.home.cidrv4};
      allow ${globals.net.home-lan.vlans.home.cidrv6};
      deny all;
    '';
  };
}
