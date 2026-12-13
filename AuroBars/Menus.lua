-- AuroBars' menus (M7 step 3): Blizzard's micro menu and bag bar, moved into
-- AuroBars' holders so the layout editor places them and they stop covering
-- bar 1. They stay Blizzard's: the buttons, their art and their clicks.
-- Blizzard takes the micro menu onto the vehicle bar during vehicles; it is
-- left there and comes back after. Also: free bag slots on the backpack
-- (Blizzard's option) and Blizzard's Quick Keybind mode.
--
-- Every change to these frames waits for combat to end.
local addonName, bars = ...
local engine = AuroEngine
local SafeNumber, IsSecret = engine.SafeNumber, engine.IsSecret
local unpack = unpack or table.unpack

local PAD = 2
local natives = setmetatable({}, { __mode = "k" })
local watched = setmetatable({}, { __mode = "k" })

-- The frame Edit Mode positions for each part: the container when the client has one.
local SOURCES = {
    micro = { "MicroMenuContainer", "MicroMenu" },
    bags = { "BagsBar" },
}

local function usable(frame)
    return type(frame) == "table" and type(frame.GetParent) == "function"
        and not (frame.IsForbidden and frame:IsForbidden())
end

local function source(key)
    for _, name in ipairs(SOURCES[key]) do
        if usable(_G[name]) then return _G[name] end
    end
end
bars.MenuSource = function(_, key) return source(key) end

local menus = {} -- key -> { holder, frame, adopted }
bars.menus = menus

local function holderFor(key)
    local menu = menus[key]
    if menu then return menu end
    local frame = CreateFrame("Frame", key == "micro" and "AuroBarsMicroMenu" or "AuroBarsBagBar", UIParent)
    frame:SetSize(1, 1)
    frame:SetClampedToScreen(true)
    frame:Hide()
    engine.Appearance:SetOwner(frame, addonName)
    menu = { key = key, holder = frame }
    menus[key] = menu
    return menu
end

local function configFor(key) return bars.db[key] end

-- Blizzard moving it (vehicles, its own layout passes): AuroBars puts it back
-- after combat, unless the vehicle bar has it.
local function onVehicleBar(frame)
    local parent = frame:GetParent()
    local override = OverrideActionBar
    return parent ~= nil and override ~= nil and (parent == override or parent:GetParent() == override)
end

local function watch(menu, frame)
    if watched[frame] then return end
    watched[frame] = true
    local function moved(_, _, relative)
        if bars.laying or not menu.adopted then return end
        if frame:GetParent() == menu.holder and relative == menu.holder then return end
        if not onVehicleBar(frame) then bars:Queue() end
    end
    hooksecurefunc(frame, "SetPoint", moved)
    hooksecurefunc(frame, "SetParent", function() moved() end)
end

local function remember(frame)
    if natives[frame] then return natives[frame] end
    local saved = { parent = frame:GetParent(), scale = frame:GetScale(), points = {} }
    for i = 1, frame:GetNumPoints() do saved.points[i] = { frame:GetPoint(i) } end
    natives[frame] = saved
    return saved
end

local function size(frame)
    local width, height = SafeNumber(frame:GetWidth(), 0), SafeNumber(frame:GetHeight(), 0)
    return width, height
end

local function adopt(menu)
    local frame = source(menu.key)
    if not frame then return false end
    menu.frame = frame
    remember(frame)
    watch(menu, frame)
    if onVehicleBar(frame) then return true end
    local cfg = configFor(menu.key)
    bars.laying = true
    if frame:GetParent() ~= menu.holder then frame:SetParent(menu.holder) end
    frame:SetScale(cfg.scale)
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", menu.holder, "BOTTOMLEFT", PAD / cfg.scale, PAD / cfg.scale)
    bars.laying = false
    menu.adopted = true
    return true
end

local function release(menu)
    if not menu.adopted then return end
    menu.adopted = false
    menu.holder:Hide()
    local frame, saved = menu.frame, menu.frame and natives[menu.frame]
    if not saved or onVehicleBar(frame) then return end
    bars.laying = true
    frame:SetParent(saved.parent)
    frame:SetScale(saved.scale or 1)
    frame:ClearAllPoints()
    for _, point in ipairs(saved.points) do frame:SetPoint(unpack(point)) end
    bars.laying = false
end

-- The holder's size: Blizzard's frame at the chosen scale, with a margin.
local function footprint(key)
    local frame = source(key)
    if not frame then return 0, 0 end
    local width, height = size(frame)
    local scale = configFor(key).scale
    return width * scale + 2 * PAD, height * scale + 2 * PAD
end

local function paint(menu)
    local cfg = configFor(menu.key)
    if cfg.backdrop then
        engine.Skin:Flat(menu.holder, "surface", "border")
        engine.Skin:SetSurfaceShown(menu.holder, true)
    else
        engine.Skin:SetSurfaceShown(menu.holder, false)
    end
end

for _, key in ipairs({ "micro", "bags" }) do
    local menu = holderFor(key)
    bars:RegisterExtra(key, {
        label = key == "micro" and "Micro menu" or "Bag bar",
        frame = menu.holder,
        config = function() return configFor(key) end,
        size = function() return footprint(key) end,
        shown = function() return configFor(key).enabled and source(key) ~= nil end,
        -- Blizzard's corner: the micro menu at the bottom right, the bag bar above it.
        default = function()
            if key == "micro" then return "BOTTOMRIGHT", -4, 4 end
            local _, microHeight = footprint("micro")
            local microShown = configFor("micro").enabled and not configFor("micro").moved and microHeight > 0
            return "BOTTOMRIGHT", -4, 4 + (microShown and microHeight + 2 or 0)
        end,
        apply = function(own)
            if own and adopt(menu) then
                local width, height = footprint(key)
                menu.holder:SetSize(math.max(width, 1), math.max(height, 1))
                paint(menu)
                -- Showing the micro menu runs Blizzard's layout, which reads the
                -- holder's screen position: give it one before ApplyNow places it.
                if menu.holder:GetNumPoints() == 0 then
                    engine.Layout:Place(menu.holder, configFor(key).position)
                end
                menu.holder:Show()
            else
                release(menu)
            end
        end,
    })
end

-- Free bag slots on the backpack: Blizzard's own option, as a shortcut.
bars.FREE_SLOTS_CVAR = "displayFreeBagSlots"
function bars:ReadFreeSlots()
    local get = C_CVar and C_CVar.GetCVar or GetCVar
    if type(get) ~= "function" then return nil end
    local ok, value = pcall(get, self.FREE_SLOTS_CVAR)
    if ok and not IsSecret(value) and value ~= nil then return value == "1" or value == true end
end

function bars:SetFreeSlots(on)
    local set = C_CVar and C_CVar.SetCVar or SetCVar
    if type(set) ~= "function" or self:ReadFreeSlots() == nil then return end
    pcall(set, self.FREE_SLOTS_CVAR, on and "1" or "0")
    -- The backpack redraws its count on the next bag update; ask now.
    local backpack = MainMenuBarBackpackButton
    if type(backpack) == "table" and type(backpack.UpdateFreeSlots) == "function" then
        pcall(backpack.UpdateFreeSlots, backpack)
    elseif type(MainMenuBarBackpackButton_UpdateFreeSlots) == "function" then
        pcall(MainMenuBarBackpackButton_UpdateFreeSlots)
    end
end

-- Blizzard's Quick Keybind mode: hover a button and press a key.
function bars:OpenKeybind()
    if InCombatLockdown() then return false, "Quick Keybind opens after combat." end
    local frame = QuickKeybindFrame
    if not usable(frame) then
        if C_AddOns and type(C_AddOns.LoadAddOn) == "function" then pcall(C_AddOns.LoadAddOn, "Blizzard_QuickKeybind") end
        frame = QuickKeybindFrame
    end
    if not usable(frame) then return false, "This client has no Quick Keybind mode." end
    if SettingsPanel and SettingsPanel.IsShown and SettingsPanel:IsShown() and SettingsPanel.Close then
        pcall(SettingsPanel.Close, SettingsPanel, true)
    end
    -- The settings window steps aside (a restore bar brings it back).
    if engine.MinimiseOptions then engine:MinimiseOptions() end
    local ok = type(ShowUIPanel) == "function" and pcall(ShowUIPanel, frame)
    if not ok or not frame:IsShown() then frame:Show() end
    return true
end
