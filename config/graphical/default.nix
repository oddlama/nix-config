{
  config,
  lib,
  minimal,
  pkgs,
  ...
}:
{
  imports = lib.optionals (!minimal) [
    ./fonts.nix
    ./steam.nix
    ./xserver.nix
  ];

  config = lib.mkMerge [
    { graphical.enable = true; }
    (lib.mkIf (!minimal) {
      # For Star Citizen. See https://github.com/starcitizen-lug/knowledge-base/wiki for more info.
      boot.kernel.sysctl = lib.mkIf config.graphical.gaming.enable {
        "vm.max_map_count" = 16777216;
        "fs.file-max" = 524288;
      };

      # Needed for gtk
      programs.dconf.enable = true;
      # gcr's prompter, for pinentry-gnome3 and gnome-keyring's password prompts
      services.dbus.packages = [ pkgs.gcr_3 ];
      services.printing.enable = true;
      services.printing.drivers = [ pkgs.epson-escpr ];

      # noctalia takes date formatting and the first day of the week from LC_TIME
      i18n.extraLocales = [ "de_DE.UTF-8/UTF-8" ];

      # For some reason this is default enabled by this file
      # https://github.com/nixos/nixpkgs/blob/master/nixos/modules/services/misc/graphical-desktop.nix
      services.speechd.enable = false;

      # We actually use the home-manager module to add the actual portal config,
      # but need this so relevant implementations are found
      environment.pathsToLink = [
        "/share/xdg-desktop-portal"
      ];
    })
  ];
}
