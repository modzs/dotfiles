# dotfiles

My personal development environment setup for macOS, managed with Nix via nix-darwin.
One repo, one command, and a fresh Mac ends up configured the same way every time.

This README covers the architecture and the reasoning behind it. For step-by-step commands -
setup, updating a machine, customising, troubleshooting - see [HOW-TO.md](HOW-TO.md).

## Contributing / Using This Repo

These are my personal dotfiles, shared publicly so people can read them, learn from them, and fork them freely.
Feature requests and pull requests are not accepted here, and PRs are auto-closed.
If you find a bug, please open a GitHub Issue using the bug report template.

## What you get

Running the switch builds:

- Nix user packages (ripgrep, fd, fzf, jq, lazygit, Neovim, Node, Python, Hack Nerd Font)
- Agent CLIs from npm (`gh-axi`, `chrome-devtools-axi`, `lavish-axi`, `tasks-axi`, `quota-axi`, `gnhf`, `backpass`, `acpx`), pinned and installed into `~/.npm-global`
- Shell (zsh, aliases, starship prompt)
- Editor (Neovim config with the rose-pine moon theme)
- Terminal (WezTerm config with the rose-pine moon theme and dimmed unfocused windows, and a Ghostty config in the same theme and font)
- Agent configs (Claude, Codex, opencode all share one AGENTS.md, and each gets the axi `SessionStart` hooks)
- SSH client config (the 1Password SSH agent, the Tailscale SSH hosts by MagicDNS name, and a per-machine key for GitHub and the seedbox; agent forwarding is off)
- Git commit signing through 1Password with the per-machine key, only in the repos you list
- Optional Pi theme and local extensions, generic UI settings and model overrides
- macOS system settings (dark mode, key repeat, dock, Finder, trackpad, and no automatic macOS upgrades)
- The application firewall, on in stealth mode, with signed software allowed to accept connections
- Homebrew apps (casks and CLI tools) and Mac App Store apps (`masApps`), including:
  - Halloy, an open-source GUI IRC client (cask `halloy`)
  - WeeChat, a terminal IRC client (formula `weechat`)
  - AeroSpace, a tiling window manager (cask `nikitabobko/tap/aerospace`, from the `nikitabobko/tap` tap); its `~/.aerospace.toml` is not managed here yet
  - Karabiner-Elements, a keyboard remapper (cask `karabiner-elements`); its config is not managed here yet
  - Both need Accessibility permission granted by hand in System Settings on first launch (Karabiner-Elements also asks for Input Monitoring and its driver extension)
- The Dock app list (`dock.persistent-apps` in `configuration-darwin.nix`): the switch replaces the whole Dock with it, so a hand-made Dock change is reset on the next rebuild - add or remove apps in that list instead. On the first rebuild that installs a new Dock app (and on a fresh bootstrap), its Dock tile may show a question mark until the next `./rebuild.sh`

## Prerequisites

- macOS. This repo is macOS-only; it has no Linux or WSL configuration.
- Apple Silicon Mac, by default.
- Intel Mac: change one line in `configuration-darwin.nix`, set `nixpkgs.hostPlatform = "x86_64-darwin";`
- Network access on the first switch, and on any switch that changes a pinned npm CLI version. See "Agent toolchain" below.
- `no-mistakes` is the one tool this repo does not install for you. It is a one-time manual step, documented under "Agent toolchain".

## Fresh-machine setup

On a brand new machine you clone this repo and run `./bootstrap.sh`. Review "Make it yours"
below before you run it: `bootstrap.sh` applies the config to your machine, and the Homebrew
cleanup warning there means the first switch removes any Homebrew package this repo does not list.

`bootstrap.sh` is the one-time setup. It installs Determinate Nix, symlinks this repo to
`~/.dotfiles`, checks the `user` line in `flake.nix` against your actual username, prompts for
the machine name to write to `hostName` and for a git name and email - which go to
`~/.gitconfig.local`, outside this repo - and then runs the first `darwin-rebuild switch`.
[Step 1: Clone the Repository](HOW-TO.md#step-1-clone-the-repository) through
[Step 3: Run Bootstrap Script](HOW-TO.md#step-3-run-bootstrap-script) have the commands and what
each step does.

Before any of that it checks `~/.dotfiles`. If something is already there that
isn't a symlink and isn't this repo, it stops immediately rather than after
installing Nix and taking your password. Cloning the repo to `~/.dotfiles`
itself is fine - the symlink step then has nothing to do.

After that, the config is applied and you're on the normal workflow below.

### SSH keys and commit signing

Each Mac has its own 1Password SSH key, titled after the machine, rather than one key shared by
every machine; losing or retiring a Mac then means revoking one key. `home/.ssh/config` names
that key by a path that is the same on every Mac, `~/.ssh/device_ed25519.pub`, so the tracked
file never changes per machine. It deliberately does not set `IdentitiesOnly` for those hosts:
a Mac that has no `device_ed25519.pub` yet falls back to whatever keys the 1Password agent
offers instead of failing. The home servers pin no key at all because Tailscale SSH
authenticates them, and `ForwardAgent no` keeps the agent from ever being exposed to a remote host.

Git's SSH signing is wired to 1Password in `home.nix`, with the same `~/.ssh/device_ed25519.pub`
as the signing key, but it is off by default. Only the folders listed in `signedRepoDirs` in
`home.nix` turn it on - `~/dotfiles/`, to begin with - because agents commit unattended in clones
and worktrees elsewhere, and a signed commit there would wait on a 1Password approval nobody is
around to give. [Step 6: Set Up This Mac's SSH Key](HOW-TO.md#step-6-set-up-this-macs-ssh-key)
has the steps for a new Mac, and
[Choosing Which Repos Are Signed](HOW-TO.md#choosing-which-repos-are-signed) how to change the
list.

`home.nix` also declares gh's git credential helper for `github.com` and `gist.github.com`.
`gh auth login` would normally write it into the global git config, but here that file is a
read-only link into the Nix store, so without the declaration HTTPS pushes on a fresh Mac would
have no credentials.

### Validate without applying

Once Nix is installed, you can check that the config builds without applying it. It is worth doing
after edits, because a switch that fails halfway is more work to reason about than a build that
never ran. [Checking What Will Change](HOW-TO.md#checking-what-will-change) and
[Want to Check What Will Be Installed First?](HOW-TO.md#want-to-check-what-will-be-installed-first)
have the two commands.

## Daily use

Edit the config files in place, then run `./rebuild.sh` to apply.
That's it.
No separate build-and-copy step, and nothing to rebuild at all for the files under `home/`, which
are symlinked - see "How the symlinks work" below.
[Applying Changes](HOW-TO.md#applying-changes) has the command and what it does.

To bring a machine up to date with changes that landed elsewhere, pull first.
[Updating to the Latest Config](HOW-TO.md#updating-to-the-latest-config) has the commands, what to
do when the pull refuses, which changes need the rebuild at all, and how to check that it applied.

## Make it yours

This repo is mine. If you clone it, review these before you run `bootstrap.sh`:

- **Username**: `bootstrap.sh` detects your username and offers to set it, OR manually change the `user = "jwiv"` line in `flake.nix`.
  Everything else (`configuration-darwin.nix`, `home.nix`, home directory paths) is threaded from that one variable.

- **Machine name**: `bootstrap.sh` prompts for it, OR manually change the `hostName = "mbp";` line in `flake.nix`.
  nix-darwin applies it to `HostName`, `LocalHostName`, and `ComputerName` on every switch.
  The flake output name (`mac`) is a stable config identifier and doesn't follow the machine name.

- **Git identity**: `bootstrap.sh` prompts for a git name and email and writes them to `~/.gitconfig.local`.
  Nothing in this repo sets an identity.

- **Commit signing**: `signedRepoDirs` in `home.nix` lists the folders whose commits are signed with
  1Password. Set it to your own folders, or to `[ ]` if you do not sign commits.

- **SSH hosts**: `home/.ssh/config` names my servers (`winserv` and `win-core-infra`, user `john`), my seedbox (`ajax.bysh.me`, user `modzs`) and
  `github.com`, plus `winserv-fm` (user `fm` on `winserv`, for a remote agent supervisor).
  Replace the hosts with your own; the `Host *` block works for any 1Password user.

- **Homebrew packages and system settings:** edit `configuration-darwin.nix`:
  - the `taps`, `brews` and `casks` arrays, and `masApps` for App Store apps (sign in to the App Store before the first switch)
  - `system.defaults` for macOS settings (dark mode, key repeat, etc.)
  - If you have existing Homebrew packages not in the list, they will be removed on first switch (see Homebrew cleanup warning below)

- **CPU architecture:** If you're on Intel Mac, change one line in `configuration-darwin.nix`:
  `nixpkgs.hostPlatform = "x86_64-darwin";`

**Homebrew cleanup warning:** `configuration-darwin.nix` sets `homebrew.onActivation.cleanup = "zap"`.
This means every switch removes any Homebrew package, cask or tap not listed in the `brews`, `casks` and `taps` arrays.
Read through these arrays before running `bootstrap.sh` for the first time, and add anything you want to keep.
It also sets `onActivation.autoUpdate` and `onActivation.upgrade`, so every `./rebuild.sh` updates Homebrew and upgrades the Homebrew packages already installed (for example `treehouse`, `herdr`, `gh`) to their latest versions, rather than leaving them at the version first installed.

**Heads-up:**

- `home/AGENTS.md` is my personal agent policy, and `home.nix` installs it for Claude, Codex, and opencode.
  If you clone this repo, you'd silently inherit my agent instructions - edit or delete `home/AGENTS.md` if you don't want that.
- The `cc` and `co` shell aliases in `home.nix` are high-agency shortcuts: `claude --dangerously-skip-permissions` and `codex --full-auto`.
  They're convenient for me, but know what they do before you use them.
- `home/.claude/settings.json` registers `SessionStart` hooks that run `gh-axi`, `chrome-devtools-axi`, and `lavish-axi` on every Claude Code session.
  Those three tools generate that block themselves via `<tool> setup hooks`; it is committed here so a fresh machine gets it without running anything.
  Delete the `hooks` key if you don't want them.
  The same hooks are committed for Codex (`home/.codex/hooks.json`) and opencode (the three `axi-*.js` files in `home/.config/opencode/plugins/`).
  Each hook file is linked on its own, so any other opencode plugin you install stays local instead of landing in the repo.
  Codex only runs them with `[features] hooks = true` in `~/.codex/config.toml`, which stays untracked because Codex writes machine-specific project entries into it.
- `home/.claude/settings.json` also sets `"model": "opus"`, so every Claude Code session on this machine starts on Opus.
  That is my deliberate default, not the account one - a fork inherits it, and Opus is the more expensive model.
  Change or drop the `model` key if you'd rather use your account default.
- Home Manager prepends `~/.npm-global/bin` and `~/.no-mistakes/bin` to `PATH`, so anything you install there shadows a same-named Homebrew binary.

### Migrating a machine that already had the identity in `home.nix`

`home.nix` used to set `user.name` and `user.email` directly, and the old instructions told you
to edit them there. It no longer sets either: the identity lives in `~/.gitconfig.local`, which
`programs.git.includes` pulls in. A machine set up under the old instructions has the identity
only in the `~/.config/git/config` that Home Manager generates, and no `~/.gitconfig.local` -
so the next `./rebuild.sh` regenerates that file with an include pointing at nothing, and git
falls back to guessing an author from your account and hostname. Write the file once, before
that rebuild: [Setting the Git Identity](HOW-TO.md#setting-the-git-identity) has the commands.

`git config --show-origin --get user.email` afterwards names the file git reads it from.

## Employer-provided machines

**If your machine is managed by MDM or your employer's IT department**, this repo is not appropriate.
This configuration unconditionally renames your machine and removes any Homebrew package not listed here - including security tools your IT department installed.
Use [github.com/modzs/dotfiles-work](https://github.com/modzs/dotfiles-work) instead, which configures only your home directory.

For machines you administer:

Clone the repo and run `bootstrap.sh` as normal. Everything work-specific goes into two untracked
files in your home directory, outside this repo:

- `~/.gitconfig.local` - your work git identity. `programs.git.includes` pulls it in.
- `~/.zshrc.local` - work-specific environment variables and aliases. `programs.zsh.initContent`
  sources it.

Both hooks are already wired into `home.nix`, so creating the files is all you need to do. The
commands are in [Adding Work-Specific Configuration](HOW-TO.md#adding-work-specific-configuration-machines-you-administer).

**Where your git identity lives:** `home.nix` sets no name or email of its own - it only pulls in `~/.gitconfig.local` through `programs.git.includes`, so that file is where your identity belongs, whether `bootstrap.sh` wrote it for you or you wrote a work one there yourself. One caveat on a machine that was used before: another config file can set the same key, and `user.name` and `user.email` are decided one at a time. `git config --show-origin --get user.email` names the file git is actually reading it from. After a switch that succeeded, each script reports the value and the file git names for each key, and each speaks at the moment it is useful; a switch that failed ends on that failure instead, so the last line is never git advice about a rebuild that did not happen. `bootstrap.sh` runs once, so it also speaks when either key resolves from a file other than `~/.gitconfig.local`. `rebuild.sh` runs on every switch, so it stays quiet about that deliberate setup and speaks only when git resolves one of the two keys to nothing - no identity at all, or just the half that is missing. Neither ever edits a file it did not write.

**Why this disrupts nothing.** Both hooks are guarded: the `[[ -f ~/.zshrc.local ]]` test in
`programs.zsh.initContent` checks the file exists before sourcing it, and git ignores a missing
`include.path` target, so a personal machine without either file skips them silently. Your
day-to-day git workflow is unchanged. And because both `.local` files live in your home directory
rather than inside this repo, git never sees them at all - there is nothing to leak into a commit,
and nothing to conflict when you `git pull` shared updates.

## Repo tour

- `HOW-TO.md` - the step-by-step companion to this file: setup, updating a machine, customising, troubleshooting.
- `flake.nix` - the entry point. Declares the single `mac` nix-darwin configuration.
- `configuration-darwin.nix` - system-level config: macOS defaults, Homebrew.
- `home.nix` - user-level config: shell, packages, prompt, symlinks, and the pinned npm agent CLIs.
- `bootstrap.sh` - one-time setup: installs Nix, symlinks the repo, checks username, sets the machine name and git identity, and runs the first build.
- `rebuild.sh` - applies changes after the first switch, with `darwin-rebuild switch`.
- `lib/` - shell helpers shared by the setup scripts and the `home.nix` activation.
- `home/` - the actual config files that get symlinked into place.
- `tests/` - the behaviour tests. Run them with `./tests/run.sh`, or
  `./tests/run.sh --strict` to fail on any check that had to be skipped.
  CI runs the strict form on every pull request, along with `nix flake check`,
  a full build of the system closure, and a shellcheck lint of the shell scripts.

## How the symlinks work

The files under `home/` are the real files - editing them here is editing your live config, no rebuild needed to see the change in your editor.
`home.nix` uses `mkOutOfStoreSymlink` to point paths like `~/.config/nvim` straight at `home/.config/nvim` in this repo, so the two never drift out of sync.
`~/.ssh/config` is linked the same way from `home/.ssh/config`; keys and `known_hosts` stay local.
You only run `./rebuild.sh` when you change something that isn't just a symlinked file, like a package list.

## Agent toolchain

Ten command-line agent tools live on this machine: Node plus eight npm CLIs (`gh-axi`,
`chrome-devtools-axi`, `lavish-axi`, `tasks-axi`, `quota-axi`, `gnhf`, `backpass`, `acpx`),
`treehouse`, and `no-mistakes`.
All of them are declared here, because `homebrew.onActivation.cleanup = "zap"` deletes any
Homebrew package this repo doesn't list, and Node installed through Homebrew would take the
npm globals underneath it down with it.

**Node comes from nixpkgs, not Homebrew.** `home.nix` lists `nodejs_26` in `home.packages`,
so the version is pinned by `flake.lock` and the zap can never reach it. That choice has a
second effect worth knowing about: a Nix-provided node's default `npm prefix -g` is its own
read-only store path, so this config sets `NPM_CONFIG_PREFIX=~/.npm-global` instead. Global
npm packages therefore land in your home directory rather than in `/opt/homebrew`, which is
what puts them permanently out of the zap's reach. Nothing about `cleanup = "zap"` is
weakened; the toolchain simply stops living in the tree it manages.

**The eight npm CLIs are pinned.** They aren't in nixpkgs, so a Home Manager activation step in
`home.nix` installs each one at an exact version into `~/.npm-global`. The versions are the
`npmGlobals` attribute set in `home.nix`; to move one, edit the version and rebuild -
[Bumping or Adding a Pinned npm Agent CLI](HOW-TO.md#bumping-or-adding-a-pinned-npm-agent-cli)
has the steps.
Pinning is deliberate. Unpinned, a routine rebuild could silently change a tool's behaviour
underneath you; pinned, the version only moves when you change this file and commit it.

The step is version-guarded, so a rebuild with nothing to change reads eight `package.json`
files and makes no network calls. If an install does fail, for example on a machine with no
network, it prints a warning and the switch continues rather than aborting.

Three of the npm CLIs are not axi tools:

- `gnhf` loops a coding agent unattended, typically overnight, committing small changes as it goes; the package also ships an agent skill. Always run it with `--max-tokens` or `--max-run-time` so an unattended loop has a budget.
- `backpass` reads past agent transcripts and proposes edits to `AGENTS.md`, `CLAUDE.md` and skills, which you approve one at a time in `lavish-axi`.
- `acpx` is the third-party (openclaw) Agent Client Protocol client `backpass` makes its model calls through. Both run on the agent subscription you are already signed in to, not an API key.

**`treehouse` is a Homebrew formula.** It manages the pools of git worktrees that the agent
supervisor hands to its task agents, so it is in the `brews` list in `configuration-darwin.nix`
like any other CLI, and the zap leaves it alone.

**`no-mistakes` is a documented manual step, not a declared one.** Its installer always fetches
the latest release rather than a version you choose, and it restarts the `no-mistakes` daemon
as its last act. Neither belongs in an unattended `darwin-rebuild switch`, so this repo does
not run it. What the repo does do is put `~/.no-mistakes/bin` on `PATH`, which is where the
installer's binary lives, so once installed it survives every rebuild untouched. Install it
once per machine:

```sh
NO_MISTAKES_LINK_DIR="$HOME/.no-mistakes/bin" \
  curl -fsSL https://raw.githubusercontent.com/kunchenguid/no-mistakes/main/docs/install.sh | sh
```

Setting `NO_MISTAKES_LINK_DIR` to the install directory makes the installer skip its symlink
step, which is the only part that wanted `sudo`. `PATH` already covers it.

### `NODE_EXTRA_CA_CERTS`

`home.nix` sets `NODE_EXTRA_CA_CERTS=/etc/ssl/certs/ca-certificates.crt`, the CA bundle
nix-darwin already manages through `security.pki.installCACerts`.

The Nix node doesn't need this: its OpenSSL finds that bundle on its own. It is here for every
*other* Node on the machine. A Homebrew-built node links Homebrew's `openssl@3` and looks for
roots in `/opt/homebrew/etc/openssl@3`, which on this machine is empty, so every HTTPS request
from such a node fails with `UNABLE_TO_GET_ISSUER_CERT_LOCALLY` and no `npm install` can
succeed. One declared variable removes that whole class of failure for any Node that turns up,
whether from a cask, a project toolchain, or a later `brew install node`.

### Migrating a machine that already had Homebrew Node

If Node and the npm CLIs were installed through Homebrew before this change, the first
`./rebuild.sh` zaps Homebrew's `node` and installs everything into `~/.npm-global`. Because
Home Manager prepends `~/.npm-global/bin` to `PATH`, the new copies win immediately and
nothing is broken. The old files are simply left behind. Clear them out once:

```sh
rm -rf /opt/homebrew/lib/node_modules/{gh-axi,chrome-devtools-axi,lavish-axi,tasks-axi,quota-axi}
rm -f /opt/homebrew/bin/{gh-axi,chrome-devtools-axi,lavish-axi,tasks-axi,quota-axi,no-mistakes}
```

The last of those is a `no-mistakes` symlink that used to live inside Homebrew's tree.
`~/.no-mistakes/bin` on `PATH` replaces it.

## Optional Pi configuration

Pi is an opt-in CLI, not a dependency this repository vendors. Install it from its owner with the [official Pi instructions](https://pi.dev), for example:

```sh
npm install -g --ignore-scripts @earendil-works/pi-coding-agent
```

[Pi Launcher](https://github.com/kunchenguid/homebrew-tap) is also optional and installed from its owner, not declared by this config:

```sh
brew install --cask kunchenguid/tap/pi-launcher
```

Home Manager owns exactly two repository-authored Pi directories: `~/.pi/agent/themes` and `~/.pi/agent/extensions`. It also links `models.json` and `settings.json` as individual files. The local extension directory is for public, repository-authored extensions only - third-party package code never belongs there. Run `/reload` after editing a local extension or other Pi resources. The terminal-title extension shows a spinner while Pi is working, then a completion mark with the session name or current directory. The `rose-pine-moon` theme was authored clean-room from the public [Rosé Pine Moon palette](https://rosepinetheme.com/palette) and Pi's [public theme schema](https://raw.githubusercontent.com/earendil-works/pi/main/packages/coding-agent/src/modes/interactive/theme/theme-schema.json), not from a private or live theme file.

### Pi Calm

`home/.pi/agent/extensions/calm` is a standalone local Pi extension. Home Manager's existing global extensions-directory link makes Pi auto-load it without another declaration. `/calm` toggles a conversation-only presentation mode and is off by default. Its choice is stored locally in `~/.pi/agent/calm` (or the directory selected by `PI_CODING_AGENT_DIR`), not in this repository or Home Manager. Adapted from Firstmate under the bundled MIT license, Calm imports no Firstmate modules and has no Firstmate runtime dependency.

When enabled, Calm hides collapsed thinking and the call/result shells for Pi's seven built-in tools (`read`, `bash`, `edit`, `write`, `grep`, `find`, and `ls`) without leaving blank transcript rows. During an active run it replaces Pi's working row with a two-line animated blue-water, yellow-boat widget. `/calm` restores Pi's stock rendering and preserves the existing Ctrl+O tool-expansion choice.

Calm never changes prompts, tool execution, model context, session data, or ordering. `/share` and `/export` use the complete stock transcript. Generic custom tools, images, and unsupported Pi transcript classes deliberately remain visible because Pi has no safe general-purpose transcript filter. If a future Pi release no longer exports the exact collapsed-thinking rendering seam, Calm logs one diagnostic and leaves only that adapter disabled; all other behavior remains available.

Pi's package system declares two third-party sources in the linked global `settings.json`:

- `npm:pi-web-access@0.14.0` - the exact public npm release for web access.
- `npm:@ryan_nookpi/pi-extension-codex-fast-mode@0.2.6` - the exact public npm release from `ryan_nookpi`.

The versions are immutable pins, so Pi does not move them during package updates. Deliberate updates require a new source and security audit, followed by an explicit pin change in `home/.pi/agent/settings.json`. On Pi 0.82.0, global settings declarations install missing pinned packages automatically at startup. No one-time install command is required. Pi keeps the downloaded npm package trees in its own unmanaged `~/.pi/agent/npm` runtime directory, outside Home Manager and Git tracking.

Both packages execute with your full user permissions and must be trusted like any other executable code.

Home Manager deliberately does not manage `~/.pi/agent` itself, or Pi authentication, sessions, trust decisions, caches, npm package trees, or any other runtime state. The model overrides contain no credentials or endpoint settings, do not choose a default model, and only take effect after you authenticate Pi yourself. This remains an additive post-video layer: it does not install Pi, a launcher, or package source code into this repository.

## Notes

The first time you launch `nvim`, it bootstraps [lazy.nvim](https://github.com/folke/lazy.nvim) by cloning plugins from GitHub.
That needs network access once; after that it's offline.
One of them, `markdown-preview.nvim`, also builds its own preview server from vendored sources with the Node this repo installs, so that first launch reaches the npm registry as well as GitHub.
Nothing retries a build that failed, which is the one way a plugin here can end up installed but unusable - [Markdown Preview Opens Nothing](HOW-TO.md#markdown-preview-opens-nothing) has the fix.
`./rebuild.sh` relinks this config, it does not fetch plugins, so a newly declared plugin arrives on the next `nvim` launch rather than at the end of a switch.
`lazy-lock.json` pins every plugin to an exact revision.
Neovim, WezTerm and Ghostty all use the rose-pine moon theme.
Neovim keeps italics off and uses a transparent background so it matches the terminal setup.

## License

This repo is licensed under MIT No Attribution.
See `LICENSE`.
