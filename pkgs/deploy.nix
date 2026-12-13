{
  bc,
  writeShellApplication,
}:
writeShellApplication {
  name = "deploy";
  runtimeInputs = [ bc ];
  text = ''
    set -euo pipefail
    shopt -s lastpipe # allow cmd | readarray

    function die() { echo "error: $*" >&2; exit 1; }
    function show_help() {
      echo 'Usage: deploy [OPTIONS] <host[=destination],...> [ACTION] [destination]'
      echo "Builds, pushes and activates nixosConfigurations on target systems."
      echo ""
      echo 'ACTION:'
      echo '  switch          [default] Switch immediately to the new configuration and make it the boot default'
      echo '  boot            Make the configuration the new boot default'
      echo "  test            Activate the configuration but don't make it the boot default"
      echo "  dry-activate    Don't activate, just show what would be done"
      echo ""
      echo 'destination:'
      echo '  Where to reach a host instead of by its name, as [user@]address[:port] (an IPv6'
      echo '  address in brackets if a port follows): after the host (sire=10.0.0.2,ward), or'
      echo '  as the third argument when deploying a single host.'
      echo ""
      echo 'OPTIONS:'
      echo '  -J, --jump <[user@]host[:port],...>   Connect to every host through these jump hosts (ssh -J)'
      echo '  -h, --help                            Show this help'
      echo '  Other options, and everything after --, are passed to nix build.'
      echo ""
      echo "A host's SSH key must match hosts/<host>/secrets/host.pub, whatever address it is"
      echo 'reached at. Each host gets one SSH connection, which all steps share.'
      echo 'Only switch and boot add a generation to the system profile, as with nixos-rebuild.'
    }

    function time_start() {
      T_START=$(date +%s.%N)
    }

    function time_next() {
      T_END=$(date +%s.%N)
      T_LAST=$(bc <<< "scale=1; ($T_END - $T_START)/1")
      T_START="$T_END"
    }

    # A value that ends up in NIX_SSHOPTS, which nix splits at whitespace.
    function check_word() {
      [[ "$2" =~ ^[^[:space:]-][^[:space:]]*$ ]] || die "Invalid $1: '$2'"
    }

    declare -A DEST_ADDRESS DEST_USER DEST_PORT PINNED
    # Records where to reach a host: [user@]address[:port].
    function set_destination() {
      local host="$1" dest="$2" user="" port=""
      check_word "destination for $host" "$dest"
      if [[ "$dest" == *@* ]]; then
        user="''${dest%%@*}"
        dest="''${dest#*@}"
      fi
      if [[ "$dest" =~ ^\[([^]]+)\](:([0-9]+))?$ ]]; then
        dest="''${BASH_REMATCH[1]}"
        port="''${BASH_REMATCH[3]}"
      elif [[ "$dest" =~ ^([^:]+):([0-9]+)$ ]]; then
        dest="''${BASH_REMATCH[1]}"
        port="''${BASH_REMATCH[2]}"
      fi
      [[ -n "$dest" ]] || die "Destination for $host has no address"
      DEST_ADDRESS["$host"]="$dest"
      DEST_USER["$host"]="$user"
      DEST_PORT["$host"]="$port"
    }

    # The SSH options for a host, in SSH_ARGS: its destination, the jump hosts, its
    # pinned host key and the shared connection.
    function ssh_options() {
      local host="$1"
      SSH_ARGS=(
        -o ControlMaster=auto
        -o "ControlPath=$WORK_DIR/%C"
        -o ControlPersist=15m
      )
      if [[ -n "''${DEST_ADDRESS["$host"]-}" ]]; then
        SSH_ARGS+=(-o "HostName=''${DEST_ADDRESS["$host"]}")
        [[ -z "''${DEST_USER["$host"]}" ]] || SSH_ARGS+=(-o "User=''${DEST_USER["$host"]}")
        [[ -z "''${DEST_PORT["$host"]}" ]] || SSH_ARGS+=(-o "Port=''${DEST_PORT["$host"]}")
      fi
      [[ -z "$JUMP" ]] || SSH_ARGS+=(-o "ProxyJump=$JUMP")
      if [[ -n "''${PINNED["$host"]-}" ]]; then
        SSH_ARGS+=(
          -o "HostKeyAlias=$host"
          -o "UserKnownHostsFile=$WORK_DIR/known_hosts"
          -o GlobalKnownHostsFile=/dev/null
          -o StrictHostKeyChecking=yes
          -o UpdateHostKeys=no
        )
      fi
    }

    USER_FLAKE_DIR=$(git rev-parse --show-toplevel 2>/dev/null || pwd) \
      || die "Could not determine current working directory. Something went very wrong."
    [[ -e "$USER_FLAKE_DIR/flake.nix" ]] \
      || die "Could not determine location of your project's flake.nix. Please run this at or below your main directory containing the flake.nix."
    cd "$USER_FLAKE_DIR"

    [[ $# -gt 0 ]] || {
      show_help
      exit 1
    }

    JUMP=""
    OPTIONS=()
    POSITIONAL_ARGS=()
    while [[ $# -gt 0 ]]; do
      case "$1" in
        "help"|"--help"|"-help"|"-h")
          show_help
          exit 1
          ;;
        -J|--jump)
          [[ $# -ge 2 ]] || die "$1 needs a jump host"
          JUMP="$2"
          shift
          ;;
        -J*) JUMP="''${1#-J}" ;;
        --jump=*) JUMP="''${1#--jump=}" ;;
        --)
          shift
          OPTIONS+=("$@")
          break
          ;;
        -*) OPTIONS+=("$1") ;;
        *) POSITIONAL_ARGS+=("$1") ;;
      esac
      shift
    done
    [[ -z "$JUMP" ]] || check_word "jump host" "$JUMP"

    [[ ''${#POSITIONAL_ARGS[@]} -ge 1 ]] \
      || die "Missing argument: <hosts...>"
    [[ ''${#POSITIONAL_ARGS[@]} -le 3 ]] \
      || die "Too many arguments given."

    ACTION="''${POSITIONAL_ARGS[1]-switch}"
    case "$ACTION" in
      switch|boot|test|dry-activate) ;;
      *) die "Unknown action '$ACTION' (switch, boot, test or dry-activate; the destination comes after it)" ;;
    esac

    HOSTS=()
    tr , '\n' <<< "''${POSITIONAL_ARGS[0]}" | sort -u | readarray -t HOST_SPECS
    for spec in "''${HOST_SPECS[@]}"; do
      host="''${spec%%=*}"
      [[ "$host" =~ ^[a-zA-Z0-9_-]+$ ]] || die "Invalid host name '$host'"
      [[ "$spec" != *=* ]] || set_destination "$host" "''${spec#*=}"
      HOSTS+=("$host")
    done
    if [[ ''${#POSITIONAL_ARGS[@]} -eq 3 ]]; then
      [[ ''${#HOSTS[@]} -eq 1 ]] \
        || die "A destination as third argument is for a single host; use host=destination"
      [[ -z "''${DEST_ADDRESS["''${HOSTS[0]}"]-}" ]] \
        || die "Two destinations for ''${HOSTS[0]}"
      set_destination "''${HOSTS[0]}" "''${POSITIONAL_ARGS[2]}"
    fi

    WORK_DIR=$(mktemp -d "''${XDG_RUNTIME_DIR:-/tmp}/deploy.XXXXXX")
    function cleanup() {
      for host in "''${HOSTS[@]}"; do
        ssh_options "$host"
        ssh "''${SSH_ARGS[@]}" -O exit "$host" &>/dev/null || true
      done
      rm -rf "$WORK_DIR"
    }
    trap cleanup EXIT

    # Pin every host's SSH key to the one in the repository.
    for host in "''${HOSTS[@]}"; do
      pubkey="hosts/$host/secrets/host.pub"
      if [[ -s "$pubkey" ]]; then
        read -r type key _ < "$pubkey"
        echo "$host $type $key" >> "$WORK_DIR/known_hosts"
        PINNED["$host"]=1
      else
        echo "[1;33mwarning:[m no $pubkey, checking $host's SSH key against known_hosts" >&2
      fi
    done

    # Expand flake paths for hosts definitions
    declare -A TOPLEVEL_FLAKE_PATHS
    for host in "''${HOSTS[@]}"; do
      TOPLEVEL_FLAKE_PATHS["$host"]=".#nixosConfigurations.$host.config.system.build.toplevel"
    done

    time_start

    # Get outputs of all derivations (should be cached)
    declare -A TOPLEVEL_STORE_PATHS
    for host in "''${HOSTS[@]}"; do
      toplevel="''${TOPLEVEL_FLAKE_PATHS["$host"]}"
      echo "[1;36m    Building [m📦 [34m''${host}[m"
      TOPLEVEL_STORE_PATHS["$host"]=$(nix build --no-link --print-out-paths "''${OPTIONS[@]}" "$toplevel") \
        || die "Failed to get derivation path for $host from ''${TOPLEVEL_FLAKE_PATHS["$host"]}"
      time_next
      echo "[1;32m       Built [m✅ [34m''${host}[m [33m''${TOPLEVEL_STORE_PATHS["$host"]}[m [90min ''${T_LAST}s[m"
    done

    for host in "''${HOSTS[@]}"; do
      store_path="''${TOPLEVEL_STORE_PATHS["$host"]}"
      ssh_options "$host"
      route="''${DEST_ADDRESS["$host"]-}"
      [[ -z "$JUMP" ]] || route="''${route:-$host} via $JUMP"
      echo "[1;36m     Copying [m➡️ [34m''${host}[m''${route:+ [90m($route)[m}"
      NIX_SSHOPTS="''${SSH_ARGS[*]}" nix copy --substitute-on-destination --to "ssh://$host" "$store_path" \
        || die "Failed to copy the configuration to $host"
      time_next
      echo "[1;32m      Copied [m✅ [34m''${host}[m [90min ''${T_LAST}s[m"
    done

    for host in "''${HOSTS[@]}"; do
      store_path="''${TOPLEVEL_STORE_PATHS["$host"]}"
      ssh_options "$host"
      echo "[1;36m    Applying [m⚙️ [34m''${host}[m"
      prev_system=$(ssh "''${SSH_ARGS[@]}" "$host" -- readlink -e /nix/var/nix/profiles/system)
      # Like nixos-rebuild: only these make a new generation.
      if [[ "$ACTION" == switch || "$ACTION" == boot ]]; then
        ssh "''${SSH_ARGS[@]}" "$host" -- /run/current-system/sw/bin/nix-env --profile /nix/var/nix/profiles/system --set "$store_path" \
          || die "Failed to set system profile"
      fi
      ssh "''${SSH_ARGS[@]}" "$host" -- "$store_path"/bin/switch-to-configuration "$ACTION" \
        || echo "Error while activating new system" >&2
      if [[ -n "$prev_system" ]]; then
        # nvd must be installed on the target system for this to work
        ssh "''${SSH_ARGS[@]}" "$host" -- nvd --color always diff "$prev_system" "$store_path" || true
      fi
      time_next
      echo "[1;32m     Applied [m✅ [34m''${host}[m [90min ''${T_LAST}s[m"
    done
  '';
}
