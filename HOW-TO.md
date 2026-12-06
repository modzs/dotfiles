# How to Use These Dotfiles

This guide walks you through setting up your development environment using this dotfiles repo on macOS. This repo is macOS-only.

## Table of Contents

1. [macOS Setup](#macos-setup)
2. [Migrating From an Existing Mac](#migrating-from-an-existing-mac)
3. [Daily Workflow](#daily-workflow)
4. [Customizing Your Setup](#customizing-your-setup)
5. [Troubleshooting](#troubleshooting)
6. [Summary](#summary)
7. [Quick Reference: What's Where](#quick-reference-whats-where)

---

## macOS Setup

These steps set up a Mac from scratch. Moving from a Mac you already use? Start with
[Migrating From an Existing Mac](#migrating-from-an-existing-mac), which adds what to do on the
old Mac before and after these steps.

### Step 0: Before You Start on a Fresh Mac

```bash
xcode-select --install
```

Wait for the Command Line Tools install to finish: until it does, `git clone` in Step 1 only
opens the same install dialog and fails.

Do not install Homebrew or Nix yourself, and do not launch Claude Code or Ghostty before
`./bootstrap.sh`: the switch installs and configures both of them.
- A Homebrew you installed by hand makes nix-homebrew refuse to take it over.
- An app launched early writes its own config file - Claude Code creates
  `~/.claude/settings.json` - where Home Manager wants to put a link, and the switch stops with
  `Existing file ... would be clobbered`.

### Step 1: Clone the Repository

```bash
cd ~
git clone https://github.com/modzs/dotfiles.git
cd dotfiles
```

**What it does:**
- Downloads your dotfiles repo from GitHub into `~/dotfiles`, the folder the rest of this guide
  assumes. Bootstrap links `~/.dotfiles` to it, so keep it there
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

The switch asks for your password more than once: the Nix installer, `sudo`, and the casks whose
installers need admin rights, such as Zoom, Tailscale and Karabiner-Elements. Stay at the
terminal: a prompt left waiting stalls the run. macOS may also show notices for
Karabiner-Elements, such as a blocked system extension or a background item added. Leave them for
now; [Karabiner-Elements and AeroSpace](#karabiner-elements-and-aerospace) in Step 7 approves
them. Homebrew runs before Home Manager, so if one cask
fails, the switch stops during "Homebrew bundle" before any dotfile is linked. Read which item
failed and fix that - allow the system extension in **System Settings > Privacy & Security**, or
retry the download - then run `./bootstrap.sh` again. It is safe to re-run: it keeps your
answers as the defaults and skips everything already installed.

**Expected output:**
- You'll see lots of download/build progress text
- At the end: "==> Done. Use ./rebuild.sh for future changes." Only this line means the whole
  configuration was applied

**Then rebuild once and restart the Mac.** Two first-run quirks clear up this way:

```bash
./rebuild.sh
```

- A Dock tile can show a question mark: the switch wrote the Dock before that app finished
  installing. The rebuild redraws it.
- Ghostty can fall back to another font because it does not see the font Home Manager just
  installed yet. The restart clears it; see
  [Ghostty Does Not Use Hack Nerd Font](#ghostty-does-not-use-hack-nerd-font) for why.

Restart from the Apple menu with **Restart...**.

### Step 4: Verify the Setup

These checks prove each piece landed where the rest of the guide expects it, before you build
on it.

Open a new terminal window first: session variables such as `EDITOR` only reach shells started
after the switch, so the terminal that ran bootstrap prints nothing for them. A terminal opened
before the switch also keeps showing the old machine name in its prompt.

Check the default editor, which git and other tools open for messages:

```bash
echo $EDITOR
```

**Expected output:** `nvim`

Check that Neovim is available:

```bash
nvim --version
```

**Expected output:** Neovim version info (e.g., "NVIM v0.12.x"). The first time you open
`nvim`, it downloads its plugins; let it finish.

Check that Node and the agent CLIs came from the right places:

```bash
which node
gh-axi --version
```

**Expected output:** a path under `/etc/profiles/per-user/` or `~/.nix-profile` for `node`
(not `/opt/homebrew/bin/node`), and the version pinned in `home.nix` for `gh-axi`.
If `which node` points into `/opt/homebrew`, a leftover Homebrew Node is shadowing the Nix
one; see "Migrating a machine that already had Homebrew Node" in README.md.

Check that the casks you declared installed, for example the two Step 7 sets up:

```bash
ls /Applications | grep -E "AeroSpace|Karabiner"
```

**Expected output:** both names. Do not open them yet. If one is missing, run `./rebuild.sh`
again and read which cask failed; never `brew install` it, because the next switch removes any
Homebrew package the config does not list.

Check the firewall the config turns on: open **System Settings > Network > Firewall**. It
should be on. Click **Options...**: **Enable stealth mode** should be selected, which makes the
Mac ignore pings and probes from the network.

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

Every Mac has its own SSH key, kept in 1Password and named after the machine, for GitHub and any
private hosts. There is no shared key to copy over from the old Mac. The home servers (`winserv`,
`win-core-infra`) need none of this: Tailscale SSH lets any of your tailnet devices in once the
Tailscale app is signed in, so no key of yours is copied to them. Sign in first: click the
Tailscale icon in the menu bar, choose **Log in**, and sign in with the same account as your
other devices. What you do need is their host
keys, which this Mac receives rather than gives: the first time you connect, each server shows its
own fingerprint, and typing `yes` saves it in `~/.ssh/known_hosts` so the Mac recognizes the server
from then on. Accept them in this order, because `winserv-fm` checks the host key strictly and
refuses to connect until the first command has saved winserv's key:

```bash
ssh winserv true
ssh win-core-infra true
ssh winserv-fm true
```

Every 1Password setting below is in its Settings window. With 1Password in front, click
**1Password** in the menu bar, then **Settings...**, or press Command-comma. The window lists
its sections (General, Security, Developer and more) down the left side.

**Get 1Password ready:**

1. Open 1Password and sign in to your existing account: scan the setup code that 1Password on
   another signed-in device shows, or enter your email, Secret Key and account password.
2. In **Settings > Security**, select **Touch ID**. SSH approvals and `op` then take a fingerprint
   instead of your account password.
3. In **Settings > General**, select **Keep 1Password in the menu bar** and **Start at login**.
   The SSH agent runs inside the app, so ssh and commit signing stop working whenever 1Password
   is not running.
4. In **Settings > Developer**, select **Use the SSH Agent**. When it asks, also select
   **Display key names when authorizing connections**, so each approval prompt names the key.
5. 1Password then shows an `IdentityAgent` snippet for `~/.ssh/config`. Do not copy it anywhere:
   1Password never edits that file itself, and `home/.ssh/config` already contains that line.
6. Still in **Settings > Developer**, leave the SSH agent's two advanced menus on their defaults:
   **Ask approval for each new** set to **application**, and **Remember key approval** set to
   **until 1Password locks**.
7. Still in **Settings > Developer**, select **Integrate with 1Password CLI**. Neither this nor
   the SSH agent is on in a fresh install, and `op read` below depends on it.
8. Check that `op` reaches the app:

   ```bash
   op vault list
   ```

   **Expected output:** a Touch ID prompt, then your vault names. If it prints
   `No accounts configured for use with 1Password CLI`, see
   [`op` Says "No Accounts Configured"](#op-says-no-accounts-configured).

**Create this Mac's key:**

9. In 1Password, choose **New Item > SSH Key > Add Private Key > Generate New Key**, with key type
   **Ed25519**. Title it with this machine's name (for example `mbp`) and save it in the same
   vault as your existing SSH keys - the agent only offers keys from the vaults it is configured
   for. That vault is `Personal` on an individual account.
10. Save its public half where `home/.ssh/config` and the git signing config look for it on
    every Mac:

    ```bash
    op read "op://Personal/mbp/public key" > ~/.ssh/device_ed25519.pub
    ```

    Replace `Personal` with the vault and `mbp` with the item's title. The file holds only the
    public key - the private key never leaves 1Password.
11. Verify the fingerprint of the file you just wrote:

    ```bash
    ssh-keygen -lf ~/.ssh/device_ed25519.pub
    SSH_AUTH_SOCK=~/Library/Group\ Containers/2BUA8C4S2C.com.1password/t/agent.sock ssh-add -l
    ```

    The first command prints one line, `256 SHA256:... (ED25519)`. That `SHA256:` value must
    match both:
    - the **fingerprint** field on the new item in 1Password, and
    - the line of the second command's output that shows the item's title (for example `mbp`).

    The second command lists every key the agent offers, so its other lines are your older keys,
    including the old Mac's. They do not match the new key, and are not supposed to. The same
    goes for any `ssh-add -l` you ran before creating the key: it could only show the older keys.
    If the new key's two comparisons differ, the file came from another item: check the vault
    and title in step 10 and run it again.

**Register it:**

Which key goes where: everything below uses only the public half of this Mac's new key - the one
line in `~/.ssh/device_ed25519.pub` from step 10, starting `ssh-ed25519 AAAA`. It is safe to paste
anywhere. The private half never leaves 1Password and you never copy it: if 1Password ever shows
you a private key field, leave it alone. The old Mac's key also stays where it is until you retire
it in [Retire the Old Mac](#retire-the-old-mac).

| Where | What goes there | How |
| --- | --- | --- |
| GitHub, as an Authentication Key | this Mac's public key | Paste into a web form |
| GitHub, as a Signing Key | the same public key, again | Paste into the same form a second time |
| Private hosts in `~/.ssh/config.local` | this Mac's public key | One command each appends it; nothing to paste |
| `winserv`, `win-core-infra` | nothing | Tailscale handles the login; you only accept their host keys (above) |

12. Copy the public key to the clipboard, and look at it:

    ```bash
    pbcopy < ~/.ssh/device_ed25519.pub
    cat ~/.ssh/device_ed25519.pub
    ```

    The second command shows what you copied: a single line starting `ssh-ed25519 AAAA`.
13. Add it to GitHub as an **Authentication Key**, which lets this Mac push and pull over SSH. In
    a browser signed in to github.com:
    1. Click your profile picture (top right), then **Settings**.
    2. In the left sidebar, under **Access**, click **SSH and GPG keys**.
    3. Click **New SSH key**.
    4. **Title**: this machine's name (for example `mbp`).
    5. **Key type**: leave it on **Authentication Key**.
    6. **Key**: click in the box and paste (Command-V). It shows the `ssh-ed25519 AAAA...` line.
    7. Click **Add SSH key**. GitHub may ask you to confirm with your password or passkey.
14. Add the same key again as a **Signing Key**, which makes GitHub show your signed commits as
    **Verified**. On the same page, click **New SSH key** again, use the same title, open the
    **Key type** dropdown and choose **Signing Key**, paste the same line (rerun the `pbcopy`
    command if the clipboard has changed), and click **Add SSH key**.
15. Check that the **SSH and GPG keys** page now lists the new key twice: once under
    **Authentication keys** and once under **Signing keys**, each with the same `SHA256:...`
    fingerprint you verified in step 11. The old Mac's entries stay there too for now.
16. Restore your private hosts, if you keep any. Hosts that should not be named in this public
    repo live in `~/.ssh/config.local`, which `home/.ssh/config` includes and ssh skips when it
    does not exist. Nothing in this repo creates, changes or deletes it. Its master copy is a
    1Password Secure Note titled `SSH config.local` in the Personal vault, with the file's
    contents as the note's text. Restore it with the same `op read` as step 10:

    ```bash
    op read "op://Personal/SSH config.local/notesPlain" > ~/.ssh/config.local && chmod 600 ~/.ssh/config.local
    ```

    Each host there is an ordinary `Host` block; the 1Password agent and the no-forwarding
    default come from `home/.ssh/config`, so a host needs only its own name, user and key:

    ```
    Host example
        HostName host.example.com
        User you
        IdentityFile ~/.ssh/device_ed25519.pub
    ```

    No such note yet, for your first private host: create the file by hand, then in 1Password
    click **New Item > Secure Note**, title it `SSH config.local`, choose the Personal vault, and
    paste the file's contents (`pbcopy < ~/.ssh/config.local`) into the note. Whenever you add or
    retire a private host later, change both the note and `~/.ssh/config.local` on every Mac: the
    note is only what the next new Mac restores, and nothing syncs the two. Then append this
    Mac's public key to `~/.ssh/authorized_keys` on each of those hosts that logs in by key.
    There is nothing to paste: the `<` at the end feeds this Mac's `~/.ssh/device_ed25519.pub`
    into the command, which adds it as a new line in that host's list of allowed keys. Replace `<host>` with the name from your `Host` line:

    ```bash
    ssh <host> 'cat >> ~/.ssh/authorized_keys' < ~/.ssh/device_ed25519.pub
    ```

    1Password asks you to approve; approve it. The login works even though the host does not
    know the new key yet, because 1Password also offers the agent's other keys, including the old
    one the host already accepts. Run it once per host only: a second run appends a duplicate
    line. Check it landed:

    ```bash
    ssh <host> 'tail -1 ~/.ssh/authorized_keys'; cat ~/.ssh/device_ed25519.pub
    ```

    **Expected output:** the same `ssh-ed25519 AAAA...` line twice - first the host's last
    allowed key, then your file.
17. Nothing to run for commit signing: `home.nix` already signs with
    `~/.ssh/device_ed25519.pub`, and only in the folders listed in `signedRepoDirs` - see
    [Choosing Which Repos Are Signed](#choosing-which-repos-are-signed). Do not set
    `commit.gpgsign true` globally or in `~/.gitconfig.local`: that would sign every commit on the
    Mac, including the ones agents make unattended, and each would wait on 1Password. A Mac
    that followed the old version of this step already has it there; remove it with
    `git config --file ~/.gitconfig.local --unset commit.gpgsign`. The old `user.signingkey`
    line in that file is now redundant too, since `home.nix` sets it.

**What it does:**
- `home/.ssh/config` offers `~/.ssh/device_ed25519.pub` for `github.com`, and your
  `~/.ssh/config.local` for the private hosts it names, so the 1Password agent signs with exactly
  this Mac's key
- `home.nix` points git's SSH signing at 1Password's `op-ssh-sign` and at the same key file. A
  commit in a signed folder fails until that file exists, so finish this step before you commit
  in `~/dotfiles`

Check it, with `IdentitiesOnly=yes` so ssh offers only this Mac's key - without it the agent
also offers your other keys, and an older key GitHub or a private host still accepts would let the
check pass even if steps 13 and 16 were skipped:

```bash
ssh -o IdentitiesOnly=yes -T git@github.com
ssh -o IdentitiesOnly=yes <host> true
```

**Expected output:** a 1Password prompt, then GitHub greeting you by username, and each private
host's login exiting without an error. `Permission denied (publickey)` means that service does not have
the key yet - or, for GitHub, has it only as a Signing Key. Then check signing from the repo:

```bash
git -C ~/dotfiles config --show-origin --get commit.gpgsign
```

**Expected output:** `true`, from a `hm_signed.gitconfig` file in `/nix/store`. Your next commit
in `~/dotfiles` asks 1Password to sign, and GitHub marks it **Verified** once pushed.

### Step 7: Finish First-Run App Setup

Some apps the switch installs need a permission or a sign-in that only you can give, the first
time you open them, and a few macOS settings are outside what nix-darwin can set. Nothing here is
copied from another Mac: each service gets a fresh sign-in from this one. Have your phone at hand
for two-factor codes and sign-in approvals, and keep 1Password unlocked, since most passwords
come from it.

#### Sign In to the GitHub CLI

`gh` is GitHub's command-line tool. Git also uses it to log in to GitHub over HTTPS. Sign it in
fresh on this Mac rather than copying a token from another machine:

```bash
gh auth login
```

Answer its questions:

1. **Where do you use GitHub?** Choose **GitHub.com**.
2. **What is your preferred protocol for Git operations on this host?** Choose **HTTPS**, for the
   reasons below these steps.
3. If it asks **Authenticate Git with your GitHub credentials?**, choose **Yes**. That makes
   `gh auth git-credential` git's credential helper, so `git push` and `git pull` over HTTPS
   never ask for a token. On a Mac set up from this repo it usually skips the question: gh does
   not ask when it finds itself already set as the helper, and `home.nix` declares it, as
   README.md explains.
4. **How would you like to authenticate GitHub CLI?** Choose **Login with a web browser**.
5. gh prints a one-time code such as `ABCD-1234`. Press Enter, paste the code in the browser
   page that opens, and click **Authorize**.

**Why HTTPS and not SSH for Git:** both work. They differ in what has to be awake when git talks
to GitHub.
- With HTTPS, git asks gh for your login, and gh answers silently from the macOS Keychain. Pushes
  and pulls never wait on a 1Password or Touch ID approval, so agents running unattended can
  push their branches while you are away.
- With SSH, the 1Password agent asks you to approve each new app that uses the key, and the
  approvals reset whenever 1Password locks. An unattended agent's push stalls on a prompt nobody
  sees.
- This Mac's SSH key from Step 6 still matters: it signs commits in the folders listed in
  `signedRepoDirs` and logs in to your private hosts. The Authentication Key you added to GitHub is
  harmless to keep, and it is there if you ever want SSH for Git.
- A repo cloned with an `https://` address, like `~/dotfiles`, uses HTTPS either way. A repo
  cloned with `git@github.com:` uses SSH. `git remote -v` shows which one a repo has.

If you chose SSH and want to switch, set the protocol gh uses for new clones:

```bash
gh config set git_protocol https
```

Elsewhere you may see `gh auth setup-git` as the second half of that switch. It writes the
credential helper into the global git config, which here is a read-only link into the Nix store,
and `home.nix` already declares the same helper, so it is not needed.

Check it:

```bash
gh auth status
git config --global --get-regexp 'credential.*github.com.*helper'
```

**Expected output:** `Logged in to github.com account ...` and `Git operations protocol: https`
from the first command. The second prints a line ending in `gh auth git-credential`, which proves
git asks gh for your login.

#### Sign In to Claude Code

The switch installed Claude Code and linked its settings file from this repo. Start it once from
a terminal:

```bash
claude
```

1. Pick a color theme if it asks.
2. Choose to log in with your Claude account. A browser window opens; approve it, then return to
   the terminal.
3. If it offers to change or fix the settings file, decline: that file is managed in this repo.
4. Type `/exit` to leave.

#### Set Up the Browsers

Sign in to each browser's sync, so bookmarks, history and settings arrive from your other
devices, and connect 1Password to it.

**Firefox:**

1. Open Firefox. Click the menu button (three lines, top right), then **Sign in**.
2. Enter your Mozilla account email and password, then approve the sign-in code it emails you.
3. Choose what to sync and click **Save changes**. Leave passwords off; 1Password handles
   those.

**Brave:**

1. On a device already in your Sync chain, open **Brave > Settings > Sync > View sync code**.
2. On this Mac, open **Brave > Settings > Sync > I have a sync code**, then scan or type it.

**1Password in each browser:**

1. Install **1Password - Password Manager** if sync did not bring it: from addons.mozilla.org
   in Firefox, and from the Chrome Web Store in Brave.
2. In the 1Password app, open **Settings > Browser** and select
   **Connect with 1Password in the browser**.
3. Click the 1Password icon in the browser's toolbar. It should show your vault after a Touch ID
   prompt, without asking for your Secret Key.
4. If it does not connect, quit 1Password from its menu bar icon, quit the browser, open
   1Password, then open the browser.

After that, click the 1Password icon in a password field, or press Command-backslash, to fill
it.

#### Set Software Update

The switch already turns off automatic macOS installs: a surprise overnight restart would end
agent sessions running unattended. nix-darwin cannot set the other options, so set them once by
hand. Open **System Settings > General > Software Update**, click the info button next to
**Automatic updates**, and set:

- **Download new updates when available**: on.
- **Install macOS updates**: off. Install these yourself when nothing is running.
- **Install application updates from the App Store**: on.
- **Install Security Responses and system files**: on. These small urgent fixes rarely need a
  restart.

Click **Done**.

#### Turn On Remote Login

Remote Login is the Mac's SSH server. Turning it on lets SSHHIP on your iPhone and iPad open a
terminal on this Mac over Tailscale and attach to the herdr session there, the same way you reach
`winserv`. Three things happen: the Mac starts accepting SSH connections, each device gets its own
key, and the Mac is told to trust those keys. Allow about 10 minutes per device.

**What is copied where.** Each iPhone or iPad has its own SSH key, made inside SSHHIP. Like this
Mac's key in Step 6, it has two halves:

- The **private** half lives in that device's Secure Enclave (the chip that also guards Face ID).
  It cannot be copied or exported, even by you, so there is nothing to protect by hand.
- The **public** half is one line of text starting `ecdsa-sha2-nistp256 AAAA`. It is safe to
  share. You copy it **from** the device **to** this Mac, into `~/.ssh/authorized_keys` in your
  home folder.

`authorized_keys` is the Mac's guest list: one public key per line, one line per device. When
SSHHIP connects, the Mac checks that the device holds the private half matching a line on the
list, and lets it in without a password. This is the opposite direction from Step 6: there you
copied this Mac's public key **out** to GitHub and your private hosts so the Mac can log in to them. Here
the iPhone's and iPad's public keys come **in** to the Mac so they can log in to it. The
1Password key from Step 6 is not involved.

Why `winserv` did not need this: it uses Tailscale SSH, which logs SSHHIP in by your Tailscale
identity with no key (SSHHIP's **Automatic** authentication). Tailscale's Mac app does not include
the Tailscale SSH server, so this Mac uses its own SSH server and ordinary keys.

**1. On the Mac: turn on Remote Login.**

1. Open **System Settings > General > Sharing** and turn on **Remote Login**.
2. Click its info button. Set **Allow access for** to **Only these users**, and check that only
   your account is listed.
3. Leave **Allow full disk access for remote users** off, then click **Done**.

**2. On the iPhone, in SSHHIP: add the host and make the device's key.**

1. Make sure the Tailscale app shows **Connected**.
2. On SSHHIP's home screen, tap **+** to add a host: **Hostname** is this Mac's Tailscale name (or
   its Tailscale address if the name does not resolve), **Port** `22`, **User** is your macOS
   username, transport **SSH** or **Automatic** (the Mac has no Mosh, so Automatic falls back to
   SSH), and **Startup** set to **Plain Shell** for now.
3. SSHHIP has no separate keys section: keys are made from the host's **authentication** setting.
   Choose the **Secure Enclave** option and **generate a Secure Enclave key** there, naming it
   after the device, for example `iphone`.
4. Use the key's option to **copy its public key** (or share it). Never copy anything labelled
   private; for a Secure Enclave key there is none to copy.

**3. Put the public key on the Mac's guest list.** There are two ways; pick one.

**Way A (recommended, no Universal Clipboard): paste it on the phone, inside a one-time password
login.** The key is already on the iPhone's clipboard from part 2, and you paste it into a
terminal session on the Mac that you open from the same iPhone.

1. The key is not on the Mac's list yet, so the first connection needs your password. In the
   host's authentication setting, switch to **Password** for this one connection (the Secure
   Enclave key stays saved on the device) and enter your Mac login password (the one you use to
   unlock the Mac).
2. Connect. The first time, SSHHIP shows the Mac's host key and asks you to trust it: accept. You
   land at the Mac's prompt.
3. Type the first part of this command, **paste** (from SSHHIP's Command Dial or a long press)
   between the single quotes in place of `PASTE-THE-PUBLIC-KEY-HERE`, type the rest, and press
   Return:

   ```bash
   mkdir -p ~/.ssh && chmod 700 ~/.ssh && echo 'PASTE-THE-PUBLIC-KEY-HERE' >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys
   ```

   It makes the `.ssh` folder if needed, adds your pasted line to the end of the guest list, and
   sets the permissions SSH insists on (it ignores the file if others could edit it).
4. Check it: `tail -1 ~/.ssh/authorized_keys` should print one line starting
   `ecdsa-sha2-nistp256 AAAA`. Then type `exit`.

**Way B: Universal Clipboard, pasting on the Mac itself.**

Universal Clipboard is an Apple feature that shares the copy-and-paste clipboard between your
nearby Apple devices. Copy something on the iPhone, and for a short while it is also on the Mac's
clipboard: press Command-V on the Mac and it pastes. There is nothing to install. It works when:

- both devices are signed in to the same Apple Account,
- both have Bluetooth and Wi-Fi on and are near each other, and
- Handoff is on (it is by default). To check on the iPhone or iPad, open **Settings > General >
  AirPlay & Continuity** (or **AirPlay & Handoff**) **> Handoff**. On the Mac, open **System
  Settings > General > AirDrop & Continuity** (or **AirDrop & Handoff**) and check **Allow Handoff
  between this Mac and your iCloud devices**.

The copied item only stays briefly, and copying anything else on either device replaces it, so go
to the Mac straight away after part 2. In a terminal on the Mac, first run `pbpaste` on its own:
it prints whatever is on the Mac's clipboard, and it should show one line starting
`ecdsa-sha2-nistp256 AAAA`. If it shows something else, copy the key again. Then run:

```bash
mkdir -p ~/.ssh && chmod 700 ~/.ssh
pbpaste >> ~/.ssh/authorized_keys && echo >> ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys
```

That appends the clipboard line to the guest list, adds a line break after it, and sets the
permissions.

**4. In SSHHIP: finish the host and test.**

1. Edit the host: switch authentication back to the **Secure Enclave** key from part 2 and remove
   any saved password.
2. Startup: the options are **Plain Shell**, **Tmux**, **Herdr TUI** and **Herdr App**. Keep
   **Plain Shell** until herdr runs on this Mac, then switch to one of the herdr options.
3. Connect. You should land at the Mac's prompt **without** a password question. If it asks
   for a password, the key is not on the list yet: repeat part 3.

**5. Repeat parts 2 to 4 on the iPad.** The iPad makes its own Secure Enclave key (name it
`ipad`), so the Mac ends up with two lines, one per device. Then check on the Mac:

```bash
ssh-keygen -lf ~/.ssh/authorized_keys
```

You should see exactly one line per device (two in total), each starting `256 SHA256:` and ending
`(ECDSA)`. An error or a line you do not recognize means something extra got pasted; find out what
before editing the file.

#### Karabiner-Elements and AeroSpace

AeroSpace is a tiling window manager, and Karabiner-Elements remaps the keyboard. Both need macOS
approvals the first time they run, because they act on other apps' windows and on the keyboard
below the app level.

First, set the macOS window settings AeroSpace expects, in **System Settings > Desktop & Dock**:

1. Under **Mission Control**, turn off **Displays have separate Spaces**. AeroSpace manages its
   own workspaces, and per-display Spaces confuse it. This takes effect after you log out and
   back in.
2. Under **Mission Control**, turn on **Group windows by application**.
3. Under **Windows**, turn off **Drag windows to screen edges to tile** and
   **Drag windows to menu bar to fill screen**, so macOS's own tiling does not fight AeroSpace.

Then open the apps:

1. Open Karabiner-Elements and allow its background services when it asks. They keep the
   remapping running.
2. Approve its driver extension: **System Settings > Privacy & Security** shows that system
   software was blocked. Click **Allow** and enter your password.
3. Turn on Input Monitoring for the Karabiner items it lists when it asks.
4. If **System Settings > General > Login Items & Extensions** lists
   **Karabiner-Elements Privileged Daemons v3** under background app activity, turn it on.
   Karabiner-Elements shows green checks once everything is approved.
5. Open AeroSpace. Grant Accessibility to both AeroSpace and Karabiner-Elements in
   **System Settings > Privacy & Security > Accessibility**. AeroSpace needs it to move other
   apps' windows.

#### Sign In to the Remaining Apps

Sign in to the other apps as you first open them, such as chat and meeting apps. On first launch
macOS may ask whether to open an app downloaded from the internet, and some apps ask for the
microphone, camera or screen in **System Settings > Privacy & Security**. Grant only what each
app needs.

If an app you expected is missing, add it to `configuration-darwin.nix` and run `./rebuild.sh`
rather than installing it with `brew install`: the next switch removes any Homebrew package the
config does not list.

---

## Migrating From an Existing Mac

This wraps [macOS Setup](#macos-setup) for moving to a new Mac with a clean install instead of
Migration Assistant: nothing is copied from the old Mac, and this repo rebuilds the setup. Keep the
old Mac working until the new one has covered your daily work for a few days.

### Before You Start, on the Old Mac

1. Push any change to this repo that exists only on the old Mac. The new Mac clones from GitHub:

   ```bash
   git -C ~/dotfiles status
   ```
2. List what is installed, and add anything you want to keep to `configuration-darwin.nix` or
   `home.nix` first. Anything not declared there does not exist on the new Mac:

   ```bash
   brew leaves
   brew list --cask
   ```
3. Note the fingerprint of the old Mac's SSH key, so you can find and retire it later:

   ```bash
   ssh-keygen -lf ~/.ssh/device_ed25519.pub
   ```

   A Mac set up before per-machine keys may use another key; read its name and fingerprint from
   the SSH Key item in 1Password instead.
4. Make sure you can sign in to 1Password on the new Mac: have your Secret Key (it is on your
   Emergency Kit) and account password, or another signed-in device to scan a setup code.
5. Copy anything that lives only on the old Mac's disk, such as unpushed branches and files
   outside iCloud.
6. If the old Mac has a `~/.ssh/config.local`, check that the `SSH config.local` Secure Note in
   1Password holds the same hosts; the new Mac restores the note, not the file. Creating and
   restoring that note is step 16 of
   [Step 6](#step-6-set-up-this-macs-ssh-key).
7. Run a Time Machine backup.

### In macOS Setup Assistant

These are the screens a new Mac shows the first time it starts. They decide your username and
what comes over from the old Mac, so they matter more than they look.

1. On **Create a Mac Account**, the full name can be anything, but the account name must be the
   username `flake.nix` sets (`user = "jwiv"`), or plan to change that line in Step 2. macOS
   fills the account name in from the full name, and you can edit it. It becomes your home
   folder, and renaming it later is painful, so check it before you click **Continue**.
2. When it offers to transfer information from another Mac, a Time Machine backup or a PC, choose
   **Not Now**. Migration Assistant copies years of settings, caches and stray apps; this repo
   rebuilds what matters instead.
3. Sign in with the same Apple Account as your phone, so iCloud Drive, Messages and Universal
   Clipboard work.
4. Leave FileVault disk encryption on. Let your iCloud account unlock the disk, or save the
   recovery key in 1Password.
5. Install any pending macOS updates in **System Settings > General > Software Update**,
   restarting as many times as it needs. A new Mac often ships a version or two behind, and
   updating first keeps a restart from interrupting the long bootstrap.

### Set Up the New Mac

Follow [macOS Setup](#macos-setup) from
[Step 0](#step-0-before-you-start-on-a-fresh-mac) through
[Step 7](#step-7-finish-first-run-app-setup). In Step 6 the agent still offers the old Mac's
key next to the new one until you retire it; step 11 there says which fingerprint has to match.

### Retire the Old Mac

Once the new Mac has covered everything for a few days. The goal is that nothing depends on the
old Mac, every account forgets it, its key and credentials stop working, and its disk is erased.
Work through the three parts in order: the last part ends your access to the old Mac.

#### Save What Only the Old Mac Has

1. Check that browser sync is on, and that bookmarks and settings arrive on the new Mac. In
   Firefox, the menu button shows your account name and **Syncing**. In Brave,
   **Settings > Sync** lists both Macs. Anything not synced is lost when you erase.
2. Run one last Time Machine backup: connect the backup drive, then click the Time Machine icon in
   the menu bar and choose **Back Up Now**, or use **System Settings > General > Time Machine**.
   Wait for it to finish. It is the safety net if something turns out to be missing. Keep the
   drive's encryption password in 1Password.

#### Cut the Old Mac's Access

1. Retire the old SSH key, using the fingerprint you noted. Do this only after Step 6's checks
   passed on the new Mac, and only if no other machine still uses that key; otherwise keep it
   until that machine has its own per-machine key.
   1. On github.com, click your profile picture, then **Settings > SSH and GPG keys**. Delete the
      old key's entry under **Authentication keys** and its entry under **Signing keys**.
   2. Remove its line from `~/.ssh/authorized_keys` on each private host and on any other server you
      added it to.
   3. Delete its SSH Key item from 1Password.
2. Revoke the old Mac's GitHub CLI credentials:
   1. Run `gh auth logout` on the old Mac.
   2. If it used a personal access token, delete that token on github.com under
      **Settings > Developer settings > Personal access tokens**.
   3. Do not revoke **GitHub CLI** under **Settings > Applications > Authorized OAuth Apps**:
      that signs out the new Mac too.
3. Unpair Bluetooth devices, such as a keyboard, mouse or headphones: on the old Mac, open
   **System Settings > Bluetooth**, click the info button next to each device, and choose
   **Forget This Device**. Then pair them with the new Mac. A device still paired with the old
   Mac may keep reconnecting to it.
4. Remove the old Mac from Tailscale: in the Tailscale admin console, open **Machines**, click the
   menu next to the old Mac, and choose **Remove**.
5. Remove the old Mac from 1Password:
   1. On the old Mac, open **1Password > Settings > Accounts**, select your account, and choose
      **Sign Out**.
   2. On 1Password.com, click your name, choose **Manage Devices**, and deauthorize the old Mac.

#### Erase

1. Sign out of iCloud on the old Mac: open **System Settings**, click your name at the top of the
   sidebar, choose **Sign Out**, and turn off Find My when asked. This clears Activation Lock,
   without which the next owner cannot use the Mac, and removes the Mac from your Apple Account's
   devices. Check the device list at account.apple.com.
2. Erase it in **System Settings > General > Transfer or Reset > Erase All Content and Settings**.
   This wipes the disk and leaves the Mac at the setup screen, ready for its next owner.
3. A few weeks later, once nothing has turned out to be missing, delete the old Mac's backups from
   the Time Machine drive in Finder. They hold old secrets you no longer need.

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

### Shell Shortcuts

The shell tools are declared in `home.nix` (`programs.fzf`, `programs.zoxide`, `programs.eza`,
`programs.bat` and `programs.delta`). Open a new terminal after the switch that first installs them.

| Keys or command | What it does |
|-----------------|--------------|
| `Ctrl-T` | Fuzzy-pick a file or directory below the current one and insert its path; the preview shows the file through bat or the directory as an eza tree |
| `Alt-C` | Fuzzy-pick a directory below the current one and `cd` into it, with an eza tree preview |
| `Ctrl-R` | Fuzzy-search shell history |
| `vim **<Tab>` | Fuzzy-complete a path in any command; `cd **<Tab>` offers only directories |
| `z <part of a path>` | Jump to the best-ranked directory you have visited that matches, by how often and how recently; `zi` picks from the matches with fzf |
| `ls`, `ll`, `la`, `lt`, `lla` | eza with icons and git status: plain, long, all, tree, long with all |
| `bat <file>` | `cat` with syntax highlighting and line numbers |
| `git diff`, `show`, `log -p`, `blame` | Paged through delta, with line numbers and word-level highlighting; `n` and `N` jump between files |

Ctrl-T, Alt-C and `**` list files through `fd`, so hidden files are included and anything
`.gitignore` excludes is left out. `z` only knows directories you have `cd`'d into since zoxide was
installed, so it gets useful after a day of normal use. `cd` itself is unchanged.

**Alt-C needs Option to act as Alt.** Ghostty does that by default on the U.S. and U.S.
International keyboard layouts. On any other layout Option-C types a character such as `ç`
instead, because the Ghostty config here leaves `macos-option-as-alt` unset; press `Esc` and then
`c`, which zsh reads as Alt-C.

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

### Switching the Look

A look pairs a Ghostty theme with a prompt theme under one name, `<ghostty theme>-<prompt
theme>`, where `rpm` is Rose Pine Moon:

| Look | Ghostty theme | Prompt theme |
| --- | --- | --- |
| `cyan-night-cyan` | Cyan Night | `cyan` |
| `cyan-night-rpm` | Cyan Night | `rose-pine-moon` |
| `cyan-slate-cyan` | Cyan Slate | `cyan` |
| `cyan-slate-rpm` | Cyan Slate | `rose-pine-moon` |
| `cyan-deep-cyan` | Cyan Deep | `cyan` |
| `cyan-deep-rpm` | Cyan Deep | `rose-pine-moon` |
| `rpm-rpm` (default) | Rose Pine Moon | `rose-pine-moon` |

Switch with:

```bash
look cyan-slate-rpm
```

then press `cmd+shift+,` in Ghostty to reload its config; `look` prints that reminder. Run
`look` with no argument to print the current look and the list. Tab completes the names, and
an unknown name is rejected with the list.

**What it does:**
- Runs `prompt-theme <prompt theme>`, so the next prompt is already in the new theme and new
  shells start in it (see [Switching the Prompt Theme](#switching-the-prompt-theme))
- Writes `theme = <ghostty theme>` to `~/.local/state/ghostty/look.conf`, an untracked file
  `home/.config/ghostty/config` includes after its own `theme` line, so it wins over that line
  and the tracked config never changes
- With no `look.conf`, Ghostty uses the tracked `theme = "Rose Pine Moon"`, which is `rpm-rpm`

The Ghostty theme applies to every Ghostty window once reloaded; the prompt changes in the shell
you ran `look` in and in new shells, and other open shells keep theirs until you run `look` or
`prompt-theme` in them. Neovim and herdr keep their rose-pine colors.

`look` shadows macOS's `/usr/bin/look` dictionary search in zsh; run `command look` for that.

The looks are listed once, at the top of `lib/look.zsh`; Cyan Night, Cyan Slate and Cyan Deep
are files in `home/.config/ghostty/themes`.

### Switching the Ghostty Theme

For a Ghostty theme no look names, set it directly. The repo carries coolnight, from
[josean-dev/dev-environment-files](https://github.com/josean-dev/dev-environment-files), in
`home/.config/ghostty/themes/coolnight`, and any of Ghostty's built-in themes works the same way.
Ghostty loads custom themes from `~/.config/ghostty/themes`, which is that directory, so no
rebuild is needed.

Switching changes only Ghostty: Neovim and herdr keep their rose-pine colors.

1. In `home/.config/ghostty/config`, change the theme line to:

   ```
   theme = coolnight
   ```

2. Delete `~/.local/state/ghostty/look.conf` if it exists: a look chosen with `look` overrides
   this line.

3. Reload Ghostty's config with `cmd+shift+,`.

To switch back, restore `theme = "Rose Pine Moon"` and reload again.

### Switching the Prompt Theme

The starship prompt comes in two color themes with the same layout: `rose-pine-moon` (the
default, matching Ghostty and Neovim) and `cyan`. Switch the shell you are in, and every new
shell after it, with:

```bash
prompt-theme cyan
prompt-theme rose-pine-moon
```

The next prompt is already in the new theme; no rebuild and no new shell needed. Run
`prompt-theme` with no argument to print the current theme and the installed ones. Tab
completes the names.

**What it does:**
- Points `STARSHIP_CONFIG` at `~/.config/starship/<name>.toml` in the running shell
- Saves the name to `~/.local/state/prompt-theme`, which new shells read at startup
- Falls back to `rose-pine-moon` when nothing is saved, or the saved theme is no longer installed

Shells already open keep their own theme until you run `prompt-theme` in them too.

To change a theme's colors, or add one, edit `promptThemes` in `home.nix` - each entry is a
palette, and the shared layout is `starshipLayout` right below it - then run `./rebuild.sh`.
A new entry becomes a new `prompt-theme` name with no other change.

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
  "claude-code"
  "ghostty"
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

`home.nix` links `~/.config/herdr` as a whole directory and, under `~/.claude`, two tracked
files: `settings.json` and `CLAUDE.md` (which points at `home/AGENTS.md`). It also links
`~/.claude/skills/gnhf` into the installed gnhf npm package, which is outside this repo.
Everything else in `~/.claude` - `hooks/`, `projects/`, `history.jsonl` - is ordinary local
state that never reaches this repo. The herdr directory's runtime noise is gitignored, but the
linked files are tracked, so a tool editing one of them shows up as a change you never made.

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

### Ghostty Does Not Use Hack Nerd Font

Right after the first bootstrap, Ghostty can render in a fallback font instead of Hack Nerd Font
even though the switch installed it. Home Manager puts its fonts in `~/Library/Fonts/HomeManager`,
and an app that started before macOS registered them does not see them yet. Quit Ghostty and
open it again; if it still uses the fallback font, log out and back in.

Check that the font is there:

```bash
ls -R ~/Library/Fonts/HomeManager | grep -i hack
```

**Expected output:** a list of `HackNerdFont` font files.

### `op` Says "No Accounts Configured"

On macOS 27, `op` can print `No accounts configured for use with 1Password CLI` even with
**Integrate with 1Password CLI** turned on: macOS is blocking the terminal from reading data
the 1Password app shares.

1. Open **System Settings > Privacy & Security > Files & Folders**.
2. Select the terminal app you ran `op` in, such as Ghostty or Terminal.
3. Turn on the item that starts with **Data shared by 1Password**.
4. Quit and reopen that terminal, then run `op vault list` again.

If the item is not listed, run `op vault list` in that terminal and choose **Allow** when macOS
asks to access data from other apps, then check again. Repeat for each terminal you use. If the
error remains, check that 1Password is open and unlocked and that
**Integrate with 1Password CLI** is still selected in **Settings > Developer**.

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
