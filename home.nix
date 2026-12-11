{ config, lib, pkgs, user, ... }:

let
  dotfiles = "${config.home.homeDirectory}/.dotfiles";

  # npm's global prefix. The Nix node's own prefix is a read-only store path, so
  # `npm install -g` needs somewhere writable. Putting it here - and NOT in
  # /opt/homebrew, which is where a Homebrew node would put it - is what keeps
  # these CLIs out of reach of `homebrew.onActivation.cleanup = "zap"`.
  npmPrefix = "${config.home.homeDirectory}/.npm-global";

  # Agent CLIs published on npm but absent from nixpkgs. Pinned on purpose:
  # unpinned, a routine `./rebuild.sh` could silently change tool versions.
  # Bump a version here, then run ./rebuild.sh.
  npmGlobals = {
    "gh-axi" = "0.1.53";
    "chrome-devtools-axi" = "0.1.46";
    "lavish-axi" = "0.1.100";
    "tasks-axi" = "0.2.6";
    "quota-axi" = "0.1.70";
    "gnhf" = "0.1.53";
    "backpass" = "0.1.46";
    "acpx" = "0.23.0";
  };
  npmSpecs = lib.concatStringsSep " " (
    lib.mapAttrsToList (name: version: "${name}@${version}") npmGlobals
  );

  # Folders whose commits are signed. Everywhere else - every clone and
  # worktree agents commit in - stays unsigned, so nothing unattended ever
  # waits on a 1Password approval. Add or remove a folder here, then run
  # ./rebuild.sh. Each entry is a git `gitdir:` pattern and needs its trailing
  # slash: git compares it with the repo's .git directory, so an entry without
  # one matches no normal repo and signs nothing. Git also matches the
  # symlink-resolved path, so a repo reached through ~/.dotfiles still counts
  # as ~/dotfiles.
  signedRepoDirs = [ "~/dotfiles/" ];
in

{
  home.username = user;
  home.homeDirectory = "/Users/${user}";
  home.stateVersion = "24.11";
  home.packages = with pkgs; [
    # cli i use constantly
    ripgrep   # fast search
    fd        # fast find
    fzf       # fuzzy finder
    jq        # json on the command line
    lazygit
    neovim
    # installs the App Store apps in lib/mas-apps.sh, after the switch
    mas
    # Node itself, so it is declared and pinned by flake.lock rather than left
    # to Homebrew, where `cleanup = "zap"` would delete it on the next switch.
    nodejs_26
    # Python the same way: pinned by flake.lock, ahead of /usr/local/bin and
    # Apple's /usr/bin on PATH. Homebrew comes first there, but nothing declared
    # in configuration-darwin.nix brings a Homebrew python3, so this one wins.
    # No packages bundled - use `python3 -m venv`.
    python3
    # a Nerd Font for apps that use an installed font; Ghostty bundles its own
    nerd-fonts.hack
  ];
  fonts.fontconfig.enable = true;
  home.sessionVariables.EDITOR = "nvim";

  # Node resolves TLS roots through OpenSSL's default store. The Nix node finds
  # /etc/ssl/certs/ca-certificates.crt on its own, but a Homebrew-linked node
  # looks in /opt/homebrew/etc/openssl@3, which is empty on this machine - so
  # every HTTPS request from such a node dies with UNABLE_TO_GET_ISSUER_CERT_LOCALLY,
  # npm installs included. Pointing every Node at the bundle nix-darwin already
  # manages (security.pki.installCACerts) removes that whole failure mode.
  home.sessionVariables.NODE_EXTRA_CA_CERTS = "/etc/ssl/certs/ca-certificates.crt";

  home.sessionVariables.NPM_CONFIG_PREFIX = npmPrefix;
  home.sessionPath = [
    "${npmPrefix}/bin"
    # `no-mistakes` ships its own binary here; see README for the one-time install.
    "${config.home.homeDirectory}/.no-mistakes/bin"
  ];

  # The npm CLIs above are not in nixpkgs, so Home Manager installs them into the
  # writable prefix instead. The logic lives in lib/npm-globals.sh - a real script,
  # so tests/npm-globals.test.sh can execute it - and the pinned versions are passed
  # in, so npmGlobals above stays the single source of truth. Version-guarded, so a
  # rebuild with nothing to change touches the network zero times, and a failed
  # install warns instead of aborting the switch.
  home.activation.agentNpmCLIs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    # DRY_RUN reaches activation from the caller's environment, already exported,
    # so this is a no-op today. It is here so that a Home Manager which set it as
    # a plain shell variable could not silently turn a dry run into real installs
    # in the child. Exporting only when it is set keeps the script's
    # `set, even if empty` test meaning exactly what it did inline.
    if [ -n "''${DRY_RUN+x}" ]; then export DRY_RUN; fi

    ${pkgs.bash}/bin/bash ${./lib/npm-globals.sh} \
      "${pkgs.nodejs_26}/bin" "${npmPrefix}" ${npmSpecs}
  '';

  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;      # ghost text from history
    syntaxHighlighting = {
      enable = true;
      # Arguments and options in cyan and the command word plain, the way fish
      # highlights a command line. zsh-syntax-highlighting styles plain
      # arguments as `default`, existing paths as `path`, and options by their
      # own names.
      styles = {
        default = "fg=cyan";
        path = "fg=cyan,underline";
        single-hyphen-option = "fg=cyan";
        double-hyphen-option = "fg=cyan";
        command = "none";
        builtin = "none";
        alias = "none";
        function = "none";
        precommand = "none";
      };
    };
    initContent = ''
      bindkey '^f' autosuggest-accept
      # Machine-specific overrides (work laptops); untracked, absent is fine.
      [[ -f ~/.zshrc.local ]] && source ~/.zshrc.local
    '';
    shellAliases = {
      ".." = "cd ..";
      "add" = "git add .";
      "push" = "git push";
      "pull" = "git pull";
      "m" = "git switch main";
      "cc" = "claude --dangerously-skip-permissions";
      "co" = "codex --sandbox workspace-write --ask-for-approval on-request";
    };
  };

  # A one-line powerline prompt in the terminal's own colors: the OS logo, a path
  # segment, a git segment with the branch name (the short commit hash on a
  # detached HEAD), an exit-status segment after a failed command, and the date
  # and time on the right. The palette is ANSI color names, never hex, so each
  # terminal (Ghostty, Rex) draws the prompt in whatever theme it has selected.
  # Each segment after the first opens with an arrow drawn in the previous
  # segment's background (`prev_bg`), and the format ends on one more, so the
  # closing arrow always takes the color of whichever segment came last.
  # Nerd Font glyphs (Ghostty has them built in): the solid powerline arrow U+E0B0,
  # the branch U+E0A0, the Apple logo U+F179, the Ubuntu logo U+F31B, the lock
  # U+F023 and the close mark U+F00D.
  programs.starship = {
    enable = true;
    settings = let
      arrow = "";
      # Nix strings have no \u escape; JSON does, and an editor cannot drop it.
      glyph = code: builtins.fromJSON ''"\u${code}"'';
    in {
      add_newline = false;
      format = "$os$directory$git_branch$git_commit$status[${arrow}](fg:prev_bg) ";
      right_format = "$time";
      palette = "terminal";
      palettes.terminal = {
        text = "black";         # color 0, on the path, git and status segments
        os = "bright-black";    # color 8
        logo = "bright-white";  # color 15
        seg = "blue";           # color 4
        git = "bright-green";   # color 10
        err = "red";            # color 1
        clock = "bright-blue";  # color 12
      };
      os = {
        disabled = false;
        # Only these two are set; other systems keep starship's default symbol.
        symbols = {
          Macos = glyph "f179";
          Ubuntu = glyph "f31b";
        };
        style = "fg:logo bg:os";
        format = "[ $symbol ]($style)";
      };
      directory = {
        # ~/Developer/superlogical/rex-docs shows as ~/D/s/rex-docs.
        truncation_length = 1;
        fish_style_pwd_dir_length = 1;
        # Keep the full path inside a repo too, not just the repo name.
        truncate_to_repo = false;
        style = "bold fg:text bg:seg";
        format = "[${arrow}](fg:prev_bg bg:seg)[ $path ]($style)[$read_only]($read_only_style)";
        read_only = " ";
        read_only_style = "fg:text bg:seg";
      };
      # Exactly one of the next two shows: the branch name, or the commit hash
      # on a detached HEAD, where there is no branch.
      git_branch = {
        only_attached = true;
        symbol = glyph "e0a0";
        style = "fg:text bg:git";
        format = "([${arrow}](fg:prev_bg bg:git)[ $symbol $branch ]($style))";
      };
      git_commit = {
        only_detached = true;
        tag_disabled = true;
        commit_hash_length = 7;
        style = "fg:text bg:git";
        format = "([${arrow}](fg:prev_bg bg:git)[ ➦ $hash ]($style))";
      };
      status = {
        disabled = false;
        symbol = "";
        style = "bold fg:text bg:err";
        format = "[${arrow}](fg:prev_bg bg:err)[ $symbol $status ]($style)";
      };
      time = {
        disabled = false;
        time_format = "%a %b %d %H:%M:%S %Y";
        style = "fg:clock";
        format = "[$time]($style)";
      };
    };
  };

  programs.git = {
    enable = true;
    # No name or email here on purpose: an identity in this tracked file would
    # follow every clone and fork of this repo. It lives in the untracked
    # ~/.gitconfig.local instead, which bootstrap.sh prompts for and this
    # include pulls in - the same file a work machine uses for its overrides.
    # The signing includes come first and ~/.gitconfig.local last, so a
    # machine-local setting there still has the final word.
    includes = map (dir: {
      condition = "gitdir:${dir}";
      contentSuffix = "signed.gitconfig";
      contents = {
        commit.gpgSign = true;
        tag.gpgSign = true;
      };
    }) signedRepoDirs ++ [ { path = "~/.gitconfig.local"; } ];
    # Global ignores, written to ~/.config/git/ignore. Claude Code's per-project
    # local settings are machine-specific and belong in no repository.
    ignores = [ "**/.claude/settings.local.json" ];
    # SSH commit signing through 1Password, with this Mac's own device key -
    # the same path on every Mac, like home/.ssh/config. Off by default:
    # only the folders in signedRepoDirs above turn it on.
    signing = {
      format = "ssh";
      signer = "/Applications/1Password.app/Contents/MacOS/op-ssh-sign";
      key = "~/.ssh/device_ed25519.pub";
      signByDefault = false;
    };
    # gh's git credential helper, declared here because ~/.config/git/config
    # is a read-only store link that `gh auth login` cannot write on a fresh
    # Mac. gh recognizes a `!.../gh auth git-credential` helper as its own and
    # leaves it alone. The empty first entry clears any helper set earlier.
    settings.credential = lib.genAttrs [ "https://github.com" "https://gist.github.com" ] (_: {
      helper = [ "" "!/opt/homebrew/bin/gh auth git-credential" ];
    });
  };

  # Edit-in-place: the real file stays in my repo, ~/.config just points at it.
  home.file.".config/nvim".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.config/nvim";
  home.file.".config/herdr".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.config/herdr";
  home.file.".config/ghostty".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.config/ghostty";
  home.file.".claude/settings.json".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.claude/settings.json";
  # Only the client config is linked; keys, known_hosts and the private hosts in the
  # untracked ~/.ssh/config.local stay local, never created or touched by activation.
  # Hosts use Tailscale MagicDNS names, so no tailnet address lands in this public repo.
  home.file.".ssh/config".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.ssh/config";

  # gnhf ships its agent skill inside the npm package. Link Claude Code's skill
  # straight to the copy agentNpmCLIs installs, so bumping the gnhf pin in
  # npmGlobals updates the skill with it - no second copy to drift. Only this one
  # skill directory is linked; everything else in ~/.claude/skills stays local.
  # The link dangles until the first install lands, which the same switch does.
  home.file.".claude/skills/gnhf".source =
    config.lib.file.mkOutOfStoreSymlink "${npmPrefix}/lib/node_modules/gnhf/skills/gnhf";

  home.file.".claude/CLAUDE.md".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/AGENTS.md";
  home.file.".codex/AGENTS.md".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/AGENTS.md";
  home.file.".config/opencode/AGENTS.md".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/AGENTS.md";

  # The axi SessionStart hooks for Codex and opencode, committed for the same
  # reason as the ones in home/.claude/settings.json: each tool generates them
  # with `<tool> setup hooks`, and a fresh machine should get them without
  # running anything. The Codex file also carries the hook the Rex app writes,
  # as home/.claude/settings.json does. Only the hook files are linked, one by
  # one, so anything else written into ~/.codex or ~/.config/opencode/plugins
  # stays local.
  # ~/.codex/config.toml is one of those: Codex writes project trust entries with
  # absolute paths into it.
  home.file.".codex/hooks.json".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.codex/hooks.json";
  home.file.".config/opencode/plugins/axi-gh-axi.js".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.config/opencode/plugins/axi-gh-axi.js";
  home.file.".config/opencode/plugins/axi-chrome-devtools-axi.js".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.config/opencode/plugins/axi-chrome-devtools-axi.js";
  home.file.".config/opencode/plugins/axi-lavish-axi.js".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.config/opencode/plugins/axi-lavish-axi.js";
}
