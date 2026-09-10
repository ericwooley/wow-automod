local _, AutoMod = ...

AutoMod = AutoMod or {}

local Planner = {}
AutoMod.Planner = Planner

local SUPPORTED_CVARS = {
    alwaysShowActionBars = true,
    autoLootDefault = true,
}

local BINDING_BARS = {
    { first = 25, last = 36, prefix = "MULTIACTIONBAR3BUTTON" },
    { first = 37, last = 48, prefix = "MULTIACTIONBAR4BUTTON" },
    { first = 49, last = 60, prefix = "MULTIACTIONBAR2BUTTON" },
    { first = 61, last = 72, prefix = "MULTIACTIONBAR1BUTTON" },
}

local WARRIOR_MAIN_BAR_PAGES = {
    { page = 1, label = "Main Bar" },
    { page = 7, label = "Battle Stance" },
    { page = 8, label = "Defensive Stance" },
    { page = 9, label = "Berserker Stance" },
}

local function append(values, value)
    values[#values + 1] = value
end

local function isInteger(value)
    return type(value) == "number" and value % 1 == 0
end

local function isNonEmptyString(value)
    return type(value) == "string" and value ~= ""
end

local function normalizedString(value)
    if type(value) == "boolean" then
        return value and "1" or "0"
    end

    return tostring(value)
end

function Planner.BindingCommand(slot)
    if not isInteger(slot) then
        return nil
    end
    if slot >= 1 and slot <= 12 then
        return "ACTIONBUTTON" .. slot
    end

    for _, bar in ipairs(BINDING_BARS) do
        if slot >= bar.first and slot <= bar.last then
            return bar.prefix .. (slot - bar.first + 1)
        end
    end
end

function Planner.ActionTargets(preset, action, classToken)
    local slot = action and action.slot
    if classToken ~= "WARRIOR"
        or not isInteger(slot)
        or slot < 1
        or slot > 12
    then
        return {
            { slot = slot },
        }
    end

    local explicitSlots = {}
    for _, entry in ipairs((preset and preset.actions) or {}) do
        explicitSlots[entry.slot] = true
    end

    local targets = {}
    for _, page in ipairs(WARRIOR_MAIN_BAR_PAGES) do
        local targetSlot = (page.page - 1) * 12 + slot
        if targetSlot == slot or not explicitSlots[targetSlot] then
            targets[#targets + 1] = {
                slot = targetSlot,
                label = page.label,
                button = slot,
            }
        end
    end
    return targets
end

local function sameIcon(left, right)
    return tostring(left or "") == tostring(right or "")
end

local function sameAction(current, desired)
    if current.kind ~= desired.kind then
        return false
    end

    if desired.kind == "macro" then
        return current.name == desired.name
    end

    if desired.kind == "spell" then
        return current.id == desired.id
    end

    return false
end

local function variableDefinitions(preset)
    return type(preset.variables) == "table" and preset.variables or {}
end

local function validVariableValue(value)
    return type(value) == "string"
        and value ~= ""
        and #value <= 64
        and not string.find(value, "[%c%s%[%]{};/]")
end

function Planner.ResolveVariables(preset, values)
    values = type(values) == "table" and values or {}
    local errors = {}
    for _, definition in ipairs(variableDefinitions(preset)) do
        local value = values[definition.name]
        if value == nil or value == "" then
            append(errors, tostring(definition.label) .. " is required.")
        elseif not validVariableValue(value) then
            append(
                errors,
                tostring(definition.label) .. " has invalid characters."
            )
        end
    end
    if #errors > 0 then
        return { ok = false, errors = errors, error = errors[1] }
    end

    local resolved = {}
    for key, value in pairs(preset) do
        resolved[key] = value
    end
    resolved.macros = {}
    for _, macro in ipairs(preset.macros or {}) do
        local copy = {}
        for key, value in pairs(macro) do
            copy[key] = value
        end
        for _, definition in ipairs(variableDefinitions(preset)) do
            local token = "{{" .. definition.name .. "}}"
            copy.body = string.gsub(
                copy.body,
                token,
                function()
                    return values[definition.name]
                end
            )
        end
        resolved.macros[#resolved.macros + 1] = copy
    end

    local validationErrors = Planner.ValidatePreset(resolved)
    if #validationErrors > 0 then
        return {
            ok = false,
            errors = validationErrors,
            error = validationErrors[1],
        }
    end
    return { ok = true, profile = resolved }
end

function Planner.ValidatePreset(preset)
    local errors = {}

    if type(preset) ~= "table" then
        return { "Preset must be a table." }
    end

    if not isNonEmptyString(preset.id) then
        append(errors, "Preset id is required.")
    end

    if not isNonEmptyString(preset.title) then
        append(errors, "Preset title is required.")
    end

    if not isInteger(preset.version) or preset.version < 1 then
        append(errors, "Preset version must be a positive integer.")
    end

    if preset.autoApply ~= nil
        and type(preset.autoApply) ~= "boolean"
    then
        append(errors, "Preset autoApply must be true or false.")
    end

    local variableNames = {}
    local variables = variableDefinitions(preset)
    if #variables > 8 then
        append(errors, "Profiles can request at most eight values.")
    end
    for _, definition in ipairs(variables) do
        local name = definition.name
        if type(name) ~= "string"
            or not string.match(name, "^[a-z][a-z0-9_]*$")
            or #name > 32
        then
            append(errors, "Profile value names must use lowercase letters, numbers, or underscores.")
        elseif variableNames[name] then
            append(errors, 'Duplicate profile value "' .. name .. '".')
        else
            variableNames[name] = true
        end
        if not isNonEmptyString(definition.label)
            or #definition.label > 80
        then
            append(errors, 'Profile value "' .. tostring(name) .. '" needs a short label.')
        end
        if definition.kind ~= "player" then
            append(errors, 'Profile value "' .. tostring(name) .. '" must use the player kind.')
        end
    end

    local requirements = preset.requirements or {}
    if type(requirements) ~= "table" then
        append(errors, "Preset requirements must be a table.")
        requirements = {}
    end

    if requirements.class ~= nil
        and not isNonEmptyString(requirements.class)
    then
        append(errors, "Preset class requirement must be a string.")
    end

    if requirements.race ~= nil
        and not isNonEmptyString(requirements.race)
    then
        append(errors, "Preset race requirement must be a string.")
    end

    local macroNames = {}
    local macros = preset.macros or {}
    if type(macros) ~= "table" then
        append(errors, "Preset macros must be a list.")
        macros = {}
    end

    for _, macro in ipairs(macros) do
        local name = macro.name
        if not isNonEmptyString(name) or #name > 16 then
            append(errors, "Macro names must be 1 to 16 characters.")
        end

        if isNonEmptyString(name) then
            if macroNames[name] then
                append(errors, 'Duplicate macro name "' .. name .. '".')
            end
            macroNames[name] = true
        end

        if type(macro.body) ~= "string" then
            append(errors, 'Macro "' .. tostring(name) .. '" needs a body.')
        elseif #macro.body > 255 then
            append(
                errors,
                'Macro "' .. tostring(name) .. '" exceeds 255 characters.'
            )
        end

        if type(macro.body) == "string" then
            for variableName in string.gmatch(
                macro.body,
                "{{([^{}]+)}}"
            ) do
                if not variableNames[variableName] then
                    append(
                        errors,
                        'Macro "'
                            .. tostring(name)
                            .. '" references unknown value "'
                            .. variableName
                            .. '".'
                    )
                end
            end
        end

        if macro.icon ~= nil
            and type(macro.icon) ~= "number"
            and type(macro.icon) ~= "string"
        then
            append(
                errors,
                'Macro "' .. tostring(name) .. '" has an invalid icon.'
            )
        end

        if type(macro.perCharacter) ~= "boolean" then
            append(
                errors,
                'Macro "'
                    .. tostring(name)
                    .. '" must declare perCharacter.'
            )
        end
    end

    local actionSlots = {}
    local actions = preset.actions or {}
    if type(actions) ~= "table" then
        append(errors, "Preset actions must be a list.")
        actions = {}
    end

    for _, action in ipairs(actions) do
        local slot = action.slot
        if not isInteger(slot) or slot < 1 or slot > 120 then
            append(errors, "Action slots must be integers from 1 to 120.")
        elseif actionSlots[slot] then
            append(errors, "Duplicate action slot " .. slot .. ".")
        else
            actionSlots[slot] = true
        end

        if action.kind ~= "spell" and action.kind ~= "macro" then
            append(
                errors,
                "Action kind must be either spell or macro."
            )
        end

        if not isNonEmptyString(action.name) then
            append(errors, "Every action needs a name.")
        elseif action.kind == "macro" and not macroNames[action.name] then
            append(
                errors,
                'Action references unknown macro "' .. action.name .. '".'
            )
        end

        if action.optional ~= nil and type(action.optional) ~= "boolean" then
            append(
                errors,
                'Action "' .. tostring(action.name) .. '" has invalid optional.'
            )
        end

        if action.label ~= nil
            and not isNonEmptyString(action.label)
        then
            append(
                errors,
                'Action "' .. tostring(action.name) .. '" has invalid label.'
            )
        end
    end

    local bindingKeys = {}
    local bindings = preset.bindings or {}
    if type(bindings) ~= "table" then
        append(errors, "Preset bindings must be a list.")
        bindings = {}
    end

    for _, binding in ipairs(bindings) do
        if not isInteger(binding.slot)
            or binding.slot < 1
            or binding.slot > 120
        then
            append(errors, "Binding slots must be integers from 1 to 120.")
        elseif not Planner.BindingCommand(binding.slot) then
            append(
                errors,
                "Action slot "
                    .. binding.slot
                    .. " does not have a supported WoW binding command."
            )
        elseif not actionSlots[binding.slot] then
            append(
                errors,
                "Binding references action slot "
                    .. binding.slot
                    .. " without a preset action."
            )
        end

        if not isNonEmptyString(binding.key) then
            append(errors, "Every binding needs a key.")
        elseif bindingKeys[binding.key] then
            append(
                errors,
                'Duplicate binding key "' .. binding.key .. '".'
            )
        else
            bindingKeys[binding.key] = true
        end
    end

    local cvarNames = {}
    local cvars = preset.cvars or {}
    if type(cvars) ~= "table" then
        append(errors, "Preset cvars must be a list.")
        cvars = {}
    end

    for _, cvar in ipairs(cvars) do
        if not SUPPORTED_CVARS[cvar.name] then
            append(
                errors,
                'CVar "' .. tostring(cvar.name) .. '" is not supported.'
            )
        elseif cvarNames[cvar.name] then
            append(errors, 'Duplicate CVar "' .. cvar.name .. '".')
        else
            cvarNames[cvar.name] = true
        end

        local valueType = type(cvar.value)
        if valueType ~= "string"
            and valueType ~= "number"
            and valueType ~= "boolean"
        then
            append(
                errors,
                'CVar "' .. tostring(cvar.name) .. '" has an invalid value.'
            )
        end
    end

    return errors
end

function Planner.BuildPlan(preset, state)
    state = state or {}

    local plan = {
        macros = {},
        actions = {},
        bindings = {},
        cvars = {},
        errors = Planner.ValidatePreset(preset),
        skipped = {},
        totalChanges = 0,
    }

    if #plan.errors > 0 then
        return plan
    end

    local requirements = preset.requirements or {}
    local player = state.player or {}
    if requirements.class and player.class ~= requirements.class then
        append(
            plan.errors,
            "This setup requires a "
                .. requirements.class
                .. " character."
        )
    end

    if requirements.race and player.race ~= requirements.race then
        append(
            plan.errors,
            "This setup requires a "
                .. requirements.race
                .. " character."
        )
    end

    if #plan.errors > 0 then
        return plan
    end

    local macros = state.macros or {}
    for _, desired in ipairs(preset.macros or {}) do
        local current = macros[desired.name] or { exists = false }
        local scopeMismatch = current.exists
            and current.perCharacter ~= nil
            and current.perCharacter ~= desired.perCharacter

        if current.exists and current.perCharacter == nil then
            append(
                plan.errors,
                'Macro "'
                    .. desired.name
                    .. '" scope could not be determined safely.'
            )
        elseif scopeMismatch then
            append(
                plan.errors,
                'Macro "'
                    .. desired.name
                    .. '" already exists in a different macro scope.'
            )
        elseif not current.exists
            or current.body ~= desired.body
            or not sameIcon(current.icon, desired.icon or 134400)
        then
            append(plan.macros, {
                name = desired.name,
                before = current,
                after = {
                    exists = true,
                    name = desired.name,
                    icon = desired.icon or 134400,
                    body = desired.body,
                    perCharacter = desired.perCharacter,
                },
                description = (
                    current.exists and "Update " or "Create "
                ) .. 'macro "' .. desired.name .. '"',
            })
        end
    end

    local skippedSlots = {}
    local actionLabels = {}
    local actions = state.actions or {}
    local spells = state.spells or {}
    for _, desired in ipairs(preset.actions or {}) do
        actionLabels[desired.slot] = desired.label or desired.name
        local after
        if desired.kind == "spell" then
            local spellID = spells[desired.name]
            if not spellID then
                if desired.optional then
                    skippedSlots[desired.slot] = true
                    append(plan.skipped, {
                        category = "action",
                        slot = desired.slot,
                        name = desired.name,
                        reason = "Spell is not known yet.",
                    })
                else
                    append(
                        plan.errors,
                        'Required spell "' .. desired.name .. '" is not known.'
                    )
                end
            else
                after = {
                    kind = "spell",
                    id = spellID,
                    name = desired.name,
                }
            end
        else
            after = {
                kind = "macro",
                name = desired.name,
            }
        end

        if after then
            local targets = Planner.ActionTargets(
                preset,
                desired,
                player.class
            )
            for _, target in ipairs(targets) do
                local current = actions[target.slot]
                    or { kind = nil, restorable = true }
                if not sameAction(current, after) then
                    if current.restorable == false then
                        append(
                            plan.errors,
                            "Action slot "
                                .. target.slot
                                .. " contains an unsupported action and cannot be safely changed."
                        )
                    else
                        local location = target.label
                                and target.label
                                    .. " button "
                                    .. target.button
                            or "action slot " .. target.slot
                        append(plan.actions, {
                            slot = target.slot,
                            before = current,
                            after = after,
                            description = "Put "
                                .. (desired.label or desired.name)
                                .. " in "
                                .. location,
                        })
                    end
                end
            end
        end
    end

    local bindings = state.bindings or {}
    for _, desired in ipairs(preset.bindings or {}) do
        if not skippedSlots[desired.slot] then
            local command = Planner.BindingCommand(desired.slot)
            local current = bindings[desired.key] or ""
            if current ~= command then
                append(plan.bindings, {
                    key = desired.key,
                    slot = desired.slot,
                    actionName = actionLabels[desired.slot],
                    before = current,
                    after = command,
                    description = "Bind "
                        .. desired.key
                        .. " to action slot "
                        .. desired.slot,
                })
            end
        end
    end

    local cvars = state.cvars or {}
    for _, desired in ipairs(preset.cvars or {}) do
        local after = normalizedString(desired.value)
        local current = normalizedString(cvars[desired.name] or "")
        if current ~= after then
            append(plan.cvars, {
                name = desired.name,
                before = current,
                after = after,
                description = "Set "
                    .. desired.name
                    .. " to "
                    .. after,
            })
        end
    end

    plan.totalChanges = #plan.macros
        + #plan.actions
        + #plan.bindings
        + #plan.cvars

    return plan
end
