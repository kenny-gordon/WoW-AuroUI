-- Reports (MTR-06): the top lines of the shown display, to chat. "Group
-- (auto)" uses instance, raid or party chat and prints only for you when
-- solo, instead of posting to /say. Only readable values are reported.
local _, meter = ...
local engine = AuroEngine
local SafeString = engine.SafeString

meter.CHANNELS = {
    { value = "auto", label = "Group (auto)" },
    { value = "self", label = "Only me" },
    { value = "say", label = "Say" },
    { value = "party", label = "Party" },
    { value = "raid", label = "Raid" },
    { value = "instance", label = "Instance" },
    { value = "guild", label = "Guild" },
    { value = "officer", label = "Officer" },
}
local CHAT = { say = "SAY", party = "PARTY", raid = "RAID", instance = "INSTANCE_CHAT", guild = "GUILD",
    officer = "OFFICER" }
meter.MAX_REPORT_LINES = 14

local function inCategory(category)
    local isInGroup = rawget(_G, "IsInGroup")
    return type(isInGroup) == "function" and isInGroup(category) and true or false
end

local function instanceGroup()
    local home, instance = rawget(_G, "LE_PARTY_CATEGORY_HOME"), rawget(_G, "LE_PARTY_CATEGORY_INSTANCE")
    return home ~= nil and instance ~= nil and inCategory(instance) and not inCategory(home)
end

-- The chat type ("self" prints locally), or nil and why not.
function meter:ResolveChannel(channel)
    channel = channel or self.db.reportChannel
    local raid, group = meter.InRaid(), meter.InGroup()
    if channel == "auto" then
        if instanceGroup() then return "INSTANCE_CHAT" end
        if raid then return "RAID" end
        if group then return "PARTY" end
        return "self"
    end
    if channel == "self" then return "self" end
    if channel == "whisper" then return "WHISPER" end
    if channel == "instance" and not instanceGroup() then return nil, "You are not in an instance group." end
    if channel == "party" and not group then return nil, "You are not in a group." end
    if channel == "party" and raid then return nil, "You are in a raid: report to raid." end
    if channel == "raid" and not raid then return nil, "You are not in a raid." end
    local isInGuild = rawget(_G, "IsInGuild")
    if (channel == "guild" or channel == "officer") and type(isInGuild) == "function" and not isInGuild() then
        return nil, "You are not in a guild."
    end
    return CHAT[channel]
end

-- "[count] [channel]" in any order; whisper takes a name, quoted when it
-- has spaces. Returns count, channel, target, or a problem fourth.
function meter.ParseReport(rest)
    local words, remaining = {}, SafeString(rest, "")
    while true do
        remaining = remaining:match("^%s*(.*)$")
        if remaining == "" then break end
        local word, tail, quoted
        if remaining:sub(1, 1) == '"' then
            word, tail = remaining:match('^"([^"]*)"(.*)$')
            if not word then return nil, nil, nil, "Close the quoted player name." end
            if tail ~= "" and not tail:match("^%s") then
                return nil, nil, nil, "Separate the quoted player name from the rest."
            end
            quoted = true
        else
            word, tail = remaining:match("^(%S+)(.*)$")
        end
        words[#words + 1] = { value = word, quoted = quoted }
        remaining = tail
    end
    local count, channel, target
    local i = 1
    while i <= #words do
        local word = words[i].value
        if words[i].quoted then return nil, nil, nil, "A quoted name must follow whisper." end
        local lower, number = word:lower(), tonumber(word)
        if number then
            if number ~= number or number == math.huge or number == -math.huge then
                return nil, nil, nil, "The report count must be a number."
            end
            if count then return nil, nil, nil, "Give the report count once." end
            count = number
        elseif lower == "whisper" or lower == "w" then
            if channel then return nil, nil, nil, "Give one report channel." end
            channel, target = "whisper", words[i + 1] and words[i + 1].value
            if not target or not target:match("%S") then return nil, nil, nil, "Name a player to whisper." end
            i = i + 1
        elseif CHAT[lower] or lower == "self" or lower == "auto" then
            if channel then return nil, nil, nil, "Give one report channel." end
            channel = lower
        else
            return nil, nil, nil, "Unknown report channel: " .. word .. "."
        end
        i = i + 1
    end
    return count, channel, target
end

-- The heading and up to count lines, from readable values only.
-- window: which window's display and segment (default the main one).
function meter:BuildReport(count, window)
    window = window or meter
    local mode = window:Mode()
    local entries, reason, info = window:Read(mode)
    if not entries or #entries == 0 then return nil, reason or "Nothing to report." end
    info = info or {}
    local heading = "AuroMeter: " .. mode.label
    if mode.threat then
        if info.target then heading = heading .. " on " .. info.target end
    else
        local time = meter.FormatTime(info.duration)
        heading = heading .. " (" .. window:SegmentLabel() .. (time and (", " .. time) or "") .. ")"
    end
    local lines = { heading }
    for i = 1, math.min(count, #entries) do
        local entry = entries[i]
        local name, amount = SafeString(entry.name), self:ReadableAmount(entry, mode, info)
        if not name or not amount then return nil, "Values are restricted right now; report again after combat." end
        lines[#lines + 1] = string.format("%d. %s %s", entry.rank or i, meter.StripRealm(name), amount)
    end
    return lines
end

function meter:Report(rest, window)
    local count, channel, target, problem = meter.ParseReport(rest)
    if problem then return meter.Say(problem) end
    count = math.max(1, math.min(meter.MAX_REPORT_LINES, math.floor(count or self.db.reportLines)))
    local chatType, why = self:ResolveChannel(channel)
    if not chatType then return meter.Say(why) end
    local lines, reason = self:BuildReport(count, window)
    if not lines then return meter.Say(reason) end
    if chatType == "self" then
        for _, text in ipairs(lines) do print(text) end
        return true
    end
    local chatInfo = rawget(_G, "C_ChatInfo")
    local send = type(chatInfo) == "table" and chatInfo.SendChatMessage or rawget(_G, "SendChatMessage")
    if type(send) ~= "function" then return meter.Say("This client cannot send chat messages.") end
    for _, text in ipairs(lines) do
        if not pcall(send, text, chatType, nil, target) then return meter.Say("Could not send the report.") end
    end
    return true
end
