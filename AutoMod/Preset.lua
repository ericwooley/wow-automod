local _, AutoMod = ...

AutoMod = AutoMod or {}

-- This file is AutoMod's declarative character profile.
-- Increment version whenever any profile content changes. With autoApply
-- enabled, each new version is applied once on the next login or /reload.
AutoMod.Preset = {
    id = "gnome-mage-leveling-v1",
    title = "Gnome Mage Leveling",
    version = 6,
    autoApply = true,
    description = "A mouse-first Classic Era setup for a level 10 Gnome Mage.",
    usageNotes = {
        "Use Mouse Button 5 (or 1) for Frostbolt, your primary pull and steady attack.",
        "Use Mouse Button 4 (or 2) for instant Fire Blast while moving or to finish a low-health enemy; it stops your current cast.",
        "Mouse over a hostile enemy and press R (or 5) to Polymorph it; without a hostile mouseover, it uses your target and stops your current cast.",
        "Press Shift+Mouse Button 4 for emergency Frost Nova; it stops your current cast, then you should move away before attacking again.",
        "Use Shift+Mouse Button 5 (or 6) for Escape Artist when rooted or slowed; it stops your current cast.",
        "Press 3 for Fireball when you want the longer Fire cast; it is visible in action slot 3.",
        "Tap 4 once to start wanding without accidentally toggling Shoot off.",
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
            name = "FrostNova",
            icon = 134400,
            body = "#showtooltip Frost Nova\n/stopcasting\n/cast Frost Nova",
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
        {
            slot = 2,
            kind = "macro",
            name = "FireBlast",
            label = "Fire Blast",
        },
        {
            slot = 3,
            kind = "spell",
            name = "Fireball",
            optional = true,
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
        {
            slot = 11,
            kind = "macro",
            name = "FrostNova",
            label = "Frost Nova",
        },
    },
    bindings = {
        { slot = 1, key = "1" },
        { slot = 1, key = "BUTTON5" },
        { slot = 2, key = "2" },
        { slot = 2, key = "BUTTON4" },
        { slot = 3, key = "3" },
        { slot = 4, key = "4" },
        { slot = 5, key = "5" },
        { slot = 5, key = "R" },
        { slot = 6, key = "6" },
        { slot = 6, key = "SHIFT-BUTTON5" },
        { slot = 7, key = "SHIFT-1" },
        { slot = 8, key = "SHIFT-2" },
        { slot = 9, key = "SHIFT-3" },
        { slot = 10, key = "SHIFT-4" },
        { slot = 11, key = "SHIFT-BUTTON4" },
    },
    -- Action-bar addons can own visibility at runtime, so this profile does
    -- not force the cosmetic alwaysShowActionBars setting.
    cvars = {},
}
