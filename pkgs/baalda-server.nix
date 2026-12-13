{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchPnpmDeps,
  pnpmConfigHook,
  pnpm_10,
  nodejs_22,
  nodejs-slim_22,
  makeWrapper,
  nix-update-script,
}:
let
  nodejs = nodejs_22;
  pnpm = pnpm_10.override { nodejs-slim = nodejs-slim_22; };
in
stdenv.mkDerivation (finalAttrs: {
  pname = "baalda-server";
  version = "0.1.122";

  src = fetchFromGitHub {
    owner = "naveedharri";
    repo = "baalda";
    tag = "v${finalAttrs.version}";
    hash = "sha256-0buStI5x9pu8sywIqyvEFYX81cdWAbCOiNyJY7FXb08=";
  };

  # HOST: the address to listen on. Upstream always binds every interface.
  patches = [ ./baalda-server-bind-host.patch ];

  pnpmRoot = "app";
  pnpmWorkspaces = [ "server" ];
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
    hash = "sha256-FobzonPP2L8hgpzZA8iLDaRb3UK5iiS3labcXZPp+aA=";
  };

  nativeBuildInputs = [
    nodejs
    pnpm
    pnpmConfigHook
    makeWrapper
  ];

  buildPhase = ''
    runHook preBuild
    pnpm --dir app --filter server run build
    runHook postBuild
  '';

  # Most of upstream's tests need a Postgres with its fixtures; the NixOS
  # module's VM test covers the service instead.
  doCheck = false;

  installPhase = ''
    runHook preInstall

    lib=$out/lib/baalda-server
    # The lockfile-based deploy only needs the server's dependencies, which are
    # all that pnpmDeps holds. --legacy (upstream's image) resolves desktop's too.
    pnpm --dir app config set --location=project injectWorkspacePackages true
    pnpm --dir app --filter server --prod --offline deploy "$lib"
    # deploy copies the dev dependencies into the virtual store too, and
    # better-auth's optional peers vitest, react and react-dom (filled from the
    # workspace) link half of them: only its React client and test utils use
    # those, not the entry points the server imports. pnpm can't prune offline
    # here, so drop those links and keep what's reachable from the top level.
    store=$lib/node_modules/.pnpm
    rm -f "$store"/better-auth@*/node_modules/{vitest,react,react-dom}
    declare -A keep=()
    queue=()
    for link in "$lib"/node_modules/* "$lib"/node_modules/@*/*; do
      [[ -L $link ]] && queue+=("$(realpath "$link")")
    done
    while ((''${#queue[@]})); do
      target=''${queue[-1]}
      unset 'queue[-1]'
      [[ $target == "$store"/* ]] || continue
      id=''${target#"$store/"}
      id=''${id%%/*}
      [[ -n ''${keep[$id]:-} ]] && continue
      keep[$id]=1
      for link in "$store/$id"/node_modules/* "$store/$id"/node_modules/@*/*; do
        [[ -L $link ]] && queue+=("$(realpath "$link")")
      done
    done
    for dir in "$store"/*/; do
      id=$(basename "$dir")
      [[ $id == node_modules || -n ''${keep[$id]:-} ]] || rm -r "$dir"
    done
    find "$store/node_modules" -xtype l -delete
    # Upstream's tests and dev tooling; the lockfile lists what's gone now.
    rm -r "$lib"/{tests,Dockerfile,docker-compose.yml,vitest.config.ts,turbo.json,pnpm-lock.yaml}
    # Like upstream's image: GET /health reports the release, not the server
    # package's own version, which never moves.
    ${lib.getExe nodejs} -e '
      const fs = require("fs");
      const file = process.argv[1];
      const pkg = JSON.parse(fs.readFileSync(file, "utf8"));
      pkg.version = process.argv[2];
      fs.writeFileSync(file, JSON.stringify(pkg, null, 2) + "\n");
    ' "$lib/package.json" ${finalAttrs.version}

    # dotenv reads .env from the working directory: run where there is none.
    makeWrapper ${lib.getExe nodejs} $out/bin/baalda-server \
      --add-flags "$lib/dist/index.js" \
      --chdir "$lib" \
      --set-default NODE_ENV production
    makeWrapper ${lib.getExe nodejs} $out/bin/baalda-server-migrate \
      --add-flags "$lib/dist/db/migrate.js" \
      --chdir "$lib" \
      --set-default NODE_ENV production

    runHook postInstall
  '';

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Sync server of Baalda, a team second brain on plain Markdown files";
    homepage = "https://baalda.com";
    changelog = "https://github.com/naveedharri/baalda/releases/tag/v${finalAttrs.version}";
    # Upstream's ee/ directory (commercial) isn't part of the server.
    license = lib.licenses.asl20;
    mainProgram = "baalda-server";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = with lib.sourceTypes; [
      fromSource
      # @node-rs/argon2's prebuilt N-API module
      binaryNativeCode
    ];
  };
})
