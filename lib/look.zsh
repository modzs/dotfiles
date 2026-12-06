# lib/look.zsh - switch the whole terminal look: a Ghostty theme paired with a
# starship prompt theme, by one name.
#
# home.nix sources this from programs.zsh.initContent right after
# lib/prompt-theme.zsh, whose prompt-theme function it calls.
#
#   look              print the current look and the ones available
#   look <name>       switch to that look
#
# A look's name is <ghostty theme>-<prompt theme>, with "rpm" short for Rose
# Pine Moon. The table below is the only list of looks.
#
# Switching does two things:
# - runs `prompt-theme <prompt>`, so this shell's next prompt is already in the
#   new theme and new shells start in it;
# - writes `theme = <ghostty theme>` to ~/.local/state/ghostty/look.conf, which
#   the tracked home/.config/ghostty/config includes after its own default
#   theme. The tracked config is never edited.
# Ghostty only re-reads its config on a reload, and on macOS the one way to ask
# for that from a shell is AppleScript, which needs an Automation permission
# grant, so `look` prints the reload key (cmd+shift+,) instead.
#
# The state path is fixed rather than following XDG_STATE_HOME because the
# Ghostty config names it literally and Ghostty cannot read the environment.
# With no state file, the look is the tracked default, rpm-rpm.

typeset -ga _look_names=(
  cyan-night-cyan cyan-night-rpm
  cyan-slate-cyan cyan-slate-rpm
  cyan-deep-cyan  cyan-deep-rpm
  rpm-rpm
)
typeset -gA _look_ghostty=(
  cyan-night-cyan cyan-night       cyan-night-rpm cyan-night
  cyan-slate-cyan cyan-slate       cyan-slate-rpm cyan-slate
  cyan-deep-cyan  cyan-deep        cyan-deep-rpm  cyan-deep
  rpm-rpm         "Rose Pine Moon"
)
typeset -gA _look_prompt=(
  cyan-night-cyan cyan             cyan-night-rpm rose-pine-moon
  cyan-slate-cyan cyan             cyan-slate-rpm rose-pine-moon
  cyan-deep-cyan  cyan             cyan-deep-rpm  rose-pine-moon
  rpm-rpm         rose-pine-moon
)
typeset -g _look_default=rpm-rpm

# True when $1 is exactly one of the names above. Matched against the list,
# never used as a subscript first: "*" or "@" as a subscript means every key.
_look_known() {
  [[ -n $1 ]] && (( ${_look_names[(Ie)$1]} ))
}

_look_state_file() {
  print -r -- "$HOME/.local/state/ghostty/look.conf"
}

# The look recorded in the state file, the default when there is none, or
# "unknown" when the file exists but names no look in the table.
_look_current() {
  emulate -L zsh
  local state_file line name=
  state_file=$(_look_state_file)
  if [[ ! -e $state_file ]]; then
    print -r -- "$_look_default"
    return 0
  fi
  while IFS= read -r line; do
    if [[ $line == '# look: '* ]]; then
      name=${line#'# look: '}
      break
    fi
  done <"$state_file" 2>/dev/null
  if _look_known "$name"; then
    print -r -- "$name"
  else
    print -r -- unknown
  fi
}

look() {
  emulate -L zsh
  local name state_file tmp

  if (( $# == 0 )); then
    print -r -- "current: $(_look_current)"
    print -r -- "available: ${(j:, :)_look_names}"
    return 0
  fi
  if (( $# > 1 )); then
    print -ru2 -- "usage: look [name]"
    return 2
  fi
  name=$1
  if ! _look_known "$name"; then
    print -ru2 -- "look: unknown look '$name' (available: ${(j:, :)_look_names})"
    return 1
  fi

  # Written to a temp file and renamed, so a Ghostty reload never reads half a file.
  state_file=$(_look_state_file)
  tmp=$state_file.tmp.$$
  if ! {
    mkdir -p -- "${state_file:h}" &&
      print -r -- "# Written by the look shell command (lib/look.zsh); edit with: look <name>" >| "$tmp" &&
      print -r -- "# look: $name" >> "$tmp" &&
      print -r -- "theme = \"${_look_ghostty[$name]}\"" >> "$tmp" &&
      mv -f -- "$tmp" "$state_file"
  } 2>/dev/null; then
    rm -f -- "$tmp" 2>/dev/null
    print -ru2 -- "look: could not write $state_file; nothing was changed"
    return 1
  fi

  prompt-theme "${_look_prompt[$name]}" || return 1
  print -r -- "look: $name - press cmd+shift+, in Ghostty to reload its colors"
}

_look_complete() {
  compadd -- "${_look_names[@]}"
}
if (( $+functions[compdef] )); then
  compdef _look_complete look
fi
