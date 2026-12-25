{
  lib,
  rustPlatform,
  fetchPnpmDeps,
  pnpmConfigHook,
  pnpm_10,
  nodejs_22,
  nodejs-slim_22,
  cargo-tauri,
  cacert,
  pkg-config,
  wrapGAppsHook3,
  glib-networking,
  webkitgtk_4_1,
  sqlite,
  dbus,
  baalda-server,
}:
let
  nodejs = nodejs_22;
  pnpm = pnpm_10.override { nodejs-slim = nodejs-slim_22; };
in
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "baalda-desktop";
  # One release for both, so the app never runs ahead of the server.
  inherit (baalda-server) version src;

  cargoRoot = "app/apps/desktop/src-tauri";
  buildAndTestSubdir = finalAttrs.cargoRoot;
  cargoHash = "sha256-ObXx2ZNW/zUrVhSX4A4YQdSnsA353y4TtplK9quuBOk=";

  pnpmRoot = "app";
  pnpmWorkspaces = [ "desktop" ];
  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs)
      pname
      version
      src
      pnpmWorkspaces
      ;
    sourceRoot = "${finalAttrs.src.name}/${finalAttrs.pnpmRoot}";
    inherit pnpm;
    fetcherVersion = 5;
    hash = "sha256-V2XuqX7mLcAWFcWZWLZA8lxtADtpdrUu294i2aN28S0=";
  };

  # Updates come with the package: the app's own updater can't replace a
  # store path, so its check never finds one.
  postPatch = ''
    substituteInPlace app/apps/desktop/src/lib/updater.ts \
      --replace-fail \
        'import { check, type Update } from "@tauri-apps/plugin-updater";' \
        'import { type Update } from "@tauri-apps/plugin-updater";
    const check = async (_options?: { timeout?: number }): Promise<Update | null> => null;'
  '';

  tauriBuildFlags = [
    "--config"
    (builtins.toJSON {
      # Not the crate's name, `desktop`
      mainBinaryName = "baalda";
      # Updater artifacts need upstream's signing key.
      bundle.createUpdaterArtifacts = false;
      bundle.category = "Productivity";
    })
  ];

  # baalda:// links (e.g. the server's /open/connect page) arrive as the
  # argument. And the 2x icon belongs in a directory icon themes know.
  postInstall = ''
    substituteInPlace $out/share/applications/Baalda.desktop \
      --replace-fail "Exec=baalda" "Exec=baalda %u"
    mv $out/share/icons/hicolor/256x256@2 $out/share/icons/hicolor/256x256
  '';

  nativeBuildInputs = [
    cargo-tauri.hook
    nodejs
    pnpm
    pnpmConfigHook
    pkg-config
    wrapGAppsHook3
  ];

  buildInputs = [
    glib-networking
    webkitgtk_4_1
    # rusqlite's bundled SQLite: nixpkgs' cargo hook links the system's
    sqlite
    # keyring's Secret Service client
    dbus
  ];

  # Root certificates for the tests that build the HTTP client.
  nativeCheckInputs = [ cacert ];
  # Installing a vault's sync rules sets the code-file switch process-wide,
  # so tests running side by side flip each other's.
  dontUseCargoParallelTests = true;

  meta = {
    description = "Team second brain on plain Markdown files, edited together in real time";
    homepage = "https://baalda.com";
    changelog = "https://github.com/naveedharri/baalda/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.asl20;
    mainProgram = "baalda";
    platforms = [ "x86_64-linux" ];
  };
})
