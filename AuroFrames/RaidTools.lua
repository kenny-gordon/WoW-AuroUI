-- AuroFrames' raid tools (M5f): a small tab opening a drawer in place of
-- Blizzard's raid manager. The drawer is a block (rows under a header) or a
-- strip (two rows of buttons beside the tab). It holds:
--   * a header with the group and its size;
--   * Unit / Ground tabs over one grid of markers (the eight raid icons and
--     clear, in Blizzard's order): secure raidtarget and worldmarker buttons;
--   * Ready check, Role check and Pull (Blizzard's group countdown);
--   * Convert to raid / party and Everyone is assistant, for the leader;
--   * Leave group and Leave instance group, each on two clicks.
-- Markers are secure buttons, so they work in combat. The tab and the Unit /
-- Ground switches are secure click handlers when this client runs secure
-- snippets; otherwise they open and switch out of combat only. Buttons you
-- cannot use now are dimmed. Blizzard's manager is parked by the Cleaner
-- while the tools are on and comes back working when they are off.
-- The open drawer sits above unit frames and opens clear of the group frames
-- beside its tab. Escape closes it; so does a one-shot button (a check, the
-- pull, convert, leave) and, after a few seconds away from it, the mouse
-- (both can be turned off). Closing waits out combat, as the drawer holds
-- secure buttons. World markers, the checks, the group commands and the
-- leave buttons can each be left out.
local _, frames = ...
local engine = AuroEngine
local UnitFrame = engine.UnitFrame
local isSecret = engine.IsSecret

local ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local CLEAR = "Interface\\Buttons\\UI-GroupLoot-Pass-Up"
-- Blizzard's grid order: skull, cross, square, moon / triangle, diamond, circle, star.
local ICON_ORDER = { 8, 7, 6, 5, 4, 3, 2, 1 }
-- The world marker that draws each raid icon's symbol on the ground.
local WORLD_FOR_ICON = { [1] = 5, [2] = 6, [3] = 3, [4] = 2, [5] = 7, [6] = 1, [7] = 4, [8] = 8 }
local ICON_NAMES = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }
local COLUMNS = 5
local PAD, GAP, ROW, HEADER = 6, 2, 20, 14
local STRIP_PAD, STRIP_SPACE = 3, 6   -- the strip's edge, and the space between its parts
local TAB_WIDTH, TAB_HEIGHT = 56, 20
local DIM = 0.35
local IDLE = 6   -- seconds away from the open drawer before it closes on its own
-- Group frames the drawer opens clear of: AuroUI's and Blizzard's.
local BLOCKERS = { "AuroFramesParty", "AuroFramesRaid", "AuroFramesMainTank", "CompactPartyFrame",
    "CompactRaidFrameContainer", "PartyFrame" }
local INSTANCE = LE_PARTY_CATEGORY_INSTANCE

frames.raidToolsShows = {
    { value = "group", label = "In a group" },
    { value = "lead", label = "When you lead or assist" },
    { value = "always", label = "Always" },
}
frames.raidToolsStyles = {
    { value = "block", label = "Block" },
    { value = "strip", label = "Strip" },
}
-- The parts that can be left out: option key -> what the buttons need.
frames.raidToolsParts = { "world", "checks", "group", "leave" }
-- Aurochs: above the main tanks' row (which starts 210 down), not on it.
frames.raidToolsPosition = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 4, y = -184 }
-- Blizzard Classic and Modern: where Blizzard's raid manager tab hangs, just above
-- the party and raid it heads.
for _, name in ipairs({ "classic", "modern" }) do
    frames.layouts[name].raidTools = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 4, y = -123 }
end

local tools   -- the tab, once built

-- The client's calls ------------------------------------------------------------------------------

local function call(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

local function flag(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, value = pcall(fn, ...)
    return ok and not isSecret(value) and value == true
end

local function inRaid() return flag(IsInRaid) end
local function inGroup(category) return flag(IsInGroup, category) end
local function leader() return flag(UnitIsGroupLeader, "player") end
local function lead() return leader() or flag(UnitIsGroupAssistant, "player") end

-- Closes the open drawer, out of combat (it holds secure buttons).
function frames:CloseRaidTools()
    if not (tools and tools.drawer:IsShown()) or InCombatLockdown() then return false end
    tools.drawer:Hide()
    return true
end

-- After a one-shot button: closes the drawer when that is chosen.
local function done()
    if frames.db and frames.db.raidTools.autoClose then frames:CloseRaidTools() end
end

local party = type(C_PartyInfo) == "table" and C_PartyInfo or {}
local function countdownFn() return party.DoCountdown end
local function convertFn(toRaid)
    if toRaid then return party.ConvertToRaid end
    return party.ConvertToParty
end
local function leaveFn() return party.LeaveParty end

-- What the player may use now: markers need lead or assist in a raid
-- (anyone in a party, and world markers need a group); checks and the
-- countdown need lead or assist; converting and everyone-assist the leader.
function frames:RaidToolsPermissions()
    local raid, group, isLead = inRaid(), inGroup(), lead()
    return {
        markers = not raid or isLead,
        world = group and (not raid or isLead),
        checks = group and isLead,
        leader = group and leader(),
        assist = raid and leader(),
        leave = group,
    }
end

-- Buttons ----------------------------------------------------------------------------------------

local function styleText(text, size)
    UnitFrame:SetTextStyle(text, size, frames.db and frames.db.textStyle or "blizzard")
end

local function tooltip(button, title, text)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        local line = type(text) == "function" and text(self) or text
        if line then GameTooltip:AddLine(line, nil, nil, nil, true) end
        GameTooltip:Show()
        if tools then tools:SetAlpha(1) end
    end)
    button:SetScript("OnLeave", function(self)
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
        frames:UpdateRaidToolsFade()
    end)
end

local function highlight(button)
    local texture = button:CreateTexture(nil, "HIGHLIGHT")
    texture:SetAllPoints(button)
    texture:SetColorTexture(1, 1, 1, 0.15)
end

local function iconSkin(button, texture)
    engine.Skin:Flat(button, "surface", "border")
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
    button.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
    button.icon:SetTexture(texture)
    button.text = false
    highlight(button)
end

local function textSkin(button, label, fill)
    engine.Skin:Flat(button, fill or "control", "border")
    button.text = button:CreateFontString(nil, "OVERLAY")
    button.text:SetPoint("CENTER", button, "CENTER", 0, 0)
    styleText(button.text, 11)
    button.text:SetText(label)
    button.icon = false
    highlight(button)
end

-- A secure marker button. The world grid's clear button uses the action
-- type "worldmarker" ("world" is no action type).
local function markerButton(parent, kind, marker, action, rightAction)
    local button = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    -- Both: the template acts on the one ActionButtonUseKeyDown asks for.
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("type", kind)
    if kind == "raidtarget" then button:SetAttribute("unit", "target") end
    if marker then button:SetAttribute("marker", marker) end
    button:SetAttribute("action1", action)
    if rightAction then button:SetAttribute("action2", rightAction) end
    return button
end

local function plainButton(parent, onClick)
    local button = CreateFrame("Button", nil, parent)
    button.allowed, button.armed = true, false
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(self, mouse)
        if self.allowed == false then return end
        onClick(self, mouse)
    end)
    return button
end

-- Two clicks: the first arms it for three seconds.
local function armedButton(parent, label, run)
    local button = plainButton(parent, function(self)
        if self.armed then
            self.armed = nil
            self.text:SetText(self.short and self.shortLabel or self.label)
            run()
            done()
            return
        end
        local token = {}
        self.armed = token
        self.text:SetText(self.short and "Again?" or "Click again to leave")
        C_Timer.After(3, function()
            if self.armed == token then
                self.armed = nil
                self.text:SetText(self.short and self.shortLabel or self.label)
            end
        end)
    end)
    button.label = label
    textSkin(button, label)
    if button.text.SetTextColor then button.text:SetTextColor(engine.Skin:RGB("bad")) end
    return button
end

-- Secure snippets: the tab opens and closes the drawer; a Unit / Ground tab
-- shows its grid.
local TOGGLE = [=[
    local drawer = self:GetFrameRef("drawer")
    if drawer:IsShown() then drawer:Hide() else drawer:Show() end
]=]
local SWITCH = [=[
    self:GetFrameRef("hide"):Hide()
    self:GetFrameRef("show"):Show()
]=]

-- A click handler: secure when snippets run, else out of combat only.
local function handlerButton(parent, name, snippet, plain, secure)
    local button
    if secure then
        button = CreateFrame("Button", name, parent, "SecureHandlerClickTemplate")
        button:SetAttribute("_onclick", snippet)
    else
        button = CreateFrame("Button", name, parent)
        button:SetScript("OnClick", function(self)
            if not InCombatLockdown() then plain(self) end
        end)
    end
    button:RegisterForClicks("LeftButtonUp")
    return button
end

local function markerGrid(drawer, world)
    local grid = CreateFrame("Frame", nil, drawer)
    grid.buttons = {}
    for _, icon in ipairs(ICON_ORDER) do
        local button
        if world then
            button = markerButton(grid, "worldmarker", WORLD_FOR_ICON[icon], "set", "clear")
            tooltip(button, ICON_NAMES[icon] .. " world marker",
                "Left-click, then click the ground to place it. Right-click clears it.")
            button.need = "world"
        else
            button = markerButton(grid, "raidtarget", icon, "toggle")
            tooltip(button, ICON_NAMES[icon], "Put this marker on your target, or take it off.")
            button.need = "markers"
        end
        iconSkin(button, ICON .. icon)
        grid.buttons[#grid.buttons + 1] = button
    end
    local clear = markerButton(grid, world and "worldmarker" or "raidtarget", nil, "clear")
    iconSkin(clear, CLEAR)
    if world then
        tooltip(clear, "Clear world markers", "Removes every world marker.")
        clear.need = "world"
    else
        tooltip(clear, "Clear target marker", "Takes the marker off your target.")
        clear.need = "markers"
    end
    grid.buttons[#grid.buttons + 1] = clear
    return grid
end

local function toolButton(drawer, list, label, title, text, need, onClick)
    local button = plainButton(drawer, function(self, mouse)
        onClick(self, mouse)
        done()
    end)
    textSkin(button, label)
    tooltip(button, title, text)
    button.need, button.label, button.shortLabel = need, label, label
    button.part = list == drawer.tools and "checks" or "group"
    list[#list + 1] = button
    return button
end

local function build()
    local secure = engine:SecureSnippetsRun()
    local drawer
    local tab = handlerButton(UIParent, "AuroFramesRaidTools", TOGGLE,
        function() drawer:SetShown(not drawer:IsShown()) end, secure)
    tab.secure, tab.side, tab.active = secure, "RIGHT", false
    tab:SetClampedToScreen(true)
    engine.Appearance:SetOwner(tab, "AuroFrames")
    engine.Skin:Flat(tab, "surface", "border")
    tab.label = tab:CreateFontString(nil, "OVERLAY")
    -- A font before any text: the client refuses text on a font string without one.
    styleText(tab.label, 11)
    tab.label:SetText("Raid")
    -- The shared look: the label in the accent, as tool window titles, and
    -- the iron rim in the Aurochs theme.
    engine.Skin:Text(tab.label, "accent")
    engine.Theme:Rim(tab)
    tab.chevron = tab:CreateTexture(nil, "OVERLAY")
    tab.chevron:SetSize(12, 12)
    highlight(tab)
    tooltip(tab, "Raid tools", "Markers, ready and role checks, pull countdown, and group controls.")

    drawer = CreateFrame("Frame", "AuroFramesRaidToolsDrawer", tab)
    drawer:Hide()
    -- Above unit frames, so the open drawer is never half under them.
    drawer:SetFrameStrata("DIALOG")
    drawer:SetClampedToScreen(true)
    drawer.panel = CreateFrame("Frame", nil, drawer)
    drawer.panel:SetAllPoints(drawer)
    drawer.panel:SetFrameLevel(drawer:GetFrameLevel())
    engine.Skin:Flat(drawer.panel, "window", "border")
    engine.Theme:Rim(drawer.panel)
    if secure then tab:SetFrameRef("drawer", drawer) end
    tab.drawer = drawer
    drawer.title = drawer:CreateFontString(nil, "OVERLAY")
    styleText(drawer.title, 12)
    drawer.title:SetJustifyH("LEFT")
    drawer.count = drawer:CreateFontString(nil, "OVERLAY")
    styleText(drawer.count, 12)
    drawer.count:SetJustifyH("RIGHT")

    drawer.targets = markerGrid(drawer, false)
    -- Optional parts start as false (never read unset).
    drawer.world = type(PlaceRaidMarker) == "function" and markerGrid(drawer, true) or false
    drawer.unitTab, drawer.groundTab, drawer.convert, drawer.everyone = false, false, false, false
    local function tabFor(label, show, hide)
        local button = handlerButton(drawer, nil, SWITCH, function()
            hide:Hide()
            show:Show()
        end, secure)
        textSkin(button, label)
        if secure then
            button:SetFrameRef("show", show)
            button:SetFrameRef("hide", hide)
        end
        return button
    end
    if drawer.world then
        drawer.world:Hide()
        drawer.unitTab = tabFor("Unit", drawer.targets, drawer.world)
        drawer.groundTab = tabFor("Ground", drawer.world, drawer.targets)
        tooltip(drawer.unitTab, "Unit markers", "Markers on your target.")
        tooltip(drawer.groundTab, "World markers", "Markers on the ground.")
    end

    drawer.tools, drawer.leaderTools = {}, {}
    if type(DoReadyCheck) == "function" then
        toolButton(drawer, drawer.tools, "Ready", "Ready check", "Asks the group whether everyone is ready.",
            "checks", function() call(DoReadyCheck) end)
    end
    if type(InitiateRolePoll) == "function" then
        toolButton(drawer, drawer.tools, "Roles", "Role check", "Asks everyone to confirm their role.",
            "checks", function() call(InitiateRolePoll) end)
    end
    -- Blizzard's countdown, which the whole group sees. Without it, no button
    -- (question 3): a timer only AuroUI users see would mislead the rest.
    if type(countdownFn()) == "function" then
        toolButton(drawer, drawer.tools, "Pull", "Pull countdown", function()
            return "Left-click starts a " .. frames.db.raidTools.pull .. "-second countdown. Right-click cancels it."
        end, "checks", function(_, mouse)
            call(countdownFn(), mouse == "RightButton" and 0 or frames.db.raidTools.pull)
        end)
    end
    if type(convertFn(true)) == "function" or type(convertFn(false)) == "function" then
        drawer.convert = toolButton(drawer, drawer.leaderTools, "To raid", "Convert the group",
            "Turns your party into a raid, or a raid of five or fewer back into a party.", "leader",
            function() call(convertFn(not inRaid())) end)
    end
    if type(SetEveryoneIsAssistant) == "function" then
        drawer.everyone = toolButton(drawer, drawer.leaderTools, "All assist", "Everyone is assistant",
            "Makes everyone in the raid an assistant, or takes it back.", "assist",
            function() call(SetEveryoneIsAssistant, not flag(IsEveryoneAssistant)) end)
        drawer.everyone.shortLabel = "Assist"
    end
    drawer.leave = armedButton(drawer, "Leave group", function() call(leaveFn()) end)
    drawer.leave.need, drawer.leave.part, drawer.leave.shortLabel = "leave", "leave", "Leave"
    tooltip(drawer.leave, "Leave group", "Click twice to leave the group.")
    drawer.leaveInstance = armedButton(drawer, "Leave instance group", function() call(leaveFn(), INSTANCE) end)
    drawer.leaveInstance.need, drawer.leaveInstance.part = "leave", "leave"
    drawer.leaveInstance.shortLabel = "Leave inst."
    tooltip(drawer.leaveInstance, "Leave instance group", "Click twice to leave the instance group.")

    -- The chevron and the lit tab follow the drawer and grids, however they
    -- were opened (secure snippets too).
    local function changed() frames:UpdateRaidToolsTab() end
    for _, region in ipairs({ drawer, drawer.targets, drawer.world or nil }) do
        region:HookScript("OnShow", changed)
        region:HookScript("OnHide", changed)
    end
    -- A plain frame that follows the open drawer: Escape hides it (through
    -- UISpecialFrames), which closes the drawer; its clock closes the drawer
    -- once the mouse has been away for a while.
    local closer = CreateFrame("Frame", "AuroFramesRaidToolsCloser", UIParent)
    closer:Hide()
    closer.idle = 0
    closer:SetScript("OnHide", function() frames:CloseRaidTools() end)
    closer:SetScript("OnUpdate", function(self, elapsed)
        local cfg = frames.db and frames.db.raidTools
        local near = drawer:IsMouseOver() or tab:IsMouseOver()
        if near or InCombatLockdown() or not (cfg and cfg.autoClose) or engine.Layout:IsUnlocked() then
            self.idle = 0
            return
        end
        self.idle = self.idle + (tonumber(elapsed) or 0)
        if self.idle >= IDLE then frames:CloseRaidTools() end
    end)
    drawer:HookScript("OnShow", function()
        closer.idle = 0
        closer:Show()
        if not InCombatLockdown() then frames:AnchorRaidToolsDrawer() end
    end)
    drawer:HookScript("OnHide", function() closer:Hide() end)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "AuroFramesRaidToolsCloser") end
    drawer.closer = closer
    tools = tab
    frames.raidTools = tab
    return tab
end

-- Layout --------------------------------------------------------------------------------------

-- The side the drawer opens to: toward the screen's centre, or down from a
-- tab at the top middle.
function frames:RaidToolsSide(tab)
    local left, top = engine.SafeNumber(tab:GetLeft()), engine.SafeNumber(tab:GetTop())
    local width, height = engine.SafeNumber(UIParent:GetWidth()), engine.SafeNumber(UIParent:GetHeight())
    if not (left and top and width and height) then return "RIGHT" end
    local x, y = left + tab:GetWidth() / 2, top - tab:GetHeight() / 2
    if y > height * 0.75 and x > width / 3 and x < width * 2 / 3 then return "DOWN" end
    return x < width / 2 and "RIGHT" or "LEFT"
end

-- Blizzard's two rows (four markers, then four and clear), or one row.
local function layoutGrid(grid, size, oneRow)
    for i, button in ipairs(grid.buttons) do
        local row, column = 0, i - 1
        if not oneRow and i > 4 then row, column = 1, i - 5 end
        button:SetSize(size, size)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", grid, "TOPLEFT", column * (size + GAP), -row * (size + GAP))
    end
    if oneRow then
        grid:SetSize(#grid.buttons * size + (#grid.buttons - 1) * GAP, size)
    else
        grid:SetSize(COLUMNS * size + (COLUMNS - 1) * GAP, 2 * size + GAP)
    end
end

-- A row of buttons sharing the drawer's width; returns the next row's y.
local function layoutRow(drawer, list, inner, y)
    if #list == 0 then return y end
    local width = (inner - (#list - 1) * GAP) / #list
    for i, button in ipairs(list) do
        button:SetSize(width, ROW)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", drawer, "TOPLEFT", PAD + (i - 1) * (width + GAP), -y)
    end
    return y + ROW + GAP * 2
end

-- The buttons of a list whose part is chosen; the others are hidden.
local function chosen(list, cfg)
    local shown = {}
    for _, button in ipairs(list) do
        local on = cfg[button.part] ~= false
        if button ~= tools.drawer.leaveInstance then button:SetShown(on) end
        button.wanted = on
        if on then shown[#shown + 1] = button end
    end
    return shown
end

-- The block: a header, then rows under it.
local function layoutBlock(drawer, cfg, world)
    local size = cfg.size
    local inner = COLUMNS * size + (COLUMNS - 1) * GAP
    local y = PAD
    drawer.title:ClearAllPoints()
    drawer.title:SetPoint("TOPLEFT", drawer, "TOPLEFT", PAD, -y)
    drawer.count:ClearAllPoints()
    drawer.count:SetPoint("TOPRIGHT", drawer, "TOPRIGHT", -PAD, -y)
    y = y + HEADER + GAP * 2
    if world then y = layoutRow(drawer, { drawer.unitTab, drawer.groundTab }, inner, y) end
    for _, grid in ipairs({ drawer.targets, drawer.world or nil }) do
        layoutGrid(grid, size, false)
        grid:ClearAllPoints()
        grid:SetPoint("TOPLEFT", drawer, "TOPLEFT", PAD, -y)
    end
    y = y + 2 * size + GAP + GAP * 3
    y = layoutRow(drawer, chosen(drawer.tools, cfg), inner, y)
    y = layoutRow(drawer, chosen(drawer.leaderTools, cfg), inner, y)
    y = layoutRow(drawer, chosen({ drawer.leave }, cfg), inner, y)
    -- Kept while hidden, so the drawer never resizes in combat.
    y = layoutRow(drawer, chosen({ drawer.leaveInstance }, cfg), inner, y)
    drawer:SetSize(inner + 2 * PAD, y - GAP * 2 + PAD)
end

local function textWidth(button, least)
    local width = engine.SafeNumber(button.text:GetStringWidth()) or 30
    return math.max(least, math.ceil(width) + 10)
end

-- The strip's second row: the checks, group and leave buttons, stretched to
-- the drawer's width. The instance button takes its share only while it
-- shows. None of these are secure, so this also runs in combat.
local function layoutCommands(drawer, size)
    local row, widths, used = {}, {}, 0
    for _, list in ipairs({ drawer.tools, drawer.leaderTools, { drawer.leave, drawer.leaveInstance } }) do
        local first = true
        for _, button in ipairs(list) do
            if button.wanted and (button ~= drawer.leaveInstance or button:IsShown()) then
                local space = #row == 0 and 0 or first and STRIP_SPACE or GAP
                first = false
                row[#row + 1] = { button = button, space = space }
                widths[#row] = textWidth(button, size)
                used = used + space + widths[#row]
            end
        end
    end
    if #row == 0 then return end
    -- Whole units, so the borders stay sharp; the first buttons take the rest.
    local extra = drawer:GetWidth() - 2 * STRIP_PAD - used
    local each = math.floor(extra / #row)
    local rest = extra - each * #row
    local x = STRIP_PAD
    for i, item in ipairs(row) do
        local width = widths[i] + each + (i <= rest and 1 or 0)
        x = x + item.space
        item.button:SetSize(width, size)
        item.button:ClearAllPoints()
        item.button:SetPoint("TOPLEFT", drawer, "TOPLEFT", x, -(STRIP_PAD + size + GAP))
        x = x + width
    end
end

-- The strip: the markers over the other buttons, each row as tall as a marker.
local function layoutStrip(drawer, cfg, world)
    local size = cfg.size
    for _, grid in ipairs({ drawer.targets, drawer.world or nil }) do layoutGrid(grid, size, true) end
    local unit = world and textWidth(drawer.unitTab, size) or 0
    local ground = world and textWidth(drawer.groundTab, size) or 0
    local top = drawer.targets:GetWidth() + (world and unit + ground + 2 * GAP or 0)
    -- Room for every chosen button, the instance one too while it is hidden,
    -- so the drawer never resizes in combat.
    local bottom = 0
    for _, list in ipairs({ drawer.tools, drawer.leaderTools, { drawer.leave, drawer.leaveInstance } }) do
        for i, button in ipairs(chosen(list, cfg)) do
            bottom = bottom + (bottom == 0 and 0 or i == 1 and STRIP_SPACE or GAP) + textWidth(button, size)
        end
    end
    local inner = math.max(top, bottom)
    local x = STRIP_PAD
    if world then
        -- Unit and Ground take up the slack, so both rows end together.
        local slack = inner - top
        unit = unit + math.ceil(slack / 2)
        ground = ground + math.floor(slack / 2)
        for _, tab in ipairs({ { drawer.unitTab, unit }, { drawer.groundTab, ground } }) do
            tab[1]:SetSize(tab[2], size)
            tab[1]:ClearAllPoints()
            tab[1]:SetPoint("TOPLEFT", drawer, "TOPLEFT", x, -STRIP_PAD)
            x = x + tab[2] + GAP
        end
    end
    for _, grid in ipairs({ drawer.targets, drawer.world or nil }) do
        grid:ClearAllPoints()
        grid:SetPoint("TOPLEFT", drawer, "TOPLEFT", x, -STRIP_PAD)
    end
    drawer:SetSize(inner + 2 * STRIP_PAD, size + 2 * STRIP_PAD + (bottom > 0 and size + GAP or 0))
    layoutCommands(drawer, size)
end

-- Out of combat. Every part is kept, shown or not, so the drawer never
-- resizes in combat.
local function layoutDrawer(tab, cfg)
    local drawer = tab.drawer
    local strip = cfg.style == "strip"
    styleText(tab.label, 11)
    styleText(drawer.title, 12)
    styleText(drawer.count, 12)
    for _, button in ipairs(frames:RaidToolsButtons(tab)) do
        if button.text then
            styleText(button.text, 11)
            if not button.armed then
                button.text:SetText(strip and button.shortLabel or button.label)
            end
            button.short = strip
        end
    end
    -- The world grid: its Unit / Ground tabs, or none and the unit grid.
    local world = drawer.unitTab and cfg.world ~= false
    if drawer.unitTab then
        styleText(drawer.unitTab.text, 11)
        styleText(drawer.groundTab.text, 11)
        drawer.unitTab:SetShown(world)
        drawer.groundTab:SetShown(world)
        if not world then
            drawer.world:Hide()
            drawer.targets:Show()
        end
    end
    drawer.title:SetShown(not strip)
    drawer.count:SetShown(not strip)
    if strip then layoutStrip(drawer, cfg, world) else layoutBlock(drawer, cfg, world) end
    drawer.panel:SetShown(cfg.panel)

    tab:SetSize(TAB_WIDTH, TAB_HEIGHT)
    frames:AnchorRaidToolsDrawer()
end

-- A frame's edges in screen pixels, or nil while it is hidden or unplaced.
local function edges(frame)
    if type(frame) ~= "table" or type(frame.IsVisible) ~= "function" or not frame:IsVisible() then return nil end
    local safe = engine.SafeNumber
    local left, top = safe(frame:GetLeft()), safe(frame:GetTop())
    local width, height = safe(frame:GetWidth()), safe(frame:GetHeight())
    local scale = safe(frame:GetEffectiveScale()) or 1
    if not (left and top and width and height) then return nil end
    return left * scale, (left + width) * scale, top * scale, (top - height) * scale
end

-- How far past the tab's edge the drawer must sit to clear the group frames
-- it would cover, in the drawer's own units.
function frames:RaidToolsClearance(tab, side)
    local drawer = tab.drawer
    local left, right, top = edges(tab)
    if not left then return 0 end
    local scale = engine.SafeNumber(drawer:GetEffectiveScale()) or 1
    local width, height = drawer:GetWidth() * scale, drawer:GetHeight() * scale
    local shift = 0
    -- Twice: moving past one frame can land on the next.
    for _ = 1, 2 do
        for _, name in ipairs(BLOCKERS) do
            local bLeft, bRight, bTop, bBottom = edges(_G[name])
            if bLeft and bTop > top - height and bBottom < top then
                if side == "LEFT" then
                    local edge = left - shift * scale - 2 * scale
                    if bRight > edge - width and bLeft < edge then shift = math.max(shift, (left - bLeft) / scale) end
                else
                    local edge = right + shift * scale + 2 * scale
                    if bLeft < edge + width and bRight > edge then shift = math.max(shift, (bRight - right) / scale) end
                end
            end
        end
    end
    return math.floor(shift + 0.5)
end

-- Where the drawer hangs: toward the centre, clear of the group frames. Out of
-- combat only.
function frames:AnchorRaidToolsDrawer()
    local tab = tools
    if not tab or InCombatLockdown() then return end
    local drawer = tab.drawer
    local side = self:RaidToolsSide(tab)
    tab.side = side
    drawer:ClearAllPoints()
    -- Room for both iron rims when they show.
    local gap = engine.Theme:EdgesOn() and 4 or 2
    if side == "DOWN" then
        drawer:SetPoint("TOP", tab, "BOTTOM", 0, -gap)
    elseif side == "LEFT" then
        drawer:SetPoint("TOPRIGHT", tab, "TOPLEFT", -gap - self:RaidToolsClearance(tab, side), 0)
    else
        drawer:SetPoint("TOPLEFT", tab, "TOPRIGHT", gap + self:RaidToolsClearance(tab, side), 0)
    end
end

-- The chevron points the way the drawer opens, and back once it is open; the
-- chosen Unit / Ground tab is lit.
function frames:UpdateRaidToolsTab()
    local tab = tools
    if not tab then return end
    local drawer = tab.drawer
    local open = drawer:IsShown()
    local toward = tab.side == "LEFT" and "left" or "right"
    local back = toward == "left" and "right" or "left"
    tab.chevron:SetTexture(engine.Media.ICON_PATH .. "chevron_" .. (open and back or toward) .. ".tga")
    tab.chevron:ClearAllPoints()
    tab.label:ClearAllPoints()
    if tab.side == "LEFT" then
        tab.chevron:SetPoint("LEFT", tab, "LEFT", 3, 0)
        tab.label:SetPoint("LEFT", tab.chevron, "RIGHT", 2, 0)
    else
        tab.label:SetPoint("LEFT", tab, "LEFT", 6, 0)
        tab.chevron:SetPoint("RIGHT", tab, "RIGHT", -3, 0)
    end
    if tab.chevron.SetRotation then
        tab.chevron:SetRotation(tab.side == "DOWN" and (open and math.pi / 2 or -math.pi / 2) or 0)
    end
    if drawer.unitTab then
        local ground = drawer.world:IsShown()
        for button, lit in pairs({ [drawer.unitTab] = not ground, [drawer.groundTab] = ground }) do
            if button.text.SetTextColor then
                button.text:SetTextColor(engine.Skin:RGB(lit and "caution" or "muted"))
            end
        end
    end
    self:UpdateRaidToolsFade()
end

function frames:RaidToolsButtons(tab)
    local drawer = (tab or tools).drawer
    local list = {}
    for _, grid in ipairs({ drawer.targets, drawer.world or nil }) do
        for _, button in ipairs(grid.buttons) do list[#list + 1] = button end
    end
    for _, group in ipairs({ drawer.tools, drawer.leaderTools }) do
        for _, button in ipairs(group) do list[#list + 1] = button end
    end
    list[#list + 1] = drawer.leave
    list[#list + 1] = drawer.leaveInstance
    return list
end

-- The header, the convert label, the instance row and the dimmed buttons.
-- Plain textures and text only, so this also runs in combat.
function frames:UpdateRaidToolsPermissions()
    local tab = tools
    if not tab then return end
    local drawer = tab.drawer
    local unlocked = engine.Layout:IsUnlocked()
    local allowed = self:RaidToolsPermissions()
    for _, button in ipairs(self:RaidToolsButtons(tab)) do
        local ok = unlocked or allowed[button.need] and true or false
        button.allowed = ok
        button:SetAlpha(ok and 1 or DIM)
        if button.icon and button.icon.SetDesaturated then button.icon:SetDesaturated(not ok) end
    end
    local raid = inRaid()
    local members = type(GetNumGroupMembers) == "function" and engine.SafeNumber(GetNumGroupMembers()) or 0
    drawer.title:SetText(raid and "Raid" or inGroup() and "Party" or "Group")
    drawer.count:SetText((members or 0) .. "/" .. (raid and 40 or 5))
    if drawer.convert then
        local label = raid and "To party" or "To raid"
        drawer.convert.label, drawer.convert.shortLabel = label, label
        drawer.convert.text:SetText(label)
    end
    drawer.leaveInstance:SetShown(drawer.leaveInstance.wanted ~= false and INSTANCE ~= nil and inGroup(INSTANCE))
    local cfg = self.db and self.db.raidTools
    if cfg and cfg.style == "strip" then layoutCommands(drawer, cfg.size) end
    self:UpdateRaidToolsFade()
end

-- The tab fades out of combat when chosen, unless open, hovered or unlocked.
function frames:UpdateRaidToolsFade()
    local tab = tools
    if not tab then return end
    local cfg = self.db and self.db.raidTools
    local hovered = tab.IsMouseOver and tab:IsMouseOver() and true or false
    local fade = cfg and cfg.fade and not engine.Layout:IsUnlocked() and not InCombatLockdown()
        and not tab.drawer:IsShown() and not hovered
    tab:SetAlpha(fade and 0.3 or 1)
end

-- The visibility driver: "group" follows the group in combat too; "lead" is
-- decided out of combat, when the leader or assistants change.
function frames:RaidToolsDriver(cfg)
    if engine.Layout:IsUnlocked() or cfg.show == "always" then return "show" end
    if cfg.show == "lead" and not lead() then return "hide" end
    return "[group] show; hide"
end

function frames:RaidToolsShown(db)
    return db.raidTools.enabled == true
end

function frames:PlaceRaidTools(db)
    if tools and tools.active then
        self:Position(tools, db.positions.raidTools)
        layoutDrawer(tools, db.raidTools)
        self:UpdateRaidToolsTab()
    end
end

-- Brings the tools in line with db. shown: the module is on. Out of combat.
function frames:ApplyRaidTools(db, shown)
    local cfg = db.raidTools
    local own = shown and self:RaidToolsShown(db)
    if own then
        local tab = tools or build()
        tab.active = true
        tab:SetSize(TAB_WIDTH, TAB_HEIGHT)
        self:Position(tab, db.positions.raidTools)
        layoutDrawer(tab, cfg)
        RegisterStateDriver(tab, "visibility", self:RaidToolsDriver(cfg))
        self:UpdateRaidToolsTab()
        self:UpdateRaidToolsPermissions()
    elseif tools and tools.active then
        tools.active = false
        UnregisterStateDriver(tools, "visibility")
        tools.drawer:Hide()
        tools:Hide()
    end
    local handle = self.handle
    if handle then
        if own and cfg.hideBlizzard then handle:HideBlizzard("raidManager") else handle:RestoreBlizzard("raidManager") end
    end
end

-- Events ---------------------------------------------------------------------------------------

local watcher = CreateFrame("Frame")
frames.raidToolsWatcher = watcher
for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_ENTERING_WORLD",
    "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do
    watcher:RegisterEvent(event)
end
watcher:SetScript("OnEvent", function()
    if not (tools and tools.active and frames.db) then return end
    frames:UpdateRaidToolsPermissions()
    if frames.db.raidTools.show == "lead" then
        engine:WhenSafe("AuroFrames:raidTools", function()
            if tools.active then RegisterStateDriver(tools, "visibility", frames:RaidToolsDriver(frames.db.raidTools)) end
        end)
    end
end)

-- The layout editor shows the tab wherever it is, with every button lit.
engine:On("LayoutUnlocked", function()
    if not (tools and tools.active and frames.db) then return end
    RegisterStateDriver(tools, "visibility", frames:RaidToolsDriver(frames.db.raidTools))
    frames:UpdateRaidToolsPermissions()
end)
