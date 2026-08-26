local _, AutoMod = ...

AutoMod = AutoMod or {}

local Codec = {
    HEADER = "AUTOMOD_PROFILE_V2",
    MAX_TEXT_LENGTH = 65535,
    MAX_LINES = 1000,
    MAX_ID_LENGTH = 80,
    MAX_TITLE_LENGTH = 80,
    MAX_DESCRIPTION_LENGTH = 500,
    MAX_USAGE_NOTES = 50,
    MAX_USAGE_NOTE_LENGTH = 500,
    MAX_NOTE_TABS = 6,
    MAX_NOTE_TAB_ID_LENGTH = 24,
    MAX_NOTE_TAB_TITLE_LENGTH = 20,
    MAX_NOTE_ROWS_PER_TAB = 50,
    MAX_NOTE_TEXTS_PER_TAB = 50,
    MAX_NOTE_FIELD_LENGTH = 500,
}
AutoMod.ProfileCodec = Codec

local function failure(message)
    return {
        ok = false,
        error = message,
    }
end

local function encode(value)
    return (
        tostring(value or ""):gsub(
            "([%%%c])",
            function(character)
                return string.format("%%%02X", string.byte(character))
            end
        )
    )
end

local function decode(value)
    value = tostring(value or "")
    local position = 1

    while true do
        local percent = string.find(value, "%", position, true)
        if not percent then
            break
        end

        local code = string.sub(value, percent + 1, percent + 2)
        if #code ~= 2 or not string.match(code, "^%x%x$") then
            return nil, "Invalid percent encoding."
        end
        position = percent + 3
    end

    return (
        value:gsub("%%(%x%x)", function(code)
            return string.char(tonumber(code, 16))
        end)
    )
end

local function booleanText(value)
    if value == nil then
        return ""
    end
    return value and "1" or "0"
end

local function iconFields(icon)
    if icon == nil then
        return "empty", ""
    elseif type(icon) == "number" then
        return "number", tostring(icon)
    end

    return "string", encode(icon)
end

local function parseBoolean(value)
    if value == "" then
        return nil
    elseif value == "1" then
        return true
    elseif value == "0" then
        return false
    end

    return nil, "Expected 1, 0, or an empty boolean field."
end

local function integer(value, label)
    local number = tonumber(value)
    if not number or number < 1 or number % 1 ~= 0 then
        return nil, label .. " must be a positive integer."
    end
    return number
end

local function fields(line)
    local result = {}
    for value in string.gmatch(line .. "\t", "(.-)\t") do
        result[#result + 1] = value
    end
    return result
end

local function decodedField(row, index, lineNumber)
    local value, err = decode(row[index])
    if not value then
        return nil, "Line "
            .. lineNumber
            .. ": "
            .. tostring(err)
    end
    return value
end

local function expectFields(row, count, lineNumber)
    if #row ~= count then
        return "Line "
            .. lineNumber
            .. ": expected "
            .. count
            .. " fields, found "
            .. #row
            .. "."
    end
end

local UNSUPPORTED_MACRO_COMMANDS = {
    click = true,
    console = true,
    dump = true,
    run = true,
    script = true,
}

local FIELD_RECORDS = {
    action = true,
    binding = true,
    cvar = true,
    definition = true,
    macro = true,
    note = true,
    note_row = true,
    note_tab = true,
    note_text = true,
    variable = true,
}

local function trim(value)
    return tostring(value or ""):match("^%s*(.-)%s*$") or ""
end

function Codec.NormalizeName(value)
    local name = trim(value):gsub("%s+", " ")
    if name == "" then
        return nil, "Enter a profile name."
    end
    if #name > Codec.MAX_TITLE_LENGTH then
        return nil, "The profile name is too long."
    end
    return name
end

local function baseProfileID(name)
    local id = string.lower(name)
    id = id:gsub("[^a-z0-9]+", "-")
    id = id:gsub("^-+", ""):gsub("-+$", "")
    if id == "" then
        id = "profile"
    end
    return string.sub(id, 1, Codec.MAX_ID_LENGTH - 4)
end

function Codec.NewProfileID(name, registry)
    local base = baseProfileID(name)
    local candidate = base
    local suffix = 2
    while registry and registry:Get(candidate) do
        candidate = base .. "-" .. suffix
        suffix = suffix + 1
    end
    return candidate
end

local function validateImportLimits(profile)
    if type(profile) ~= "table" then
        return failure("Imported profile must be a table.")
    end
    if #tostring(profile.id or "") > Codec.MAX_ID_LENGTH then
        return failure("Imported profile id is too long.")
    end
    if #tostring(profile.title or "") > Codec.MAX_TITLE_LENGTH then
        return failure("Imported profile title is too long.")
    end
    if #tostring(profile.description or "")
        > Codec.MAX_DESCRIPTION_LENGTH
    then
        return failure("Imported profile description is too long.")
    end

    local notes = profile.usageNotes or {}
    if #notes > Codec.MAX_USAGE_NOTES then
        return failure("Imported profile has too many usage notes.")
    end
    for _, note in ipairs(notes) do
        if #tostring(note) > Codec.MAX_USAGE_NOTE_LENGTH then
            return failure("An imported profile usage note is too long.")
        end
    end

    local noteTabs = profile.noteTabs or {}
    if #noteTabs > Codec.MAX_NOTE_TABS then
        return failure("Imported profile has too many note tabs.")
    end
    for _, tab in ipairs(noteTabs) do
        if #tostring(tab.id or "") > Codec.MAX_NOTE_TAB_ID_LENGTH then
            return failure("An imported note tab identifier is too long.")
        end
        if #tostring(tab.title or "") > Codec.MAX_NOTE_TAB_TITLE_LENGTH then
            return failure("An imported note tab title is too long.")
        end
        if #(tab.rows or {}) > Codec.MAX_NOTE_ROWS_PER_TAB then
            return failure("An imported note tab has too many rows.")
        end
        if #(tab.text or {}) > Codec.MAX_NOTE_TEXTS_PER_TAB then
            return failure("An imported note tab has too many text blocks.")
        end
        for _, text in ipairs(tab.text or {}) do
            if #tostring(text) > Codec.MAX_NOTE_FIELD_LENGTH then
                return failure("An imported note text block is too long.")
            end
        end
        for _, noteRow in ipairs(tab.rows or {}) do
            for _, key in ipairs({
                "input",
                "action",
                "when",
                "next",
                "icon",
            }) do
                if #tostring(noteRow[key] or "")
                    > Codec.MAX_NOTE_FIELD_LENGTH
                then
                    return failure("An imported note row field is too long.")
                end
            end
        end
    end

    if #(profile.macros or {}) > 120
        or #(profile.actions or {}) > 120
        or #(profile.bindings or {}) > 240
        or #(profile.cvars or {}) > 20
    then
        return failure("Imported profile contains too many managed entries.")
    end
    if #(profile.variables or {}) > 8 then
        return failure("Imported profile contains too many requested values.")
    end

    return {
        ok = true,
    }
end

local function validateImportedMacroCommands(profile)
    for _, macro in ipairs(profile.macros or {}) do
        if type(macro) == "table" then
            for line in string.gmatch(
                tostring(macro.body or "") .. "\n",
                "(.-)\n"
            ) do
                local command = string.match(line, "^%s*/([%a]+)")
                command = command and string.lower(command)
                if command and UNSUPPORTED_MACRO_COMMANDS[command] then
                    return failure(
                        'Macro "'
                            .. tostring(macro.name)
                            .. '" uses unsupported imported command /'
                            .. command
                            .. "."
                    )
                end
            end
        end
    end

    return {
        ok = true,
    }
end

local function validateProfile(profile, planner)
    if type(planner) ~= "table"
        or type(planner.ValidatePreset) ~= "function"
    then
        return failure("Profile validator is unavailable.")
    end

    local withinLimits = validateImportLimits(profile)
    if not withinLimits.ok then
        return withinLimits
    end

    local safeCommands = validateImportedMacroCommands(profile)
    if not safeCommands.ok then
        return safeCommands
    end

    local validated, errors = pcall(planner.ValidatePreset, profile)
    if not validated then
        return failure(
            "Profile validation failed: " .. tostring(errors)
        )
    end
    if #errors > 0 then
        return failure(
            "Profile validation failed: " .. table.concat(errors, " ")
        )
    end

    return {
        ok = true,
        profile = profile,
    }
end

function Codec.Export(profile)
    local requirements = profile.requirements or {}
    local lines = {
        Codec.HEADER,
        table.concat({
            "definition",
            tostring(profile.version or ""),
            booleanText(profile.autoApply),
            encode(profile.description),
            encode(requirements.class),
            encode(requirements.race),
        }, "\t"),
    }

    if #(profile.noteTabs or {}) > 0 then
        for _, tab in ipairs(profile.noteTabs) do
            lines[#lines + 1] = table.concat({
                "note_tab",
                encode(tab.id),
                encode(tab.title),
                encode(tab.format),
            }, "\t")
            if tab.format == "structured" then
                for _, noteRow in ipairs(tab.rows or {}) do
                    lines[#lines + 1] = table.concat({
                        "note_row",
                        encode(tab.id),
                        encode(noteRow.input),
                        encode(noteRow.action),
                        encode(noteRow.when),
                        encode(noteRow.next),
                        encode(noteRow.icon),
                    }, "\t")
                end
            else
                for _, text in ipairs(tab.text or {}) do
                    lines[#lines + 1] = table.concat({
                        "note_text",
                        encode(tab.id),
                        encode(text),
                    }, "\t")
                end
            end
        end
    else
        for _, note in ipairs(profile.usageNotes or {}) do
            lines[#lines + 1] = table.concat({
                "note",
                encode(note),
            }, "\t")
        end
    end

    for _, variable in ipairs(profile.variables or {}) do
        lines[#lines + 1] = table.concat({
            "variable",
            encode(variable.name),
            encode(variable.label),
            encode(variable.kind),
        }, "\t")
    end

    for _, macro in ipairs(profile.macros or {}) do
        local iconType, iconValue = iconFields(macro.icon)
        lines[#lines + 1] = table.concat({
            "macro",
            encode(macro.name),
            iconType,
            iconValue,
            encode(macro.body),
            booleanText(macro.perCharacter),
        }, "\t")
    end

    for _, action in ipairs(profile.actions or {}) do
        lines[#lines + 1] = table.concat({
            "action",
            tostring(action.slot or ""),
            encode(action.kind),
            encode(action.name),
            encode(action.label),
            booleanText(action.optional),
        }, "\t")
    end

    for _, binding in ipairs(profile.bindings or {}) do
        lines[#lines + 1] = table.concat({
            "binding",
            tostring(binding.slot or ""),
            encode(binding.key),
        }, "\t")
    end

    for _, cvar in ipairs(profile.cvars or {}) do
        lines[#lines + 1] = table.concat({
            "cvar",
            encode(cvar.name),
            encode(cvar.value),
        }, "\t")
    end

    lines[#lines + 1] = "end"
    return table.concat(lines, "\n")
end

function Codec.Decode(text, planner, metadata)
    if type(text) ~= "string" then
        return failure("Profile text is required.")
    end
    if #text > Codec.MAX_TEXT_LENGTH then
        return failure("Profile text is too long.")
    end

    text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
    local lines = {}
    for line in string.gmatch(text .. "\n", "(.-)\n") do
        lines[#lines + 1] = line
    end
    while #lines > 0 and lines[#lines] == "" do
        table.remove(lines)
    end

    if #lines > Codec.MAX_LINES then
        return failure("Profile text contains too many lines.")
    end
    if lines[1] ~= Codec.HEADER then
        return failure(
            "Profile text must begin with " .. Codec.HEADER .. "."
        )
    end

    local profile
    local noteTabsByID = {}
    local ended = false
    for lineNumber = 2, #lines do
        local line = lines[lineNumber]
        if line ~= "" then
            if ended then
                return failure(
                    "Line "
                        .. lineNumber
                        .. ": content appears after the end record."
                )
            end

            local normalizedLine = line:gsub("<TAB>", "\t")
            local row = fields(normalizedLine)
            local recordType = row[1]
            local countError
            local spacedRecord = line:match("^([%a_]+)%s")
            if #row == 1 and FIELD_RECORDS[spacedRecord] then
                return failure(
                    "Line "
                        .. lineNumber
                        .. ": separate fields with the exact <TAB> token, not spaces."
                )
            end
            if #row == 1 then
                local collapsedRecord
                for expectedRecord in pairs(FIELD_RECORDS) do
                    if line ~= expectedRecord
                        and string.sub(
                            line,
                            1,
                            #expectedRecord
                        ) == expectedRecord
                    then
                        collapsedRecord = expectedRecord
                        break
                    end
                end
                if collapsedRecord then
                    return failure(
                        "Line "
                            .. lineNumber
                            .. ": copied profile fields have no field separators. Use the exact <TAB> token between fields."
                    )
                end
            end

            if recordType == "definition" then
                countError = expectFields(row, 6, lineNumber)
                if countError then
                    return failure(countError)
                end
                if profile then
                    return failure(
                        "Profile text has multiple definition records."
                    )
                end

                local version, versionError = integer(
                    row[2],
                    "Profile version"
                )
                local autoApply, autoApplyError = parseBoolean(row[3])
                local description, descriptionError =
                    decodedField(row, 4, lineNumber)
                local class, classError = decodedField(row, 5, lineNumber)
                local race, raceError = decodedField(row, 6, lineNumber)
                local parseError = versionError
                    or autoApplyError
                    or descriptionError
                    or classError
                    or raceError
                if parseError then
                    return failure(parseError)
                end

                profile = {
                    id = metadata and metadata.id or "profile-preview",
                    title = metadata and metadata.title or "Profile Preview",
                    version = version,
                    autoApply = autoApply,
                    description = description,
                    usageNotes = {},
                    noteTabs = {},
                    variables = {},
                    requirements = {
                        class = class ~= "" and class or nil,
                        race = race ~= "" and race or nil,
                    },
                    macros = {},
                    actions = {},
                    bindings = {},
                    cvars = {},
                }
            elseif recordType == "end" then
                countError = expectFields(row, 1, lineNumber)
                if countError then
                    return failure(countError)
                end
                ended = true
            else
                if not profile then
                    return failure(
                        "Line "
                            .. lineNumber
                            .. ": the definition record must come first."
                    )
                end

                if recordType == "note" then
                    countError = expectFields(row, 2, lineNumber)
                    if countError then
                        return failure(countError)
                    end
                    local note, err = decodedField(row, 2, lineNumber)
                    if err then
                        return failure(err)
                    end
                    if #profile.noteTabs > 0 then
                        return failure(
                            "Do not mix legacy notes with note tabs."
                        )
                    end
                    profile.usageNotes[#profile.usageNotes + 1] = note
                elseif recordType == "note_tab" then
                    countError = expectFields(row, 4, lineNumber)
                    if countError then
                        return failure(countError)
                    end
                    if #profile.usageNotes > 0 then
                        return failure(
                            "Do not mix legacy notes with note tabs."
                        )
                    end
                    local id, idError = decodedField(row, 2, lineNumber)
                    local title, titleError =
                        decodedField(row, 3, lineNumber)
                    local format, formatError =
                        decodedField(row, 4, lineNumber)
                    local parseError = idError
                        or titleError
                        or formatError
                    if parseError then
                        return failure(parseError)
                    end
                    if not string.match(id, "^[a-z][a-z0-9_]*$") then
                        return failure(
                            "Line "
                                .. lineNumber
                                .. ": note tab identifiers need lowercase letters, numbers, or underscores."
                        )
                    end
                    if noteTabsByID[id] then
                        return failure(
                            'Duplicate note tab "' .. id .. '".'
                        )
                    end
                    if title == "" then
                        return failure(
                            "Line "
                                .. lineNumber
                                .. ": enter a note tab title."
                        )
                    end
                    if format ~= "structured" and format ~= "freeform" then
                        return failure(
                            "Line "
                                .. lineNumber
                                .. ": note tab format must be structured or freeform."
                        )
                    end
                    local tab = {
                        id = id,
                        title = title,
                        format = format,
                        rows = {},
                        text = {},
                    }
                    profile.noteTabs[#profile.noteTabs + 1] = tab
                    noteTabsByID[id] = tab
                elseif recordType == "note_text" then
                    countError = expectFields(row, 3, lineNumber)
                    if countError then
                        return failure(countError)
                    end
                    local tabID, tabIDError =
                        decodedField(row, 2, lineNumber)
                    local text, textError =
                        decodedField(row, 3, lineNumber)
                    if tabIDError or textError then
                        return failure(tabIDError or textError)
                    end
                    local tab = noteTabsByID[tabID]
                    if not tab then
                        return failure(
                            "Declare note tab "
                                .. tabID
                                .. " before its content."
                        )
                    end
                    if tab.format ~= "freeform" then
                        return failure(
                            'Note tab "'
                                .. tabID
                                .. '" is structured and cannot contain note text.'
                        )
                    end
                    if text == "" then
                        return failure(
                            "Line "
                                .. lineNumber
                                .. ": note text cannot be empty."
                        )
                    end
                    tab.text[#tab.text + 1] = text
                elseif recordType == "note_row" then
                    countError = expectFields(row, 7, lineNumber)
                    if countError then
                        return failure(countError)
                    end
                    local values = {}
                    local parseError
                    for index = 2, 7 do
                        values[index], parseError =
                            decodedField(row, index, lineNumber)
                        if parseError then
                            return failure(parseError)
                        end
                    end
                    local tabID = values[2]
                    local tab = noteTabsByID[tabID]
                    if not tab then
                        return failure(
                            "Declare note tab "
                                .. tabID
                                .. " before its content."
                        )
                    end
                    if tab.format ~= "structured" then
                        return failure(
                            'Note tab "'
                                .. tabID
                                .. '" is freeform and cannot contain note rows.'
                        )
                    end
                    if values[3] == "" or values[4] == "" then
                        return failure(
                            "Line "
                                .. lineNumber
                                .. ": a note row needs an input and an action."
                        )
                    end
                    tab.rows[#tab.rows + 1] = {
                        input = values[3],
                        action = values[4],
                        when = values[5],
                        next = values[6],
                        icon = values[7],
                    }
                elseif recordType == "variable" then
                    countError = expectFields(row, 4, lineNumber)
                    if countError then
                        return failure(countError)
                    end
                    local name, nameError =
                        decodedField(row, 2, lineNumber)
                    local label, labelError =
                        decodedField(row, 3, lineNumber)
                    local kind, kindError =
                        decodedField(row, 4, lineNumber)
                    local variableError = nameError
                        or labelError
                        or kindError
                    if variableError then
                        return failure(variableError)
                    end
                    profile.variables[#profile.variables + 1] = {
                        name = name,
                        label = label,
                        kind = kind,
                    }
                elseif recordType == "macro" then
                    countError = expectFields(row, 6, lineNumber)
                    if countError then
                        return failure(countError)
                    end
                    local name, nameError =
                        decodedField(row, 2, lineNumber)
                    local icon
                    local iconError
                    if row[3] == "number" then
                        icon = tonumber(row[4])
                        if not icon then
                            iconError = "Macro icon must be a number."
                        end
                    elseif row[3] == "string" then
                        icon, iconError =
                            decodedField(row, 4, lineNumber)
                    elseif row[3] == "empty" and row[4] == "" then
                        icon = nil
                    else
                        iconError =
                            "Macro icon type must be number, string, or empty."
                    end
                    local body, bodyError =
                        decodedField(row, 5, lineNumber)
                    local perCharacter, perCharacterError =
                        parseBoolean(row[6])
                    local parseError = nameError
                        or iconError
                        or bodyError
                        or perCharacterError
                    if parseError then
                        return failure(parseError)
                    end
                    profile.macros[#profile.macros + 1] = {
                        name = name,
                        icon = icon,
                        body = body,
                        perCharacter = perCharacter,
                    }
                elseif recordType == "action" then
                    countError = expectFields(row, 6, lineNumber)
                    if countError then
                        return failure(countError)
                    end
                    local slot, slotError = integer(
                        row[2],
                        "Action slot"
                    )
                    local kind, kindError =
                        decodedField(row, 3, lineNumber)
                    local name, nameError =
                        decodedField(row, 4, lineNumber)
                    local label, labelError =
                        decodedField(row, 5, lineNumber)
                    local optional, optionalError =
                        parseBoolean(row[6])
                    local parseError = slotError
                        or kindError
                        or nameError
                        or labelError
                        or optionalError
                    if parseError then
                        return failure(parseError)
                    end
                    profile.actions[#profile.actions + 1] = {
                        slot = slot,
                        kind = kind,
                        name = name,
                        label = label ~= "" and label or nil,
                        optional = optional,
                    }
                elseif recordType == "binding" then
                    countError = expectFields(row, 3, lineNumber)
                    if countError then
                        return failure(countError)
                    end
                    local slot, slotError = integer(
                        row[2],
                        "Binding slot"
                    )
                    local key, keyError =
                        decodedField(row, 3, lineNumber)
                    if slotError or keyError then
                        return failure(slotError or keyError)
                    end
                    profile.bindings[#profile.bindings + 1] = {
                        slot = slot,
                        key = key,
                    }
                elseif recordType == "cvar" then
                    countError = expectFields(row, 3, lineNumber)
                    if countError then
                        return failure(countError)
                    end
                    local name, nameError =
                        decodedField(row, 2, lineNumber)
                    local value, valueError =
                        decodedField(row, 3, lineNumber)
                    if nameError or valueError then
                        return failure(nameError or valueError)
                    end
                    profile.cvars[#profile.cvars + 1] = {
                        name = name,
                        value = value,
                    }
                else
                    return failure(
                        "Line "
                            .. lineNumber
                            .. ': unknown record type "'
                            .. tostring(recordType)
                            .. '".'
                    )
                end
            end
        end
    end

    if not profile then
        return failure("Profile text does not contain a definition record.")
    end
    if not ended then
        return failure("Profile text does not contain an end record.")
    end

    return validateProfile(profile, planner)
end

local function storeImported(database, profile)
    database.importedProfiles =
        type(database.importedProfiles) == "table"
            and database.importedProfiles
        or {}

    local storedProfiles = {}
    local stored = false
    for _, imported in ipairs(database.importedProfiles) do
        if imported.id == profile.id then
            if not stored then
                storedProfiles[#storedProfiles + 1] = profile
                stored = true
            end
        else
            storedProfiles[#storedProfiles + 1] = imported
        end
    end

    if not stored then
        storedProfiles[#storedProfiles + 1] = profile
    end
    database.importedProfiles = storedProfiles
end

local function removeImported(database, profileID)
    local storedProfiles = {}
    for _, imported in ipairs(database.importedProfiles or {}) do
        if imported.id ~= profileID then
            storedProfiles[#storedProfiles + 1] = imported
        end
    end
    database.importedProfiles = storedProfiles
end

function Codec.Import(name, text, database, registry, planner)
    database = database or {}
    local normalizedName, nameError = Codec.NormalizeName(name)
    if not normalizedName then
        return failure(nameError)
    end

    local id = Codec.NewProfileID(normalizedName, registry)
    local decoded = Codec.Decode(text, planner, {
        id = id,
        title = normalizedName,
    })
    if not decoded.ok then
        return decoded
    end

    local profile = decoded.profile
    local registered = registry:Register(profile)
    if not registered.ok then
        return registered
    end

    storeImported(database, profile)
    return {
        ok = true,
        profile = profile,
        replaced = false,
        versionAdjusted = false,
    }
end

function Codec.EffectiveReplacementVersion(profile, previous)
    local version = profile.version
    if Codec.Export(previous) ~= Codec.Export(profile)
        and version <= previous.version
    then
        return previous.version + 1, true
    end

    return version, false
end

function Codec.Replace(profileID, name, text, database, registry, planner)
    database = database or {}
    local previous = registry:Get(profileID)
    if not previous then
        return failure(
            "Select a profile before you update it."
        )
    end

    local normalizedName, nameError = Codec.NormalizeName(name)
    if not normalizedName then
        return failure(nameError)
    end
    local decoded = Codec.Decode(text, planner, {
        id = previous.id,
        title = normalizedName,
    })
    if not decoded.ok then
        return decoded
    end
    local profile = decoded.profile

    local effectiveVersion, versionAdjusted =
        Codec.EffectiveReplacementVersion(profile, previous)
    profile.version = effectiveVersion

    local registered = registry:Replace(profile, previous.id)
    if not registered.ok then
        return registered
    end

    storeImported(database, profile)
    if database.activeProfileID == profile.id then
        database.activeProfileTitle = profile.title
    end
    return {
        ok = true,
        profile = profile,
        replaced = true,
        versionAdjusted = versionAdjusted,
    }
end

function Codec.Rename(profileID, name, database, registry)
    database = database or {}
    local profile = registry:Get(profileID)
    if not profile then
        return failure("Select a profile before you rename it.")
    end

    local normalizedName, nameError = Codec.NormalizeName(name)
    if not normalizedName then
        return failure(nameError)
    end

    profile.title = normalizedName
    storeImported(database, profile)
    if database.activeProfileID == profile.id then
        database.activeProfileTitle = profile.title
    end

    return {
        ok = true,
        profile = profile,
        renamed = true,
    }
end

function Codec.Delete(profileID, database, registry)
    database = database or {}
    if type(registry) ~= "table"
        or type(registry.Get) ~= "function"
        or type(registry.Remove) ~= "function"
    then
        return failure("Profile list is unavailable.")
    end

    local profile = registry:Get(profileID)
    if not profile then
        return failure("Select a profile before you delete it.")
    end

    local wasActive = database.activeProfileID == profileID
    local wasSelected = database.selectedProfileID == profileID
    local removed = registry:Remove(profileID)
    if not removed.ok then
        return removed
    end

    removeImported(database, profileID)
    if type(database.profileVariables) == "table" then
        database.profileVariables[profileID] = nil
    end
    if database.lastAppliedPresetID == profileID then
        database.lastAppliedPresetID = nil
        database.lastAppliedPresetVersion = nil
    end
    if database.autoApplySuppressedPresetID == profileID then
        database.autoApplySuppressedPresetID = nil
        database.autoApplySuppressedPresetVersion = nil
    end

    local active = registry:GetAvailable(database.activeProfileID)
    if wasActive or not active then
        active = removed.selected or registry:Default()
        database.activeProfileID = active and active.id or nil
        database.activeProfileTitle = active and active.title or nil
        database.currentControlNotes = nil
        database.autoApplySuppressedPresetID = active and active.id or nil
        database.autoApplySuppressedPresetVersion =
            active and active.version or nil
    end

    local selected = registry:GetAvailable(database.selectedProfileID)
    if wasSelected or not selected then
        selected = removed.selected or active or registry:Default()
        database.selectedProfileID = selected and selected.id or nil
    end

    return {
        ok = true,
        profile = profile,
        selected = selected,
    }
end

function Codec.LoadImported(database, registry, planner)
    database = database or {}
    local errors = {}
    if type(database.importedProfiles) ~= "table" then
        database.importedProfiles = {}
    end

    for index, profile in ipairs(database.importedProfiles) do
        local validated = validateProfile(profile, planner)
        if not validated.ok then
            errors[#errors + 1] = "Saved profile "
                .. index
                .. ": "
                .. validated.error
        else
            local registered = registry:Register(profile)
            if not registered.ok then
                errors[#errors + 1] = "Saved profile "
                    .. index
                    .. ": "
                    .. registered.error
            end
        end
    end

    return {
        ok = #errors == 0,
        errors = errors,
    }
end
