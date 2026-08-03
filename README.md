# AutoMod

AutoMod is a data-driven World of Warcraft Classic Era addon for previewing,
applying, and restoring declarative character profiles.

The included **Gnome Mage Leveling** and **Gnome Mage Dungeons** profiles can:

- create or update macros;
- place known spells and managed macros on action-bar slots;
- set action-slot keybindings that work with the default bar and Bartender4;
- apply a small allowlist of supported settings; and
- keep named restore points with editable notes; and
- restore any saved AutoMod-managed setup.

AutoMod never executes combat abilities or plays the game. It refuses to apply
or undo changes during combat.

## Profiles

Open `/automod` to see the character's profile list. Selecting a profile only
previews its complete changes and practical notes. **Apply Profile** makes the
selected profile active and applies its changes. The selected preview and the
active profile are remembered separately for each character, so browsing a
different profile cannot silently switch the character on the next login.

The active profile is the only profile eligible for automatic version updates
on login or `/reload`. If two profiles currently produce identical controls,
switching between them still updates the active profile and its practical notes
without creating an empty Restore Point.

AutoMod identifies the current profile from live WoW APIs whenever the panel
refreshes and again before Apply. No reload is required. Switching from one
registered profile to another does not keep a Restore Point. AutoMod still
captures a temporary rollback snapshot during the transaction and uses it if
anything fails. The temporary snapshot is discarded after a successful switch.

A Restore Point is retained only when the current AutoMod-managed macros,
action slots, bindings, or supported settings match no registered profile.
Unmanaged parts of the character's setup are not used to classify it as
custom.

The two initial profiles intentionally use the same familiar mouse-first
controls. **Leveling** explains solo pulls, escapes, and finishing attacks.
**Dungeons** explains tank threat, marked Polymorph targets, mana conservation,
and group recovery.

### Copying and importing profiles

Click **Profile Tools** in the Profiles footer.

To copy the selected profile:

1. Click **Show Profile** if needed.
2. Use `Cmd+A`, then `Cmd+C` on macOS (`Ctrl+A`, then `Ctrl+C` elsewhere).
3. Paste the profile text wherever you want to save or share it.

To import a new profile:

1. Replace the text in the window with profile text that has a new profile ID.
2. Click **Import New Profile**.
3. Review the selected profile's full change preview and notes.
4. Click **Apply Profile** when you want to change the character.

Import refuses to overwrite an existing profile ID. To replace an existing
profile:

1. Paste profile text using the existing profile's ID.
2. Click **Replace Profile**.
3. Review the confirmation dialog, then click **Replace Profile** again to
   confirm the overwrite.
4. Review the profile preview and click **Apply Profile** when ready.

Both operations are immediate and do not require a reload, but they change only
the profile preview until Apply. Imported profiles and replacements are stored
per character in `AutoModDB` and load again on the next login or `/reload`.
When replacement text changes an existing profile without advancing its
version, AutoMod advances the replacement's version automatically.

### Creating a profile with an LLM

Open **Profile Tools**, then click **Create LLM Prompt**. AutoMod fills and
selects a prompt containing the current character's:

- name, realm, level, race, class, and faction;
- known spellbook abilities, ranks, and spell IDs;
- skill lines and professions;
- learned talents;
- main action-bar contents and keys; and
- currently selected AutoMod profile as valid import text.

Review the text, copy it, and paste it into the LLM you want to use. AutoMod
does not contact an LLM or send this information anywhere. The prompt requires
a staged interview:

1. It first asks exactly three questions about the concrete activity, whether
   this is a new or replacement profile, and which existing controls may
   change.
2. It then asks only activity-specific control questions, with a recommended
   choice and a practical reason based on the character's current level and
   known abilities.
3. It summarizes every proposed change from the selected profile and waits for
   explicit approval before generating profile text.

Partial answers do not count as approval. The prompt tells the LLM to ask only
for the missing information and preserve every existing managed macro, action,
and binding by default. Current action-bar keys are provided as observational
context and are not automatically added to the profile.

After you answer, the LLM is instructed to return only raw
`AUTOMOD_PROFILE_V1` text in AutoMod's percent-encoded format. For reliable
copying, the LLM writes the visible token `<TAB>` between fields instead of a
literal tab; AutoMod converts those tokens during import. Replace the prompt in
**Profile Tools** with that final response, click
**Import New Profile** for a new ID or **Replace Profile** for an existing ID,
confirm a replacement when prompted, review the complete preview and usage
notes, then click **Apply Profile**.

The exported `AUTOMOD_PROFILE_V1` format is percent-encoded data, not Lua.
Import accepts only its fixed record types and validates the complete profile
before adding or replacing anything. Macro bodies remain readable in the
export and appear in full in the Apply preview. Imported macros using
`/run`, `/script`, `/dump`, `/console`, or `/click` are rejected. Pasted Lua or
malformed text is rejected and never executed.

## Declarative profile authoring

[`AutoMod/Preset.lua`](AutoMod/Preset.lua) is the source of truth for the
included profiles. It is a human-readable Lua data file containing each
profile's macros, action slots, bindings, supported settings, and practical
notes. [`AutoMod/Profiles.lua`](AutoMod/Profiles.lua) owns ordered registration
and per-character selection.

1. Exit WoW so its current files and SavedVariables are stable.
2. Add or update a profile in `AutoMod/Preset.lua`; increment that profile's
   integer `version` when changing it.
3. Run `./scripts/install.sh`.
4. Launch WoW. AutoMod validates and applies a new version only when that
   profile is active. A `/reload` also counts as a new UI load.

WoW addons cannot open arbitrary `.txt` files. The profile is Lua because WoW
can load it through `AutoMod.toc`; it remains data-only and does not perform
changes itself.

Each active profile version is automatically applied at most once. This avoids
overwriting intentional in-game changes on every login. Incrementing a
profile's `version` makes that profile eligible again while it is active.

The addon snapshots every affected macro, action slot, binding, and setting
before it changes anything. If applying one change fails, it attempts to roll
back changes already made. A successful Apply from a custom setup adds a named
Restore Point. Known-profile switches discard their temporary rollback
snapshot after success. Restoring an older point first snapshots the setup
being replaced, so that restore can also be undone.

AutoMod keeps the fifty newest ordinary restore points for each character.
Their names and notes live in `AutoModDB`, which the TOC declares with
`SavedVariablesPerCharacter`, so each character has a separate list. A restore
point can contain changes to the character's active WoW keybinding set or to
account-shared settings; restoring that point changes those included values
even though the record itself belongs to one character.

Each point appears in the compact **Restore Points** list with the profile and
version associated with it. Selecting one opens a separate draggable
**Restore Point Details** window with its complete name, full notes, and every
managed value that **Restore This Setup** will put back. Opening or editing
details does not change the character. Recovery-only state is kept separately,
cannot be deleted, and must be completed before another restore.

If only part of a restore succeeds, AutoMod keeps only the entries that still
need recovery, identifies their categories, and directs you to retry
**Undo Latest**. A new Apply or Restore is blocked until that recovery
finishes.

Automatic application waits for combat to end. Validation or apply failures
open the profile panel and leave the manual **Apply Profile** and
**Undo Latest** controls available. After a successful restore, automatic
application of that same profile version stays suppressed; a newer version or
a manual Apply clears the suppression.

Commands:

- `/automod` opens or closes **Profiles**.
- `/automod history` opens this character's **Restore Points**.
- `/automod apply` opens the panel and applies the selected profile.
- `/automod undo` restores the newest Restore Point or finishes recovery.
- `/automod status` opens the current review.
- `/automod help` prints command help.

## Current Gnome Mage layout

| Slot | Action | Binding |
|---:|---|---|
| 1 | Frostbolt | `1`, `Mouse 5` |
| 2 | `FireBlast` macro | `2`, `Mouse 4` |
| 3 | Fireball | `3` |
| 4 | `Wand` macro | `4` |
| 5 | `PolyMouse` macro | `5`, `R` |
| 6 | `Escape` macro | `6`, `Shift+Mouse 5` |
| 7 | `SmartInt` macro | `Shift+1` |
| 8 | Frost Armor | `Shift+2` |
| 9 | Conjure Water | `Shift+3` |
| 10 | Conjure Food | `Shift+4` |
| 11 | `FrostNova` macro | `Shift+Mouse 4` |

Unknown optional spells are skipped until the character learns them. Their
bindings are skipped too.

### How to use this control iteration

- Use `Mouse 5` (or `1`) for Frostbolt, your primary pull and steady attack.
- Use `Mouse 4` (or `2`) for instant Fire Blast while moving or to finish a
  low-health enemy. It stops your current cast.
- Mouse over a hostile enemy and press `R` (or `5`) to Polymorph it. Without a
  hostile mouseover, it Polymorphs your target; either path stops your current
  cast.
- Use `Shift+Mouse 4` for emergency Frost Nova, then move away before attacking
  again. It also stops your current cast.
- Use `Shift+Mouse 5` (or `6`) for Escape Artist when rooted or slowed; it
  stops your current cast.
- Press `3` for Fireball when you want the longer Fire cast.
- Tap `4` once to start wanding; the macro avoids accidentally toggling Shoot
  off.
- Use `Shift+1` for Arcane Intellect, `Shift+2` for Frost Armor, and
  `Shift+3`/`Shift+4` to make water and food.

These notes are stored in `Preset.lua` beside each profile and appear in the
selected profile preview. When AutoMod saves a control iteration, its notes are
retained with the Restore Point and can be edited in
**Restore Point Details**.

The Gnome Mage profile leaves action-bar visibility to WoW or the installed
action-bar addon. Some action-bar owners immediately reject changes to
`alwaysShowActionBars`, which would otherwise make the transactional Apply roll
back the macro and layout changes.

## Safety behavior

- The selected profile is fully validated before mutation begins.
- Imported profile text is parsed as non-executable data and fully validated
  before it can replace a profile.
- The included profiles are restricted to a Gnome Mage.
- Unsupported actions in affected slots block Apply rather than being
  overwritten without a restorable snapshot.
- Macro scope collisions block Apply.
- Only `alwaysShowActionBars` and `autoLootDefault` are accepted as profile
  settings.
- The installer refuses to run while WoW Classic is open.
- Replacing an existing addon installation moves it to a timestamped backup
  outside the `AddOns` directory.

WoW writes SavedVariables during a normal logout or `/reload`. Restore Points
are available immediately in the current session; log out normally if you want
new points, names, and notes persisted for a later session.

## Development

Run:

```sh
./scripts/validate.sh
```

Tests use LuaJIT and cover profile registration and per-character selection,
live known-profile matching, safe text export/import and replacement, profile
validation, pure change planning, automatic active-profile revision
reconciliation, startup combat deferral, side-effect sequencing, transient and
retained rollback snapshots, narrowed recovery, combat refusal, macro scope,
WoW adapter boundaries, per-character history migration and retention, named
notes, selected transactional restores, player-facing UI descriptions, and
Undo.

Install only while WoW is closed:

```sh
./scripts/install.sh
```
