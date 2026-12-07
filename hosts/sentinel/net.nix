{
  config,
  globals,
  lib,
  ...
}:
let
  icfg = config.repo.secrets.local.networking.interfaces.wan;
in
{
  networking.hostId = config.repo.secrets.local.networking.hostId;
  networking.domain = globals.domains.me;

  globals.monitoring.ping.sentinel = {
    hostv4 = lib.net.cidr.ip icfg.hostCidrv4;
    hostv6 = lib.net.cidr.ip icfg.hostCidrv6;
    network = "internet";
  };

  # Forwarding required for forgejo 9922->22 and between the dev wireguard's peers.
  # IPv6 can only be forwarded globally, not per interface.
  boot.kernel.sysctl."net.ipv4.ip_forward" = 1;
  boot.kernel.sysctl."net.ipv6.conf.all.forwarding" = 1;

  boot.initrd.systemd.network = {
    enable = true;
    networks = {
      inherit (config.systemd.network.networks) "10-wan";
    };
  };

  systemd.network.networks = {
    "10-wan" = {
      address = [
        icfg.hostCidrv4
        icfg.hostCidrv6
      ];
      gateway = [ "fe80::1" ];
      routes = [
        { Destination = "172.31.1.1"; }
        {
          Gateway = "172.31.1.1";
          GatewayOnLink = true;
        }
      ];
      matchConfig.MACAddress = icfg.mac;
      networkConfig.IPv6PrivacyExtensions = "yes";
      # IPv6 forwarding makes networkd ignore RAs by default. Keep accepting them.
      networkConfig.IPv6AcceptRA = true;
      linkConfig.RequiredForOnline = "routable";
    };
  };

  networking.nftables.firewall.zones.untrusted.interfaces = [ "wan" ];
  networking.nftables.chains.forward.dnat = {
    after = [ "conntrack" ];
    rules = [ "ct status dnat accept" ];
  };
  networking.nftables.firewall.rules.forward-dev-vpn-traffic = {
    from = [ "wg-dev" ];
    to = [ "wg-dev" ];
    verdict = "accept";
  };

  globals.wireguard.proxy-sentinel = {
    host = config.networking.fqdn;
    openFirewall = true;
    hosts.${config.node.name}.server = true;
  };

  globals.wireguard.dev = {
    host = config.networking.fqdn;
    openFirewall = true;
    hosts.${config.node.name}.server = true;
  };
}
