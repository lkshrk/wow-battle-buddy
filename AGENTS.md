# BattleBuddy agent guide

Setup and pull request basics are in [CONTRIBUTING.md](CONTRIBUTING.md).

## Scope and layout

- `BattleBuddy/` is the addon directory installed in `_retail_/Interface/AddOns/`.
- `BattleBuddy/BattleBuddy.toc` is the ordered runtime load manifest.
- `BattleBuddy/BattleBuddy.lua` currently establishes the small product boundary and native entry points. Expand the addon through focused modules as milestones are delivered.
- `tests/` holds the offline Lua and Python tests, `.tools/ui-sim/` the simulator tests, `scripts/` the tools below and `docs/reference/` the specifications. `third_party/pbs/` is the pinned PBS snapshot; it is not compiled, linted or packaged.
- `.pkgmeta` drives the BigWigs packager: CI builds and checks a zip on every push to `main` and every pull request. A `vX.Y.Z` tag publishes that zip once CI passes and the owner approves (see [Releases](#releases)). A new file in the repository root that is not part of the addon goes in the `ignore` list of `.pkgmeta`, or the package check fails.

## Product rules

BattleBuddy is a standalone current-retail pet-battle QoL addon. Prioritize repeat battlers, then strategy authors.

- R0 defines a 1:1 replica of the reference layout and interactions, independently implemented under BattleBuddy ownership. Follow `docs/reference/rematch/README.md`: screenshots win for depicted states; local source fills unseen behavior. Do not redesign a reference surface while reproducing it. Record intentional BattleBuddy additions separately.
- Integrate PBS into the Save Team **Script** tab, team-row script action, and battle **Autobattle** control. No standalone PBS manager, editor, selector, minimap UI, or external PBS/Rematch runtime dependency. Keep its MIT notice and documented revision pin.
- Use the current Akolus 12.1 battle panel with the selected BPBUIT extras in `docs/reference/rematch/battle.md`; do not combine competing battle control bars.
- Later UltraSquirt functionality extends these existing surfaces and processes; do not restore its own windows or commands. Do not silently migrate inherited addon SavedVariables.
- Phase A exposes only changed reference options and controls needed by shipped features. Preserve other reference defaults internally; do not expose inactive future settings. Use the replica Options surface for delivered controls; Blizzard Settings may remain an entry point without duplicating settings state.
- Keep persistence, domain logic, client facts/actions, exchange codecs, and UI presenters independent as the architecture is added. UI refresh must never apply a team or dispatch a battle action.

## Reference and license boundary

- Rematch, Akolus, BPBUIT, and PetTracker are ARR/unlicensed references: own-word factual layout/interaction specifications only. Never copy their code, XML, comments, long text, or assets into BattleBuddy. Source asset paths in specs identify evidence, not permission to reuse it.
- Preserve supplied screenshots as reference evidence; do not extract or ship their addon artwork. Recreate artwork independently or use appropriate native Blizzard UI resources.
- PBS is MIT: retain `third_party/pbs/LICENSE.md`, attribution, and the pin in `docs/reference/rematch/README.md`. Audit bundled library notices before redistribution; the PBS license does not replace them.
- BattlePetBreedID has incomplete BSD licensing evidence in this snapshot; treat it as spec-only until the terms and attribution are resolved. Later UltraSquirt reuse requires a separate license/dependency review.

## Current-retail API rules

Target retail WoW 12.1. Before changing a WoW API call, look it up in the live FrameXML source:

```sh
scripts/ui-source.sh update   # clone or refresh the source and the API annotations
scripts/ui-source.sh grep 'C_PetJournal\.GetNumPets'
grep -rn -B20 'function C_PetJournal\.GetNumPets(' "${WOW_UI_SOURCE:-$HOME/.local/share/wow}/vscode-wow-api/Annotations"
```

`ui-source.sh grep` searches the FrameXML source only. For a function's signature, also search the annotations, as the last line does: the `---@param` and `---@return` lines directly above the `function` line give the parameter and return types. The `(` after the name keeps longer names out.

`ui-source.sh` uses `~/.local/share/wow` (`WOW_UI_SOURCE` overrides it): the source in `wow-ui-source`, and in `vscode-wow-api` the annotations that `.luarc.json` gives the Lua language server. Notes under `docs/reference/` still name `wow-api`, `wow-check` and `wow-errors`; those tools are gone, so use `scripts/ui-source.sh`, `scripts/check.sh` and `scripts/errors.sh`.

- Prefer current namespaced APIs when available. Do not add removed legacy APIs or combat-log parsing.
- Treat combat data as potentially secret. Do not compare, index with, or perform arithmetic on secret values.
- Follow the Akolus 12.1 compatibility observations in the target/battle/breed specs: guard secret values before use, prefer public gossip/scenario/name evidence when target IDs are unavailable, reject ambiguous matches, and show unknown/omit details when ability or breed facts are unavailable. Protected calls do not make secret results safe. These observations require live verification; they are not permission to bypass API restrictions.
- Do not change protected or secure frames in combat.

## Validation and testing

The checks need `bash`, `git`, `lua5.1`, `luac5.1`, `luacheck`, `python3`, `jq` and `rsync`.

Before edits, inspect existing errors:

```sh
scripts/errors.sh
```

It prints what the !BugGrabber addon saved from the game, by default the errors naming BattleBuddy in the latest session. An argument replaces `BattleBuddy` as the text to look for, and `--all-sessions` includes earlier sessions. It reads the game folder (`WOW_ROOT` or `WOW_DIR`) and writes nothing.

Validate touched code before committing:

```sh
scripts/check.sh   # compile, TOC file list, tests, luacheck
scripts/test.sh    # only tests/*_test.lua and tests/*_test.py
```

`check.sh` has no Lua language server check, so it finds no type or API signature mistakes.

Off Linux, `test.sh` leaves out the tests of `scripts/ui-sim.sh` and names them. CI also runs these:

```sh
shellcheck -S warning scripts/*.sh
actionlint
gitleaks git --redact --no-banner .
```

## Git hooks

`lefthook.yml` defines them. The owner installs them with `lefthook install`. Never run that from a git worktree, because `.git/hooks` is shared by every worktree, and agents do not install hooks at all. Run a hook by hand with:

```sh
lefthook run pre-commit --no-auto-install
lefthook run pre-push --no-auto-install
```

Keep `--no-auto-install`, or lefthook may install the hooks on the way. Pre-commit checks the staged files and pre-push runs `scripts/check.sh`. Besides the check tools they need `lefthook`, `gitleaks`, `shellcheck`, `yq` and `actionlint`. Never bypass them with `--no-verify` or `LEFTHOOK=0`.

## Sync into the game

A sync is separately gated. `scripts/sync.sh` mirrors `BattleBuddy/` into `_retail_/Interface/AddOns/BattleBuddy` of the game folder: it deletes whatever is there and not in the source. The game folder is `WOW_ROOT`, else `WOW_DIR`, else the default in the script; a trailing `_retail_` or `_forever_` on it is dropped.

When authorized, preview first:

```sh
scripts/sync.sh --dry-run
```

The dry run prints the destination only when `BattleBuddy/` does not exist there yet (rsync's `created directory` line); otherwise it lists the changes without saying where. Either way, before syncing, state the full destination, `<game folder>/_retail_/Interface/AddOns/BattleBuddy`, worked out from the environment and the script. Then sync only to that path and ask the user to `/reload`:

```sh
scripts/sync.sh
```

Do not sync an empty path or overwrite a released addon without explicit approval.

To try the script itself, set `WOW_ROOT` to a temporary directory. Setting only `WOW_DIR` is not enough: a `WOW_ROOT` already in the environment wins, and the sync lands in the real game folder. An empty `WOW_ROOT` counts as unset, so the commands stop if `mktemp` fails:

```sh
tmp="$(mktemp -d)" &&
  mkdir -p "$tmp/_retail_/Interface/AddOns" &&
  WOW_ROOT="${tmp:?}" scripts/sync.sh &&
  rm -rf "${tmp:?}"
```

## UI simulator

`scripts/ui-sim.sh` runs the addon with Blizzard's Pet Journal code in [wow-ui-sim](https://github.com/Osso/wow-ui-sim), inside a `bwrap` sandbox. It is Linux only and also needs `bwrap`, `curl`, `sha256sum`, `tar`, `flock`, `timeout` and `realpath`.

```sh
scripts/ui-sim.sh setup            # once: download the simulator and the interface code
scripts/ui-sim.sh test             # run .tools/ui-sim/tests
scripts/ui-sim.sh shots            # draw views to PNG and list layout problems
```

Everything is cached in `~/.cache/battlebuddy/ui-sim` (`BB_UI_SIM_DIR` overrides it). Runs that share the cache wait for each other.

`test` runs without game art, so a missing texture or atlas goes unnoticed. It measures text with Liberation Sans, which `setup` downloads; run `setup` again when it asks for it. It fails on a Lua error, a failed test, a test file that ran nothing, a missing canary or too little coverage.

`shots` takes view names as arguments. It also needs an installed game for the art (`WOW_ROOT`; mounted read-only) and a Vulkan or GL driver. Without names it draws `journal`, `window-queue`, `save-team-dialog`, `autoload-prompt`, `battle-panel`, `battle-stats`, `battle-enemy-abilities` and `battle` (all three on Blizzard's battle frame); other `/bb dev` view names work too. It prints the folder with the pictures. It lists layout problems without failing on them, so read the list.

### Error guard and canaries

The simulator drops errors raised in many callbacks. The staged copy of the addon therefore runs in an environment (`.tools/ui-sim/guard.lua`) that logs them; the shipped addon is untouched. Each `test` first raises one marked error through every callback route (`.tools/ui-sim/canary.lua`) and fails if one is missing from the log.

A new callback route needs a wrapper in `guard.lua` (unless the simulator reports it itself), a route in `canary.lua` and its name in `CANARIES` in `scripts/ui-sim-check.py`.

### Battles

The simulator has no pet battles. `K.Battle()` in `.tools/ui-sim/kit.lua` answers for `C_PetBattles` and opens Blizzard's own battle frame, so the battle tests use the real buttons. Change the table it returns, then call `battle.Fire(event)`. It proves layout and wiring, not what the client returns in a real battle.

### Coverage

Every UI file (one that creates font strings, textures, buttons, edit boxes, scroll frames or sliders) needs at least 50% of its functions to run in the simulator tests. No file has an exception (`EXCEPTIONS` in `scripts/ui-sim-coverage.py`). Give a new UI file a test, not an exception. To see each file's share, run `python3 -I scripts/ui-sim-coverage.py` with the path of the last run's `test.log` and `--list`. That log is in `out/<checkout id>/` under the cache folder.

## Pull requests

The `check` and `package` jobs are required on `main`. `package` fails unless `check` and `ui-sim` (the simulator tests) passed.

Squash-merge. By default the squash title is the commit subject for a one-commit pull request and the pull request title otherwise, and it decides the release note:

- One note per `feat` or `fix` title on `main`. Other types are left out.
- A `Release-Notes: skip` line drops the note. It must be at the end of the squash message, in a last paragraph that holds only trailer lines.

## Releases

`CHANGELOG.md` ships in the zip and is the text of the GitHub release. Write it by hand for the first release. After that `scripts/release-notes.py` generates it from the commits since the last `vX.Y.Z` tag; commit the result.

```sh
python3 -I scripts/release-notes.py           # rewrite CHANGELOG.md, after the first release
python3 -I scripts/release-notes.py --check   # fail if it is stale
scripts/release.sh patch                      # owner only, on main
```

`release.sh` takes `major`, `minor`, `patch` or an explicit `vX.Y.Z`, and needs `gh` and `python3`. It updates `main`, offers to commit the remaining changes to tracked files, refuses a stale `CHANGELOG.md`, asks for confirmation, pushes `main`, waits for CI on that commit and only then tags it and pushes the tag. The tag run builds and checks the zip, then waits for the owner to approve the `release` environment; `scripts/publish.sh` then publishes the GitHub release with that zip and its checksum. Nothing is uploaded to CurseForge, Wago or WoWInterface.

Agents never push release tags, approve deployments or delete tags.

A tag that will never be published has to go before the next release, or its changes drop out of the notes. Only the owner deletes it, and only after rejecting or abandoning its release run: a tag still waiting for approval is not abandoned. The owner then runs `git push origin :refs/tags/<tag>` and `git tag -d <tag>`, and regenerates `CHANGELOG.md`. If that was the only release tag, `release-notes.py` exits 2 (`no release tag found`), so `CHANGELOG.md` is edited by hand.

## Repository hygiene

- Do not commit game data, SavedVariables, caches, logs, packaged archives, or generated output. The one exception is `CHANGELOG.md`, which is committed although `scripts/release-notes.py` generates it.
- Keep package and source identity aligned: `BattleBuddy/`, `BattleBuddy.toc`, `BattleBuddy.lua`, and `package-as: BattleBuddy`.
- Commit only after `scripts/check.sh` passes. Push only when requested.
