-- AuroMeter: settings, repair, visibility, events, commands and module
-- registration (/auro meter). Data.lua reads the client, Window.lua draws
-- the meter (and the optional second window), Menu.lua its menu, Breakdown.lua the spell panel,
-- Report.lua posts to chat.
local addonName, meter = ...
local engine = AuroEngine
local db, handle

-- min, max; whole numbers except the opacity.
local LIMITS = {
    rows = { 1, meter.MAX_ROWS }, width = { meter.MIN_WIDTH, meter.MAX_WIDTH }, barHeight = { 12, 32 },
    spacing = { 0, 6 }, fontSize = { 8, 16 }, threatWarning = { 0, 100 }, reportLines = { 1, meter.MAX_REPORT_LINES },
}
local COMBAT_LINGER = 8

meter.VISIBILITY = {
    { value = "always", label = "Always" },
    { value = "group", label = "In a group" },
    { value = "instance", label = "In instances" },
    { value = "combat", label = "In combat" },
}
local SEGMENT_CHOICES = { { value = "current", label = "Current fight" }, { value = "overall", label = "Overall" } }

-- Defaults; the position is one position table.
local defaults = {
    hideBlizzard = true, mode = "damage", segment = "current", visibility = "always",
    rows = 5, width = 380, barHeight = 12, spacing = 1, fontSize = 12, backgroundAlpha = 0.6,
    showRank = true, perSecond = true, showPercent = false, showIcons = true, pinPlayer = true,
    threatWarning = 90, reportLines = 5, reportChannel = "auto",
    position = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 4, y = -4 },
    -- The second window: off, Healing, its own spot.
    second = false, secondMode = "healing", secondSegment = "current",
    secondPosition = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 4, y = -94 },
}
meter.defaults = defaults

-- The meter's spot by layout. Modern: the top left corner, where Blizzard's
-- own damage meter sits in its Modern layout. Classic puts the player and
-- target frames in that corner, so there it sits at the left edge under the
-- party, clear of the unit frames and above the chat's button column.
local positions = {
    aurochs = defaults.position,
    classic = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 4, y = -605 },
    modern = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 5, y = -5 },
}

-- The second window's spot: under the meter in Aurochs and Modern (the
-- default window is 86 high), beside it in Classic, where the chat is below.
local secondPositions = {
    aurochs = defaults.secondPosition,
    classic = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 388, y = -605 },
    modern = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 5, y = -95 },
}

local function say(text) print("AuroMeter: " .. text) end
meter.Say = say

-- Repair ----------------------------------------------------------------------------------------

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, inner in pairs(value) do result[key] = copy(inner) end
    return result
end

local function oneOf(list, value)
    for _, choice in ipairs(list) do
        if choice.value == value then return true end
    end
    return false
end

local function repair(saved)
    local fixed = {}
    local function restore(key)
        saved[key] = copy(defaults[key])
        fixed[#fixed + 1] = key
    end
    for key, range in pairs(LIMITS) do
        local value = saved[key]
        if type(value) ~= "number" or value ~= value or value < range[1] or value > range[2] or value % 1 ~= 0 then
            restore(key)
        end
    end
    local alpha = saved.backgroundAlpha
    if type(alpha) ~= "number" or alpha ~= alpha or alpha < 0 or alpha > 1 then restore("backgroundAlpha") end
    for key, value in pairs(defaults) do
        if type(value) == "boolean" and type(saved[key]) ~= "boolean" then restore(key) end
    end
    if not meter:ModeById(saved.mode) then restore("mode") end
    if not meter.SEGMENTS[saved.segment] then restore("segment") end
    if not meter:ModeById(saved.secondMode) then restore("secondMode") end
    if not meter.SEGMENTS[saved.secondSegment] then restore("secondSegment") end
    if not oneOf(meter.VISIBILITY, saved.visibility) then restore("visibility") end
    if not oneOf(meter.CHANNELS, saved.reportChannel) then restore("reportChannel") end
    if not engine.Layout:IsValidPosition(saved.position) then restore("position") end
    if not engine.Layout:IsValidPosition(saved.secondPosition) then restore("secondPosition") end
    if #fixed > 0 then
        engine.Log:Warn(addonName, "settings.repair", "Restored defaults for damaged settings: "
            .. table.concat(fixed, ", ") .. ".")
    end
    return fixed
end
meter.Repair = function(_, saved) return repair(saved) end

-- Visibility (MTR-05) ----------------------------------------------------------------------------

local function inInstance()
    local check = rawget(_G, "IsInInstance")
    if type(check) ~= "function" then return true end
    local ok, inside, kind = pcall(check)
    return ok and inside == true and kind ~= "none"
end

function meter:ShouldShow()
    if not self.active then return false end
    if self.unlocked then return true end
    if self.hidden then return false end
    local visibility = db.visibility
    if visibility == "group" then return meter.InGroup() or meter.InRaid() end
    if visibility == "instance" then return inInstance() end
    if visibility == "combat" then return self.inCombat or self.linger ~= nil or meter.InCombat() end
    return true
end

-- The second window shows when the meter does and it is turned on.
function meter:UpdateVisibility()
    local frame = self.frame
    if not frame then return end
    local show = self:ShouldShow()
    for _, window in ipairs({ meter, meter.second }) do
        local shown = show and (window == meter or db.second == true)
        if window.frame and shown ~= window.frame:IsShown() then
            window.frame:SetShown(shown)
            if shown then window:Refresh() end
        end
    end
end

-- Applying --------------------------------------------------------------------------------------

local function applyNative()
    if meter.active and db.hideBlizzard then
        handle:HideBlizzard("damageMeter")
    else
        handle:RestoreBlizzard("damageMeter")
    end
end

-- Built the first time it is turned on; hidden (its frame kept) when off.
local function applySecond(show)
    local second = meter.second
    if not db.second then
        if second.frame then second.frame:Hide() end
        return
    end
    second:CreateWindow()
    second:Layout()
    second:PlaceWindow()
    second.frame:SetShown(show)
    if show then
        second:Refresh()
        second:Tick()
    end
end

-- Turns the meter on or off; with no argument, applies changed settings.
function meter:Apply(on)
    if on ~= nil then self.active = on and true or false end
    if not self.active then
        self:SetUnlocked(false)
        self:HideBreakdown()
        if self.frame then self.frame:Hide() end
        if self.second.frame then self.second.frame:Hide() end
        self.linger = nil
        return
    end
    self:CreateWindow()
    self:Layout()
    self:PlaceWindow()
    applyNative()
    local show = self:ShouldShow()
    self.frame:SetShown(show)
    if show then
        self:Refresh()
        self:Tick()
    end
    applySecond(show)
end

local function apply() if meter.active then meter:Apply() end end

-- Commands --------------------------------------------------------------------------------------

local function active()
    if meter.active then return true end
    say("turn AuroMeter on first.")
    return false
end

local function toggleWindow()
    meter.hidden = not meter.hidden or nil
    meter:UpdateVisibility()
    if meter.hidden then
        say("hidden until you show it again (/auro meter toggle).")
    elseif not meter.frame:IsShown() then
        say("shown when its Show setting allows.")
    end
end
meter.ToggleWindow = toggleWindow

local function reset()
    local meterApi = rawget(_G, "C_DamageMeter")
    if type(meterApi) ~= "table" or type(meterApi.ResetAllCombatSessions) ~= "function" then
        return say("this client cannot reset the meter.")
    end
    if not pcall(meterApi.ResetAllCombatSessions) then return say("could not reset the meter.") end
    meter.history, meter.offset = nil, 0
    meter.second.history, meter.second.offset = nil, 0
    say("meter data reset.")
    meter:QueueRefresh()
end
meter.Reset = reset

local function modeList()
    local ids = {}
    for _, mode in ipairs(meter:AvailableModes()) do ids[#ids + 1] = mode.id end
    return table.concat(ids, ", ")
end

local function modeCommand(argument)
    if argument == "" then return say("display: " .. meter:Mode().label .. ". Choose: " .. modeList() .. ".") end
    local mode = meter:FindMode(argument)
    if not mode then return say("unknown display: " .. argument .. ". Choose: " .. modeList() .. ".") end
    meter:SetMode(mode.id)
    say("display: " .. mode.label .. ".")
end

local function segmentCommand(argument)
    argument = argument:lower()
    if argument == "" then
        meter:SetSegment((meter.history or db.segment ~= "overall") and "overall" or "current")
    elseif meter.SEGMENTS[argument] then
        meter:SetSegment(argument)
    elseif argument == "next" or argument == "older" then
        meter:StepSegment(1)
    elseif argument == "previous" or argument == "prev" or argument == "newer" then
        meter:StepSegment(-1)
    else
        return say("unknown segment: " .. argument .. ". Choose: current, overall, next, previous.")
    end
    say("segment: " .. meter:SegmentLabel() .. ".")
end

local function setUnlocked(on)
    meter:SetUnlocked(on)
    meter:UpdateVisibility()
    say(on and "unlocked: drag the header to move the meter and the corner to resize it, then /auro meter lock."
        or "locked.")
end
meter.Unlock = setUnlocked

local function resetPosition()
    db.position = copy(engine.Layout:ResolveDefault(positions))
    db.secondPosition = copy(engine.Layout:ResolveDefault(secondPositions))
    meter:PlaceWindow()
    meter.second:PlaceWindow()
    say("the meter is back in its default spot.")
end

local function secondCommand()
    local ok, problem = engine:SetOption(addonName, "second", not db.second)
    if not ok then return say(problem) end
    say(db.second and "second window on." or "second window off.")
end
meter.ToggleSecond = secondCommand

local function onCommand(rest)
    local command, argument = rest:match("^(%S*)%s*(.-)%s*$")
    command = (command or ""):lower()
    if command == "enable" or command == "disable" then
        handle:SetEnabled(command == "enable")
    elseif command == "" or command == "toggle" then
        if active() then toggleWindow() end
    elseif command == "mode" then
        if active() then modeCommand(argument) end
    elseif command == "segment" then
        if active() then segmentCommand(argument) end
    elseif command == "reset" then
        reset()
    elseif command == "report" then
        if active() then meter:Report(argument) end
    elseif command == "unlock" or command == "lock" then
        if active() then setUnlocked(command == "unlock") end
    elseif command == "position" then
        resetPosition()
    elseif command == "second" then
        if active() then secondCommand() end
    else
        say("use /auro meter [toggle], mode <display>, segment [current|overall|next|previous], reset, "
            .. "report [count] [channel], unlock, lock, position, second, enable or disable.")
    end
end

-- Settings --------------------------------------------------------------------------------------

local function setting(entry)
    entry.apply = entry.apply or apply
    return entry
end

local function range(key, label, description)
    return setting({ type = "range", key = key, label = label, min = LIMITS[key][1], max = LIMITS[key][2],
        step = key == "threatWarning" and 5 or 1, description = description })
end

local function modeChoices()
    local list = {}
    for _, mode in ipairs(meter:AvailableModes()) do list[#list + 1] = { value = mode.id, label = mode.label } end
    return list
end

-- Sections follow the settings rules (dev/tests/menus.lua): General, the meter's own parts, then Size and layout.
local settings = {
    { type = "header", label = "General" },
    setting({ type = "toggle", key = "hideBlizzard", label = "Hide Blizzard's meter",
      description = "Hides Blizzard's meter windows while AuroMeter is on. Its data keeps recording. "
          .. "Waits for combat to end." }),
    setting({ type = "select", key = "visibility", label = "Show", choices = meter.VISIBILITY,
      description = "When the meter shows. In combat keeps it up for a few seconds afterwards." }),
    setting({ type = "select", key = "mode", label = "Display", choices = modeChoices,
      apply = function() if meter.active then meter:HideBreakdown(); meter.Changed() end end,
      description = "Click or wheel the meter's header to switch." }),
    setting({ type = "select", key = "segment", label = "Segment", choices = SEGMENT_CHOICES,
      apply = function()
          meter.history = nil
          if meter.active then meter.Changed() end
      end,
      description = "Click the segment in the header to browse past fights too." }),
    { type = "header", label = "Second window" },
    setting({ type = "toggle", key = "second", label = "Show a second window",
      description = "A second meter with its own display and segment, such as healing beside damage. "
          .. "It shows with the meter, looks the same and has its own spot in the layout editor." }),
    setting({ type = "select", key = "secondMode", label = "Second display", choices = modeChoices,
      disabled = function() return not db.second end, disabledReason = "turn on the second window first.",
      apply = function()
          if meter.active then meter:HideBreakdown(meter.second); meter.Changed(meter.second) end
      end,
      description = "Click or wheel the second window's header to switch." }),
    setting({ type = "select", key = "secondSegment", label = "Second segment", choices = SEGMENT_CHOICES,
      disabled = function() return not db.second end, disabledReason = "turn on the second window first.",
      apply = function()
          meter.second.history = nil
          if meter.active then meter.Changed(meter.second) end
      end,
      description = "Click the segment in its header to browse past fights too." }),
    { type = "header", label = "Bars" },
    setting({ type = "toggle", key = "perSecond", label = "Per-second values",
      description = "Adds DPS or HPS after the total. Not for counts such as interrupts." }),
    setting({ type = "toggle", key = "showPercent", label = "Share of the total",
      description = "Shown while values are readable (out of combat)." }),
    setting({ type = "toggle", key = "showRank", label = "Rank numbers",
      description = "Each bar starts with its place: 1, 2, 3 and so on." }),
    setting({ type = "toggle", key = "showIcons", label = "Specialization icons",
      description = "Each bar starts with the player's specialization icon." }),
    setting({ type = "toggle", key = "pinPlayer", label = "Always show yourself",
      description = "When you are below the shown bars, your bar takes the last one." }),
    range("threatWarning", "Warn at threat %",
        "Your threat turns red at this share of the pull threshold, unless you are tanking. 0 turns it off."),
    { type = "header", label = "Reports and data" },
    setting({ type = "select", key = "reportChannel", label = "Report to", choices = meter.CHANNELS,
      apply = function() end,
      description = "Group (auto) uses instance, raid or party chat, and prints only for you when solo." }),
    setting({ type = "range", key = "reportLines", label = "Report lines", min = LIMITS.reportLines[1],
      max = LIMITS.reportLines[2], step = 1, apply = function() end,
      description = "How many players a report lists." }),
    { type = "button", label = "Reset meter data", confirm = true, action = reset,
      description = "Clears the client's recorded fights, for every meter. Settings and position stay." },
    { type = "header", label = "Size and layout" },
    range("rows", "Bars", "How many bars the window shows; it grows to fit."),
    range("width", "Width", "The window's width."),
    range("barHeight", "Bar height", "The height of each bar."),
    range("spacing", "Bar spacing", "The gap between bars."),
    range("fontSize", "Font size", "Names and values on the bars and the header."),
    setting({ type = "range", key = "backgroundAlpha", label = "Background opacity", min = 0, max = 1, step = 0.05,
      description = "How solid the window's background is. 0 hides it." }),
}

-- Module ----------------------------------------------------------------------------------------

-- Whether the meter, or the second window while it is on, shows threat
-- (true) or a meter display (false).
local function showing(threat)
    if (meter:Mode().threat == true) == threat then return true end
    return db.second == true and (meter.second:Mode().threat == true) == threat
end

local function registerEvents()
    for _, event in ipairs({ "DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_CURRENT_SESSION_UPDATED",
        "DAMAGE_METER_RESET" }) do
        handle:RegisterEvent(event, function()
            if event == "DAMAGE_METER_RESET" then
                meter.history, meter.offset = nil, 0
                meter.second.history, meter.second.offset = nil, 0
            end
            if showing(false) then meter:QueueRefresh() end
        end)
    end
    for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE" }) do
        handle:RegisterEvent(event, function()
            if showing(true) then meter:QueueRefresh() end
        end)
    end
    handle:RegisterUnitEvent("UNIT_TARGET", { "target" }, function()
        if showing(true) then meter:QueueRefresh() end
    end)
    for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
        handle:RegisterEvent(event, function()
            meter:UpdateVisibility()
            meter:QueueRefresh()
        end)
    end
    handle:RegisterEvent("PLAYER_REGEN_DISABLED", function()
        meter.inCombat, meter.linger = true, nil
        meter:UpdateVisibility()
        meter:Tick()
        if meter.second.frame then meter.second:Tick() end
    end)
    handle:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        meter.inCombat = nil
        meter:QueueRefresh()
        if db.visibility ~= "combat" then return end
        local token = {}
        meter.linger = token
        handle:After(COMBAT_LINGER, function()
            if meter.linger ~= token then return end
            meter.linger = nil
            meter:UpdateVisibility()
        end)
    end)
end

engine:On("MediaChanged", function()
    if not meter.active then return end
    meter:Layout()
    if meter.second.frame then meter.second:Layout() end
end)

handle = engine:RegisterModule(addonName, {
    title = "Damage Meter",
    minApi = 1,
    version = 1,
    enabledByDefault = false,
    appearance = true,
    defaults = defaults,
    category = "Combat",
    command = "meter",
    description = "Damage, healing, threat and more from the client's own meter, with reports.",
    settings = settings,
    readability = {
        compact = { fontSize = 11 }, comfortable = { fontSize = 12 },
        summary = { compact = "text 11", comfortable = "text 12" },
    },
    conflicts = { "Details", "Skada", "Recount" },
    about = "A damage, healing and threat meter over the client's own meter data.",
    controls = {
        { label = function() return meter.hidden and "Show meter" or "Hide meter" end,
          action = function() if active() then toggleWindow() end end },
        { label = function() return "Report" end, action = function() if active() then meter:Report("") end end,
          description = "Posts the shown display, out of combat. Also shift-click the header, or "
              .. "/auro meter report [count] [channel]." },
    },
    selfTest = function(add)
        if not meter.frame then return add("fail", "The meter window was not built.") end
        if rawget(_G, "C_DamageMeter") then add("pass", "The client's meter data is available.")
        else add("warn", "The client has no meter data (C_DamageMeter), so the window stays empty.") end
        if meter.hidden then add("warn", "The meter window is hidden.") end
        if meter.frame:IsShown() and (meter.listSize or 0) > 0 and meter.rows[1] and not meter.rows[1]:IsShown() then
            add("fail", "The meter has data but shows no bars.")
        end
    end,
    setup = function(saved)
        repair(saved)
        db = saved
        meter.db, meter.handle = saved, handle
        engine.Layout:Register(addonName, "window", {
            label = "Meter",
            default = positions,
            get = function() return db.position end,
            size = function() return db.width, meter.WindowHeight(db) end,
            isActive = function() return meter.active == true end,
            isOpen = function() return meter.frame ~= nil and meter.frame:IsShown() end,
            apply = function() meter:PlaceWindow() end,
        })
        engine.Layout:Register(addonName, "second", {
            label = "Meter (second window)",
            default = secondPositions,
            get = function() return db.secondPosition end,
            size = function() return db.width, meter.WindowHeight(db) end,
            isActive = function() return meter.active == true and db.second == true end,
            isOpen = function() return meter.second.frame ~= nil and meter.second.frame:IsShown() end,
            apply = function() meter.second:PlaceWindow() end,
        })
    end,
    onEnable = function()
        meter.inCombat = meter.InCombat() or nil
        meter.history, meter.offset, meter.hidden = nil, 0, nil
        meter.second.history, meter.second.offset = nil, 0
        registerEvents()
        meter:Apply(true)
    end,
    onDisable = function()
        meter:Apply(false)
    end,
    onProfile = function(saved)
        repair(saved)
        db = saved
        meter.db = saved
        meter.history, meter.offset = nil, 0
        meter.second.history, meter.second.offset = nil, 0
        if meter.active then meter:Apply() end
    end,
    onCommand = onCommand,
})
