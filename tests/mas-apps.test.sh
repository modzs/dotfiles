#!/usr/bin/env bash
# Behaviour test for the Mac App Store apps configuration-darwin.nix declares.
#
# Nothing here reads configuration-darwin.nix as text: nix evaluates the
# Brewfile nix-darwin generates, which is the file `brew bundle` reads during
# the switch, and the check looks for the `mas` line that installs the app.
#
# Coverage:
# - BetterSnapTool (App Store id 417375580) is in the generated Brewfile.
set -u

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

dotfiles_test_parse_args "$@"

if ! command -v nix >/dev/null 2>&1; then
  skip "generated Brewfile: Mac App Store apps (nix not found)"
  test_summary
  exit 0
fi

BREWFILE=$(nix eval --raw --no-write-lock-file \
  "$ROOT#darwinConfigurations.mac.config.homebrew.brewfile" 2>/dev/null) \
  || fail "could not evaluate the generated Brewfile from the flake"

assert_contains "$BREWFILE" 'mas "BetterSnapTool", id: 417375580' \
  "the generated Brewfile installs BetterSnapTool from the App Store"
pass "the generated Brewfile installs BetterSnapTool from the App Store"

test_summary
