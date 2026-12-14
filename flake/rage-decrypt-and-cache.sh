#!/usr/bin/env bash

set -euo pipefail

print_out_path=false
if [[ "$1" == "--print-out-path" ]]; then
	print_out_path=true
	shift
fi

# The encrypted file, and the path it has in the repository, which names the
# cached output (the file may be a copy of its own in the store)
file="$1"
name="$2"
shift 2
identities=("$@")

# Strip .age suffix, and store path prefix or ./ if applicable
basename="${name%".age"}"
[[ "$name" == "/nix/store/"* ]] && basename="${basename#*"-"}"
[[ "$name" == "./"* ]] && basename="${basename#"./"}"

# Calculate a unique content-based identifier (relocations of
# the source file in the nix store should not affect caching)
new_name="$(sha512sum "$file")"
new_name="${new_name:0:32}-${basename//"/"/"%"}"

# Derive the path where the decrypted file will be stored
out="/var/tmp/nix-import-encrypted/$UID/$new_name"
umask 077
mkdir -p "$(dirname "$out")"

# Decrypt only if necessary
if [[ ! -e "$out" ]]; then
	args=()
	for i in "${identities[@]}"; do
		args+=("--identity" "$i")
	done
	rage --decrypt "${args[@]}" --output "$out" "$file"
fi

# Print out path or decrypted content
if [[ "$print_out_path" == true ]]; then
	echo "$out"
else
	cat "$out"
fi
