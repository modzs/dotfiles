#!/usr/bin/env bash
# Behaviour tests for the Hyperkey setup configuration-darwin.nix declares.
#
# Nothing here reads configuration-darwin.nix as text. nix evaluates the real
# darwin configuration; the `defaults write` commands its activation script
# holds for com.knollsoft.Hyperkey are run against a sandbox plist instead of
# the real domain, and the result is read back with plutil.
#
# Coverage:
# - the `hyperkey` cask is in the Homebrew casks;
# - the activation script writes, into Hyperkey's real domain
#   com.knollsoft.Hyperkey: Caps Lock (kVK_CapsLock 57) remapped to Hyper, Hyper =
#   Shift|Ctrl|Opt|Cmd (0x1E0000), and a lone tap sending Escape (kVK_Escape 53),
#   with plist types, and nothing else; the writes succeed on a domain that
#   does not exist yet, as on a Mac where Hyperkey was never launched;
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

if ! command -v defaults >/dev/null 2>&1 || ! command -v plutil >/dev/null 2>&1; then
  skip "Hyperkey settings (defaults/plutil not found: not macOS)"
else
  TMP_ROOT=$(dotfiles_test_tmproot dotfiles-hyperkey)
  SCRIPT=$TMP_ROOT/userDefaults.sh
  RUNNER=$TMP_ROOT/write.sh
  nix eval --raw --no-write-lock-file "$CFG.system.activationScripts.userDefaults.text" \
    >"$SCRIPT" 2>/dev/null || fail "could not evaluate the userDefaults activation script"

  # Keep only the Hyperkey writes, minus the `launchctl asuser ... --` wrapper,
  # with the domain swapped for "$1" - a plist path the test owns.
  python3 -I - "$SCRIPT" >"$RUNNER" <<'PY' || fail "could not extract the Hyperkey writes"
import re, sys
text = open(sys.argv[1]).read()
cmds = re.findall(r"-- defaults write com\.knollsoft\.Hyperkey (\S+ '.*?</plist>')", text, re.S)
if not cmds:
    sys.exit(1)
for c in cmds:
    print('defaults write "$1" ' + c)
PY

  # Oracles: macOS virtual keycodes from Carbon Events.h (kVK_CapsLock 0x39, kVK_Escape 0x35) and the
  # CGEventFlags masks Shift 0x20000, Control 0x40000, Option 0x80000,
  # Command 0x100000. The JSON form tells booleans from integers.
  expected=$(printf '{"executeQuickHyperKey": true, "hyperFlags": %d, "keyRemap": true, "physicalKeycode": %d, "quickHyperKeycode": %d}' \
    $((0x20000 | 0x40000 | 0x80000 | 0x100000)) $((0x39)) $((0x35)))
  plist=$TMP_ROOT/fresh.plist
  /bin/bash "$RUNNER" "$plist" >/dev/null 2>&1 \
    || fail "the Hyperkey writes failed on a domain that does not exist yet"
  actual=$(plutil -convert json -o - "$plist" \
    | python3 -I -c 'import json,sys; print(json.dumps(json.load(sys.stdin), sort_keys=True))')
  if [ "$actual" = "$expected" ]; then
    pass "Hyperkey: Caps Lock is Hyper and a tap sends Escape, written to a fresh domain"
  else
    fail "Hyperkey preferences differ: got $actual, expected $expected"
  fi
fi

agent=$(nix eval --json --no-write-lock-file "$CFG.launchd.user.agents.hyperkey.serviceConfig" \
  --apply 's: { inherit (s) ProgramArguments RunAtLoad; }' 2>/dev/null) \
  || fail "could not evaluate the hyperkey launchd agent"
if [ "$agent" = '{"ProgramArguments":["/usr/bin/open","-g","/Applications/Hyperkey.app"],"RunAtLoad":true}' ]; then
  pass "a login agent opens Hyperkey at load"
else
  fail "unexpected hyperkey launchd agent: $agent"
fi

test_summary
