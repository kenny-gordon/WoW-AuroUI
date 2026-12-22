-- AuroBars' menus (M7 step 3): Blizzard's micro menu and bag bar, moved into
-- AuroBars' holders so the layout editor places them and they stop covering
-- bar 1. The shaman totem bar (BAR-15) is placed the same way while it has
-- totems to show; it keeps Blizzard's look. The buttons and their clicks stay
-- Blizzard's. Their look is a setting in every layout (BAR-09):
--   * micro menu: game icons (square icons in AuroUI's flat frame, in an even
--     row like the action bars; the default), Blizzard's art in a flat
--     frame, or Blizzard's as it is;
--   * bag bar: flat squares in an even row, or Blizzard's.
-- The even rows share a button size and spacing (28 and 2: eleven
-- micro buttons make Blizzard's 328 wide row). Blizzard's sizes, anchors and
-- art come back when a look is turned off. Notification glows stay.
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

bars.MICRO_LOOKS = {
    { value = "icons", label = "Game icons" },
    { value = "flat", label = "Blizzard's art, flat frame" },
    { value = "blizzard", label = "Blizzard's" },
}
bars.BAG_LOOKS = { { value = "flat", label = "Flat squares" }, { value = "blizzard", label = "Blizzard's" } }

-- The look a menu wears now; the totem bar keeps Blizzard's.
local function lookFor(key)
    if key == "totem" then return "blizzard" end
    return configFor(key).look
end
bars.MenuLook = function(_, key) return lookFor(key) end

-- Game icons and flat bags line up as squares of the shared size.
local function evenRow(key)
    local look = lookFor(key)
    return (key == "micro" and look == "icons") or (key == "bags" and look == "flat")
end

-- An even row has its own size; Classic and Modern use Blizzard's scale for
-- Blizzard's buttons, so the row and its end caps match; the saved scale
-- stays for Aurochs.
local function scaleFor(key)
    if evenRow(key) or engine.Layout:IsBlizzard() then return 1 end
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

-- The looks ------------------------------------------------------------------------------------
-- Blizzard re-sets its atlases as it updates; alpha survives SetAtlas, so the
-- art fades rather than hides, and the hooks below lay the looks again.
local MICRO_PARTS = { "Background", "PushedBackground", "Shadow", "PushedShadow" }
-- Blizzard's order; buttons not listed follow in their own order.
local MICRO_BUTTONS = {
    "CharacterMicroButton", "ProfessionMicroButton", "PlayerSpellsMicroButton", "SpellbookMicroButton",
    "TalentMicroButton", "AchievementMicroButton", "LegacyMicroButton", "QuestLogMicroButton", "HousingMicroButton",
    "SocialsMicroButton", "GuildMicroButton", "WorldMapMicroButton", "PVPMicroButton", "LFGMicroButton",
    "LFDMicroButton", "CollectionsMicroButton", "EJMicroButton", "HelpMicroButton", "StoreMicroButton",
    "MainMenuMicroButton",
}
-- Game icons: the character sheet shows your portrait, PvP your faction.
local MICRO_ICONS = {
    CharacterMicroButton = "portrait",
    ProfessionMicroButton = "Interface\\Icons\\Trade_BlackSmithing",
    PlayerSpellsMicroButton = "Interface\\Icons\\INV_Misc_Book_09",
    SpellbookMicroButton = "Interface\\Icons\\INV_Misc_Book_09",
    TalentMicroButton = "Interface\\Icons\\Ability_Marksmanship",
    AchievementMicroButton = "Interface\\Icons\\INV_Shield_06",
    LegacyMicroButton = "Interface\\Icons\\INV_Misc_Rune_01",
    HousingMicroButton = "Interface\\Icons\\INV_Misc_Key_03",
    QuestLogMicroButton = "Interface\\Icons\\INV_Misc_Note_01",
    SocialsMicroButton = "Interface\\Icons\\INV_Misc_GroupLooking",
    GuildMicroButton = "Interface\\Icons\\INV_Shirt_GuildTabard_01",
    WorldMapMicroButton = "Interface\\Icons\\INV_Misc_Map_01",
    PVPMicroButton = "faction",
    LFGMicroButton = "Interface\\Icons\\INV_Misc_Spyglass_03",
    LFDMicroButton = "Interface\\Icons\\INV_Misc_Spyglass_03",
    CollectionsMicroButton = "Interface\\Icons\\Ability_Mount_RidingHorse",
    EJMicroButton = "Interface\\Icons\\INV_Misc_Book_06",
    StoreMicroButton = "Interface\\Icons\\INV_Misc_Coin_01",
    MainMenuMicroButton = "Interface\\Icons\\INV_Misc_Gear_01",
    HelpMicroButton = "Interface\\Icons\\INV_Misc_QuestionMark",
}
bars.MICRO_ICONS = MICRO_ICONS
-- The backpack first.
local BAG_BUTTONS = {
    "MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot",
    "CharacterBag3Slot", "CharacterReagentBag0Slot", "KeyRingButton",
}
-- Regions Blizzard uses to call attention to a button (new talents, a store
-- notice, the game menu's latency bar) stay over the icon.
local KEEP = { "Flash", "Notification", "Alert", "Glow", "Shine", "Performance" }

local styled = setmetatable({}, { __mode = "k" })  -- button -> { menu, look, alphas, icon, hover, geometry }
local hooked = setmetatable({}, { __mode = "k" })
local flatBags = setmetatable({}, { __mode = "k" })
local hookedBags = setmetatable({}, { __mode = "k" })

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

local function microBar(menu)
    return usable(_G.MicroMenu) and _G.MicroMenu or menu.frame
end

-- The micro buttons in Blizzard's order, then any others it has.
local function microButtons(menu)
    local list, seen = {}, {}
    for _, name in ipairs(MICRO_BUTTONS) do
        local button = _G[name]
        if usable(button) then list[#list + 1], seen[button] = button, true end
    end
    for _, button in ipairs(buttonsOf(microBar(menu))) do
        if not seen[button] then list[#list + 1], seen[button] = button, true end
    end
    return list
end

local function bagButtons()
    local list = {}
    for _, name in ipairs(BAG_BUTTONS) do
        if usable(_G[name]) then list[#list + 1] = _G[name] end
    end
    return list
end

local function keepers(button)
    local keep = {}
    for key, value in pairs(button) do
        if type(key) == "string" and type(value) == "table" then
            for _, word in ipairs(KEEP) do
                if key:find(word, 1, true) then keep[value] = true end
            end
        end
    end
    local name = type(button.GetName) == "function" and button:GetName()
    if type(name) == "string" and type(_G[name .. "Flash"]) == "table" then keep[_G[name .. "Flash"]] = true end
    if type(_G.MainMenuBarPerformanceBar) == "table" then keep[_G.MainMenuBarPerformanceBar] = true end
    return keep
end

-- Blizzard's own textures on a game-icon button: faded, and kept faded while
-- the look is on, as Blizzard's updates set them again (texture -> true).
local muted = setmetatable({}, { __mode = "k" })
local alphaHooked = setmetatable({}, { __mode = "k" })

local function mute(state, region)
    if not isTexture(region) then return end
    if state.alphas[region] == nil then
        state.alphas[region] = SafeNumber(region.GetAlpha and region:GetAlpha(), 1)
    end
    muted[region] = true
    if not alphaHooked[region] then
        alphaHooked[region] = true
        hooksecurefunc(region, "SetAlpha", function(self, alpha)
            if muted[self] and alpha ~= 0 then self:SetAlpha(0) end
        end)
    end
    region:SetAlpha(0)
end

local function region(button, getter)
    return type(button[getter]) == "function" and button[getter](button) or nil
end

-- Game icons ---------------------------------------------------------------------------------------

local function setMicroIcon(button, state)
    local icon, kind = state.icon, MICRO_ICONS[button:GetName() or ""] or "Interface\\Icons\\INV_Misc_QuestionMark"
    if kind == "portrait" and type(SetPortraitTexture) == "function" then
        pcall(SetPortraitTexture, icon, "player")
        icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
        return
    elseif kind == "faction" then
        local ok, faction = pcall(UnitFactionGroup, "player")
        kind = (ok and not IsSecret(faction) and faction == "Horde") and "Interface\\Icons\\INV_BannerPVP_01"
            or "Interface\\Icons\\INV_BannerPVP_02"
    end
    -- A client without that icon file reports failure; a question mark stands in.
    if icon:SetTexture(kind) == false then icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark") end
    engine.Media:CropIcon(icon)
end

-- Disabled buttons grey out; a press darkens the icon.
local function syncIcon(button)
    local state = styled[button]
    if not (state and state.icon) then return end
    local enabled = not button.IsEnabled or button:IsEnabled()
    if IsSecret(enabled) then enabled = true end
    if type(state.icon.SetDesaturated) == "function" then state.icon:SetDesaturated(not enabled) end
    local shade = state.down and 0.7 or (enabled and 1 or 0.6)
    state.icon:SetVertexColor(shade, shade, shade)
end
bars.SyncMicroIcon = function(_, button) syncIcon(button) end

local muteAll

local function hookMicro(button)
    if hooked[button] then return end
    hooked[button] = true
    for _, method in ipairs({ "Enable", "Disable", "SetEnabled" }) do
        if type(button[method]) == "function" then hooksecurefunc(button, method, syncIcon) end
    end
    -- Blizzard sets the button's textures again on its updates, and can make
    -- new ones after the look was laid: each is faded too.
    local function again(self)
        local state = styled[self]
        if state and state.icon then muteAll(self, state) end
    end
    for _, method in ipairs({ "SetNormalTexture", "SetNormalAtlas", "SetPushedTexture", "SetPushedAtlas",
        "SetDisabledTexture", "SetDisabledAtlas", "SetHighlightTexture", "SetHighlightAtlas", "SetButtonState" }) do
        if type(button[method]) == "function" then hooksecurefunc(button, method, again) end
    end
    button:HookScript("OnShow", again)
    button:HookScript("OnMouseDown", function(self)
        local state = styled[self]
        if state then state.down = true; syncIcon(self) end
    end)
    button:HookScript("OnMouseUp", function(self)
        local state = styled[self]
        if state then state.down = nil; syncIcon(self) end
    end)
end

function muteAll(button, state)
    local keep = keepers(button)
    keep[state.icon or false], keep[state.hover or false] = true, true
    for _, child in ipairs({ button:GetRegions() }) do
        if type(child.GetObjectType) == "function" and child:GetObjectType() == "Texture" and not keep[child] then
            mute(state, child)
        end
    end
    for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
        local texture = region(button, getter)
        if texture and not keep[texture] then mute(state, texture) end
    end
end

bars.MuteMicroAgain = function(button)
    local state = styled[button]
    if state and state.icon then muteAll(button, state) end
end

local function styleIcon(menu, button, state)
    state.icon, state.hover = menu.icons[button], menu.hovers[button]
    muteAll(button, state)
    local px = engine.Pixel:Px(1, button)
    local icon = menu.icons[button] or button:CreateTexture(nil, "ARTWORK", nil, 1)
    menu.icons[button] = icon
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT", button, "TOPLEFT", px, -px)
    icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -px, px)
    icon:Show()
    state.icon = icon
    local hover = menu.hovers[button] or button:CreateTexture(nil, "HIGHLIGHT")
    menu.hovers[button] = hover
    hover:SetAllPoints(icon)
    hover:SetColorTexture(1, 1, 1, 0.18)
    if type(hover.SetBlendMode) == "function" then hover:SetBlendMode("ADD") end
    hover:Show()
    state.hover = hover
    setMicroIcon(button, state)
    hookMicro(button)
    syncIcon(button)
end

-- The portrait and the faction banner change with the player.
local portraits = CreateFrame("Frame")
for _, event in ipairs({ "UNIT_PORTRAIT_UPDATE", "PLAYER_ENTERING_WORLD", "NEUTRAL_FACTION_SELECT_RESULT" }) do
    pcall(portraits.RegisterEvent, portraits, event)
end
portraits:SetScript("OnEvent", function(_, _, unit)
    if unit and unit ~= "player" then return end
    for _, name in ipairs({ "CharacterMicroButton", "PVPMicroButton" }) do
        local button = _G[name]
        local state = button and styled[button]
        if state and state.icon then setMicroIcon(button, state) end
    end
end)

-- Bag buttons: a white wash on hover, the accent while the bag is open --------------------------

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

local function flatBag(menu, button)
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
end

local function unflatBag(button)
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

-- Even rows ----------------------------------------------------------------------------------------
-- The styled buttons become equal squares in one row inside Blizzard's frame,
-- which is sized to fit (so the holder, the mover and fading follow it).

local function inside(button, root)
    local parent = button:GetParent()
    while parent do
        if parent == root then return true end
        parent = parent:GetParent()
    end
    return false
end

local arrange
local function queueArrange(menu)
    if menu.arranging or not menu.row or menu.pending then return end
    -- One pass on the next frame for a burst of Blizzard's moves.
    menu.pending = true
    local function run()
        menu.pending = false
        arrange(menu)
    end
    if C_Timer and type(C_Timer.After) == "function" then C_Timer.After(0, run) else run() end
end

-- Blizzard re-anchors, shows and hides its buttons (vehicles, features not
-- yet unlocked): the row is laid again.
local function watchButton(menu, button)
    menu.watchedButtons = menu.watchedButtons or setmetatable({}, { __mode = "k" })
    if menu.watchedButtons[button] then return end
    menu.watchedButtons[button] = true
    for _, method in ipairs({ "SetPoint", "Show", "Hide", "SetShown" }) do
        if type(button[method]) == "function" then
            hooksecurefunc(button, method, function() queueArrange(menu) end)
        end
    end
end

local function buttonsFor(menu)
    if menu.key == "micro" then return microButtons(menu) end
    return bagButtons()
end

-- The even rows' button size and gap: bar 1's by default, so they match the
-- action buttons beside them, else the saved menu size and spacing.
local function bar1Size()
    local _, _, _, size, pad = bars:Footprint("1")
    if size and size > 0 then return size, pad end
    local cfg = bars:Shape("1")
    return bars:ButtonSize("1"), SafeNumber(cfg.padding, 0) * SafeNumber(cfg.scale, 1)
end

local function shownButtons(key)
    local menu, count = menus[key], 0
    if not (menu and menu.frame) then return 0 end
    for _, button in ipairs(buttonsFor(menu)) do
        if button:IsShown() and inside(button, menu.frame) then count = count + 1 end
    end
    return count
end

-- Classic and Modern: the even rows of the micro menu and bag bar not moved
-- in the editor share bar 1's line, from its right edge to the row's right
-- edge (where bar 3 and the status bars end), as Blizzard's menus do. The
-- keys in that line, left to right, and their button count.
local function blizzardLine()
    if not (engine.Layout:IsBlizzard() and bars.active) then return nil end
    local one = bars:Config("1")
    if not one.enabled or one.moved then return nil end
    local keys, count = {}, 0
    for _, key in ipairs({ "micro", "bags" }) do
        local cfg = configFor(key)
        if cfg.enabled and not cfg.moved and evenRow(key) and menus[key] and menus[key].frame then
            local shown = shownButtons(key)
            if shown > 0 then keys[#keys + 1], count = key, count + shown end
        end
    end
    if count == 0 then return nil end
    return keys, count
end

-- The row's left and right edges in Blizzard's places (UI units from the
-- screen's bottom middle): bar 1's right edge and bar 3's.
local function lineEdges(gap)
    local spots = bars.BLIZZARD_POSITIONS
    return spots["1"].x + gap, spots["3"].x
end

-- The even rows' button size and gap: bar 1's by default, so they match the
-- action buttons beside them (in Classic and Modern no larger than fits
-- bar 1's line), else the saved menu size and spacing.
function bars:MenuButtonSize()
    local db = self.db
    if db.menuMatch == false then return SafeNumber(db.menuSize, 28), SafeNumber(db.menuSpacing, 2) end
    local size, gap = bar1Size()
    local keys, count = blizzardLine()
    if keys then
        local left, right = lineEdges(gap)
        local fit = math.floor((right - left - (count - 1) * gap) / count)
        if fit > 0 and fit < size then size = fit end
    end
    return size, gap
end

-- Sets Classic's and Modern's spots for the menus in bar 1's line: the micro
-- menu from bar 1's right edge, the bags ending at the row's right edge, both
-- centred on bar 1's buttons. Blizzard's spots otherwise.
function bars:LineUpMenus(defaults)
    local keys = blizzardLine()
    local spots = bars.BLIZZARD_POSITIONS
    local line = {}
    if keys then
        -- Both menus sized now that both are adopted (each sized itself as it was applied).
        for _, key in ipairs(keys) do
            local menu = menus[key]
            if menu.row then
                arrange(menu)
                local width, height = footprint(key)
                menu.holder:SetSize(math.max(width, 1), math.max(height, 1))
            end
        end
        local size, gap = self:MenuButtonSize()
        local left, right = lineEdges(gap)
        local barSize = bar1Size()
        local y = spots["1"].y + math.floor((barSize - size) / 2) - PAD
        for i, key in ipairs(keys) do
            if i == 1 then
                line[key] = { point = "BOTTOMLEFT", x = left - PAD, y = y }
            else
                line[key] = { point = "BOTTOMRIGHT", x = right + PAD, y = y }
            end
        end
        -- One menu alone ends at the right edge too.
        if #keys == 1 then line[keys[1]] = { point = "BOTTOMRIGHT", x = right + PAD, y = y } end
    end
    for _, key in ipairs({ "micro", "bags" }) do
        local default = defaults[key]
        local spot = line[key] or spots[key]
        for _, name in ipairs({ "classic", "modern" }) do
            local entry = default and default[name]
            if entry then entry.point, entry.relPoint, entry.x, entry.y = spot.point, "BOTTOM", spot.x, spot.y end
        end
    end
end

function arrange(menu)
    local root = menu.frame
    if not (menu.row and root) then return end
    -- Blizzard's micro menu refuses resizing in combat (logged 2026-12-19):
    -- the row is laid once combat ends.
    if InCombatLockdown() then
        engine:WhenSafe(addonName .. ":arrange:" .. tostring(menu.key), function() arrange(menu) end)
        return
    end
    menu.arranging = true
    local size, gap = bars:MenuButtonSize()
    local x = 0
    menu.geometry = menu.geometry or {}
    for _, button in ipairs(buttonsFor(menu)) do
        watchButton(menu, button)
        if button:IsShown() and inside(button, root) then
            if not menu.geometry[button] then
                local points = {}
                for i = 1, button:GetNumPoints() do points[i] = { button:GetPoint(i) } end
                local insets = type(button.GetHitRectInsets) == "function" and { button:GetHitRectInsets() } or nil
                menu.geometry[button] = { width = button:GetWidth(), height = button:GetHeight(), points = points,
                    insets = insets }
            end
            if type(button.SetHitRectInsets) == "function" then button:SetHitRectInsets(0, 0, 0, 0) end
            button:SetSize(size, size)
            button:ClearAllPoints()
            button:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", x, 0)
            x = x + size + gap
        end
    end
    local width = x > 0 and x - gap or 0
    if not menu.nativeSize then menu.nativeSize = { root:GetWidth(), root:GetHeight() } end
    root:SetSize(math.max(width, 1), size)
    menu.arranging = false
    -- The holder follows the new width on the next pass.
    if menu.rowWidth ~= width then
        menu.rowWidth = width
        if bars.active then bars:Queue() end
    end
end

local function unarrange(menu)
    menu.arranging = true
    for button, saved in pairs(menu.geometry or {}) do
        if usable(button) then
            button:SetSize(saved.width, saved.height)
            button:ClearAllPoints()
            for _, point in ipairs(saved.points) do button:SetPoint(unpack(point)) end
            if saved.insets and type(button.SetHitRectInsets) == "function" then button:SetHitRectInsets(unpack(saved.insets)) end
        end
    end
    menu.geometry = nil
    if menu.nativeSize and menu.frame then menu.frame:SetSize(menu.nativeSize[1], menu.nativeSize[2]) end
    menu.nativeSize, menu.rowWidth = nil, nil
    menu.arranging = false
end

-- Wearing and taking off a look ---------------------------------------------------------------------

local function undo(menu)
    if menu.row then unarrange(menu) end
    menu.row = false
    for button, state in pairs(styled) do
        if state.menu == menu then
            for texture in pairs(state.alphas) do muted[texture] = nil end
            for texture, alpha in pairs(state.alphas) do texture:SetAlpha(alpha) end
            if state.icon then state.icon:Hide() end
            if state.hover then state.hover:Hide() end
            surface(button, false)
            styled[button] = nil
        end
    end
    if menu.key == "bags" and menu.frame then
        for _, button in ipairs(bagButtons()) do unflatBag(button) end
        dividers(menu.frame, false)
    end
    unfade(menu)
    menu.look = "blizzard"
end

local function wear(menu, look)
    local frame = menu.frame
    menu.icons, menu.hovers = menu.icons or {}, menu.hovers or {}
    if menu.key == "micro" then
        local bar = microBar(menu)
        fade(menu, bar.BorderArt)
        fade(menu, bar.BackgroundArt)
        if frame ~= bar then
            fade(menu, frame.BorderArt)
            fade(menu, frame.BackgroundArt)
        end
        for _, button in ipairs(microButtons(menu)) do
            local state = { menu = menu, look = look, alphas = {} }
            styled[button] = state
            -- Blizzard's backgrounds go in both looks; game icons fade the rest too.
            for _, key in ipairs(MICRO_PARTS) do mute(state, button[key]) end
            if look == "icons" then styleIcon(menu, button, state) end
            surface(button, true)
        end
    else
        fade(menu, frame.BorderArt)
        if not menu.dividersHooked and type(frame.UpdateDividers) == "function" then
            menu.dividersHooked = true
            hooksecurefunc(frame, "UpdateDividers", function() dividers(frame, menu.look == "flat") end)
        end
        dividers(frame, true)
        for _, button in ipairs(bagButtons()) do flatBag(menu, button) end
    end
    menu.look = look
end

-- Lays the menu's look: the one chosen, or Blizzard's when off (on false).
local function style(menu, on)
    local look = (on and menu.frame and lookFor(menu.key)) or "blizzard"
    if look ~= (menu.look or "blizzard") then
        undo(menu)
        if look ~= "blizzard" then wear(menu, look) end
    end
    local row = look ~= "blizzard" and evenRow(menu.key)
    if not row and menu.row then unarrange(menu) end
    menu.row = row
    if row then arrange(menu) end
end
bars.ArrangeMenu = function(_, key) if menus[key] then arrange(menus[key]) end end

-- Blizzard shows the totem bar only while the player has totem slots.
local function hasTotems()
    local frame = source("totem")
    if not frame then return false end
    if frame.numActiveSlots == nil then return frame:IsShown() and true or false end
    return SafeNumber(frame.numActiveSlots, 0) > 0
end

-- Aurochs: the Info Panel hosts the micro menu and bags (panelMenus); these step aside.
function bars:MenusViaPanel()
    return not engine.Layout:IsBlizzard() and engine.Layout:GetShared("panelMenus") == true
end

for _, key in ipairs({ "micro", "bags", "totem" }) do
    local menu = holderFor(key)
    bars:RegisterExtra(key, {
        label = LABELS[key],
        frame = menu.holder,
        config = function() return configFor(key) end,
        size = function() return footprint(key) end,
        inset = PAD,
        shown = function()
            if key ~= "totem" and bars:MenusViaPanel() then return false end
            return configFor(key).enabled and source(key) ~= nil and (key ~= "totem" or hasTotems())
        end,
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
                style(menu, true)
                local width, height = footprint(key)
                menu.holder:SetSize(math.max(width, 1), math.max(height, 1))
                paint(menu)
                -- Showing the micro menu runs Blizzard's layout, which reads the
                -- holder's screen position: give it one before ApplyNow places it.
                if menu.holder:GetNumPoints() == 0 then
                    engine.Layout:Place(menu.holder, configFor(key).position)
                end
                menu.holder:Show()
            elseif key ~= "totem" and bars:MenusViaPanel() and adopt(menu) then
                -- The panel hosts them: Blizzard's stay in the hidden holder,
                -- so nothing else reparents them (that made Blizzard re-place
                -- the action bars in combat, where it was blocked).
                menu.holder:Hide()
            else
                style(menu, false)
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
