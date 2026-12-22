-- AuroChat's channel names and name clicks (CHT-11, CHT-12).
--
-- Short channel names: Blizzard builds a numbered channel's "[2. Trade -
-- City]" from the event's channel string (its fourth value). A message filter
-- may hand Blizzard changed values, so AuroChat's filter shortens that string
-- to "2. T" or "2. "; the channel's number, color and link come from other
-- values and stay as they are. Blizzard reads two more things from the string,
-- so the short one must keep both (ChatFrameOverrides.lua, MessageEventHandler):
--   * Its length: a window only shows the line when the string is longer than
--     the channel's saved name. Color ends ("|r"), which draw nothing, pad the
--     short string to its old length. Without them every line is dropped.
--   * Its start: a number, a dot and a space, or Blizzard's code raises an error.
-- Guild, party, raid and the other fixed channels are left alone: their labels
-- are Blizzard's own strings, and AuroChat never rewrites Blizzard's globals.
--
-- Alt-click invite: an Alt-click on a player's name in chat invites them.
-- It listens through EventRegistry's "ChatFrame.OnHyperlinkClick" (Text.lua),
-- so nothing of Blizzard's is hooked. Blizzard's own click still runs too, so
-- its whisper box opens as well; Escape closes it.
local _, chat = ...
local engine = AuroEngine
local IsSecret, SafeString = engine.IsSecret, engine.SafeString
local isString = chat.IsString

chat.CHANNEL_MODES = {
    { value = "full", label = "Blizzard's ([2. Trade - City])" },
    { value = "short", label = "Short ([2. T])" },
    { value = "number", label = "Number only ([2. ])" },
}

-- The usual channels by their English names. Others keep their name.
chat.CHANNEL_SHORT = {
    General = "G", Trade = "T", LocalDefense = "LD", ["Local Defense"] = "LD", WorldDefense = "WD",
    ["World Defense"] = "WD", LookingForGroup = "LFG", ["Looking For Group"] = "LFG", GuildRecruitment = "GR",
    ["Guild Recruitment"] = "GR", Services = "S", NewcomerChat = "N", ["Newcomer Chat"] = "N",
}

-- The short string at the old one's length or a little over, for Blizzard's length check.
local function padded(short, channel)
    return short .. ("|r"):rep(math.ceil(math.max(0, #channel - #short) / 2))
end

-- "2. Trade - City" -> "2. T" (short) or "2. " (number), padded; nil leaves it alone.
function chat.ShortChannel(channel, mode)
    if mode ~= "short" and mode ~= "number" then return nil end
    if not isString(channel) then return nil end
    local number, name = channel:match("^(%d+)%.%s*(.*)$")
    if not number then return nil end
    if mode == "number" then return padded(number .. ". ", channel) end
    local base = name:match("^(.-)%s+%-%s+.*$") or name
    local short = chat.CHANNEL_SHORT[base]
    if not short then return nil end
    return padded(number .. ". " .. short, channel)
end

-- CHAT_MSG_CHANNEL only. ... starts at the author: the channel string is next
-- but two (author, language, channel string).
function chat.ChannelFilter(_, _, message, author, language, channel, ...)
    if not chat.active or not chat.db then return false end
    local short = chat.ShortChannel(channel, chat.db.shortChannels)
    if not short then return false end
    return false, message, author, language, short, ...
end

-- Name clicks ------------------------------------------------------------------------------------

local function inviteAPI()
    local party = rawget(_G, "C_PartyInfo")
    if type(party) == "table" and type(party.InviteUnit) == "function" then return party.InviteUnit end
    local invite = rawget(_G, "InviteUnit")
    if type(invite) == "function" then return invite end
end

-- The name in a "player:Name-Realm:lineID:..." link, or nil.
function chat.LinkedPlayer(link)
    if not isString(link) then return nil end
    local name = link:match("^player:([^:]+)")
    if not name or name == "" then return nil end
    return name
end

-- Invites the player in link when Alt is held. Returns true when it did.
-- A right-click is for Blizzard's menu.
function chat.AltInvite(link, button)
    if not (chat.active and chat.db and chat.db.altInvite) or button == "RightButton" then return false end
    local alt = rawget(_G, "IsAltKeyDown")
    if type(alt) ~= "function" then return false end
    local held = alt()
    if IsSecret(held) or not held then return false end
    local name = chat.LinkedPlayer(link)
    local invite = inviteAPI()
    if not name or not invite then return false end
    local ok, failure = pcall(invite, name)
    if not ok then
        chat.Report("invite", failure)
        return false
    end
    chat.Say("invited " .. (SafeString(name) or "them") .. ".")
    return true
end
