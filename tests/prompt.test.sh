#!/usr/bin/env bash
# Behaviour tests for the shell's look: the starship prompt and the zsh syntax
# highlighting home.nix configures.
#
# Nothing here reads home.nix as text. nix builds the real ~/.config/starship.toml
# and ~/.zshrc Home Manager would install, plus the starship that config runs
# with, so the checks see exactly what a terminal on the machine would.
#
# Coverage:
# - the prompt opens with a segment holding only the OS logo (Apple here), and
#   an arrow in its color leads into the path segment;
# - inside a git repo the prompt is one line: the path shortened fish-style
#   (~/Developer/superlogical/rex-docs -> ~/D/s/rex-docs), an arrow into the
#   git segment holding the branch glyph and name, and a closing arrow in the
#   git segment's color;
# - the branch name is shown whole, slashes included, without its upstream's
#   name and without the commit hash;
# - on a detached HEAD the git segment holds the 7-character commit hash instead;
# - in a repo with no commits yet the git segment holds the branch name;
# - outside a repo there is no git segment and the closing arrow takes the path
#   segment's color;
# - after a failed command an exit-status segment appears, and the closing arrow
#   takes its color;
# - the right prompt is the date and time;
# - every color is one of the terminal theme's 16, never a fixed 24-bit or
#   256-color code, so the prompt follows the theme of the terminal showing it;
# - in an interactive zsh, the command word is left plain while its arguments
#   (existing paths included) and options are cyan;
# - in that same zsh, Homebrew's directories stay ahead of the npm and Nix ones on
#   PATH, where `brew shellenv` in /etc/zshrc puts them.
set -u

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

dotfiles_test_parse_args "$@"

if ! command -v nix >/dev/null 2>&1; then
  skip "starship prompt and zsh highlighting (nix not found)"
  test_summary
  exit 0
fi

FLAKE_USER=$(sed -nE 's/^[[:space:]]*user = "([^"]+)";.*/\1/p' "$ROOT/flake.nix" | head -n1)
[ -n "$FLAKE_USER" ] || fail "could not read the user from flake.nix"
HM="$ROOT#darwinConfigurations.mac.config.home-manager.users.$FLAKE_USER"

STARSHIP_TOML=$(nix build --no-link --print-out-paths --no-write-lock-file \
  "$HM.home.file.\"/Users/$FLAKE_USER/.config/starship.toml\".source" 2>/dev/null) \
  || fail "could not build the generated starship.toml from the flake"
STARSHIP_PKG=$(nix build --no-link --print-out-paths --no-write-lock-file \
  "$HM.programs.starship.package" 2>/dev/null) \
  || fail "could not build the starship package the config uses"
STARSHIP=$STARSHIP_PKG/bin/starship
[ -x "$STARSHIP" ] || fail "no starship binary at $STARSHIP"

TMP_ROOT=$(dotfiles_test_tmproot dotfiles-prompt)
TMP_ROOT=$(cd -P "$TMP_ROOT" && pwd) || fail "could not resolve the temp root"
SB_HOME=$TMP_ROOT/home
REPO=$SB_HOME/Developer/superlogical/rex-docs
EMPTY_REPO=$SB_HOME/empty
PLAIN=$SB_HOME/Downloads
mkdir -p "$REPO" "$EMPTY_REPO" "$PLAIN"
git -C "$EMPTY_REPO" init -q -b main || fail "git init failed"
git -C "$REPO" init -q -b main || fail "git init failed"
git -C "$REPO" -c user.name=t -c user.email=t@example.invalid -c commit.gpgSign=false \
  commit -q --allow-empty -m init || fail "git commit failed"
HASH=$(git -C "$REPO" rev-parse --short=7 HEAD)
# A long branch name with a slash, tracking an upstream of another name.
SLASH_REPO=$SB_HOME/slash
SLASH_BRANCH=feature/a-long-branch-name-that-must-not-be-shortened-in-the-prompt
git clone -q "$REPO" "$SLASH_REPO" 2>/dev/null || fail "git clone failed"
git -C "$SLASH_REPO" checkout -q -b "$SLASH_BRANCH" --track origin/main || fail "git checkout failed"
DETACHED_REPO=$SB_HOME/detached
git clone -q "$REPO" "$DETACHED_REPO" 2>/dev/null || fail "git clone failed"
git -C "$DETACHED_REPO" checkout -q --detach || fail "git checkout --detach failed"

# Colors, as starship writes them: the SGR codes of the ANSI colors named in the
# palette in home.nix. A segment's color is a background in the segment itself
# and a foreground in the arrow that leaves it.
TEXT_FG=30             # black
OS_BG=100 OS_FG=90     # OS segment, bright black
LOGO_FG=97             # OS logo, bright white
SEG_BG=44 SEG_FG=34    # path segment, blue
GIT_BG=102 GIT_FG=92   # git segment, bright green
ERR_BG=41 ERR_FG=31    # exit-status segment, red
CLOCK_FG=94            # date and time, bright blue
ARROW=$(printf '\356\202\260')  # U+E0B0
BRANCH=$(printf '\356\202\240')  # U+E0A0
APPLE=$(printf '\357\205\271')   # U+F179

# prompt <dir> <status> [--right]: the prompt with zsh's %{ %} wrappers
# removed and ESC shown as "E", so it can be matched as plain text.
prompt() {
  (cd "$1" && env -u STARSHIP_SESSION_KEY HOME="$SB_HOME" STARSHIP_CONFIG="$STARSHIP_TOML" \
    STARSHIP_CACHE="$TMP_ROOT/cache" "$STARSHIP" prompt --status="$2" ${3:+"$3"}) \
    | sed -e 's/%{//g' -e 's/%}//g' | tr '\033' 'E'
}

in_repo=$(prompt "$REPO" 0)
case $in_repo in
  "E[${OS_BG};${LOGO_FG}m $APPLE E[${SEG_BG};${OS_FG}m${ARROW}"*"E[1;${TEXT_FG}m ~/D/s/rex-docs "*)
    pass "the Apple logo comes first, with an arrow in its segment's color into the path" ;;
  *) fail "unexpected start of the prompt: $in_repo" ;;
esac
case $in_repo in
  *"$HASH"*) fail "on a branch, the prompt still shows the commit hash: $in_repo" ;;
  *" ~/D/s/rex-docs "*"E[${GIT_BG};${SEG_FG}m${ARROW}E[${TEXT_FG}m $BRANCH main "*"E[${GIT_FG}m${ARROW}"*)
    pass "on a branch: shortened path, arrow into the git segment with the branch name, closing arrow in green" ;;
  *) fail "in a repo, unexpected prompt: $in_repo" ;;
esac
case $in_repo in
  *$'\n'*) fail "the prompt spans more than one line: $in_repo" ;;
  *) pass "the prompt is a single line" ;;
esac

slash=$(prompt "$SLASH_REPO" 0)
case $slash in
  *"$HASH"*|*main*) fail "on a branch with a slash, the prompt shows the commit hash or the upstream: $slash" ;;
  *"E[${GIT_BG};${SEG_FG}m${ARROW}E[${TEXT_FG}m $BRANCH $SLASH_BRANCH "*"E[${GIT_FG}m${ARROW}"*)
    pass "on a branch with a slash: the whole name, without the upstream's" ;;
  *) fail "on a branch with a slash, unexpected prompt: $slash" ;;
esac

detached=$(prompt "$DETACHED_REPO" 0)
case $detached in
  *"$BRANCH"*|*HEAD*|*main*) fail "on a detached HEAD, the prompt has a branch segment: $detached" ;;
  *"E[${GIT_BG};${SEG_FG}m${ARROW}E[${TEXT_FG}m "*" $HASH "*"E[${GIT_FG}m${ARROW}"*)
    pass "on a detached HEAD: the commit hash and no branch segment" ;;
  *) fail "on a detached HEAD, unexpected prompt: $detached" ;;
esac

outside=$(prompt "$PLAIN" 0)
case $outside in
  *"$HASH"*|*"E[${GIT_BG};"*) fail "outside a repo, the prompt still has a git segment: $outside" ;;
  *" ~/Downloads "*"E[${SEG_FG}m${ARROW}"*) pass "outside a repo: no git segment, closing arrow in the path segment's color" ;;
  *) fail "outside a repo, unexpected prompt: $outside" ;;
esac

empty=$(prompt "$EMPTY_REPO" 0)
case $empty in
  *" ~/empty "*"E[${GIT_BG};${SEG_FG}m${ARROW}E[${TEXT_FG}m $BRANCH main "*"E[${GIT_FG}m${ARROW}"*)
    pass "in a repo with no commits: the branch name, closing arrow in green" ;;
  *) fail "in a repo with no commits, unexpected prompt: $empty" ;;
esac

failed=$(prompt "$REPO" 1)
case $failed in
  *"E[${ERR_BG};${GIT_FG}m${ARROW}E[1;${TEXT_FG}m "*" 1 "*"E[${ERR_FG}m${ARROW}"*)
    pass "after a failed command: an exit-status segment, closing arrow in red" ;;
  *) fail "after a failed command, unexpected prompt: $failed" ;;
esac

right=$(prompt "$REPO" 0 --right)
if printf '%s' "$right" | grep -Eq "E\[${CLOCK_FG}m"'[A-Z][a-z]{2} [A-Z][a-z]{2} [0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2} [0-9]{4}'; then
  pass "the right prompt is the date and time, in bright blue"
else
  fail "the right prompt is not a date and time in bright blue: $right"
fi

# A fixed color is 38 or 48 (foreground or background) followed by 2 (24-bit)
# or 5 (256-color).
fixed=$(printf '%s\n' "$in_repo" "$slash" "$detached" "$outside" "$empty" "$failed" "$right" \
  | grep -E 'E\[([0-9]+[;:])*[34]8[;:][25][;:]')
if [ -z "$fixed" ]; then
  pass "every color comes from the terminal's theme: no 24-bit or 256-color code"
else
  fail "the prompt has fixed colors, which ignore the terminal's theme: $fixed"
fi

# zsh highlighting, read from zsh itself: an interactive zsh runs the built
# .zshrc, a line is typed into it, and a key bound to a small widget writes
# zsh-syntax-highlighting's $region_highlight to a file.
if ! command -v zsh >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1; then
  skip "zsh highlighting of commands and arguments (zsh or python3 not found)"
  test_summary
  exit 0
fi

ZSHRC=$(nix build --no-link --print-out-paths --no-write-lock-file \
  "$HM.home.file.\"./.zshrc\".source" 2>/dev/null) \
  || fail "could not build the generated .zshrc from the flake"
HL_OUT=$TMP_ROOT/region_highlight
PATH_OUT=$TMP_ROOT/path
READY=$TMP_ROOT/ready
NPM_BIN=/Users/$FLAKE_USER/.npm-global/bin
NIX_BIN=/etc/profiles/per-user/$FLAKE_USER/bin
# shellcheck disable=SC2088
LINE='echo alpha -b --json ~/Downloads beta'
# The $path, $BUFFER and $region_highlight below are zsh's, expanded there.
# shellcheck disable=SC2016
{
  # PATH as it stands when ~/.zshrc starts on the real machine: the session
  # variables, then `brew shellenv` in /etc/zshrc putting Homebrew in front.
  printf 'path=(/opt/homebrew/bin /opt/homebrew/sbin %q %q $path)\n' "$NPM_BIN" "$NIX_BIN"
  printf 'source %q\nHISTFILE=%q\n' "$ZSHRC" "$TMP_ROOT/zsh_history"
  printf 'print -rl -- $path >%q\n' "$PATH_OUT"
  # Nothing is written unless zsh holds exactly the line that was typed.
  printf '_dump_highlight() { [[ $BUFFER == %q ]] && (( $#region_highlight )) && print -rl -- "${region_highlight[@]}" >%q; }\n' "$LINE" "$HL_OUT"
  printf 'zle -N _dump_highlight\nbindkey "^Xh" _dump_highlight\n'
  # The first precmd runs once every startup file is done.
  printf '_ready() { : >%q; }\nprecmd_functions+=(_ready)\n' "$READY"
} >"$SB_HOME/.zshrc"

python3 -I - "$SB_HOME" "$HL_OUT" "$LINE" "$READY" <<'PY' || fail "could not drive an interactive zsh"
import os, pty, select, sys, time
home, out, line, ready = sys.argv[1:5]
pid, fd = pty.fork()
if pid == 0:
    os.environ.update(HOME=home, ZDOTDIR=home, TERM="xterm-256color", PATH=os.environ["PATH"])
    os.execvp("zsh", ["zsh", "-i"])
# Where a completion directory belongs to another user - Homebrew's, on a Mac
# with more than one account - each compinit stops to ask whether to go on, and
# takes the next key typed as the answer. Answer it as a person would, and type
# the line only once startup is over.
QUESTION = b"or abort compinit [n]? "
seen = b""
def drain(seconds):
    global seen
    end = time.time() + seconds
    while time.time() < end:
        if select.select([fd], [], [], 0.1)[0]:
            try:
                seen += os.read(fd, 65536)
            except OSError:
                return
            if QUESTION in seen:
                seen = seen.split(QUESTION, 1)[1]
                os.write(fd, b"y")
deadline = time.time() + 30
while not os.path.exists(ready):
    if time.time() > deadline:
        sys.exit("zsh did not finish starting: %r" % seen[-500:])
    drain(0.2)
os.write(fd, line.encode())
drain(1)
deadline = time.time() + 15
while time.time() < deadline and not os.path.exists(out):
    os.write(fd, b"\x18h")
    drain(1)
os.write(fd, b"\x15exit\r")
drain(1)
if not os.path.exists(out):
    sys.exit("zsh never held the typed line, highlighted: %r" % seen[-500:])
PY

# region_highlight entries are "<start> <end> <style>[ memo=...]", offsets into
# the typed line.
style_of() {
  sed -nE "s/^$1 $2 ([^ ]+).*/\\1/p" "$HL_OUT" | tail -n1
}
cmd_style=$(style_of 0 4)
case $cmd_style in
  ''|none) pass "zsh: the command word is left plain" ;;
  *) fail "zsh: the command word is styled '$cmd_style': $(cat "$HL_OUT")" ;;
esac
ok=1
for span in '5 10' '11 13' '14 20' '21 32' '33 37'; do
  # shellcheck disable=SC2086
  case ",$(style_of $span)," in
    *,fg=cyan,*) ;;
    *) ok=0 ;;
  esac
done
if [ "$ok" = 1 ]; then
  pass "zsh: arguments and options are cyan"
else
  fail "zsh: arguments and options are not all cyan: $(cat "$HL_OUT")"
fi

ours=$(grep -xF -e "$NPM_BIN" -e "$NIX_BIN" -e /opt/homebrew/bin -e /opt/homebrew/sbin "$PATH_OUT")
if [ "$ours" = "$(printf '%s\n' /opt/homebrew/bin /opt/homebrew/sbin "$NPM_BIN" "$NIX_BIN")" ]; then
  pass "zsh: Homebrew comes before the npm and Nix directories on PATH"
else
  fail "zsh: Homebrew is not ahead of the npm and Nix directories on PATH: $(tr '\n' ':' <"$PATH_OUT")"
fi

test_summary
