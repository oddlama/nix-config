{
  config,
  lib,
  pkgs,
  ...
}:
let
  withSkagent = config.services.skagent.enable;
  # The work identity is in userSecrets, its key too
  inherit (config.userSecrets.git) work;
  keys = import ./keys.nix // {
    work = work.key;
  };

  # ssh for git that offers only these keys (from the agent: -i takes the public
  # key). GitHub logs in to the account of the first key it knows, and skagent
  # holds the work key too.
  sshWith =
    names:
    lib.concatStringsSep " " (
      [ "ssh -o IdentitiesOnly=yes" ]
      ++ map (name: "-i ${pkgs.writeText "${name}.pub" "${keys.${name}}\n"}") names
    );
  # Sign with the first of these keys whose YubiKey is plugged in. skagent reads
  # all values of skagent.signingKey, and an empty one drops those before it, so
  # that an include's keys replace the ones it overrides. Where skagent doesn't
  # run, the first is fixed, and the agent forwarded from where it runs signs (ssh -A).
  signWith =
    names:
    if withSkagent then
      { skagent.signingKey = [ "" ] ++ map (name: "key::${keys.${name}}") names; }
    else
      { user.signingKey = "key::${keys.${lib.head names}}"; };
in
{
  home.packages = with pkgs; [
    git-filter-repo
    git-fuzzy
  ];

  programs.gitui.enable = true;
  programs.difftastic = {
    enable = true;
    options.background = "dark";
    git.enable = true;
  };
  programs.git = {
    enable = true;
    lfs.enable = lib.mkDefault false;
    # SSH signatures from skagent. Without user.signingKey, git asks
    # `skagent git-signing-key` for the first key of skagent.signingKey whose
    # YubiKey is plugged in (or waits for one).
    signing = {
      format = "ssh";
      allowedSigners = ''
        oddlama@oddlama.org namespaces="git" ${keys.personal}
        oddlama@oddlama.org namespaces="git" ${keys.personalBackup}
        ${work.email} namespaces="git" ${keys.work}
      '';
    };
    # Personal by default: GitHub account, commits and signatures. Repositories
    # in the work directory (userSecrets, git.work.dir; clones into it too) are work.
    settings = lib.mkMerge [
      (signWith [
        "personal"
        "personalBackup"
      ])
      {
        user = {
          name = "oddlama";
          email = "oddlama@oddlama.org";
        };
        core.sshCommand = sshWith [
          "personal"
          "personalBackup"
        ];
        gpg.ssh.defaultKeyCommand = lib.mkIf withSkagent "${lib.getExe config.services.skagent.package} git-signing-key";
        core.pager = "${pkgs.delta}/bin/delta";
        delta = {
          hyperlinks = true;
          keep-plus-minus-markers = true;
          line-numbers = true;
          navigate = true;
          side-by-side = true;
          syntax-theme = "TwoDark";
          tabs = 4;
        };
        fuzzy = {
          bat-theme = "TwoDark";
          # TODO fuzzy is bad, it hardcodes diff | pager exec style.
          # This needs to be patched so we can use difft. alternative:
          # don't use a pager in fuzzy and somehow make difft width available to the main git diff command
          #preferred-pager = let
          #  wrapper = pkgs.writeShellScript "difft-for-fuzzy" ''
          #    ${pkgs.difftastic}/bin/difft --color=always --width "$1"
          #  '');
          #in "${wrapper} __WIDTH__";
          status-directory-preview-command = "ls -lahF --group-directories-first --show-control-chars --quoting-style=escape --color=always";
        };
        difftool.prompt = true;
        init.defaultBranch = "main";
        merge.conflictstyle = "diff3";
        mergetool.prompt = true;
        commit.gpgsign = true;
        pull.rebase = true;
        rebase.autostash = true;
        push.autoSetupRemote = true;
        alias = {
          unstash = "stash pop";
          s = "status";
          tags = "tag -l";
          t = "tag -s -m ''";
          fixup = ''!f() { TARGET=$(git rev-parse "$1"); git commit --fixup=$TARGET ''${@:2} && EDITOR=true git rebase -i --gpg-sign --autostash --autosquash $TARGET^; }; f'';
          # An alias that uses the previous commit message by default.
          # Useful when signing fails (wrong PIN, no touch) and git aborts.
          commit-reuse-message = ''!git commit --edit --file "$(git rev-parse --git-dir)"/COMMIT_EDITMSG'';
        };
      }
    ];
    includes = [
      {
        condition = "gitdir:${work.dir}";
        contents = lib.recursiveUpdate (signWith [ "work" ]) {
          user = {
            inherit (work) name email;
          };
          core.sshCommand = sshWith [ "work" ];
        };
      }
    ];
  };

  home.shellAliases = {
    g = "gitui";
    ga = "git add";
    gc = "git commit -v -S";
    gca = "git commit -v -S --amend";
    gcl = "git clone";
    gcr = "git commit-reuse-message -v -S";
    gf = lib.getExe (
      pkgs.writeShellApplication {
        name = "git-fixup-fzf";
        runtimeInputs = [
          pkgs.fzf
          pkgs.gnugrep
        ];
        text = ''
          if ! commit=$(set +o pipefail; git log --graph --color=always --format="%C(auto)%h%d %s %C(reset)%C(bold)%cr" "$@" \
            | fzf --ansi --multi --no-sort --reverse --print-query --expect=ctrl-d --toggle-sort=\`); then
            echo aborted
            exit 0
          fi

          sha=$(grep -o '^[^a-z0-9]*[a-z0-9]\{7\}[a-z0-9]*' <<< "$commit" | grep -o '[a-z0-9]\{7\}[a-z0-9]*')
          if [[ -z "$sha" ]]; then
            echo "Found no checksum for selected commit. Aborting."
            exit 1
          fi

          git fixup "$sha" "$@"
        '';
      }
    );
    gp = "git push";
    gpf = "git push --force";
    gs = "git s";
  };
}
