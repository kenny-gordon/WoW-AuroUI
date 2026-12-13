-- AuroTips' skin: AuroUI's flat look on Blizzard's tooltips (EverTips' design).
-- One skin per tooltip: a flat 1px-bordered panel with a soft shadow over
-- Blizzard's NineSlice, kept through Blizzard's backdrop and layout
-- refreshes. Blizzard's own look (artwork, padding, scale) is recorded first,
-- so the skin comes off live. Only post-hooks: no Blizzard function is ever
-- replaced, and no native line is touched.
local _, tips = ...
local engine = AuroEngine
local unpack = unpack or table.unpack
local Skin = engine.Skin

-- Known tooltips; names missing on this client are skipped.
tips.tooltipNames = {
    "GameTooltip", "ItemRefTooltip", "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2", "ItemRefShoppingTooltip3",
    "ShoppingTooltip1", "ShoppingTooltip2", "ShoppingTooltip3", "FriendsTooltip", "EmbeddedItemTooltip",
    "FloatingBattlePetTooltip", "FloatingPetBattleAbilityTooltip", "BattlePetTooltip", "PVPQueueStatusTooltip",
    "SettingsTooltip", "WorldMapTooltip", "GameSmallHeaderTooltip", "GameNoHeaderTooltip", "QuickKeybindTooltip",
    "ReputationParagonTooltip", "NamePlateTooltip",
    -- Libraries' tooltips: styled with "Style addon tooltips".
    "LibDBIconTooltip", "AceGUITooltip", "AceConfigDialogTooltip",
}
local known, addonOnly = {}, { LibDBIconTooltip = true, AceGUITooltip = true, AceConfigDialogTooltip = true }
for _, name in ipairs(tips.tooltipNames) do known[name] = true end

-- Other addons' tooltips, found through Blizzard's shared backdrop style.
tips.discovered = setmetatable({}, { __mode = "k" })
-- Per tooltip: { native = {...}, active, skinned, updating, border }.
local state = setmetatable({}, { __mode = "k" })
tips.tooltipState = state

-- The smallest padding, in SetPadding's order: right, bottom, left, top.
-- Blizzard's larger requests (embedded rewards, progress bars) win.
local PADDING = { 8, 8, 8, 6 }
local ARROWS = { "TopArrow", "BottomArrow", "Arrow" }

local function forbidden(frame)
    return type(frame) ~= "table" or not frame.IsForbidden or frame:IsForbidden()
end

local function named(tt)
    local name = tt.GetName and tt:GetName()
    if name and known[name] and _G[name] == tt then return name end
end

local function isBlizzard(tt)
    local name = named(tt)
    return name ~= nil and not addonOnly[name]
end

-- Blizzard's own look, once, so the skin can come off.
local function remember(tt)
    local s = state[tt]
    if s then return s end
    s = { native = { regions = {}, scale = tt.GetScale and tt:GetScale() or 1 } }
    if tt.GetPadding then
        local ok, a, b, c, d = pcall(tt.GetPadding, tt)
        if ok then s.native.padding = { a or 0, b or 0, c or 0, d or 0 } end
    end
    state[tt] = s
    return s
end

-- Keeps one of Blizzard's art regions hidden through its own refreshes.
local function guard(tt, s, region, alpha)
    if type(region) ~= "table" or not region.Hide then return end
    local regions = s.native.regions
    if not regions[region] then
        regions[region] = { alpha = alpha, value = alpha and region:GetAlpha() or region:IsShown() }
        local function again(self)
            if not s.active or forbidden(tt) or s.updating then return end
            s.updating = true
            if alpha then self:SetAlpha(0) else self:Hide() end
            s.updating = false
        end
        if alpha then
            hooksecurefunc(region, "SetAlpha", again)
        else
            hooksecurefunc(region, "Show", again)
            hooksecurefunc(region, "SetShown", again)
        end
    end
    if alpha then region:SetAlpha(0) else region:Hide() end
end

local function setPadding(tt, padding)
    if tt.SetPadding then pcall(tt.SetPadding, tt, padding[1], padding[2], padding[3], padding[4]) end
end

local function applyPadding(tt, s)
    local native, applied = s.native.padding or PADDING, {}
    for i = 1, 4 do
        local value = engine.SafeNumber(native[i]) or 0
        applied[i] = math.max(value, PADDING[i])
    end
    setPadding(tt, applied)
end

local function paintBorder(tt, s)
    local c = s.border
    if c then Skin:SetBorderColor(tt, c[1], c[2], c[3], 1) else Skin:SetBorderColor(tt, nil) end
    -- GameTooltip's health bar frame continues its edges (Health.lua).
    if tt == GameTooltip and tips.PaintHealthBorder then tips:PaintHealthBorder(c) end
end

local function applyScale(tt)
    if not isBlizzard(tt) or not tt.SetScale then return end
    local scale = tips.db and engine.SafeNumber(tips.db.scale) or 1
    if tt:GetScale() ~= scale then tt:SetScale(scale) end
    state[tt].scaled = true
end

-- Progress bars Blizzard puts in tooltips (quests, reputation) come from
-- per-tooltip pools with stone art; they take the bar texture and a flat
-- frame, and their art comes back with the skin off.
local POOLS = { "statusBarPool", "progressBarPool" }
local insetBars = setmetatable({}, { __mode = "k" })
tips.insetBars = insetBars

local function skinInsetBar(tt, owner)
    if forbidden(owner) or not owner.GetObjectType then return end
    local bar = owner:GetObjectType() == "StatusBar" and owner or owner.Bar
    if forbidden(bar) or not bar.GetStatusBarTexture then return end
    local s = insetBars[owner]
    if not s then
        s = { bar = bar, hidden = {}, active = false }
        insetBars[owner] = s
    end
    s.tooltip = tt
    if s.active then return end
    local fill = bar:GetStatusBarTexture()
    local texture = fill and fill.GetTexture and fill:GetTexture()
    s.texture = texture
    for _, frame in ipairs(owner == bar and { bar } or { owner, bar }) do
        for _, region in ipairs({ frame:GetRegions() }) do
            if region ~= fill and region.GetObjectType and region:GetObjectType() == "Texture" then
                if s.hidden[region] == nil then s.hidden[region] = region:GetAlpha() end
                region:SetAlpha(0)
            end
        end
    end
    engine.Media:StyleStatusBar(bar)
    Skin:Flat(bar, "surface", "border")
    Skin:SetSurfaceShown(bar, true)
    s.active = true
end

local function unskinInsetBar(s)
    if not s.active then return end
    s.active = false
    for region, alpha in pairs(s.hidden) do region:SetAlpha(alpha) end
    s.hidden = {}
    engine.Media:Untrack(s.bar)
    if s.texture and s.bar.SetStatusBarTexture then pcall(s.bar.SetStatusBarTexture, s.bar, s.texture) end
    Skin:SetSurfaceShown(s.bar, false)
end

local function skinInsetBars(tt)
    local s = state[tt]
    if not (s and s.active) or forbidden(tt) then return end
    for _, key in ipairs(POOLS) do
        local pool = tt[key]
        if type(pool) == "table" and type(pool.EnumerateActive) == "function" then
            for owner in pool:EnumerateActive() do skinInsetBar(tt, owner) end
        end
    end
end
tips.SkinInsetBars = function(_, tt) skinInsetBars(tt) end

local function refresh(tt)
    local s = state[tt]
    if not (s and s.active) or forbidden(tt) or s.updating then return end
    s.updating = true
    guard(tt, s, tt.NineSlice, false)
    guard(tt, s, tt.Background, true)
    guard(tt, s, tt.bg, true)
    for _, key in ipairs(ARROWS) do guard(tt, s, tt[key], false) end
    -- Tooltips on BackdropTemplate instead of NineSlice.
    if tt.GetBackdrop and tt.SetBackdrop then
        local ok, backdrop = pcall(tt.GetBackdrop, tt)
        if ok and backdrop then
            s.native.backdrop = backdrop
            if tt.GetBackdropColor then s.native.backdropColor = { tt:GetBackdropColor() } end
            if tt.GetBackdropBorderColor then s.native.borderColor = { tt:GetBackdropBorderColor() } end
            tt:SetBackdrop(nil)
        end
    end
    applyScale(tt)
    Skin:Flat(tt, "window", "border")
    Skin:Shadow(tt)
    Skin:SetFillAlpha(tt, tips.db and tips.db.opaque and 1 or nil)
    Skin:SetSurfaceShown(tt, true)
    paintBorder(tt, s)
    applyPadding(tt, s)
    skinInsetBars(tt)
    s.updating = false
end
tips.Refresh = function(_, tt) refresh(tt) end

-- Gameplay border colors (class, reaction, item quality) for this content.
function tips:SetBorderColor(tt, r, g, b)
    local s = state[tt]
    if not (s and s.active) or forbidden(tt) then return false end
    s.border = { r, g, b }
    paintBorder(tt, s)
    return true
end

function tips:ResetBorder(tt)
    local s = state[tt]
    if not (s and s.border) then return end
    s.border = nil
    if s.active and not forbidden(tt) then paintBorder(tt, s) end
end

function tips:IsSkinned(tt)
    local s = state[tt]
    return s ~= nil and s.active == true
end

-- Content is built again after a clear: its border and added lines go.
local function cleared(tt)
    local s = state[tt]
    if not s then return end
    s.added = nil
    if tips.OnCleared then tips:OnCleared(tt) end
    tips:ResetBorder(tt)
end

function tips:SkinTooltip(tt)
    if forbidden(tt) or tt.IsEmbedded == true then return false end
    local s = remember(tt)
    engine.Appearance:SetOwner(tt, "AuroTips")
    s.active = true
    refresh(tt)
    if s.skinned then return true end
    s.skinned = true
    tt:HookScript("OnShow", refresh)
    tt:HookScript("OnHide", cleared)
    if tt.GetObjectType and tt:GetObjectType() == "GameTooltip" then tt:HookScript("OnTooltipCleared", cleared) end
    if tt.SetPadding then
        -- Blizzard's latest request is the native padding.
        hooksecurefunc(tt, "SetPadding", function(self, a, b, c, d)
            if not s.updating and not forbidden(self) then s.native.padding = { a or 0, b or 0, c or 0, d or 0 } end
            refresh(self)
        end)
    end
    for _, method in ipairs({ "SetBackdrop", "ApplyBackdrop", "SetBackdropStyle" }) do
        if type(tt[method]) == "function" then hooksecurefunc(tt, method, refresh) end
    end
    return true
end

function tips:UnskinTooltip(tt)
    local s = state[tt]
    if not (s and s.active) or forbidden(tt) then return false end
    if self.OnCleared then self:OnCleared(tt) end
    s.active, s.border = false, nil
    Skin:SetSurfaceShown(tt, false)
    for _, bar in pairs(insetBars) do
        if bar.tooltip == tt then unskinInsetBar(bar) end
    end
    local native = s.native
    if native.backdrop and tt.SetBackdrop then
        tt:SetBackdrop(native.backdrop)
        if native.backdropColor and tt.SetBackdropColor then tt:SetBackdropColor(unpack(native.backdropColor)) end
        if native.borderColor and tt.SetBackdropBorderColor then
            tt:SetBackdropBorderColor(unpack(native.borderColor))
        end
    end
    for region, saved in pairs(native.regions) do
        if saved.alpha then region:SetAlpha(saved.value) else region:SetShown(saved.value) end
    end
    if s.scaled then
        tt:SetScale(native.scale or 1)
        s.scaled = false
    end
    setPadding(tt, native.padding or { 0, 0, 0, 0 })
    return true
end

-- Skins every known and found tooltip; returns how many.
function tips:SkinAll()
    local count = 0
    local addons = self.db and self.db.addonTooltips
    for _, name in ipairs(self.tooltipNames) do
        local tt = _G[name]
        if tt then
            if not addonOnly[name] or addons then
                if self:SkinTooltip(tt) then count = count + 1 end
            else
                self:UnskinTooltip(tt)
            end
        end
    end
    for tt in pairs(self.discovered) do
        if addons then
            if self:SkinTooltip(tt) then count = count + 1 end
        else
            self:UnskinTooltip(tt)
        end
    end
    return count
end

function tips:UnskinAll()
    for _, name in ipairs(self.tooltipNames) do
        if _G[name] then self:UnskinTooltip(_G[name]) end
    end
    for tt in pairs(self.discovered) do self:UnskinTooltip(tt) end
end

-- Which tooltips are showing and what is under the mouse, for tooltips that
-- show unstyled (/auro tips find). Every client call is guarded.
local function describe(frame)
    if type(frame) ~= "table" then return "none" end
    local okForbidden, isForbidden = pcall(function() return frame:IsForbidden() end)
    if okForbidden and isForbidden then return "a forbidden frame" end
    local okName, name = pcall(function() return frame:GetName() end)
    local okType, kind = pcall(function() return frame:GetObjectType() end)
    name = okName and not engine.IsSecret(name) and name or nil
    kind = okType and not engine.IsSecret(kind) and kind or "?"
    return (name or "unnamed") .. " (" .. kind .. ")"
end

function tips:FindTooltips(out, delay)
    local function report()
        local found = 0
        if type(EnumerateFrames) == "function" then
            local ok, frame = pcall(EnumerateFrames)
            while ok and frame do
                local okShown, shown = pcall(function()
                    return not frame:IsForbidden() and frame:IsVisible() and frame:GetObjectType() == "GameTooltip"
                end)
                if okShown and shown == true then
                    found = found + 1
                    local okOwner, owner = pcall(frame.GetOwner, frame)
                    out(describe(frame) .. (tips:IsSkinned(frame) and ", styled" or ", not styled")
                        .. ", owner " .. (okOwner and describe(owner) or "unreadable"))
                end
                ok, frame = pcall(EnumerateFrames, frame)
            end
        end
        if found == 0 then out("no tooltip addons can reach is showing.") end
        local foci
        if type(GetMouseFoci) == "function" then
            local ok, list = pcall(GetMouseFoci)
            foci = ok and type(list) == "table" and list or nil
        elseif type(GetMouseFocus) == "function" then
            local ok, focus = pcall(GetMouseFocus)
            foci = ok and { focus } or nil
        end
        if foci and #foci > 0 then
            for _, focus in ipairs(foci) do
                local okParent, parent = pcall(function() return focus:GetParent() end)
                out("under the mouse: " .. describe(focus) .. ", in " .. (okParent and describe(parent) or "unreadable"))
            end
        else
            out("under the mouse: nothing addons can read.")
        end
        out("GameTooltip: " .. (GameTooltip:IsShown() and "shown" or "hidden")
            .. (tips:IsSkinned(GameTooltip) and ", styled." or ", not styled."))
    end
    if delay == 0 or not (C_Timer and C_Timer.After) then return report() end
    C_Timer.After(delay or 3, function()
        local ok, failure = pcall(report)
        if not ok then out("the check failed: " .. engine.SafeString(failure, "restricted error")) end
    end)
end

-- Blizzard styles every GameTooltipTemplate tooltip through one shared
-- function, so hooking it finds other addons' tooltips. Embedded tooltips
-- draw inside their parent and stay native. Installed once; inert while off.
local hooked = false
function tips:InstallStyleHooks()
    if hooked then return end
    hooked = true
    -- Bars are often added after the tooltip shows.
    for _, name in ipairs({ "GameTooltip_ShowStatusBar", "GameTooltip_ShowProgressBar" }) do
        if type(_G[name]) == "function" then
            hooksecurefunc(name, function(tt)
                if tips.active and not forbidden(tt) then skinInsetBars(tt) end
            end)
        end
    end
    if type(SharedTooltip_SetBackdropStyle) == "function" then
        hooksecurefunc("SharedTooltip_SetBackdropStyle", function(tt, _, embedded)
            if not (tips.active and tips.db.addonTooltips) or embedded then return end
            if forbidden(tt) or tt.IsEmbedded == true then return end
            if not named(tt) then tips.discovered[tt] = true end
            tips:SkinTooltip(tt)
        end)
    end
end
