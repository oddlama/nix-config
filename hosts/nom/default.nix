{
  config,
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

  # TEMPORARY: Jetson flashing. aarch64 emulation for building its images,
  # seat access to the Jetson in recovery mode and to its NixOS serial gadget,
  # no USB autosuspend for them (the Boot ROM's recovery mode doesn't survive it).
  boot.binfmt.emulatedSystems = [ "aarch64-linux" ];
  services.udev.packages = [
    (pkgs.writeTextDir "lib/udev/rules.d/70-jetson-flashing.rules" ''
      SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="0955", ATTR{idProduct}=="7[0-9a-f]23", TAG+="uaccess", ATTR{power/control}="on"
      SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="1d6b", ATTR{idProduct}=="0104", ATTR{manufacturer}=="NixOS", ATTR{product}=="serial", ATTR{power/control}="on"
      SUBSYSTEM=="tty", ATTRS{idVendor}=="1d6b", ATTRS{idProduct}=="0104", ATTRS{manufacturer}=="NixOS", ATTRS{product}=="serial", TAG+="uaccess"
    '')
  ];
  # A remote builder's binary cache, through an SSH tunnel. Not a default
  # substituter (the tunnel is mostly down): `--option extra-substituters
  # http://localhost:5000` per build. Its keys are in the local repo secrets.
  nix.settings = {
    trusted-substituters = [ "http://localhost:5000" ];
    trusted-public-keys = config.repo.secrets.local.work.trustedPublicKeys;
    # Firmware for fused Jetsons: the key set in RAM at /run/keys/jetson only
    # while signing and flashing; the signing builds see it through the sandbox
    # ("?": fine while it's absent), and require a system feature (repo secrets).
    extra-sandbox-paths = [ "/run/keys/jetson?" ];
    extra-system-features = config.repo.secrets.local.work.systemFeatures;
  };

  topology.self.icon = "devices.laptop";
}
