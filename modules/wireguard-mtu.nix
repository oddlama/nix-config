# The wireguard module from nixos-extra-modules keeps the kernel default MTU of
# 1420, which assumes a 1500-byte path between the peers. Some paths carry less
# and drop bigger packets without returning "fragmentation needed": kroma ->
# 10.45.0.60 on dev only passed 1408-byte packets, so TCP stalled on its first
# full-sized segment (ssh hung at "expecting SSH2_MSG_KEX_ECDH_REPLY").
# 1280 is the IPv6 minimum and what Tailscale uses, small enough for PPPoE,
# DS-Lite, mobile networks and nested VPNs on the roaming machines.
{
  config,
  globals,
  lib,
  ...
}:
let
  mtu = 1280;

  memberWG = lib.filterAttrs (_: cfg: cfg.hosts ? ${config.node.name}) globals.wireguard;
in
{
  # Set on the .network rather than the .netdev, so networkd also applies it to
  # already existing interfaces when the config is switched.
  systemd.network.networks = lib.flip lib.mapAttrs' memberWG (
    _: networkCfg:
    lib.nameValuePair networkCfg.hosts.${config.node.name}.unitConfName {
      linkConfig.MTUBytes = toString mtu;
    }
  );
}
