local _, AutoMod = ...

AutoMod = AutoMod or {}

local Registry = {}
Registry.__index = Registry

local function invalidRegistration(message)
    return {
        ok = false,
        error = message,
    }
end

local function registrationError(profile)
    if type(profile) ~= "table" then
        return "Profile must be a table."
    end

    if type(profile.id) ~= "string" or profile.id == "" then
        return "Profile must have a non-empty id."
    end

    if type(profile.title) ~= "string" or profile.title == "" then
        return "Profile must have a non-empty title."
    end

    if type(profile.version) ~= "number" then
        return "Profile must have a numeric version."
    end
end

local function sameRequirement(expected, actual)
    if expected == nil then
        return true
    end
    if type(actual) ~= "string" or actual == "" then
        return false
    end

    return string.lower(tostring(expected))
        == string.lower(actual)
end

function Registry.New()
    return setmetatable({
        ordered = {},
        byID = {},
        builtInByID = {},
        builtInProfilesByID = {},
        overriddenByID = {},
        defaultID = nil,
        character = nil,
    }, Registry)
end

function Registry:SetCharacter(character)
    if type(character) ~= "table" then
        self.character = nil
        return
    end

    self.character = {
        class = character.class,
        race = character.race,
    }
end

function Registry:IsAvailable(profile)
    if type(profile) ~= "table" then
        return false
    end
    if not self.character then
        return true
    end

    local requirements = profile.requirements or {}
    return sameRequirement(
        requirements.class,
        self.character.class
    ) and sameRequirement(
        requirements.race,
        self.character.race
    )
end

function Registry:Register(profile, options)
    options = options or {}
    local invalid = registrationError(profile)
    if invalid then
        return invalidRegistration(invalid)
    end

    if self.byID[profile.id] then
        return invalidRegistration(
            string.format('Profile id "%s" is already registered.', profile.id)
        )
    end

    self.byID[profile.id] = profile
    table.insert(self.ordered, profile)
    if options.builtIn then
        self.builtInByID[profile.id] = true
        self.builtInProfilesByID[profile.id] = profile
    elseif self.builtInByID[profile.id] then
        self.overriddenByID[profile.id] = true
    end

    if options.default or not self.defaultID then
        self.defaultID = profile.id
    end

    return {
        ok = true,
        profile = profile,
    }
end

function Registry:Replace(profile, replacedProfileID)
    local invalid = registrationError(profile)
    if invalid then
        return invalidRegistration(invalid)
    end

    local previousID = replacedProfileID or profile.id
    local previous = self.byID[previousID]
    if not previous then
        return self:Register(profile)
    end
    if previousID ~= profile.id and self.byID[profile.id] then
        return invalidRegistration(
            string.format(
                'Profile id "%s" is already registered.',
                profile.id
            )
        )
    end

    for index, registered in ipairs(self.ordered) do
        if registered.id == previousID then
            self.ordered[index] = profile
            break
        end
    end
    if previousID ~= profile.id then
        self.byID[previousID] = nil
        self.overriddenByID[previousID] = nil
        if self.defaultID == previousID then
            self.defaultID = profile.id
        end
    end
    self.byID[profile.id] = profile
    if self:IsBuiltIn(profile.id) then
        self.overriddenByID[profile.id] = true
    end

    return {
        ok = true,
        profile = profile,
        previous = previous,
        replaced = true,
    }
end

function Registry:IsBuiltIn(profileID)
    return self.builtInByID[profileID] == true
end

function Registry:IsOverride(profileID)
    return self.overriddenByID[profileID] == true
end

function Registry:RestoreBuiltIn(profileID)
    local bundled = self.builtInProfilesByID[profileID]
    if not bundled then
        return invalidRegistration(
            string.format(
                'Profile "%s" does not have a built-in version.',
                tostring(profileID)
            )
        )
    end

    local previous = self.byID[profileID]
    for index, registered in ipairs(self.ordered) do
        if registered.id == profileID then
            self.ordered[index] = bundled
            break
        end
    end
    self.byID[profileID] = bundled
    self.overriddenByID[profileID] = nil

    return {
        ok = true,
        profile = bundled,
        previous = previous,
        reset = true,
    }
end

function Registry:Remove(profileID)
    local profile = self.byID[profileID]
    if not profile then
        return invalidRegistration(
            string.format('Unknown profile "%s".', tostring(profileID))
        )
    end
    if self:IsBuiltIn(profileID) then
        return invalidRegistration(
            "Built-in profiles cannot be deleted."
        )
    end

    return self:RemoveAny(profileID)
end

function Registry:RemoveAny(profileID)
    local profile = self.byID[profileID]
    if not profile then
        return invalidRegistration(
            string.format('Unknown profile "%s".', tostring(profileID))
        )
    end
    local builtIn = self:IsBuiltIn(profileID)
    for index, registered in ipairs(self.ordered) do
        if registered.id == profileID then
            table.remove(self.ordered, index)
            break
        end
    end
    self.byID[profileID] = nil
    self.overriddenByID[profileID] = nil
    if not builtIn then
        self.builtInByID[profileID] = nil
        self.builtInProfilesByID[profileID] = nil
    end

    if self.defaultID == profileID then
        self.defaultID = self.ordered[1]
            and self.ordered[1].id
            or nil
    end

    return {
        ok = true,
        profile = profile,
        builtIn = builtIn,
    }
end

function Registry:Get(profileID)
    return self.byID[profileID]
end

function Registry:GetAvailable(profileID)
    local profile = self:Get(profileID)
    if self:IsAvailable(profile) then
        return profile
    end
end

function Registry:All()
    local profiles = {}
    for _, profile in ipairs(self.ordered) do
        if self:IsAvailable(profile) then
            profiles[#profiles + 1] = profile
        end
    end
    return profiles
end

function Registry:Default()
    local preferred = self:GetAvailable(self.defaultID)
    if preferred then
        return preferred
    end

    for _, profile in ipairs(self.ordered) do
        if self:IsAvailable(profile) then
            return profile
        end
    end
end

function Registry:Active(database)
    database = database or {}
    return self:GetAvailable(database.activeProfileID)
        or self:Default()
end

function Registry:Selected(database)
    database = database or {}
    return self:GetAvailable(database.selectedProfileID)
        or self:Active(database)
        or self:Default()
end

function Registry:MatchingOrder(database)
    database = database or {}
    local ordered = {}
    local included = {}
    local active = self:GetAvailable(database.activeProfileID)

    if active then
        ordered[#ordered + 1] = active
        included[active.id] = true
    end

    for _, profile in ipairs(self.ordered) do
        if self:IsAvailable(profile)
            and not included[profile.id]
        then
            ordered[#ordered + 1] = profile
            included[profile.id] = true
        end
    end

    return ordered
end

function Registry:FindMatching(database, planProfile)
    if type(planProfile) ~= "function" then
        return nil
    end

    for _, profile in ipairs(self:MatchingOrder(database)) do
        if self:ProfileMatches(profile, planProfile) then
            return profile
        end
    end

    return nil
end

function Registry:ProfileMatches(profile, planProfile)
    if type(profile) ~= "table" or type(planProfile) ~= "function" then
        return false
    end

    local planned, plan = pcall(planProfile, profile)
    return planned
        and type(plan) == "table"
        and #(plan.errors or {}) == 0
        and plan.totalChanges == 0
end

function Registry:Initialize(database, character)
    database = database or {}
    self:SetCharacter(character)

    local active = self:GetAvailable(database.activeProfileID)
        or self:GetAvailable(database.lastAppliedPresetID)
        or self:Default()
    local selected = self:GetAvailable(database.selectedProfileID)
        or active

    if active then
        database.activeProfileID = active.id
        database.activeProfileTitle = active.title
    else
        database.activeProfileID = nil
        database.activeProfileTitle = nil
    end
    if selected then
        database.selectedProfileID = selected.id
    else
        database.selectedProfileID = nil
    end

    return {
        active = active,
        selected = selected,
    }
end

function Registry:Select(database, profileID)
    local profile = self:GetAvailable(profileID)
    if not profile then
        local registered = self:Get(profileID)
        return {
            ok = false,
            error = registered
                    and string.format(
                        'Profile "%s" is not available for this character.',
                        tostring(profileID)
                    )
                or string.format(
                    'Unknown profile "%s".',
                    tostring(profileID)
                ),
        }
    end

    database.selectedProfileID = profile.id

    return {
        ok = true,
        profile = profile,
    }
end

function Registry:Activate(database, profileID)
    local result = self:Select(database, profileID)
    if not result.ok then
        return result
    end

    database.activeProfileID = result.profile.id
    database.activeProfileTitle = result.profile.title
    return result
end

AutoMod.Profiles = Registry.New()
