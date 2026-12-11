#!/usr/bin/env bash
# lib/mas-apps.sh - install the Mac App Store apps this repo wants, as a step
# that can never fail a switch.
#
# Sourced by bootstrap.sh and rebuild.sh, which call `mas_apps_install` only
# after a successful switch. The apps are deliberately NOT declared in
# nix-darwin's `homebrew.masApps`: there a failing `mas install` (App Store not
# signed in, app not owned, an App Store error) aborts the whole activation
# before Home Manager links a single config, which is how a fresh-Mac bootstrap
# once ended with every config looking missing. Here a failure prints the
# manual next step and returns 0, so the caller's exit status stays the
# switch's.
#
# `mas` comes from nixpkgs through home.packages. A shell opened before the
# switch that installed it does not have it on PATH, so the per-user profile
# Home Manager writes is checked too. `mas install` needs root; the absolute
# path is what goes to sudo, for the reason rebuild.sh gives.
#
# Must stay bash 3.2 compatible (see AGENTS.md).

# "<App Store id> <app name as installed in /Applications>", one per line.
# mas can only install an app the signed-in Apple ID already owns; it cannot
# buy one.
MAS_APPS='417375580 BetterSnapTool'

# Where an app counts as installed, and the Home Manager profile holding mas.
# Overridable so tests can point them at a sandbox.
MAS_APPS_DIR=${MAS_APPS_DIR:-/Applications}
MAS_APPS_PROFILE=${MAS_APPS_PROFILE:-/etc/profiles/per-user/$(id -un)}

mas_apps_find_mas() {
  local found
  found=$(command -v mas 2>/dev/null || true)
  if [ -z "$found" ] && [ -x "$MAS_APPS_PROFILE/bin/mas" ]; then
    found="$MAS_APPS_PROFILE/bin/mas"
  fi
  printf '%s' "$found"
}

# mas_apps_install [indent]
# Always returns 0.
mas_apps_install() {
  local indent=${1:-} mas_bin id name failed=""
  mas_bin=$(mas_apps_find_mas)

  while read -r id name; do
    [ -n "$id" ] || continue
    [ -d "$MAS_APPS_DIR/$name.app" ] && continue
    if [ -z "$mas_bin" ]; then
      failed="$failed $name"
      continue
    fi
    echo "${indent}Installing $name from the Mac App Store..."
    if ! sudo "$mas_bin" install "$id"; then
      failed="$failed $name"
    fi
  done <<EOF
$MAS_APPS
EOF

  if [ -n "$failed" ]; then
    echo "${indent}Not installed from the Mac App Store:$failed"
    if [ -z "$mas_bin" ]; then
      echo "${indent}mas was not found; open a new terminal and re-run ./rebuild.sh."
    fi
    echo "${indent}The switch itself succeeded. Sign in to the App Store with the Apple ID"
    echo "${indent}that owns the app, then re-run ./rebuild.sh (see HOW-TO.md,"
    echo "${indent}\"Set Up BetterSnapTool\")."
  fi
  return 0
}
