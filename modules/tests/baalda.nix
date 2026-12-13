# The Baalda module with a local Postgres: migrations, binding, accounts.
#
#   nix build -L --impure --expr '
#     let f = builtins.getFlake (toString ./.); in
#     import ./modules/tests/baalda.nix { pkgs = f.pkgs.x86_64-linux; }
#   '
{ pkgs }:
pkgs.testers.runNixOSTest {
  name = "baalda";

  nodes.machine = {
    imports = [ ../baalda.nix ];
    services.baalda = {
      enable = true;
      package = pkgs.baalda-server;
      url = "http://localhost:3010";
      # A test-only secret; real ones come from agenix.
      secretFiles.JWT_SECRET = pkgs.writeText "baalda-test-jwt-secret" "baalda-test-jwt-secret-not-for-production-use";
      settings.RELEASE_MANIFEST_URL = "off";
    };
    environment.systemPackages = [ pkgs.jq ];
  };

  testScript = ''
    import json

    base = "http://localhost:3010"

    # As a reverse proxy would: the per-address limits key on X-Real-IP.
    def curl(args):
        return machine.succeed(f"curl -sS --fail-with-body -H 'X-Real-IP: 192.0.2.1' {args}")

    def post(path, payload, jar="/tmp/jar"):
        body = json.dumps(payload).replace("'", "'\\'''")
        return curl(f"-c {jar} -b {jar} -H 'Content-Type: application/json' -H 'Origin: {base}' "
                    f"-X POST -d '{body}' {base}{path}")

    machine.wait_for_unit("baalda.service")
    machine.wait_for_open_port(3010)

    with subtest("migrations ran and /health reports the release"):
        health = json.loads(curl(f"{base}/health"))
        assert health["ok"] and health["version"] == "${pkgs.baalda-server.version}", health
        machine.succeed("journalctl -u baalda -b | grep -q 'Migrations applied:'")

    with subtest("both listeners bind only to host"):
        listeners = machine.succeed("ss -ltnH").split("\n")
        for port in ("3010", "3011"):
            local = [line.split()[3] for line in listeners if line and line.split()[3].endswith(f":{port}")]
            assert local == [f"127.0.0.1:{port}"], (port, local)

    with subtest("sign-up hashes with argon2, sign-in opens a session"):
        post("/api/auth/sign-up/email", {"name": "Test", "email": "test@example.org", "password": "correct horse battery"})
        machine.succeed("rm /tmp/jar")
        post("/api/auth/sign-in/email", {"email": "test@example.org", "password": "correct horse battery"})
        session = json.loads(curl(f"-b /tmp/jar -H 'Origin: {base}' {base}/api/auth/get-session"))
        assert session["user"]["email"] == "test@example.org", session
        stored = machine.succeed("runuser -u postgres -- psql -tA baalda -c 'select password from account where \"providerId\" = $$credential$$'").strip()
        assert stored.startswith("$argon2"), stored
        machine.fail(f"curl -sS --fail -H 'X-Real-IP: 192.0.2.1' -H 'Content-Type: application/json' -H 'Origin: {base}' -X POST "
                     f"-d '{{\"email\": \"test@example.org\", \"password\": \"wrong\"}}' {base}/api/auth/sign-in/email")

    with subtest("a restart applies no migrations and keeps the account"):
        machine.succeed("systemctl restart baalda")
        machine.wait_for_open_port(3010)
        machine.succeed("journalctl -u baalda -n 50 | grep -q 'Migrations: nothing to apply'")
        machine.succeed("rm /tmp/jar")
        post("/api/auth/sign-in/email", {"email": "test@example.org", "password": "correct horse battery"})

    with subtest("the limits saw the proxy's client address"):
        machine.fail("journalctl -u baalda -b | grep -q 'could not determine a client IP'")

    with subtest("runs as a dynamic user with the secret as a credential"):
        assert machine.succeed("systemctl show -P DynamicUser baalda").strip() == "yes"
        machine.fail("grep -q not-for-production-use /etc/systemd/system/baalda.service")
        machine.fail("systemctl show -P Environment baalda | grep -q JWT_SECRET")
  '';
}
