# Vision

`dotfiles` exists so that a fresh Mac can become the owner's Mac with one command, the same way every time, and so that every change to it is reviewed text instead of a memory of what was clicked.
It serves one person: the owner, on personal Macs where coding agents also work unattended.
It turns a clean Apple Silicon Mac into a configured machine: system settings, apps, shell, editor, terminal, SSH and git setup, and the agent toolchain.
It owns exactly one thing: the declared definition of the owner's Mac.

## Declared, or written down

Everything installed or configured on the Mac is declared here, and a rebuild makes the machine match.
`homebrew.onActivation.cleanup = "zap"` is the enforcement: a Homebrew package the repo does not list is removed on the next switch, so nothing survives by being installed by hand.
A setting changed by hand on the live Mac is captured back into the config, so the next Mac gets it without clicking; drift is found by an audit on request, not by a standing script.
An app installed by hand is adopted and then declared, never wiped or installed twice.
What cannot be declared cleanly is a documented manual step with the exact command, never a half-managed file: an app's own profile, a settings file a tool rewrites for itself, an installer the repo cannot pin, a one-time restore such as `~/.ssh/config.local` from 1Password.
An app sold only in the App Store is a manual step by default; it is installed by the non-fatal step after the switch (`lib/mas-apps.sh`), never through `masApps`, only when the owner considers it essential and an install with it has been seen to work, because a failing `masApps` entry stops the whole switch.
An app whose settings the repo does not manage yet, such as Rex, stays unmanaged until the owner decides to take that step.
Removing something is a change to the config too, and the docs warn first when a removal takes data with it.
Evidence: [#2](https://github.com/jwiniv/dotfiles/pull/2), [#19](https://github.com/jwiniv/dotfiles/pull/19), [#21](https://github.com/jwiniv/dotfiles/pull/21), [#22](https://github.com/jwiniv/dotfiles/pull/22), [#23](https://github.com/jwiniv/dotfiles/pull/23), [#24](https://github.com/jwiniv/dotfiles/pull/24), [#26](https://github.com/jwiniv/dotfiles/pull/26), [#41](https://github.com/jwiniv/dotfiles/pull/41), [#44](https://github.com/jwiniv/dotfiles/pull/44), [#59](https://github.com/jwiniv/dotfiles/pull/59), [#61](https://github.com/jwiniv/dotfiles/pull/61), [#67](https://github.com/jwiniv/dotfiles/pull/67).

## Versions move only by commit

nixpkgs, nix-darwin, Home Manager and Homebrew itself are pinned by `flake.lock`, the npm agent CLIs by `npmGlobals`, and Neovim plugins by `lazy-lock.json`.
A routine rebuild never changes a pinned tool's behavior; a version moves when a commit moves it.
Pins stay exact even when bumping them is tedious; the remedy is a reviewed bump pull request, not a floating version.
Pins are refreshed on purpose and together, for example before a migration, not left to drift.
nixpkgs tracks the Darwin channel, so a rebuild downloads from the binary cache instead of compiling.
Anything the repo cannot pin, such as parsers compiled at runtime, is left out rather than added unpinned.
The one deliberate exception is Homebrew packages: they upgrade on every rebuild, because the owner chose current apps over frozen ones, and the command-line tools Homebrew installs stay there rather than moving to nixpkgs.
Evidence: [#2](https://github.com/jwiniv/dotfiles/pull/2), [#5](https://github.com/jwiniv/dotfiles/pull/5), [#7](https://github.com/jwiniv/dotfiles/pull/7), [#16](https://github.com/jwiniv/dotfiles/pull/16), [#17](https://github.com/jwiniv/dotfiles/pull/17), [#21](https://github.com/jwiniv/dotfiles/pull/21), [#29](https://github.com/jwiniv/dotfiles/pull/29), [#31](https://github.com/jwiniv/dotfiles/pull/31).

## Public to read, personal to run

The repo is public so people can read it and fork it; it takes no pull requests and no feature requests, and outside pull requests close automatically.
It stays specific to the owner: the username, machine name, apps and hosts are the owner's, and it is not generalized into a framework for other people's setups.
Nothing private is committed: no git identity, no secret, no email address, no tailnet address, no private host, no machine-specific absolute path.
Private values live in untracked per-machine files the config pulls in, such as `~/.gitconfig.local`, `~/.zshrc.local` and `~/.ssh/config.local`, with master copies in 1Password where a new Mac needs them.
When something private would have to be committed, it moves out to such a file; the repo does not go private, because a fresh Mac has to clone it before it holds any key.
State that a tool writes into a tracked file is ignored or undone, never committed.
Anything opinionated or costly that a fork would inherit is called out for forkers in the README.
Evidence: [#1](https://github.com/jwiniv/dotfiles/pull/1), [#4](https://github.com/jwiniv/dotfiles/pull/4), [#8](https://github.com/jwiniv/dotfiles/pull/8), [#9](https://github.com/jwiniv/dotfiles/pull/9), [#10](https://github.com/jwiniv/dotfiles/pull/10), [#20](https://github.com/jwiniv/dotfiles/pull/20), [#22](https://github.com/jwiniv/dotfiles/pull/22), [#30](https://github.com/jwiniv/dotfiles/pull/30), [#45](https://github.com/jwiniv/dotfiles/pull/45), [#67](https://github.com/jwiniv/dotfiles/pull/67).

## Agents work here unattended

The agent toolchain is part of the machine: declared, pinned and kept across every rebuild like any other package.
Claude, Codex and opencode share one agent policy.
A session hook a tool writes for itself is committed only when it is portable, with no machine-specific path, harmless on a Mac without the tool, and serves something the owner uses; each hook is judged on that test, not committed by rule.
Nothing on an agent's path waits for a person: git pushes over HTTPS through gh's credential helper, and commits are signed only in the folders the owner lists, so no agent stalls on a Touch ID prompt.
Private keys stay in 1Password: commits outside the listed folders, agents' included, are trusted through review, not through a signing key kept in a file.
High-agency defaults, such as skipping Claude's dangerous-mode prompt, are the owner's deliberate choice; they are flagged for forkers, not hardened away.
A rebuild never restarts shared agent infrastructure; a tool whose installer would, such as `no-mistakes`, stays a documented manual step.
Evidence: [#2](https://github.com/jwiniv/dotfiles/pull/2), [#6](https://github.com/jwiniv/dotfiles/pull/6), [#19](https://github.com/jwiniv/dotfiles/pull/19), [#28](https://github.com/jwiniv/dotfiles/pull/28), [#29](https://github.com/jwiniv/dotfiles/pull/29), [#30](https://github.com/jwiniv/dotfiles/pull/30), [#31](https://github.com/jwiniv/dotfiles/pull/31), [#39](https://github.com/jwiniv/dotfiles/pull/39), [#42](https://github.com/jwiniv/dotfiles/pull/42), [#64](https://github.com/jwiniv/dotfiles/pull/64).

## Only what is used stays

The machine carries what the owner actually uses; a tool that goes unused is removed, not kept just in case.
Setting up a fresh Mac is the repo's reason to exist, so its setup and migration guides count as used even when years pass between runs.
Trying something is welcome and cheap, and so is backing it out: a trial that does not stick is removed in full, with its docs and tests.
Built-in defaults beat custom layers: Ghostty's own theme and font, and a prompt in ANSI colors that follows whichever terminal draws it.
A switcher, theme system or other extra layer needs a real use that the defaults cannot cover.
A tool that causes more trouble than it is worth is dropped, not worked around.
Familiar beats pure: Homebrew stays first on `PATH` because it is the tool the owner knows best, as long as nothing breaks.
Evidence: [#35](https://github.com/jwiniv/dotfiles/pull/35), [#36](https://github.com/jwiniv/dotfiles/pull/36), [#46](https://github.com/jwiniv/dotfiles/pull/46), [#51](https://github.com/jwiniv/dotfiles/pull/51), [#52](https://github.com/jwiniv/dotfiles/pull/52), [#53](https://github.com/jwiniv/dotfiles/pull/53), [#55](https://github.com/jwiniv/dotfiles/pull/55), [#56](https://github.com/jwiniv/dotfiles/pull/56), [#57](https://github.com/jwiniv/dotfiles/pull/57), [#58](https://github.com/jwiniv/dotfiles/pull/58), [#62](https://github.com/jwiniv/dotfiles/pull/62), [#63](https://github.com/jwiniv/dotfiles/pull/63).

## Failures are loud, tests run the real thing

A script checks what it needs before it asks for a password, and when it cannot go on it says why and what to do next.
After a failed switch, the last line printed is the failure, never friendly advice.
`bootstrap.sh` and `rebuild.sh` run on the bash 3.2 that macOS ships, and every shell script is linted in CI.
Tests drive the real tools, such as `ssh -G`, git, Neovim, an interactive zsh and the evaluated Nix config, and check behavior, not source text.
A check that could not run reports a skip, never a pass, and CI fails on any skip.
A doc that misstates the setup is a bug, and each procedure lives in exactly one document.
Evidence: [#1](https://github.com/jwiniv/dotfiles/pull/1), [#3](https://github.com/jwiniv/dotfiles/pull/3), [#6](https://github.com/jwiniv/dotfiles/pull/6), [#11](https://github.com/jwiniv/dotfiles/pull/11), [#12](https://github.com/jwiniv/dotfiles/pull/12), [#13](https://github.com/jwiniv/dotfiles/pull/13), [#15](https://github.com/jwiniv/dotfiles/pull/15), [#16](https://github.com/jwiniv/dotfiles/pull/16), [#18](https://github.com/jwiniv/dotfiles/pull/18), [#20](https://github.com/jwiniv/dotfiles/pull/20), [#22](https://github.com/jwiniv/dotfiles/pull/22), [#30](https://github.com/jwiniv/dotfiles/pull/30).

## Scope

`dotfiles` is not a general framework, not a starter kit, and not open to outside contributions; bugs arrive as issues.
It configures the owner's personal Apple Silicon Macs; it has no Linux, WSL or Intel path, and it is not for employer-managed or MDM machines.
It configures the Mac as an SSH client; the servers it reaches, including their shell and editor setup, are set up elsewhere and appear here only as host entries.
It defines the owner's personal Mac only: an always-on agent machine is set up elsewhere, like the servers.
An app's own data stays the app's: the repo may set an app's policy and preferences before its first start, but never manages the files the app writes for itself.
Secrets and private hosts stay in 1Password and untracked local files.

A change aligns when it brings a fresh Mac closer to the owner's live Mac, keeps every version pinned or deliberately chosen, keeps private data out, keeps agents running unattended, or removes something unused.
A change should be resisted when it leaves something installed or configured outside the repo, lets a rebuild change a tool's behavior silently, commits private or machine-specific state, adds a layer the owner does not use, or makes a failure quieter.
