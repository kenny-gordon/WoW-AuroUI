-- AuroPanel's two menu readouts (PNL-03), on one flat menu:
--   Addons: Blizzard's addon compartment entries and LibDataBroker launchers,
--     each addon once (a launcher of an addon already in the compartment adds
--     nothing). AuroMaps asks for it with minimapAddons = "panel".
--   Menu: Blizzard's micro buttons (character, spellbook and so on), clicked
--     for the player by a secure button, out of combat (Opener.lua).
-- The menu closes on a click elsewhere or Escape.
local _, panel = ...
local engine = AuroEngine
local UI, Skin, Media, Pixel = engine.UI, engine.Skin, engine.Media, engine.Pixel
local SafeString, IsSecret = engine.SafeString, engine.IsSecret

local ROW, ICON, PAD, MIN_WIDTH = 20, 14, 6, 160
local OWNER = "AuroPanel"

local function compartment()
    local frame = rawget(_G, "AddonCompartmentFrame")
    if type(frame) == "table" and type(rawget(frame, "registeredAddons")) == "table" then return frame end
end

-- Text without color, texture and atlas codes.
local function plain(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", ""))
end
panel.StripCodes = plain

-- Another addon's function: its errors go to the error handler, not ours.
local function call(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, failure = pcall(fn, ...)
    if not ok and type(geterrorhandler) == "function" then geterrorhandler()(failure) end
    return ok
end
panel.CallOther = call

-- The Addons list ------------------------------------------------------------------------------

function panel.AddonEntries()
    local list, seen = {}, {}
    local function add(entry)
        local key = entry.name:lower()
        if entry.name == "" or seen[key] then return end
        seen[key] = true
        list[#list + 1] = entry
    end
    local frame = compartment()
    if frame then
        for _, data in ipairs(frame.registeredAddons) do
            local text = type(data) == "table" and SafeString(data.text) or nil
            if text then
                add({ text = text, name = plain(text), data = data,
                      icon = not IsSecret(data.icon) and data.icon or nil,
                      atlas = not IsSecret(data.iconAtlas) and data.iconAtlas or nil })
            end
        end
    end
    for _, feed in pairs(panel.feeds or {}) do
        local obj = feed.obj
        if not IsSecret(obj.type) and obj.type == "launcher" then
            add({ text = feed.label, name = plain(feed.label), obj = obj,
                  icon = not IsSecret(obj.icon) and obj.icon or nil })
        end
    end
    table.sort(list, function(a, b)
        local left, right = a.name:lower(), b.name:lower()
        return left < right or (left == right and a.text < b.text)
    end)
    return list
end

-- Blizzard's menu passes (data, menuInputData, menu); the older dropdown passed
-- the mouse button fifth. Both shapes are covered.
function panel.LaunchAddon(entry, owner, button)
    button = button or "LeftButton"
    if entry.data then return call(entry.data.func, owner, { buttonName = button }, owner, nil, button) end
    if entry.obj then return call(entry.obj.OnClick, owner, button) end
    return false
end

-- The Menu list ---------------------------------------------------------------------------------

-- Forever's micro menu, in its order.
local MICRO = {
    { "CharacterMicroButton", "Character" }, { "ProfessionMicroButton", "Professions" },
    { "SpellbookMicroButton", "Spellbook" }, { "TalentMicroButton", "Talents" },
    { "LegacyMicroButton", "Legacy" }, { "QuestLogMicroButton", "Quest Log" },
    { "HousingMicroButton", "Housing" }, { "GuildMicroButton", "Guild" },
    { "LFDMicroButton", "Group Finder" }, { "CollectionsMicroButton", "Collections" },
    { "EJMicroButton", "Adventure Guide" }, { "HelpMicroButton", "Help" },
    { "StoreMicroButton", "Shop" }, { "MainMenuMicroButton", "Game Menu" },
}

-- Blizzard makes every button, then gives the micro menu only those the realm
-- has turned on: one without a parent, or hidden, is not in the menu.
local function inMicroMenu(button)
    if type(button) ~= "table" or (button.IsForbidden and button:IsForbidden()) then return false end
    return button:GetParent() ~= nil and button:IsShown() == true
end

function panel.IsMicroButton(frame)
    if type(frame) ~= "table" then return false end
    for _, info in ipairs(MICRO) do
        if rawget(_G, info[1]) == frame then return true end
    end
    return false
end

local function microIcon(button)
    for _, key in ipairs({ "Icon", "icon", "iconTexture" }) do
        local region = rawget(button, key)
        if type(region) == "table" and type(region.GetTexture) == "function" then
            local ok, texture = pcall(region.GetTexture, region)
            if ok and not IsSecret(texture) then return texture end
        end
    end
end

function panel.MicroEntries()
    local list = {}
    for _, info in ipairs(MICRO) do
        local button = rawget(_G, info[1])
        if inMicroMenu(button) then
            list[#list + 1] = { text = info[2], name = info[2], micro = button, icon = microIcon(button),
                              alert = panel.AlertFor(button) }
        end
    end
    return list
end

-- The menu --------------------------------------------------------------------------------------

local menu

local rowLeave

local function rowEnter(row)
    Skin:Texture(row.highlight, "hover")
    row.highlight:Show()
    local entry = row.entry
    if not entry then return end
    if entry.micro then
        engine.Opener:Arm(row, { LeftButton = entry.micro }, function() rowLeave(row) end, function() menu:Hide() end)
    elseif entry.data then
        call(entry.data.funcOnEnter, row)
    elseif entry.obj then
        local obj = entry.obj
        if type(obj.OnTooltipShow) == "function" then
            GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
            GameTooltip:ClearLines()
            if call(obj.OnTooltipShow, GameTooltip) then GameTooltip:Show() end
        elseif type(obj.OnEnter) == "function" then
            row.entered = true
            call(obj.OnEnter, row)
        end
    end
end

function rowLeave(row)
    if engine.Opener:Covers(row) then return end
    row.highlight:Hide()
    local entry = row.entry
    if entry and entry.data then call(entry.data.funcOnLeave, row) end
    if row.entered then
        row.entered = nil
        call(entry and entry.obj and entry.obj.OnLeave, row)
    end
    if GameTooltip:GetOwner() == row then GameTooltip:Hide() end
end

local function row(index)
    local existing = menu.rows[index]
    if existing then return existing end
    local button = CreateFrame("Button", nil, menu)
    button:SetHeight(ROW)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button.highlight = button:CreateTexture(nil, "BACKGROUND")
    button.highlight:SetAllPoints(button)
    button.highlight:Hide()
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(ICON, ICON)
    button.icon:SetPoint("LEFT", button, "LEFT", PAD, 0)
    button.text = UI.Text(button, "", "label")
    button.text:SetPoint("LEFT", button.icon, "RIGHT", PAD, 0)
    button.text:SetPoint("RIGHT", button, "RIGHT", -PAD, 0)
    button.text:SetWordWrap(false)
    button:SetScript("OnEnter", rowEnter)
    button:SetScript("OnLeave", rowLeave)
    button:SetScript("OnClick", function(self, mouse)
        local entry = self.entry
        if not entry then return end
        rowLeave(self)
        menu:Hide()
        if entry.micro then engine.Opener.Refuse(panel.Say) else panel.LaunchAddon(entry, self, mouse) end
    end)
    menu.rows[index] = button
    return button
end

local function ensureMenu()
    if menu then return menu end
    menu = CreateFrame("Frame", "AuroPanelMenu", UIParent)
    engine.Appearance:SetOwner(menu, OWNER)
    menu:SetFrameStrata("DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    Skin:Flat(menu, "window", "border")
    Skin:Shadow(menu)
    menu.rows = {}
    menu:Hide()
    -- A click anywhere else closes the menu, like Blizzard's.
    menu:SetScript("OnShow", function(self) pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN") end)
    menu:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        if self.kind == "micro" then engine.Opener:Disarm(true) end
        self.owner, self.kind = nil, nil
    end)
    menu:SetScript("OnEvent", function(self)
        local function over(frame) return frame and frame.IsMouseOver and frame:IsMouseOver() end
        if not over(self) and not over(self.owner) then self:Hide() end
    end)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "AuroPanelMenu") end
    panel.menu = menu
    return menu
end

local EMPTY = { addons = "No addons offer a menu entry.", micro = "Blizzard's menu buttons are not available." }

local function layout()
    local entries = menu.kind == "micro" and panel.MicroEntries() or panel.AddonEntries()
    local px = Pixel:Px(1, menu)
    local width, count = MIN_WIDTH, math.max(#entries, 1)
    for i = 1, count do
        local button, entry = row(i), entries[i]
        button.entry = entry
        button.text:SetText(entry and entry.text or EMPTY[menu.kind])
        Skin:Text(button.text, entry and (entry.alert and "warning" or "text") or "muted")
        button.icon:SetTexture(nil)
        if entry and type(entry.atlas) == "string" and entry.atlas ~= "" and button.icon.SetAtlas then
            pcall(button.icon.SetAtlas, button.icon, entry.atlas)
        elseif entry and entry.icon then
            button.icon:SetTexture(entry.icon)
            Media:CropIcon(button.icon)
        end
        button.icon:SetShown(entry ~= nil)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", menu, "TOPLEFT", px, -(px + (i - 1) * ROW))
        button:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -px, -(px + (i - 1) * ROW))
        button:Show()
        width = math.max(width, button.text:GetStringWidth() + ICON + 3 * PAD + 2 * px)
    end
    for i = count + 1, #menu.rows do
        menu.rows[i].entry = nil
        menu.rows[i]:Hide()
    end
    menu:SetSize(Pixel:Snap(width, menu), count * ROW + 2 * px)
end

-- Opens kind ("addons" or "micro") under widget, or closes it if open.
function panel:ToggleMenu(kind, widget)
    ensureMenu()
    if menu:IsShown() then
        local same = menu.kind == kind
        menu:Hide()
        if same then return end
    end
    if GameTooltip:GetOwner() == widget then GameTooltip:Hide() end
    menu.owner, menu.kind = widget, kind
    layout()
    menu:ClearAllPoints()
    local top = self:Edge() == "TOP"
    local px = Pixel:Px(1, menu)
    menu:SetPoint(top and "TOP" or "BOTTOM", widget, top and "BOTTOM" or "TOP", 0, top and -px or px)
    menu:Show()
end

function panel:HideMenu()
    if menu then menu:Hide() end
end

function panel:RefreshAddons()
    self:Refresh("addons")
    if menu and menu:IsShown() and menu.kind == "addons" then layout() end
end

function panel:RefreshMicroMenu()
    self:Refresh("menu")
    if menu and menu:IsShown() and menu.kind == "micro" then layout() end
end

-- Readouts --------------------------------------------------------------------------------------

local function addonsTooltip(add)
    local entries = panel.AddonEntries()
    if #entries == 0 then add(EMPTY.addons, nil, panel.GREY) end
    for _, entry in ipairs(entries) do add(entry.text) end
end

table.insert(panel.readouts, {
    id = "addons", label = "Addons", get = function() return tostring(#panel.AddonEntries()) end,
    tooltip = addonsTooltip,
    desc = "The addon menu (Blizzard's AddOns button) and addon launchers, in one list.",
    hint = "Click: addon menu",
    supported = function() return compartment() ~= nil or panel.broker ~= nil end,
    -- AuroMaps' "Addon menu button: In the Info Panel" turns this readout on.
    requested = function() return engine.Layout:GetShared("minimapAddons") == "panel" end,
    click = function(widget) panel:ToggleMenu("addons", widget) end,
    rightClick = function(widget) panel:ToggleMenu("addons", widget) end,
})

-- "Open", or the window Blizzard has a reminder about (Alerts.lua).
local function menuValue()
    for _, entry in ipairs(panel.MicroEntries()) do
        if entry.alert then return entry.text, panel.YELLOW end
    end
    return "Open"
end

local function menuTooltip(add)
    local alerts = panel.Alerts()
    if #alerts == 0 then add("Nothing needs your attention.", nil, panel.GREY) end
    for _, alert in ipairs(alerts) do add(alert.text, nil, panel.YELLOW) end
end

table.insert(panel.readouts, {
    id = "menu", label = "Menu", get = menuValue, tooltip = menuTooltip,
    -- "Micro menu and bags in the panel" (Aurochs) turns this readout on.
    requested = function() return panel:MenusInPanel() end,
    requestedReason = function() return "Shown because Micro menu and bags in the panel is on." end,
    desc = "Shortcuts to Blizzard's character, spellbook, talents and other windows.",
    hint = "Click: menu",
    supported = function() return #panel.MicroEntries() > 0 end,
    click = function(widget) panel:ToggleMenu("micro", widget) end,
    rightClick = function(widget) panel:ToggleMenu("micro", widget) end,
})

-- Compartment entries can arrive at any time.
local hooked
function panel:HookCompartment()
    local frame = compartment()
    if hooked or not frame then return end
    hooked = true
    for _, method in ipairs({ "UpdateDisplay", "RegisterAddon" }) do
        if type(frame[method]) == "function" then
            hooksecurefunc(frame, method, function() if panel.active then panel:RefreshAddons() end end)
        end
    end
end
