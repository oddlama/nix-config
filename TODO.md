# TODO

Work that is started, but not finished.

## Post-quantum secrets on the hosts

Every node creates its own post-quantum age identity on activation
(`/persist/etc/age/host.pq.key`, `config/secrets.nix`), and agenix decrypts with it
next to the ssh host key. A node's copies are encrypted to it once its recipient is
in `<secretsDir>/host.pq.pub`.

- [ ] Deploy every host, then collect the recipients:
      `nix run .#collect-host-recipients -- <host>...` (sire and ward bring their
      guests). Commit the `host.pq.pub` files, `skagent batch -- agenix rekey`, deploy
      again. Done for nom, obenix and sentinel; left: envoy, kroma, sausebiene, sire,
      ward and the guests. A host's first deploy with the new initrd key needs
      `deploy <host> test` before `switch`.
- [ ] Once every node is rekeyed to its post-quantum recipient: drop
      `/persist/etc/ssh/ssh_host_ed25519_key` from `age.identityPaths`
      (`config/impermanence.nix`), so that no secret depends on a classic key anymore.
      Copies in the git history stay encrypted to the ssh keys.
- [ ] Let skagent manage the hosts' age identities in the TPM, bound to lanzaboote's
      measured Secure Boot, instead of a key file in `/persist`.

## Post-quantum ssh host keys

Every node has an `ssh-mldsa44-ed25519` host key next to its ed25519 one
(`config/ssh.nix`), and so has the initrd's ssh for unlocking.

- [ ] Clients: prefer it, since OpenSSH tries it last by default
      (`HostKeyAlgorithms ^ssh-mldsa44-ed25519` in `users/malte/ssh.nix`). They learn
      the new keys on their next login to a host (`UpdateHostKeys`).
- [ ] Once clients know the new keys: stop offering ed25519 in sshd and the initrd.
      The ed25519 key file stays as long as agenix uses it (above).
- [ ] Except forgejo's ssh (ward-forgejo, git over port 9922 through sentinel): keep
      ed25519 there for git clients without ML-DSA.

## Keys

- [ ] Retire the `github3` ssh alias and its plain `~/.ssh/id_ed25519`
      (`users/malte/ssh.nix`, persisted in `hosts/nom/default.nix`) once skagent keeps
      keys in the TPM.

## Baalda (sire-baalda)

- [ ] After its first boot: `nix run .#collect-host-recipients -- sire`, commit
      `hosts/sire/secrets/baalda/host.pq.pub`, `skagent batch -- agenix rekey`, deploy
      sire again. Until then its secrets are encrypted to a dummy key.
- [ ] Backups: a storage box subuser for it (Hetzner, then `hetzner.storageboxes.dusk.users`
      in `secrets/global.nix.age`), then `backups.storageBoxes.dusk` with
      `withPostgres = true` in `hosts/sire/guests/baalda.nix`. The desktops keep their
      own copies, but only Postgres has everyone's.
- [ ] Outbound email (password reset, invitations, new sign-in notices): an account
      on stalwart, `EMAIL_FROM` and `secretFiles.SMTP_URL`.
