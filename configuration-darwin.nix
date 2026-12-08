{ lib, user, hostName, ... }:

{
  # Determinate already manages the Nix daemon, so nix-darwin shouldn't.
  nix.enable = false;

  # Machine name. hostName/localHostName must be a DNS label; computerName is
  # the friendly name shown in Finder and Sharing. bootstrap.sh keeps them in
  # sync by rewriting the single `hostName` line in flake.nix.
  networking.hostName = hostName;
  networking.localHostName = hostName;
  networking.computerName = hostName;

  nixpkgs.config.allowUnfree = true;
  nixpkgs.hostPlatform = "aarch64-darwin";

  system.primaryUser = user;
  users.users.${user} = {
    home = "/Users/${user}";
  };
  system.stateVersion = 6;
  system.defaults = {
    NSGlobalDomain = {
      AppleInterfaceStyle = "Dark";
      KeyRepeat = 2;          # fast key repeat
      InitialKeyRepeat = 15;  # short delay before repeat
      _HIHideMenuBar = false;  # keep the menu bar visible on the desktop
      AppleShowAllExtensions = false;  # Finder hides known filename extensions
    };
    dock.autohide = true;
    dock.tilesize = 16;         # smallest Dock icons
    dock.magnification = true;  # icons grow under the pointer...
    dock.largesize = 128;       # ...to the largest magnified size
    # The whole Dock app list, in order. nix-darwin replaces the Dock with
    # exactly this, so hand edits are reset on the next switch; edit here.
    dock.persistent-apps = [
      "/Applications/Firefox.app"
      "/Applications/Brave Origin.app"
      "/Applications/Halloy.app"
    ];
    # The folders after the Dock divider, replaced the same way.
    dock.persistent-others = [
      {
        folder = {
          path = "/Users/${user}/Downloads";
          arrangement = "date-added";  # newest download first
          displayas = "stack";         # icon previews the files inside
          showas = "fan";              # click fans the files out
        };
      }
    ];
    finder.FXPreferredViewStyle = "Nlsv";  # list view by default
    finder.CreateDesktop = false;          # clean desktop
    finder.NewWindowTarget = "Computer";   # new windows open on Computer
    # Records the "Hard disks" desktop checkbox; no visible effect while
    # CreateDesktop = false hides all desktop icons.
    finder.ShowHardDrivesOnDesktop = true;
    # Finder settings with no typed nix-darwin option.
    CustomUserPreferences."com.apple.finder" = {
      ShowRecentTags = false;  # no Recent Tags section in the sidebar
    };
    # Thunderbird's privacy settings, as enterprise policies in the user's own
    # preferences. They are written before Homebrew installs the app, so they
    # hold from its first start, in every profile, and no profile file is
    # managed here. Locked: change them here, not in Thunderbird.
    # App updates and the add-on blocklist are deliberately left alone.
    # Known gap: no policy can set datareporting.usage.uploadEnabled, so it
    # stays on. Nothing in Thunderbird 153.8 acts on it; a later version could.
    CustomUserPreferences."org.mozilla.thunderbird" = {
      EnterprisePoliciesEnabled = true;  # without this, Thunderbird ignores the rest
      # Usage and health reports, and with them the built-in Thundermail
      # add-on's contact with Sentry. Sets datareporting.healthreport.uploadEnabled,
      # datareporting.policy.dataSubmissionEnabled and toolkit.telemetry.archive.enabled.
      DisableTelemetry = true;
      Preferences = lib.mapAttrs (_: Value: { inherit Value; Status = "locked"; }) {
        "mail.inappnotifications.enabled" = false;  # donation and news notices
        "mailnews.start_page.enabled" = false;      # online start page
        "browser.region.update.enabled" = false;    # country lookup...
        "browser.region.network.url" = "";          # ...and its address
        "extensions.getAddons.cache.enabled" = false;  # add-on metadata
        "extensions.htmlaboutaddons.recommendations.enabled" = false;
        # Account setup must not send the full address to the mail domain's servers.
        "mailnews.auto_config.fetchFromISP.sendEmailAddress" = false;
        "mailnews.auto_config.fetchFromExchange.enabled" = false;
        "mail.chat.enabled" = false;
        "mail.cloud_files.enabled" = false;
        "mailnews.message_display.disable_remote_image" = true;  # block remote images
      };
    };
    trackpad.Clicking = true;              # tap to click
    # Full macOS upgrades wait for me. The pinned nix-darwin has no option for
    # Background Security Responses / critical updates, so those keep their
    # System Settings value.
    SoftwareUpdate.AutomaticallyInstallMacOSUpdates = false;
  };
  # The firewall baseline: on, invisible to probes, and signed software -
  # built-in and downloaded - may accept incoming connections without a prompt.
  networking.applicationFirewall = {
    enable = true;
    enableStealthMode = true;
    allowSigned = true;
    allowSignedApp = true;
  };
  nix-homebrew = {
    enable = true;
    inherit user;
  };
  homebrew = {
    enable = true;
    onActivation.cleanup = "zap";  # remove anything not listed here
    onActivation.autoUpdate = true;
    onActivation.upgrade = true;   # upgrade already-installed formulae and casks on every switch
    onActivation.extraFlags = [ "--force" ];
    # Node is deliberately absent from `brews`. It comes from nixpkgs via
    # home.nix, which pins it through flake.lock and - because a Nix node's npm
    # prefix lives in $HOME rather than /opt/homebrew - keeps the npm-installed
    # agent CLIs outside the tree the zap above manages. See README.
    taps = [ ];
    brews = [
      "herdr"
      "gh"
      "treehouse"  # git worktree pools the agent supervisor checks task worktrees out of
    ];
    casks = [
      "claude-code"
      "ghostty"
      "1password"
      "1password-cli"
      "firefox"
      "brave-origin"
      "the-unarchiver"
      "vlc"
      "opensuperwhisper"
      "zoom"
      "protonvpn"
      "thinkorswim"
      "discord"
      "keymapp"
      "tailscale-app"
      "halloy"  # GUI IRC client
      # Removing this line makes the zap cleanup move ~/Library/Thunderbird -
      # local mail, settings, sign-in and PGP keys - to the Trash. Copy that
      # folder first, also before switching to `thunderbird`. See HOW-TO.md.
      "thunderbird@esr"
      "rex-app"  # Superlogical's Rex terminal; the formula named `rex` is an unrelated Perl tool
    ];
  };
}
