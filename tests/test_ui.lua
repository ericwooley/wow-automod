local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/UI.lua"))("AutoMod", namespace)

Test.run("describes bindings with player-facing labels", function()
    local text = namespace.UI.DescribeChange("bindings", {
        key = "BUTTON4",
        slot = 5,
        actionName = "Polymorph (mouseover)",
        before = "TOGGLEBACKPACK",
    })

    Test.equal(
        text,
        "Mouse Button 4 → Polymorph (mouseover) (replaces Open Backpack)"
    )
end)

Test.run("describes settings without raw cvar identifiers", function()
    local text = namespace.UI.DescribeChange("cvars", {
        name = "alwaysShowActionBars",
        after = "1",
    })

    Test.equal(text, "Always show action bars: On")
end)

Test.run("formats recovery errors by affected category", function()
    local details = namespace.UI.FormatRecoveryErrors({
        {
            category = "actions",
            message = "WoW did not restore action slot 3.",
        },
    })

    Test.equal(
        details[1],
        "Action Bar: WoW did not restore action slot 3."
    )
end)

Test.run("external state changes clear stale notices before refresh", function()
    local refreshed = false
    namespace.UI.notice = {
        text = "Old success",
    }
    namespace.UI.Refresh = function()
        refreshed = true
    end

    namespace.UI:OnExternalStateChanged()

    Test.falsy(namespace.UI.notice)
    Test.truthy(refreshed)
end)

Test.finish()
