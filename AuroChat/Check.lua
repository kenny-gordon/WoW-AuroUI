-- AuroChat's self-check that lines still arrive. Blizzard can drop a line
-- without an error when a message filter hands it something unexpected, as
-- AuroChat's short channel names once did to General and Trade. So now and
-- then, just after a message, this looks for it in the windows that should
-- show it, by the line ID in the sender's link. It only reads Blizzard's
-- windows. The result goes to the self-checks (/auro report code).
local addonName, chat = ...
local engine = AuroEngine
local IsSecret, SafeNumber = engine.IsSecret, engine.SafeNumber
local isString = chat.IsString

-- MISSES lines in a row must be missing before it counts as a failure; after
-- a line that showed, the next look at that kind waits REST seconds.
local LINES, MISSES, REST = 80, 3, 60
chat.SHOWN_EVENTS = { "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_GUILD", "CHAT_MSG_PARTY",
    "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_INSTANCE_CHAT",
    "CHAT_MSG_INSTANCE_CHAT_LEADER" }
local misses, restUntil = {}, {}

-- Whether a window is set to show the event (and, for a channel, that
-- channel: by its zone channel number or its name, as Blizzard decides).
local function expects(frame, event, channel, zone)
    local ok, registered = chat.Try(frame, "IsEventRegistered", event)
    if not ok or registered ~= true then return false end
    if event ~= "CHAT_MSG_CHANNEL" then return true end
    if not isString(channel) or type(frame.channelList) ~= "table" then return false end
    local zones = type(frame.zoneChannelList) == "table" and frame.zoneChannelList or {}
    for index, name in pairs(frame.channelList) do
        if zone > 0 and SafeNumber(zones[index]) == zone then return true end
        if isString(name) and name:upper() == channel:upper() then return true end
    end
    return false
end

-- true when a window holds the line, false when none does, nil when that
-- cannot be told (a window holds restricted lines).
local function isShown(frames, id)
    local unsure = false
    for _, frame in ipairs(frames) do
        local lines = chat.ReadLines(frame, LINES)
        for i = #lines, 1, -1 do
            if lines[i].text:find(id, 1, true) then return true end
        end
        local ok, count = chat.Try(frame, "GetNumMessages")
        count = ok and SafeNumber(count) or nil
        if not count or #lines < math.min(count, LINES) then unsure = true end
    end
    if unsure then return nil end
    return false
end

local function onMessage(event, _, author, _, _, _, _, zone, _, channel, _, lineID, ...)
    local hidden = select(5, ...)
    if (restUntil[event] or 0) > GetTime() or not isString(author) or IsSecret(lineID) or IsSecret(hidden)
        or IsSecret(channel) or type(lineID) ~= "number" or lineID <= 0 or hidden then return end
    local frames = {}
    for _, frame in ipairs(chat.ChatFrames()) do
        if frame ~= rawget(_G, "COMBATLOG") and expects(frame, event, channel, SafeNumber(zone, 0)) then frames[#frames + 1] = frame end
    end
    if #frames == 0 then return end
    chat.handle:After(0.1, function()
        if not chat.active or chat.IsHiddenRepeat(lineID) then return end
        local shown = isShown(frames, ":" .. string.format("%d", lineID) .. ":")
        local kind = event:gsub("^CHAT_MSG_", "")
        if shown then
            misses[event], restUntil[event] = 0, GetTime() + REST
            engine:Verify(addonName, "line.shown " .. kind, true)
        elseif shown == false then
            misses[event] = (misses[event] or 0) + 1
            if misses[event] >= MISSES then
                misses[event], restUntil[event] = 0, GetTime() + REST
                engine:Verify(addonName, "line.shown " .. kind, false, MISSES
                    .. " lines in a row reached AuroUI but no chat window (another addon's chat filter can do this too).")
            end
        end
    end)
end

-- Called while AuroChat turns on; the handle drops the events when it turns off.
function chat:WatchShown()
    misses, restUntil = {}, {}
    for _, event in ipairs(chat.SHOWN_EVENTS) do self.handle:RegisterEvent(event, onMessage) end
end
