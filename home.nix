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

  # The starship prompt comes in two color themes that share one layout, and
  # `prompt-theme <name>` (lib/prompt-theme.zsh) flips between them in a running
  # shell with no rebuild. Each entry below becomes ~/.config/starship/<name>.toml:
  # the layout plus a starship palette of that name, so the themes differ only in
  # these colors and the layout cannot drift between them. Adding an entry here
  # is all a new theme needs; prompt-theme finds it by its file.
  promptThemes = {
    cyan = {
      os_bg = "#8be9fd";       os_fg = "#1e2130";
      version_bg = "#a7f3ff";  version_fg = "#1e2130";
      directory_bg = "#2b3040"; directory_fg = "#e8e8f0";
      git_bg = "#50fa7b";      git_fg = "#1e2130";
      date_fg = "#b4a6f6";
    };
    rose-pine-moon = {
      os_bg = "#9ccfd8";       os_fg = "#232136";
      version_bg = "#c5e4ea";  version_fg = "#232136";
      directory_bg = "#393552"; directory_fg = "#e0def4";
      git_bg = "#c4a7e7";      git_fg = "#232136";
      date_fg = "#c4a7e7";
    };
  };
  # What a shell uses until `prompt-theme` has recorded a choice.
  defaultPromptTheme = "rose-pine-moon";
  promptThemeDir = "${config.xdg.configHome}/starship";

  # One line of powerline blocks - Apple logo, language versions, directory,
  # git - with the clock on the right. Colors are palette names, never values.
  #
  # Starship cannot say "if this block is empty, use that separator instead", so
  # the separators are placed to keep the common cases exact:
  # - The directory block never closes itself. Inside a repo the git branch
  #   module opens with the arrow from the directory into git, and the git
  #   group, conditional, ends on git's own arrow. Outside a repo the
  #   `outside_repo` custom module draws the directory's closing arrow instead;
  #   starship has no built-in "not in a repo" condition, so it asks git.
  # - The language group is conditional too. With no language detected the OS
  #   arrow runs straight into the directory; with one, the group ends on a thin
  #   OS-colored chevron before that same arrow - close enough in both themes,
  #   where the two blocks are neighbouring shades.
  # Nerd Font glyphs (Hack Nerd Font, above): the solid powerline arrow U+E0B0
  # and the Apple logo U+F179.
  arrow = "";
  apple = "";
  starshipLayout = {
    add_newline = false;
    format = lib.concatStrings [
      "$os"
      "([${arrow}](fg:os_bg bg:version_bg)$nodejs$python$rust$golang[${arrow}](fg:version_bg bg:os_bg))"
      "[${arrow}](fg:os_bg bg:directory_bg)"
      "$directory"
      "($git_branch$git_status[${arrow}](fg:git_bg))"
      "\${custom.outside_repo}"
      " "
    ];
    right_format = "$time";
    os = {
      disabled = false;
      format = "[ $symbol ](bg:os_bg fg:os_fg)";
      symbols.Macos = apple;
    };
    nodejs.format = "[ $symbol($version) ](bg:version_bg fg:version_fg)";
    python.format = "[ $symbol($version) ](bg:version_bg fg:version_fg)";
    rust.format = "[ $symbol($version) ](bg:version_bg fg:version_fg)";
    golang.format = "[ $symbol($version) ](bg:version_bg fg:version_fg)";
    directory = {
      truncation_length = 3;
      # Show ~/.dotfiles, not just the repo name, inside a repo too.
      truncate_to_repo = false;
      style = "bg:directory_bg fg:directory_fg";
      format = "[ $path$read_only ]($style)";
    };
    git_branch.format = "[${arrow}](fg:directory_bg bg:git_bg)[ ± $branch ](bg:git_bg fg:git_fg)";
    git_status.format = "([$all_status$ahead_behind ](bg:git_bg fg:git_fg))";
    time = {
      disabled = false;
      time_format = "%a %b %e %H:%M:%S %Y";
      format = "[$time](fg:date_fg)";
    };
    custom.outside_repo = {
      when = "! git rev-parse --git-dir >/dev/null 2>&1";
      shell = [ "sh" ];
      format = "[${arrow}](fg:directory_bg)";
    };
  };
  starshipToml = pkgs.formats.toml { };
in

{
  home.username = user;
  home.homeDirectory = "/Users/${user}";
  home.stateVersion = "24.11";
  home.packages = with pkgs; [
    # cli i use constantly
    ripgrep   # fast search
    fd        # fast find; also the file source for fzf below
    jq        # json on the command line
    lazygit
    neovim
    # Node itself, so it is declared and pinned by flake.lock rather than left
    # to Homebrew, where `cleanup = "zap"` would delete it on the next switch.
    nodejs_26
    # Python the same way: pinned by flake.lock, ahead of /usr/local/bin and
    # Apple's /usr/bin on PATH. No packages bundled - use `python3 -m venv`.
    python3
    # the font everything renders in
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
    syntaxHighlighting.enable = true;  # commands turn green when valid
    initContent = ''
      bindkey '^f' autosuggest-accept
      # fzf's `**<Tab>` completion lists paths through these two hooks; fd
      # makes it match Ctrl-T and Alt-C: hidden files in, .gitignore respected.
      _fzf_compgen_path() { fd --hidden --exclude .git . "$1"; }
      _fzf_compgen_dir() { fd --type=d --hidden --exclude .git . "$1"; }
      # prompt-theme: switch the starship theme; see promptThemes in home.nix.
      source ${./lib/prompt-theme.zsh} ${lib.escapeShellArg promptThemeDir} ${defaultPromptTheme}
      # look: pair a Ghostty theme with a prompt theme by name; needs prompt-theme.
      source ${./lib/look.zsh}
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
      "co" = "codex --full-auto";
    };
  };

  # fzf's zsh widgets: Ctrl-T inserts a file path, Alt-C cds into a directory,
  # Ctrl-R searches history. fd feeds the lists, so hidden files show up and
  # .gitignore is respected. No colors set, so fzf follows the terminal palette.
  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
    defaultCommand = "fd --hidden --strip-cwd-prefix --exclude .git";
    fileWidgetCommand = "fd --hidden --strip-cwd-prefix --exclude .git";
    fileWidgetOptions = [
      "--preview 'if [ -d {} ]; then eza --tree --color=always {} | head -200; else bat -n --color=always --line-range :500 {}; fi'"
    ];
    changeDirWidgetCommand = "fd --type=d --hidden --strip-cwd-prefix --exclude .git";
    changeDirWidgetOptions = [ "--preview 'eza --tree --color=always {} | head -200'" ];
  };

  # cat with syntax highlighting; also renders the Ctrl-T preview. The ansi
  # theme draws with the terminal's own 16 colors.
  programs.bat = {
    enable = true;
    config.theme = "ansi";
  };

  # ls with icons and git status. The zsh integration aliases ls, ll, la, lt
  # and lla to eza; `command ls` still reaches the system ls.
  programs.eza = {
    enable = true;
    enableZshIntegration = true;
    icons = "auto";
    git = true;
  };

  # `z <part of a path>` jumps to a directory you have visited before, ranked
  # by how often and how recently. Plain `cd` is left alone on purpose.
  programs.zoxide = {
    enable = true;
    enableZshIntegration = true;
  };

  # delta as git's pager: syntax highlighting and word-level diffs for diff,
  # show, log -p, blame and add -p. n and N jump between files.
  programs.delta = {
    enable = true;
    enableGitIntegration = true;
    options = {
      navigate = true;
      line-numbers = true;
    };
  };

  # Shell init only. The prompt itself lives in the theme files below, and no
  # ~/.config/starship.toml is generated. configPath points STARSHIP_CONFIG at
  # the default theme for any shell that does not run prompt-theme; zsh then
  # replaces it with the remembered choice.
  programs.starship = {
    enable = true;
    configPath = "${promptThemeDir}/${defaultPromptTheme}.toml";
  };
  xdg.configFile = lib.mapAttrs' (name: palette:
    lib.nameValuePair "starship/${name}.toml" {
      source = starshipToml.generate "starship-${name}.toml" (starshipLayout // {
        palette = name;
        palettes.${name} = palette;
      });
    }) promptThemes;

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
  # running anything. Only the hook files are linked, one by one, so anything
  # else written into ~/.codex or ~/.config/opencode/plugins stays local.
  # ~/.codex/config.toml, where Codex's `[features] hooks = true` lives, is one
  # of those: Codex writes project trust entries with absolute paths into it.
  home.file.".codex/hooks.json".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.codex/hooks.json";
  home.file.".config/opencode/plugins/axi-gh-axi.js".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.config/opencode/plugins/axi-gh-axi.js";
  home.file.".config/opencode/plugins/axi-chrome-devtools-axi.js".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.config/opencode/plugins/axi-chrome-devtools-axi.js";
  home.file.".config/opencode/plugins/axi-lavish-axi.js".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/home/.config/opencode/plugins/axi-lavish-axi.js";
}
