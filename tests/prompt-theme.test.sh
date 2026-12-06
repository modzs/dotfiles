#!/usr/bin/env bash
# Behaviour tests for the starship prompt themes and `prompt-theme`.
#
# The theme files are not read out of home.nix as text. nix builds the real
# ~/.config/starship/<name>.toml files Home Manager would install, a TOML
# parser reads them, and the starship this flake pins renders a prompt with
# each one, so the checks see what a shell on the machine would. The switcher
# is the real lib/prompt-theme.zsh, run by zsh from a sandboxed HOME.
#
# Coverage:
# - both themes, cyan and rose-pine-moon, are installed, parse as TOML, and
#   share one layout: the files differ only in their palette;
# - every color a style names is defined in each theme's palette, and the pinned
#   starship renders both themes in their own colors without a warning;
# - the separators are exact at a repo root, deeper in a repo than the
#   directory truncation length, and outside any repo;
# - shells that never run prompt-theme still get the default theme;
# - prompt-theme switches the running shell, remembers the choice for new
#   shells, prints the current theme and the options with no argument, and
#   rejects an unknown name (or a path) without changing anything;
# - a remembered theme that is no longer installed falls back to the default.
set -u

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

dotfiles_test_parse_args "$@"

THEMES="cyan rose-pine-moon"
DEFAULT_THEME=rose-pine-moon

# A resolved path, so HOME and what starship prints agree on macOS, where the
# temp directory sits behind the /var -> /private/var symlink.
TMP_ROOT=$(dotfiles_test_tmproot dotfiles-prompt-theme)
TMP_ROOT=$(cd -P "$TMP_ROOT" && pwd) || fail "could not resolve the temp root"

# --- the generated theme files ------------------------------------------------

FLAKE_USER=$(sed -nE 's/^[[:space:]]*user = "([^"]+)";.*/\1/p' "$ROOT/flake.nix" | head -n1)
[ -n "$FLAKE_USER" ] || fail "could not read the user from flake.nix"
HM_USER="$ROOT#darwinConfigurations.mac.config.home-manager.users.$FLAKE_USER"

# Builds the theme files into $TMP_ROOT/themes and the pinned starship into
# $STARSHIP. Returns non-zero, having reported the skip, when nix is missing.
THEME_DIR=$TMP_ROOT/themes
STARSHIP=
build_themes() {
  local name path
  if ! command -v nix >/dev/null 2>&1; then
    return 1
  fi
  mkdir -p "$THEME_DIR"
  for name in $THEMES; do
    path=$(nix build --no-link --print-out-paths --no-write-lock-file \
      "$HM_USER.xdg.configFile.\"starship/$name.toml\".source" 2>/dev/null) \
      || fail "could not build ~/.config/starship/$name.toml from the flake"
    cp "$path" "$THEME_DIR/$name.toml"
  done
  STARSHIP=$(nix build --no-link --print-out-paths --no-write-lock-file \
    "$HM_USER.programs.starship.package" 2>/dev/null)/bin/starship \
    || fail "could not build the flake's starship"
  [ -x "$STARSHIP" ] || fail "the flake's starship package has no bin/starship"
}

test_themes_share_one_layout() {
  local out
  if ! python3 -c 'import tomllib' >/dev/null 2>&1; then
    skip "theme files: one layout, full palettes (python3 with tomllib not found)"
    return 0
  fi
  # shellcheck disable=SC2086
  out=$(python3 - "$THEME_DIR" $THEMES <<'PY' 2>&1
import re, sys, tomllib
theme_dir, names = sys.argv[1], sys.argv[2:]
layouts = {}
for name in names:
    with open(f"{theme_dir}/{name}.toml", "rb") as f:
        cfg = tomllib.load(f)
    if cfg.get("palette") != name:
        sys.exit(f"{name}.toml selects palette {cfg.get('palette')!r}, not {name!r}")
    palette = cfg.get("palettes", {}).get(name)
    if not palette:
        sys.exit(f"{name}.toml defines no palette named {name!r}")
    layout = {k: v for k, v in cfg.items() if k not in ("palette", "palettes")}
    used = set(re.findall(r"\b(?:fg|bg):([a-z_]+)", repr(layout)))
    missing = sorted(used - palette.keys())
    if missing:
        sys.exit(f"{name}.toml uses colors its palette does not define: {', '.join(missing)}")
    layouts[name] = layout
first = names[0]
for name in names[1:]:
    if layouts[name] != layouts[first]:
        sys.exit(f"{name}.toml and {first}.toml differ outside their palettes")
PY
  ) || fail "theme files: $out"
  pass "theme files: $THEMES parse, share one layout and define every color they use"
}

# "#8be9fd" -> "38;2;139;233;253" with the given SGR prefix (38 fg, 48 bg).
sgr_color() {
  printf '%s;2;%d;%d;%d' "$1" "0x${2:1:2}" "0x${2:3:2}" "0x${2:5:2}"
}

# The palette value of one color in one theme file.
palette_color() {
  sed -nE "s/^$2 = \"(#[0-9a-f]{6})\"$/\\1/p" "$THEME_DIR/$1.toml"
}

# The powerline arrow U+E0B0 the layout separates blocks with.
ARROW=$(printf '\356\202\260')
ESC=$(printf '\033')

# The SGR starship emits for an arrow in one theme's fg color: on another of
# its colors when a bg is given, else on the terminal background (after a reset).
arrow_in() {
  local fg
  fg=$(sgr_color 38 "$(palette_color "$1" "$2")")
  if [ -n "${3:-}" ]; then
    printf '%s[%s;%sm%s' "$ESC" "$(sgr_color 48 "$(palette_color "$1" "$3")")" "$fg" "$ARROW"
  else
    printf '%s[0m%s[%sm%s' "$ESC" "$ESC" "$fg" "$ARROW"
  fi
}

# Renders the left (or, with --right, right) prompt for one theme in one
# directory, with zsh's %{ %} wrappers stripped so only the SGR codes remain.
render() {
  local name=$1 dir=$2 out
  shift 2
  out=$(cd "$dir" && HOME=$STARSHIP_HOME STARSHIP_CONFIG=$THEME_DIR/$name.toml \
    STARSHIP_CACHE=$TMP_ROOT/starship-cache "$STARSHIP" prompt "$@" 2>>"$RENDER_ERR") \
    || fail "starship failed to render $name in $dir: $(cat "$RENDER_ERR")"
  out=${out//%\{/}
  printf '%s' "${out//%\}/}"
}

# Inside a repo, at the root and deeper than directory.truncation_length, the
# directory hands over to git with one arrow on git's background, and the
# prompt closes on git's arrow; outside a repo there is no git block and the
# directory closes itself. No directory arrow may sit on the terminal
# background next to a git block.
test_starship_renders_each_theme() {
  local name repo deep outside branch left right color dir
  STARSHIP_HOME=$TMP_ROOT/starship-home
  repo=$STARSHIP_HOME/project
  deep=$repo/a/b/c/d
  outside=$STARSHIP_HOME/elsewhere
  mkdir -p "$deep" "$outside"
  dotfiles_git_init_commit "$repo" >/dev/null
  printf '{}\n' >"$repo/package.json"
  branch=$(git -C "$repo" symbolic-ref --short HEAD) || fail "fixture repo has no branch"
  for name in $THEMES; do
    RENDER_ERR=$TMP_ROOT/starship-$name.err
    : >"$RENDER_ERR"
    left=$(render "$name" "$repo" --status 0)
    right=$(render "$name" "$repo" --right)
    for color in os_bg version_bg directory_bg git_bg; do
      assert_contains "$left" "$(sgr_color 48 "$(palette_color "$name" "$color")")" \
        "$name: the prompt has no block in its $color color"
    done
    # shellcheck disable=SC2088 # starship's own "~", not a path to expand
    assert_contains "$left" "~/project" "$name: the prompt shows no directory"
    assert_contains "$right" "$(sgr_color 38 "$(palette_color "$name" date_fg)")" \
      "$name: the right prompt is not in its date color"
    for dir in "$repo" "$deep"; do
      [ "$dir" = "$repo" ] || left=$(render "$name" "$dir" --status 0)
      assert_contains "$left" "$(arrow_in "$name" directory_bg git_bg)" \
        "$name in ${dir#"$STARSHIP_HOME"/}: no arrow from the directory into the git block"
      assert_contains "$left" "± $branch" "$name in ${dir#"$STARSHIP_HOME"/}: the prompt shows no git branch"
      assert_not_contains "$left" "$(arrow_in "$name" directory_bg)" \
        "$name in ${dir#"$STARSHIP_HOME"/}: a directory arrow sits on the terminal background"
      case $left in
        *"$(arrow_in "$name" git_bg)${ESC}[0m ") : ;;
        *) fail "$name in ${dir#"$STARSHIP_HOME"/}: the prompt does not end on the git arrow: $left" ;;
      esac
    done
    left=$(render "$name" "$outside" --status 0)
    assert_not_contains "$left" "±" "$name outside a repo: the prompt shows a git block"
    assert_not_contains "$left" "$(sgr_color 48 "$(palette_color "$name" git_bg)")" \
      "$name outside a repo: the prompt has a block in its git color"
    case $left in
      *"$(arrow_in "$name" directory_bg)${ESC}[0m ") : ;;
      *) fail "$name outside a repo: the prompt does not end on the directory arrow: $left" ;;
    esac
    [ ! -s "$RENDER_ERR" ] || fail "starship warned while rendering $name: $(cat "$RENDER_ERR")"
  done
  pass "starship: every theme renders in its own colors, warning-free, with exact separators in, deep in and outside a repo"
}

test_default_theme_without_prompt_theme() {
  local value
  value=$(nix eval --raw --no-write-lock-file "$HM_USER.home.sessionVariables.STARSHIP_CONFIG" 2>/dev/null) \
    || fail "could not evaluate STARSHIP_CONFIG from the flake"
  case $value in
    */.config/starship/$DEFAULT_THEME.toml) : ;;
    *) fail "a shell that does not run prompt-theme gets STARSHIP_CONFIG=$value, not the $DEFAULT_THEME theme" ;;
  esac
  pass "default: shells outside zsh start in $DEFAULT_THEME"
}

if build_themes; then
  test_themes_share_one_layout
  test_starship_renders_each_theme
  test_default_theme_without_prompt_theme
else
  skip "theme files: build, parse and render (nix not found)"
fi

# --- prompt-theme ---------------------------------------------------------------

# The switcher only cares that <name>.toml exists, so these fixtures need no
# nix and keep this half of the suite running without it.
SWITCH_DIR=$TMP_ROOT/switch-themes
SWITCH_HOME=$TMP_ROOT/switch-home
mkdir -p "$SWITCH_DIR" "$SWITCH_HOME"
for name in $THEMES; do
  printf '# %s\n' "$name" >"$SWITCH_DIR/$name.toml"
done
STATE_FILE=$SWITCH_HOME/.local/state/prompt-theme

# Runs zsh code in a fresh shell that has sourced lib/prompt-theme.zsh the way
# home.nix does, with a clean environment and the sandboxed HOME. The zsh
# snippets here and below are single-quoted on purpose: zsh expands them.
# shellcheck disable=SC2016
in_zsh() {
  env -i HOME="$SWITCH_HOME" PATH=/usr/bin:/bin zsh -f -c \
    'source "$1" "$2" "$3" || exit 99; shift 3; eval "$1"' \
    zsh "$ROOT/lib/prompt-theme.zsh" "$SWITCH_DIR" "$DEFAULT_THEME" "$1" 2>&1
}

# shellcheck disable=SC2016
test_prompt_theme() {
  local out
  if ! command -v zsh >/dev/null 2>&1; then
    skip "prompt-theme: switch, remember, reject (zsh not found)"
    return 0
  fi

  out=$(in_zsh 'print -r -- "$STARSHIP_CONFIG"')
  [ "$out" = "$SWITCH_DIR/$DEFAULT_THEME.toml" ] \
    || fail "with nothing chosen, a new shell starts with STARSHIP_CONFIG=$out, not $DEFAULT_THEME"
  pass "prompt-theme: a new shell with nothing chosen starts in $DEFAULT_THEME"

  out=$(in_zsh 'prompt-theme cyan && print -r -- "$STARSHIP_CONFIG"') \
    || fail "prompt-theme cyan failed: $out"
  [ "$out" = "$SWITCH_DIR/cyan.toml" ] \
    || fail "prompt-theme cyan left STARSHIP_CONFIG at $out"
  [ "$(cat "$STATE_FILE" 2>/dev/null)" = cyan ] \
    || fail "prompt-theme cyan did not record cyan in $STATE_FILE"
  pass "prompt-theme: switches the running shell and records the choice"

  out=$(in_zsh 'print -r -- "$STARSHIP_CONFIG"')
  [ "$out" = "$SWITCH_DIR/cyan.toml" ] \
    || fail "a new shell after prompt-theme cyan starts with STARSHIP_CONFIG=$out"
  pass "prompt-theme: new shells start in the last choice"

  out=$(in_zsh 'prompt-theme')
  assert_contains "$out" "current: cyan" "prompt-theme with no argument does not print the current theme: $out"
  assert_contains "$out" "available: cyan, rose-pine-moon" \
    "prompt-theme with no argument does not list the themes: $out"
  pass "prompt-theme: no argument prints the current theme and the options"

  for name in nope ../switch-themes/cyan "cyan rose-pine-moon"; do
    if out=$(in_zsh "prompt-theme '$name'; s=\$?; print -r -- \"\$STARSHIP_CONFIG\"; exit \$s"); then
      fail "prompt-theme accepted '$name': $out"
    fi
    assert_contains "$out" "unknown theme '$name'" "prompt-theme '$name' did not name the problem: $out"
    assert_contains "$out" "$SWITCH_DIR/cyan.toml" "prompt-theme '$name' changed STARSHIP_CONFIG: $out"
    [ "$(cat "$STATE_FILE")" = cyan ] || fail "prompt-theme '$name' changed the recorded choice"
  done
  pass "prompt-theme: unknown names and paths are rejected and change nothing"

  printf 'retired-theme\n' >"$STATE_FILE"
  out=$(in_zsh 'print -r -- "$STARSHIP_CONFIG"')
  [ "$out" = "$SWITCH_DIR/$DEFAULT_THEME.toml" ] \
    || fail "a recorded theme that is not installed left STARSHIP_CONFIG=$out"
  pass "prompt-theme: a recorded theme that is no longer installed falls back to $DEFAULT_THEME"
}

test_prompt_theme

test_summary
