# AutoMod

AutoMod is a data-driven World of Warcraft Classic Era addon that reviews and
applies a character setup in one click.

The current preset is for a Gnome Mage. It can:

- create or update macros;
- place known spells and managed macros on action-bar slots;
- set action-slot keybindings that work with the default bar and Bartender4;
- apply a small allowlist of supported settings; and
- restore the affected state with **Undo Last Apply**.

AutoMod never executes combat abilities or plays the game. It refuses to apply
or undo changes during combat.

## Player workflow

1. Update `AutoMod/Preset.lua` and increment its `version`.
2. In WoW, type `/reload`.
3. AutoMod opens when it sees a new preset. You can also type `/automod`.
4. Review the grouped list of pending changes.
5. Click **Apply Setup**.

The addon snapshots every affected macro, action slot, binding, and setting
before it changes anything. If applying one change fails, it attempts to roll
back changes already made. A successful apply leaves **Undo Last Apply**
available.

If only part of a restore succeeds, AutoMod keeps only the entries that still
need recovery, identifies their categories, and directs you to retry
**Undo Last Apply**. A new Apply is blocked until that recovery finishes.

Commands:

- `/automod` opens or closes the review panel.
- `/automod apply` opens the panel and applies the reviewed preset.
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

Tests use LuaJIT and cover preset validation, pure change planning,
side-effect sequencing, rollback and narrowed recovery, combat refusal, macro
scope, WoW adapter boundaries, player-facing UI descriptions, and Undo.

Install only while WoW is closed:

```sh
./scripts/install.sh
```
