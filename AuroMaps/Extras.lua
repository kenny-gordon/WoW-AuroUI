-- AuroMaps extras: right and middle click on the map, flat tracking and
-- calendar icons in place of Blizzard's buttons, the mail icon in the map's
-- corner, the group finder eye, the day/night badge and the clock.
--
-- Blizzard's tracking and calendar buttons, zone button and clock are faded
-- by the Cleaner (alpha 0, mouse off), never hidden or reparented: they are
-- shown children of MinimapCluster, which sizes itself from them, and the
-- other buttons anchor to them. The compartment is the exception
-- (Compartment.lua).
local _, maps = ...
local engine = AuroEngine
local UI, Skin = engine.UI, engine.Skin
local Layout = engine.Layout
local Try = maps.Try

function maps.Say(text) print("AuroMaps: " .. text) end

-- Openers ---------------------------------------------------------------------------------------

-- A Blizzard button whose own click handler can be run, or nil.
local function clickable(button)
    if type(button) ~= "table" or type(button.Click) ~= "function" or type(button.GetScript) ~= "function" then return end
    local ok, script = pcall(button.GetScript, button, "OnClick")
    if ok and script then return button end
end
maps.Clickable = clickable

-- Opens the tracking menu at owner, rebuilt from Blizzard's own menu: the
-- faded button keeps its menu, but a menu anchored to it would open at the
-- old spot. Then the older menus and Blizzard's own button
-- (its menu opens where the button sits). Nil when the client has none.
function maps.TrackingOpener()
    for _, path in ipairs({ "MinimapCluster.Tracking.Button", "MinimapCluster.TrackingFrame.Button" }) do
        local button = maps.Resolve(path)
        if type(button) == "table" then
            local generator = button.menuGenerator
            if type(generator) == "function" and type(MenuUtil) == "table"
                and type(MenuUtil.CreateContextMenu) == "function" then
                return function(owner)
                    MenuUtil.CreateContextMenu(owner or maps.Map(), function(_, root) generator(button, root) end)
                end
            end
        end
    end
    local dropdown = rawget(_G, "MiniMapTrackingDropDown")
    if dropdown and type(ToggleDropDownMenu) == "function" then
        return function() ToggleDropDownMenu(1, nil, dropdown, "cursor") end
    end
    local button = clickable(maps.Resolve("MinimapCluster.Tracking.Button")) or clickable(rawget(_G, "MiniMapTrackingButton"))
    if button then return function() button:Click("LeftButton") end end
end

function maps.CalendarOpener()
    if type(ToggleCalendar) == "function" then return ToggleCalendar end
    local button = clickable(rawget(_G, "GameTimeFrame"))
    if button then return function() button:Click() end end
end

local function run(open, owner, event)
    if not open then
        -- Said in the log rather than failing silently: the client has no menu to open.
        maps.handle:Log("warn", event, "Nothing to open: the client has no menu for this.")
        return
    end
    local ok, failure = pcall(open, owner)
    if not ok then maps.handle:Log("warn", event, engine.SafeString(failure, "restricted error")) end
end

-- Right click opens tracking, middle click the calendar; left click still
-- pings (Blizzard pings on any button). In combat right and middle clicks do
-- nothing: they are not saved for later.
local function onMouseUp(_, button)
    if not maps.db.clickActions or InCombatLockdown() then return end
    if button == "RightButton" then
        run(maps.TrackingOpener(), maps.Map(), "click.tracking")
    elseif button == "MiddleButton" then
        run(maps.CalendarOpener(), maps.Map(), "click.calendar")
    end
end

-- Shortcuts -------------------------------------------------------------------------------------

local SIZE, INSET, GAP = 16, 3, 2
maps.ICON_SIZE, maps.ICON_INSET, maps.ICON_GAP = SIZE, INSET, GAP

local SHORTCUTS = {
    { key = "tracking", setting = "flatTracking", group = "minimapTracking", glyph = "search", title = "Tracking",
      hint = "Click: choose what the map shows (herbs, minerals, town services)", opener = "TrackingOpener" },
    { key = "calendar", setting = "flatCalendar", group = "minimapCalendar", glyph = "calendar_month",
      title = "Calendar", hint = "Click: open the calendar", opener = "CalendarOpener", opens = "GameTimeFrame" },
}
maps.SHORTCUTS = SHORTCUTS

-- A flat square icon on the map, as the drawer and compartment buttons.
function maps.IconButton(name, glyph, title, hint)
    local map = maps.Map()
    local button = CreateFrame("Button", name, map)
    maps.handle:SetAppearanceOwner(button)
    button:SetSize(SIZE, SIZE)
    button:SetFrameLevel(maps.Number(map, "GetFrameLevel", 1) + 5)
    button:RegisterForClicks("LeftButtonUp")
    if glyph then
        button.icon = UI.Glyph(button, glyph, 12, "text")
        button.icon:SetPoint("CENTER")
    end
    local function paint(hover)
        Skin:Flat(button, hover and "hover" or "control", hover and "accent" or "border")
        if button.icon then Skin:Vertex(button.icon, (hover or button.lit) and "accent" or "text") end
    end
    button.Paint = paint
    paint(false)
    button:SetScript("OnEnter", function(self)
        maps:WakeHover()
        paint(true)
        maps.TooltipOwner(self)
        local colors = Skin:GetColors(maps.name)
        local accent, muted = colors.accent, colors.muted
        GameTooltip:SetText(type(title) == "function" and title() or title, accent[1], accent[2], accent[3])
        local detail = type(hint) == "function" and hint() or hint
        if detail then GameTooltip:AddLine(detail, muted[1], muted[2], muted[3], true) end
        GameTooltip:Show()
        if self.opens then
            engine.Opener:Arm(self, { LeftButton = self.opens }, function() button:GetScript("OnLeave")(button) end)
        end
    end)
    button:SetScript("OnLeave", function(self)
        if engine.Opener:Covers(self) then return end
        maps:LeaveHover()
        paint(false)
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
    button:Hide()
    return button
end

-- Left to right from the top-left corner (of the map or its header strip),
-- after the difficulty badge.
function maps:PlaceShortcuts()
    if not self.shortcuts then return end
    local anchor = maps.HeaderAnchor()
    local x = INSET
    local badge = self.difficulty
    if badge and badge:IsShown() then x = x + engine.SafeNumber(badge:GetWidth(), 0) + GAP end
    for _, info in ipairs(SHORTCUTS) do
        local button = self.shortcuts[info.key]
        if button and button:IsShown() then
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", anchor, "TOPLEFT", x, -INSET)
            x = x + SIZE + GAP
        end
    end
    self.shortcutsRight = x
    self:PlaceZone()
end

local function setupShortcuts()
    maps.shortcuts = {}
    for _, info in ipairs(SHORTCUTS) do
        local button = maps.IconButton(nil, info.glyph, info.title, info.hint)
        button.opens = info.opens
        button:SetScript("OnClick", function(self)
            if self.opens then return engine.Opener.Refuse(maps.Say) end
            run(maps[info.opener](), self, "shortcut." .. info.key)
        end)
        maps.shortcuts[info.key] = button
    end
end

-- Mail ------------------------------------------------------------------------------------------
-- Blizzard's mail icon moves to the map's bottom-right corner. Its row lays
-- itself out on every mail update, so the corner is put back after it.

local mail = {}

local function mailFrame()
    local frame = maps.Resolve("MinimapCluster.IndicatorFrame.MailFrame")
    if type(frame) == "table" and type(frame.SetPoint) == "function" then return frame end
end

local function readPoints(frame)
    local points = {}
    local count = maps.Number(frame, "GetNumPoints", 0)
    for i = 1, count do
        local ok, point, relative, relativePoint, x, y = pcall(frame.GetPoint, frame, i)
        if ok and engine.SafeString(point) and not engine.IsSecret(relative) then
            points[#points + 1] = { point, relative, engine.SafeString(relativePoint, point), engine.SafeNumber(x, 0),
                engine.SafeNumber(y, 0) }
        end
    end
    return points
end

local function placeMail(frame)
    mail.placing = true
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMRIGHT", maps.Map(), "BOTTOMRIGHT", -2, 2)
    mail.placing = nil
end

function maps:ApplyMail(on)
    local frame = mailFrame()
    if not frame then return end
    if on then
        if not mail.points then mail.points = readPoints(frame) end
        maps.Hook(frame, "SetPoint", "mail", function(self)
            if not mail.placing and mail.points and maps.db.flatMail then placeMail(self) end
        end)
        placeMail(frame)
    elseif mail.points then
        local points = mail.points
        mail.points = nil
        mail.placing = true
        frame:ClearAllPoints()
        for _, p in ipairs(points) do frame:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
        mail.placing = nil
        -- Its row lays it out again.
        local row = frame:GetParent()
        if type(row) == "table" and type(row.Layout) == "function" then pcall(row.Layout, row) end
    end
end

-- Group finder eye ------------------------------------------------------------------------------
-- Blizzard's eye stands over the map while you queue, at twice an icon's
-- size. Only its scale and anchor change: its parent and fields stay
-- Blizzard's, which anchors it again as the micro menu lays out.

local EYE = 26
local eye = {}

local function eyeFrame()
    local frame = rawget(_G, "QueueStatusButton")
    if type(frame) ~= "table" or type(frame.SetPoint) ~= "function" or type(frame.SetScale) ~= "function" then return end
    local forbidden = select(2, Try(frame, "IsForbidden"))
    if forbidden ~= true then return frame end
end

local function eyeLocked(frame)
    return InCombatLockdown() and select(2, Try(frame, "IsProtected")) == true
end

-- Measured against the map's scale, so it matches the icons on it.
local function placeEye(frame)
    if eyeLocked(frame) then
        maps.handle:WhenSafe("eye", function() maps:ApplyEye(maps.active and maps.db.queueCorner) end)
        return
    end
    local width = maps.Number(frame, "GetWidth", 0)
    if width <= 0 then return end
    local parent = select(2, Try(frame, "GetParent"))
    local scale = EYE / width * maps.Number(maps.Map(), "GetEffectiveScale", 1)
        / math.max(0.01, maps.Number(parent, "GetEffectiveScale", 1))
    eye.placing = true
    frame:SetScale(scale)
    frame:ClearAllPoints()
    eye.inset = 2 * width / EYE
    frame:SetPoint("BOTTOMLEFT", maps.Map(), "BOTTOMLEFT", eye.inset, eye.inset)
    eye.placing = nil
end

function maps:ApplyEye(on)
    local frame = eyeFrame()
    if not frame then return end
    if on then
        if not eye.points then eye.points, eye.scale = readPoints(frame), maps.Number(frame, "GetScale", 1) end
        maps.Hook(frame, "SetPoint", "eye", function(self)
            if eye.placing or not (eye.points and maps.db.queueCorner) then return end
            -- Without a clear first, AuroMaps' own anchor is still among them.
            eye.points = {}
            for _, p in ipairs(readPoints(self)) do
                if not (p[1] == "BOTTOMLEFT" and p[2] == maps.Map() and p[4] == eye.inset) then
                    eye.points[#eye.points + 1] = p
                end
            end
            placeEye(self)
        end)
        maps.Hook(frame, "SetScale", "eyeScale", function(self, scale)
            if eye.placing or not (eye.points and maps.db.queueCorner) then return end
            eye.scale = engine.SafeNumber(scale, eye.scale)
            placeEye(self)
        end)
        placeEye(frame)
    elseif eye.points then
        if eyeLocked(frame) then
            self.handle:WhenSafe("eye", function() maps:ApplyEye(maps.active and maps.db.queueCorner) end)
            return
        end
        local points = eye.points
        eye.points = nil
        eye.placing = true
        frame:SetScale(eye.scale)
        frame:ClearAllPoints()
        for _, p in ipairs(points) do frame:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
        eye.placing = nil
    end
end

-- Clock -----------------------------------------------------------------------------------------

-- "auto" hides the minimap clock while AuroPanel shows the time.
function maps:ClockHidden(db)
    if not self.active then return false end
    if db.clockMode == "hide" then return true end
    if db.clockMode == "show" then return false end
    return Layout:GetShared("panelClock") == true
end

-- Apply -----------------------------------------------------------------------------------------

local function setHidden(group, hidden)
    if hidden then maps.handle:HideBlizzard(group) else maps.handle:RestoreBlizzard(group) end
end

function maps:ApplyExtras(db)
    local on = self.active
    if on and not self.shortcuts and maps.Map() then
        setupShortcuts()
        maps.HookScript(maps.Map(), "OnMouseUp", "clicks", onMouseUp)
    end
    -- A Blizzard button is only faded while its flat icon can do its job.
    for _, info in ipairs(SHORTCUTS) do
        local flat = on and db[info.setting] and maps[info.opener]() ~= nil or false
        setHidden(info.group, flat)
        if self.shortcuts then self.shortcuts[info.key]:SetShown(flat) end
    end
    self:PlaceShortcuts()
    setHidden("minimapDiel", on and db.hideDiel)
    setHidden("minimapClock", self:ClockHidden(db))
    self:ApplyMail(on and db.flatMail)
    self:ApplyEye(on and db.queueCorner)
end
