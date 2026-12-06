#!/usr/bin/env bash
# Behaviour tests for `look` (lib/look.zsh), which pairs a Ghostty theme with a
# prompt theme by one name.
#
# The switcher is the real lib/look.zsh, sourced by zsh after the real
# lib/prompt-theme.zsh the way home.nix sources them, from a sandboxed HOME.
# What Ghostty makes of the state file look writes is tests/ghostty.test.sh's job.
#
# Coverage:
# - with no state file, the current look is the default, rpm-rpm, and look with
#   no argument prints it and every look;
# - every look writes its Ghostty theme to ~/.local/state/ghostty/look.conf,
#   switches the running shell's prompt through prompt-theme to its prompt
#   theme, records that prompt for new shells, and becomes the current look;
# - every Ghostty theme a look names exists, built in or in themes/;
# - an unknown name, an empty name or a glob is rejected with the list and
#   changes neither the state file nor the prompt.
set -u

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

dotfiles_test_parse_args "$@"

# name ghostty-theme prompt-theme, in the order look lists them.
LOOKS='cyan-night-cyan|cyan-night|cyan
cyan-night-rpm|cyan-night|rose-pine-moon
cyan-slate-cyan|cyan-slate|cyan
cyan-slate-rpm|cyan-slate|rose-pine-moon
cyan-deep-cyan|cyan-deep|cyan
cyan-deep-rpm|cyan-deep|rose-pine-moon
rpm-rpm|Rose Pine Moon|rose-pine-moon'
LOOK_LIST="cyan-night-cyan, cyan-night-rpm, cyan-slate-cyan, cyan-slate-rpm, cyan-deep-cyan, cyan-deep-rpm, rpm-rpm"

TMP_ROOT=$(dotfiles_test_tmproot dotfiles-look)
SWITCH_DIR=$TMP_ROOT/prompt-themes
SWITCH_HOME=$TMP_ROOT/home
mkdir -p "$SWITCH_DIR" "$SWITCH_HOME"
for name in cyan rose-pine-moon; do
  printf '# %s\n' "$name" >"$SWITCH_DIR/$name.toml"
done
LOOK_FILE=$SWITCH_HOME/.local/state/ghostty/look.conf
PROMPT_FILE=$SWITCH_HOME/.local/state/prompt-theme

# Runs zsh code in a fresh shell that has sourced both libraries as home.nix
# does. The snippets are single-quoted on purpose: zsh expands them.
# shellcheck disable=SC2016
in_zsh() {
  env -i HOME="$SWITCH_HOME" PATH=/usr/bin:/bin zsh -f -c \
    'source "$1" "$2" rose-pine-moon || exit 99; source "$3" || exit 98; eval "$4"' \
    zsh "$ROOT/lib/prompt-theme.zsh" "$SWITCH_DIR" "$ROOT/lib/look.zsh" "$1" 2>&1
}

# shellcheck disable=SC2016
test_look() {
  local out name ghostty prompt before
  if ! command -v zsh >/dev/null 2>&1; then
    skip "look: default, switch, reject (zsh not found)"
    return 0
  fi

  out=$(in_zsh 'look') || fail "look with no argument failed: $out"
  assert_contains "$out" "current: rpm-rpm" "with no state file, look does not report rpm-rpm: $out"
  assert_contains "$out" "available: $LOOK_LIST" "look with no argument does not list the looks: $out"
  [ ! -e "$LOOK_FILE" ] || fail "look with no argument wrote $LOOK_FILE"
  pass "look: with nothing chosen the look is rpm-rpm, and no argument lists every look"

  while IFS='|' read -r name ghostty prompt; do
    out=$(in_zsh "look $name && print -r -- \"\$STARSHIP_CONFIG\"") || fail "look $name failed: $out"
    assert_contains "$out" "$SWITCH_DIR/$prompt.toml" "look $name did not switch this shell's prompt to $prompt: $out"
    assert_contains "$out" "cmd+shift+," "look $name does not say how to reload Ghostty: $out"
    grep -qxF "theme = \"$ghostty\"" "$LOOK_FILE" \
      || fail "look $name did not write theme = \"$ghostty\" to $LOOK_FILE: $(cat "$LOOK_FILE" 2>&1)"
    [ "$(grep -c '^theme' "$LOOK_FILE")" = 1 ] || fail "look $name left more than one theme line in $LOOK_FILE"
    [ "$(cat "$PROMPT_FILE")" = "$prompt" ] || fail "look $name did not record the $prompt prompt for new shells"
    out=$(in_zsh 'look; print -r -- "$STARSHIP_CONFIG"')
    assert_contains "$out" "current: $name" "after look $name, look reports: $out"
    assert_contains "$out" "$SWITCH_DIR/$prompt.toml" "after look $name, a new shell's prompt is: $out"
    if [ "$ghostty" != "Rose Pine Moon" ]; then
      [ -f "$ROOT/home/.config/ghostty/themes/$ghostty" ] \
        || fail "look $name names Ghostty theme $ghostty, which home/.config/ghostty/themes lacks"
    fi
  done <<<"$LOOKS"
  for out in "$(dirname "$LOOK_FILE")"/* "$(dirname "$LOOK_FILE")"/.[!.]*; do
    [ ! -e "$out" ] || [ "$out" = "$LOOK_FILE" ] || fail "look left $out beside $LOOK_FILE"
  done
  pass "look: every look writes its Ghostty theme, switches and records its prompt, and becomes current"

  in_zsh 'look cyan-deep-cyan' >/dev/null || fail "look cyan-deep-cyan failed"
  before=$(cat "$LOOK_FILE")
  for name in nope cyan-deep '' '*' '@' 'rpm-rpm cyan' ../rpm-rpm; do
    if out=$(in_zsh "look '$name'; s=\$?; print -r -- \"\$STARSHIP_CONFIG\"; exit \$s"); then
      fail "look accepted '$name': $out"
    fi
    assert_contains "$out" "unknown look '$name'" "look '$name' did not name the problem: $out"
    assert_contains "$out" "available: $LOOK_LIST" "look '$name' did not list the looks: $out"
    assert_contains "$out" "$SWITCH_DIR/cyan.toml" "look '$name' changed the prompt: $out"
    [ "$(cat "$LOOK_FILE")" = "$before" ] || fail "look '$name' changed $LOOK_FILE"
    [ "$(cat "$PROMPT_FILE")" = cyan ] || fail "look '$name' changed the recorded prompt"
  done
  pass "look: unknown names are rejected with the list and change nothing"
}

test_look

test_summary
