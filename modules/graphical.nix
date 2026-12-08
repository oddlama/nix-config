{ lib, ... }:
{
  options.graphical = {
    enable = lib.mkEnableOption ''
      the desktop. Set by importing config/graphical. Users add their desktop
      configuration (and what needs a plugged-in YubiKey) only where it is set
    '';
    gaming.enable = lib.mkOption {
      description = "Enables gaming on this machine and will add a lot of gaming related packages and configuration.";
      default = false;
      type = lib.types.bool;
    };
  };
}
