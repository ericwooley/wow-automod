local Test = dofile("tests/testlib.lua")
local namespace = {}

C_Spell = {
    GetSpellName = function(spellID)
        return "Spell " .. spellID
    end,
    PickupSpell = function()
    end,
}

C_Item = {
    PickupItem = function()
    end,
}

GetActionInfo = function(slot)
    if slot == 1 then
        return "spell", 116
    end

    return "item", 6948
end

assert(loadfile("AutoMod/WoWAPI.lua"))("AutoMod", namespace)

Test.run("captured action capability flags are serializable booleans", function()
    local spell = namespace.API:GetAction(1)
    local item = namespace.API:GetAction(2)

    Test.equal(type(spell.restorable), "boolean")
    Test.truthy(spell.restorable)
    Test.equal(type(item.restorable), "boolean")
    Test.truthy(item.restorable)
end)

Test.finish()
