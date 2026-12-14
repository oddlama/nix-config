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
    # iets's `use flake`, as its NixOS module would set it up system-wide; the
    # `iets` it runs comes from ./iets.nix
    + builtins.readFile "${inputs.iets}/nix/direnvrc";
  };

  home.persistence."/state".directories = [
    ".local/share/direnv"
    ".cache/direnv"
    # iets's caches, and the GC roots of its shells
    ".cache/iets"
  ];
}
