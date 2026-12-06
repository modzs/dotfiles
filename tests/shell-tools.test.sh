#!/usr/bin/env bash
# Behaviour tests for the interactive shell home.nix generates: fzf's widgets
# and their fd/bat/eza commands, zoxide, and the eza aliases.
#
# Nothing here reads home.nix as text. nix builds the real ~/.zshrc and
# ~/.zshenv Home Manager would install, and a real interactive zsh loads them
# from a sandboxed HOME, so the checks see what a new terminal on the machine
# would. The only edit to the built files is swapping the user's home directory
# for the sandbox's, so nothing touches the real one. fd, bat and eza come from
# the same pinned nixpkgs, so the widget commands run against the versions the
# machine gets.
#
# Coverage:
# - Ctrl-T, Alt-C, Ctrl-R and Tab are bound to fzf's widgets, the existing
#   Ctrl-F autosuggest binding survives;
# - the Ctrl-T and Alt-C listings and the `**<Tab>` completion hooks are
#   fd-backed: hidden files in, .gitignore and .git out, no ./ prefix, and
#   Alt-C and the dir hook list only directories;
# - the Ctrl-T preview runs: bat numbers a file's lines, eza draws a tree for
#   a directory; so does the Alt-C preview;
# - bat reads its generated config and highlights with the ansi theme: only
#   the terminal's 16 colors, never 256-color or truecolor escapes;
# - zoxide's `z` jumps to a visited directory, and plain `cd` is not replaced;
# - ls and its siblings are eza aliases;
# - the `look` command is loaded, after prompt-theme, and lists the looks.
set -u

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

dotfiles_test_parse_args "$@"

if ! command -v nix >/dev/null 2>&1; then
  skip "generated zsh config: fzf, bat, eza, zoxide (nix not found)"
  test_summary
  exit 0
fi
if [ ! -x /bin/zsh ]; then
  skip "generated zsh config: fzf, bat, eza, zoxide (/bin/zsh not found)"
  test_summary
  exit 0
fi

FLAKE_USER=$(sed -nE 's/^[[:space:]]*user = "([^"]+)";.*/\1/p' "$ROOT/flake.nix" | head -n1)
[ -n "$FLAKE_USER" ] || fail "could not read the user from flake.nix"

DARWIN="$ROOT#darwinConfigurations.mac"
HM="$DARWIN.config.home-manager.users.$FLAKE_USER"

# One build for everything, in a fixed order. `build`, not `eval`: the zshrc
# sources fzf, zoxide and the zsh plugins by store path, and building it is
# what puts them on disk.
BUILT=$(nix build --no-link --print-out-paths --no-write-lock-file \
  "$HM.home.file.\"./.zshrc\".source" \
  "$HM.home.file.\"./.zshenv\".source" \
  "$HM.xdg.configFile.\"bat/config\".source" \
  "$DARWIN.pkgs.fd^out" \
  "$HM.programs.bat.package^out" \
  "$HM.programs.eza.package^out" \
  "$HM.programs.fzf.package^out" \
  "$HM.programs.zoxide.package^out" \
  2>/dev/null) || fail "could not build the generated zsh config and its tools from the flake"
# shellcheck disable=SC2086 # one store path per line, none with spaces
set -- $BUILT
[ "$#" -eq 8 ] || fail "expected 8 built paths, got $#: $BUILT"
ZSHRC=$1 ZSHENV=$2 BAT_CONFIG=$3
# The machine gets these on PATH through home.packages; zoxide's cd hook and
# fzf's widgets call them by name.
TOOLS_PATH="$4/bin:$5/bin:$6/bin:$7/bin:$8/bin"


TMP_ROOT=$(dotfiles_test_tmproot dotfiles-shell-tools)
TMP_ROOT=$(cd -P "$TMP_ROOT" && pwd) || fail "could not resolve the temp root"
SB_HOME=$TMP_ROOT/home
mkdir -p "$SB_HOME/.config/bat"
REAL_HOME="/Users/$FLAKE_USER"
sed "s#$REAL_HOME#$SB_HOME#g" "$ZSHRC" >"$SB_HOME/.zshrc"
sed "s#$REAL_HOME#$SB_HOME#g" "$ZSHENV" >"$SB_HOME/.zshenv"
cp "$BAT_CONFIG" "$SB_HOME/.config/bat/config"
grep -q "$REAL_HOME" "$SB_HOME/.zshrc" "$SB_HOME/.zshenv" \
  && fail "the sandboxed zsh files still name the real home directory"

# A fixture tree: a git repo with a hidden file, an ignored file and nested dirs.
FIX=$SB_HOME/project
mkdir -p "$FIX/src/deep" "$FIX/.config"
git -C "$FIX" init -q || fail "git init failed in the fixture"
printf 'ignored.txt\n' >"$FIX/.gitignore"
printf 'line one\nline two\n' >"$FIX/src/main.txt"
: >"$FIX/ignored.txt"
: >"$FIX/.config/settings"
: >"$FIX/src/deep/leaf"

# An interactive zsh that loads only the generated files. env -i keeps the
# caller's shell setup out, and no_global_rcs skips /etc/zprofile and
# /etc/zshrc. zsh always reads /etc/zshenv; on a nix-darwin Mac that one
# rebuilds PATH from the real profiles, which would hand the tests the
# machine's installed tools instead of the ones built above, so its own guard
# variable is set to make it a no-op. TERM=dumb skips starship, which nothing
# here tests. With no terminal attached the zsh plugins print "can't change
# option: zle"; that is stderr noise, so only stdout is compared.
sbzsh() {
  env -i HOME="$SB_HOME" ZDOTDIR="$SB_HOME" XDG_CONFIG_HOME="$SB_HOME/.config" \
    __NIX_DARWIN_SET_ENVIRONMENT_DONE=1 TERM=dumb PATH="$TOOLS_PATH:/usr/bin:/bin" \
    /bin/zsh -i -o no_global_rcs -c "$1" </dev/null 2>/dev/null
}

test_fzf_widgets_bound() {
  local out
  out=$(sbzsh 'bindkey "^T"; bindkey "\ec"; bindkey "^R"; bindkey "^I"; bindkey "^F"')
  assert_contains "$out" '"^T" fzf-file-widget' "Ctrl-T is not bound to fzf-file-widget: $out"
  assert_contains "$out" '"^[c" fzf-cd-widget' "Alt-C is not bound to fzf-cd-widget: $out"
  assert_contains "$out" '"^R" fzf-history-widget' "Ctrl-R is not bound to fzf-history-widget: $out"
  assert_contains "$out" '"^I" fzf-completion' "Tab is not bound to fzf-completion (** completion): $out"
  assert_contains "$out" '"^F" autosuggest-accept' "Ctrl-F no longer accepts the autosuggestion: $out"
  pass "fzf: Ctrl-T, Alt-C, Ctrl-R and ** completion are bound; Ctrl-F kept"
}

# Prints a listing, one entry per line, sorted so the comparison is stable.
listing() {
  sbzsh "cd '$FIX' && $1" | sort
}

test_ctrl_t_listing() {
  local out expected
  # shellcheck disable=SC2016 # the sandboxed zsh expands it, from the generated config
  out=$(listing 'eval "$FZF_CTRL_T_COMMAND"')
  expected=$(printf '%s\n' .config/ .config/settings .gitignore src/ src/deep/ src/deep/leaf src/main.txt | sort)
  [ "$out" = "$expected" ] || fail "Ctrl-T listing is not fd with hidden files and .gitignore: got [$out]"
  pass "fzf: Ctrl-T lists hidden files, skips ignored files and .git, no ./ prefix"
}

test_alt_c_listing() {
  local out expected
  # shellcheck disable=SC2016 # the sandboxed zsh expands it, from the generated config
  out=$(listing 'eval "$FZF_ALT_C_COMMAND"')
  expected=$(printf '%s\n' .config/ src/ src/deep/ | sort)
  [ "$out" = "$expected" ] || fail "Alt-C listing is not fd directories with hidden ones: got [$out]"
  pass "fzf: Alt-C lists only directories, hidden ones included"
}

test_completion_hooks() {
  local out expected
  out=$(listing '_fzf_compgen_path .')
  expected=$(printf '%s\n' ./.config/ ./.config/settings ./.gitignore ./src/ ./src/deep/ ./src/deep/leaf ./src/main.txt | sort)
  [ "$out" = "$expected" ] || fail "_fzf_compgen_path is not fd with hidden files and .gitignore: got [$out]"
  out=$(listing '_fzf_compgen_dir .')
  expected=$(printf '%s\n' ./.config/ ./src/ ./src/deep/ | sort)
  [ "$out" = "$expected" ] || fail "_fzf_compgen_dir is not fd directories with hidden ones: got [$out]"
  pass "fzf: ** completion lists paths and directories through fd"
}

# Runs a widget's --preview command for one entry the way fzf does: {} becomes
# the quoted entry and the result goes to sh -c.
preview_of() {
  local opts_var=$1 entry=$2
  sbzsh "cd '$FIX' && eval \"set -- \$$opts_var\" && [ \"\$1\" = --preview ] && sh -c \"\${2//\\{\\}/'$entry'}\""
}

test_ctrl_t_preview() {
  local out
  out=$(preview_of FZF_CTRL_T_OPTS src/main.txt)
  assert_contains "$out" "1 line one" "the Ctrl-T preview of a file is not numbered bat output: [$out]"
  assert_contains "$out" "2 line two" "the Ctrl-T preview of a file is not numbered bat output: [$out]"
  out=$(preview_of FZF_CTRL_T_OPTS src)
  assert_contains "$out" "deep" "the Ctrl-T preview of a directory is not an eza tree: [$out]"
  assert_contains "$out" "leaf" "the Ctrl-T preview of a directory is not an eza tree: [$out]"
  pass "fzf: the Ctrl-T preview shows files through bat and directories through eza"
}

test_alt_c_preview() {
  local out
  out=$(preview_of FZF_ALT_C_OPTS src)
  assert_contains "$out" "leaf" "the Alt-C preview is not an eza tree of the directory: [$out]"
  pass "fzf: the Alt-C preview shows an eza tree"
}

test_bat_theme() {
  local out
  out=$(sbzsh 'bat --config-file')
  [ "$out" = "$SB_HOME/.config/bat/config" ] || fail "bat does not read the generated config: [$out]"
  sbzsh 'bat --list-themes --color=never' | grep -qx ansi \
    || fail "bat has no ansi theme, which the generated config selects"
  # bat's default theme draws in 256-color (38;5;N) or truecolor (38;2;R;G;B)
  # escapes; the ansi theme maps every scope to the terminal's own palette.
  # shellcheck disable=SC2016 # $name is fixture text, not meant to expand
  printf '#!/bin/sh\n# greet\nname="world"\necho "hello $name" | tr a-z A-Z\n' >"$TMP_ROOT/sample.sh"
  out=$(sbzsh "bat --color=always --paging=never --style=plain '$TMP_ROOT/sample.sh'")
  case $out in
    *$'\033['*m*) ;;
    *) fail "bat drew no colors with --color=always: [$out]" ;;
  esac
  assert_not_contains "$out" "38;5;" "bat drew 256-color escapes, so the ansi theme is not in effect: [$out]"
  assert_not_contains "$out" "38;2;" "bat drew truecolor escapes, so the ansi theme is not in effect: [$out]"
  pass "bat: the generated config makes it highlight with the ansi theme"
}

test_zoxide() {
  local out
  out=$(sbzsh "whence -w cd z; cd '$FIX/src/deep' && cd ~ && z deep && pwd")
  assert_contains "$out" "cd: builtin" "cd is no longer the builtin: [$out]"
  assert_contains "$out" "z: function" "z is not defined: [$out]"
  assert_contains "$out" "$FIX/src/deep" "z deep did not jump to the visited directory: [$out]"
  pass "zoxide: z jumps to a visited directory, and cd stays the builtin"
}

test_eza_aliases() {
  local out
  out=$(sbzsh 'alias ls ll la lt lla eza')
  assert_contains "$out" "ls=eza" "ls is not aliased to eza: [$out]"
  assert_contains "$out" "lt='eza --tree'" "lt is not aliased to eza --tree: [$out]"
  assert_contains "$out" "eza='eza --icons auto --git'" "eza does not default to icons and git status: [$out]"
  # An explicit path: with stdin not a terminal (here /dev/null) and no
  # arguments, eza reads the paths to list from stdin and prints nothing.
  out=$(sbzsh "ls '$FIX'")
  assert_contains "$out" "src" "ls (eza) did not list the fixture: [$out]"
  assert_not_contains "$out" "main.txt" "ls listed a file from inside src/: [$out]"
  pass "eza: ls and its siblings run eza with icons and git status"
}

# look is tested in tests/look.test.sh; this only proves the real zshrc loads it.
test_look_loaded() {
  local out
  out=$(sbzsh 'whence -w prompt-theme look; look')
  assert_contains "$out" "prompt-theme: function" "prompt-theme is not defined: [$out]"
  assert_contains "$out" "look: function" "look is not defined: [$out]"
  assert_contains "$out" "current: rpm-rpm" "look in a new shell does not report the default look: [$out]"
  pass "look: the generated zshrc loads it, defaulting to rpm-rpm"
}

test_fzf_widgets_bound
test_ctrl_t_listing
test_alt_c_listing
test_completion_hooks
test_ctrl_t_preview
test_alt_c_preview
test_bat_theme
test_zoxide
test_eza_aliases
test_look_loaded

test_summary
