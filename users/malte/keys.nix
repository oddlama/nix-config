# Malte's resident FIDO2 ssh keys (ssh:personal, served by skagent), one on each
# personal YubiKey. Root and malte logins, the installer and git signing take
# them from here.
# The work key is in userSecrets (git.work.key).
{
  # YubiKey 15209174, Personal
  personal = "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIAnquLeZeVqNl8KmphF4X9bKE0FCWyK/VPEJFIUjXwalAAAADHNzaDpwZXJzb25hbA== yubikey:15209174";
  # YubiKey 12764721, Personal Backup
  personalBackup = "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAICB1r4qkbAwGGo/LEiEXlzFeAVr3NDUyFFLLHF9X5uhaAAAADHNzaDpwZXJzb25hbA== yubikey:12764721";
}
