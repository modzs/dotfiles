#!/usr/bin/env bash
# Behaviour tests for home/.ssh/config - the SSH client config home.nix links to ~/.ssh/config.
#
# Every check asks the real consumer, `ssh -G`, what it would do for a host, reading the tracked
# file through a symlink the same way the linked ~/.ssh/config is read. Nothing connects anywhere.
#
# Coverage:
# - winserv and win-core-infra resolve to user john, their own MagicDNS name, the 1Password
#   agent, only the key the agent offers for ~/.ssh/id_ed25519.pub, and the same keepalives;
# - the two hosts resolve identically apart from their name, so one cannot drift from the other;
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
    # ssh -G prints IdentityFile unexpanded, so the literal tilde is the expected value.
    # shellcheck disable=SC2088
    [ "$(option "$out" identityfile)" = "~/.ssh/id_ed25519.pub" ] \
      || fail "$host: IdentityFile is '$(option "$out" identityfile)', want ~/.ssh/id_ed25519.pub"
    [ "$(option "$out" identitiesonly)" = yes ] || fail "$host: IdentitiesOnly is not yes"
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

test_no_tailnet_address() {
  local host name
  for host in $HOSTS; do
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
test_no_tailnet_address

test_summary
