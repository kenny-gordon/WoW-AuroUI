-- Blizzard Click Casting (C_ClickBindings). Its bindings act on every secure
-- unit button, AuroUI's included, so AuroClick pauses while it has custom
-- bindings (question 2), says so on its page and in its editor, and offers
-- an import. Blizzard's profile changes only when the player asks for Import
-- and clear. Ported from EverClick's Native.lua and Integration.lua.
local addonName, click = ...
local engine = AuroEngine

local BUTTONS = { LeftButton = "left", RightButton = "right", MiddleButton = "middle",
    Button4 = "button4", Button5 = "button5" }

local function api()
    local bindings = _G.C_ClickBindings
    if type(bindings) == "table" and type(bindings.GetProfileInfo) == "function" then return bindings end
end

function click:NativeAvailable() return api() ~= nil end

-- Native modifiers are a bit field; its text form is the documented view.
-- Anything but Shift, Ctrl and Alt (Meta) is reported, never guessed.
local function modifiers(value)
    if value == nil or value == 0 then return "" end
    local bindings = api()
    if type(bindings.GetStringFromModifiers) ~= "function" then return nil end
    local ok, text = pcall(bindings.GetStringFromModifiers, value)
    text = ok and engine.SafeString(text)
    if type(text) ~= "string" or text == "" then return nil end
    local mods = {}
    for word in text:upper():gmatch("%a+") do
        if word:find("SHIFT") then mods.shift = true
        elseif word:find("CTRL") or word:find("CONTROL") then mods.ctrl = true
        elseif word:find("ALT") then mods.alt = true
        else return nil end
    end
    return (mods.shift and "shift-" or "") .. (mods.ctrl and "ctrl-" or "") .. (mods.alt and "alt-" or "")
end

-- combo, action, or nil, reason for one ClickBindingInfo.
function click:ConvertNativeBinding(binding)
    local types = _G.Enum and _G.Enum.ClickBindingType
    local interactions = _G.Enum and _G.Enum.ClickBindingInteraction
    if type(binding) ~= "table" or not engine.CanAccessTable(binding) or not types then return nil, "unreadable entry" end
    local button = BUTTONS[binding.button]
    if not button then return nil, "unsupported button " .. tostring(binding.button) end
    local prefix = modifiers(binding.modifiers)
    if not prefix then return nil, "unsupported modifiers on " .. tostring(binding.button) end
    local combo = prefix .. button
    local id = binding.actionID
    if binding.type == types.Spell then
        -- By name, so the highest known rank is cast, as presets do.
        local name = type(id) == "number" and self:SpellName(id)
        if name then return combo, { type = "spell", spell = name } end
        if type(id) == "number" and id > 0 then return combo, { type = "spell", spell = id } end
        return nil, combo .. ": a spell without an ID"
    elseif binding.type == types.Macro then
        local name
        if type(id) == "number" and type(GetMacroInfo) == "function" then
            local ok, macro = pcall(GetMacroInfo, id)
            name = ok and engine.SafeString(macro)
        end
        if name and name ~= "" then return combo, { type = "macro", macro = name } end
        return nil, combo .. ": macro " .. tostring(id) .. " no longer exists"
    elseif binding.type == types.Interaction and interactions then
        if id == interactions.Target then return combo, { type = "target" } end
        if id == interactions.OpenContextMenu then return combo, { type = "togglemenu" } end
        return nil, combo .. ": an unknown interaction"
    elseif types.PetAction and binding.type == types.PetAction then
        return nil, combo .. ": pet actions have no AuroClick equivalent"
    end
    return nil, combo .. ": an unsupported binding type"
end

local function profile()
    local bindings = api()
    if not bindings then return nil end
    local ok, info = pcall(bindings.GetProfileInfo)
    if ok and type(info) == "table" and engine.CanAccessTable(info) then return info end
end

-- What an import would do: { combo, action, existing } or { reason }. nil without the API.
function click:NativePlan()
    local info = profile()
    if not info then return nil end
    local plan, bindings = {}, self.db and self:Set("general") or {}
    for _, binding in ipairs(info) do
        local combo, action = self:ConvertNativeBinding(binding)
        if combo then
            -- Plain left Target and right Unit menu are AuroClick's defaults already.
            local default = (combo == "left" and action.type == "target")
                or (combo == "right" and action.type == "togglemenu")
            if not default then plan[#plan + 1] = { combo = combo, action = action, existing = bindings[combo] } end
        else
            plan[#plan + 1] = { reason = action }
        end
    end
    return plan
end

-- True when Blizzard Click Casting has anything but its defaults.
function click:NativeConflicts()
    local info = profile()
    if not info then return false end
    local types = _G.Enum and _G.Enum.ClickBindingType
    local interactions = _G.Enum and _G.Enum.ClickBindingInteraction
    if not types then return false end
    for _, binding in ipairs(info) do
        if type(binding) == "table" then
            if binding.type == types.Spell or binding.type == types.Macro
                or (types.PetAction and binding.type == types.PetAction) then
                return true
            elseif binding.type == types.Interaction and interactions then
                local default = binding.modifiers == 0
                    and ((binding.button == "LeftButton" and binding.actionID == interactions.Target)
                        or (binding.button == "RightButton" and binding.actionID == interactions.OpenContextMenu))
                if not default then return true end
            end
        end
    end
    local bindings = api()
    if types.Interaction and type(bindings.GetBindingType) == "function"
        and type(bindings.GetEffectiveInteractionButton) == "function" then
        for _, button in ipairs({ "LeftButton", "RightButton" }) do
            local okType, kind = pcall(bindings.GetBindingType, button, 0)
            local okButton, effective = pcall(bindings.GetEffectiveInteractionButton, button, 0)
            if okType and okButton and (kind ~= types.Interaction or effective ~= button) then return true end
        end
    end
    return false
end

-- Pauses or resumes AuroClick. Says so once when the pause starts.
function click:CheckNative()
    local ok, conflict = pcall(self.NativeConflicts, self)
    conflict = ok and conflict == true
    local was = self.nativeConflict
    self.nativeConflict = conflict
    if conflict and not was then
        print("AuroClick: paused. Blizzard Click Casting has custom bindings, and they act on every unit frame. "
            .. "Use Import on AuroClick's page or in its editor, or /auro click import clear to move them into "
            .. "AuroClick. Blizzard's settings have not been changed.")
        engine.Log:Warn(addonName, "native", "Paused for Blizzard Click Casting.")
    elseif was and not conflict then
        print("AuroClick: Blizzard Click Casting is back to its defaults; AuroClick handles clicks again.")
    end
    if was ~= conflict then
        self:Apply()
        self:Changed()
    end
    return conflict
end

-- Copies Blizzard's bindings into All units. An AuroClick binding on the same
-- click is kept unless replace. With clear, Blizzard's profile is reset after
-- (out of combat), only when nothing was left behind.
function click:ImportNative(clear, replace)
    if not self.db then return false, "AuroClick is not ready yet." end
    local plan = self:NativePlan()
    if not plan then return false, "Blizzard Click Casting is not available on this client." end
    local bindings = self:Set("general")
    local added, kept, skipped = {}, {}, {}
    for _, entry in ipairs(plan) do
        if not entry.combo then
            skipped[#skipped + 1] = entry.reason
        elseif entry.existing and not replace then
            kept[#kept + 1] = self:ComboLabel(entry.combo)
        else
            local action = {}
            for key, value in pairs(entry.action) do action[key] = value end
            bindings[entry.combo] = action
            added[#added + 1] = self:ComboLabel(entry.combo) .. " to " .. self:ActionLabel(entry.action)
        end
    end
    local parts = {}
    parts[#parts + 1] = #added > 0 and ("Imported " .. #added .. " Blizzard binding(s) into All units: "
        .. table.concat(added, "; ") .. ".") or "No Blizzard bindings needed importing."
    if #kept > 0 then parts[#parts + 1] = "Kept your AuroClick action on " .. table.concat(kept, ", ") .. "." end
    if #skipped > 0 then parts[#parts + 1] = "Not imported: " .. table.concat(skipped, "; ") .. "." end
    if clear then
        if #skipped > 0 or #kept > 0 then
            -- A reset now would lose a Blizzard action AuroClick does not hold.
            parts[#parts + 1] = "Blizzard's bindings were left in place because some were not imported"
                .. (#kept > 0 and "; /auro click import clear replace lets Blizzard's actions win" or "")
                .. ". Review them in Blizzard's Click Casting."
        else
            engine:WhenSafe(addonName .. ":native-reset", function()
                local bindings = api()
                if bindings and type(bindings.ResetCurrentProfile) == "function" then
                    pcall(bindings.ResetCurrentProfile)
                end
                click:CheckNative()
            end)
            parts[#parts + 1] = "Blizzard Click Casting is reset to left Target and right Unit menu"
                .. (InCombatLockdown() and " after combat" or "") .. "; AuroClick handles clicks."
        end
    elseif self.nativeConflict then
        parts[#parts + 1] = "AuroClick stays paused until Blizzard Click Casting is cleared (Import and clear)."
    end
    if #added > 0 then self:Apply() end
    self:Changed()
    return true, table.concat(parts, " ")
end

-- One line for the page and the editor.
function click:NativeStatus()
    if not self:NativeAvailable() then return nil end
    if self.nativeConflict then
        local plan = self:NativePlan()
        return "Paused: Blizzard Click Casting has " .. (plan and #plan or 0) .. " custom binding(s), which act on "
            .. "every unit frame. Import copies them into All units; Import and clear also resets Blizzard's."
    end
    return "Blizzard Click Casting is at its defaults, so AuroClick handles clicks."
end
