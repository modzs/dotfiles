#!/usr/bin/env bash
# Behaviour tests for home/.config/ghostty - the directory home.nix links to ~/.config/ghostty.
#
# Ghostty itself decides what the files mean: `ghostty +validate-config` loads a config, follows
# its `theme` line and reports any unknown key or invalid value in either file, and
# `ghostty +show-config` prints the settings it resolved. Nothing is launched and no window opens.
#
# Coverage:
# - Ghostty loads the tracked config as it is;
# - switched to `theme = coolnight` the way HOW-TO.md describes, Ghostty finds the theme by its
#   bare name in ~/.config/ghostty/themes and resolves exactly the upstream coolnight colors, and
#   the theme changes nothing but colors.
set -u

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

dotfiles_test_parse_args "$@"

CONFIG="$ROOT/home/.config/ghostty/config"
THEMES="$ROOT/home/.config/ghostty/themes"

# The oracle: coolnight as published in josean-dev/dev-environment-files at commit 472e083,
# ghostty/.config/ghostty/config.ghostty, lowercased the way +show-config prints colors.
UPSTREAM_COOLNIGHT='background = #00111e
foreground = #cbe0f0
cursor-color = #47ff9c
cursor-text = #011423
selection-background = #033259
selection-foreground = #cbe0f0
palette = 0=#214969
palette = 1=#e52e2e
palette = 2=#44ffb1
palette = 3=#ffe073
palette = 4=#0fc5ed
palette = 5=#a277ff
palette = 6=#24eaf7
palette = 7=#24eaf7
palette = 8=#214969
palette = 9=#e52e2e
palette = 10=#44ffb1
palette = 11=#ffe073
palette = 12=#a277ff
palette = 13=#a277ff
palette = 14=#24eaf7
palette = 15=#24eaf7'

COLOR_KEYS="background foreground cursor-color cursor-text selection-background selection-foreground palette"

# Homebrew's cask (configuration-darwin.nix) installs the app without putting the CLI on PATH.
ghostty_bin() {
  if command -v ghostty >/dev/null 2>&1; then
    command -v ghostty
  elif [ -x /Applications/Ghostty.app/Contents/MacOS/ghostty ]; then
    printf '%s\n' /Applications/Ghostty.app/Contents/MacOS/ghostty
  else
    return 1
  fi
}

test_ghostty_loads_the_tracked_config() {
  local ghostty out
  if ! ghostty=$(ghostty_bin); then
    skip "Ghostty loads the tracked config (ghostty not installed)"
    return 0
  fi
  out=$("$ghostty" +validate-config --config-file="$CONFIG" 2>&1) \
    || fail "Ghostty rejected home/.config/ghostty/config:
$out"
  pass "Ghostty loads the tracked config"
}

# xdg_root <dir>: lays out <dir>/ghostty as ~/.config/ghostty would be, with themes/ linked to
# the tree under test. The caller writes <dir>/ghostty/config.
xdg_root() {
  mkdir -p "$1/ghostty" || fail "could not create $1/ghostty"
  ln -s "$THEMES" "$1/ghostty/themes" || fail "could not link the themes directory"
}

# ghostty_at <dir> <action...>: runs Ghostty as if <dir> were the home directory, so it reads
# <dir>/ghostty from XDG_CONFIG_HOME and, on macOS, the per-user default file under <dir>/Library
# instead of the real ~/Library/Application Support/com.mitchellh.ghostty.
ghostty_at() {
  local dir=$1
  shift
  XDG_CONFIG_HOME="$dir" CFFIXED_USER_HOME="$dir" "$ghostty" "$@"
}

test_coolnight_switch_resolves_the_upstream_colors() {
  local ghostty tmp out baseline resolved line missing extra
  if ! ghostty=$(ghostty_bin); then
    skip "coolnight switch resolves the upstream colors (ghostty not installed)"
    return 0
  fi

  tmp=$(dotfiles_test_tmproot dotfiles-ghostty)
  xdg_root "$tmp/switched"
  sed -E 's|^theme = .*|theme = coolnight|' "$CONFIG" >"$tmp/switched/ghostty/config"
  grep -qxF 'theme = coolnight' "$tmp/switched/ghostty/config" \
    || fail "home/.config/ghostty/config has no 'theme = ...' line to switch"
  # Alone, so no setting in the tracked config can mask one the theme sets.
  xdg_root "$tmp/alone"
  printf 'theme = coolnight\n' >"$tmp/alone/ghostty/config"
  xdg_root "$tmp/empty"
  : >"$tmp/empty/ghostty/config"

  out=$(ghostty_at "$tmp/switched" +validate-config 2>&1) \
    || fail "Ghostty rejected the config switched to theme = coolnight:
$out"

  resolved=$(ghostty_at "$tmp/switched" +show-config --no-pager 2>&1) \
    || fail "ghostty +show-config failed for the coolnight config:
$resolved"
  resolved=$(printf '%s\n' "$resolved" | tr '[:upper:]' '[:lower:]')

  missing=""
  while IFS= read -r line; do
    printf '%s\n' "$resolved" | grep -qxF "$line" || missing="$missing
  $line"
  done <<<"$UPSTREAM_COOLNIGHT"
  [ -z "$missing" ] || fail "Ghostty did not resolve these upstream coolnight colors:$missing"

  out=$(ghostty_at "$tmp/alone" +show-config --no-pager 2>&1) \
    || fail "ghostty +show-config failed for a config holding only theme = coolnight:
$out"
  baseline=$(ghostty_at "$tmp/empty" +show-config --no-pager 2>&1) \
    || fail "ghostty +show-config failed for an empty config:
$baseline"
  extra=""
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    printf '%s\n' "$baseline" | grep -qxF "$line" && continue
    case " $COLOR_KEYS theme " in
      *" ${line%% =*} "*) : ;;
      *) extra="$extra
  $line" ;;
    esac
  done <<<"$out"
  [ -z "$extra" ] || fail "coolnight changes settings other than colors:$extra"

  pass "theme = coolnight resolves the upstream coolnight colors and changes nothing else"
}

test_ghostty_loads_the_tracked_config
test_coolnight_switch_resolves_the_upstream_colors

test_summary
