{ self, ... }:
{
  perSystem =
    { lib, pkgs, ... }:
    let
      relative = path: lib.removePrefix "${toString self.outPath}/" (toString path);
      # Per host: where each node's recipient shows on the host (a guest's /persist
      # is mounted there) -> the node's secrets directory in this repository.
      sources = lib.mapAttrs (
        hostName: host:
        {
          "/persist/etc/age/host.pq.pub" = relative host.config.node.secretsDir;
        }
        // lib.mapAttrs' (
          guestName: guest:
          lib.nameValuePair "${guest.zfs."/persist".hostMountpoint}/etc/age/host.pq.pub" (
            relative self.nodes."${hostName}-${guestName}".config.node.secretsDir
          )
        ) host.config.guests
      ) self.nixosConfigurations;

      # Run by the host's login shell: "<path> <recipient>" for each file there
      remoteCommand =
        paths:
        "for f in ${lib.escapeShellArgs paths}; do "
        + ''if [ -r "$f" ]; then printf '%s %s\n' "$f" "$(cat "$f")"; fi; done'';

      caseArm = hostName: dirOf: ''
        ${hostName})
          # shellcheck disable=SC2016 # expands on the host
          command=${lib.escapeShellArg (remoteCommand (lib.attrNames dirOf))}
          dir_of=(${
            lib.concatStrings (
              lib.mapAttrsToList (path: dir: "[${lib.escapeShellArg path}]=${lib.escapeShellArg dir} ") dirOf
            )
          })
          ;;
      '';
    in
    {
      # The post-quantum age recipients the nodes created for themselves
      # (config/secrets.nix), into <secretsDir>/host.pq.pub. From then on agenix-rekey
      # encrypts their copies to them: `skagent batch -- agenix rekey` afterwards.
      apps.collect-host-recipients = {
        type = "app";
        program = lib.getExe (
          pkgs.writeShellApplication {
            name = "collect-host-recipients";
            runtimeInputs = [
              pkgs.coreutils
              pkgs.openssh
            ];
            text = ''
              if [[ $# -eq 0 ]]; then
                echo "Usage: collect-host-recipients HOST[=SSH-DESTINATION]..." >&2
                echo "Hosts: ${lib.concatStringsSep " " (lib.attrNames sources)}" >&2
                exit 1
              fi
              [[ -e flake.nix ]] || { echo "Run this in the repository's root." >&2; exit 1; }

              status=0
              declare -A dir_of
              for arg in "$@"; do
                host=''${arg%%=*}
                destination=''${arg#*=}
                dir_of=()
                case "$host" in
                ${lib.concatStrings (lib.mapAttrsToList caseArm sources)}
                  *) echo "$host: no such host" >&2; status=1; continue ;;
                esac

                if ! found=$(ssh "$destination" -- "$command"); then
                  echo "$host: couldn't reach $destination" >&2
                  status=1
                  continue
                fi

                declare -A seen=()
                while read -r path recipient; do
                  [[ -n "$path" ]] || continue
                  dir=''${dir_of[$path]}
                  if [[ ! "$recipient" =~ ^age1pq1[02-9ac-hj-np-z]+$ ]]; then
                    echo "$dir: not a post-quantum age recipient, skipped" >&2
                    status=1
                    continue
                  fi
                  seen[$path]=1
                  if [[ "$(cat "$dir/host.pq.pub" 2>/dev/null)" == "$recipient" ]]; then
                    echo "$dir: unchanged"
                  else
                    echo "$recipient" > "$dir/host.pq.pub"
                    echo "$dir: written"
                  fi
                done <<< "$found"
                for path in "''${!dir_of[@]}"; do
                  [[ -n "''${seen[$path]:-}" ]] \
                    || echo "''${dir_of[$path]}: not there yet (deploy first)" >&2
                done
                unset seen
              done
              exit "$status"
            '';
          }
        );
      };
    };
}
