-- AuroBars' buttons: the look of Blizzard's own action, pet, stance and
-- auxiliary buttons (M7 step 2). Blizzard keeps drawing them: actions,
-- cooldowns, counts, usable and out-of-power colors. AuroBars lays a skin
-- over that and adds:
--   - a flat square skin (1px border, cropped icon), Blizzard's art, or Masque;
--   - a green border on equipped items (the flat skin used to hide it);
--   - the range tint on the icon or on the hotkey;
--   - long cooldowns desaturated (never the global cooldown);
--   - empty buttons at an opacity, shown fully while something is on the cursor;
--   - the unbound range dot hidden, hotkeys and macro names optional;
--   - text sizes and the cooldown numbers setting.
-- Everything is saved per button before it changes and goes back, live, when
-- a bar is handed back to Blizzard. Hooks stay but do nothing for a button
-- AuroBars is not skinning. Values the client restricts are passed on or
-- left alone, never compared.
local addonName, bars = ...
local engine = AuroEngine
local Skin, Media, Pixel = engine.Skin, engine.Media, engine.Pixel
local IsSecret, SafeNumber = engine.IsSecret, engine.SafeNumber
local unpack = unpack or table.unpack

local weak = { __mode = "k" }
local skinned = setmetatable({}, weak)    -- button -> { mode, saved regions, aux }
local hooked = setmetatable({}, weak)
local outOfRange = setmetatable({}, weak) -- button -> true while out of range
local usableColor = setmetatable({}, weak) -- button -> the icon color Blizzard last set
local desaturated = setmetatable({}, weak)
local recheck = setmetatable({}, weak)     -- button -> a timer will look again
local masqueGroups = {}

local RANGE_COLOR = { 0.85, 0.15, 0.15 }
local EQUIPPED = { 0, 1, 0, 1 }
local SHOW_GRID_BIT = 1024 -- AuroBars' own reason in Blizzard's "showgrid" bits
local GCD = 1.5

bars.SKINS = {
    { value = "flat", label = "Flat (AuroUI)" },
    { value = "blizzard", label = "Blizzard's" },
    { value = "masque", label = "Masque" },
}
bars.RANGE_TINTS = {
    { value = "icon", label = "Icon" },
    { value = "hotkey", label = "Hotkey (Blizzard's)" },
    { value = "off", label = "Off" },
}
bars.COOLDOWN_NUMBERS = {
    { value = "blizzard", label = "Blizzard's setting" },
    { value = "show", label = "Show" },
    { value = "hide", label = "Hide" },
}

function bars:Masque()
    return LibStub and LibStub("Masque", true) or nil
end

-- The skin in effect: Masque only while it is loaded.
function bars:SkinMode()
    local mode = self.db and self.db.skin or "flat"
    if mode == "masque" and not self:Masque() then return "flat" end
    return mode
end

function bars:SkinChoices()
    local choices = {}
    for _, choice in ipairs(self.SKINS) do
        if choice.value ~= "masque" or self:Masque() then choices[#choices + 1] = choice end
    end
    return choices
end

-- Regions -------------------------------------------------------------------------------------

-- Only tables count: a missing key can read as something else.
local function present(found)
    if type(found) == "table" and not (found.IsForbidden and found:IsForbidden()) then return found end
end

local function region(button, key, getter)
    local found = key and present(button[key])
    if not found and getter and type(button[getter]) == "function" then found = present(button[getter](button)) end
    return found
end

local function named(button, suffix)
    local name = button.GetName and button:GetName()
    return type(name) == "string" and present(_G[name .. suffix]) or nil
end

local function iconOf(button)
    return present(button.icon) or present(button.Icon) or named(button, "Icon")
end

local function cooldownOf(button)
    return present(button.cooldown) or named(button, "Cooldown")
end

-- What a region looked like before AuroBars touched it.
local function snapshot(target)
    local saved = { alpha = 1, points = {} }
    if type(target.GetAlpha) == "function" then
        local alpha = target:GetAlpha()
        if type(alpha) == "number" and not IsSecret(alpha) then saved.alpha = alpha end
    end
    if type(target.GetNumPoints) == "function" then
        for i = 1, SafeNumber(target:GetNumPoints(), 0) do saved.points[i] = { target:GetPoint(i) } end
    end
    if type(target.GetAtlas) == "function" then saved.atlas = target:GetAtlas() end
    if type(target.GetTexture) == "function" then saved.texture = target:GetTexture() end
    if type(target.GetBlendMode) == "function" then saved.blend = target:GetBlendMode() end
    if type(target.GetFontObject) == "function" then saved.fontObject = target:GetFontObject() end
    if type(target.GetFont) == "function" then saved.font = { target:GetFont() } end
    if type(target.GetJustifyH) == "function" then saved.justify = target:GetJustifyH() end
    return saved
end

local function restorePoints(target, saved)
    if #saved.points == 0 then return end
    target:ClearAllPoints()
    for _, point in ipairs(saved.points) do target:SetPoint(unpack(point)) end
end

local function restoreTexture(target, saved)
    if saved.atlas and type(target.SetAtlas) == "function" then
        target:SetAtlas(saved.atlas)
    elseif saved.texture ~= nil then
        target:SetTexture(saved.texture)
    end
    if saved.blend and type(target.SetBlendMode) == "function" then target:SetBlendMode(saved.blend) end
    if type(target.SetVertexColor) == "function" then target:SetVertexColor(1, 1, 1, 1) end
    restorePoints(target, saved)
end

local function restoreFont(target, saved)
    Media:Untrack(target)
    if saved.fontObject and type(target.SetFontObject) == "function" then target:SetFontObject(saved.fontObject) end
    if saved.font and saved.font[1] then pcall(target.SetFont, target, unpack(saved.font)) end
    if saved.justify and type(target.SetJustifyH) == "function" then target:SetJustifyH(saved.justify) end
    restorePoints(target, saved)
end

-- The parts of a button the skin changes, saved once.
local ART = { "SlotArt", "SlotBackground", "FlyoutBorderShadow", "style", "Style" }
local STATES = { highlight = "GetHighlightTexture", pushed = "GetPushedTexture", checked = "GetCheckedTexture" }
local TEXTS = { "HotKey", "Count", "Name" }

local function remember(button, info)
    if info.saved then return info.saved end
    local saved = { regions = {} }
    local function keep(key, target)
        if target and not saved.regions[key] then saved.regions[key] = { target = target, state = snapshot(target) } end
    end
    keep("icon", iconOf(button))
    keep("normal", region(button, "NormalTexture", "GetNormalTexture"))
    keep("Border", region(button, "Border"))
    keep("Flash", region(button, "Flash"))
    for _, key in ipairs(ART) do keep(key, region(button, key)) end
    for key, getter in pairs(STATES) do keep(key, region(button, nil, getter)) end
    for _, key in ipairs(TEXTS) do keep(key, region(button, key)) end
    local cooldown = cooldownOf(button)
    keep("cooldown", cooldown)
    if cooldown and type(cooldown.GetCountdownFontString) == "function" then
        local ok, countdown = pcall(cooldown.GetCountdownFontString, cooldown)
        if ok and type(countdown) == "table" then keep("countdown", countdown) end
    end
    saved.alpha = 1
    info.saved = saved
    return saved
end

local function saved(button, key)
    local info = skinned[button]
    local entry = info and info.saved and info.saved.regions[key]
    return entry and entry.target, entry and entry.state
end

-- Colors --------------------------------------------------------------------------------------

local function hotkeyColor()
    local color = ACTIONBAR_HOTKEY_FONT_COLOR
    if type(color) == "table" and type(color.GetRGB) == "function" then return color:GetRGB() end
    return 0.6, 0.6, 0.6
end

local function redColor()
    local color = RED_FONT_COLOR
    if type(color) == "table" and type(color.GetRGB) == "function" then return color:GetRGB() end
    return 1, 0.1, 0.1
end

local function rangeMode()
    return bars.db and bars.db.rangeTint or "icon"
end

-- The icon: red while out of range (Icon tint), else Blizzard's own color.
local function paintIcon(button)
    local icon = iconOf(button)
    if not icon then return end
    if skinned[button] and outOfRange[button] and rangeMode() == "icon" then
        icon:SetVertexColor(RANGE_COLOR[1], RANGE_COLOR[2], RANGE_COLOR[3])
    elseif usableColor[button] then
        icon:SetVertexColor(unpack(usableColor[button]))
    end
end

local function paintHotkey(button)
    local hotkey = region(button, "HotKey")
    if not hotkey then return end
    local text = hotkey:GetText()
    local dot = not IsSecret(text) and text == RANGE_INDICATOR
    local shown = bars.db.showHotkeys and not dot
    hotkey:SetAlpha(shown and 1 or 0)
    local mode = rangeMode()
    if outOfRange[button] and mode == "hotkey" then
        hotkey:SetVertexColor(redColor())
    else
        hotkey:SetVertexColor(hotkeyColor())
    end
end

-- The flat border: green on equipped items, else the palette's.
local function paintBorder(button)
    local info = skinned[button]
    if not info then return end
    local border = region(button, "Border")
    local equipped = border and bars.db.equippedBorder and border:IsShown() == true
    if info.mode == "flat" then
        if equipped then Skin:SetBorderColor(button, unpack(EQUIPPED)) else Skin:SetBorderColor(button, nil) end
        if border then border:SetAlpha(0) end
    elseif border then
        border:SetAlpha(bars.db.equippedBorder and 1 or 0)
    end
end

-- Cooldowns -----------------------------------------------------------------------------------

-- True for a cooldown longer than the global cooldown, false for none, nil
-- when the client does not say (restricted).
local function readCooldown(action)
    local start, duration, onGCD
    local api = C_ActionBar and C_ActionBar.GetActionCooldown
    if type(api) == "function" then
        local ok, first, second = pcall(api, action)
        if not ok then return nil end
        if type(first) == "table" then
            start, duration, onGCD = first.startTime, first.duration, first.isOnGCD
        else
            start, duration = first, second
        end
    elseif type(GetActionCooldown) == "function" then
        local ok, first, second = pcall(GetActionCooldown, action)
        if not ok then return nil end
        start, duration = first, second
    else
        return nil
    end
    if IsSecret(start) or IsSecret(duration) or IsSecret(onGCD) then return nil end
    if onGCD == true then return false, 0 end
    start, duration = tonumber(start) or 0, tonumber(duration) or 0
    if start <= 0 or duration <= GCD then return false, 0 end
    local remaining = start + duration - GetTime()
    return remaining > 0, remaining
end
bars.ReadCooldown = function(_, action) return readCooldown(action) end

local updateDesaturation
function updateDesaturation(button)
    local icon = iconOf(button)
    if not icon then return end
    local long, remaining
    if skinned[button] and bars.db.desaturate and type(button.action) == "number" then
        long, remaining = readCooldown(button.action)
    else
        long = false
    end
    if long == nil then return end
    if long then
        icon:SetDesaturated(true)
        desaturated[button] = true
        -- Check again when it should end; OnCooldownDone also checks.
        if not recheck[button] and C_Timer and C_Timer.After and remaining and remaining < 3600 then
            recheck[button] = true
            C_Timer.After(remaining + 0.05, function()
                updateDesaturation(button)
                recheck[button] = nil
            end)
        end
    elseif desaturated[button] then
        desaturated[button] = nil
        icon:SetDesaturated(false)
    end
end

local function applyCountdown(button)
    local cooldown = cooldownOf(button)
    if not (cooldown and type(cooldown.SetHideCountdownNumbers) == "function") then return end
    local info = skinned[button]
    local choice = info and bars.db.cooldownNumbers or "blizzard"
    if choice ~= "blizzard" then
        cooldown:SetHideCountdownNumbers(choice == "hide")
        if info then info.countdownSet = true end
    elseif info and info.countdownSet then
        -- Back to Blizzard's setting: let Blizzard apply it again.
        info.countdownSet = nil
        if type(ActionButton_UpdateCooldownNumberHidden) == "function" then
            pcall(ActionButton_UpdateCooldownNumberHidden, button)
        end
    end
end

-- Empty buttons -------------------------------------------------------------------------------

local function hasAction(button)
    if type(button.HasAction) == "function" then
        local ok, result = pcall(button.HasAction, button)
        if ok and not IsSecret(result) then return result and true or false end
        return true
    end
    local action = button.action
    if type(action) ~= "number" or type(HasAction) ~= "function" then return true end
    local ok, result = pcall(HasAction, action)
    if not ok or IsSecret(result) then return true end
    return result and true or false
end

local function cursorBusy()
    if type(GetCursorInfo) ~= "function" then return false end
    local ok, kind = pcall(GetCursorInfo)
    return ok and kind ~= nil
end

-- A bar's empty-button opacity, 0 to 1: its own, or the shared one.
function bars:EmptyAlpha(key)
    local cfg = self:Config(key)
    local own = SafeNumber(cfg and cfg.emptyAlpha, -1)
    if own < 0 then own = SafeNumber(self.db.emptyAlpha, 50) end
    return math.max(0, math.min(own, 100)) / 100
end

local function inset(target, button, px)
    target:ClearAllPoints()
    target:SetPoint("TOPLEFT", button, "TOPLEFT", px, -px)
    target:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -px, px)
end

-- The Aurochs theme's faint bull behind an empty button, over the slot's
-- own background and under the icon; gone once the slot has an action.
local function paintSlotArt(button, info, empty)
    local art = empty and engine.Theme and engine.Theme:SlotArt()
    if not art then
        if info.slotArt then info.slotArt:Hide() end
        return
    end
    local texture = info.slotArt
    if not texture then
        texture = button:CreateTexture(nil, "BACKGROUND", nil, 7)
        inset(texture, button, Pixel:Px(1, button))
        info.slotArt = texture
    end
    texture:SetTexture(art)
    texture:SetAlpha(engine.Theme.SLOT_ALPHA)
    texture:Show()
end

local function paintEmpty(button)
    local info = skinned[button]
    if not (info and info.key and bars.byKey[info.key].page) then return end
    -- 0: Blizzard hides empty buttons itself (and shows them for a drag).
    local alpha, empty = 1, bars:EmptyAlpha(info.key)
    local isEmpty = not hasAction(button)
    if empty > 0 and isEmpty and not cursorBusy() then alpha = empty end
    button:SetAlpha(alpha)
    paintSlotArt(button, info, isEmpty)
end

local function showGrid(button, on)
    local current = SafeNumber(button:GetAttribute("showgrid"), 0)
    local has = math.floor(current / SHOW_GRID_BIT) % 2 == 1
    if on and not has then
        button:SetAttribute("showgrid", current + SHOW_GRID_BIT)
    elseif not on and has then
        button:SetAttribute("showgrid", current - SHOW_GRID_BIT)
    else
        return false
    end
    return true
end

-- Hooks ---------------------------------------------------------------------------------------
-- Installed once per button; each checks the button is still skinned.

local function guarded(fn)
    return function(...)
        local ok, failure = pcall(fn, ...)
        if not ok then engine:ReportError(addonName, "buttons.hook", "AuroBars: button update failed: " .. tostring(failure)) end
    end
end

local function onRange(button, checksRange, inRange)
    if not skinned[button] then return end
    if not (IsSecret(checksRange) or IsSecret(inRange)) then
        outOfRange[button] = (checksRange and not inRange) and true or nil
    end
    paintIcon(button)
    paintHotkey(button)
end
bars.OnRange = function(_, button, checksRange, inRange) onRange(button, checksRange, inRange) end

local function onUsable(button)
    local icon = iconOf(button)
    if not icon then return end
    usableColor[button] = { icon:GetVertexColor() }
    if skinned[button] then paintIcon(button) end
end

local function hook(button)
    if hooked[button] then return end
    hooked[button] = true
    if type(button.UpdateUsable) == "function" then
        hooksecurefunc(button, "UpdateUsable", guarded(onUsable))
    end
    if type(button.Update) == "function" then
        hooksecurefunc(button, "Update", guarded(function(self)
            if not skinned[self] then return end
            updateDesaturation(self)
            paintEmpty(self)
            paintHotkey(self)
        end))
    end
    if type(button.UpdateHotkeys) == "function" then
        hooksecurefunc(button, "UpdateHotkeys", guarded(function(self)
            if skinned[self] then paintHotkey(self) end
        end))
    end
    local border = region(button, "Border")
    if border then
        local repaint = guarded(function() paintBorder(button) end)
        hooksecurefunc(border, "Show", repaint)
        hooksecurefunc(border, "Hide", repaint)
    end
    local cooldown = cooldownOf(button)
    if cooldown and type(cooldown.HookScript) == "function" then
        cooldown:HookScript("OnCooldownDone", guarded(function() updateDesaturation(button) end))
    end
end

-- Global helpers Blizzard's buttons call; hooked when they exist.
local globalsHooked
local function hookGlobals()
    if globalsHooked then return end
    globalsHooked = true
    if type(ActionButton_UpdateRangeIndicator) == "function" then
        hooksecurefunc("ActionButton_UpdateRangeIndicator", guarded(onRange))
    else
        bars.rangeEvent = true
    end
    if type(ActionButton_UpdateCooldown) == "function" then
        hooksecurefunc("ActionButton_UpdateCooldown", guarded(function(button)
            if skinned[button] then updateDesaturation(button) end
        end))
    end
    if type(ActionButton_UpdateCooldownNumberHidden) == "function" then
        hooksecurefunc("ActionButton_UpdateCooldownNumberHidden", guarded(function(button)
            if skinned[button] then applyCountdown(button) end
        end))
    end
    -- Zone ability buttons come from a pool as zones change.
    if ZoneAbilityFrame and type(ZoneAbilityFrame.UpdateDisplayedZoneAbilities) == "function" then
        hooksecurefunc(ZoneAbilityFrame, "UpdateDisplayedZoneAbilities", guarded(function()
            if bars.active and bars.db.skinExtra then bars:Queue() end
        end))
    end
end

-- ACTION_RANGE_CHECK_UPDATE when Blizzard has no range helper to hook.
function bars:OnRangeEvent(slot, inRange, checksRange)
    if not self.rangeEvent or IsSecret(slot) then return end
    for button in pairs(skinned) do
        if button.action == slot then onRange(button, checksRange, inRange) end
    end
end

-- Skinning ------------------------------------------------------------------------------------

local function accent()
    local colors = Skin:GetColors(addonName)
    local color = colors and colors.accent
    if type(color) == "table" then return color[1], color[2], color[3] end
    return 1, 0.82, 0
end

local function flat(button, info)
    local regions = info.saved.regions
    local px = Pixel:Px(1, button)
    Skin:Flat(button, "surface", "border")
    Skin:SetSurfaceShown(button, true)
    for _, key in ipairs({ "normal", "Border", "SlotArt", "SlotBackground", "FlyoutBorderShadow", "style", "Style" }) do
        if regions[key] then regions[key].target:SetAlpha(0) end
    end
    local icon = regions.icon and regions.icon.target
    if icon then
        if present(button.IconMask) and type(icon.RemoveMaskTexture) == "function" then
            pcall(icon.RemoveMaskTexture, icon, button.IconMask)
            info.unmasked = true
        end
        inset(icon, button, px)
        Media:CropIcon(icon)
    end
    local states = {
        highlight = { 1, 1, 1, 0.18, "ADD" },
        pushed = { 0, 0, 0, 0.35, "BLEND" },
        flash = { 0.9, 0.1, 0.1, 0.35, "BLEND" },
    }
    local r, g, b = accent()
    states.checked = { r, g, b, 0.35, "ADD" }
    for key, color in pairs(states) do
        local entry = regions[key] or (key == "flash" and regions.Flash)
        if entry then
            local texture = entry.target
            texture:SetColorTexture(color[1], color[2], color[3], color[4])
            if type(texture.SetBlendMode) == "function" then texture:SetBlendMode(color[5]) end
            inset(texture, button, px)
        end
    end
    local cooldown = regions.cooldown and regions.cooldown.target
    if cooldown and icon then
        cooldown:ClearAllPoints()
        cooldown:SetAllPoints(icon)
        Media:StyleCooldown(cooldown)
    end
    -- Text in the corners, inside the border.
    local hotkey, count, name = regions.HotKey, regions.Count, regions.Name
    if hotkey then
        hotkey.target:ClearAllPoints()
        hotkey.target:SetPoint("TOPRIGHT", button, "TOPRIGHT", -2, -3)
        if hotkey.target.SetJustifyH then hotkey.target:SetJustifyH("RIGHT") end
    end
    if count then
        count.target:ClearAllPoints()
        count.target:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 3)
    end
    if name then
        name.target:ClearAllPoints()
        name.target:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 2, 2)
        name.target:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
    end
end

local function unflat(button, info)
    Skin:SetSurfaceShown(button, false)
    Skin:SetBorderColor(button, nil)
    local regions = info.saved.regions
    for _, key in ipairs({ "normal", "Border", "SlotArt", "SlotBackground", "FlyoutBorderShadow", "style", "Style" }) do
        local entry = regions[key]
        if entry then entry.target:SetAlpha(entry.state.alpha) end
    end
    local icon = regions.icon
    if icon then
        Media:Untrack(icon.target)
        icon.target:SetTexCoord(0, 1, 0, 1)
        restorePoints(icon.target, icon.state)
        if info.unmasked and present(button.IconMask) and type(icon.target.AddMaskTexture) == "function" then
            pcall(icon.target.AddMaskTexture, icon.target, button.IconMask)
        end
        info.unmasked = nil
    end
    for _, key in ipairs({ "highlight", "pushed", "checked", "Flash" }) do
        local entry = regions[key]
        if entry then restoreTexture(entry.target, entry.state) end
    end
    local cooldown = regions.cooldown
    if cooldown then
        Media:Untrack(cooldown.target)
        restorePoints(cooldown.target, cooldown.state)
    end
    for _, key in ipairs(TEXTS) do
        local entry = regions[key]
        if entry then
            restorePoints(entry.target, entry.state)
            if entry.state.justify and entry.target.SetJustifyH then entry.target:SetJustifyH(entry.state.justify) end
        end
    end
end

-- Text sizes in UI units, whatever the button's scale.
local function fonts(button, info)
    local regions, db = info.saved.regions, bars.db
    local scale = SafeNumber(button:GetScale(), 1)
    if scale <= 0 then scale = 1 end
    local function size(value) return SafeNumber(value, 12) / scale end
    if regions.HotKey then Media:SetNumberFont(regions.HotKey.target, size(db.hotkeySize), "OUTLINE") end
    if regions.Count then Media:SetNumberFont(regions.Count.target, size(db.countSize), "OUTLINE") end
    if regions.Name then Media:SetFont(regions.Name.target, size(db.nameSize), "OUTLINE") end
    if regions.countdown then Media:SetNumberFont(regions.countdown.target, size(db.cooldownSize), "OUTLINE") end
    info.fonts = true
end

local function unfonts(info)
    if not info.fonts then return end
    for _, key in ipairs({ "HotKey", "Count", "Name", "countdown" }) do
        local entry = info.saved.regions[key]
        if entry then restoreFont(entry.target, entry.state) end
    end
    info.fonts = nil
end

local function masqueGroup(key)
    local masque = bars:Masque()
    if not masque then return nil end
    if not masqueGroups[key] then
        local spec = bars.byKey[key]
        local ok, group = pcall(masque.Group, masque, "AuroBars", spec and spec.label or "Extra buttons")
        if not ok then return nil end
        masqueGroups[key] = group
    end
    return masqueGroups[key]
end

-- Takes the skin off one button, back to Blizzard's look.
local function unskin(button)
    local info = skinned[button]
    if not info then return end
    skinned[button] = nil
    if info.mode == "flat" then unflat(button, info) end
    if info.mode == "masque" and info.group then pcall(info.group.RemoveButton, info.group, button) end
    unfonts(info)
    local regions = info.saved.regions
    local border = regions.Border
    if border then border.target:SetAlpha(border.state.alpha) end
    for _, key in ipairs({ "HotKey", "Name" }) do
        if regions[key] then regions[key].target:SetAlpha(regions[key].state.alpha) end
    end
    if regions.HotKey then
        local r, g, b = hotkeyColor()
        if outOfRange[button] then r, g, b = redColor() end
        regions.HotKey.target:SetVertexColor(r, g, b)
    end
    outOfRange[button] = nil
    paintIcon(button)
    if desaturated[button] and regions.icon then
        desaturated[button] = nil
        regions.icon.target:SetDesaturated(false)
    end
    if info.key and bars.byKey[info.key].page then
        button:SetAlpha(1)
        if showGrid(button, false) then info.gridChanged = true end
    end
    if type(ActionButton_UpdateCooldownNumberHidden) == "function" then
        pcall(ActionButton_UpdateCooldownNumberHidden, button)
    end
    return info
end

-- Puts the current skin on one button. key: its bar (nil for auxiliary buttons).
local function skin(button, key, mode)
    local info = skinned[button]
    if info and info.mode ~= mode then
        local old = unskin(button)
        info = { saved = old.saved }
    end
    info = info or {}
    remember(button, info)
    info.key, info.mode = key, mode
    hook(button)
    skinned[button] = info
    if mode == "flat" then
        flat(button, info)
    elseif mode == "masque" then
        info.group = masqueGroup(key or "extra")
        if info.group then pcall(info.group.AddButton, info.group, button, nil, "Action") end
    end
    if mode ~= "masque" then fonts(button, info) end
    local name = info.saved.regions.Name
    if name then name.target:SetAlpha(bars.db.showMacroNames and 1 or 0) end
    paintBorder(button)
    paintHotkey(button)
    paintIcon(button)
    updateDesaturation(button)
    applyCountdown(button)
    if key and bars.byKey[key].page then
        if showGrid(button, bars:EmptyAlpha(key) > 0) then info.gridChanged = true end
        paintEmpty(button)
    end
end

-- Blizzard's auxiliary buttons: extra action, zone abilities, the override
-- and possess bars. They stay where Blizzard puts them; only the look changes.
function bars:AuxiliaryButtons()
    local found = {}
    local function add(button)
        if type(button) == "table" and type(button.GetParent) == "function"
            and not (button.IsForbidden and button:IsForbidden()) then
            found[#found + 1] = button
        end
    end
    add(ExtraActionButton1)
    for i = 1, 6 do add(_G["OverrideActionBarButton" .. i]) end
    for i = 1, 2 do add(_G["PossessButton" .. i]) end
    local container = ZoneAbilityFrame and ZoneAbilityFrame.SpellButtonContainer
    if container and type(container.EnumerateActive) == "function" then
        local ok, iterator, state, first = pcall(container.EnumerateActive, container)
        if ok and type(iterator) == "function" then
            for button in iterator, state, first do add(button) end
        end
    end
    return found
end

-- After a showgrid change, show or hide the button by Blizzard's own rule
-- (ActionBarMixin:UpdateShownButtons), out of combat. Never call Blizzard's
-- bar method: run as AuroBars' code it taints the bar (its divider pool), and
-- the page changes Blizzard then makes in combat are blocked.
local function refreshShown(button)
    if InCombatLockdown() then return end
    local show = not button:GetAttribute("statehidden")
    if show then
        local bar, index = button.bar, SafeNumber(button.index, 0)
        if type(bar) == "table" and index > 0 and index > SafeNumber(bar.numButtonsShowable, index) then
            show = false
        end
    end
    if show then
        local grid = type(button.GetShowGrid) == "function" and button:GetShowGrid()
        local has = type(button.HasAction) == "function" and button:HasAction()
        show = (grid and not IsSecret(grid)) or (has and not IsSecret(has)) or false
    end
    button:SetShown(show and true or false)
end

-- Every skinned button in step with the settings. Out of combat (ApplyNow).
function bars:ApplySkin()
    if not self.db then return end
    hookGlobals()
    local mode = self:SkinMode()
    local wanted = {}
    if self.active and not self.released then
        for key, bar in pairs(self.list) do
            if bar.adopted and not bar.spec.single then
                for i = 1, #bar.buttons do wanted[bar.buttons[i]] = key end
            end
        end
        if self.db.skinExtra then
            for _, button in ipairs(self:AuxiliaryButtons()) do
                if wanted[button] == nil then wanted[button] = false end
            end
        end
    end
    for button in pairs(skinned) do
        if wanted[button] == nil then
            local info = unskin(button)
            if info and info.gridChanged then refreshShown(button) end
        end
    end
    for button, key in pairs(wanted) do
        skin(button, key or nil, mode)
        local info = skinned[button]
        if info.gridChanged then
            info.gridChanged = nil
            refreshShown(button)
        end
    end
end

-- The cursor picked something up or put it down: empty buttons show fully.
function bars:RefreshEmpty()
    for button in pairs(skinned) do paintEmpty(button) end
end

-- The palette changed: the checked state uses the accent.
Skin:OnChange(function()
    if not bars.db then return end
    local r, g, b = accent()
    for button, info in pairs(skinned) do
        local checked = info.mode == "flat" and info.saved.regions.checked
        if checked then checked.target:SetColorTexture(r, g, b, 0.35) end
    end
end)

bars.IsSkinned = function(_, button) return skinned[button] ~= nil end
bars.SkinInfo = function(_, button) return skinned[button] end
bars.IsOutOfRange = function(_, button) return outOfRange[button] == true end
bars.IsDesaturated = function(_, button) return desaturated[button] == true end
