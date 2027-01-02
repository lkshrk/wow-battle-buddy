# BattleBuddy

BattleBuddy is a standalone, current-retail World of Warcraft pet-battle quality-of-life addon. It is being built for repeat battlers first and strategy authors second.

The R0 target is a 1:1 replica of the reference pet-management layout and interactions, implemented independently for BattleBuddy. Supplied screenshots take precedence for depicted states; local source documents the remaining behavior. See the [R0 specification index](docs/reference/rematch/README.md).

PBS is integrated into the script field of the edit window, a team-row script action, and the battle **Autobattle** button. It will not add standalone PBS windows or require external Rematch/PBS installations. The battle surface follows current Akolus 12.1 plus the selected BPBUIT extras; later UltraSquirt functionality extends the same surfaces rather than adding its own windows.

## Current baseline

The M-1 identity boundary provides the clean BattleBuddy addon and native entry points:

- `/bb` opens Blizzard’s Pet Journal on the Pets tab.
- `/bb config` opens BattleBuddy's settings.
- `/bb autoload on`, `off` or `prompt` chooses what targeting an enemy with a saved team does. The default is `on`: it loads the team. Without a choice it prints the current one.
- `/bb help` prints the available commands.

The window shell below implements the first part of the R0 replica target; the full replica and PBS integration remain unfinished. Phase A exposes only changed reference options and controls for shipped features, keeping other defaults internal.

`BattleBuddyTeamStrings` provides Rematch team/group/backup codecs, scripts attached the way Pet Battle Scripts and wow-petguide do it, and preview-first imports with explicit apply, name-conflict choices, unresolved pets, and PBS script attachments; live interoperability checks remain pending.

## Pet Journal window

BattleBuddy replaces the Pet Journal panel inside Collections with one window. The strip at the top shows your target and the team saved for it: **Load** loads that team, the arrow lists the others. Below it are the loaded team and the three pets in your slots, then your pets on the left and your teams or the leveling queue on the right. The window remembers which of the two you had open. **Revive** casts Revive Battle Pets and shows the time left until it is ready; the small button beside it uses a healing item from your bags (Battle Pet Bandage, Tidespray Pet Bandage or Little Buddy Biscuits); **Find battle** starts matchmaking or leaves the queue. The XP button uses the next missing experience buff you ticked, one per click: Safari Hat (the better one you own), Lesser Pet Treat, Pet Treat or Darkmoon Top Hat. A right-click or its arrow lists them with the time left, your stock and the total; it uses nothing while no slotted pet is below level 25. Double-click a pet to summon or dismiss it. The cog opens the settings, which apply with **Save** and also lead back to Blizzard's pet journal. With EllesmereUI installed, its public skin function draws the window, buttons, fields, scroll bars and fonts, and BattleBuddy's own rows follow its colors.

The slots update on journal events, with health, power, speed, level and abilities. Drop a pet onto a slot, or click the small ability beside a chosen one to swap it in. Hover an ability for its full description. Slots glow while you hold a pet; click or drag a slotted pet to pick it up. Combat, battle, journal/slot locks, and matchmaking refuse edits with a visible reason. The loaded team shows its note and its PvE and PvP record; right-click its name for the team menu. **Save** is available once the slots differ from the loaded team, or for a new team while none is loaded; its arrow saves the slots as a new team, and **Load** asks before it drops such changes. A new team takes over your target and its name. BattleBuddy supplies no teams or fight recommendations.

`BattleBuddyLoadout.DropPet(slot, petID)` is the pet-list integration entry point; `BattleBuddyTopStrip.SetTarget({ name, npcID })` supplies observed target facts without loading pets. `/bb dev window-loadout` (after `/bb dev on`) and `/bb dev shots` include this live-loadout view. Dragging, the protected Revive button and the title bar still need a check in the game.

The pet list searches names, abilities and ability text. Combine text with comparisons such as `level=25 health>1400 power>=280 speed=250-300`; a comparison that is not finished turns the search red and is left out. The ten family buttons filter at once; **Filters** folds out a grid of dropdowns: strong against, little damage from, level, quality, breed, **Show** (owned, missing, in a team or not, favorites, more than one, hurt) and the order. Folded in, each active filter and the order are labels you click to remove, and **Reset** clears everything. Favorites come first, then your other pets, then the ones you do not own. Each row names the quality, family, level and breed, and says when a pet is hurt, dead, summoned or still wrapped. Rest the mouse on a pet, also in a slot or the queue, for a small card with its stats, breed, source, whether it can be traded, what it is weak to and resists, its abilities with the family each is strong against, your other copies, its teams and the breeds its species comes in; hold Shift to read what each ability does. Right-click a pet to summon, queue, rename, favorite, release or cage it, or to find the teams that use it; renaming, releasing and caging ask in Blizzard’s own dialogs. Double-click an owned pet to summon or dismiss it, or drag it onto a slot; a still wrapped pet has to be opened in Blizzard’s Pet Journal first. Filtering never summons or changes the loadout. Breeds are worked out from the stats. A `?` as breed in the list means a level 1 or 2 pet fits several; the card names them.

`BattleBuddyAlternatives` ranks owned slot replacements with differences and requires confirmation to edit a saved team. **Find Alternatives** in a slot's right-click menu lists them for the loaded team; **Replace** swaps only that slot and keeps the chosen abilities the new pet has. `BattleBuddyAlternativesView.Open(store, teamID, slot)` opens the same window from other surfaces.

### Teams

The **Leveling queue** tab lines up pets for leveling, each with its place, its slot and its way to the next level. Drag pets below level 25 onto it, or right-click them in the pet list. Drag a row to change the order, remove a pet with its X, or right-click it for more. Pets leave the queue at level 25. Right-click a loadout slot and choose **Put Leveling Pet Here** to fill it from the queue, or **Ignore This Slot** to keep its pet when a team loads. Saved teams keep both marks, and loading a team takes the next queued pets that fit its leveling preferences.

Search saved teams, pets, groups and targets. Each row shows the team's pets, its note, marks for a target, a script and hurt pets, and its record against the game and against players; rest the mouse on it for the details. Click a team to load its available pets and saved abilities, with visible missing-pet or lockout reasons; if the slots have unsaved changes, it asks first. A random slot gets a new high-level pet on every load. Drag teams onto groups or before/after another team to organize them. Right-click a team to load or unload, edit, duplicate, export or delete it, to move it to another group such as Favorites, or to show its **Target** and order the teams saved for it. **More** holds new groups, collapsing all groups, preview-then-confirm import (name conflicts become copies or replace the existing teams), **Load** for a single pasted team without saving it, a short summary of what a paste contains, and backup export. **Import from Rematch** there takes over teams, groups, favorites and win records from Rematch and the scripts Pet Battle Scripts keeps for them; both addons must be turned on for that one session, because the game only loads the saved data of running addons. **Move several teams** there moves every team you click to one group. A group's menu edits, sorts, exports and deletes it, and shows or hides its tab at the right edge of the window (up to 16). No teams or recommendations ship; `/bb dev on` then `/bb dev shots` includes isolated sample rows in the existing `window-teams` view only when the saved store is empty. Refresh never loads pets. Native visual parity and drag behavior still require a retail client check. A bandage on a team row means that at least one of its pets is hurt or dead; hover the row to see which.

Uncheck **BattleBuddy** beside Summon to restore Blizzard’s Pet Journal. Check it there to return to BattleBuddy. The choice is saved. Combat temporarily restores Blizzard’s journal and disables both toggles; BattleBuddy returns after combat if the pets journal remains open. The close button closes Collections.

## Edit window

`BattleBuddySaveTeamDialog.Open("save" | "saveAs", {teamID = id, store = store, onSaved = callback})` opens an isolated draft. An explicit `teamID` edits/copies that team's pets; otherwise the current loadout prefills the draft, Save As adds the current target, and Save uses the observed loaded team and keeps the slots that team does not fill. Saving an existing team writes only what you changed in the dialog. One page holds the name, group, note, record, pets with all their abilities, targets and script. Click an ability to choose it, drag a pet onto a column to replace it, or make the slot a leveling or ignored one; **Find alternatives** lists pets you own that fit. Script errors show while you type, and a pasted PBS share string becomes its script. Leveling rules saved earlier are kept and still apply, but are no longer shown. Cancel, close and Escape ask before they discard changes, and a taken name asks whether to replace the other team or keep both. `Save()` returns the saved ID; the callback receives it after interactive confirmation. Saving changed pets, abilities or slot kinds of the loaded team puts them into the slots; if the slots have unsaved changes, they stay as they are and the team is no longer loaded. During a fight, the slots follow once it is over. Saving any other team never changes the slots, and a team whose pets are already in them becomes the loaded team. `/bb dev on`, then `/bb dev save-team-dialog` opens disposable sample data.

## Battle statistics

The default Blizzard pet-battle frame shows frontline health percentage, power, and speed below both health bars. Native current/max health stays inside each bar. The Vs circle shows the current round: one more than the round number the game reports with `PET_BATTLE_PET_ROUND_PLAYBACK_COMPLETE`. It shows `?` until the first report of a battle, after a `/reload` until the next one, and when the number is unreadable. BattleBuddy never counts rounds itself. Secret/unavailable percentages are hidden; unknown power and speed show `?`. Native health text retains Blizzard's display path.

**Battle info** in the settings turns all of it on or off. While it is on, hover either frontline health bar for quarter/half ticks, magic-family 35%/70% ticks, and an opposing Explode estimate from readable max health; out-of-bar estimates are omitted. Changes apply at once. Presentation never loads teams or dispatches battle actions. `/bb dev on` followed by `/bb dev shots` includes a `battle-stats` view using synthetic data outside battle; it is a layout preview, not a full Blizzard battle-frame replica.

The breed stands beside both pets' names; it is worked out from the stats at the start of the battle, because auras change them later (wild pets have less health and power, flying pets more speed). Hovering a pet adds a block below Blizzard's tooltip: breed, own copies, and every possible breed as a rare level 25 pet. Tooltips of caged and linked pets get the same facts in short. While Battle Pet BreedID is loaded, BattleBuddy leaves all tooltips to it. Stats that fit no breed show none.

## Enemy abilities

Three enemy ability icons sit above Blizzard’s pet-battle action bar and hide during pet selection or outside battle. Hover opens the native ability tooltip, including duration, hit chance, description and family effectiveness when available. Cooldown numbers use public native cooldown/lockdown state, re-read after rounds and swaps; an unreadable remaining or base cooldown shows `?`, and no number means ready or no cooldown. No combat-message estimates, timers or battle actions are used.

Shift-drag moves the bar; Ctrl-wheel changes its scale by 1%, bounded to 50–200%. Placement and scale persist. **Enemy abilities** in the settings turns the bar on or off. `/bb dev on`, then `/bb dev shots` includes `battle-enemy-abilities`, a stub icon/cooldown preview outside battle. Native tooltips and cooldown continuity still require live 12.1 verification.

## Battle panel

The compact dark battle panel keeps Blizzard’s ability, swap, trap, Pass and single-confirmation Forfeit controls. Autobattle advances the loaded team’s script once per click or fresh key press, against NPCs and players; against a player it does nothing while the opponent is still choosing; its default battle-only key is **A**. Hold repeats never advance it. Missing scripts and reloads during battle disable Autobattle with a visible reason; manual controls remain available, and script execution resumes at the next battle start.

**Repeat** in the target strip (shown once the target's team is loaded) turns the Autobattle key into one key for farming that enemy. A small movable box names the next step, and each press does only that step: load the team, Revive Battle Pets, garrison stable master or healing item (only for a dead pet or one below half health), ticked XP buffs, target, talk, choose the battle. Outside battle the key is taken only while Repeat runs; it is given back in combat and while you walk to the enemy. With several dialog options the player chooses once and the option that started the battle is remembered. A stable master who doesn't heal and a buff that doesn't arrive after two tries are skipped until the next battle; battles against players don't count towards the two losses. No game settings are changed, so stand beside the enemy. Targeting and talking through the key still need a check in the game.

Use **+** to capture a keyboard binding (Escape cancels), or right-click **+** to clear it. Blizzard’s Key Bindings also lists Autobattle, Pass and three swap bindings. Captured keys override their normal actions only during battle; binding changes wait out combat lockdown. Shift-drag moves the panel; Ctrl-wheel scales it by 1%, within 50–200%, with placement and scale saved. XP, PvP time and effectiveness hints use readable public facts; unknown numbers remain blank. Battle Data shows a small current-facts view. `/bb dev on`, then `/bb dev shots`, includes the `battle-panel` stub preview.

The dark panel has no supplied reference capture. Native secure delegation, PvP timing and visual parity still need live 12.1 checks.

## Reference licenses

The engine in `BattleBuddy/Script/` ports PBS v1.13.1 under its MIT notice; share codecs use local implementations with no bundled library dependencies.

Rematch, Akolus, BPBUIT, and PetTracker are ARR/unlicensed: factual own-word specifications only, with no copied code, XML, comments, long text, or assets. Screenshots are reference evidence, not distributable addon artwork. Breed data: Battle Pet BreedID by Simca (`PetData.lua` v1.44.1, whose header allows any use), derived from Blizzard game data; `scripts/breed-data.py` generates `BattleBuddy/BreedData.lua` from it. BreedID’s code stays spec-only while its BSD terms are unresolved.

The preserved PBS snapshot is MIT, pinned to **v1.13.1**, revision `fe78bd60049c559d9bf7d8d27a4039a2036b0241`; retain [its license](third_party/pbs/LICENSE.md) and separately applicable bundled-library notices. The [R0 index](docs/reference/rematch/README.md) records integration and verification limits.

## Development

BattleBuddy targets current retail WoW 12.1 (`## Interface: 120107`). Check a change with:

```sh
scripts/check.sh   # compile, TOC file list, tests, luacheck
```

It needs `bash`, `git`, `lua5.1`, `luac5.1`, `luacheck`, `python3`, `jq` and `rsync`. CI runs it on every push to `main` and every pull request, together with shellcheck, actionlint, gitleaks and the tests in a simulated retail client (`scripts/ui-sim.sh`, Linux only), then builds and checks the addon zip with the BigWigs packager (`.pkgmeta`).

A game sync (`scripts/sync.sh`) and publishing are separately gated. `scripts/release.sh` tags a commit of `main` once CI passes on it; after the owner approves, CI publishes the checked zip as a GitHub release. Nothing is uploaded to CurseForge, Wago or WoWInterface.

See [CONTRIBUTING.md](CONTRIBUTING.md) for setup and pull requests and the [agent guide](AGENTS.md) for the rules and the details.

Retail 12.1 validation must additionally cover secret/unavailable target and battle APIs: unresolved facts stay unknown, ambiguous target matches never auto-load, and UI refresh never dispatches actions. See the target and battle specs for Akolus workarounds and live-test gaps.
