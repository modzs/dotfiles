#!/usr/bin/env bash
# Behaviour tests for the git config home.nix generates: commit signing per
# folder, gh's credential helper, and delta as the pager.
#
# Nothing here reads home.nix as text. nix builds the real ~/.config/git/config
# Home Manager would install - include files and all - and real git runs
# against it from a sandboxed HOME, so the checks see exactly what a commit on
# the machine would. The 1Password signer is swapped for a stand-in that logs
# its arguments and writes a placeholder signature; no key, agent or prompt is
# involved.
#
# Coverage:
# - a commit in a folder listed in signedRepoDirs (~/dotfiles/) is signed, with
#   the device key ~/.ssh/device_ed25519.pub; so is an annotated tag there;
# - the same repo reached through the ~/.dotfiles symlink is still signed;
# - a commit in any other repo is not signed and never calls the signer:
#   a plain clone elsewhere, a folder whose name merely starts with "dotfiles",
#   and a linked worktree of an unlisted clone (where agents work);
# - gh's credential helper is declared for github.com and gist.github.com, so
#   `gh auth login` has nothing to write into the read-only store link;
# - delta pages git's diffs (diff, show, log, blame and add -p), with
#   navigate and line numbers on, and real git output renders through it.
set -u

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

dotfiles_test_parse_args "$@"

if ! command -v nix >/dev/null 2>&1; then
  skip "generated git config: signing and credential helper (nix not found)"
  test_summary
  exit 0
fi

FLAKE_USER=$(sed -nE 's/^[[:space:]]*user = "([^"]+)";.*/\1/p' "$ROOT/flake.nix" | head -n1)
[ -n "$FLAKE_USER" ] || fail "could not read the user from flake.nix"

# `build`, not `eval`: the includeIf entries point at store files that only
# exist once built. Building the config file builds them with it.
GIT_CONFIG_FILE=$(nix build --no-link --print-out-paths --no-write-lock-file \
  "$ROOT#darwinConfigurations.mac.config.home-manager.users.$FLAKE_USER.xdg.configFile.\"git/config\".source" \
  2>/dev/null) || fail "could not build the generated git config from the flake"
[ -f "$GIT_CONFIG_FILE" ] || fail "nix built no git config file: $GIT_CONFIG_FILE"

# A resolved path, so HOME and the paths git discovers agree on macOS, where
# the temp directory sits behind the /var -> /private/var symlink.
TMP_ROOT=$(dotfiles_test_tmproot dotfiles-git-signing)
TMP_ROOT=$(cd -P "$TMP_ROOT" && pwd) || fail "could not resolve the temp root"
SB_HOME=$TMP_ROOT/home
SIGNER_LOG=$TMP_ROOT/signer.log
mkdir -p "$SB_HOME/.config/git" "$SB_HOME/.ssh"
cp "$GIT_CONFIG_FILE" "$SB_HOME/.config/git/config"
printf 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDotfilesTestPlaceholderKeyNotRealXXXXXXX test\n' \
  >"$SB_HOME/.ssh/device_ed25519.pub"
printf '[user]\n\tname = dotfiles-test\n\temail = dotfiles-test@example.invalid\n' \
  >"$SB_HOME/.gitconfig.local"

# git calls the signer as `<program> -Y sign -n git -f <key> <buffer>` and reads
# the signature from <buffer>.sig.
cat >"$TMP_ROOT/signer" <<SIGNER
#!/bin/sh
printf '%s\n' "\$*" >>"$SIGNER_LOG"
for last; do :; done
printf -- '-----BEGIN SSH SIGNATURE-----\ndotfiles-test\n-----END SSH SIGNATURE-----\n' >"\$last.sig"
SIGNER
chmod +x "$TMP_ROOT/signer"

# git with only the generated config in play: no system or real user config,
# and the signer program pointed at the stand-in. Everything else - the key,
# the includeIf conditions, the gpgsign switches - comes from the built file.
sbgit() {
  env -u GIT_DIR -u GIT_WORK_TREE -u GIT_CONFIG_GLOBAL \
    HOME="$SB_HOME" XDG_CONFIG_HOME="$SB_HOME/.config" GIT_CONFIG_NOSYSTEM=1 \
    GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=gpg.ssh.program GIT_CONFIG_VALUE_0="$TMP_ROOT/signer" \
    git "$@"
}

new_repo() {
  mkdir -p "$1"
  sbgit -C "$1" init -q || fail "git init failed in $1"
}

# Commit in a directory and report whether the new commit carries a signature.
commit_in() {
  local dir=$1
  : >"$SIGNER_LOG"
  printf '%s\n' "$RANDOM" >>"$dir/file"
  sbgit -C "$dir" add file || fail "git add failed in $dir"
  sbgit -C "$dir" commit -qm "test" || fail "git commit failed in $dir"
}

head_is_signed() {
  sbgit -C "$1" cat-file commit HEAD | grep -q '^gpgsig '
}

test_listed_folder_signs_with_device_key() {
  new_repo "$SB_HOME/dotfiles"
  commit_in "$SB_HOME/dotfiles"
  head_is_signed "$SB_HOME/dotfiles" \
    || fail "a commit in ~/dotfiles (listed in signedRepoDirs) was not signed"
  assert_contains "$(cat "$SIGNER_LOG")" "-f $SB_HOME/.ssh/device_ed25519.pub" \
    "the signer was not handed the device key ~/.ssh/device_ed25519.pub: $(cat "$SIGNER_LOG")"
  pass "signing: a commit in a listed folder is signed with the device key"
}

test_listed_folder_signs_annotated_tags() {
  : >"$SIGNER_LOG"
  sbgit -C "$SB_HOME/dotfiles" tag -a -m "test" v-test || fail "git tag -a failed in ~/dotfiles"
  sbgit -C "$SB_HOME/dotfiles" cat-file tag v-test | grep -q 'BEGIN SSH SIGNATURE' \
    || fail "an annotated tag in ~/dotfiles was not signed"
  pass "signing: an annotated tag in a listed folder is signed"
}

test_listed_folder_through_dotfiles_symlink() {
  ln -s "$SB_HOME/dotfiles" "$SB_HOME/.dotfiles" || fail "could not create the ~/.dotfiles symlink"
  commit_in "$SB_HOME/.dotfiles"
  head_is_signed "$SB_HOME/.dotfiles" \
    || fail "a commit made through the ~/.dotfiles symlink was not signed"
  pass "signing: the listed repo reached through ~/.dotfiles is still signed"
}

# Unsigned and no signer call at all: a call is what would raise the 1Password
# prompt, so "unsigned" alone is not enough.
assert_unsigned() {
  local dir=$1 what=$2
  ! head_is_signed "$dir" || fail "$what was signed"
  [ ! -s "$SIGNER_LOG" ] || fail "$what called the signer: $(cat "$SIGNER_LOG")"
}

test_unlisted_clone_does_not_sign() {
  new_repo "$SB_HOME/code/project"
  commit_in "$SB_HOME/code/project"
  assert_unsigned "$SB_HOME/code/project" "a commit in an unlisted repo"
  pass "signing: a commit outside the listed folders is not signed"
}

test_name_prefix_does_not_match() {
  new_repo "$SB_HOME/dotfiles-work"
  commit_in "$SB_HOME/dotfiles-work"
  assert_unsigned "$SB_HOME/dotfiles-work" "a commit in ~/dotfiles-work (only a name prefix of ~/dotfiles)"
  pass "signing: a folder that only shares the listed name's prefix is not signed"
}

test_worktree_of_unlisted_clone_does_not_sign() {
  local clone=$SB_HOME/firstmate/projects/dotfiles wt=$SB_HOME/.treehouse/pool/1/dotfiles
  new_repo "$clone"
  commit_in "$clone"
  mkdir -p "$(dirname "$wt")"
  sbgit -C "$clone" worktree add -q --detach "$wt" || fail "git worktree add failed"
  commit_in "$wt"
  assert_unsigned "$wt" "a commit in a linked worktree of an unlisted clone"
  pass "signing: a linked worktree of an unlisted clone is not signed"
}

test_gh_credential_helper_declared() {
  local host helpers expected
  expected=$(printf '\n!/opt/homebrew/bin/gh auth git-credential')
  for host in https://github.com https://gist.github.com; do
    helpers=$(sbgit config --get-all "credential.$host.helper") \
      || fail "no credential helper is declared for $host"
    [ "$helpers" = "$expected" ] \
      || fail "credential.$host.helper is not [\"\", gh auth git-credential]: $helpers"
  done
  [ "$(sbgit config --get credential.https://github.com.helper)" = "!/opt/homebrew/bin/gh auth git-credential" ] \
    || fail "git does not resolve gh as the github.com credential helper"
  pass "credentials: gh's helper is declared for github.com and gist.github.com"
}

# Home Manager sets a pager per command rather than core.pager. It is the
# store path written into the config, so running it also proves the build put
# delta on disk.
test_delta_is_the_pager() {
  local key pager out
  pager=$(sbgit config --get pager.diff) || fail "no pager is set for git diff"
  case $pager in
    /nix/store/*/bin/delta) : ;;
    *) fail "pager.diff is not delta: $pager" ;;
  esac
  for key in pager.show pager.log pager.blame; do
    [ "$(sbgit config --get "$key")" = "$pager" ] || fail "$key does not page through delta"
  done
  [ "$(sbgit config --get interactive.diffFilter)" = "$pager --color-only" ] \
    || fail "interactive.diffFilter is not delta --color-only, so add -p is not highlighted"
  [ "$(sbgit config --type=bool --get delta.navigate)" = true ] || fail "delta.navigate is not on"
  [ "$(sbgit config --type=bool --get delta.line-numbers)" = true ] || fail "delta.line-numbers is not on"

  # git only starts a pager when stdout is a terminal, so feed a real diff to
  # the configured pager command directly. delta reads its [delta] options from
  # the same generated config, so the line-number gutter (the dotted column)
  # proves line-numbers took effect, and the absent `diff --git` line proves
  # delta rendered the diff instead of passing it through.
  printf 'changed\n' >>"$SB_HOME/code/project/file"
  out=$(sbgit -C "$SB_HOME/code/project" diff --no-color \
    | (cd "$SB_HOME/code/project" && env HOME="$SB_HOME" XDG_CONFIG_HOME="$SB_HOME/.config" \
        GIT_CONFIG_NOSYSTEM=1 "$pager" --paging=never)) || fail "delta failed on a git diff"
  assert_contains "$out" "changed" "delta did not show the change: [$out]"
  assert_contains "$out" "⋮" "delta drew no line numbers, so it did not read delta.line-numbers: [$out]"
  assert_not_contains "$out" "diff --git" "delta passed the raw diff through: [$out]"
  sbgit -C "$SB_HOME/code/project" checkout -q -- file || fail "could not reset the fixture file"
  pass "pager: delta pages git with navigate and line numbers on"
}

test_listed_folder_signs_with_device_key
test_listed_folder_signs_annotated_tags
test_listed_folder_through_dotfiles_symlink
test_unlisted_clone_does_not_sign
test_name_prefix_does_not_match
test_worktree_of_unlisted_clone_does_not_sign
test_gh_credential_helper_declared
test_delta_is_the_pager

test_summary
