{ pkgs, ... }:
{
  system.stateVersion = "24.11";
  nix.extraOptions = ''
    experimental-features = nix-command flakes
  '';

  console.keyMap = "de-latin1-nodeadkeys";

  boot.loader.systemd-boot.enable = true;

  users.users.root = {
    password = "nixos";
    openssh.authorizedKeys.keys = with import ../users/malte/keys.nix; [
      personal
      personalBackup
    ];
  };

  environment = {
    variables.EDITOR = "nvim";
    systemPackages = with pkgs; [
      neovim
      git
      tmux
      parted
      ripgrep
      fzf
      wget
      curl
    ];

    etc.issue.text = ''
      \d  \t
      This is \e{cyan}\n\e{reset} [\e{lightblue}\l\e{reset}] (\s \m \r)
      \e{halfbright}\4\e{reset} \e{halfbright}\6\e{reset}
    '';
  };
}
