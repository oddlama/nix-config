inputs: [
  (import ./scripts)
  (
    final: prev:
    let
      pkgs2511 = import inputs.nixpkgs-2511 { inherit (prev.stdenv.hostPlatform) system; };
    in
    {
      affine-server = prev.callPackage ./affine-server.nix {
        prisma-engines = final.prisma-engines_6_8;
      };
      antirion = prev.callPackage ./antirion.nix { };
      baalda-desktop = final.callPackage ./baalda-desktop.nix { };
      baalda-server = prev.callPackage ./baalda-server.nix { };
      prisma-engines_6_8 = pkgs2511.callPackage ./prisma-engines.nix { };
      deploy = prev.callPackage ./deploy.nix { };
      git-fuzzy = prev.callPackage ./git-fuzzy { };
      segoe-ui-ttf = prev.callPackage ./segoe-ui-ttf.nix { };
      zsh-histdb-skim = prev.callPackage ./zsh-skim-histdb.nix { };
      part-db = prev.callPackage ./part-db.nix { };
      neovim-clean = prev.neovim-unwrapped.overrideAttrs (old: {
        nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ prev.makeWrapper ];
        postInstall = ''
          ${old.postInstall or ""}
          wrapProgram $out/bin/nvim --add-flags "--clean"
        '';
      });
      # pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
      #   (pythonFinal: pythonPrev: {
      #     xy = pythonPrev.xy.overrideAttrs { };
      #     foo = pythonFinal.callPackage ./foo.nix { };
      #   })
      # ];
    }
  )
]
