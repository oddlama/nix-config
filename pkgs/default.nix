inputs: [
  (import ./scripts)
  (
    final: prev:
    let
      pkgs2511 = import inputs.nixpkgs-2511 { inherit (prev.stdenv.hostPlatform) system; };

      # Segger only serves J-Link after a license-accepting POST, but curl 8.23
      # refuses `-C -` on any POST ("HTTP upload cannot be resumed"), and
      # fetchurl always passes it. Same name and hash as fetchurl's flat FOD,
      # so no output path changes. Drop once nixpkgs' fetchurl or segger-jlink
      # stops combining the two.
      fetchSeggerJlink =
        {
          url,
          hash,
          curlOpts,
        }:
        prev.stdenvNoCC.mkDerivation {
          name = baseNameOf url;
          inherit url curlOpts;
          nativeBuildInputs = [ prev.buildPackages.curl ];
          SSL_CERT_FILE = "${prev.cacert}/etc/ssl/certs/ca-bundle.crt";
          impureEnvVars = prev.lib.fetchers.proxyImpureEnvVars;
          outputHash = hash;
          outputHashMode = "flat";
          preferLocalBuild = true;
          # curlOpts is unquoted on purpose: it is a flag list, as in fetchurl.
          buildCommand = ''
            curl --fail --location --retry 3 $curlOpts --output "$out" "$url"
          '';
        };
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
      # Shell plugins never touch the network nor run code that could:
      # - fast-syntax-highlighting: every shell without a cached secondary theme
      #   (root's home is wiped on boot) fetched it from GitHub without a timeout
      #   and hung the login while offline; the release ships that theme. While
      #   typing, `perl -e …` ran `perl -c` (BEGIN blocks, `use`) and `make …` ran
      #   `make -p` (the Makefile's $(shell …)).
      # - fzf-tab: a module version mismatch prompted at startup to git clone zsh
      #   and curl patches into the store; Nix builds that module.
      # - zsh-histdb: histdb-sync git pulls and pushes the history database.
      # Drop each once upstream or nixpkgs does the same.
      zsh-fast-syntax-highlighting = prev.zsh-fast-syntax-highlighting.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [
          ./zsh-fast-syntax-highlighting-no-download.patch
          ./zsh-fast-syntax-highlighting-no-code-execution.patch
        ];
        installPhase = old.installPhase + ''
          cp -- share/free_theme.zsh "$plugindir"/
        '';
      });
      zsh-fzf-tab = prev.zsh-fzf-tab.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ ./zsh-fzf-tab-no-module-download.patch ];
      });
      zsh-histdb = prev.zsh-histdb.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ ./zsh-histdb-no-sync.patch ];
      });
      part-db = prev.callPackage ./part-db.nix { };
      neovim-clean = prev.neovim-unwrapped.overrideAttrs (old: {
        nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ prev.makeWrapper ];
        postInstall = ''
          ${old.postInstall or ""}
          wrapProgram $out/bin/nvim --add-flags "--clean"
        '';
      });
      # unifi-endpoint 1.1's privileged helper runs wg-quick under pkexec, whose
      # PATH has no coreutils, and wg-quick needs readlink, cat, rm, mv, stat and
      # sort ("readlink: command not found"). A fallback, like the wrapper's
      # iptables and openresolv. Drop once nixpkgs' wg-quick or unifi-endpoint
      # module brings them.
      wireguard-tools = prev.wireguard-tools.overrideAttrs (old: {
        postFixup =
          (old.postFixup or "")
          + prev.lib.optionalString prev.stdenv.hostPlatform.isLinux ''
            wrapProgram $out/bin/wg-quick --suffix PATH : ${prev.lib.makeBinPath [ prev.coreutils ]}
          '';
      });
      segger-jlink = prev.segger-jlink.override { fetchurl = fetchSeggerJlink; };
      segger-jlink-headless = prev.segger-jlink-headless.override { fetchurl = fetchSeggerJlink; };
      # pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
      #   (pythonFinal: pythonPrev: {
      #     xy = pythonPrev.xy.overrideAttrs { };
      #     foo = pythonFinal.callPackage ./foo.nix { };
      #   })
      # ];
    }
  )
]
