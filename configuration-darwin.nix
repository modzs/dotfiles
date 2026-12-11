{ user, hostName, ... }:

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
    # BetterSnapTool's keyboard shortcuts, all Hyper (Cmd+Ctrl+Opt+Shift,
    # modifiers 6912) plus the key named beside each keyCode:
    #   H/L/K/J left/right/top/bottom half   Return maximize   C center
    #   R restore (Backspace is not recordable)   Y/U/B/N quarters
    #   D/F/G thirds   E/T two-thirds   ] maximize on next display
    # Every other slot the app knows is written cleared (keyCode -1,
    # modifiers 0), so a shortcut set earlier in the app cannot survive.
    # The switch writes each top-level key with `defaults write`, so the
    # app's other keys (licence, window data) are left alone, and it works
    # before the app is installed. Quit the app before a switch that changes
    # these - see HOW-TO.md.
    CustomUserPreferences."com.hegenberg.BetterSnapTool" = {
      launchOnStartup = true;
      registeredHotkeys = let
        hyper = keyCode: { inherit keyCode; modifiers = 6912; };
        cleared = { keyCode = -1; modifiers = 0; };
      in {
        "0"   = hyper 36;  # Return
        "2"   = hyper 4;   # H
        "4"   = hyper 37;  # L
        "8"   = hyper 30;  # ]
        "10"  = hyper 15;  # R
        "11"  = hyper 16;  # Y
        "12"  = hyper 32;  # U
        "13"  = hyper 11;  # B
        "14"  = hyper 45;  # N
        "15"  = hyper 40;  # K
        "16"  = hyper 38;  # J
        "17"  = hyper 8;   # C
        "19"  = hyper 2;   # D
        "20"  = hyper 3;   # F
        "21"  = hyper 5;   # G
        "105" = hyper 14;  # E
        "106" = hyper 17;  # T
      } // builtins.listToAttrs (map (slot: { name = slot; value = cleared; }) [
        "1" "18" "100" "102" "104" "110" "111" "112" "113" "999"
        "2001" "2002" "2003" "2004" "2005" "2006" "2007" "2008" "5461"
      ]);
    };
    # Hyperkey (cask below): Caps Lock is Hyper (Cmd+Ctrl+Opt+Shift) while held
    # and Escape when tapped alone. Domain and key names come from the app's own
    # bundle (CFBundleIdentifier and the keys its Defaults class reads); nothing
    # here is from the app's UI labels. nix-darwin writes each key with its own
    # `defaults write`, so keys the app keeps for itself are left alone, and the
    # write works before Hyperkey is ever installed or launched. A running
    # Hyperkey reads these only at launch, so quit and reopen it after a change.
    CustomUserPreferences."com.knollsoft.Hyperkey" = {
      keyRemap = true;              # remap a physical key to Hyper...
      physicalKeycode = 57;         # ...namely Caps Lock (macOS virtual keycode kVK_CapsLock 0x39)
      hyperFlags = 1966080;         # 0x1E0000: Shift|Ctrl|Opt|Cmd event flags, the app's own default
      executeQuickHyperKey = true;  # a tap on its own sends a key...
      quickHyperKeycode = 53;       # ...namely Escape (macOS virtual keycode kVK_Escape 0x35)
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
  # Start Hyperkey at login. Hyperkey's own "Launch on login" checkbox registers
  # an SMAppService login item, which no preference can create, so a launchd
  # agent does it instead. If Hyperkey is not installed yet, `open` just fails.
  launchd.user.agents.hyperkey.serviceConfig = {
    ProgramArguments = [ "/usr/bin/open" "-g" "/Applications/Hyperkey.app" ];
    RunAtLoad = true;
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
      "hyperkey"  # Caps Lock as Hyper/Escape; settings in system.defaults above
      "tailscale-app"
      "halloy"  # GUI IRC client
      "rex-app"  # Superlogical's Rex terminal; the formula named `rex` is an unrelated Perl tool
    ];
  };
}
