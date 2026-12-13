{ inputs, ... }:
{
  programs.direnv = {
    enable = true;
    # `use flake` through iets instead (below)
    nix-direnv.enable = false;

    # Store layout configs in an XDG directory and not in a .direnv local directory
    stdlib = ''
      : ''${XDG_CACHE_HOME:=$HOME/.cache}
      declare -A direnv_layout_dirs
      direnv_layout_dir() {
          echo "''${direnv_layout_dirs[$PWD]:=$(
              echo -n "$XDG_CACHE_HOME"/direnv/layouts/
              echo -n "$PWD" | shasum | cut -d ' ' -f 1
          )}"
      }
    ''
    # What the iets NixOS module does for a system-wide direnv
    + builtins.readFile "${inputs.iets}/nix/direnvrc";
  };

  home.persistence."/state".directories = [
    ".local/share/direnv"
    ".cache/direnv"
    # iets's caches, and the GC roots of its shells
    ".cache/iets"
  ];
}
