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

## Installation

1. Exit World of Warcraft Classic Era.
2. Download [`AutoMod.zip`](https://github.com/ericwooley/wow-automod/releases/latest/download/AutoMod.zip) from the latest release.
3. Extract the zip. It contains one `AutoMod` directory.
4. Open `/Applications/World of Warcraft/_classic_era_/Interface/AddOns`.
5. Move any existing `AutoMod` directory to a backup location.
6. Copy the extracted `AutoMod` directory into `AddOns`.
7. Start WoW and enable AutoMod in the AddOns list.

For later updates, repeat these steps with the newest release. Moving the old
directory first prevents removed files from remaining in the installation.

The latest release page is
[github.com/ericwooley/wow-automod/releases/latest](https://github.com/ericwooley/wow-automod/releases/latest).

Profiles appear only when their class and race requirements match the current
character. A different character starts with an empty profile list instead of
seeing the bundled Gnome Mage profiles. **Create Profile** remains available
and its helper prompt uses that character's own client, abilities, action bar,
class, and race to create the first profile.

## Profiles

Open `/automod` to see the character's profile list. Selecting a profile only
opens its complete changes and practical notes in a separate **Profile
Details** window. **Apply Profile** lives in that details window and makes the
selected profile active. The selected preview and the active profile are
remembered separately for each character, so browsing a different profile
cannot silently switch the character on the next login.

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

### Managing profiles

The Profiles footer has separate top-level actions:

- **Manage Profile** opens the currently selected profile.
- **Create Profile** opens a dedicated paste-and-validation flow.

**Manage Profile** is a small CRUD screen centered on one selected profile:

- **Copy Profile** shows and highlights its raw text for backup or sharing.
- **Replace Selected** treats IDs with a trailing `-v1`, `-v2`, or later
  suffix as one profile family. It keeps only the latest entry and removes the
  older entry from the profile list.
- **Delete Profile** removes the selected custom, built-in, or replaced
  built-in profile from this character after confirmation. Deleting the active
  profile leaves the current controls in place and selects a remaining profile
  for review without automatically applying it. The final remaining profile
  cannot be deleted.
- **Reset Built-in** appears when a built-in profile has a per-character
  replacement. It removes that replacement and restores the bundled profile
  without changing the character's controls.

Deleted built-in profiles stay removed for that character after login or
`/reload`. Creating a new profile with the same ID makes that profile available
again. Deletion does not remove macros, action-bar buttons, bindings, restore
points, or settings from the character; only **Apply Profile** or a restore
operation changes those controls.

Create and Replace both parse the pasted `AUTOMOD_PROFILE_V1` text when
**Validate Profile** or **Replace Profile** is clicked. Invalid text stays in
the editor and shows the exact error in red. Valid text opens a complete
preview of the operation,
purpose, profile-definition differences, full action bar, managed keys, and
practical usage notes. Nothing is saved until the explicit confirmation action.
**Confirm Create** or **Confirm Replace** is the single save confirmation after
that preview. After saving, AutoMod closes the editor and opens the selected
profile's **Profile Details** window so it can be reviewed and applied.

Opening Manage Profile does not focus the raw-text field, so gameplay keys
remain unaffected. **Copy Profile** explicitly focuses its export text.
**Open Helper Prompt** uses a separate copy window and never
replaces or edits the pasted profile draft.

Saving is immediate and does not require a reload, but it changes only the
selected profile preview until **Apply Profile**. Created profiles and
replacements are stored per character in `AutoModDB` and load again on the
next login or `/reload`. When replacement text changes an existing profile
without advancing its version, AutoMod advances the replacement's version
automatically.

Profiles can request up to eight player values before Apply. Declare each
value with `variable<TAB>name<TAB>label<TAB>player`, then use `{{name}}` in one
or more macro bodies. AutoMod requests all values in one form, saves them per
character and profile, and renders the final macro text before planning changes.

### Minimap button and profile notes

AutoMod adds a movable button around the minimap. Right-click the button to
open the main AutoMod menu. Left-click it to open the selected profile's usage
notes in a semi-transparent window.

Drag the minimap button to place it around the minimap. Drag the notes window
to place it on the screen. Click **Lock** in the notes window to stop movement,
and click **Unlock** to move it again. AutoMod saves both positions and the
lock state for the current character.

### Creating a profile with an LLM

For a new profile, click the top-level **Create Profile** action to open the
paste window. For a replacement, click **Manage Profile**, then
**Replace Selected**. Click **Open Helper Prompt** from either editor to open a
separate copy window. Close that prompt window when copying is complete; the
profile paste field remains unchanged. The optional helper request contains
the current character's:

- detected WoW client, version, build, and interface number;
- name, realm, level, race, class, and faction;
- known spellbook abilities, ranks, and spell IDs;
- skill lines and professions;
- learned talents;
- main action-bar contents and keys; and
- currently selected AutoMod profile as valid import text; and
- saved global instructions that apply to every character.

In the **Helper Prompt** window, click **Global Instructions** to save the
preferences that you do not want to repeat. AutoMod stores this text for all
characters on the account. Each copied helper prompt includes the text and
tells the LLM not to ask questions that it already answers.

Copy the request and paste it into the LLM you want to use. AutoMod does not
contact an LLM or send this information anywhere. You can skip the helper
entirely and paste or edit raw profile text yourself.

The LLM begins with a concrete preliminary recommendation grounded in the
detected WoW client, character, known spells, current controls, and selected
profile. It then asks one plain-language question at a time, updates the
recommendation as needed, and asks only questions whose answers materially
affect the setup. It uses its own judgment to design the macros, action slots,
keys, and practical notes. It does not ask for a “change budget” or make you
design those records yourself.

After it understands the goal, the LLM recommends one complete plan with the
profile's purpose, main controls, meaningful changes from the selected
baseline, and practical use. It waits for approval before returning the raw
profile.

After you approve the plan, the LLM returns one `text` code block with no
surrounding prose. The block contains raw `AUTOMOD_PROFILE_V1` text in
AutoMod's percent-encoded format. Its prompt includes a complete valid example,
the field count for every record type, and a warning against collapsed records
such as `profilegnome`. For reliable copying, the LLM writes the visible token
`<TAB>` between every field instead of a literal tab; AutoMod converts those
tokens while parsing.

Use the code block's copy button, paste its contents into the same Create or
Replace editor, and click its action button. Review the complete preview, then
confirm. Applying remains a separate action on the Profiles screen.

The exported `AUTOMOD_PROFILE_V1` format is percent-encoded data, not Lua.
The parser accepts only its fixed record types and validates the complete
profile before creating or replacing anything. Macro bodies remain readable in the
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
