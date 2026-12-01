# Containers with the NVIDIA GPU, for a simulator run with Docker Compose (its
# workers use the GPU). Podman with Docker's socket and CLI for Compose; the
# GPU reaches containers through CDI (nvidia.com/gpu=all).
{ pkgs, ... }:
{
  virtualisation.podman = {
    enable = true;
    dockerCompat = true;
    dockerSocket.enable = true;
    defaultNetwork.settings.dns_enabled = true;
  };
  hardware.nvidia-container-toolkit.enable = true;
  environment.systemPackages = [ pkgs.docker-compose ];
}
