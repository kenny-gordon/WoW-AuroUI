-- AuroChat: settings, repair, commands and module registration (/auro chat).
-- Blizzard.lua has the access to Blizzard's chat frames, Text.lua the
-- message filters, links and keywords, Skin.lua the look, Buttons.lua the
-- chat buttons, History.lua the history and copy box, Dock.lua the main
-- window's place and size, Menu.lua the chat shortcut menu's look, and
-- Check.lua the self-check that lines still arrive.
local addonName, chat = ...
local engine = AuroEngine
_G.AuroChat = chat
chat.name = addonName
local db, handle

-- min, max and whether whole numbers only.
local LIMITS = {
    backgroundAlpha = { 0, 1 }, padding = { 0, 12, true }, repeatSeconds = { 5, 300, true },
    fadeTime = { 5, 600, true }, historyLines = { 10, 500, true }, copyLines = { 50, 1000, true },
    tabFontSize = { 8, 16, true },
    width = chat.SIZE_LIMITS.width, height = chat.SIZE_LIMITS.height,
}

local function copyPosition(position)
    return { point = position.point, relPoint = position.relPoint, x = position.x, y = position.y }
end

local FONT_FLAGS = {
    { value = "", label = "None" }, { value = "OUTLINE", label = "Outline" },
    { value = "THICKOUTLINE", label = "Thick outline" },
}
local CHOICES = { buttons = chat.BUTTON_MODES, fontFlags = FONT_FLAGS, shortChannels = chat.CHANNEL_MODES }

local defaults = {
    -- The main window's place and size (Aurochs).
    managePosition = true, position = copyPosition(chat.DEFAULT_POSITION), width = 380, height = 80,
    -- The look.
    backgroundAlpha = 0.6, padding = 4, flatTabs = true, flatEditBox = true, editBoxTop = false,
    editBoxArea = true, sharedFont = true, fontFlags = "", buttons = "mouseover", tabFontSize = 11,
    -- Text.
    urls = true, highlightName = true, keywords = "", keywordSound = false, keywordSoundName = "whisper",
    repeatFilter = true, repeatSeconds = 30, shortChannels = "short", altInvite = true,
    -- Scrolling and fading.
    shiftScroll = true, fade = true, fadeTime = 60,
    -- History and copying.
    history = true, historyLines = 100, copyLines = 200, typedHistory = true,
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
    if not engine.Layout:IsValidPosition(saved.position) then
        saved.position = copyPosition(chat.DEFAULT_POSITION)
        fixed[#fixed + 1] = "position"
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
    -- After the look: the button column hangs off the main window's panel.
    self:ApplyPosition()
    if self.active then self:SetupMenus() end
    self:RefreshMenus()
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

-- The main window back to its default place and size (the layout's).
local function resetPosition()
    if not handle:Report(engine.Layout:Reset(addonName)) then return end
    local size = chat.LAYOUT_SIZES[engine.Layout:GetActiveLayout()] or { defaults.width, defaults.height }
    engine:SetOption(addonName, "width", size[1])
    engine:SetOption(addonName, "height", size[2])
    say("chat window position and size reset.")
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
    elseif command == "reset" then
        resetPosition()
    else
        say("use /auro chat enable, disable, copy [text], keywords [list], clear or reset.")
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

-- Sections follow the settings rules (dev/tests/menus.lua): General, the chat's own parts, then Text, Size and
-- layout, and Blizzard settings.
local settings = {
    { type = "header", label = "General" },
    setting({ type = "toggle", key = "managePosition", label = "Place the chat window",
      description = "The main chat window gets its own spot, at the size under Size and layout; move it with "
          .. "/auro unlock. Off hands it back to Blizzard and Edit Mode." }),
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
    setting({ type = "select", key = "shortChannels", label = "Channel names", choices = chat.CHANNEL_MODES,
      description = "Numbered channels: General, Trade, Local Defense and the like become one or two letters, "
          .. "or just their number. Guild, party and raid labels stay Blizzard's. New messages only." }),
    setting({ type = "toggle", key = "altInvite", label = "Alt-click a name to invite",
      description = "Alt-click a player's name in chat to invite them to your group. Blizzard's whisper box "
          .. "opens too; Escape closes it." }),
    { type = "header", label = "Scrolling" },
    setting({ type = "toggle", key = "shiftScroll", label = "Shift+wheel jumps to the ends",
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
    setting({ type = "toggle", key = "typedHistory", label = "Keep what you typed",
      description = "The Up arrow in the edit box brings back your last " .. chat.TYPED_LIMIT
          .. " sent lines after a reload or the next login, for this character.",
      apply = function()
          if not db.typedHistory and chat.store then chat.store.char.typed = {} end
          refresh()
      end }),
    { type = "button", label = "Clear history", confirm = true,
      description = "Forgets the saved lines and what you typed; the chat on screen stays.",
      action = function() chat:ClearHistory() end },
    setting({ type = "range", key = "copyLines", label = "Lines to copy", min = LIMITS.copyLines[1],
      max = LIMITS.copyLines[2], step = 50, description = "How many of the newest lines the copy window shows." }),
    { type = "header", label = "Text" },
    setting({ type = "toggle", key = "sharedFont", label = "AuroUI font",
      description = "Messages use the suite's font. The message size stays Blizzard's; set it under Blizzard "
          .. "settings or in the chat tab's menu." }),
    needsEntry({ type = "select", key = "fontFlags", label = "Font outline", choices = FONT_FLAGS,
      description = "An outline around the message letters: none, thin or thick." },
      "sharedFont", "Turn on AuroUI font first."),
    setting({ type = "range", key = "tabFontSize", label = "Tab text size", min = LIMITS.tabFontSize[1],
      max = LIMITS.tabFontSize[2], step = 1,
      description = "The size of the chat tabs' names, in the AuroUI font. Needs Flat tabs and AuroUI font.",
      disabled = function() return not (db.flatTabs and db.sharedFont) end,
      disabledReason = "Turn on Flat tabs and AuroUI font first." }),
    { type = "header", label = "Size and layout" },
    needsEntry({ type = "range", key = "width", label = "Chat window width", min = LIMITS.width[1],
      max = LIMITS.width[2], step = 10, description = "The main chat window's width. Blizzard's resize handle "
          .. "sets it too." }, "managePosition", "Turn on Place the chat window first."),
    needsEntry({ type = "range", key = "height", label = "Chat window height", min = LIMITS.height[1],
      max = LIMITS.height[2], step = 10, description = "The main chat window's height, without the tabs and "
          .. "the edit box." }, "managePosition", "Turn on Place the chat window first."),
    { type = "button", label = "Reset position and size", confirm = true,
      description = "The main chat window goes back to its default place and size. Also /auro chat reset.",
      action = function() resetPosition() end },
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
-- Edit Mode open: Blizzard's size, clamp and button column come back with its position.
engine:On("EditModeChanged", function()
    if chat.active then handle:WhenSafe("editMode", function() chat:ApplyPosition() end) end
end)
-- A layout sets the window's size (its place comes with the layout's reset)
-- and, in Blizzard's layouts, leaves the chat buttons in Blizzard's column.
engine:On("LayoutPresetChanged", function(name)
    local size = chat.LAYOUT_SIZES[name]
    if db and size then db.width, db.height = size[1], size[2] end
    if chat.active then handle:WhenSafe("layoutStyle", function() chat:Apply() end) end
end)

local function whenActive(fn)
    return function(...) if chat.active then fn(...) end end
end

handle = engine:RegisterModule(addonName, {
    title = "Chat",
    minApi = 1,
    version = 1,
    enabledByDefault = false,
    appearance = true,
    defaults = defaults,
    charDefaults = { history = {}, typed = {} },
    category = "Interface",
    command = "chat",
    description = "A flat look, web links, keyword highlights, a repeat filter, history and a copy box.",
    settings = settings,
    conflicts = { "ElvUI", "Prat-3.0", "Chatter", "Glass", "GlassChat", "Chattynator" },
    about = "A flat look for Blizzard's chat windows, web links, keyword highlights, a repeat filter, "
        .. "chat history and a copy box. Places the main chat window at the bottom left, or leaves it to "
        .. "Edit Mode, and styles the chat shortcut menu.",
    controls = {
        { label = function() return "Copy chat" end, action = function() copy("") end,
          description = "The selected window's lines, ready to copy. Also /auro chat copy." },
    },
    selfTest = function(add)
        local frames = chat.ChatFrames()
        if #frames == 0 then return add("fail", "No chat windows were found.") end
        add("pass", string.format("%d chat windows found.", #frames))
        if chat:IsPlacing() and frames[1] and frames[1].GetWidth then
            local width, height = frames[1]:GetWidth() or 0, frames[1]:GetHeight() or 0
            if width < 1 or height < 1 then add("warn", "The main chat window has no size.") end
        end
    end,
    setup = function(saved, store)
        repair(saved)
        chat.RepairHistory(store.char)
        db = saved
        chat.db, chat.store, chat.handle = saved, store, handle
        engine.Layout:Register(addonName, "window", {
            label = "Chat window",
            -- Blizzard Classic and Modern: the bottom left corner of Blizzard's first chat window.
            default = {
                aurochs = chat.DEFAULT_POSITION,
                classic = { point = "BOTTOMLEFT", relPoint = "BOTTOMLEFT", x = 35, y = 145 },
                modern = { point = "BOTTOMLEFT", relPoint = "BOTTOMLEFT", x = 35, y = 145 },
            },
            get = function() return db.position end,
            size = function() return db.width, db.height end,
            isActive = function() return chat:IsPlacing() end,
            apply = function()
                handle:WhenSafe("position", function() if chat.active then chat:ApplyPosition() end end)
            end,
        })
    end,
    onEnable = function()
        handle:RegisterEvent("PLAYER_ENTERING_WORLD", whenActive(function(_, isLogin, isReload)
            chat:ReplayHistory(isLogin == true or isReload == true)
            chat:RestoreTyped(isLogin == true or isReload == true)
            chat:Apply()
        end))
        handle:RegisterEvent("UPDATE_CHAT_WINDOWS", whenActive(function()
            handle:Coalesce("windows", function() if chat.active then chat:Apply() end end, 0.1)
        end))
        -- Before a logout or reload too, while the settings still have their defaults.
        handle:RegisterEvent("PLAYER_LEAVING_WORLD", whenActive(function() chat:SaveHistory() end))
        chat:WatchShown()
        chat:Apply(true)
    end,
    onDisable = function()
        -- Nothing is saved while off, so nothing is owed at the next login.
        chat.store.char.historyDue = nil
        chat:Apply(false)
    end,
    onProfile = function(saved)
        repair(saved)
        db = saved
        chat.db = saved
        chat:Apply()
    end,
    onCommand = onCommand,
})
