-- Keys and the wheel on a unit frame (EverClick's Hover.lua): a hidden secure
-- button inside each frame takes the actions, and secure wrappers on the
-- frame's OnEnter / OnLeave / OnHide set and clear override bindings that
-- click it while the pointer is over the frame. They outrank normal key
-- bindings only there.
--
-- The global set (Anywhere): the same idea without a frame. One secure
-- button with unit "mouseover" takes the actions, and its keys are override
-- bindings while AuroClick runs. A unit frame's own hover keys still win
-- over it while the pointer is on the frame (priority bindings).
local addonName, click = ...
local engine = AuroEngine

local hovers = setmetatable({}, { __mode = "k" }) -- frame -> { owner, button, attributes }
local serial = 0

local REFRESH = [[
    self:ClearBindings()
    if self:GetAttribute("enabled") and self:GetAttribute("hover") then
        local mode = self:GetAttribute("state-auroclick") or "ooc"
        for i = 1, self:GetAttribute(mode .. "-count") or 0 do
            self:SetBindingClick(true, self:GetAttribute(mode .. "-key" .. i),
                self:GetAttribute("proxy"), self:GetAttribute(mode .. "-click" .. i))
        end
    end
]]
local ENTER = [[control:SetAttribute("hover", true); control:RunAttribute("ac-refresh")]]
local LEAVE = [[control:SetAttribute("hover", false); control:ClearBindings()]]
click.HOVER_REFRESH, click.HOVER_ENTER, click.HOVER_LEAVE = REFRESH, ENTER, LEAVE

function click:HoverSupported()
    return type(SecureHandlerWrapScript) == "function" and type(SecureHandlerExecute) == "function"
end

-- The override keys for one combat state: { { key = "CTRL-F", click = "acf" }, ... }
function click:HoverKeys(mode)
    local keys, seen = {}, {}
    for _, set in ipairs({ "general", mode, "friendly", "hostile" }) do
        for _, entry in ipairs(self:Entries(set)) do
            local key, name = self:HoverKey(entry.combo)
            if key and not seen[key] then
                keys[#keys + 1] = { key = key, click = name }
                seen[key] = true
            end
        end
    end
    return keys
end

function click:RestoreHover(frame)
    local state = hovers[frame]
    if not state then return end
    state.owner:SetAttribute("enabled", false)
    self:RestoreConditions(state)
    SecureHandlerExecute(state.owner, [[self:ClearBindings()]])
    for attribute, saved in pairs(state.attributes) do state.button:SetAttribute(attribute, saved.value) end
    state.attributes = {}
end

local function proxy(frame)
    serial = serial + 1
    local owner = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    local button = CreateFrame("Button", "AuroClickHover" .. serial, frame, "SecureActionButtonTemplate")
    button:SetSize(1, 1)
    button:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT")
    button:EnableMouse(false)
    button:RegisterForClicks("AnyUp", "AnyDown")
    -- The frame's unit, followed live (vehicles included).
    button:SetAttribute("useparent-unit", true)
    button:SetAttribute("useparent-unitsuffix", true)
    button:SetAttribute("useparent-toggleForVehicle", true)
    button:SetAttribute("useparent-allowVehicleTarget", true)
    button:SetAttribute("checkselfcast", false)
    button:SetAttribute("checkfocuscast", false)
    button:SetAttribute("checkmouseovercast", false)
    owner:SetAttribute("proxy", button:GetName())
    owner:SetAttribute("ac-refresh", REFRESH)
    SecureHandlerWrapScript(frame, "OnEnter", owner, ENTER)
    SecureHandlerWrapScript(frame, "OnLeave", owner, LEAVE)
    SecureHandlerWrapScript(frame, "OnHide", owner, LEAVE)
    return { owner = owner, button = button, attributes = {} }
end

function click:ApplyHover(frame)
    local modes, total = {}, 0
    for _, mode in ipairs({ "combat", "ooc" }) do
        modes[mode] = self:HoverKeys(mode)
        total = total + #modes[mode]
    end
    if total == 0 then return end
    if not self:HoverSupported() then
        if not self.warnedHover then
            self.warnedHover = true
            engine.Log:Warn(addonName, "hover", "Key and wheel bindings need secure hover handlers on this client.")
        end
        return
    end
    local state = hovers[frame]
    if not state then
        state = proxy(frame)
        hovers[frame] = state
    end
    for mode, keys in pairs(modes) do
        for i, binding in ipairs(keys) do
            state.owner:SetAttribute(mode .. "-key" .. i, binding.key)
            state.owner:SetAttribute(mode .. "-click" .. i, binding.click)
        end
        state.owner:SetAttribute(mode .. "-count", #keys)
    end
    self:ApplyConfigured(state.button, state, true)
    state.owner:SetAttribute("enabled", true)
end
click.HoverState = function(_, frame) return hovers[frame] end

-- Anywhere --------------------------------------------------------------------------------------

local global
local function globalButton()
    if global then return global end
    local owner = CreateFrame("Frame", "AuroClickGlobalOwner", UIParent)
    local button = CreateFrame("Button", "AuroClickGlobal", UIParent, "SecureActionButtonTemplate")
    button:SetSize(1, 1)
    button:EnableMouse(false)
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("unit", "mouseover")
    button:SetAttribute("checkselfcast", false)
    button:SetAttribute("checkfocuscast", false)
    global = { owner = owner, button = button, written = {} }
    return global
end

-- The global set's keys as override bindings on AuroClick's own button.
function click:ApplyGlobal(running)
    local entries = running and self:Entries("global") or {}
    if #entries == 0 and not global then return end
    local state = globalButton()
    if type(ClearOverrideBindings) == "function" then ClearOverrideBindings(state.owner) end
    for attribute in pairs(state.written) do state.button:SetAttribute(attribute, nil) end
    state.written = {}
    state.keys = {}
    for _, entry in ipairs(entries) do
        local key, name = self:HoverKey(entry.combo)
        if key then
            local action = entry.action
            -- Blizzard reads "<modifiers>type-<button>" with the keys held, and
            -- falls back to "type", never to "type-<button>": a modified key
            -- needs its modifiers in the name, as on the unit frames.
            local prefix = self:ParseCombo(entry.combo)
            prefix = self.SECURE_PREFIX[prefix] or prefix
            local function set(attribute, value)
                attribute = prefix .. attribute
                state.written[attribute] = true
                state.button:SetAttribute(attribute, value)
            end
            set("type-" .. name, action.type == "none" and "" or action.type)
            if action.type == "spell" then set("spell-" .. name, action.spell)
            elseif action.type == "item" then set("item-" .. name, action.item)
            elseif action.type == "macro" then
                if action.macro then set("macro-" .. name, action.macro)
                else
                    set("macro-" .. name, "")
                    set("macrotext-" .. name, action.macrotext)
                end
            end
            if type(SetOverrideBindingClick) == "function" then
                SetOverrideBindingClick(state.owner, false, key, "AuroClickGlobal", name)
            end
            state.keys[#state.keys + 1] = key
        end
    end
end
click.GlobalState = function() return global end
