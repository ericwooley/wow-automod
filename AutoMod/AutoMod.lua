local _, AutoMod = ...

local function printMessage(message)
    DEFAULT_CHAT_FRAME:AddMessage(
        "|cffebc86fAutoMod:|r " .. message
    )
end

local function initialize()
    AutoModDB = AutoModDB or {
        schemaVersion = 1,
    }

    AutoMod.Database = AutoModDB
    AutoMod.UI:Initialize(AutoModDB)

    SLASH_AUTOMOD1 = "/automod"
    SlashCmdList.AUTOMOD = function(input)
        local command = string.lower(
            string.match(input or "", "^%s*(.-)%s*$") or ""
        )

        if command == "apply" then
            AutoMod.UI:Show()
            AutoMod.UI:Apply()
        elseif command == "undo" then
            AutoMod.UI:Show()
            AutoMod.UI:Undo()
        elseif command == "status" then
            AutoMod.UI:Show()
        elseif command == "help" then
            printMessage(
                "/automod opens setup; /automod apply applies it; /automod undo restores the last setup."
            )
        else
            AutoMod.UI:Toggle()
        end
    end

    local preset = AutoMod.Preset
    local needsReview = (
        AutoModDB.lastSnapshot
        and AutoModDB.lastSnapshot.recoveryOnly
    )
        or AutoModDB.lastAppliedPresetID ~= preset.id
        or AutoModDB.lastAppliedPresetVersion ~= preset.version

    if needsReview then
        C_Timer.After(1, function()
            if not InCombatLockdown() then
                AutoMod.UI:Show()
            else
                printMessage(
                    "A new setup is ready. Type /automod after combat."
                )
            end
        end)
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        initialize()
    end
end)
