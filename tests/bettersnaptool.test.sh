#!/usr/bin/env bash
# Behaviour test for the BetterSnapTool preferences the switch writes.
#
# Nothing here reads configuration-darwin.nix as text. nix evaluates the real
# user-defaults activation script, the `defaults write` commands it holds for
# com.hegenberg.BetterSnapTool are run against a sandbox plist instead of the
# real domain, and the result is read back with plutil.
#
# Coverage:
# - the seventeen Hyper shortcuts and the nineteen cleared slots (keyCode -1,
#   modifiers 0) land under registeredHotkeys with string keys and integer
#   keyCode/modifiers, and launchOnStartup lands as a boolean;
# - keys the app wrote itself (here a stand-in BSTKey) survive the writes, so
#   a switch never wipes the app's licence or window data;
# - the writes succeed on a domain that does not exist yet, as on a Mac where
#   BetterSnapTool is not installed.
set -u

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

dotfiles_test_parse_args "$@"

if ! command -v nix >/dev/null 2>&1; then
  skip "BetterSnapTool preferences (nix not found)"
  test_summary
  exit 0
fi
if ! command -v defaults >/dev/null 2>&1 || ! command -v plutil >/dev/null 2>&1; then
  skip "BetterSnapTool preferences (defaults/plutil not found: not macOS)"
  test_summary
  exit 0
fi

TMP_ROOT=$(dotfiles_test_tmproot dotfiles-bettersnaptool)
SCRIPT=$TMP_ROOT/userDefaults.sh
RUNNER=$TMP_ROOT/write.sh

nix eval --raw --no-write-lock-file \
  "$ROOT#darwinConfigurations.mac.config.system.activationScripts.userDefaults.text" \
  >"$SCRIPT" 2>/dev/null || fail "could not evaluate the user-defaults activation script"

# Keep only the BetterSnapTool writes, minus the `launchctl asuser ... --`
# wrapper, with the domain swapped for "$1" - a plist path the test owns.
python3 -I - "$SCRIPT" >"$RUNNER" <<'PY' || fail "could not extract the BetterSnapTool writes"
import re, sys
text = open(sys.argv[1]).read()
cmds = re.findall(r"-- defaults write com\.hegenberg\.BetterSnapTool (\S+ '.*?</plist>')", text, re.S)
if not cmds:
    sys.exit(1)
for c in cmds:
    print('defaults write "$1" ' + c)
PY

run_writes() { /bin/bash "$RUNNER" "$1" >/dev/null 2>&1; }

expected='{
  "launchOnStartup" => true
  "registeredHotkeys" => {
    "0" => {
      "keyCode" => 36
      "modifiers" => 6912
    }
    "1" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "2" => {
      "keyCode" => 4
      "modifiers" => 6912
    }
    "4" => {
      "keyCode" => 37
      "modifiers" => 6912
    }
    "8" => {
      "keyCode" => 30
      "modifiers" => 6912
    }
    "10" => {
      "keyCode" => 15
      "modifiers" => 6912
    }
    "11" => {
      "keyCode" => 16
      "modifiers" => 6912
    }
    "12" => {
      "keyCode" => 32
      "modifiers" => 6912
    }
    "13" => {
      "keyCode" => 11
      "modifiers" => 6912
    }
    "14" => {
      "keyCode" => 45
      "modifiers" => 6912
    }
    "15" => {
      "keyCode" => 40
      "modifiers" => 6912
    }
    "16" => {
      "keyCode" => 38
      "modifiers" => 6912
    }
    "17" => {
      "keyCode" => 8
      "modifiers" => 6912
    }
    "18" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "19" => {
      "keyCode" => 2
      "modifiers" => 6912
    }
    "20" => {
      "keyCode" => 3
      "modifiers" => 6912
    }
    "21" => {
      "keyCode" => 5
      "modifiers" => 6912
    }
    "100" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "102" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "104" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "105" => {
      "keyCode" => 14
      "modifiers" => 6912
    }
    "106" => {
      "keyCode" => 17
      "modifiers" => 6912
    }
    "110" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "111" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "112" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "113" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "999" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "2001" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "2002" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "2003" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "2004" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "2005" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "2006" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "2007" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "2008" => {
      "keyCode" => -1
      "modifiers" => 0
    }
    "5461" => {
      "keyCode" => -1
      "modifiers" => 0
    }
  }
}'

sorted() { plutil -convert json -o - "$1" | python3 -I -c 'import json,sys; print(json.dumps(json.load(sys.stdin), sort_keys=True))'; }

test_writes_on_a_fresh_domain() {
  local plist=$TMP_ROOT/fresh.plist
  run_writes "$plist" || fail "the BetterSnapTool writes failed on a domain that does not exist yet"
  [ "$(plutil -p "$plist")" = "$expected" ] || {
    plutil -p "$plist" >&2
    fail "BetterSnapTool preferences differ from the expected shortcuts"
  }
  # plutil -p prints integers and booleans alike; the JSON form tells them apart.
  assert_contains "$(sorted "$plist")" '"launchOnStartup": true' "launchOnStartup is a boolean"
  assert_contains "$(sorted "$plist")" '"0": {"keyCode": 36, "modifiers": 6912}' "keyCode/modifiers are integers"
  assert_contains "$(sorted "$plist")" '"1": {"keyCode": -1, "modifiers": 0}' "a cleared slot is keyCode -1 / modifiers 0"
  pass "BetterSnapTool: shortcuts and launchOnStartup written to a fresh domain with plist types"
}

test_writes_keep_the_apps_own_keys() {
  local plist=$TMP_ROOT/existing.plist
  defaults write "$plist" BSTKey -string placeholder-not-a-licence >/dev/null 2>&1 \
    || fail "could not seed the sandbox plist"
  run_writes "$plist" || fail "the BetterSnapTool writes failed on an existing domain"
  [ "$(defaults read "$plist" BSTKey 2>/dev/null)" = placeholder-not-a-licence ] \
    || fail "a switch would wipe BetterSnapTool's own keys (BSTKey)"
  pass "BetterSnapTool: the switch merges into the domain and keeps the app's own keys"
}

test_writes_on_a_fresh_domain
test_writes_keep_the_apps_own_keys

test_summary
