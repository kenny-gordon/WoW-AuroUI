-- AuroNavigation's waypoint sharing, in TomTom's format so the two exchange
-- waypoints both ways: an addon message with the prefix TOMTOM3 and the text
-- "mapID:x:y:title", x and y 0-1 written with "%f". Sent through LibAuro's
-- AuroThrottle; received from party, raid, instance, guild and whispers.
local _, nav = ...
local engine = AuroEngine
local SafeString = engine.SafeString

local PREFIX = "TOMTOM3"
local MAX_TEXT = 255
local CHANNELS = { PARTY = true, RAID = true, INSTANCE_CHAT = true, GUILD = true, WHISPER = true }
nav.SHARE_PREFIX = PREFIX

local function throttle()
    return LibStub and LibStub("AuroThrottle-1.0", true)
end

-- The message for uid: TomTom's own layout.
function nav:ShareText(uid)
    local head = string.format("%d:%f:%f:", uid[1], uid[2], uid[3])
    local title = uid.title or ""
    if #head + #title > MAX_TEXT then
        title = title:sub(1, MAX_TEXT - #head)
        -- Do not leave half a UTF-8 character at the end.
        title = title:gsub("[\192-\255][\128-\191]*$", "")
    end
    return head .. title
end

-- Reads a shared message: mapID, x, y, title (nil when empty), or nil.
function nav:ParseShare(text)
    if type(text) ~= "string" then return nil end
    local m, x, y, title = text:match("^(%d+):([^:]+):([^:]+):(.*)$")
    m, x, y = tonumber(m), tonumber(x), tonumber(y)
    if not m or not x or not y or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    if not title:match("%S") then title = nil end
    return m, x, y, title
end

-- Where uid can go now: a list of { channel, label }.
function nav:ShareChannels()
    local list = {}
    local inGroup = IsInGroup and IsInGroup()
    local inRaid = IsInRaid and IsInRaid()
    local instance = LE_PARTY_CATEGORY_INSTANCE and IsInGroup and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
    if inRaid then list[#list + 1] = { "RAID", "Raid" }
    elseif inGroup then list[#list + 1] = { "PARTY", "Party" } end
    if instance then list[#list + 1] = { "INSTANCE_CHAT", "Instance group" } end
    if IsInGuild and IsInGuild() then list[#list + 1] = { "GUILD", "Guild" } end
    return list
end

-- Sends uid to channel ("PARTY", "RAID", "INSTANCE_CHAT", "GUILD", or
-- "WHISPER" with a name). Returns true when queued.
function nav:SendWaypoint(uid, channel, target)
    if not self:IsValid(uid) or not CHANNELS[channel] then return false end
    local lib = throttle()
    if not lib then return false end
    if channel ~= "WHISPER" then target = nil end
    local handle, failure = lib:Send(PREFIX, self:ShareText(uid), channel, target, { priority = "NORMAL",
        onResult = function(ok, info)
            if not ok then
                nav.handle:Say("the waypoint was not sent: " .. tostring(type(info) == "table" and info.message or info))
            end
        end })
    if not handle then
        self.handle:Say("the waypoint was not sent: " .. tostring(failure and failure.message or "unknown reason"))
        return false
    end
    self.handle:Log("action", "waypoint.send", "Waypoint sent to " .. channel:lower() .. ".")
    return true
end

local function shortName(name)
    if type(Ambiguate) == "function" then
        local ok, short = pcall(Ambiguate, name, "none")
        if ok and SafeString(short) then return short end
    end
    return name
end

local function isMe(sender)
    local me = UnitName and UnitName("player")
    return me ~= nil and (sender == me or shortName(sender) == me)
end

-- A waypoint from someone else: added as TomTom adds it, with the sender's
-- name when it has no title.
function nav:ReceiveShare(text, channel, sender)
    if not self.active or not self.db.shareReceive then return nil end
    sender = SafeString(sender)
    if not sender or not CHANNELS[channel] or isMe(sender) then return nil end
    local m, x, y, title = self:ParseShare(SafeString(text))
    if not m then return nil end
    local from = shortName(sender)
    local uid = self:Add(m, x, y, { title = title or ("Waypoint from " .. from), from = from, silent = true })
    if uid then
        local zone = self:MapName(m) or ("map " .. m)
        self.handle:Say(string.format("%s sent a waypoint: %s, %.1f, %.1f in %s.", from, uid.title, x * 100, y * 100,
            zone))
    end
    return uid
end

function nav:WatchShares(handle)
    if type(C_ChatInfo) == "table" and type(C_ChatInfo.RegisterAddonMessagePrefix) == "function" then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
    elseif type(RegisterAddonMessagePrefix) == "function" then
        pcall(RegisterAddonMessagePrefix, PREFIX)
    end
    handle:RegisterEvent("CHAT_MSG_ADDON", function(_, prefix, text, channel, sender)
        if SafeString(prefix) == PREFIX then nav:ReceiveShare(text, channel, sender) end
    end)
end
