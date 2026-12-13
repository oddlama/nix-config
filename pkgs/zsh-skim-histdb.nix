{
  lib,
  fetchFromGitHub,
  rustPlatform,
  sqlite,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "zsh-histdb-skim";
  # Upstream's Cargo.toml still says 0.9.6 at this tag
  version = "0.9.7";

  src = fetchFromGitHub {
    owner = "m42e";
    repo = "zsh-histdb-skim";
    tag = "v${finalAttrs.version}";
    hash = "sha256-+wxL95YLlGWLmLFmWETwziRYCtGhtfBXKQQIJQ/oxUk=";
  };

  cargoHash = "sha256-ljB00oZtXA18ukey1nRocmchI72N/DPQrQCEr1Ks13A=";

  buildInputs = [ sqlite ];

  # The vendored plugin calls the binary from PATH; the other one downloads it.
  postPatch = ''
    substituteInPlace zsh-histdb-skim-vendored.zsh \
      --replace-fail zsh-histdb-skim "$out/bin/zsh-histdb-skim"
  '';

  postInstall = ''
    install -Dm644 zsh-histdb-skim-vendored.zsh \
      $out/share/zsh-histdb-skim/zsh-histdb-skim.plugin.zsh
  '';

  meta = {
    description = "Skim-based history search for zsh-histdb";
    homepage = "https://github.com/m42e/zsh-histdb-skim";
    license = lib.licenses.mit;
    mainProgram = "zsh-histdb-skim";
  };
})
