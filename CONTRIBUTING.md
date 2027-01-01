# Contributing

BattleBuddy is a retail-only World of Warcraft addon. Report bugs and ideas through the issue templates. Before changing code, read the [agent guide](AGENTS.md): product rules, what may not be copied from other addons, the retail API rules and the simulator.

## Setup

You need `bash`, `git`, `lua5.1`, `luac5.1`, `luacheck`, `python3`, `jq` and `rsync`.

Git hooks are optional and also need `lefthook`, `gitleaks`, `shellcheck`, `yq` and `actionlint`. Install them with `lefthook install` in your own clone, never from a git worktree: every worktree shares `.git/hooks`. Do not bypass them.

To look up Blizzard's UI code and get WoW API completion in your editor:

```sh
scripts/ui-source.sh update
```

## Check and test

```sh
scripts/check.sh           # compile, TOC file list, tests, luacheck
scripts/ui-sim.sh setup    # once, Linux only
scripts/ui-sim.sh test     # tests in a simulated retail client
```

Run `scripts/check.sh` before committing. The [UI simulator](AGENTS.md#ui-simulator) section also covers screenshots.

## Try it in game

Set `WOW_ROOT` to your World of Warcraft folder. The sync replaces `<your World of Warcraft folder>/_retail_/Interface/AddOns/BattleBuddy`, including a release installed there, so preview first:

```sh
export WOW_ROOT="/path/to/World of Warcraft"
scripts/sync.sh --dry-run
```

The dry run prints the destination only when `BattleBuddy/` does not exist there yet (rsync's `created directory` line). Either way, before you sync, state the full path, `…/_retail_/Interface/AddOns/BattleBuddy`, and confirm it is the one you mean:

```sh
scripts/sync.sh
```

Then `/reload` in game. With the !BugGrabber addon installed, `scripts/errors.sh` prints BattleBuddy's errors after the next `/reload` or logout.

## Pull requests

- Use [Conventional Commits](https://www.conventionalcommits.org/) for commit subjects and the pull request title. By default a squash merge takes its title from the commit subject when the pull request has one commit, and from the pull request title otherwise. Each `feat` or `fix` title becomes a release note, so word it for players; other types are left out. See [Pull requests](AGENTS.md#pull-requests) for `Release-Notes: skip`.
- The `check` and `package` checks must pass.
- Copy no code or assets from Rematch, Akolus, BPBUIT or PetTracker.
- Commit no game data, SavedVariables, caches, logs or packaged zips.

Only the owner releases; see [Releases](AGENTS.md#releases).
