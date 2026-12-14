-- AuroChat: settings, repair, commands and module registration (/auro chat).
-- Blizzard.lua has the access to Blizzard's chat frames, Text.lua the
-- message filters, links and keywords, Skin.lua the look, Buttons.lua the
-- chat buttons and History.lua the history and copy box.
-- Review: Docs/Reviews/M11-AuroChat.md.
local addonName, chat = ...
local engine = AuroEngine
_G.AuroChat = chat
chat.name = addonName
local db, handle

-- min, max and whether whole numbers only.
local LIMITS = {
    backgroundAlpha = { 0, 1 }, padding = { 0, 12, true }, repeatSeconds = { 5, 300, true },
    fadeTime = { 5, 600, true }, historyLines = { 10, 500, true }, copyLines = { 50, 1000, true },
}

local FONT_FLAGS = {
    { value = "", label = "None" }, { value = "OUTLINE", label = "Outline" },
    { value = "THICKOUTLINE", label = "Thick outline" },
}
local CHOICES = { buttons = chat.BUTTON_MODES, fontFlags = FONT_FLAGS }

local defaults = {
    -- The look (EverChat 0.4.1's defaults).
    backgroundAlpha = 0.6, padding = 4, flatTabs = true, flatEditBox = true, editBoxTop = false,
    editBoxArea = true, sharedFont = true, fontFlags = "", buttons = "mouseover",
    -- Text.
    urls = true, highlightName = true, keywords = "", keywordSound = false, keywordSoundName = "whisper",
    repeatFilter = true, repeatSeconds = 30,
    -- Scrolling and fading.
    shiftScroll = true, fade = true, fadeTime = 60,
    -- History and copying.
    history = true, historyLines = 100, copyLines = 200,
}
chat.defaults = defaults

local function say(text) print("AuroChat: " .. text) end
chat.Say = say

-- Repair ----------------------------------------------------------------------------------------

local function repair(saved)
    local fixed = {}
    for key, range in pairs(LIMITS) do
        local value = saved[key]
        if type(value) ~= "number" or value ~= value or value < range[1] or value > range[2]
            or (range[3] and value % 1 ~= 0) then
            saved[key] = defaults[key]
            fixed[#fixed + 1] = key
        end
    end
    for key, choices in pairs(CHOICES) do
        local valid = false
        for _, choice in ipairs(choices) do valid = valid or choice.value == saved[key] end
        if not valid then
            saved[key] = defaults[key]
            fixed[#fixed + 1] = key
        end
    end
    for key, value in pairs(defaults) do
        if type(value) == "boolean" and type(saved[key]) ~= "boolean" then
            saved[key] = value
            fixed[#fixed + 1] = key
        end
    end
    for _, key in ipairs({ "keywords", "keywordSoundName" }) do
        if type(saved[key]) ~= "string" then
            saved[key] = defaults[key]
            fixed[#fixed + 1] = key
        end
    end
    if #fixed > 0 then
        engine.Log:Warn(addonName, "settings.repair", "Restored defaults for damaged settings: "
            .. table.concat(fixed, ", ") .. ".")
    end
    return fixed
end
chat.Repair = function(_, saved) return repair(saved) end

-- Applying --------------------------------------------------------------------------------------

-- Frames AuroChat has dressed; new temporary windows (whispers) are found by
-- the frame watch below.
local dressed = setmetatable({}, { __mode = "k" })

function chat:Apply(on)
    if on ~= nil then self.active = on and true or false end
    if not self.active then
        self:SetFilters(false)
        self:HideCopy()
    else
        self:SetFilters(true)
    end
    self:SkinFrames()
    for _, frame in ipairs(chat.ChatFrames()) do dressed[frame] = self.active or nil end
    self:ApplyButtons()
    if self.active then
        handle:Ticker("frames", 0.5, function() return chat:Watch() end)
    end
end

-- New chat windows get dressed; tabs follow the dock's selection.
function chat:Watch()
    if not self.active then return false end
    for _, frame in ipairs(chat.ChatFrames()) do
        if not dressed[frame] then
            dressed[frame] = true
            local ok, failure = pcall(self.SkinFrame, self, frame)
            if not ok then chat.Report("skin", failure) end
            self:ApplyButtons()
        end
    end
    self:RefreshTabs()
end

-- Blizzard's chat settings ----------------------------------------------------------------------
-- Shown on the page as Blizzard's own (review: like AuroMaps' Rotate the map).

local function getCVar(name)
    local cvars = rawget(_G, "C_CVar")
    local get = (type(cvars) == "table" and cvars.GetCVar) or rawget(_G, "GetCVar")
    if type(get) ~= "function" then return nil end
    local ok, value = pcall(get, name)
    return ok and chat.IsString(value) and value or nil
end

local function setCVar(name, value)
    local cvars = rawget(_G, "C_CVar")
    local set = (type(cvars) == "table" and cvars.SetCVar) or rawget(_G, "SetCVar")
    if type(set) == "function" then pcall(set, name, value) end
end

local TIMESTAMPS = {
    { value = "none", label = "None" }, { value = "%H:%M ", label = "15:27" },
    { value = "%H:%M:%S ", label = "15:27:32" }, { value = "%I:%M ", label = "03:27" },
    { value = "%I:%M:%S ", label = "03:27:32" }, { value = "%I:%M %p ", label = "03:27 PM" },
    { value = "%I:%M:%S %p ", label = "03:27:32 PM" },
}
local CLASS_COLORS = {
    { value = "0", label = "Always" }, { value = "1", label = "Never" },
    { value = "2", label = "Per channel (Blizzard's chat settings)" },
}
local WHISPERS = {
    { value = "inline", label = "In the chat window" }, { value = "popout", label = "In a new tab" },
    { value = "popout_and_inline", label = "Both" },
}

local function choiceOf(list, value, fallback)
    for _, choice in ipairs(list) do
        if choice.value == value then return value end
    end
    return fallback
end

local function cvarSelect(name, list, fallback, label, description)
    return { type = "select", label = label, description = description, choices = list, whenOff = true,
        get = function() return choiceOf(list, getCVar(name), fallback) end,
        set = function(value) setCVar(name, value) end }
end

local function mainFrame() return chat.Named("ChatFrame1") end

local function setMessageSize(size)
    local frame, resize = mainFrame(), rawget(_G, "FCF_SetChatWindowFontSize")
    if frame and type(resize) == "function" then
        local ok, failure = pcall(resize, nil, frame, size)
        if not ok then chat.Report("size", failure) end
    end
end

-- Commands --------------------------------------------------------------------------------------

local function copy(query)
    if not chat.active then return say("turn AuroChat on first.") end
    if not chat:CopyChat(nil, query) then say("no chat window to copy.") end
end

local function onCommand(rest)
    local command, argument = rest:match("^(%S*)%s*(.-)%s*$")
    command = (command or ""):lower()
    if command == "enable" or command == "disable" then
        handle:SetEnabled(command == "enable")
    elseif command == "copy" then
        copy(argument)
    elseif command == "keywords" then
        if argument == "" then
            local words = db and db.keywords or ""
            return say(words == "" and "no keywords set." or ("keywords: " .. words))
        end
        engine:SetOption(addonName, "keywords", argument)
        say("keywords: " .. argument)
    elseif command == "clear" then
        chat:ClearHistory()
        say("chat history cleared.")
    else
        say("use /auro chat enable, disable, copy [text], keywords [list] or clear.")
    end
end

-- Settings --------------------------------------------------------------------------------------

local function refresh() if chat.active then chat:Apply() end end

local function setting(entry)
    entry.apply = entry.apply or refresh
    return entry
end

-- A setting that needs another one on (or, with want false, off).
local function needsEntry(entry, key, reason, want)
    if want == nil then want = true end
    entry.disabled = function() return (db[key] and true or false) ~= want end
    entry.disabledReason = reason
    return setting(entry)
end

-- Sections follow Docs/Reviews/Menus-Review-2026-12.md: General, the chat's own parts, then Text and
-- Blizzard settings.
local settings = {
    { type = "header", label = "General" },
    { type = "subheader", label = "Window" },
    setting({ type = "range", key = "backgroundAlpha", label = "Background opacity", min = 0, max = 1, step = 0.05,
      description = "How solid the panel behind the chat windows is. 0 hides it." }),
    setting({ type = "range", key = "padding", label = "Padding", min = LIMITS.padding[1], max = LIMITS.padding[2],
      step = 1, description = "The space between the panel's edge and the messages." }),
    setting({ type = "toggle", key = "flatTabs", label = "Flat tabs",
      description = "Chat tabs in the AuroUI look instead of Blizzard's art." }),
    setting({ type = "select", key = "buttons", label = "Chat buttons", choices = chat.BUTTON_MODES,
      description = "The chat menu, channel and voice buttons. Undocked windows' buttons fade on their own." }),
    { type = "subheader", label = "Edit box" },
    setting({ type = "toggle", key = "flatEditBox", label = "Flat edit box",
      description = "The box you type in takes the AuroUI look instead of Blizzard's art." }),
    setting({ type = "toggle", key = "editBoxTop", label = "Edit box above the window",
      description = "Above the tabs; otherwise below the window, where Blizzard puts it." }),
    needsEntry({ type = "toggle", key = "editBoxArea", label = "Reserve room for the edit box",
      description = "The panel reaches under the window, so the edit box opens inside it." },
      "editBoxTop", "Turn off Edit box above the window first.", false),
    { type = "header", label = "Messages" },
    setting({ type = "toggle", key = "urls", label = "Clickable web links",
      description = "Web addresses in messages turn into links; click one to copy it." }),
    setting({ type = "toggle", key = "highlightName", label = "Highlight my name",
      description = "Your character's name stands out in the accent color wherever it appears." }),
    setting({ type = "text", key = "keywords", label = "Keywords",
      description = "Words to highlight, separated by commas. Also /auro chat keywords." }),
    setting({ type = "toggle", key = "keywordSound", label = "Sound on a highlight",
      description = "A sound plays when your name or a keyword appears, at most once every 3 seconds." }),
    needsEntry({ type = "select", key = "keywordSoundName", label = "Highlight sound",
      description = "The sound that plays; choosing one plays it.",
      choices = function() return chat.SoundChoices() end,
      apply = function() chat.PlayKeywordSound(db.keywordSoundName) end },
      "keywordSound", "Turn on Sound on a highlight first."),
    setting({ type = "toggle", key = "repeatFilter", label = "Hide repeated messages",
      description = "In channels, say and yell: the same text from the same player within the time below. "
          .. "Your own messages always show." }),
    needsEntry({ type = "range", key = "repeatSeconds", label = "Repeat window (seconds)",
      min = LIMITS.repeatSeconds[1], max = LIMITS.repeatSeconds[2], step = 5,
      description = "A repeat later than this shows again." },
      "repeatFilter", "Turn on Hide repeated messages first."),
    { type = "header", label = "Scrolling" },
    setting({ type = "toggle", key = "shiftScroll", label = "Shift+wheel jumps to the top or bottom",
      description = "Hold Shift while scrolling to jump to the oldest or newest line." }),
    setting({ type = "toggle", key = "fade", label = "Fade old messages",
      description = "Messages fade out after the time below. Scroll up to read them again." }),
    needsEntry({ type = "range", key = "fadeTime", label = "Fade after (seconds)", min = LIMITS.fadeTime[1],
      max = LIMITS.fadeTime[2], step = 5, description = "How long a message stays before it fades." },
      "fade", "Turn on Fade old messages first."),
    { type = "header", label = "History and copying" },
    setting({ type = "toggle", key = "history", label = "Keep chat history",
      description = "The main window's last lines come back when you log in, for this character." }),
    needsEntry({ type = "range", key = "historyLines", label = "History lines", min = LIMITS.historyLines[1],
      max = LIMITS.historyLines[2], step = 10, description = "How many lines come back at login." },
      "history", "Turn on Keep chat history first."),
    { type = "button", label = "Clear history", confirm = true,
      description = "Forgets the saved lines; the chat on screen stays.",
      action = function() chat:ClearHistory() end },
    setting({ type = "range", key = "copyLines", label = "Lines to copy", min = LIMITS.copyLines[1],
      max = LIMITS.copyLines[2], step = 50, description = "How many of the newest lines the copy window shows." }),
    { type = "button", label = "Copy chat", description = "The selected window's lines. Also /auro chat copy.",
      action = function() copy("") end },
    { type = "header", label = "Text" },
    setting({ type = "toggle", key = "sharedFont", label = "AuroUI font",
      description = "Messages use the suite's font. The message size stays Blizzard's; set it under Blizzard "
          .. "settings or in the chat tab's menu." }),
    needsEntry({ type = "select", key = "fontFlags", label = "Font outline", choices = FONT_FLAGS,
      description = "An outline around the message letters: none, thin or thick." },
      "sharedFont", "Turn on AuroUI font first."),
    { type = "header", label = "Blizzard settings" },
    { type = "range", label = "Main chat message size", min = 8, max = 24, step = 1, whenOff = true,
      description = "The letter size in the main window. Blizzard's own setting, saved by the game.",
      get = function() local frame = mainFrame(); return frame and chat.FontSize(frame) or 14 end,
      set = setMessageSize, disabled = function() return mainFrame() == nil end,
      disabledReason = "Blizzard's main chat window is not available." },
    cvarSelect("showTimestamps", TIMESTAMPS, "none", "Timestamps",
        "The time before each message, in the format chosen."),
    cvarSelect("chatClassColorOverride", CLASS_COLORS, "2", "Class-colored names",
        "Player names in messages take their class color."),
    cvarSelect("whisperMode", WHISPERS, "inline", "Whispers",
        "Whispers show in the chat window, in their own tab, or both."),
}

-- Module ----------------------------------------------------------------------------------------

-- Engine events outlive the module; they act only while it is on.
engine:On("MediaChanged", function()
    if chat.active then chat:Repaint() end
end)
engine.Skin:OnChange(function()
    if chat.active then chat:Repaint() end
end)

local function whenActive(fn)
    return function(...) if chat.active then fn(...) end end
end

handle = engine:RegisterModule(addonName, {
    minApi = 3,
    version = 1,
    enabledByDefault = false,
    appearance = true,
    defaults = defaults,
    charDefaults = { history = {} },
    category = "Interface",
    command = "chat",
    description = "Chat: a flat look, web links, keyword highlights, a repeat filter, history and a copy box.",
    settings = settings,
    conflicts = { "ElvUI", "Prat-3.0", "Chatter", "Glass", "GlassChat", "Chattynator" },
    about = "A flat look for Blizzard's chat windows, web links, keyword highlights, a repeat filter, "
        .. "chat history and a copy box. Position and size stay with Edit Mode.",
    controls = {
        { label = function() return "Copy chat" end, action = function() copy("") end },
    },
    setup = function(saved, store)
        repair(saved)
        chat.RepairHistory(store.char)
        db = saved
        chat.db, chat.store, chat.handle = saved, store, handle
    end,
    onEnable = function()
        handle:RegisterEvent("PLAYER_ENTERING_WORLD", whenActive(function(_, isLogin, isReload)
            chat:ReplayHistory(isLogin == true or isReload == true)
            chat:Apply()
        end))
        handle:RegisterEvent("UPDATE_CHAT_WINDOWS", whenActive(function()
            handle:Coalesce("windows", function() if chat.active then chat:Apply() end end, 0.1)
        end))
        handle:RegisterEvent("PLAYER_LOGOUT", whenActive(function() chat:SaveHistory() end))
        chat:Apply(true)
    end,
    onDisable = function() chat:Apply(false) end,
    onProfile = function(saved)
        repair(saved)
        db = saved
        chat.db = saved
        chat:Apply()
    end,
    onCommand = onCommand,
})
