{
  config,
  globals,
  pkgs,
  ...
}:
{
  users.users.root = {
    inherit (globals.root) hashedPassword;
    openssh.authorizedKeys.keys = [
      "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAICB1r4qkbAwGGo/LEiEXlzFeAVr3NDUyFFLLHF9X5uhaAAAADHNzaDpwZXJzb25hbA== yubikey:12764721"
    ];
    shell = pkgs.zsh;
  };

  home-manager.users.root = {
    imports = [
      ../config
    ];

    home = {
      username = config.users.users.root.name;

      packages = with pkgs; [
        neovim
        wireguard-tools
      ];
    };
  };
}
