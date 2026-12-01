{
  inputs,
  pkgs,
  lib,
  minimal,
  ...
}:
{
  imports = [
    inputs.nixos-hardware.nixosModules.common-cpu-intel
    inputs.nixos-hardware.nixosModules.common-pc-laptop
    inputs.nixos-hardware.nixosModules.common-pc-laptop-ssd

    ../../config

    ../../config/hardware/bluetooth.nix
    ../../config/hardware/intel.nix
    ../../config/hardware/nvidia.nix
    ../../config/hardware/physical.nix

    ../../config/dev
    ../../config/graphical
    ../../config/optional/laptop.nix
    ../../config/optional/sound.nix
    ../../config/optional/zfs.nix

    ../../users/malte

    ./fs.nix
    ./net.nix
    ./simulator.nix
  ];

  system.stateVersion = lib.mkForce "26.11";
  nixpkgs.hostPlatform = "x86_64-linux";
  boot.mode = "efi";
  boot.initrd.availableKernelModules = [
    "xhci_pci"
    "ahci"
    "nvme"
    "usbhid"
    "usb_storage"
    "sd_mod"
  ];

  console = {
    font = "ter-v28n";
    packages = [ pkgs.terminus_font ];
  };

  # FIXME: fuck optional modules and make this more adjustable via settings
  graphical.gaming.enable = true;

  hardware.nvidia.prime = {
    offload.enable = true;
    offload.enableOffloadCmd = true;
    intelBusId = "PCI:0:2:0";
    nvidiaBusId = "PCI:1:0:0";
  };

  # UniFi Identity VPN. Its WiFi/802.1X features need NetworkManager, but nom uses iwd.
  programs.unifi-endpoint.enable = true;

  services.mullvad-vpn.enable = true;
  environment.persistence."/persist".directories = [
    {
      directory = "/etc/mullvad-vpn";
      user = "root";
      group = "root";
      mode = "0700";
    }
  ];

  # Key for the secondary GitHub account (github3 in users/malte/ssh.nix).
  # users/malte, and with it the user, is absent from the minimal system.
  environment.persistence."/persist".users = lib.mkIf (!minimal) {
    malte.files = [
      {
        file = ".ssh/id_ed25519";
        parentDirectory.mode = "0700";
      }
      {
        file = ".ssh/id_ed25519.pub";
        parentDirectory.mode = "0700";
      }
    ];
  };

  topology.self.icon = "devices.laptop";
}
