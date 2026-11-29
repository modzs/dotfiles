#!/usr/bin/env bash
# lib/wezterm-shadow.sh - warn about a ~/.wezterm.lua that hides the managed
# WezTerm config.
#
# WezTerm tries $HOME/.wezterm.lua before $XDG_CONFIG_HOME/wezterm/wezterm.lua
# and loads the first one it finds, so a stray ~/.wezterm.lua - left over from
# before this repo, or written by a WezTerm tutorial - silently replaces the
# ~/.config/wezterm config home.nix links in. Nothing fails; the terminal just
# stops looking the way this repo says it should.
#
# Sourced by bootstrap.sh and rebuild.sh, which both call it after a successful
# switch, for the same reason lib/git-identity.sh is shared: one definition, so
# the two scripts cannot drift apart. It only reports. Moving the file aside is
# the user's call, because it may hold settings they want to keep.
#
# Must stay bash 3.2 compatible - see AGENTS.md.

# $1 (optional) is a prefix for every line, so bootstrap.sh can indent it under
# its step headings.
wezterm_shadow_report() {
  local indent=${1:-}
  local stray="$HOME/.wezterm.lua"
  # -L as well as -e: a dangling symlink still makes WezTerm skip the managed
  # config, it then fails to load and falls back to built-in defaults.
  if [ -e "$stray" ] || [ -L "$stray" ]; then
    echo "${indent}Heads up: ~/.wezterm.lua exists, and WezTerm reads it instead of the"
    echo "${indent}~/.config/wezterm config this repo manages. Move it aside to use the"
    echo "${indent}managed config:"
    echo "${indent}  mv ~/.wezterm.lua ~/.wezterm.lua.bak"
  fi
  return 0
}
