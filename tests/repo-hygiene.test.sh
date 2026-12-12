#!/usr/bin/env bash
# Behaviour tests for what this repository tracks and what it declares.
#
# Every check runs the real consumer of the artifact under test rather than
# reading it as text: git decides what .gitignore and the index mean, and real
# JSON parsers decide what Claude's config file declares.
#
# Coverage:
# - machine-local absolute paths in the linked Claude settings.json, and a
#   bracketed "model" value such as Claude's one-time "opus[1m]" rewrite.
set -u

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

dotfiles_test_parse_args "$@"

# --- machine-local paths in the linked Claude settings -------------------------
#
# home.nix links ~/.claude/settings.json at this file with mkOutOfStoreSymlink,
# so any tool that installs a Claude hook writes it straight into the working
# tree, often with an absolute path such as `/Users/<name>/.claude/hooks/...`.
# Committing such a write is the hazard. It would bake one machine's home directory
# into a public repo whose only personalization knob is the `user` variable in
# flake.nix, leak that username, and point every other machine at a script this
# repo does not ship.
#
# The check is deliberately about the shape, not this one hook's text: any
# absolute /Users/ path is machine-local, so a future integration version that
# writes a different command is caught too.

test_claude_settings_declare_no_machine_local_paths() {
  local settings=$ROOT/home/.claude/settings.json
  local status=0

  if ! command -v node >/dev/null 2>&1; then
    skip "Claude settings machine-local path check (node not found)"
    return 0
  fi

  # A real JSON parser walks every string value, so the failure can name where
  # the path sits rather than just reporting that the bytes matched. An
  # unreadable or malformed file exits 3, a found path exits 2, so the shell can
  # tell the two apart and never prescribe a destructive remedy for the wrong one.
  # The ${...} below are JavaScript template literals, not shell expansions.
  # shellcheck disable=SC2016
  node -e '
    const fs = require("fs");
    let settings;
    try {
      settings = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
    } catch (error) {
      console.error(error.message);
      process.exit(3);
    }
    const found = [];
    const walk = (node, path) => {
      if (typeof node === "string") {
        if (node.includes("/Users/")) found.push(`${path}: ${node}`);
        return;
      }
      if (Array.isArray(node)) return node.forEach((v, i) => walk(v, `${path}[${i}]`));
      if (node && typeof node === "object") {
        for (const [key, value] of Object.entries(node)) walk(value, `${path}.${key}`);
      }
    };
    walk(settings, "");
    if (found.length) {
      console.error(found.join("\n"));
      process.exit(2);
    }
  ' "$settings" || status=$?

  if [ "$status" -eq 2 ]; then
    fail "home/.claude/settings.json carries an absolute /Users/ path; that is a machine-local tool write - restore it with: git checkout -- home/.claude/settings.json"
  elif [ "$status" -ne 0 ]; then
    fail "home/.claude/settings.json could not be read or parsed as JSON; fix the file itself - do not run git checkout, that would discard whatever you are editing"
  fi

  pass "claude: the linked settings.json declares no machine-local /Users/ path"
}

# --- the Claude model alias -----------------------------------------------------
#
# On a 1M-context account the first Claude session rewrites "model": "opus" in
# the linked settings.json to "opus[1m]", straight into the working tree. The
# bracketed form encodes that account's entitlement, not a repo choice, and the
# `add` alias stages everything, so it is one keystroke from being committed.
# The check is about the shape - a bracketed suffix - not about which alias
# the owner picked, so changing the default stays a one-line edit.

test_claude_settings_keep_a_plain_model_alias() {
  local settings=$ROOT/home/.claude/settings.json
  local status=0

  if ! command -v node >/dev/null 2>&1; then
    skip "Claude settings model alias check (node not found)"
    return 0
  fi

  # Exit 3: unreadable or malformed; 4: a bracketed model.
  node -e '
    const fs = require("fs");
    let settings;
    try {
      settings = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
    } catch (error) {
      console.error(error.message);
      process.exit(3);
    }
    if (typeof settings.model === "string" && settings.model.includes("[")) {
      console.error(settings.model);
      process.exit(4);
    }
  ' "$settings" || status=$?

  case $status in
    0) : ;;
    4) fail "home/.claude/settings.json sets a bracketed model such as \"opus[1m]\"; that is Claude's one-time rewrite on a 1M-context account - restore it with: git checkout -- home/.claude/settings.json" ;;
    *) fail "home/.claude/settings.json could not be read or parsed as JSON; fix the file itself - do not run git checkout, that would discard whatever you are editing" ;;
  esac

  pass "claude: the linked settings.json keeps a plain model alias"
}

test_claude_settings_declare_no_machine_local_paths
test_claude_settings_keep_a_plain_model_alias

test_summary
