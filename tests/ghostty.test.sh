#!/usr/bin/env bash
# Behaviour tests for home/.config/ghostty - the directory home.nix links to ~/.config/ghostty.
#
# Ghostty itself decides what the files mean: `ghostty +validate-config` loads a config, follows
# its `theme` line and reports any unknown key or invalid value in either file, and
# `ghostty +show-config` prints the settings it resolved. Nothing is launched and no window opens.
#
# Coverage:
# - Ghostty loads the tracked config as it is;
# - switched to `theme = coolnight`, Ghostty finds the theme by its bare name in
#   ~/.config/ghostty/themes and resolves exactly the upstream coolnight colors, and the theme
#   changes nothing but colors;
# - the cyan-night, cyan-slate and cyan-deep themes the looks use each set all 16 palette slots and
#   the six other colors exactly once and nothing else, and Ghostty resolves each to its own colors;
# - the look include: with no ~/.local/state/ghostty/look.conf the tracked config resolves to Rose
#   Pine Moon, and a look.conf in the form `look` writes overrides the tracked theme line.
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
  ln -sn "$THEMES" "$1/ghostty/themes" || fail "could not link the themes directory"
}

# ghostty_at <dir> <action...>: runs Ghostty as if <dir> were the home directory, so it reads
# <dir>/ghostty from XDG_CONFIG_HOME and, on macOS, the per-user default file under <dir>/Library
# instead of the real ~/Library/Application Support/com.mitchellh.ghostty.
ghostty_at() {
  local dir=$1
  shift
  XDG_CONFIG_HOME="$dir" CFFIXED_USER_HOME="$dir" "$ghostty" "$@"
}

# assert_colors_only <theme>: a config holding only `theme = <theme>` changes nothing beyond what
# an empty config resolves but colors. Needs $ghostty and $tmp.
assert_colors_only() {
  local theme=$1 dir out baseline line extra=""
  dir="$tmp/alone-$theme"
  xdg_root "$dir"
  printf 'theme = %s\n' "$theme" >"$dir/ghostty/config"
  if [ ! -e "$tmp/empty" ]; then
    xdg_root "$tmp/empty"
    : >"$tmp/empty/ghostty/config"
  fi
  out=$(ghostty_at "$dir" +show-config --no-pager 2>&1) \
    || fail "ghostty +show-config failed for a config holding only theme = $theme:
$out"
  baseline=$(ghostty_at "$tmp/empty" +show-config --no-pager 2>&1) \
    || fail "ghostty +show-config failed for an empty config:
$baseline"
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    printf '%s\n' "$baseline" | grep -qxF "$line" && continue
    case " $COLOR_KEYS theme " in
      *" ${line%% =*} "*) : ;;
      *) extra="$extra
  $line" ;;
    esac
  done <<<"$out"
  [ -z "$extra" ] || fail "$theme changes settings other than colors:$extra"
}

test_coolnight_switch_resolves_the_upstream_colors() {
  local ghostty tmp out resolved line missing
  if ! ghostty=$(ghostty_bin); then
    skip "coolnight switch resolves the upstream colors (ghostty not installed)"
    return 0
  fi

  tmp=$(dotfiles_test_tmproot dotfiles-ghostty)
  xdg_root "$tmp/switched"
  sed -E 's|^theme = .*|theme = coolnight|' "$CONFIG" >"$tmp/switched/ghostty/config"
  grep -qxF 'theme = coolnight' "$tmp/switched/ghostty/config" \
    || fail "home/.config/ghostty/config has no 'theme = ...' line to switch"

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

  assert_colors_only coolnight

  pass "theme = coolnight resolves the upstream coolnight colors and changes nothing else"
}

LOOK_THEMES="cyan-night cyan-slate cyan-deep"

# The colors a theme file sets, lowercased the way +show-config prints them.
theme_colors() {
  grep -vE '^[[:space:]]*(#|$)' "$THEMES/$1" | tr '[:upper:]' '[:lower:]'
}

test_look_theme_files_are_complete() {
  local theme keys want slot
  for theme in $LOOK_THEMES; do
    [ -f "$THEMES/$theme" ] || fail "home/.config/ghostty/themes/$theme is missing"
    keys=$(theme_colors "$theme" | sed -E 's/^(palette = [0-9]+)=.*/\1/; /^palette/!s/ = .*//' | sort)
    want="background
cursor-color
cursor-text
foreground"
    for slot in 0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
      want="$want
palette = $slot"
    done
    want="$want
selection-background
selection-foreground"
    want=$(printf '%s\n' "$want" | sort)
    [ "$keys" = "$want" ] || fail "themes/$theme does not set exactly the 16 palette slots and six colors once each:
$(diff <(printf '%s\n' "$want") <(printf '%s\n' "$keys"))"
    theme_colors "$theme" | grep -vqE '^[a-z-]+ = (([0-9]|1[0-5])=)?#[0-9a-f]{6}$' \
      && fail "themes/$theme has a line that is not a #rrggbb color"
  done
  pass "themes $LOOK_THEMES each set all 16 palette slots and six colors, nothing else"
}

test_look_themes_resolve_their_colors() {
  local ghostty tmp theme resolved line missing
  if ! ghostty=$(ghostty_bin); then
    skip "look themes resolve their colors (ghostty not installed)"
    return 0
  fi
  tmp=$(dotfiles_test_tmproot dotfiles-ghostty-looks)
  for theme in $LOOK_THEMES; do
    xdg_root "$tmp/$theme"
    printf 'theme = %s\n' "$theme" >"$tmp/$theme/ghostty/config"
    resolved=$(ghostty_at "$tmp/$theme" +validate-config 2>&1) \
      || fail "Ghostty rejected theme = $theme:
$resolved"
    resolved=$(ghostty_at "$tmp/$theme" +show-config --no-pager 2>&1 | tr '[:upper:]' '[:lower:]')
    missing=""
    while IFS= read -r line; do
      printf '%s\n' "$resolved" | grep -qxF "$line" || missing="$missing
  $line"
    done <<<"$(theme_colors "$theme")"
    [ -z "$missing" ] || fail "Ghostty did not resolve these $theme colors:$missing"
    assert_colors_only "$theme"
  done
  pass "themes $LOOK_THEMES load in Ghostty, resolve their own colors and change nothing else"
}

# The include's path is literal in the tracked config, so HOME is pointed at the sandbox.
test_look_include_overrides_the_default() {
  local ghostty tmp out state
  if ! ghostty=$(ghostty_bin); then
    skip "look include overrides the default theme (ghostty not installed)"
    return 0
  fi
  tmp=$(dotfiles_test_tmproot dotfiles-ghostty-include)
  xdg_root "$tmp"
  cp "$CONFIG" "$tmp/ghostty/config" || fail "could not copy the tracked config"
  state="$tmp/.local/state/ghostty/look.conf"

  out=$(HOME="$tmp" ghostty_at "$tmp" +validate-config 2>&1) \
    || fail "Ghostty rejected the tracked config with no look.conf:
$out"
  out=$(HOME="$tmp" ghostty_at "$tmp" +show-config --no-pager 2>&1)
  printf '%s\n' "$out" | grep -qxF 'theme = Rose Pine Moon' \
    || fail "with no look.conf the tracked config does not resolve to Rose Pine Moon:
$(printf '%s\n' "$out" | grep '^theme')"

  mkdir -p "$(dirname "$state")"
  printf '# look: cyan-slate-cyan\ntheme = "cyan-slate"\n' >"$state"
  out=$(HOME="$tmp" ghostty_at "$tmp" +validate-config 2>&1) \
    || fail "Ghostty rejected the tracked config with a look.conf:
$out"
  out=$(HOME="$tmp" ghostty_at "$tmp" +show-config --no-pager 2>&1 | tr '[:upper:]' '[:lower:]')
  printf '%s\n' "$out" | grep -qxF 'theme = cyan-slate' \
    || fail "look.conf did not override the tracked theme: $(printf '%s\n' "$out" | grep '^theme')"
  printf '%s\n' "$out" | grep -qxF "$(theme_colors cyan-slate | grep '^background')" \
    || fail "look.conf selected cyan-slate but its background did not resolve"
  pass "look include: absent means Rose Pine Moon, present overrides the tracked theme"
}

test_ghostty_loads_the_tracked_config
test_coolnight_switch_resolves_the_upstream_colors
test_look_theme_files_are_complete
test_look_themes_resolve_their_colors
test_look_include_overrides_the_default

test_summary
