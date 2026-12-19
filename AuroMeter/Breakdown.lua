-- The breakdown panel (MTR-04): click a bar for every spell behind it, up to
-- 25, in a panel beside the meter; click the same bar again to close it. In
-- the Deaths display it is a death recap: the last hits, newest first, with
-- the health left after each, and a button for Blizzard's own recap. It
-- follows display and segment changes, and says when the client restricts
-- what it would show instead of guessing. There is one panel: it belongs to
-- the window whose bar opened it (meter.breakdownOwner) and sits beside it.
local addonName, meter = ...
local engine = AuroEngine
local UI, Skin, Media, Pixel = engine.UI, engine.Skin, engine.Media, engine.Pixel
local IsSecret = engine.IsSecret

local LIMIT, WIDTH, HEADER, ROW, GAP, PAD = 25, 300, 20, 16, 1, 6

local function Px(n) return Pixel:Px(n) end

local function build()
    local panel = CreateFrame("Frame", "AuroMeterBreakdown", UIParent)
    engine.Appearance:SetOwner(panel, addonName)
    panel:SetFrameStrata("MEDIUM")
    panel:SetClampedToScreen(true)
    panel:Hide()
    Skin:Flat(panel, "window", "border")
    Skin:Shadow(panel)
    panel.title = UI.Text(panel, "", "label", "accent")
    panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -4)
    panel.title:SetWordWrap(false)
    panel.close = UI.CloseButton(panel, 18, function() meter:HideBreakdown() end)
    panel.close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -1, -1)
    panel.title:SetPoint("RIGHT", panel.close, "LEFT", -4, 0)
    panel.note = UI.Text(panel, "", "small", "muted")
    panel.note:SetWordWrap(true)
    panel.rows = {}
    panel.native = UI.Button(panel, "Open Blizzard's recap", 160, 20, function()
        local entry = meter.breakdownEntry
        if entry then meter.OpenNativeRecap(entry.deathRecapID) end
    end)
    panel.native:Hide()
    local special = rawget(_G, "UISpecialFrames")
    if type(special) == "table" then special[#special + 1] = "AuroMeterBreakdown" end
    meter.breakdown = panel
    return panel
end

local function row(panel, i)
    local bar = panel.rows[i]
    if bar then return bar end
    bar = Media:CreateStatusBar(panel)
    bar:SetMinMaxValues(0, 1)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints(bar)
    bar.left = UI.Text(bar, "", "small")
    bar.left:SetWordWrap(false)
    bar.right = bar:CreateFontString(nil, "OVERLAY")
    Media:SetNumberFont(bar.right, "small", "")
    bar.right:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    bar.right:SetJustifyH("RIGHT")
    bar.left:SetPoint("LEFT", bar, "LEFT", 4, 0)
    bar.left:SetPoint("RIGHT", bar.right, "LEFT", -4, 0)
    panel.rows[i] = bar
    return bar
end

local function placeRow(panel, bar, i, top)
    local px, step = Px(1), ROW + GAP
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", panel, "TOPLEFT", px, -(top + (i - 1) * step))
    bar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -px, -(top + (i - 1) * step))
    bar:SetHeight(ROW)
    bar:Show()
end

-- Beside the owning window, on whichever side has room.
local function place(panel)
    local frame = (meter.breakdownOwner or meter).frame
    panel:ClearAllPoints()
    local right = engine.SafeNumber(frame:GetRight(), nil)
    local room = right and engine.SafeNumber(UIParent:GetWidth(), 0) - right or math.huge
    if room >= WIDTH + 4 then
        panel:SetPoint("TOPLEFT", frame, "TOPRIGHT", 4, 0)
    else
        panel:SetPoint("TOPRIGHT", frame, "TOPLEFT", -4, 0)
    end
end

local function displayName(entry)
    if IsSecret(entry.name) then return entry.name end
    return meter.StripRealm(entry.name)
end

local function fillSpells(panel, window, mode, entry, top)
    local spells, restricted, total = window:ReadBreakdown(mode, entry, LIMIT)
    spells = spells or {}
    local base = total and total > 0 and total or nil
    if not base then
        base = 0
        for _, spell in ipairs(spells) do base = base + spell.amount end
    end
    local maximum = spells[1] and spells[1].amount or 1
    local r, g, b = meter.ClassColor(entry.class)
    for i, spell in ipairs(spells) do
        local bar = row(panel, i)
        placeRow(panel, bar, i, top)
        bar:SetStatusBarColor(r, g, b, 0.75)
        Media:SetBarBackground(bar.bg, r * 0.2, g * 0.2, b * 0.2, 0.6)
        bar:SetValue(maximum > 0 and spell.amount / maximum or 0)
        bar.left:SetText(spell.creature and (spell.name .. " (" .. spell.creature .. ")") or spell.name)
        local share = base > 0 and string.format(" (%.1f%%)", spell.amount / base * 100) or ""
        bar.right:SetText(meter.Short(spell.amount) .. share)
    end
    local note
    if #spells == 0 then
        note = restricted and "Spell details are restricted in combat and appear afterwards."
            or "No spells recorded for this selection."
    elseif restricted then
        note = "Some spells are restricted in combat."
    end
    return #spells, note
end

local function fillRecap(panel, entry, top)
    local recapID = entry.deathRecapID
    local hits, maxHealth, restricted = meter:ReadDeathRecap(recapID)
    local shown = 0
    for i, hit in ipairs(hits or {}) do
        if hit.spell and hit.amount then
            shown = shown + 1
            local bar = row(panel, shown)
            placeRow(panel, bar, shown, top)
            if i == 1 then bar:SetStatusBarColor(0.8, 0.15, 0.1, 0.85) else bar:SetStatusBarColor(0.25, 0.7, 0.25, 0.75) end
            Media:SetBarBackground(bar.bg, 0.12, 0.05, 0.05, 0.6)
            bar:SetValue(maxHealth and maxHealth > 0 and hit.health and math.max(0, hit.health / maxHealth) or 0)
            local ago = hit.ago and string.format("-%.1fs ", hit.ago) or ""
            bar.left:SetText(ago .. hit.spell .. (hit.source and (" (" .. hit.source .. ")") or ""))
            local overkill = hit.overkill and hit.overkill > 0
                and string.format(" (%s over)", meter.Short(hit.overkill)) or ""
            bar.right:SetText(meter.Short(hit.amount) .. overkill)
        end
    end
    local note
    if not recapID then
        note = "No recap was recorded for this death."
    elseif not meter.HasRecapAPI() then
        note = meter.CanOpenNativeRecap() and "Open Blizzard's recap below for the details."
            or "Death details are not available on this client."
    elseif shown == 0 then
        note = restricted and "This recap is restricted right now; try again after combat."
            or "This recap has no hits recorded."
    elseif restricted then
        note = "Some hits are restricted and left out."
    end
    return shown, note
end

-- window: the window that changed (default the main one); only its owner's
-- changes reach the panel.
function meter:RefreshBreakdown(window)
    local owner = meter.breakdownOwner or meter
    if (window or meter) ~= owner then return end
    local panel, entry = meter.breakdown, meter.breakdownEntry
    if not (panel and panel:IsShown() and entry) then return end
    local mode = owner:Mode()
    if mode.threat then return meter:HideBreakdown(owner) end
    local top, count, note = HEADER, 0, nil
    local deaths = mode.id == "deaths"
    if deaths then
        count, note = fillRecap(panel, entry, top)
        if IsSecret(entry.name) then panel.title:SetText("Death recap")
        else panel.title:SetText(meter.StripRealm(entry.name) .. ": death recap") end
    else
        count, note = fillSpells(panel, owner, mode, entry, top)
        if not pcall(panel.title.SetText, panel.title, displayName(entry)) then panel.title:SetText("?") end
    end
    for i = count + 1, #panel.rows do panel.rows[i]:Hide() end
    local native = deaths and entry.deathRecapID ~= nil and meter.CanOpenNativeRecap()
    panel.native:SetShown(native)
    local bottom = top + count * (ROW + GAP)
    panel.note:ClearAllPoints()
    panel.note:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -(bottom + 4))
    panel.note:SetPoint("RIGHT", panel, "RIGHT", -PAD, 0)
    panel.note:SetText(note or "")
    if native then
        panel.native:ClearAllPoints()
        panel.native:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", PAD, 4)
    end
    local extra = (note and 30 or 0) + (native and 26 or 0)
    panel:SetSize(WIDTH, bottom + (extra > 0 and extra or Px(1)))
    panel.mode, panel.count, panel.noteText = mode.id, count, note
    place(panel)
end

-- a: the open entry; b: the clicked one, on row (its index in the meter).
local function sameSource(a, b, row)
    if not (a and b) then return false end
    if a.guid ~= nil and not IsSecret(a.guid) and not IsSecret(b.guid) and a.guid == b.guid then return true end
    local x, y = engine.SafeNumber(a.creatureID), engine.SafeNumber(b.creatureID)
    if x ~= nil and x == y then return true end
    if a.guid ~= nil or x ~= nil then return false end
    -- The Deaths display lists each death: recaps tell them apart.
    if a.deathRecapID ~= nil then return a.deathRecapID == b.deathRecapID end
    -- Nothing readable (in combat): the same row is the same source.
    return a.row ~= nil and a.row == row
end

-- window: the window whose bar was clicked (default the main one).
function meter:ToggleBreakdown(entry, rowIndex, window)
    window = window or meter
    if not entry or window:Mode().threat then return end
    local panel = meter.breakdown or build()
    local current = meter.breakdownEntry
    if panel:IsShown() and meter.breakdownOwner == window and sameSource(current, entry, rowIndex)
        and (window:Mode().id ~= "deaths" or current.deathRecapID == entry.deathRecapID) then
        return meter:HideBreakdown(window)
    end
    meter.breakdownOwner = window
    meter.breakdownEntry = { guid = entry.guid, creatureID = entry.creatureID, name = entry.name, class = entry.class,
        deathRecapID = entry.deathRecapID, row = rowIndex }
    panel:Show()
    meter:RefreshBreakdown(window)
end

-- window: close it only if that window owns it; none closes it whoever does.
function meter:HideBreakdown(window)
    if window and window ~= (meter.breakdownOwner or meter) then return end
    meter.breakdownEntry, meter.breakdownOwner = nil, nil
    if meter.breakdown then meter.breakdown:Hide() end
end
