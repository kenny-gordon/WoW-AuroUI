-- AuroChat's look (CHT-01, CHT-02, CHT-06): a flat panel behind each
-- chat window, with room for the scroll bar, the combat log's filter bar and
-- (optionally) the edit box; flat tabs with an accent marker on the selected
-- one; a flat edit box with an accent border while typing; a thin scroll
-- bar; the AuroUI font at Blizzard's saved size; fading; Shift+wheel.
--
-- Everything here follows the window: Dock.lua places the main one (or
-- leaves it to Edit Mode), and Blizzard places the others.
local addonName, chat = ...
local engine = AuroEngine
local Skin, Media, Pixel = engine.Skin, engine.Media, engine.Pixel
local SafeNumber = engine.SafeNumber
local Try, Region, ClearArt, HideArt = chat.Try, chat.Region, chat.ClearArt, chat.HideArt

local FRAME_ART = { "Background", "TopLeftTexture", "BottomLeftTexture", "TopRightTexture", "BottomRightTexture",
    "LeftTexture", "RightTexture", "BottomTexture", "TopTexture" }
local TAB_ART = { "Left", "Middle", "Right", "ActiveLeft", "ActiveMiddle", "ActiveRight",
    "HighlightLeft", "HighlightMiddle", "HighlightRight" }
local EDIT_ART = { "Left", "Right", "Mid" }
local EDIT_FOCUS_ART = { "focusLeft", "focusRight", "focusMid" }
local SCROLL_ART = { "Begin", "Middle", "End" }
-- The scroll bar (8 wide) hangs off the window's right edge.
local SCROLLBAR_SPACE = 10
-- Room for the tabs above a window when the edit box opens above it.
local TAB_SPACE = 24

local panels, tabs, edits, fills, fonts = {}, {}, {}, {}, {}
chat.panels, chat.tabPlates, chat.editPlates = panels, tabs, edits

local function px(region) return Pixel:Px(1, region) end

local function quickBar(frame)
    local bar = Region(frame, "CombatLogQuickButtonFrame")
    if bar and bar:IsShown() then return bar end
end

-- The edit box area the panel reserves under the window, or 0.
function chat.EditArea(frame)
    local db = chat.db
    if not (chat.active and db.editBoxArea and not db.editBoxTop) then return 0 end
    local edit = chat.EditBox(frame)
    local ok, height = Try(edit, "GetHeight")
    height = ok and SafeNumber(height) or nil
    return Pixel:Snap(height and height > 0 and height or 28)
end

-- The panel ----------------------------------------------------------------------------------------

local function panelFor(frame)
    local panel = panels[frame]
    if panel then return panel end
    panel = CreateFrame("Frame", nil, frame)
    engine.Appearance:SetOwner(panel, addonName)
    panel:SetFrameLevel(math.max(0, (frame:GetFrameLevel() or 1) - 1))
    Skin:Flat(panel, "window", "border")
    panel:Hide()
    panels[frame] = panel
    return panel
end

function chat:LayoutPanel(frame)
    local panel = panels[frame]
    if not panel then return end
    local pad = self.db.padding
    local right, top = pad, pad
    if Region(frame, "ScrollBar") then right = right + SCROLLBAR_SPACE end
    local bar = quickBar(frame)
    if bar then top = top + Pixel:Snap(SafeNumber(bar:GetHeight(), 24)) end
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", frame, "TOPLEFT", -pad, top)
    panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", right, -pad - chat.EditArea(frame))
    return pad, right
end

local function applyPanel(frame, on)
    local name = chat.FrameName(frame)
    for _, key in ipairs(FRAME_ART) do ClearArt(chat.Named(name .. key), on) end
    local column = chat.ButtonFrame(frame)
    local columnName = column and chat.FrameName(column) or ""
    for _, key in ipairs(FRAME_ART) do ClearArt(chat.Named(columnName .. key), on) end
    -- The combat log's filter bar keeps its buttons; its strip goes.
    local bar = Region(frame, "CombatLogQuickButtonFrame")
    if bar then ClearArt(chat.Named(chat.FrameName(bar) .. "Texture"), on) end
    if not on then
        if panels[frame] then panels[frame]:Hide() end
        return
    end
    local panel = panelFor(frame)
    chat:LayoutPanel(frame)
    Skin:SetFillAlpha(panel, chat.db.backgroundAlpha)
    panel:Show()
    if bar then
        chat.HookScript(bar, "OnShow", "quickBarShow", function() chat:LayoutPanel(frame) end)
        chat.HookScript(bar, "OnHide", "quickBarHide", function() chat:LayoutPanel(frame) end)
    end
end

-- Tabs ------------------------------------------------------------------------------------------

local function plateFor(tab, frame)
    local plate = tabs[tab]
    if plate then return plate end
    plate = CreateFrame("Frame", nil, tab)
    engine.Appearance:SetOwner(plate, addonName)
    plate:SetFrameLevel(math.max(0, (tab:GetFrameLevel() or 1) - 1))
    plate:SetPoint("TOPLEFT", tab, "TOPLEFT", 4, -6)
    plate:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -4, 0)
    plate:EnableMouse(false)
    plate.marker = plate:CreateTexture(nil, "OVERLAY")
    plate.marker:SetPoint("BOTTOMLEFT")
    plate.marker:SetPoint("BOTTOMRIGHT")
    plate.frame = frame
    plate:Hide()
    tabs[tab] = plate
    for _, script in ipairs({ "OnEnter", "OnLeave", "OnShow", "OnClick" }) do
        chat.HookScript(tab, script, "tab" .. script, function() chat:RefreshTabs() end)
    end
    return plate
end

function chat:RefreshTab(tab)
    local plate = tabs[tab]
    if not plate then return end
    local on = self.active and self.db.flatTabs
    plate:SetShown(on and true or false)
    if not on then return end
    local selected = chat.IsSelected(plate.frame)
    local hovered = tab.IsMouseOver and tab:IsMouseOver()
    Skin:Flat(plate, selected and "control" or (hovered and "hover" or "panel"), "border")
    Skin:Texture(plate.marker, "accent")
    plate.marker:SetHeight(Pixel:Px(2, plate))
    plate.marker:SetShown(selected)
end

function chat:RefreshTabs()
    for tab in pairs(tabs) do self:RefreshTab(tab) end
    if self.PlaceButtonRow then self:PlaceButtonRow() end
end

local function applyTab(frame, on)
    local tab = chat.Tab(frame)
    if not tab then return end
    local flat = on and chat.db.flatTabs
    for _, key in ipairs(TAB_ART) do ClearArt(Region(tab, key), flat) end
    if flat then plateFor(tab, frame) end
    chat:RefreshTab(tab)
end

-- The edit box ----------------------------------------------------------------------------------

local function paintEdit(edit)
    local plate = edits[edit]
    if not plate then return end
    local flat = chat.active and chat.db.flatEditBox
    plate:SetShown(flat and true or false)
    if flat then
        local ok, focused = Try(edit, "HasFocus")
        Skin:Flat(plate, "control", ok and focused and "accent" or "border")
    end
end

local function editPlate(edit)
    local plate = edits[edit]
    if plate then return plate end
    plate = CreateFrame("Frame", nil, edit)
    engine.Appearance:SetOwner(plate, addonName)
    plate:SetFrameLevel(math.max(0, (edit:GetFrameLevel() or 1) - 1))
    plate:SetAllPoints(edit)
    plate:EnableMouse(false)
    plate:Hide()
    edits[edit] = plate
    chat.HookScript(edit, "OnEditFocusGained", "editFocus", paintEdit)
    chat.HookScript(edit, "OnEditFocusLost", "editBlur", paintEdit)
    return plate
end

local function placeEdit(frame, edit, on, pad, right)
    local db = chat.db
    if on and db.editBoxTop then
        chat.SavePoints(edit)
        edit:ClearAllPoints()
        edit:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", -pad, pad + TAB_SPACE)
        edit:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", right, pad + TAB_SPACE)
    elseif on and chat.EditArea(frame) > 0 then
        -- The box fills the area the panel reserves under the window.
        chat.SavePoints(edit)
        edit:ClearAllPoints()
        edit:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -pad, -pad)
        edit:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", right, -pad)
    else
        chat.RestorePoints(edit)
    end
end

-- Blizzard's edit boxes take the arrow keys only with Alt held. Keep what you
-- typed promises the plain Up arrow, so they answer to it while that is on.
local arrows = setmetatable({}, { __mode = "k" })
local function applyArrows(edit, plain)
    if plain then
        if arrows[edit] == nil then
            local ok, altOnly = Try(edit, "GetAltArrowKeyMode")
            if not ok then return end
            arrows[edit] = altOnly == true
        end
        Try(edit, "SetAltArrowKeyMode", false)
    elseif arrows[edit] ~= nil then
        Try(edit, "SetAltArrowKeyMode", arrows[edit])
        arrows[edit] = nil
    end
end

local function applyEdit(frame, on, pad, right)
    local edit = chat.EditBox(frame)
    if not edit then return end
    local name, flat = chat.FrameName(edit), on and chat.db.flatEditBox
    for _, key in ipairs(EDIT_ART) do ClearArt(chat.Named(name .. key), flat) end
    for _, key in ipairs(EDIT_FOCUS_ART) do ClearArt(Region(edit, key), flat) end
    if flat then editPlate(edit) end
    paintEdit(edit)
    applyArrows(edit, on and chat.db.typedHistory)
    if on then chat.WatchTyped(edit) end
    placeEdit(frame, edit, on, pad or 0, right or 0)
end

-- The scroll bar --------------------------------------------------------------------------------

local function paintScroll(frame)
    local fill = fills[frame]
    if not fill then return end
    local on = chat.active and true or false
    fill.track:SetShown(on)
    if fill.thumb then fill.thumb:SetShown(on) end
    if not on then return end
    Skin:Texture(fill.track, "border", 0.6)
    fill.track:SetWidth(Pixel:Px(2, fill.track))
    if fill.thumb then
        local thumb = fill.thumbFrame
        local hot = thumb.IsMouseOver and thumb:IsMouseOver()
        Skin:Texture(fill.thumb, hot and "accent" or "muted", hot and 1 or 0.8)
        fill.thumb:SetWidth(Pixel:Px(4, fill.thumb))
    end
end

local function applyScroll(frame, on)
    local track = chat.Child(Region(frame, "ScrollBar"), "Track")
    if not track then return end
    local thumb = Region(track, "Thumb")
    for _, key in ipairs(SCROLL_ART) do
        HideArt(Region(track, key), on)
        HideArt(chat.Child(thumb, key), on)
    end
    if on and not fills[frame] then
        local fill = { track = track:CreateTexture(nil, "BACKGROUND"), thumbFrame = thumb }
        fill.track:SetPoint("TOP")
        fill.track:SetPoint("BOTTOM")
        if thumb then
            fill.thumb = thumb:CreateTexture(nil, "ARTWORK")
            fill.thumb:SetPoint("TOP")
            fill.thumb:SetPoint("BOTTOM")
            for _, script in ipairs({ "OnEnter", "OnLeave", "OnMouseDown", "OnMouseUp" }) do
                chat.HookScript(thumb, script, "thumb" .. script, function() paintScroll(frame) end)
            end
        end
        fills[frame] = fill
    end
    paintScroll(frame)
end

-- Fonts -----------------------------------------------------------------------------------------

-- The AuroUI font at Blizzard's saved size. Set directly (not through
-- Media:SetFont, which can mark the object): the original is recorded.
local settingFont = false
local function setFont(object, size)
    if type(object) ~= "table" or type(object.SetFont) ~= "function" then return end
    if not fonts[object] then
        local ok, file, nativeSize, flags = Try(object, "GetFont")
        if not ok then return end
        fonts[object] = { file = file, size = nativeSize, flags = flags }
    end
    settingFont = true
    pcall(object.SetFont, object, Media:GetFont(nil, addonName), size or fonts[object].size, chat.db.fontFlags)
    settingFont = false
end

local function restoreFont(object, size)
    local native = fonts[object]
    if not native then return end
    fonts[object] = nil
    settingFont = true
    pcall(object.SetFont, object, native.file, size or native.size, native.flags)
    settingFont = false
end

local EDIT_LABELS = { "header", "headerSuffix", "languageHeader", "prompt" }

local function applyFont(frame, on)
    local shared = on and chat.db.sharedFont
    local size = chat.FontSize(frame)
    if shared then setFont(frame, size) else restoreFont(frame, size) end
    -- Blizzard's chat menu changes the size with SetFont: keep the AuroUI font.
    chat.Hook(frame, "SetFont", "font", function(self, _, newSize)
        if settingFont or not chat.db.sharedFont then return end
        setFont(self, SafeNumber(newSize) or chat.FontSize(self))
    end)
    -- CHT-10: flat tabs' names in the AuroUI font at the tab text size.
    local tab = chat.Tab(frame)
    local tabText = tab and Region(tab, "Text")
    if tabText then
        if shared and chat.db.flatTabs then setFont(tabText, chat.db.tabFontSize) else restoreFont(tabText) end
    end
    local edit = chat.EditBox(frame)
    if edit then
        if shared then setFont(edit) else restoreFont(edit) end
        for _, key in ipairs(EDIT_LABELS) do
            local label = Region(edit, key)
            if label then
                if shared then setFont(label) else restoreFont(label) end
            end
        end
    end
end

-- Fading and Shift+wheel -------------------------------------------------------------------------

local fading = setmetatable({}, { __mode = "k" })
local function applyFade(frame, on)
    if type(frame.SetFading) ~= "function" then return end
    if on then
        if not fading[frame] then
            local okFade, fade = Try(frame, "GetFading")
            local okTime, time = Try(frame, "GetTimeVisible")
            fading[frame] = { fade = not okFade or fade ~= false, time = okTime and SafeNumber(time) or 120 }
        end
        frame:SetFading(chat.db.fade and true or false)
        Try(frame, "SetTimeVisible", chat.db.fadeTime)
    elseif fading[frame] then
        local native = fading[frame]
        fading[frame] = nil
        frame:SetFading(native.fade)
        Try(frame, "SetTimeVisible", native.time)
    end
end

-- A window keeps 128 lines of its own accord: room for as many as the copy box
-- and the history are set to. The combat log keeps Blizzard's own limit.
local maxLines = setmetatable({}, { __mode = "k" })
local function applyMaxLines(frame, on)
    if frame == rawget(_G, "COMBATLOG") or frame == chat.Named("ChatFrame2") then return end
    if on then
        if maxLines[frame] == nil then
            local ok, count = Try(frame, "GetMaxLines")
            maxLines[frame] = ok and SafeNumber(count) or nil
        end
        if not maxLines[frame] then return end
        local wanted = math.max(maxLines[frame], chat.db.copyLines)
        if chat.db.history and frame == chat.Named("ChatFrame1") then
            -- One more for the line that ends the history.
            wanted = math.max(wanted, chat.db.historyLines + 1)
        end
        Try(frame, "SetMaxLines", wanted)
    elseif maxLines[frame] then
        Try(frame, "SetMaxLines", maxLines[frame])
        maxLines[frame] = nil
    end
end

local function onWheel(frame, delta)
    if not (chat.db.shiftScroll and type(IsShiftKeyDown) == "function" and IsShiftKeyDown()) then return end
    if delta > 0 then Try(frame, "ScrollToTop") else Try(frame, "ScrollToBottom") end
end

-- Applying --------------------------------------------------------------------------------------

function chat:SkinFrame(frame)
    local on = self.active
    applyPanel(frame, on)
    local pad, right = 0, 0
    if on then pad, right = self:LayoutPanel(frame) end
    applyTab(frame, on)
    applyEdit(frame, on, pad, right)
    applyScroll(frame, on)
    applyFont(frame, on)
    applyFade(frame, on)
    applyMaxLines(frame, on)
    chat.HookScript(frame, "OnMouseWheel", "wheel", onWheel)
end

-- Blizzard sizes each docked tab to its name when it lays out the dock, so a
-- new tab font lays the dock out again (once per change of font or size).
local tabFontKey
local function relayoutTabs()
    local db = chat.db
    local key = chat.active and db.flatTabs and db.sharedFont
        and table.concat({ Media:GetFont(nil, addonName) or "", db.tabFontSize, db.fontFlags }, ":") or "native"
    if key == tabFontKey then return end
    local first = tabFontKey == nil
    tabFontKey = key
    local update = rawget(_G, "FCF_DockUpdate")
    if not (first and key == "native") and type(update) == "function" then pcall(update) end
end

function chat:SkinFrames()
    for _, frame in ipairs(chat.ChatFrames()) do
        local ok, failure = pcall(self.SkinFrame, self, frame)
        if not ok then chat.Report("skin", failure) end
    end
    relayoutTabs()
    self:RefreshTabs()
end

-- A new font or colors repaint what AuroChat drew.
function chat:Repaint()
    for frame in pairs(fills) do paintScroll(frame) end
    for edit in pairs(edits) do paintEdit(edit) end
    self:RefreshTabs()
    self:RefreshMenus()
    -- Everything else is recorded once, so applying again only repaints.
    if self.active then self:SkinFrames() end
end
