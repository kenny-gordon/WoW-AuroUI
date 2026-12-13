-- ClickCastHeader: the secure registration hook Clique established, used by
-- oUF (and ElvUI), Grid2, Shadowed Unit Frames and other group-header addons.
-- Their header children call it from restricted code, so a frame made in
-- combat gets its In combat bindings at once, keys included. Out of combat
-- AuroClick binds frames itself and these wrappers stand aside. Ported from
-- EverClick's Header.lua. Another addon's header (Clique) is left alone.
local addonName, click = ...
local engine = AuroEngine
local H = { attributes = {}, touched = setmetatable({}, { __mode = "k" }) }
click.Header = H

local REGISTER = [[
    local button = self:GetAttribute("clickcast_button")
    self:SetAttribute("clickcast_button", nil)
    if not button then return end
    local setup = self:GetAttribute("ac-setup")
    if PlayerInCombat() and setup and setup ~= "" then
        self:RunFor(button, setup)
        if self:GetAttribute("ac-hover") then
            if not acwrapped then acwrapped = newtable() end
            if not acwrapped[button] then
                acwrapped[button] = true
                self:WrapScript(button, "OnEnter", self:GetAttribute("ac-wrap-enter"))
                self:WrapScript(button, "OnLeave", self:GetAttribute("ac-wrap-leave"))
                self:WrapScript(button, "OnHide", self:GetAttribute("ac-wrap-leave"))
            end
        end
    end
    self:SetAttribute("export_register", button)
    self:SetAttribute("export_register", nil)
]]
local UNREGISTER = [[
    local button = self:GetAttribute("clickcast_button")
    self:SetAttribute("clickcast_button", nil)
    if not button then return end
    self:SetAttribute("export_unregister", button)
    self:SetAttribute("export_unregister", nil)
]]
-- Only while the frame still carries a combat registration.
local WRAP_ENTER = [[
    if self:GetAttribute("ac-header-saved") then
        local body = control:GetAttribute("ac-enter")
        if body and body ~= "" then control:RunFor(self, body) end
    end
]]
local WRAP_LEAVE = [[self:ClearBindings()]]
H.REGISTER = REGISTER

local function literal(value)
    if type(value) == "string" then return string.format("%q", value) end
    if type(value) == "number" or type(value) == "boolean" then return tostring(value) end
    return "nil"
end

function H:Owned()
    return self.frame ~= nil and ClickCastHeader == self.frame
end

function H:Create()
    if ClickCastHeader ~= nil or self.frame then return end
    local frame = CreateFrame("Frame", "ClickCastHeader", UIParent, "SecureHandlerBaseTemplate")
    self.frame = frame
    frame:SetAttribute("clickcast_register", REGISTER)
    frame:SetAttribute("clickcast_unregister", UNREGISTER)
    frame:SetAttribute("ac-setup", "")
    frame:SetAttribute("ac-enter", "")
    frame:SetAttribute("ac-wrap-enter", WRAP_ENTER)
    frame:SetAttribute("ac-wrap-leave", WRAP_LEAVE)
    frame:SetScript("OnAttributeChanged", function(_, name, value)
        if value == nil then return end
        if name == "export_register" then
            H.touched[value] = true
            click:AddFrame(value, "header")
        elseif name == "export_unregister" then
            click:RemoveFrame(value, "header")
        end
    end)
end

-- What a combat registration wrote, back before AuroClick's own pass.
function H:Undo(frame)
    if not frame:GetAttribute("ac-header-saved") then return end
    for attribute in pairs(self.attributes) do
        local key = "ac-orig:" .. attribute
        frame:SetAttribute(attribute, frame:GetAttribute(key))
        frame:SetAttribute(key, nil)
    end
    frame:SetAttribute("ac-header-saved", nil)
    if type(ClearOverrideBindings) == "function" then ClearOverrideBindings(frame) end
end

function H:UndoAll()
    for frame in pairs(self.touched) do
        if click.Usable(frame) then self:Undo(frame) end
        if not click.frames[frame] then self.touched[frame] = nil end
    end
end

-- Rebuilds the restricted snippets from the current In combat bindings. Out of combat.
function H:Refresh(active)
    if not self:Owned() then return end
    local map, keys = {}, {}
    if active then
        local capture = { collect = {} }
        click:ApplyEntries(nil, capture, false, "combat")
        keys = click:HoverSupported() and click:HoverKeys("combat") or {}
        if #keys > 0 then click:ApplyEntries(nil, capture, true, "combat") end
        map = capture.collect
    end
    local names, lines = {}, {}
    for attribute in pairs(map) do names[#names + 1] = attribute end
    table.sort(names)
    self.attributes = {}
    if #names > 0 then
        local excluded = {}
        for name, off in pairs(click.db and click.db.excluded or {}) do
            if off == true and type(name) == "string" then excluded[#excluded + 1] = "name == " .. literal(name) end
        end
        table.sort(excluded)
        lines[1] = "local name = self:GetName()"
        if #excluded > 0 then lines[2] = "if " .. table.concat(excluded, " or ") .. " then return end" end
        lines[#lines + 1] = "local save = not self:GetAttribute(\"ac-header-saved\")"
        lines[#lines + 1] = "if save then self:SetAttribute(\"ac-header-saved\", true) end"
        for _, attribute in ipairs(names) do
            local key = literal(attribute)
            self.attributes[attribute] = true
            lines[#lines + 1] = "if save then self:SetAttribute(" .. literal("ac-orig:" .. attribute)
                .. ", self:GetAttribute(" .. key .. ")) end"
            lines[#lines + 1] = "self:SetAttribute(" .. key .. ", " .. literal(map[attribute].value) .. ")"
        end
    end
    local enter = {}
    if #keys > 0 and #names > 0 then
        enter[1] = "local name = self:GetName()"
        enter[2] = "if not name then return end"
        enter[3] = "self:ClearBindings()"
        for _, binding in ipairs(keys) do
            enter[#enter + 1] = "self:SetBindingClick(true, " .. literal(binding.key) .. ", name, "
                .. literal(binding.click) .. ")"
        end
    end
    self.frame:SetAttribute("ac-setup", table.concat(lines, "\n"))
    self.frame:SetAttribute("ac-enter", table.concat(enter, "\n"))
    self.frame:SetAttribute("ac-hover", #enter > 0 or nil)
end

-- Secure frames cannot be made in combat (a reload mid-fight): the header
-- waits, and addons use ClickCastFrames meanwhile.
if InCombatLockdown() then
    engine:WhenSafe(addonName .. ":header", function()
        H:Create()
        if click.db then click:Apply() end
    end)
else
    H:Create()
end
