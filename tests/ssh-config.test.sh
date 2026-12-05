#!/usr/bin/env bash
# Behaviour tests for home/.ssh/config - the SSH client config home.nix links to ~/.ssh/config.
#
# Every check asks the real consumer, `ssh -G`, what it would do for a host, reading the tracked
# file through a symlink the same way the linked ~/.ssh/config is read. Nothing connects anywhere.
#
# Coverage:
# - winserv and win-core-infra resolve to user john, their own MagicDNS name, the 1Password
#   agent, no pinned key (Tailscale SSH authenticates them), and the same keepalives;
# - the two hosts resolve identically apart from their name, so one cannot drift from the other;
# - github.com and both seedboxes offer the per-device key ~/.ssh/device_ed25519.pub without
#   IdentitiesOnly, so a Mac lacking that file still falls back to the agent's keys;
# - winserv-fm reaches winserv as user fm with the same keepalives, no pinned key, strict
#   host-key checking, and no agent forwarding;
# - no host forwards the SSH agent;
# - no resolved HostName is a Tailscale (100.64.0.0/10) address - this is a public repo.
set -u

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

dotfiles_test_parse_args "$@"

CONFIG="$ROOT/home/.ssh/config"
HOSTS="winserv win-core-infra"

# Resolve a host the way ssh would, with the config linked rather than read in place.
resolve() {
  ssh -G -F "$LINK" "$1" 2>/dev/null </dev/null
}

# Value ssh resolved for one lowercase option key.
option() {
  printf '%s\n' "$1" | awk -v k="$2" '$1 == k { $1 = ""; sub(/^ /, ""); print; exit }'
}

if ! command -v ssh >/dev/null 2>&1; then
  skip "home/.ssh/config resolution (ssh not installed)"
  test_summary
  exit 0
fi

TMP_ROOT=$(dotfiles_test_tmproot dotfiles-ssh-config)
LINK="$TMP_ROOT/config"
ln -s "$CONFIG" "$LINK" || fail "could not link $CONFIG into the temp root"

# The IdentityFile list ssh resolved, in order.
identity_files() {
  printf '%s\n' "$1" | grep -E '^identityfile '
}

# ssh's built-in default key paths: what a host with nothing pinned resolves to.
DEFAULT_IDENTITY_FILES=$(identity_files "$(resolve some-unlisted-host)")
[ -n "$DEFAULT_IDENTITY_FILES" ] || fail "ssh -G listed no default IdentityFile for an unlisted host"

test_hosts_resolve_like_winserv() {
  local host out
  for host in $HOSTS; do
    out=$(resolve "$host") || fail "ssh -G rejected home/.ssh/config for $host"
    [ "$(option "$out" hostname)" = "$host" ] \
      || fail "$host: HostName is '$(option "$out" hostname)', want its MagicDNS name '$host'"
    [ "$(option "$out" user)" = john ] || fail "$host: User is '$(option "$out" user)', want john"
    [ "$(option "$out" identityagent)" = \
      "$HOME/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock" ] \
      || fail "$host: IdentityAgent is '$(option "$out" identityagent)', want the 1Password agent"
    [ "$(identity_files "$out")" = "$DEFAULT_IDENTITY_FILES" ] \
      || fail "$host: pins an IdentityFile, but Tailscale SSH needs none:
$(identity_files "$out")"
    [ "$(option "$out" identitiesonly)" = no ] || fail "$host: IdentitiesOnly is not no"
    [ "$(option "$out" serveraliveinterval)" = 30 ] || fail "$host: ServerAliveInterval is not 30"
    [ "$(option "$out" serveralivecountmax)" = 3 ] || fail "$host: ServerAliveCountMax is not 3"
  done
  pass "winserv and win-core-infra resolve to john@<MagicDNS name> via the 1Password agent"
}

test_hosts_do_not_drift() {
  local a b
  a=$(resolve winserv | grep -Ev '^(host|hostname) ')
  b=$(resolve win-core-infra | grep -Ev '^(host|hostname) ')
  [ -n "$a" ] || fail "ssh -G resolved nothing for winserv"
  [ "$a" = "$b" ] || fail "win-core-infra resolves differently from winserv beyond its name:
$(diff <(printf '%s\n' "$a") <(printf '%s\n' "$b"))"
  pass "win-core-infra resolves identically to winserv apart from its name"
}

test_device_key_hosts() {
  local host out
  for host in github.com ajax.bysh.me whatbox mandarin.whatbox.ca; do
    out=$(resolve "$host") || fail "ssh -G rejected home/.ssh/config for $host"
    # ssh -G prints IdentityFile unexpanded, so the literal tilde is the expected value.
    # shellcheck disable=SC2088
    printf '%s\n' "$out" | grep -qx 'identityfile ~/.ssh/device_ed25519.pub' \
      || fail "$host: does not offer ~/.ssh/device_ed25519.pub"
    [ "$(option "$out" identitiesonly)" = no ] \
      || fail "$host: IdentitiesOnly is set, so a Mac without device_ed25519.pub loses the agent"
    [ "$(option "$out" identityagent)" = \
      "$HOME/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock" ] \
      || fail "$host: IdentityAgent is '$(option "$out" identityagent)', want the 1Password agent"
  done
  [ "$(option "$(resolve ajax.bysh.me)" user)" = modzs ] || fail "ajax.bysh.me: User is not modzs"
  for host in whatbox mandarin.whatbox.ca; do
    out=$(resolve "$host")
    [ "$(option "$out" hostname)" = mandarin.whatbox.ca ] \
      || fail "$host: HostName is '$(option "$out" hostname)', want mandarin.whatbox.ca"
    [ "$(option "$out" user)" = jwiv ] || fail "$host: User is '$(option "$out" user)', want jwiv"
  done
  pass "github.com and both seedboxes offer the per-device key, falling back to the agent"
}

test_winserv_fm() {
  local out
  out=$(resolve winserv-fm) || fail "ssh -G rejected home/.ssh/config for winserv-fm"
  [ "$(option "$out" hostname)" = winserv ] \
    || fail "winserv-fm: HostName is '$(option "$out" hostname)', want winserv"
  [ "$(option "$out" user)" = fm ] || fail "winserv-fm: User is '$(option "$out" user)', want fm"
  [ "$(identity_files "$out")" = "$DEFAULT_IDENTITY_FILES" ] \
    || fail "winserv-fm: pins an IdentityFile, but Tailscale SSH needs none"
  [ "$(option "$out" identitiesonly)" = no ] || fail "winserv-fm: IdentitiesOnly is not no"
  [ "$(option "$out" serveraliveinterval)" = 30 ] || fail "winserv-fm: ServerAliveInterval is not 30"
  [ "$(option "$out" serveralivecountmax)" = 3 ] || fail "winserv-fm: ServerAliveCountMax is not 3"
  [ "$(option "$out" stricthostkeychecking)" = true ] \
    || fail "winserv-fm: StrictHostKeyChecking is '$(option "$out" stricthostkeychecking)', want yes"
  pass "winserv-fm reaches fm@winserv with strict host-key checking"
}

test_no_agent_forwarding() {
  local host
  for host in $HOSTS winserv-fm github.com ajax.bysh.me whatbox some-unlisted-host; do
    [ "$(option "$(resolve "$host")" forwardagent)" = no ] \
      || fail "$host: ForwardAgent is not no"
  done
  pass "no host forwards the SSH agent"
}

test_no_tailnet_address() {
  local host name
  for host in $HOSTS winserv-fm; do
    name=$(option "$(resolve "$host")" hostname)
    case $name in
      100.*)
        # 100.64.0.0/10: second octet 64-127.
        local second=${name#100.}
        second=${second%%.*}
        if [ "$second" -ge 64 ] 2>/dev/null && [ "$second" -le 127 ]; then
          fail "$host resolves to a Tailscale address ($name) in a public repo"
        fi
        ;;
    esac
  done
  pass "no host resolves to a Tailscale 100.64.0.0/10 address"
}

test_hosts_resolve_like_winserv
test_hosts_do_not_drift
test_device_key_hosts
test_winserv_fm
test_no_agent_forwarding
test_no_tailnet_address

test_summary
