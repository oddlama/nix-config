{
  config,
  lib,
  globals,
  pkgs,
  minimal,
  ...
}:
let
  desktopOnly = [ ./graphical ];
  nixAccessTokens = ./secrets/nix-access-tokens.age;
in
lib.optionalAttrs (!minimal) {
  users.groups.malte.gid = config.users.users.malte.uid;
  users.users.malte = {
    uid = 1000;
    inherit (globals.malte) hashedPassword;
    createHome = true;
    group = "malte";
    extraGroups = [
      "wheel"
      "input"
      "video"
      "plugdev"
      "podman"
    ];
    isNormalUser = true;
    autoSubUidGidRange = false;
    subGidRanges = [
      {
        count = 65536;
        startGid = 10000;
      }
    ];
    subUidRanges = [
      {
        count = 65536;
        startUid = 10000;
      }
    ];
    shell = pkgs.zsh;
    openssh.authorizedKeys.keys = with import ./keys.nix; [
      personal
      personalBackup
    ];
  };

  repo.secretFiles.user-malte = ./secrets/user.nix.age;

  # A GitHub token for nix's fetches (api.github.com allows 60 requests an hour
  # without one), as a line `access-tokens = github.com=<token>` in this secret
  # (`agenix edit`). nix.conf includes it once the file exists; malte's nix and
  # the daemon can read it.
  age.secrets.nix-access-tokens = lib.mkIf (builtins.pathExists nixAccessTokens) {
    rekeyFile = nixAccessTokens;
    mode = "440";
    group = "malte";
  };
  nix.extraOptions = lib.mkIf (builtins.pathExists nixAccessTokens) ''
    !include ${config.age.secrets.nix-access-tokens.path}
  '';

  home-manager.users.malte = {
    imports = lib.filter (module: config.graphical.enable || !lib.elem module desktopOnly) [
      ../config
      ./dev
      ./graphical
      ./neovim

      ./git.nix
      ./skagent.nix
      ./ssh.nix
    ];

    # Remove dependence on username (which also comes from these secrets) to
    # avoid triggering infinite recursion.
    userSecretsName = "user-malte";
    home = {
      username = config.users.users.malte.name;
    };
  };

  # Autologin into the desktop, but only on tty1 and only once per boot (the disk is
  # already unlocked with a passphrase). Other ttys and later logins on tty1 ask for
  # the password.
  services.getty = lib.mkIf config.graphical.enable {
    autologinUser = "malte";
    autologinOnce = true;
  };

  # Allow screen recorder to access the framebuffer as root
  programs.gpu-screen-recorder.enable = lib.mkIf config.graphical.enable true;
}
