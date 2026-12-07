{ config, globals, ... }:
let
  lan1 = {
    DHCP = "yes";
    matchConfig.MACAddress = config.repo.secrets.local.networking.interfaces.lan1.mac;
    networkConfig.IPv6PrivacyExtensions = true;
  };
  dev = globals.wireguard.dev.hosts.${config.node.name};
in
{
  networking = {
    inherit (config.repo.secrets.local.networking) hostId;

    # NetworkManager (with wpa_supplicant) instead of iwd + networkd, so that
    # UniFi Endpoint can provision WiFi and wired 802.1X connections.
    # systemd-networkd stays enabled from the base config but no longer
    # manages lan1 or wlan1, only the wireguard interfaces.
    networkmanager = {
      enable = true;
      dns = "systemd-resolved";
      connectionConfig."ipv6.ip6-privacy" = 2;
      unmanaged = [ "interface-name:${dev.linkName}" ];
    };
    # Probes every serial device, which interferes with flashing dev boards.
    modemmanager.enable = false;
  };

  # Only used in the initrd, where NetworkManager isn't available
  boot.initrd.systemd.network = {
    enable = true;
    networks."10-lan1" = lan1;
  };

  environment.persistence."/persist".directories = [
    {
      directory = "/etc/NetworkManager/system-connections";
      mode = "0700";
    }
  ];
  environment.persistence."/state".directories = [
    {
      directory = "/var/lib/NetworkManager";
      mode = "0700";
    }
  ];

  networking.nftables.firewall = {
    zones.untrusted.interfaces = [
      "lan1"
      "wlan1"
    ];
  };

  # UniFi Endpoint's VPN (ui-vpn) is a wg-quick full tunnel: whatever lacks its
  # fwmark 51820 (0xca6c) goes into it, also dev's encrypted packets, which
  # never arrive. With that mark they take the regular route, like ui-vpn's own.
  # Mullvad still tunnels them, since it routes by a mark of its own.
  systemd.network.netdevs.${dev.unitConfName}.wireguardConfig.FirewallMark = 51820;
}
