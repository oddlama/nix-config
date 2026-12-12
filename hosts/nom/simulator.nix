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
  # Docker's default for image names without a registry ("ubuntu:24.04")
  virtualisation.containers.registries.settings.unqualified-search-registries = [ "docker.io" ];
  environment.systemPackages = [ pkgs.docker-compose ];
}
