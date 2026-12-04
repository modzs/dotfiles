# How to Use These Dotfiles

This guide walks you through setting up your development environment using this dotfiles repo on macOS. This repo is macOS-only.

## Table of Contents

1. [macOS Setup](#macos-setup)
2. [Daily Workflow](#daily-workflow)
3. [Customizing Your Setup](#customizing-your-setup)
4. [Troubleshooting](#troubleshooting)
5. [Summary](#summary)
6. [Quick Reference: What's Where](#quick-reference-whats-where)

---

## macOS Setup

### Step 0: Before You Start on a Fresh Mac

```bash
xcode-select --install
```

Wait for the Command Line Tools install to finish: until it does, `git clone` in Step 1 only
opens the same install dialog and fails. Sign in to the App Store too, so the Mac App Store apps
in `masApps` can install during the first switch.

Do not install Homebrew or Nix yourself, and do not launch Claude Code, Ghostty or WezTerm before
`./bootstrap.sh`: the switch installs and configures all of them.
- A Homebrew you installed by hand makes nix-homebrew refuse to take it over.
- An app launched early writes its own config file - Claude Code creates
  `~/.claude/settings.json` - where Home Manager wants to put a link, and the switch stops with
  `Existing file ... would be clobbered`.

### Step 1: Clone the Repository

```bash
git clone https://github.com/modzs/dotfiles.git
cd dotfiles
```

**What it does:**
- Downloads your dotfiles repo from GitHub into a new `dotfiles` directory
- Changes into that directory so you can run the setup scripts

### Step 2: Review Configuration Before Running

Before you proceed, edit `flake.nix` if needed:

```bash
nano flake.nix
```

Look for this line and update if your macOS username isn't `jwiv`:
```nix
user = "jwiv";
```

And this line, if you want a different machine name (bootstrap will also prompt you for it):
```nix
hostName = "mbp";
```

Also check `configuration-darwin.nix` for:
- **Homebrew packages:** Edit the `brews` array to add/remove CLI tools
- **Homebrew casks:** Edit the `casks` array to add/remove GUI apps
- **Mac App Store apps:** Edit `masApps` (name = App Store id) for apps with no cask; sign in to the App Store before the first switch, or installing them fails
- **System settings:** Customize macOS defaults like dark mode, key repeat speed, etc.

Read the `brews` and `casks` arrays before you go on: any Homebrew package or cask you already have
installed and leave out of them is uninstalled on the first switch, so add anything you want to
keep. [Make it yours](README.md#make-it-yours) in README.md explains why this repo does that.

**What these do:**
- `flake.nix`: Declares your system configuration entry point
- `configuration-darwin.nix`: Contains all macOS-specific system settings and package lists
- Both files are read during the initial setup

### Step 3: Run Bootstrap Script

```bash
./bootstrap.sh
```

**What it does (step by step):**

1. **Installs Determinate Nix** (if not already installed)
   - Downloads and runs the Nix installer
   - Creates `/nix` directory for Nix packages

2. **Symlinks the repo to `~/.dotfiles`**
   - Creates a shortcut from your home directory to this repo
   - Allows your config files to be edited in place without rebuilding

3. **Checks and fixes username**
   - Compares the `user = "jwiv"` in `flake.nix` with your actual macOS username
   - Offers to update it automatically if they don't match

4. **Prompts for the machine name**
   - Shows the current machine name and the `hostName = "mbp"` value in `flake.nix`
   - Press Enter to keep the configured name, or type a new one to rewrite that line
   - nix-darwin applies it to `HostName`, `LocalHostName`, and `ComputerName` during the switch

5. **Prompts for the git identity**
   - Shows which of `user.name` and `user.email` `~/.gitconfig.local` currently holds
   - Press Enter to keep what that file already says, or type a name and an email to write them
   - The identity goes to `~/.gitconfig.local`, outside this repo, never into the tracked config

6. **Runs the first build**
   - Executes `darwin-rebuild switch` to apply your configuration
   - Installs packages, configures system settings, creates symlinks
   - This takes 5-15 minutes depending on your internet and machine

The switch asks for your password more than once: the Nix installer, `sudo`, the zoom and
Tailscale packages, and `mas` for the App Store apps. Stay at the terminal. Homebrew runs before
Home Manager, so if one cask or App Store app fails, the switch stops during "Homebrew bundle"
before any dotfile is linked. Read which item failed and fix that - sign in to the App Store,
allow the system extension in **System Settings > Privacy & Security**, or retry the download -
then run `./bootstrap.sh` again. It is safe to re-run: it keeps your answers as the defaults and
skips everything already installed.

**Expected output:**
- You'll see lots of download/build progress text
- At the end: "==> Done. Use ./rebuild.sh for future changes."

### Step 4: Verify the Setup

Open a new terminal window first: session variables such as `EDITOR` only reach shells started
after the switch, so the terminal that ran bootstrap prints nothing for them.

After bootstrap completes, verify everything installed correctly:

```bash
echo $EDITOR
```

**Expected output:** `nvim`

Check that Neovim is available:

```bash
nvim --version
```

**Expected output:** Neovim version info (e.g., "NVIM v0.12.x")

Check that Node and the agent CLIs came from the right places:

```bash
which node
gh-axi --version
```

**Expected output:** a path under `/etc/profiles/per-user/` or `~/.nix-profile` for `node`
(not `/opt/homebrew/bin/node`), and the version pinned in `home.nix` for `gh-axi`.
If `which node` points into `/opt/homebrew`, a leftover Homebrew Node is shadowing the Nix
one; see "Migrating a machine that already had Homebrew Node" in README.md.

### Step 5: Verify the Git Identity

Nothing in this repo sets a git name or email. `bootstrap.sh` step 5 prompts for yours and writes it to the untracked `~/.gitconfig.local`, which `home.nix` pulls in through `programs.git.includes`. If you skipped that prompt, nothing in this config sets an identity.

Check what you actually have after the switch:

```bash
git config --show-origin --get user.name
git config --show-origin --get user.email
```

**Expected output:** your own name and email, coming from `~/.gitconfig.local`. Set them there - never in this repo - with the commands in [Setting the Git Identity](#setting-the-git-identity) below.

If the origin is some other file, that file is what you actually commit as. `~/.gitconfig` is the usual one on a machine that was used before this config, and `user.name` and `user.email` are resolved independently, so you can end up with a name from one file and an email from another. Remove the setting from the file git names - `git config --file ~/.gitconfig --unset user.email` - then run the command again to see where git reads that key from now.

### Step 6: Set Up This Mac's SSH Key

Every Mac has its own SSH key, kept in 1Password and named after the machine, for GitHub and the
seedbox. There is no shared key to copy over from the old Mac. The home servers (`winserv`,
`win-core-infra`) need none of this: Tailscale SSH lets any of your tailnet devices in once the
Tailscale app is signed in. `winserv-fm` checks the host key strictly, so it refuses to connect
until this Mac knows winserv's key: run `ssh winserv` once first and accept the key it shows.

0. Open 1Password, sign in, and in **Settings > Developer** turn on **Use the SSH agent** and
   **Integrate with 1Password CLI**. Neither is on in a fresh install, and the SSH agent,
   `op read` below and commit signing all depend on them.
1. In 1Password, create a new **SSH Key** item, titled with this machine's name (for example
   `mbp`), and let 1Password generate an Ed25519 key. Create it in the same vault as your
   existing SSH keys - the agent only offers keys from the vaults it is configured for - and use
   that vault's name in the `op://` path below. It is `Personal` on an individual account.
2. Save its public half where `home/.ssh/config` and the git signing config look for it on
   every Mac:

   ```bash
   op read "op://Personal/mbp/public key" > ~/.ssh/device_ed25519.pub
   ```

   Replace `Personal` with the vault and `mbp` with the item's title. The file holds only the
   public key - the private key never leaves 1Password.
3. On GitHub, under **Settings > SSH and GPG keys**, add the same public key twice: once as an
   **Authentication Key** and once as a **Signing Key**.
4. Append it to `~/.ssh/authorized_keys` on the seedbox. Run this on the new Mac: the redirect
   reads the new key from this Mac's disk, and the login itself still works because 1Password
   also offers the agent's other keys, including the one the seedbox already accepts:

   ```bash
   ssh modzs@ajax.bysh.me 'cat >> ~/.ssh/authorized_keys' < ~/.ssh/device_ed25519.pub
   ```
5. Nothing to run for commit signing: `home.nix` already signs with
   `~/.ssh/device_ed25519.pub`, and only in the folders listed in `signedRepoDirs` - see
   [Choosing Which Repos Are Signed](#choosing-which-repos-are-signed). Do not set
   `commit.gpgsign true` globally or in `~/.gitconfig.local`: that would sign every commit on the
   Mac, including the ones agents make unattended, and each would wait on 1Password. A Mac
   that followed the old version of this step already has it there; remove it with
   `git config --file ~/.gitconfig.local --unset commit.gpgsign`. The old `user.signingkey`
   line in that file is now redundant too, since `home.nix` sets it.

**What it does:**
- `home/.ssh/config` offers `~/.ssh/device_ed25519.pub` for `github.com` and `ajax.bysh.me`, so
  the 1Password agent signs with exactly this Mac's key
- `home.nix` points git's SSH signing at 1Password's `op-ssh-sign` and at the same key file. A
  commit in a signed folder fails until that file exists, so finish this step before you commit
  in `~/dotfiles`

Check it, with `IdentitiesOnly=yes` so ssh offers only this Mac's key - without it the agent
also offers your other keys, and an older key GitHub or the seedbox still accepts would let the
check pass even if items 3 and 4 were skipped:

```bash
ssh -o IdentitiesOnly=yes -T git@github.com
ssh -o IdentitiesOnly=yes modzs@ajax.bysh.me true
```

**Expected output:** a 1Password prompt, then GitHub greeting you by username, and the seedbox
login exiting without an error. Then check signing from the repo:

```bash
git -C ~/dotfiles config --show-origin --get commit.gpgsign
```

**Expected output:** `true`, from a `hm_signed.gitconfig` file in `/nix/store`. Your next commit
in `~/dotfiles` asks 1Password to sign, and GitHub marks it **Verified** once pushed.

---

## Daily Workflow

### Updating to the Latest Config

When changes land in the repo - yours from another machine, or anyone else's - this is how you
bring a machine up to date:

```bash
cd ~/.dotfiles
git pull
./rebuild.sh
```

`~/.dotfiles` is where the repo lives - either the clone itself, if you cloned it straight to
that path, or a symlink to wherever you did clone it. The commands work the same either way:
`cd ~/.dotfiles` always lands you in the working copy, as does `cd ~/code/dotfiles` or whatever
path you cloned to.

**If `git pull` refuses because the working copy is dirty**

git stops with `Your local changes to the following files would be overwritten by merge` when an
incoming commit touches a file you have uncommitted changes in. Look before you discard anything:

```bash
git status
git diff
```

The point of looking is to tell two cases apart, because they have opposite remedies.

**A tool on your machine wrote it - safe to throw away.** `home/.claude/settings.json` and
`home/.config/herdr/config.toml` are tracked *and* linked into your home directory, so tools write
to them where you actually use them. Every such write is expected on your machine and wrong for
everyone else, so none of them is ever committed.
[`git status` Shows Changes You Never Made](#git-status-shows-changes-you-never-made) lists the
writes you are likely to see and has the command that restores the file. Restore it, then run
`git pull` again.

**Your own setup wrote it - never throw it away.** `flake.nix` above all: `bootstrap.sh` rewrites
its `user = ` and `hostName = ` lines in place to your username and your machine name, and nothing
ever commits that edit for you. On any machine but the original author's, a modified `flake.nix`
is almost certainly that. `git checkout -- flake.nix` would undo your setup, and the `./rebuild.sh`
in the recipe above would then build for the wrong user against a home directory that is not
yours.

Most of the time there is nothing to do. A modified `flake.nix` only blocks the pull when an
incoming commit touches `flake.nix` as well, and most commits do not - leave it modified and pull
normally.

When one does touch it, git refuses before merging anything. Nothing is lost and `flake.nix` is
exactly as you left it - the pull simply does not happen. The tool-written files above are the
ones with a safe automatic remedy. `flake.nix` is not: it carries your own username and machine
name, so what happens to those two lines is a deliberate decision rather than a canned command.

`git checkout --` throws the local change away for good, which is exactly why you read `git diff`
before running it.

**One-time move before the first rebuild that manages Ghostty and the agent hooks**

The commit that brought the Ghostty config, the global gitignore and the Codex and opencode axi
hooks under Home Manager links paths that an older machine already has as plain files. Home
Manager refuses to replace a file it does not own, so the switch stops with
`Existing file ... would be clobbered`, and a plain file identical to the repo copy is silently
left in place instead of becoming a link. Move them aside once, before that first `./rebuild.sh`:

```bash
mv ~/.config/ghostty ~/.config/ghostty.bak
mv ~/.config/git/ignore ~/.config/git/ignore.bak
mv ~/.codex/hooks.json ~/.codex/hooks.json.bak
mv ~/.config/opencode/plugins/axi-gh-axi.js ~/.config/opencode/plugins/axi-gh-axi.js.bak
mv ~/.config/opencode/plugins/axi-chrome-devtools-axi.js ~/.config/opencode/plugins/axi-chrome-devtools-axi.js.bak
mv ~/.config/opencode/plugins/axi-lavish-axi.js ~/.config/opencode/plugins/axi-lavish-axi.js.bak
```

**One-time move before the first rebuild that manages the SSH client config**

`~/.ssh/config` is now a link to the tracked `home/.ssh/config`, so a hand-written one stops the
switch the same way. Copy any host it has that the tracked file lacks into `home/.ssh/config`,
then move it aside once, before that first `./rebuild.sh` (nothing else under `~/.ssh` is touched):

```bash
mv ~/.ssh/config ~/.ssh/config.bak
```

`mv` reports `No such file or directory` for a path the machine never had - nothing to move
there. Copy anything you want to keep from the `.bak` copies into the tracked files under `home/`
(or into `ignores` in `home.nix`), then delete them.

**Which pulled changes need `./rebuild.sh`**

Files under `home/` are symlinked into place, so a pull updates your live config the moment it
lands - no rebuild involved. Everything else - `home.nix`, `configuration-darwin.nix`,
`flake.nix`, `flake.lock`, package lists, macOS defaults, the pinned npm CLI versions - only
takes effect after the switch. See "How the symlinks work" in README.md for why. A rebuild that
had nothing to do is cheap and harmless, so when you are unsure, just run it.

**Check that the update applied**

```bash
git status -sb
git log --oneline -1
```

`## main...origin/main` with no `behind` count means the working copy now has everything from the
remote, and the log line names the commit you are on.

For the switch itself, look at the system profile:

```bash
ls -l /nix/var/nix/profiles/system
```

The timestamp on that symlink is when your last switch ran, and the `system-N-link` it points at
is the generation now active.

If the pull moved a pinned npm CLI, the installed copies should match the pins:

```bash
sed -n '/npmGlobals = {/,/};/p' ~/.dotfiles/home.nix
npm ls -g --depth=0
```

Compare every line, not just the CLI you came for. An install that fails during the switch only
prints a warning and the switch still succeeds, so any one of them can silently stay behind.

**The first pull after a long gap can take a while.** If `flake.lock` moved, the switch may
download or build a lot of packages before it finishes - minutes, not seconds. That is expected,
not a sign anything is wrong.

### Making Changes

Edit your config files directly in the repo. For example:

```bash
# Edit your Neovim config
nano ~/.dotfiles/home/.config/nvim/init.lua
```

**What it does:**
- Opens your Neovim config for editing
- Changes take effect immediately (no rebuild needed for config file changes)

Or edit shell aliases:

```bash
nano ~/.dotfiles/home.nix
```

Find the `shellAliases` section and add/modify as needed.

### Applying Changes

After editing config files that aren't symlinked (like `flake.nix`, `home.nix`, or package lists), rebuild:

```bash
cd ~/.dotfiles
./rebuild.sh
```

**What it does:**
- Re-runs `darwin-rebuild switch --flake ~/.dotfiles#mac` with your updated configuration
- Installs/removes packages based on changes
- Takes 1-5 minutes

### Checking What Will Change

Before applying, preview what will happen:

```bash
cd ~/.dotfiles
nix build .#darwinConfigurations.mac.system --dry-run
```

**What it does:**
- Builds your config without applying it
- Shows you what will be changed
- Useful for spotting mistakes before committing

---

## Customizing Your Setup

### Adding a New Package

Edit `home.nix`:

```bash
nano ~/.dotfiles/home.nix
```

Find the `home.packages` attribute and add your package:

```nix
home.packages = with pkgs; [
  # cli i use constantly
  ripgrep
  fd
  fzf
  jq
  lazygit
  neovim
  nerd-fonts.hack
  git        # <- add new package here
  htop       # <- and here
];
```

**What it does:**
- Declares that you want these packages available in your user environment
- `with pkgs;` allows you to reference packages by name without the `pkgs.` prefix

Then apply the change:

```bash
cd ~/.dotfiles
./rebuild.sh
```

To find available packages, search Nixpkgs:

```bash
nix search nixpkgs git
```

**What it does:**
- Searches for packages matching "git" in nixpkgs
- Shows available versions and descriptions

### Setting the Git Identity

The identity lives in `~/.gitconfig.local`, never in this repo:

```bash
git config --file ~/.gitconfig.local user.name "Your Name"
git config --file ~/.gitconfig.local user.email "your@email.com"
```

**What it does:**
- Sets your git name and email in the untracked `~/.gitconfig.local`
- Takes effect at once - `home.nix` already includes that file, so no rebuild is needed
- Keeps your identity out of a repo that gets cloned and forked

### Choosing Which Repos Are Signed

Commits are signed only in the folders listed in `signedRepoDirs`, near the top of `home.nix`.
Everywhere else they stay unsigned, so agents committing in their own clones and worktrees never
trigger a 1Password prompt. To sign another folder, or stop signing one, edit that one line:

```nix
signedRepoDirs = [ "~/dotfiles/" "~/code/myproject/" ];
```

Then apply it:

```bash
cd ~/.dotfiles
./rebuild.sh
```

**What it does:**
- Each entry becomes a git `includeIf "gitdir:..."` block that turns on `commit.gpgsign` and
  `tag.gpgsign` for every repo under that folder, including worktrees of a repo cloned there
- The trailing `/` is required, even for a single repo (`~/code/myproject/`): git compares the
  pattern with the repo's `.git` directory, so an entry without it matches no normal repo and its
  commits stay unsigned with no error
- Name the real folder, not a symlink to it: git matches the symlink-resolved path too, so
  `~/dotfiles/` also covers commits made through the `~/.dotfiles` link
- An empty list, `[ ]`, signs nothing

Check where a repo stands:

```bash
git -C ~/code/myproject config --get commit.gpgsign
```

`true` means signed; `false` means unsigned.

### Adding Shell Aliases

Edit `home.nix` and find the `programs.zsh.shellAliases` attribute:

```nix
shellAliases = {
  ".." = "cd ..";
  "add" = "git add .";
  "push" = "git push";
  "pull" = "git pull";
  "m" = "git switch main";
  "cc" = "claude --dangerously-skip-permissions";
  "co" = "codex --full-auto";
  "myalias" = "my command here";  # <- add new alias here
};
```

Then apply:

```bash
./rebuild.sh
```

**What it does:**
- Creates short commands that expand to longer ones
- `myalias` would run `my command here` when typed
- Available in your next shell session

### Adding Homebrew Packages

Edit `configuration-darwin.nix`:

```bash
nano ~/.dotfiles/configuration-darwin.nix
```

Find the `brews` section (CLI tools):

```nix
brews = [
  "herdr"
  "gh"
  # ...the rest of the existing brews...
  "my-tool"  # <- add new brew here
];
```

Or find the `casks` section (GUI apps):

```nix
casks = [
  "wezterm"
  "claude-code"
  # ...the rest of the existing casks...
  "my-app"  # <- add new cask here
];
```

A cask from a third-party tap goes in fully qualified (`owner/tap/name`, like
`nikitabobko/tap/aerospace`), and its tap goes in the `taps` array - an undeclared tap is
removed by the same cleanup.

Then apply:

```bash
./rebuild.sh
```

**What it does:**
- Installs the specified Homebrew formula or cask
- Removes any packages not in the list (because `cleanup = "zap"` is enabled)
- Takes a few minutes

**An app you installed by hand:** adopt it into Homebrew *before* you add its cask to the list:

```bash
brew install --cask --adopt <name>
```

The switch runs `brew bundle` with `--force` (`onActivation.extraFlags` in
`configuration-darwin.nix`), and with `--force` Homebrew overwrites an existing app in
`/Applications` with a fresh download instead of adopting it. You cannot adopt during the switch
either: Homebrew rejects `--adopt` together with `--force`. Once the cask is installed, the switch
sees it as already present and leaves the app alone. Adopting never touches the app's data, but
note that removing a cask from the list later runs its `zap` stanza, which can delete that data.

**Keeping Homebrew itself current:** Homebrew is pinned through the `nix-homebrew` input in
`flake.lock`, while cask definitions come live from the Homebrew API. A pinned Homebrew that falls
too far behind cannot load newer casks (it fails with `Cask '<name>' definition is invalid`), so
bump that input every so often, on its own:

```bash
nix flake update nix-homebrew
./rebuild.sh
```

### Bumping or Adding a Pinned npm Agent CLI

The agent CLIs (`gh-axi`, `chrome-devtools-axi`, `lavish-axi`, `tasks-axi`, `quota-axi`, `gnhf`, `backpass`, `acpx`) are not
in Nixpkgs, so `home.nix` pins them by version and installs them into `~/.npm-global`.

Edit `home.nix` and find the `npmGlobals` attribute set near the top. It maps a package name to
an exact version, one line each:

```nix
npmGlobals = {
  "gh-axi" = "<version>";        # <- edit a version in place to bump a pin
  "some-other-cli" = "1.2.3";    # <- add a line to add a new CLI
};
```

The versions in the file are the live pins - read them there rather than from this guide.

Check what versions are available first:

```bash
npm view gh-axi versions --json | tail -20
```

Then apply:

```bash
cd ~/.dotfiles
./rebuild.sh
```

**What it does:**
- Compares each pinned version against what is already in `~/.npm-global`
- Installs only the ones that differ, so an unchanged rebuild makes no network calls
- Leaves the existing copy in place and prints a warning if an install fails

Do NOT use `npm install -g` by hand to change one of these. The next `./rebuild.sh` will put
the pinned version back, which is the point of pinning. Change `home.nix` instead.

### Using Python

`python3` comes from nixpkgs through `home.packages` in `home.nix`, so its version follows the
pinned nixpkgs in `flake.lock` and moves with the normal flake update and `./rebuild.sh`. Its
directory, `/etc/profiles/per-user/$USER/bin`, sits ahead of `/usr/local/bin` and Apple's
`/usr/bin` on `PATH`.

There is no global `pip install`: Nix's Python ships without `pip` and lives in the read-only
Nix store. Give each project its own virtual environment instead, which brings its own `pip`:

```bash
cd ~/code/myproject
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

Check which Python you get:

```bash
which -a python3
python3 --version
```

**Expected output:** `/etc/profiles/per-user/<you>/bin/python3` listed first.

#### One-time: remove a python.org installer Python

A python.org framework install puts a second `python3` in `/usr/local/bin`. Remove it once
Nix's Python is in place so the two don't compete. Every step needs `sudo`. Replace `3.13` with
the version you installed (`ls /Library/Frameworks/Python.framework/Versions`):

```bash
# the framework itself (and the free-threaded one, if it was installed)
sudo rm -rf /Library/Frameworks/Python.framework /Library/Frameworks/PythonT.framework

# the "Python 3.13" folder in /Applications (IDLE, Python Launcher)
sudo rm -rf "/Applications/Python 3.13"

# the /usr/local/bin links that point into either framework, and only those
for f in /usr/local/bin/*; do
  case "$(readlink "$f")" in
    *Library/Frameworks/Python.framework/*|*Library/Frameworks/PythonT.framework/*) sudo rm "$f" ;;
  esac
done

# the installer receipts (may print nothing if none were recorded)
for p in $(pkgutil --pkgs | grep -i '^org\.python\.'); do sudo pkgutil --forget "$p"; done
```

Then `exec zsh` and run `which -a python3` again: only the Nix path and `/usr/bin/python3`
should remain.

### Adding Work-Specific Configuration (Machines You Administer)

If you're on a work machine you administer and need separate config:

Set the work identity in `~/.gitconfig.local`:

```bash
git config --file ~/.gitconfig.local user.name "Work Name"
git config --file ~/.gitconfig.local user.email "work@company.com"
```

**What it does:**
- Sets the work identity in the local git config file, creating it if it isn't there
- Changes only those two keys, so anything else you keep in that file survives - unlike a `cat >` heredoc, which would replace the whole file
- `programs.git.includes` in `home.nix` pulls it in, and `home.nix` sets no identity of its own; `git config --show-origin --get user.email` names the file git actually reads the identity from
- Not tracked by git (stays private to your machine)

Similarly, create `~/.zshrc.local` for work-specific environment variables:

```bash
cat > ~/.zshrc.local <<'EOF'
export WORK_PROXY="http://proxy.company.local:8080"
alias workvpn="openvpn --config ~/work.ovpn"
EOF
```

**What it does:**
- Adds work-specific environment variables and aliases
- Sourced automatically by the `~/.zshrc` Home Manager generates from `programs.zsh.initContent`
- Not tracked by git

Both `.local` files are in `.gitignore` and won't be committed to the repo.

No further wiring is needed: `home.nix` already sources `~/.zshrc.local` from `programs.zsh.initContent` and pulls in `~/.gitconfig.local` through `programs.git.includes`. `home.nix` sets no name or email itself, so `~/.gitconfig.local` is where a work machine's identity goes, and git simply has none when neither that file nor a leftover `~/.gitconfig` supplies one.

---

## Troubleshooting

### Command Not Found After Bootstrap

If a newly installed package isn't found:

```bash
exec zsh
```

**What it does:**
- Reloads your shell session
- Makes newly installed packages available

### Want to Check What Will Be Installed First?

Validate without applying:

```bash
nix flake check --no-build
```

**What it does:**
- Checks your flake files for syntax errors
- Doesn't download or build anything
- Good for catching typos before committing

### Need to See Detailed Build Errors?

Add `--show-trace` for more details:

```bash
darwin-rebuild switch --flake ~/.dotfiles#mac --show-trace
```

**What it does:**
- Shows the full stack trace if something fails
- Helps identify where the error occurred

### Git Says "Path Not Tracked"

If you get an error about files not being tracked by Git during a build:

```bash
git add configuration-darwin.nix home.nix
git status
```

**What it does:**
- Stages files for git
- Shows what will be committed
- Nix needs all files to be tracked

### A Node Tool Fails With `UNABLE_TO_GET_ISSUER_CERT_LOCALLY`

This means a Node binary is resolving TLS roots through an empty trust store. It happens with
Homebrew-built Node, which looks in `/opt/homebrew/etc/openssl@3` rather than at the system
bundle.

Check which Node you are actually running:

```bash
which node
node -p "process.config.variables.node_shared_openssl"
```

If `which node` is `/opt/homebrew/bin/node`, a leftover Homebrew Node is shadowing the Nix one.
Remove it, or check that `~/.npm-global/bin` is ahead of `/opt/homebrew/bin` on your `PATH`.

`home.nix` sets `NODE_EXTRA_CA_CERTS=/etc/ssl/certs/ca-certificates.crt` for exactly this case,
so confirm it is exported in your shell:

```bash
echo $NODE_EXTRA_CA_CERTS
```

**Expected output:** `/etc/ssl/certs/ca-certificates.crt`. If it's empty, run `exec zsh` to pick
up the current session variables.

### `git status` Shows Changes You Never Made

`home.nix` links `~/.config/herdr` as a whole directory and, under `~/.claude`, exactly two
files: `settings.json` and `CLAUDE.md` (which points at `home/AGENTS.md`). Everything else in
`~/.claude` - `hooks/`, `projects/`, `history.jsonl` - is ordinary local state that never reaches
this repo. The herdr directory's runtime noise is gitignored, but the linked files are tracked,
so a tool editing one of them shows up as a change you never made.

The one you are most likely to hit: `herdr integration install claude` adds a `SessionStart`
hook to `home/.claude/settings.json` with your home directory spelled out in full. That hook is
never committed: its path is correct on your machine and wrong everywhere else. Restore the file
and carry on:

```bash
git checkout -- home/.claude/settings.json
```

The hook only reports Claude's session identity, which herdr uses to resume Claude sessions
(`claude --resume <id>`) after a herdr server restart. herdr detects whether a Claude pane is
working or idle from the screen, not from this hook. That restore is intentionally off on these
machines, so `herdr integration uninstall claude` is also fine. `./tests/run.sh` fails with the
same `git checkout` instruction if the file still carries an absolute `/Users/` path, and CI runs
the same suite on every pull request.

Claude itself writes to the same file once on a 1M-context account, rewriting `"model": "opus"`
to `"opus[1m]"`. Different diff, same remedy, and `./tests/run.sh` fails on that value too - see
the AGENTS.md note on the `model` key.

herdr also appends settings of its own to `home/.config/herdr/config.toml` when you change one
from inside herdr. The tracked file already declares `onboarding = false`, which is the write you
would otherwise see there. Anything else that turns up in that file gets the same treatment:
restore it as above, or declare the key in the tracked file if it is a preference you mean to keep.

### WezTerm Ignores the Config in This Repo

WezTerm reads `~/.wezterm.lua` before `~/.config/wezterm/wezterm.lua`, so a leftover
`~/.wezterm.lua` silently replaces the config this repo links in. `./rebuild.sh` and
`./bootstrap.sh` both warn about it after a successful switch. Move it aside, copying anything
you want to keep into `home/.config/wezterm/wezterm.lua` first:

```bash
mv ~/.wezterm.lua ~/.wezterm.lua.bak
```

**What it does:**
- Lets WezTerm fall through to the managed `~/.config/wezterm` config
- Keeps the old file in case it held settings you still want

### Homebrew Packages Were Deleted

The config has `cleanup = "zap"` enabled, which removes packages not in the list. If packages disappeared:

1. Check what's in `configuration-darwin.nix`:
```bash
grep -A 10 "brews = \[" ~/.dotfiles/configuration-darwin.nix
```

2. Add them back:
```bash
nano ~/.dotfiles/configuration-darwin.nix
```

3. Rebuild:
```bash
./rebuild.sh
```

### Markdown Preview Opens Nothing

`:MarkdownPreviewToggle` reports an error and no preview appears - every launch, on a machine
where everything else works. The plugin ships a small Node server that is built once, when the
plugin is installed. If that build failed at the time - no network, a flaky npm registry - nothing
retries it, so the plugin stays installed and unusable.

Rebuild it from inside Neovim:

```vim
:Lazy build markdown-preview.nvim
```

**What it does:**
- Re-runs the one install step this plugin needs
- Leaves every other plugin untouched

---

## Summary

**First time setup:**
```bash
git clone https://github.com/modzs/dotfiles.git
cd dotfiles
./bootstrap.sh
```

**After making changes:**
```bash
cd ~/.dotfiles
./rebuild.sh
```

**To pull changes from the repo:**
```bash
cd ~/.dotfiles
git pull
./rebuild.sh
```

**Key commands:**
- `./rebuild.sh` - Apply configuration changes
- `nano ~/.dotfiles/home.nix` - Edit home-manager config
- `nano ~/.dotfiles/configuration-darwin.nix` - Edit macOS system settings and Homebrew packages
- `nix search nixpkgs package-name` - Find a package to install
- `npm view <cli> versions --json` - Check versions before bumping a pin in `npmGlobals`
- `exec zsh` - Reload shell after changes

---

## Quick Reference: What's Where

| File | Purpose |
|------|---------|
| `flake.nix` | Nix configuration entry point (the `mac` output) |
| `home.nix` | User packages, shell, editor config |
| `configuration-darwin.nix` | macOS system settings, Homebrew |
| `bootstrap.sh` | First-time setup script |
| `rebuild.sh` | Apply configuration changes |
| `home/` | Actual config files (symlinked) |

---

Need help? Check the main README.md for more detailed information about architecture and how symlinks work.
