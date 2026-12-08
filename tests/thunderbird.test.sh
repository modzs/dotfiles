#!/usr/bin/env bash
# Behaviour tests for the Thunderbird ESR cask and its privacy settings.
#
# Nothing here reads configuration-darwin.nix as text. nix evaluates the
# activation script and the Brewfile a switch would use, and a real plist parser
# reads the values out of the generated `defaults write` commands. Nothing is
# written to this machine's preferences.
#
# Coverage:
# - every policy reaches org.mozilla.thunderbird with the value and type
#   Thunderbird reads, and each preference is locked;
# - app updates and the add-on blocklist are left alone;
# - the settings are written before Homebrew runs, so they are in place before
#   the app is installed and started for the first time;
# - the ESR cask is declared: without it, the zap cleanup would take
#   ~/Library/Thunderbird, the local mail included, to the Trash.
set -u

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

dotfiles_test_parse_args "$@"

for tool in nix python3; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    skip "Thunderbird cask and privacy settings ($tool not found)"
    test_summary
    exit 0
  fi
done

TMP_ROOT=$(dotfiles_test_tmproot dotfiles-thunderbird)
nix eval --json --no-write-lock-file "$ROOT#darwinConfigurations.mac.config" \
  --apply 'c: { script = c.system.activationScripts.script.text; brewfile = c.homebrew.brewfile; }' \
  >"$TMP_ROOT/config.json" 2>"$TMP_ROOT/eval.log" \
  || fail "could not evaluate the activation script and Brewfile: $(tail -n 5 "$TMP_ROOT/eval.log")"

cat >"$TMP_ROOT/check.py" <<'PY'
import json, plistlib, re, sys

with open(sys.argv[1], encoding="utf-8") as fh:
    config = json.load(fh)
script = config["script"]
writes = list(re.finditer(
    r"defaults write org\.mozilla\.thunderbird (\S+) '(<\?xml.*?</plist>)'", script, re.S))
policies = {m[1].strip("'"): plistlib.loads(m[2].encode()) for m in writes}


def policies_are_complete():
    off = [
        "mail.inappnotifications.enabled",
        "mailnews.start_page.enabled",
        "browser.region.update.enabled",
        "extensions.getAddons.cache.enabled",
        "extensions.htmlaboutaddons.recommendations.enabled",
        "mailnews.auto_config.fetchFromISP.sendEmailAddress",
        "mailnews.auto_config.fetchFromExchange.enabled",
        "mail.chat.enabled",
        "mail.cloud_files.enabled",
    ]
    wanted = {name: False for name in off}
    wanted["browser.region.network.url"] = ""
    wanted["mailnews.message_display.disable_remote_image"] = True

    for name in ("EnterprisePoliciesEnabled", "DisableTelemetry"):
        if policies.get(name) is not True:
            sys.exit(f"{name} is {policies.get(name)!r}, not true")
    prefs = policies.get("Preferences", {})
    for name, value in wanted.items():
        entry = prefs.get(name)
        # repr, so that 0 or "false" does not pass for False.
        if repr(entry and entry.get("Value")) != repr(value):
            sys.exit(f"{name} is written as {entry!r}, wanted {value!r}")
    unlocked = [name for name, entry in prefs.items() if entry.get("Status") != "locked"]
    if unlocked:
        sys.exit(f"not locked: {unlocked}")


def updates_and_blocklist_untouched():
    touched = [p for p in policies if "Update" in p]
    touched += [p for p in policies.get("Preferences", {})
                if p.startswith(("app.update.", "extensions.blocklist.", "extensions.update.",
                                 "services.settings."))]
    if touched:
        sys.exit(f"these reach app updates or the add-on blocklist: {touched}")


def written_before_homebrew():
    brew = script.find("brew bundle --file=")
    if not writes or brew < 0:
        sys.exit("the activation script lacks the Thunderbird settings or the Homebrew step")
    if writes[-1].end() > brew:
        sys.exit("Homebrew runs before the Thunderbird settings are written")


def esr_cask_declared():
    casks = re.findall(r'^cask "([^"]+)"', config["brewfile"], re.M)
    if "thunderbird@esr" not in casks:
        sys.exit("the Brewfile does not declare thunderbird@esr")
    if "thunderbird" in casks:
        sys.exit("the Brewfile declares thunderbird too; the two casks conflict")


globals()[sys.argv[2]]()
PY

check() {
  local out
  out=$(python3 "$TMP_ROOT/check.py" "$TMP_ROOT/config.json" "$1" 2>&1) || fail "thunderbird: $out"
  pass "thunderbird: $2"
}

check policies_are_complete "every privacy setting is written with the right type and locked"
check updates_and_blocklist_untouched "app updates and the add-on blocklist are left alone"
check written_before_homebrew "the settings are written before Homebrew installs the app"
check esr_cask_declared "the ESR cask is declared, so the zap cleanup keeps ~/Library/Thunderbird"

test_summary
