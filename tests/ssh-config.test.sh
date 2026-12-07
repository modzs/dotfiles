#!/usr/bin/env bash
# Behaviour tests for home/.ssh/config - the SSH client config home.nix links to ~/.ssh/config.
#
# Every check asks the real consumer, `ssh -G`, what it would do for a host. Nothing connects
# anywhere. ssh expands the Include's ~ from the passwd database, not $HOME, so the checks read a
# copy whose Include points into a temp root instead of at this machine's real
# ~/.ssh/config.local: no machine's private hosts can change what the tracked file is tested to do.
#
# Coverage:
# - winserv and win-core-infra resolve to user john, their own MagicDNS name, the 1Password
#   agent, no pinned key (Tailscale SSH authenticates them), and the same keepalives;
# - the two hosts resolve identically apart from their name, so one cannot drift from the other;
# - github.com offers the per-device key ~/.ssh/device_ed25519.pub without IdentitiesOnly, so a
#   Mac lacking that file still falls back to the agent's keys;
# - winserv-fm reaches winserv as user fm with the same keepalives, no pinned key, strict
#   host-key checking, and no agent forwarding;
# - win-pc resolves to user jw, its own MagicDNS name, the 1Password agent, only the per-device key
#   (IdentitiesOnly), and the same keepalives;
# - no host forwards the SSH agent;
# - no resolved HostName is a Tailscale (100.64.0.0/10) address - this is a public repo;
# - ssh resolves cleanly when ~/.ssh/config.local is absent, and when present its hosts take
#   effect while the Host * defaults (1Password agent, no agent forwarding) and the tracked host
#   blocks (winserv stays user john) still win over anything it sets for the same host.
set -u

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

dotfiles_test_parse_args "$@"

CONFIG="$ROOT/home/.ssh/config"
HOSTS="winserv win-core-infra"

# Resolve a host the way ssh would, from the copy whose Include points at $LOCAL.
resolve() {
  ssh -G -F "$COPY" "$1" 2>/dev/null </dev/null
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
COPY="$TMP_ROOT/config"
LOCAL="$TMP_ROOT/config.local"
INCLUDE_LINE='    Include ~/.ssh/config.local'
sed "s|^$INCLUDE_LINE\$|    Include $LOCAL|" "$CONFIG" >"$COPY" \
  || fail "could not copy $CONFIG into the temp root"
grep -qxF "    Include $LOCAL" "$COPY" \
  || fail "home/.ssh/config has no '$INCLUDE_LINE' line to redirect"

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

test_github_device_key() {
  local out
  out=$(resolve github.com) || fail "ssh -G rejected home/.ssh/config for github.com"
  # ssh -G prints IdentityFile unexpanded, so the literal tilde is the expected value.
  # shellcheck disable=SC2088
  printf '%s\n' "$out" | grep -qx 'identityfile ~/.ssh/device_ed25519.pub' \
    || fail "github.com: does not offer ~/.ssh/device_ed25519.pub"
  [ "$(option "$out" identitiesonly)" = no ] \
    || fail "github.com: IdentitiesOnly is set, so a Mac without device_ed25519.pub loses the agent"
  [ "$(option "$out" identityagent)" = \
    "$HOME/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock" ] \
    || fail "github.com: IdentityAgent is '$(option "$out" identityagent)', want the 1Password agent"
  pass "github.com offers the per-device key, falling back to the agent"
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

test_win_pc() {
  local out
  out=$(resolve win-pc) || fail "ssh -G rejected home/.ssh/config for win-pc"
  [ "$(option "$out" hostname)" = win-pc ] \
    || fail "win-pc: HostName is '$(option "$out" hostname)', want its MagicDNS name 'win-pc'"
  [ "$(option "$out" user)" = jw ] || fail "win-pc: User is '$(option "$out" user)', want jw"
  [ "$(option "$out" identityagent)" = \
    "$HOME/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock" ] \
    || fail "win-pc: IdentityAgent is '$(option "$out" identityagent)', want the 1Password agent"
  # shellcheck disable=SC2088
  [ "$(identity_files "$out")" = 'identityfile ~/.ssh/device_ed25519.pub' ] \
    || fail "win-pc: does not pin exactly ~/.ssh/device_ed25519.pub:
$(identity_files "$out")"
  [ "$(option "$out" identitiesonly)" = yes ] || fail "win-pc: IdentitiesOnly is not yes"
  [ "$(option "$out" serveraliveinterval)" = 30 ] || fail "win-pc: ServerAliveInterval is not 30"
  [ "$(option "$out" serveralivecountmax)" = 3 ] || fail "win-pc: ServerAliveCountMax is not 3"
  pass "win-pc resolves to jw@win-pc with only the per-device key"
}

test_no_agent_forwarding() {
  local host
  for host in $HOSTS winserv-fm win-pc github.com some-unlisted-host; do
    [ "$(option "$(resolve "$host")" forwardagent)" = no ] \
      || fail "$host: ForwardAgent is not no"
  done
  pass "no host forwards the SSH agent"
}

test_no_tailnet_address() {
  local host name
  for host in $HOSTS winserv-fm win-pc; do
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

test_missing_local_is_skipped() {
  local err
  [ ! -e "$LOCAL" ] || fail "the temp config.local already exists"
  err=$(ssh -G -F "$COPY" some-unlisted-host 2>&1 >/dev/null </dev/null) \
    || fail "ssh -G failed when ~/.ssh/config.local is absent: $err"
  # ssh warns on a non-tty stdin; anything else on stderr would be a complaint about the config.
  err=$(printf '%s\n' "$err" | grep -v 'Pseudo-terminal will not be allocated' || true)
  [ -z "$err" ] || fail "ssh -G complained when ~/.ssh/config.local is absent: $err"
  pass "a machine without ~/.ssh/config.local resolves hosts without error"
}

# Run last: it creates $LOCAL, which every earlier check expects to be absent.
test_local_hosts_take_effect() {
  local out
  cat >"$LOCAL" <<'EOF'
Host private-example
    HostName private.example.invalid
    User someone
    IdentityFile ~/.ssh/device_ed25519.pub
    IdentityAgent /nonexistent/other-agent.sock
    ForwardAgent yes

Host winserv
    User someone-else
EOF
  out=$(resolve private-example) || fail "ssh -G rejected a config.local host"
  [ "$(option "$out" hostname)" = private.example.invalid ] \
    || fail "config.local host: HostName is '$(option "$out" hostname)', want its own"
  [ "$(option "$out" user)" = someone ] \
    || fail "config.local host: User is '$(option "$out" user)', want its own"
  # shellcheck disable=SC2088
  printf '%s\n' "$out" | grep -qx 'identityfile ~/.ssh/device_ed25519.pub' \
    || fail "config.local host: its IdentityFile was not applied"
  [ "$(option "$out" identityagent)" = \
    "$HOME/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock" ] \
    || fail "config.local host: IdentityAgent is '$(option "$out" identityagent)', but Host * should win"
  [ "$(option "$out" forwardagent)" = no ] \
    || fail "config.local host: ForwardAgent is not no, but Host * should win"
  [ "$(option "$(resolve github.com)" user)" != someone ] \
    || fail "config.local's host settings leaked into github.com"
  [ "$(option "$(resolve winserv)" user)" = john ] \
    || fail "winserv: User is '$(option "$(resolve winserv)" user)', but the tracked block should win over config.local"
  pass "config.local hosts take effect, after the Host * defaults and tracked host blocks"
}

test_hosts_resolve_like_winserv
test_hosts_do_not_drift
test_github_device_key
test_winserv_fm
test_win_pc
test_no_agent_forwarding
test_no_tailnet_address
test_missing_local_is_skipped
test_local_hosts_take_effect

test_summary
