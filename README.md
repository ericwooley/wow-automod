# AutoMod

AutoMod is a data-driven World of Warcraft Classic Era addon that applies a
declarative character profile on login or `/reload`.

The current preset is for a Gnome Mage. It can:

- create or update macros;
- place known spells and managed macros on action-bar slots;
- set action-slot keybindings that work with the default bar and Bartender4;
- apply a small allowlist of supported settings; and
- restore the affected state with **Undo Last Apply**.

AutoMod never executes combat abilities or plays the game. It refuses to apply
or undo changes during combat.

## Declarative profile workflow

[`AutoMod/Preset.lua`](AutoMod/Preset.lua) is the source of truth. It is a
human-readable Lua data file containing the desired macros, action slots,
bindings, and supported settings.

1. Exit WoW so its current files and SavedVariables are stable.
2. Update `AutoMod/Preset.lua` and increment its integer `version`.
3. Run `./scripts/install.sh`.
4. Launch WoW. AutoMod validates and applies the new profile version after
   login. A `/reload` also counts as a new UI load.

WoW addons cannot open arbitrary `.txt` files. The profile is Lua because WoW
can load it through `AutoMod.toc`; it remains data-only and does not perform
changes itself.

Each profile version is automatically applied at most once. This avoids
overwriting intentional in-game changes on every login. Incrementing `version`
makes a newly edited profile eligible again.

The addon snapshots every affected macro, action slot, binding, and setting
before it changes anything. If applying one change fails, it attempts to roll
back changes already made. A successful apply leaves **Undo Last Apply**
available.

If only part of a restore succeeds, AutoMod keeps only the entries that still
need recovery, identifies their categories, and directs you to retry
**Undo Last Apply**. A new Apply is blocked until that recovery finishes.

Automatic application waits for combat to end. Validation or apply failures
open the review panel and leave the manual **Apply Setup** and
**Undo Last Apply** controls available. After a successful Undo, automatic
application of that same profile version stays suppressed; a newer version or
a manual Apply clears the suppression.

Commands:

- `/automod` opens or closes the review panel.
- `/automod apply` opens the panel and manually reapplies the profile.
- `/automod undo` restores the state from the last successful apply.
- `/automod status` opens the current review.
- `/automod help` prints command help.

## Current Gnome Mage layout

| Slot | Action | Binding |
|---:|---|---|
| 1 | Frostbolt | `1` |
| 2 | Fireball | `2` |
| 3 | `FireBlast` macro | `3` |
| 4 | `Wand` macro | `4` |
| 5 | `PolyMouse` macro | `Mouse 4` |
| 6 | `Escape` macro | `R` |
| 7 | `SmartInt` macro | `Shift+1` |
| 8 | Frost Armor | `Shift+2` |
| 9 | Conjure Water | `Shift+3` |
| 10 | Conjure Food | `Shift+4` |

Unknown optional spells are skipped until the character learns them. Their
bindings are skipped too.

The Gnome Mage profile leaves action-bar visibility to WoW or the installed
action-bar addon. Some action-bar owners immediately reject changes to
`alwaysShowActionBars`, which would otherwise make the transactional Apply roll
back the macro and layout changes.

## Safety behavior

- The preset is fully validated before mutation begins.
- The preset is restricted to a Gnome Mage.
- Unsupported actions in affected slots block Apply rather than being
  overwritten without a restorable snapshot.
- Macro scope collisions block Apply.
- Only `alwaysShowActionBars` and `autoLootDefault` are accepted as preset
  settings.
- The installer refuses to run while WoW Classic is open.
- Replacing an existing addon installation moves it to a timestamped backup
  outside the `AddOns` directory.

WoW writes SavedVariables during a normal logout or `/reload`. Undo is
available immediately in the current session; log out normally if you want the
snapshot persisted for a later session.

## Development

Run:

```sh
./scripts/validate.sh
```

Tests use LuaJIT and cover profile validation, pure change planning, automatic
revision reconciliation, startup combat deferral, side-effect sequencing,
rollback and narrowed recovery, combat refusal, macro scope, WoW adapter
boundaries, player-facing UI descriptions, and Undo.

Install only while WoW is closed:

```sh
./scripts/install.sh
```
