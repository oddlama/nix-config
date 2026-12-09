{
  config,
  inputs,
  lib,
  ...
}:
let
  # The host entries in userSecrets still use the old matchBlocks attribute names
  toDirectives =
    block:
    lib.filterAttrs (_: v: v != null) {
      HostName = block.hostname or null;
      Port = block.port or null;
      User = block.user or null;
    };
in
{
  # Keys come from skagent (SSH_AUTH_SOCK, skagent.nix), and ssh offers all of
  # them. A server only asks for a signature (a touch) for a key it accepts.
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings = {
      # Log in as root unless a host says otherwise (git@ in git's URLs wins too).
      # home-manager writes this block last, as ssh takes a setting's first value.
      "*".User = "root";

      # obenix is in another network: reach it through the dev wireguard
      obenix.HostName = inputs.self.globals.wireguard.dev.hosts.obenix.ipv4;

      # Secondary GitHub account: clone with git@github3:<owner>/<repo>.git
      # GitHub logs in with the first key it knows, and skagent's would log in
      # to the main account, so this alias bypasses the agent.
      "github3" = {
        HostName = "github.com";
        User = "git";
        IdentityFile = [ "~/.ssh/id_ed25519" ];
        IdentityAgent = "none";
      };
    }
    // lib.mapAttrs (_: toDirectives) config.userSecrets.ssh.matchBlocks;
  };
}
