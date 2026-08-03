local _, AutoMod = ...

AutoMod = AutoMod or {}

-- This file is AutoMod's declarative character profile.
-- Increment version whenever any profile content changes. With autoApply
-- enabled, each new version is applied once on the next login or /reload.
AutoMod.Preset = {
    id = "gnome-mage-leveling-v1",
    title = "Gnome Mage Leveling",
    version = 4,
    autoApply = true,
    description = "A compact Classic Era setup for safe early Mage leveling.",
    usageNotes = {
        "Use 1 (Frostbolt) for most pulls and steady damage. Use 2 (Fireball) when you want a fire opener.",
        "Use 3 (Fire Blast) while moving or to finish a low-health enemy. It stops your current cast first.",
        "Tap 4 (Wand) once to start wanding without accidentally toggling Shoot off.",
        "Use Mouse Button 4 to Polymorph a hostile mouseover; without one, it Polymorphs your target. It stops your current cast.",
        "Use R for Escape Artist when rooted or slowed. It also stops your current cast so it fires immediately.",
        "Use Shift+1 for Arcane Intellect, Shift+2 for Frost Armor, and Shift+3/Shift+4 to make water and food.",
    },
    requirements = {
        class = "MAGE",
        race = "Gnome",
    },
    macros = {
        {
            name = "PolyMouse",
            icon = 134400,
            body = "#showtooltip Polymorph\n/stopcasting\n/cast [@mouseover,harm,nodead][] Polymorph",
            perCharacter = true,
        },
        {
            name = "SmartInt",
            icon = 134400,
            body = "#showtooltip Arcane Intellect\n/cast [@mouseover,help,nodead][help,nodead][@player] Arcane Intellect",
            perCharacter = true,
        },
        {
            name = "Wand",
            icon = 134400,
            body = "#showtooltip Shoot\n/cast !Shoot",
            perCharacter = true,
        },
        {
            name = "FireBlast",
            icon = 134400,
            body = "#showtooltip Fire Blast\n/stopcasting\n/cast Fire Blast",
            perCharacter = true,
        },
        {
            name = "Escape",
            icon = 134400,
            body = "#showtooltip Escape Artist\n/stopcasting\n/cast Escape Artist",
            perCharacter = true,
        },
    },
    actions = {
        { slot = 1, kind = "spell", name = "Frostbolt", optional = true },
        { slot = 2, kind = "spell", name = "Fireball", optional = true },
        {
            slot = 3,
            kind = "macro",
            name = "FireBlast",
            label = "Fire Blast",
        },
        { slot = 4, kind = "macro", name = "Wand", label = "Wand" },
        {
            slot = 5,
            kind = "macro",
            name = "PolyMouse",
            label = "Polymorph (mouseover)",
        },
        {
            slot = 6,
            kind = "macro",
            name = "Escape",
            label = "Escape Artist",
        },
        {
            slot = 7,
            kind = "macro",
            name = "SmartInt",
            label = "Arcane Intellect",
        },
        { slot = 8, kind = "spell", name = "Frost Armor", optional = true },
        { slot = 9, kind = "spell", name = "Conjure Water", optional = true },
        { slot = 10, kind = "spell", name = "Conjure Food", optional = true },
    },
    bindings = {
        { slot = 1, key = "1" },
        { slot = 2, key = "2" },
        { slot = 3, key = "3" },
        { slot = 4, key = "4" },
        { slot = 5, key = "BUTTON4" },
        { slot = 6, key = "R" },
        { slot = 7, key = "SHIFT-1" },
        { slot = 8, key = "SHIFT-2" },
        { slot = 9, key = "SHIFT-3" },
        { slot = 10, key = "SHIFT-4" },
    },
    -- Action-bar addons can own visibility at runtime, so this profile does
    -- not force the cosmetic alwaysShowActionBars setting.
    cvars = {},
}
