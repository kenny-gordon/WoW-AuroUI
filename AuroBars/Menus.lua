-- AuroBars' menus (M7 step 3): Blizzard's micro menu and bag bar, moved into
-- AuroBars' holders so the layout editor places them and they stop covering
-- bar 1. The shaman totem bar (BAR-15) is placed the same way while it has
-- totems to show; it keeps Blizzard's look. The buttons and their clicks stay
-- Blizzard's. In Classic and Modern,
-- with the flat skin, they wear AuroUI's flat look: Blizzard's frame art and
-- button backgrounds fade out and each button gets a flat surface and border.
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
    -- The shaman totem bar (BAR-15): Blizzard's, shown only with totems to place.
    totem = { "MultiCastActionBarFrame" },
}
local NAMES = { micro = "AuroBarsMicroMenu", bags = "AuroBarsBagBar", totem = "AuroBarsTotemBar" }
local LABELS = { micro = "Micro menu", bags = "Bag bar", totem = "Totem bar" }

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
    local frame = CreateFrame("Frame", NAMES[key], UIParent)
    frame:SetSize(1, 1)
    frame:SetClampedToScreen(true)
    frame:Hide()
    engine.Appearance:SetOwner(frame, addonName)
    menu = { key = key, holder = frame }
    menus[key] = menu
    return menu
end

local function configFor(key) return bars.db[key] end

-- Classic and Modern use Blizzard's scale, so the row and its end caps match
-- Blizzard's; the saved scale stays for Aurochs.
local function scaleFor(key)
    if engine.Layout:IsBlizzard() then return 1 end
    return configFor(key).scale
end
bars.MenuScale = function(_, key) return scaleFor(key) end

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
    local scale = scaleFor(menu.key)
    bars.laying = true
    if frame:GetParent() ~= menu.holder then frame:SetParent(menu.holder) end
    frame:SetScale(scale)
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", menu.holder, "BOTTOMLEFT", PAD / scale, PAD / scale)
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
    local scale = scaleFor(key)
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

-- The flat look (Classic and Modern) -----------------------------------------------------------
-- Blizzard re-sets its atlases as it updates; alpha survives SetAtlas, so the
-- art fades rather than hides, and the hooks below lay the flat states again.
local MICRO_PARTS = { "Background", "PushedBackground", "Shadow", "PushedShadow" }
local BAG_BUTTONS = {
    "MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot",
    "CharacterBag3Slot", "CharacterReagentBag0Slot", "KeyRingButton",
}
local flatBags = setmetatable({}, { __mode = "k" })
local hookedBags = setmetatable({}, { __mode = "k" })

local function wantsFlat()
    return engine.Layout:IsBlizzard() and bars:SkinMode() == "flat"
end
bars.MenusFlat = function() return wantsFlat() end

local function accent()
    local colors = engine.Skin:GetColors(addonName)
    local color = colors and colors.accent
    if type(color) == "table" then return color[1], color[2], color[3] end
    return 1, 0.82, 0
end

local function isTexture(texture)
    return type(texture) == "table" and type(texture.SetAlpha) == "function"
end

-- Blizzard's alpha, kept so the art comes back as it was.
local function fade(menu, texture)
    if not isTexture(texture) then return end
    menu.faded = menu.faded or {}
    if menu.faded[texture] == nil then
        menu.faded[texture] = SafeNumber(texture.GetAlpha and texture:GetAlpha(), 1)
    end
    texture:SetAlpha(0)
end

local function unfade(menu)
    for texture, alpha in pairs(menu.faded or {}) do texture:SetAlpha(alpha) end
    menu.faded = nil
end

local function surface(button, shown)
    if shown then engine.Skin:Flat(button, "surface", "border") end
    engine.Skin:SetSurfaceShown(button, shown)
end

local function buttonsOf(frame)
    local list = {}
    if not usable(frame) or type(frame.GetChildren) ~= "function" then return list end
    for _, child in ipairs({ frame:GetChildren() }) do
        if usable(child) and type(child.GetObjectType) == "function" and child:GetObjectType() == "Button" then
            list[#list + 1] = child
        end
    end
    return list
end

local function flatMicro(menu, on)
    local bar = usable(_G.MicroMenu) and _G.MicroMenu or menu.frame
    if on then
        fade(menu, bar.BorderArt)
        fade(menu, bar.BackgroundArt)
    end
    for _, button in ipairs(buttonsOf(bar)) do
        if on then
            for _, key in ipairs(MICRO_PARTS) do fade(menu, button[key]) end
        end
        surface(button, on)
    end
    if not on then unfade(menu) end
end

-- A bag button's own states: a white wash on hover, the accent while its bag is open.
local function region(button, getter)
    return type(button[getter]) == "function" and button[getter](button) or nil
end

local function saveLook(target, saved)
    if not isTexture(target) or saved[target] then return end
    saved[target] = {
        atlas = target.GetAtlas and target:GetAtlas() or nil,
        file = target.GetTexture and target:GetTexture() or nil,
        blend = target.GetBlendMode and target:GetBlendMode() or nil,
        alpha = SafeNumber(target.GetAlpha and target:GetAlpha(), 1),
    }
end

local function paintState(texture, r, g, b, a)
    if not isTexture(texture) then return end
    texture:SetColorTexture(r, g, b, a)
    if type(texture.SetBlendMode) == "function" then texture:SetBlendMode("ADD") end
    texture:SetAlpha(1)
end

local function layBag(button)
    local info = flatBags[button]
    if not info then return end
    fade(info.menu, region(button, "GetNormalTexture"))
    fade(info.menu, region(button, "GetPushedTexture"))
    local icon = button.icon or button.Icon
    if isTexture(icon) then
        if not info.unmasked and isTexture(button.SquareMask) and type(icon.RemoveMaskTexture) == "function" then
            info.unmasked = pcall(icon.RemoveMaskTexture, icon, button.SquareMask)
        end
        engine.Media:CropIcon(icon)
    end
    paintState(info.highlight, 1, 1, 1, 0.18)
    local r, g, b = accent()
    paintState(button.SlotHighlightTexture, r, g, b, 0.35)
    surface(button, true)
end

local function flatBag(menu, button, on)
    if on then
        local info = flatBags[button]
        if not info then
            info = { menu = menu, saved = {}, highlight = region(button, "GetHighlightTexture") }
            saveLook(info.highlight, info.saved)
            saveLook(button.SlotHighlightTexture, info.saved)
            flatBags[button] = info
        end
        if not hookedBags[button] and type(button.UpdateTextures) == "function" then
            hookedBags[button] = true
            hooksecurefunc(button, "UpdateTextures", layBag)
        end
        layBag(button)
        return
    end
    local info = flatBags[button]
    if not info then return end
    flatBags[button] = nil
    surface(button, false)
    local icon = button.icon or button.Icon
    if isTexture(icon) then
        engine.Media:Untrack(icon)
        icon:SetTexCoord(0, 1, 0, 1)
        if info.unmasked and type(icon.AddMaskTexture) == "function" then pcall(icon.AddMaskTexture, icon, button.SquareMask) end
    end
    for target, saved in pairs(info.saved) do
        if saved.atlas and type(target.SetAtlas) == "function" then target:SetAtlas(saved.atlas)
        elseif saved.file then target:SetTexture(saved.file) end
        if saved.blend and type(target.SetBlendMode) == "function" then target:SetBlendMode(saved.blend) end
        target:SetAlpha(saved.alpha)
    end
end

-- Blizzard's dividers between the bags come from pools on every layout pass.
local function dividers(frame, on)
    for _, key in ipairs({ "HorizontalDividersPool", "VerticalDividersPool" }) do
        local pool = frame[key]
        if type(pool) == "table" and type(pool.EnumerateActive) == "function" then
            for divider in pool:EnumerateActive() do
                if type(divider) == "table" and type(divider.SetAlpha) == "function" then divider:SetAlpha(on and 0 or 1) end
            end
        end
    end
end

local function flatBagBar(menu, on)
    local frame = menu.frame
    if on then fade(menu, frame.BorderArt) end
    if not menu.dividersHooked and type(frame.UpdateDividers) == "function" then
        menu.dividersHooked = true
        hooksecurefunc(frame, "UpdateDividers", function() dividers(frame, menu.flat) end)
    end
    dividers(frame, on)
    for _, name in ipairs(BAG_BUTTONS) do
        local button = _G[name]
        if usable(button) then flatBag(menu, button, on) end
    end
    if not on then unfade(menu) end
end

local function flatten(menu, on)
    -- The totem bar keeps Blizzard's look in every skin.
    on = on and menu.frame ~= nil and menu.key ~= "totem"
    if not on and not menu.flat then return end
    menu.flat = on
    if menu.key == "micro" then flatMicro(menu, on) else flatBagBar(menu, on) end
end

-- Blizzard shows the totem bar only while the player has totem slots.
local function hasTotems()
    local frame = source("totem")
    if not frame then return false end
    if frame.numActiveSlots == nil then return frame:IsShown() and true or false end
    return SafeNumber(frame.numActiveSlots, 0) > 0
end

for _, key in ipairs({ "micro", "bags", "totem" }) do
    local menu = holderFor(key)
    bars:RegisterExtra(key, {
        label = LABELS[key],
        frame = menu.holder,
        config = function() return configFor(key) end,
        size = function() return footprint(key) end,
        shown = function() return configFor(key).enabled and source(key) ~= nil and (key ~= "totem" or hasTotems()) end,
        -- The Aurochs corner: the bag bar at the bottom right, the micro menu 13 above it.
        -- The totem bar joins the bottom stack instead (Bars.lua).
        default = key ~= "totem" and function()
            if key == "bags" then return "BOTTOMRIGHT", -2, 22 end
            local _, bagsHeight = footprint("bags")
            local bagsShown = configFor("bags").enabled and not configFor("bags").moved and bagsHeight > 0
            return "BOTTOMRIGHT", -2, 22 + (bagsShown and bagsHeight + 13 or 0)
        end or nil,
        apply = function(own)
            if own and adopt(menu) then
                local width, height = footprint(key)
                menu.holder:SetSize(math.max(width, 1), math.max(height, 1))
                paint(menu)
                flatten(menu, wantsFlat())
                -- Showing the micro menu runs Blizzard's layout, which reads the
                -- holder's screen position: give it one before ApplyNow places it.
                if menu.holder:GetNumPoints() == 0 then
                    engine.Layout:Place(menu.holder, configFor(key).position)
                end
                menu.holder:Show()
            else
                flatten(menu, false)
                release(menu)
            end
        end,
    })
end

-- /auro report: every menu that should show sits in its AuroBars holder.
function bars:MenuSelfTest(add)
    for _, key in ipairs({ "micro", "bags", "totem" }) do
        local menu, extra = menus[key], self.extras[key]
        if menu and extra and extra.shown() then
            local frame = menu.frame
            if not menu.adopted or not frame then
                add("warn", LABELS[key] .. " is on but AuroBars has not placed it.")
            elseif frame:GetParent() ~= menu.holder and not onVehicleBar(frame) then
                add("warn", LABELS[key] .. " was taken back by Blizzard or another addon.")
            end
        end
    end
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
