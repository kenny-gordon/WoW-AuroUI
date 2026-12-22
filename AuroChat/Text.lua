-- AuroChat's text (CHT-03, CHT-05): web links, keyword highlights and their
-- sound, and the repeat filter, all through Blizzard's message filters
-- (ChatFrameUtil.AddMessageEventFilter). Blizzard runs filters through
-- securecallfunction, so a filter may change a message's text without
-- tainting the chat frame that shows it. Nothing here hooks or replaces
-- AddMessage or a chat frame's click handler.
--
-- Restricted text always passes through untouched.
local _, chat = ...
local engine = AuroEngine
local SafeNumber, IsSecret = engine.SafeNumber, engine.IsSecret

function chat.IsString(value)
    return type(value) == "string" and not IsSecret(value)
end
local isString = chat.IsString

-- Web links use Blizzard's addon link type: a click raises EventRegistry's
-- "SetItemRef" (Forever's ItemRefHandlersShared), and AuroChat opens a copy box.
chat.URL_LINK = "addon:AuroChat:url:"

local function hex(color)
    return string.format("|cff%02x%02x%02x", math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5),
        math.floor(color[3] * 255 + 0.5))
end

local function accent() return hex(engine.Skin:GetColors("AuroChat").accent) end

-- Keywords ---------------------------------------------------------------------------------------

local cache
local function keywords()
    local db = chat.db
    local name = db.highlightName and UnitName and UnitName("player") or nil
    if not isString(name) then name = "" end
    -- With a surname the client may give the full name; people write the first one.
    local first = name:match("^([^%s-]+)[%s-]")
    local extra = isString(db.keywords) and db.keywords or ""
    if cache and cache.name == name and cache.extra == extra then return cache.words end
    local words, seen = {}, {}
    local function add(word)
        word = word:match("^%s*(.-)%s*$"):lower()
        if word ~= "" and not seen[word] then
            seen[word] = true
            words[#words + 1] = word
        end
    end
    add(name)
    if first then add(first) end
    for word in extra:gmatch("[^,]+") do add(word) end
    cache = { name = name, extra = extra, words = words }
    return words
end
chat.Keywords = keywords

-- Part of a word: letters, digits, underscores and any non-ASCII byte.
local function wordByte(char)
    return char ~= "" and (char:match("[%w_]") ~= nil or char:byte() >= 128)
end

local function highlight(text, words, restore, color)
    if #words == 0 then return text, false end
    local lower, out, pos, hit = text:lower(), {}, 1, false
    while pos <= #text do
        local first, last
        for _, word in ipairs(words) do
            local start, finish = lower:find(word, pos, true)
            while start and (wordByte(text:sub(start - 1, start - 1)) or wordByte(text:sub(finish + 1, finish + 1))) do
                start, finish = lower:find(word, finish + 1, true)
            end
            if start and (not first or start < first or (start == first and finish > last)) then
                first, last = start, finish
            end
        end
        if not first then
            out[#out + 1] = text:sub(pos)
            break
        end
        out[#out + 1] = text:sub(pos, first - 1)
        out[#out + 1] = color .. text:sub(first, last) .. restore
        pos, hit = last + 1, true
    end
    return table.concat(out), hit
end

-- Links -----------------------------------------------------------------------------------------

local closing = { [")"] = "(", ["]"] = "[", ["}"] = "{" }

-- Trailing punctuation is not part of a link; a closing bracket is when the
-- link opened one.
local function trimURL(url)
    while #url > 0 do
        local last = url:sub(-1)
        local open = closing[last]
        if open then
            local opens, closes = 0, 0
            for i = 1, #url do
                local char = url:sub(i, i)
                if char == open then opens = opens + 1 elseif char == last then closes = closes + 1 end
            end
            if closes <= opens then break end
        elseif not last:find("[.,;:!?]") then
            break
        end
        url = url:sub(1, -2)
    end
    return url
end

local function findURL(text, pos)
    local lower = text:lower()
    local start, finish = lower:find("%a[%w+.-]*://[^%s|<>\"']+", pos)
    local ws, we = lower:find("www%.[%w_-]+%.[^%s|<>\"']+", pos)
    while ws and (wordByte(text:sub(ws - 1, ws - 1)) or text:sub(ws - 1, ws - 1):find("[@.]")) do
        ws, we = lower:find("www%.[%w_-]+%.[^%s|<>\"']+", we + 1)
    end
    if ws and (not start or ws < start) then start, finish = ws, we end
    return start, finish
end

-- Plain text between Blizzard's markup tokens.
local function transformSegment(text, words, restore, color)
    local out, pos, hit = {}, 1, false
    while pos <= #text do
        local start, finish
        if chat.db.urls then start, finish = findURL(text, pos) end
        local plain, found = highlight(text:sub(pos, start and start - 1 or -1), words, restore, color)
        out[#out + 1], hit = plain, hit or found
        if not start then break end
        local candidate = text:sub(start, finish)
        local url = trimURL(candidate)
        out[#out + 1] = color .. "|H" .. chat.URL_LINK .. url .. "|h[" .. url .. "]|h" .. restore
        out[#out + 1] = candidate:sub(#url + 1)
        pos = finish + 1
    end
    return table.concat(out), hit
end

-- The end of the markup token at start: links, textures, atlases, colors.
local function tokenEnd(text, start)
    local kind, finish, color = text:sub(start + 1, start + 1), nil, nil
    if kind == "H" then
        local label = text:find("|h", start + 2, true)
        finish = label and text:find("|h", label + 2, true)
        if finish then finish = finish + 1 end
    elseif kind == "T" or kind == "A" then
        finish = text:find(kind == "T" and "|t" or "|a", start + 2, true)
        if finish then finish = finish + 1 end
    elseif kind == "c" then
        color = text:sub(start):match("^|c%x%x%x%x%x%x%x%x") or text:sub(start):match("^|cn[%w_]+:")
        if color then finish = start + #color - 1 end
    elseif kind == "r" or kind == "|" then
        finish = start + 1
    end
    return finish, kind, color
end

-- Blizzard's markup is opaque, including malformed tokens; only the text
-- between tokens changes. Returns the text and whether a keyword matched.
function chat.Transform(text)
    local words, color = keywords(), accent()
    local out, pos, restore, hit = {}, 1, "|r", false
    while pos <= #text do
        local start = text:find("|", pos, true)
        local plain, found = transformSegment(text:sub(pos, start and start - 1 or -1), words, restore, color)
        out[#out + 1], hit = plain, hit or found
        if not start then break end
        local finish, kind, tokenColor = tokenEnd(text, start)
        if not finish then
            out[#out + 1] = text:sub(start)
            break
        end
        if tokenColor then restore = tokenColor elseif kind == "r" then restore = "|r" end
        out[#out + 1] = text:sub(start, finish)
        pos = finish + 1
    end
    return table.concat(out), hit
end

-- A chat line as plain text: links keep their label, markup goes.
function chat.Plain(text)
    local out, pos = {}, 1
    while pos <= #text do
        local start = text:find("|", pos, true)
        out[#out + 1] = text:sub(pos, start and start - 1 or -1)
        if not start then break end
        local finish, kind = tokenEnd(text, start)
        if not finish then
            out[#out + 1] = text:sub(start)
            break
        end
        if kind == "H" then
            out[#out + 1] = chat.Plain(text:sub(start, finish):match("^|H.-|h(.-)|h$") or "")
        elseif kind == "|" then
            out[#out + 1] = "|"
        end
        pos = finish + 1
    end
    return table.concat(out)
end

-- Sound -----------------------------------------------------------------------------------------

chat.SOUNDS = {
    { value = "whisper", label = "Whisper", kit = "TELL_MESSAGE" },
    { value = "raidWarning", label = "Raid warning", kit = "RAID_WARNING" },
    { value = "readyCheck", label = "Ready check", kit = "READY_CHECK" },
}

-- Blizzard's sounds, then any LibSharedMedia sounds.
function chat.SoundChoices()
    local list = {}
    for _, sound in ipairs(chat.SOUNDS) do list[#list + 1] = { value = sound.value, label = sound.label } end
    local media = LibStub and LibStub("LibSharedMedia-3.0", true)
    if media and media.List then
        for _, name in ipairs(media:List("sound") or {}) do
            if name ~= "None" then list[#list + 1] = { value = "lsm:" .. name, label = name } end
        end
    end
    return list
end

function chat.PlayKeywordSound(name)
    local lsm = type(name) == "string" and name:match("^lsm:(.+)$")
    if lsm then
        local media = LibStub and LibStub("LibSharedMedia-3.0", true)
        local path = media and media:Fetch("sound", lsm, true)
        if path and type(PlaySoundFile) == "function" then return pcall(PlaySoundFile, path, "Master") end
        return false
    end
    for _, sound in ipairs(chat.SOUNDS) do
        if sound.value == name and type(PlaySound) == "function" and SOUNDKIT and SOUNDKIT[sound.kit] then
            return pcall(PlaySound, SOUNDKIT[sound.kit], "Master")
        end
    end
    return false
end

-- Message filters -------------------------------------------------------------------------------

chat.MESSAGE_EVENTS = {
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
    "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING", "CHAT_MSG_INSTANCE_CHAT",
    "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_CHANNEL",
    "CHAT_MSG_COMMUNITIES_CHANNEL", "CHAT_MSG_GUILD_DISCORD",
}
chat.REPEAT_EVENTS = { "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL" }

local function isCombatLog(frame)
    return frame ~= nil and (frame == rawget(_G, "COMBATLOG") or frame == rawget(_G, "ChatFrame2"))
end

-- The player's own line: by the sender's GUID (the event's twelfth value), else
-- by name. The GUID comes first because a name may carry a surname or a realm.
-- nil when it cannot be told.
local function isSelf(author, guid)
    if IsSecret(guid) or IsSecret(author) then return nil end
    local mine = type(UnitGUID) == "function" and UnitGUID("player") or nil
    if isString(mine) and isString(guid) and guid ~= "" then return guid == mine end
    local name = UnitName and UnitName("player")
    if IsSecret(name) then return nil end
    if type(name) ~= "string" or type(author) ~= "string" then return false end
    local base, realm = author:match("^([^-]+)%-?(.*)$")
    if base ~= name then return false end
    local home = type(GetNormalizedRealmName) == "function" and GetNormalizedRealmName() or nil
    if IsSecret(home) then return nil end
    return realm == "" or home == nil or realm == home
end

-- Blizzard runs filters once per chat window that shows the line: the sound
-- plays once per line ID.
local soundAt, soundLine = nil, nil
local function sound(lineID)
    if not chat.db.keywordSound then return end
    if lineID ~= nil and lineID == soundLine then return end
    soundLine = lineID
    local now = GetTime()
    if soundAt and now - soundAt < 3 then return end
    soundAt = now
    chat.PlayKeywordSound(chat.db.keywordSoundName)
end

-- false keeps the message; the changed text follows when there is one.
function chat.MessageFilter(frame, event, message, ...)
    if not chat.active or not isString(message) or isCombatLog(frame) then return false end
    -- Battle.net name tokens are session-specific: leave those lines alone.
    if message:find("|K", 1, true) then return false end
    local ok, result, hit = pcall(chat.Transform, message)
    if not ok then
        chat.Report("filter", result)
        return false
    end
    -- ... starts at the author: the line ID is the event's eleventh argument.
    -- What you wrote yourself makes no sound.
    if hit and not event:find("_INFORM$") and isSelf((...), (select(11, ...))) == false then
        sound(SafeNumber((select(10, ...))))
    end
    if result == message or not isString(result) then return false end
    return false, result, ...
end

-- The repeat filter (ElvUI's spam interval, Prat's throttle) ------------------------------------
-- Hides a public message that repeats the same sender's text within the
-- window. Decisions are kept by line ID, so every window shows or hides a
-- line alike. Your own messages, and lines with restricted values, pass.

local lastSeen, decisions, pruneAt = {}, {}, 0

function chat.RepeatFilter(_, event, message, author, ...)
    local db = chat.db
    if not (chat.active and db.repeatFilter) then return false end
    if not isString(message) or not isString(author) then return false end
    local lineID = select(9, ...)
    if IsSecret(lineID) then return false end
    if lineID == 0 then lineID = nil end
    local channel = event
    if event == "CHAT_MSG_CHANNEL" then
        local name = select(7, ...)
        if IsSecret(name) then return false end
        channel = name or event
    end
    if lineID ~= nil and decisions[lineID] ~= nil then return decisions[lineID] end
    if isSelf(author, (select(10, ...))) ~= false then return false end
    local window, now = db.repeatSeconds, GetTime()
    if now >= pruneAt then
        pruneAt = now + 60
        for key, at in pairs(lastSeen) do
            if now - at > window then lastSeen[key] = nil end
        end
        decisions = {}
    end
    local key = tostring(channel) .. "\31" .. author:lower() .. "\31" .. message:lower():gsub("%s+", " ")
    local previous = lastSeen[key]
    -- Without a line ID, the same moment is the same line in another window.
    local hide = previous ~= nil and now - previous < window and (lineID ~= nil or now > previous)
    -- A hidden repeat does not extend the window: a slow repeater shows once per window.
    if not hide then lastSeen[key] = now end
    if lineID ~= nil then decisions[lineID] = hide end
    return hide
end

-- Whether the repeat filter hid this line (Check.lua).
function chat.IsHiddenRepeat(lineID) return decisions[lineID] == true end

function chat.ResetRepeats()
    lastSeen, decisions, pruneAt = {}, {}, 0
end

local function filterAPI()
    local util = rawget(_G, "ChatFrameUtil")
    if type(util) == "table" and type(util.AddMessageEventFilter) == "function"
        and type(util.RemoveMessageEventFilter) == "function" then
        return util.AddMessageEventFilter, util.RemoveMessageEventFilter
    end
    local add, remove = rawget(_G, "ChatFrame_AddMessageEventFilter"), rawget(_G, "ChatFrame_RemoveMessageEventFilter")
    if type(add) == "function" and type(remove) == "function" then return add, remove end
end

-- Registered while AuroChat is on, removed when it turns off.
local registered = false
function chat:SetFilters(on)
    local add, remove = filterAPI()
    if not add or registered == on then return add ~= nil end
    local change = on and add or remove
    -- Repeats first: Blizzard stops at the filter that hides a line, so a hidden one plays no sound.
    for _, event in ipairs(chat.REPEAT_EVENTS) do change(event, chat.RepeatFilter) end
    for _, event in ipairs(chat.MESSAGE_EVENTS) do change(event, chat.MessageFilter) end
    change("CHAT_MSG_CHANNEL", chat.ChannelFilter)
    registered = on
    if not on then chat.ResetRepeats() end
    return true
end

-- Link clicks. Forever raises "SetItemRef" for addon links only: AuroChat's
-- open the copy box. "ChatFrame.OnHyperlinkClick" comes for every link in a chat
-- window: an Alt-click on a player's name invites them (Channels.lua).
local registry = rawget(_G, "EventRegistry")
if type(registry) == "table" and type(registry.RegisterCallback) == "function" then
    registry:RegisterCallback("SetItemRef", function(_, link)
        if chat.active and isString(link) and link:sub(1, #chat.URL_LINK) == chat.URL_LINK then
            chat:ShowCopy("Copy link (Ctrl+C)", link:sub(#chat.URL_LINK + 1), false)
        end
    end, chat)
    registry:RegisterCallback("ChatFrame.OnHyperlinkClick", function(_, _, link, _, button)
        chat.AltInvite(link, button)
    end, chat)
end
