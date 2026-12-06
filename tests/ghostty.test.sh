#!/usr/bin/env bash
# Behaviour tests for home/.config/ghostty - the directory home.nix links to ~/.config/ghostty.
#
# Ghostty itself decides what the files mean: `ghostty +validate-config` loads a config, follows
# its `theme` line and reports any unknown key or invalid value in either file. Nothing is
# launched and no window opens.
#
# Coverage:
# - the coolnight theme sets all 16 palette entries, each exactly once, plus the background,
#   foreground, cursor and selection colors, and nothing but colors;
# - Ghostty loads the tracked config as it is;
# - Ghostty loads the tracked config switched to coolnight the way HOW-TO.md describes, which
#   proves the theme file parses, since a theme that fails to load fails validation.
set -u

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

dotfiles_test_parse_args "$@"

CONFIG="$ROOT/home/.config/ghostty/config"
THEME="$ROOT/home/.config/ghostty/themes/coolnight"

COLOR_KEYS="background foreground cursor-color cursor-text selection-background selection-foreground"

# Keys the theme sets, one per line, from its `key = value` lines.
theme_keys() {
  awk -F= '/^[[:space:]]*#/ || NF < 2 { next } { gsub(/[[:space:]]/, "", $1); print $1 }' "$THEME"
}

test_coolnight_sets_every_color_and_only_colors() {
  local key index count
  [ -f "$THEME" ] || fail "home/.config/ghostty/themes/coolnight is missing"

  for key in $COLOR_KEYS; do
    count=$(theme_keys | grep -cxF "$key")
    [ "$count" = 1 ] || fail "coolnight sets $key $count times, want exactly once"
  done

  index=0
  while [ "$index" -le 15 ]; do
    count=$(grep -cE "^palette[[:space:]]*=[[:space:]]*$index=#[0-9A-Fa-f]{6}[[:space:]]*\$" "$THEME")
    [ "$count" = 1 ] || fail "coolnight sets palette $index $count times, want exactly once"
    index=$((index + 1))
  done

  for key in $(theme_keys | sort -u); do
    case " $COLOR_KEYS palette " in
      *" $key "*) : ;;
      *) fail "coolnight sets '$key', but a theme here carries colors only" ;;
    esac
  done
  pass "coolnight sets all 16 palette entries and the six base colors, and only colors"
}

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

test_ghostty_loads_the_config_and_the_coolnight_switch() {
  local ghostty tmp switched out
  if ! ghostty=$(ghostty_bin); then
    skip "Ghostty config and coolnight validation (ghostty not installed)"
    return 0
  fi

  out=$("$ghostty" +validate-config --config-file="$CONFIG" 2>&1) \
    || fail "Ghostty rejected home/.config/ghostty/config:
$out"

  # Ghostty resolves a bare theme name against ~/.config/ghostty/themes, which is this machine's
  # linked checkout rather than the tree under test, so the copy names the theme by path.
  tmp=$(dotfiles_test_tmproot dotfiles-ghostty)
  switched="$tmp/config"
  sed -E "s|^theme = .*|theme = $THEME|" "$CONFIG" >"$switched" \
    || fail "could not copy $CONFIG into the temp root"
  grep -qxF "theme = $THEME" "$switched" \
    || fail "home/.config/ghostty/config has no 'theme = ...' line to switch"

  out=$("$ghostty" +validate-config --config-file="$switched" 2>&1) \
    || fail "Ghostty rejected the config switched to coolnight:
$out"
  pass "Ghostty loads the tracked config and the config switched to coolnight"
}

test_coolnight_sets_every_color_and_only_colors
test_ghostty_loads_the_config_and_the_coolnight_switch

test_summary
