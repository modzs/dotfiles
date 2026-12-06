# lib/prompt-theme.zsh - switch the starship prompt theme without a rebuild.
#
# home.nix sources this from programs.zsh.initContent as
#
#   source prompt-theme.zsh <theme dir> <default theme>
#
# A theme is any <theme dir>/<name>.toml - home.nix generates one per entry in
# promptThemes - so the list of names lives only there, never in this file.
#
#   prompt-theme              print the current theme and the ones installed
#   prompt-theme <name>       switch this shell now and remember the choice
#
# Switching sets STARSHIP_CONFIG, which starship reads on every prompt, so the
# next prompt is already in the new theme. The choice is written to
# ${XDG_STATE_HOME:-$HOME/.local/state}/prompt-theme, and every new shell
# starts from it. A missing, unreadable or no longer installed choice falls
# back to the default.

typeset -g _prompt_theme_dir=$1
typeset -g _prompt_theme_default=$2

_prompt_theme_state_file() {
  print -r -- "${XDG_STATE_HOME:-$HOME/.local/state}/prompt-theme"
}

# True when $1 names an installed theme. The name is checked as a plain word
# first, so nothing like "../x" can point STARSHIP_CONFIG outside the theme dir.
_prompt_theme_installed() {
  emulate -L zsh -o extendedglob
  [[ $1 == [a-z0-9][a-z0-9-]# && -f $_prompt_theme_dir/$1.toml ]]
}

_prompt_theme_names() {
  emulate -L zsh
  local -a names
  names=( "$_prompt_theme_dir"/*.toml(N:t:r) )
  print -r -- "${(j:, :)names}"
}

_prompt_theme_apply() {
  typeset -g PROMPT_THEME=$1
  export STARSHIP_CONFIG=$_prompt_theme_dir/$1.toml
}

prompt-theme() {
  emulate -L zsh
  local state_file
  state_file=$(_prompt_theme_state_file)

  if (( $# == 0 )); then
    print -r -- "current: $PROMPT_THEME"
    print -r -- "available: $(_prompt_theme_names)"
    return 0
  fi
  if (( $# > 1 )); then
    print -ru2 -- "usage: prompt-theme [name]"
    return 2
  fi
  if ! _prompt_theme_installed "$1"; then
    print -ru2 -- "prompt-theme: unknown theme '$1' (available: $(_prompt_theme_names))"
    return 1
  fi

  _prompt_theme_apply "$1"
  if ! { mkdir -p -- "${state_file:h}" && print -r -- "$1" >| "$state_file"; } 2>/dev/null; then
    print -ru2 -- "prompt-theme: switched this shell to $1, but could not save it to $state_file; new shells keep the old theme"
    return 1
  fi
}

_prompt_theme_complete() {
  emulate -L zsh
  compadd -- "$_prompt_theme_dir"/*.toml(N:t:r)
}
(( $+functions[compdef] )) && compdef _prompt_theme_complete prompt-theme

# Start this shell in the remembered theme, or the default.
() {
  emulate -L zsh
  local saved state_file
  state_file=$(_prompt_theme_state_file)
  [[ -r $state_file ]] && IFS= read -r saved <"$state_file"
  if _prompt_theme_installed "$saved"; then
    _prompt_theme_apply "$saved"
  else
    _prompt_theme_apply "$_prompt_theme_default"
  fi
}
