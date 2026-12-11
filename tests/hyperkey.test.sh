#!/usr/bin/env bash
# Behaviour tests for the Hyperkey setup configuration-darwin.nix declares.
#
# Nothing here reads configuration-darwin.nix as text. nix evaluates the real
# darwin configuration, and the activation script nix-darwin would run is
# checked for the exact `defaults write` lines, so the checks see what a switch
# would do.
#
# Coverage:
# - the `hyperkey` cask is in the Homebrew casks;
# - the activation script writes, into Hyperkey's real domain
#   com.knollsoft.Hyperkey: Caps Lock (HID 57) remapped to Hyper, Hyper =
#   Shift|Ctrl|Opt|Cmd (0x1E0000), and a lone tap sending Escape (HID 41);
# - a user launchd agent opens /Applications/Hyperkey.app at load (login).
set -u

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

dotfiles_test_parse_args "$@"

if ! command -v nix >/dev/null 2>&1; then
  skip "Hyperkey cask, settings and login agent (nix not found)"
  test_summary
  exit 0
fi

CFG="$ROOT#darwinConfigurations.mac.config"

casks=$(nix eval --raw --no-write-lock-file "$CFG.homebrew.casks" \
  --apply 'cs: builtins.concatStringsSep "\n" (map (c: c.name) cs)' 2>/dev/null) \
  || fail "could not evaluate homebrew.casks"
if printf '%s\n' "$casks" | grep -qx hyperkey; then
  pass "the hyperkey cask is declared"
else
  fail "the hyperkey cask is not in homebrew.casks"
fi

script=$(nix eval --raw --no-write-lock-file "$CFG.system.activationScripts.userDefaults.text" 2>/dev/null) \
  || fail "could not evaluate the userDefaults activation script"

flat=$(printf '%s' "$script" | tr -d '\n')
check() {  # key, expected value element
  if printf '%s' "$flat" | grep -qE "defaults write com\.knollsoft\.Hyperkey '?$1'? '[^']*$2[^']*'"; then
    pass "activation writes Hyperkey $1 = $2"
  else
    fail "activation does not write Hyperkey $1 = $2"
  fi
}
check keyRemap '<true/>'
check physicalKeycode '<integer>57</integer>'
check hyperFlags '<integer>1966080</integer>'
check executeQuickHyperKey '<true/>'
check quickHyperKeycode '<integer>41</integer>'

agent=$(nix eval --json --no-write-lock-file "$CFG.launchd.user.agents.hyperkey.serviceConfig" \
  --apply 's: { inherit (s) ProgramArguments RunAtLoad; }' 2>/dev/null) \
  || fail "could not evaluate the hyperkey launchd agent"
if [ "$agent" = '{"ProgramArguments":["/usr/bin/open","-g","/Applications/Hyperkey.app"],"RunAtLoad":true}' ]; then
  pass "a login agent opens Hyperkey at load"
else
  fail "unexpected hyperkey launchd agent: $agent"
fi

test_summary
