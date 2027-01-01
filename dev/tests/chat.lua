-- M11: AuroChat. Blizzard's chat windows dressed and given back (art cleared
-- and restored, the panel, flat tabs, the edit box, the scroll bar, the
-- font, fading), the message filters (web links, keyword highlights, the
-- sound, the repeat filter, restricted text), link clicks, the copy box,
-- history saved on leaving the world and added back at login, the button modes, new
-- whisper windows, Blizzard's chat settings, repair, and everything released
-- when AuroChat turns off.
--
-- Blizzard frames are guarded: a field written onto one fails the test.
-- Usage: lua dev/tests/chat.lua
local client = dofile("dev/tests/support/client.lua")
local unpack = table.unpack or unpack

local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.IsLoggedIn = function() return false end
env.GetUnitName = function() return "Test Character" end
local state = {
    combat = false, errors = {}, output = {}, writes = {}, timers = {}, now = 100, sounds = {}, filters = {},
    callbacks = {}, sizes = { 14, 14, 14, 14 }, selected = nil, shift = false,
    cvars = { showTimestamps = "none", chatClassColorOverride = "2", whisperMode = "inline" },
}
env.print = function(message) state.output[#state.output + 1] = message end
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.GetTime = function() return state.now end
local function timer(fn)
    local t = { fn = fn }
    function t:Cancel() self.cancelled = true end
    state.timers[#state.timers + 1] = t
    return t
end
env.C_Timer = {
    After = function(_, fn) timer(fn) end,
    NewTimer = function(_, fn) return timer(fn) end,
    NewTicker = function(_, fn) local t = timer(fn); t.ticker = true; return t end,
}
-- Runs due timers; tickers run once per call.
local function runTimers()
    for _ = 1, 10 do
        local due = state.timers
        if #due == 0 then return end
        state.timers = {}
        local tickers = {}
        for _, t in ipairs(due) do
            if not t.cancelled then
                t.fn()
                if t.ticker and not t.cancelled then tickers[#tickers + 1] = t end
            end
        end
        if #state.timers == 0 then
            for _, t in ipairs(tickers) do state.timers[#state.timers + 1] = t end
            return
        end
        for _, t in ipairs(tickers) do state.timers[#state.timers + 1] = t end
    end
end
env.hooksecurefunc = function(object, method, hook)
    if type(object) == "string" then object, method, hook = env, object, method end
    local original = object[method]
    rawset(object, method, function(...)
        local result = { original(...) }
        hook(...)
        return unpack(result)
    end)
end

-- The client --------------------------------------------------------------------------------------

env.UnitName = function() return "Me" end
env.GetNormalizedRealmName = function() return "Realm" end
env.UnitClass = function() return "Mage", "MAGE" end
env.UnitGUID = function() return state.guid end
env.IsShiftKeyDown = function() return state.shift end
env.C_AddOns = { IsAddOnLoaded = function() return false end }
env.SOUNDKIT = { TELL_MESSAGE = 3081, RAID_WARNING = 8959, READY_CHECK = 8960 }
env.PlaySound = function(kit) state.sounds[#state.sounds + 1] = kit end
env.C_CVar = {
    GetCVar = function(name) return state.cvars[name] end,
    SetCVar = function(name, value) state.cvars[name] = value end,
}
env.ChatFrameUtil = {
    AddMessageEventFilter = function(event, fn)
        state.filters[event] = state.filters[event] or {}
        table.insert(state.filters[event], fn)
    end,
    RemoveMessageEventFilter = function(event, fn)
        for i, entry in ipairs(state.filters[event] or {}) do
            if entry == fn then table.remove(state.filters[event], i) return end
        end
    end,
}
env.EventRegistry = {
    RegisterCallback = function(_, event, fn, owner) state.callbacks[event] = { fn = fn, owner = owner } end,
}

local created = client.install(env)
client.methods.SetWordWrap = function() end
client.methods.SetFrameStrata = function(self, strata) self.strata = strata end
client.methods.SetAlpha = function(self, value) self.alpha = value end
client.methods.GetAlpha = function(self) return self.alpha or 1 end
client.methods.SetMultiLine = function(self, value) self.multiLine = value end
client.methods.HighlightText = function(self) self.highlighted = true end
client.methods.SetClampedToScreen = function(self, value) self.clamped = value end
client.methods.IsClampedToScreen = function(self) return self.clamped end
client.methods.SetClampRectInsets = function(self, ...) self.clampInsets = { ... } end
client.methods.GetClampRectInsets = function(self) return unpack(self.clampInsets or { 0, 0, 0, 0 }) end
client.methods.GetRight = function(self) return self.right or 300 end
client.methods.GetTextColor = function(self) return unpack(self.textColor or { 1, 1, 1, 1 }) end
-- Blizzard saves a chat window's place and size after its resize handle lets go.
env.FCF_SavePositionAndDimensions = function() end
-- Blizzard lays the chat dock's tabs out again.
state.dockUpdates = 0
env.FCF_DockUpdate = function() state.dockUpdates = state.dockUpdates + 1 end
-- Blizzard's menu system: Menu.ModifyMenu by menu tag.
state.menus = {}
env.Menu = { ModifyMenu = function(tag, fn) state.menus[tag] = fn end }
env.NORMAL_FONT_COLOR = { r = 1, g = 0.82, b = 0 }
env.CreateFont = function(name)
    local font = client.widget("Font", name)
    env[name] = font
    return font
end

-- Guarded Blizzard frames: AuroChat changes them only through their methods.
local mockFields = { rotation = true, thickness = true, startPoint = true, endPoint = true, parent = true, hidden = true, points = true, point = true, events = true, scripts = true,
    width = true, height = true, scale = true, alpha = true, level = true, text = true, strata = true,
    texture = true, allPoints = true, enabled = true, font = true, focused = true, fading = true,
    timeVisible = true, scrolled = true, messages = true, mouseOver = true, clamped = true, clampInsets = true,
    textColor = true, fontObject = true, colorTexture = true, vertexColor = true }
local function guard(frame, label)
    local base = getmetatable(frame)
    setmetatable(frame, { __index = base.__index, __newindex = function(t, key, value)
        if not mockFields[key] then state.writes[#state.writes + 1] = label .. "." .. tostring(key) end
        rawset(t, key, value)
    end })
    return frame
end
local function guarded(kind, name, parent, label)
    local frame = guard(client.widget(kind, name, parent), label or name or "?")
    if name then env[name] = frame end
    return frame
end
local function noWrites(where)
    assert(#state.writes == 0, where .. ": AuroChat wrote to a frame it does not own: "
        .. table.concat(state.writes, ", "))
end
-- A texture with Blizzard's file.
local function art(name, parent, file, label)
    local texture = guarded("Texture", name, parent, label)
    texture.texture = file
    return texture
end

local UIParent = env.UIParent
local FRAME_ART = { "Background", "TopLeftTexture", "BottomLeftTexture", "TopRightTexture", "BottomRightTexture",
    "LeftTexture", "RightTexture", "BottomTexture", "TopTexture" }
local TAB_ART = { "Left", "Middle", "Right", "ActiveLeft", "ActiveMiddle", "ActiveRight", "HighlightLeft",
    "HighlightMiddle", "HighlightRight" }

-- A button whose state textures come from its getters.
local function stateButton(button, files)
    local textures = {}
    for i, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
        textures[i] = art(nil, button, files[i], (button.name or "button") .. "." .. getter)
        rawset(button, getter, function() return textures[i] end)
    end
    return textures
end

-- One of Blizzard's chat windows, with its tab, edit box, scroll bar and art.
local windows = {}
local function chatWindow(id, docked)
    local name = "ChatFrame" .. id
    local frame = guarded("ScrollingMessageFrame", name, UIParent)
    frame.messages = {}
    rawset(frame, "isDocked", docked)
    rawset(frame, "GetID", function() return id end)
    rawset(frame, "AddMessage", function(self, text, r, g, b)
        table.insert(self.messages, { text, r, g, b })
    end)
    rawset(frame, "BackFillMessage", function(self, text, r, g, b)
        if #self.messages < self.maxLines then table.insert(self.messages, 1, { text, r, g, b }) end
    end)
    rawset(frame, "maxLines", 128)
    rawset(frame, "GetMaxLines", function(self) return self.maxLines end)
    rawset(frame, "SetMaxLines", function(self, count) rawset(self, "maxLines", count) end)
    rawset(frame, "GetNumMessages", function(self) return #self.messages end)
    rawset(frame, "GetMessageInfo", function(self, i) return unpack(self.messages[i] or {}) end)
    rawset(frame, "SetFading", function(self, value) self.fading = value end)
    rawset(frame, "GetFading", function(self) return self.fading end)
    rawset(frame, "SetTimeVisible", function(self, value) self.timeVisible = value end)
    rawset(frame, "GetTimeVisible", function(self) return self.timeVisible end)
    rawset(frame, "ScrollToTop", function(self) self.scrolled = "top" end)
    rawset(frame, "ScrollToBottom", function(self) self.scrolled = "bottom" end)
    frame.fading, frame.timeVisible = true, 120
    frame:SetFont("Fonts\\ARIALN.TTF", 14, "")
    frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 32, 95)
    for _, key in ipairs(FRAME_ART) do art(name .. key, frame, "art:" .. key) end
    local column = guarded("Frame", name .. "ButtonFrame", UIParent)
    rawset(frame, "buttonFrame", column)
    for _, key in ipairs(FRAME_ART) do art(name .. "ButtonFrame" .. key, column, "column:" .. key) end
    -- The tab.
    local tab = guarded("Button", name .. "Tab", UIParent)
    tab.text = name == "ChatFrame1" and "General" or ("Tab " .. id)
    for _, key in ipairs(TAB_ART) do rawset(tab, key, art(nil, tab, "tab:" .. key, name .. "Tab." .. key)) end
    local tabText = guarded("FontString", nil, tab, name .. "Tab.Text")
    tabText:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
    rawset(tab, "Text", tabText)
    -- The edit box, anchored as Blizzard's XML does.
    local edit = guarded("EditBox", name .. "EditBox", frame)
    rawset(frame, "editBox", edit)
    rawset(edit, "typedLines", {})
    rawset(edit, "AddHistoryLine", function(self, text) local lines = self.typedLines; lines[#lines + 1] = text end)
    -- Forever's ignoreArrows="true".
    rawset(edit, "altArrows", true)
    rawset(edit, "GetAltArrowKeyMode", function(self) return self.altArrows end)
    rawset(edit, "SetAltArrowKeyMode", function(self, value) rawset(self, "altArrows", value) end)
    edit.height = 32
    edit:SetFont("Fonts\\ARIALN.TTF", 14, "")
    edit:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -5, -2)
    for _, key in ipairs({ "Left", "Right", "Mid" }) do art(name .. "EditBox" .. key, edit, "edit:" .. key) end
    for _, key in ipairs({ "focusLeft", "focusRight", "focusMid" }) do
        rawset(edit, key, art(nil, edit, "edit:" .. key, name .. "EditBox." .. key))
    end
    for _, key in ipairs({ "header", "headerSuffix", "languageHeader", "prompt" }) do
        local label = guarded("FontString", nil, edit, name .. "EditBox." .. key)
        label:SetFont("Fonts\\ARIALN.TTF", 14, "")
        rawset(edit, key, label)
    end
    -- The scroll bar (MinimalScrollBar): atlases on the track and thumb.
    local bar = guarded("Frame", nil, frame, name .. ".ScrollBar")
    rawset(frame, "ScrollBar", bar)
    local track = guarded("Frame", nil, bar, name .. ".Track")
    rawset(bar, "Track", track)
    local thumb = guarded("Button", nil, track, name .. ".Thumb")
    rawset(track, "Thumb", thumb)
    for _, key in ipairs({ "Begin", "Middle", "End" }) do
        rawset(track, key, art(nil, track, nil, name .. ".Track." .. key))
        rawset(thumb, key, art(nil, thumb, nil, name .. ".Thumb." .. key))
    end
    for _, key in ipairs({ "Back", "Forward" }) do
        local stepper = guarded("Button", nil, bar, name .. "." .. key)
        rawset(stepper, "Texture", art(nil, stepper, nil, name .. "." .. key .. ".Texture"))
        rawset(bar, key, stepper)
    end
    local bottom = guarded("Button", nil, frame, name .. ".ScrollToBottomButton")
    rawset(frame, "ScrollToBottomButton", bottom)
    stateButton(bottom, {})
    windows[id] = frame
    return frame
end

-- Blizzard marks docked windows with isDocked = 1, undocked with nil.
local frame1, frame2, frame3 = chatWindow(1, 1), chatWindow(2, 1), chatWindow(3, nil)
-- Blizzard's size and clamp for the main window (its insets keep the button column on screen).
frame1.width, frame1.height, frame1.clamped, frame1.clampInsets = 430, 120, true, { -35, 35, 38, -50 }
-- The combat log's filter bar.
local quick = guarded("Frame", "CombatLogQuickButtonFrame_Custom", frame2)
quick.height = 24
rawset(frame2, "CombatLogQuickButtonFrame", quick)
art("CombatLogQuickButtonFrame_CustomTexture", quick, "quick:strip")
env.COMBATLOG = frame2
env.CHAT_FRAMES = { "ChatFrame1", "ChatFrame2", "ChatFrame3" }
env.NUM_CHAT_WINDOWS = 3
env.DEFAULT_CHAT_FRAME = frame1
env.GENERAL_CHAT_DOCK = {}
state.selected = frame1
env.FCFDock_GetSelectedWindow = function() return state.selected end
env.GetChatWindowInfo = function(id) return "Window " .. id, state.sizes[id] end
env.FCF_SetChatWindowFontSize = function(_, frame, size)
    local file, _, flags = frame:GetFont()
    frame:SetFont(file, size, flags)
    state.sizes[frame:GetID()] = size
end

-- Blizzard's chat buttons.
local menuButton = guarded("DropdownButton", "ChatFrameMenuButton", frame1.buttonFrame)
local menuArt = stateButton(menuButton, { "chat:up", "chat:down", "chat:disabled", "hilight" })
local channelButton = guarded("Button", "ChatFrameChannelButton", frame1.buttonFrame)
local quickButton = guarded("Button", "QuickJoinToastButton", UIParent)
local deafenButton = guarded("Button", "ChatFrameToggleVoiceDeafenButton", frame1.buttonFrame)
local nativeRow = { { "TOP", frame1.buttonFrame, "TOP", 0, -4 } }
for _, button in ipairs({ menuButton, channelButton, quickButton, deafenButton }) do
    button:SetPoint(unpack(nativeRow[1]))
end
local channelIcon = art(nil, channelButton, "chat:channel", "ChatFrameChannelButton.Icon")
rawset(channelButton, "Icon", channelIcon)
-- Tabs 1 and 2 are docked; the last of them is where the buttons go.
rawset(env.ChatFrame2Tab, "right", 400)
rawset(env.ChatFrame3Tab, "right", 900)

local libs = dofile("dev/tests/support/libs.lua")(env)
env.LibStub = libs.LibStub

-- AuroEngine and AuroChat --------------------------------------------------------------------------

local function load(path, addon, namespace)
    local chunk
    if setfenv then
        chunk = assert(loadfile(path))
        setfenv(chunk, env)
    else
        chunk = assert(loadfile(path, "t", env))
    end
    chunk(addon, namespace)
end
local engine, chat = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
end
env.AuroEngine = env.AuroEngine or engine
for _, file in ipairs({ "Blizzard", "Text", "Channels", "Skin", "Buttons", "History", "Dock", "Menu", "Check",
    "Core" }) do
    load("AuroChat/" .. file .. ".lua", "AuroChat", chat)
end
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
runTimers()
local function fire(event, ...)
    for _, frame in ipairs(created) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end
local function set(key, value)
    local ok, failure = engine:SetOption("AuroChat", key, value)
    assert(ok, failure)
    runTimers()
end
local function hasOutput(fragment)
    for _, line in ipairs(state.output) do
        if line:find(fragment, 1, true) then return true end
    end
    return false
end
local function setting(label)
    for _, module in ipairs(engine:GetModules()) do
        if module.name == "AuroChat" then
            for _, entry in ipairs(module.options.settings) do
                if entry.label == label then return entry end
            end
        end
    end
    error("no setting " .. label)
end
local function filterCount()
    local count = 0
    for _, list in pairs(state.filters) do count = count + #list end
    return count
end
-- Runs a message through the filters as Blizzard does: true hides it, else
-- the (maybe changed) text.
local lineID = 0
local function deliver(event, message, author, frame, extra, guid)
    lineID = lineID + 1
    local args = { message, author or "Someone-Realm", "", "", "", "", 0, 0, extra or "", 0, lineID, guid or "" }
    for _, filter in ipairs(state.filters[event] or {}) do
        local result = { filter(frame or frame1, event, unpack(args, 1, 12)) }
        if result[1] then return true end
        if result[2] ~= nil then args = { unpack(result, 2, 13) } end
    end
    return args[1]
end
-- A click on a link in a chat window, as Forever's OnHyperlinkClick and
-- SetItemRef do it: every link raises the first event, addon links the second.
local function click(link, button)
    state.callbacks["ChatFrame.OnHyperlinkClick"].fn(nil, frame1, link, "text", button or "LeftButton")
    if type(link) == "string" and link:find("^addon:") then
        state.callbacks.SetItemRef.fn(nil, link, "text", button or "LeftButton", frame1)
    end
end
local function command(text) env.SlashCmdList.AUROENGINE("chat " .. text) end
-- A numbered channel's line; returns the channel string Blizzard would show.
-- After the filters it does what Forever's MessageEventHandler and
-- ResolvePrefixedChannelName do: a string no longer than the channel's name
-- drops the line, and one without a number, a character and a space errors.
local function channelLine(channel, base)
    lineID = lineID + 1
    base = base or (type(channel) == "string" and channel:match("^%d+%. (.*)$")) or nil
    local args = { "hi " .. lineID, "Someone-Realm", "", channel, "", "", 0, 2, base or "Trade - City", 0, lineID }
    for _, filter in ipairs(state.filters.CHAT_MSG_CHANNEL or {}) do
        local result = { filter(frame1, "CHAT_MSG_CHANNEL", unpack(args, 1, 11)) }
        if result[1] then return true end
        if result[2] ~= nil then args = { unpack(result, 2, 12) } end
    end
    assert(args[8] == 2 and args[11] == lineID, "the number and line ID stay")
    if type(args[4]) ~= "string" then return args[4] end
    if base and #args[4] <= #base then return "dropped by Blizzard" end
    local prefix, name = args[4]:match("(%d+. )(.*)")
    return ((prefix .. name):gsub("|r", ""))
end
local function hexOf(color)
    return string.format("%02x%02x%02x", math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5),
        math.floor(color[3] * 255 + 0.5))
end

-- Off -----------------------------------------------------------------------------------------

assert(#state.errors == 0, state.errors[1])
assert(env.AuroChat == chat and chat.db, "AuroChat is set up")
assert(not engine:IsModuleEnabled("AuroChat"), "off until turned on")
assert(filterCount() == 0, "no filters while off")
assert(env.ChatFrame1Background.texture == "art:Background")
assert(state.callbacks.SetItemRef, "link clicks listen through EventRegistry")
noWrites("off")

-- On: the look ---------------------------------------------------------------------------------

frame1:AddMessage("Before AuroChat", 1, 1, 1)
assert(engine:SetModuleEnabled("AuroChat", true))
runTimers()
assert(#state.errors == 0, state.errors[1])
assert(chat.active, "on")
local selfTest = dofile("dev/tests/support/selftest.lua")
assert(selfTest(engine, "AuroChat"):find("^pass %d+ chat windows found%.$"), selfTest(engine, "AuroChat"))
-- CHT-03 and CHT-05: through Blizzard's message filters only.
assert(filterCount() == #chat.MESSAGE_EVENTS + #chat.REPEAT_EVENTS + 1, "one filter per event, and channel names")
-- CHT-01: Blizzard's art cleared, the panel behind each window.
for _, key in ipairs(FRAME_ART) do
    assert(env["ChatFrame1" .. key].texture == nil, key .. " cleared")
    assert(env["ChatFrame1ButtonFrame" .. key].texture == nil, "button column " .. key .. " cleared")
end
assert(env.CombatLogQuickButtonFrame_CustomTexture.texture == nil, "the filter bar's strip cleared")
-- Art whose file cannot be read is left alone: it could not be given back.
local unreadable = art(nil, frame1, nil, "unreadable")
unreadable.texture = nil
chat.ClearArt(unreadable, true)
assert(not chat.ArtCleared(unreadable), "unreadable art is not cleared")
local panel1 = chat.panels[frame1]
assert(panel1 and not panel1.hidden, "a panel behind the main window")
assert(panel1.parent == frame1 and panel1.level == 0, "the panel sits under the window's text")
local pad = chat.db.padding
assert(panel1.points[1][1] == "TOPLEFT" and panel1.points[1][4] == -pad and panel1.points[1][5] == pad)
assert(panel1.points[2][1] == "BOTTOMRIGHT" and panel1.points[2][4] == pad + 10, "room for the scroll bar")
assert(panel1.points[2][5] == -pad - 32, "room for the edit box under the window")
local panel2 = chat.panels[frame2]
assert(panel2.points[1][5] == pad + engine.Pixel:Snap(24), "the combat log's filter bar inside the panel")
-- The edit box fills the reserved area.
local edit1 = frame1.editBox
assert(edit1.points[1][1] == "TOPLEFT" and edit1.points[1][2] == frame1 and edit1.points[1][5] == -pad)
assert(edit1.points[2][1] == "TOPRIGHT" and edit1.points[2][4] == pad + 10)
for _, key in ipairs({ "Left", "Right", "Mid" }) do
    assert(env["ChatFrame1EditBox" .. key].texture == nil, "edit box " .. key .. " cleared")
end
assert(edit1.focusMid.texture == nil, "focus art cleared")
local plate = chat.editPlates[edit1]
assert(plate and not plate.hidden and plate.allPoints == edit1, "a flat edit box")
edit1:SetFocus()
assert(select(2, engine.Skin:GetRoles(plate)) == "accent", "an accent border while typing")
edit1:ClearFocus()
assert(select(2, engine.Skin:GetRoles(plate)) == "border")
-- CHT-02: flat tabs, the selected one marked.
local tab1, tab2 = env.ChatFrame1Tab, env.ChatFrame2Tab
for _, key in ipairs(TAB_ART) do assert(tab1[key].texture == nil, "tab " .. key .. " cleared") end
local plate1, plate2 = chat.tabPlates[tab1], chat.tabPlates[tab2]
assert(plate1 and not plate1.hidden and not plate1.marker.hidden, "the selected tab is marked")
assert(plate2.marker.hidden, "other docked tabs are not")
assert(not chat.tabPlates[env.ChatFrame3Tab].marker.hidden, "an undocked window is its own selection")
state.selected = frame2
tab2.scripts.OnClick(tab2)
assert(plate1.marker.hidden and not plate2.marker.hidden, "the marker follows the dock's selection")
state.selected = frame1
tab1.scripts.OnClick(tab1)
-- The scroll bar's atlases go to alpha 0, with thin fills of AuroChat's own.
assert(frame1.ScrollBar.Track.Middle.alpha == 0 and frame1.ScrollBar.Track.Thumb.Middle.alpha == 0)
assert(frame1.ScrollBar.Back.Texture.alpha == 0 and frame1.ScrollToBottomButton:GetNormalTexture().alpha == 0)
assert(chat.glyphs[frame1.ScrollToBottomButton] and not chat.glyphs[frame1.ScrollToBottomButton].hidden)
-- CHT-02: the chat menu button's files cleared, a glyph instead.
assert(menuArt[1].texture == nil and menuArt[4].texture == nil, "menu button art cleared")
local glyph = chat.glyphs[menuButton]
assert(glyph and glyph.texture:find("menu.tga", 1, true), "a menu glyph")
-- The font: the AuroUI font at Blizzard's saved size.
local auroFont = engine.Media:GetFont(nil, "AuroChat")
assert(frame1.font[1] == auroFont and frame1.font[2] == 14, "the AuroUI font at Blizzard's size")
assert(edit1.font[1] == auroFont and edit1.header.font[1] == auroFont, "and in the edit box")
-- Fading.
assert(frame1.fading == true and frame1.timeVisible == 60)
noWrites("on")

-- CHT-09: Blizzard's message size, kept in the AuroUI font.
setting("Main chat message size").set(16)
assert(state.sizes[1] == 16 and frame1.font[1] == auroFont and frame1.font[2] == 16, "size through Blizzard")
assert(setting("Main chat message size").get() == 16)
frame1:SetFont("Fonts\\FRIZQT__.TTF", 12, "")
assert(frame1.font[1] == auroFont and frame1.font[2] == 12, "Blizzard's SetFont keeps the AuroUI font")
frame1:SetFont("Fonts\\ARIALN.TTF", 14, "")
set("fontFlags", "OUTLINE")
assert(frame1.font[3] == "OUTLINE")
set("fontFlags", "")

-- The text: links, keywords, the sound --------------------------------------------------------

local accent = hexOf(engine.Skin:GetColors("AuroChat").accent)
local out = deliver("CHAT_MSG_SAY", "see https://example.com/a.")
assert(out == "see |cff" .. accent .. "|Haddon:AuroChat:url:https://example.com/a|h[https://example.com/a]|h|r.",
    "a web link, without the full stop: " .. tostring(out))
out = deliver("CHAT_MSG_GUILD", "visit www.example.org now")
assert(out:find("|Haddon:AuroChat:url:www.example.org|h", 1, true), "www links too")
assert(deliver("CHAT_MSG_GUILD", "an email@www.example.org") == "an email@www.example.org", "not inside an address")
out = deliver("CHAT_MSG_PARTY", "hi me, Meat is here")
assert(out == "hi |cff" .. accent .. "me|r, Meat is here", "my name, whole words only: " .. out)
assert(#state.sounds == 0, "no sound unless asked")
-- Blizzard's markup is opaque.
local link = "|cff1eff00|Hitem:1234::::|h[Me Sword]|h|r"
assert(deliver("CHAT_MSG_GUILD", link .. " for me") == link .. " for |cff" .. accent .. "me|r",
    "links stay as they are")
assert(deliver("CHAT_MSG_WHISPER", "me and |Kq1|k") == "me and |Kq1|k", "Battle.net tokens: left alone")
assert(deliver("CHAT_MSG_SAY", "nothing here") == "nothing here")
-- Keywords and the sound, once per line and every 3 seconds at most.
set("keywords", "raid, Onyxia")
set("keywordSound", true)
out = deliver("CHAT_MSG_GUILD", "onyxia raid tonight")
assert(out == "|cff" .. accent .. "onyxia|r |cff" .. accent .. "raid|r tonight", out)
assert(#state.sounds == 1 and state.sounds[1] == 3081, "the whisper sound")
deliver("CHAT_MSG_GUILD", "raid again")
assert(#state.sounds == 1, "not twice within 3 seconds")
state.now = state.now + 5
-- A line Blizzard shows in two windows runs the filter twice: one sound.
local id = lineID + 1
deliver("CHAT_MSG_GUILD", "raid in two", nil, frame1)
lineID = id - 1
deliver("CHAT_MSG_GUILD", "raid in two", nil, frame3)
assert(#state.sounds == 2, "one sound per line")
-- The combat log is never changed.
assert(deliver("CHAT_MSG_SAY", "raid", nil, frame2) == "raid", "the combat log is left alone")
-- A failing transform is reported, and the message shows unchanged.
local transform = chat.Transform
chat.Transform = function() error("boom") end
local warnings = engine.Log:Count("warn")
assert(deliver("CHAT_MSG_SAY", "raid failing") == "raid failing")
assert(engine.Log:Count("warn") == warnings + 1, "reported")
chat.Transform = transform
-- What I wrote makes no sound, whichever way the client says it is mine.
state.now = state.now + 5
deliver("CHAT_MSG_GUILD", "raid from me", "Me-Realm")
state.guid = "Player-1-ME"
deliver("CHAT_MSG_GUILD", "raid from me", "Me Surname", nil, nil, "Player-1-ME")
deliver("CHAT_MSG_WHISPER_INFORM", "raid to Bob", "Bob-Realm", nil, nil, "Player-1-BOB")
assert(#state.sounds == 2, "no sound for my own lines")
-- A hidden repeat makes none either.
deliver("CHAT_MSG_CHANNEL", "WTS raid", "Loud-Realm", nil, "Trade")
assert(#state.sounds == 3)
state.now = state.now + 5
assert(deliver("CHAT_MSG_CHANNEL", "WTS raid", "Loud-Realm", nil, "Trade") == true)
assert(#state.sounds == 3, "a hidden repeat plays nothing")
set("keywordSound", false)
set("keywords", "")
-- A name with a surname: the first name alone stands out too.
env.UnitName = function() return "Me Surname" end
assert(deliver("CHAT_MSG_PARTY", "hi me") == "hi |cff" .. accent .. "me|r")
env.UnitName = function() return "Me" end

-- CHT-03: link clicks open the copy box.
click("addon:AuroChat:url:https://example.com/a")
local box = env.AuroChatCopy
assert(box and not box.hidden and box.edit.text == "https://example.com/a" and box.edit.highlighted, "copy the link")
assert(box.search.hidden, "no search for a single link")
box.edit:SetText("typed over")
assert(box.edit.text == "https://example.com/a", "the box is for copying")
box:Hide()
click("item:1234")
assert(box.hidden, "other links are Blizzard's")

-- CHT-11: short channel names; CHT-12: Alt-click invite ------------------------------------------

assert(channelLine("2. Trade - City") == "2. T", "short by default")
assert(channelLine("1. General - Elwynn Forest", "General - Elwynn Forest") == "1. G")
assert(channelLine("4. LookingForGroup") == "4. LFG")
assert(channelLine("5. MyGuildAlts") == "5. MyGuildAlts", "unknown channels keep their name")
assert(channelLine(secret) == secret, "restricted names pass untouched")
set("shortChannels", "number")
assert(channelLine("2. Trade - City") == "2. " and channelLine("5. MyGuildAlts") == "5. ")
set("shortChannels", "full")
assert(channelLine("2. Trade - City") == "2. Trade - City", "Blizzard's")
set("shortChannels", "short")
state.alt, state.invited = false, {}
env.IsAltKeyDown = function() return state.alt end
env.C_PartyInfo = { InviteUnit = function(name) state.invited[#state.invited + 1] = name end }
click("player:Bob-Realm:12:WHISPER")
assert(#state.invited == 0, "a plain click is Blizzard's")
state.alt = true
click("player:Bob-Realm:12:WHISPER")
assert(state.invited[1] == "Bob-Realm", "Alt-click invites")
click("item:1234")
click(secret)
click("player:Bob-Realm:12:WHISPER", "RightButton")
assert(#state.invited == 1, "only player links")
set("altInvite", false)
click("player:Bob-Realm:12:WHISPER")
assert(#state.invited == 1, "off")
set("altInvite", true)
env.C_PartyInfo = { InviteUnit = function() error("blocked") end }
assert(not chat.AltInvite("player:Bob-Realm"), "a failed invite is reported, not raised")
state.alt = false

-- The repeat filter ------------------------------------------------------------------------------

assert(deliver("CHAT_MSG_CHANNEL", "WTS stuff", "Spam-Realm", nil, "Trade") == "WTS stuff")
assert(deliver("CHAT_MSG_CHANNEL", "wts  STUFF", "Spam-Realm", nil, "Trade") == true, "a repeat is hidden")
assert(deliver("CHAT_MSG_CHANNEL", "WTS stuff", "Spam-Realm", nil, "General") == "WTS stuff", "per channel")
assert(deliver("CHAT_MSG_CHANNEL", "WTS stuff", "Other-Realm", nil, "Trade") == "WTS stuff", "per sender")
assert(deliver("CHAT_MSG_SAY", "hello", "Me-Realm") == "hello")
assert(deliver("CHAT_MSG_SAY", "hello", "Me-Realm") == "hello", "my own messages always show")
assert(deliver("CHAT_MSG_SAY", "hello", "Me Surname", nil, nil, "Player-1-ME") == "hello")
assert(deliver("CHAT_MSG_SAY", "hello", "Me Surname", nil, nil, "Player-1-ME") == "hello", "nor with a surname")
assert(deliver("CHAT_MSG_GUILD", "same", "Spam-Realm") == "same")
assert(deliver("CHAT_MSG_GUILD", "same", "Spam-Realm") == "same", "guild chat is not filtered")
state.now = state.now + 31
assert(deliver("CHAT_MSG_CHANNEL", "WTS stuff", "Spam-Realm", nil, "Trade") == "WTS stuff", "after the window")
set("repeatFilter", false)
assert(deliver("CHAT_MSG_CHANNEL", "WTS stuff", "Spam-Realm", nil, "Trade") == "WTS stuff", "off: all show")
set("repeatFilter", true)
noWrites("text")

-- CHT-03 and CHT-07: copy and history -----------------------------------------------------------

frame1:AddMessage("|cffff0000Red|r says |Hplayer:Bob|h[Bob]|h hi", 1, 0, 0)
command("copy")
assert(not box.hidden and not box.search.hidden, "copy the selected window")
assert(box.edit.text == "Before AuroChat\nRed says [Bob] hi", "plain text: " .. tostring(box.edit.text))
assert(box.title.text == "Copy chat: General")
box.search:SetText("bob")
assert(box.edit.text == "Red says [Bob] hi", "the search keeps matching lines")
command("copy before")
assert(box.edit.text == "Before AuroChat", "/auro chat copy text searches")
box:Hide()

-- CHT-07: history read on leaving the world (a logout, a reload, a loading screen), added back once at login.
frame1:AddMessage("|Kq9|k whispers: hi", 1, 1, 1)
for i = 1, 5 do frame1:AddMessage("line " .. i, 0.5, 0.5, 0.5) end
set("historyLines", 10)
fire("PLAYER_LEAVING_WORLD")
local history = chat.store.char.history
assert(frame1.maxLines == 200 and frame3.maxLines == 200 and frame2.maxLines == 128,
    "room for the lines to copy, but not in the combat log")
assert(#history == 7, "the main window's lines, without Battle.net tokens: " .. #history)
assert(history[1].text == "Before AuroChat" and history[7].text == "line 5" and history[7].r == 0.5)
set("historyLines", 10)
chat.store.char.history = {}
for i = 1, 12 do frame1:AddMessage("more " .. i) end
fire("PLAYER_LEAVING_WORLD")
assert(#chat.store.char.history == 10 and chat.store.char.history[10].text == "more 12", "the last lines only")
-- The next login.
frame1.messages = {}
frame1:AddMessage("Message of the day")
chat.store.char.history[1].text = "|Hplayer:Bob-Realm:77:SAY:|h[Bob]|h says: more 3"
chat.store.char.typed = { "/say old" }
chat.store.char.historyDue = true
fire("PLAYER_ENTERING_WORLD", true, false)
assert(env.ChatFrame1EditBox.typedLines[1] == "/say old" and env.ChatFrame2EditBox.typedLines[1] == "/say old",
    "typed lines back in every edit box")
assert(#chat.store.char.typed == 1, "restoring does not count as typing")
assert(#frame1.messages == 12 and frame1.messages[1][1] == "|Hplayer:Bob-Realm|h[Bob]|h says: more 3",
    "history added back, without last session's line IDs")
assert(frame1.messages[12][1] == "Message of the day", "above this login's own lines")
assert(frame1.messages[11][1] == chat.HISTORY_MARKER, "then the marker")
fire("PLAYER_ENTERING_WORLD", false, false)
assert(#frame1.messages == 12, "once per session")
-- The self-check: the last session owed a history, and it was there (it once
-- saved nothing, with no error).
assert(chat.store.char.historyDue == true and engine.Checks:Store()["AuroChat:history.kept"].p == 1)
-- CHT-11: sent lines kept for the Up arrow.
local typedBox = env.ChatFrame1EditBox
assert(typedBox.altArrows == false, "the plain Up arrow works")
typedBox:AddHistoryLine("/say hello")
typedBox:AddHistoryLine("/say hello")
typedBox:AddHistoryLine("|Kq9|k secret")
env.ChatFrame2EditBox:AddHistoryLine("/w Bob hi")
assert(#chat.store.char.typed == 3 and chat.store.char.typed[3] == "/w Bob hi",
    "sent lines kept once, without Battle.net tokens: " .. #chat.store.char.typed)
for i = 1, chat.TYPED_LIMIT + 5 do typedBox:AddHistoryLine("/say " .. i) end
assert(#chat.store.char.typed == chat.TYPED_LIMIT and chat.store.char.typed[1] == "/say 6", "the newest lines only")
set("typedHistory", false)
assert(#chat.store.char.typed == 0, "turning it off forgets the lines")
assert(typedBox.altArrows == true, "and gives Blizzard's arrow keys back")
typedBox:AddHistoryLine("/say off")
assert(#chat.store.char.typed == 0, "nothing kept while off")
set("typedHistory", true)
local typedChar = { typed = { "/say a", 5, "" } }
chat.RepairHistory(typedChar)
assert(#typedChar.typed == 1 and typedChar.typed[1] == "/say a", "repaired typed lines")
fire("PLAYER_LEAVING_WORLD")
assert(#chat.store.char.history == 10, "the marker is never saved")
for _, line in ipairs(chat.store.char.history) do assert(line.text ~= chat.HISTORY_MARKER) end
-- A battleground can keep the whole window from addons: the saved lines stay.
do
    local readInfo, countLines = frame1.GetMessageInfo, frame1.GetNumMessages
    rawset(frame1, "GetMessageInfo", function() error("a table that cannot be accessed while tainted") end)
    fire("PLAYER_LEAVING_WORLD")
    assert(#chat.store.char.history == 10, "unreadable lines do not empty the history")
    rawset(frame1, "GetNumMessages", function() error("a table that cannot be accessed while tainted") end)
    fire("PLAYER_LEAVING_WORLD")
    assert(#chat.store.char.history == 10, "nor does an unreadable count")
    rawset(frame1, "GetMessageInfo", readInfo)
    rawset(frame1, "GetNumMessages", countLines)
end
command("clear")
assert(#chat.store.char.history == 0 and hasOutput("chat history cleared"))
assert(chat.store.char.historyDue == nil, "cleared by hand: nothing owed")
set("history", false)
fire("PLAYER_LEAVING_WORLD")
assert(#chat.store.char.history == 0, "nothing saved with history off")
set("history", true)
-- A logout closes the UI: AuroChat's hooks stop reading settings, which lose their defaults then.
local keptLines = #chat.store.char.history
frame1:AddMessage("after leaving")
fire("PLAYER_LOGOUT")
assert(engine.closing == true)
assert(#chat.store.char.history == keptLines, "nothing read at PLAYER_LOGOUT")
engine.closing = nil -- the test goes on as a new session would

-- Buttons, the edit box, Shift+wheel ---------------------------------------------------------------

-- CHT-08: on mouseover (the default) a docked window's button column hides.
runTimers()
assert(frame1.buttonFrame.alpha == 0, "the docked button column hides")
assert(frame3.buttonFrame.alpha == nil, "an undocked one is Blizzard's to fade")
assert(menuButton.alpha == 0 and quickButton.alpha == 0, "the buttons in the tab row fade with it")
menuButton.mouseOver = true
runTimers()
assert(frame1.buttonFrame.alpha == 1 and menuButton.alpha == 1 and quickButton.alpha == 1, "a hovered button shows the row")
menuButton.mouseOver = false
runTimers()
assert(menuButton.alpha == 0 and frame1.buttonFrame.alpha == 0)
frame1.mouseOver = true
runTimers()
assert(frame1.buttonFrame.alpha == 1, "and shows on mouseover")
assert(quickButton.alpha == 1 and channelButton.alpha == 1, "with the buttons")
frame1.mouseOver = false
set("buttons", "hidden")
assert(menuButton.parent ~= frame1.buttonFrame and channelButton.parent ~= frame1.buttonFrame, "parked")
assert(quickButton.alpha == 0, "the social button faded")
assert(frame1.buttonFrame.alpha == 1 and menuButton.alpha == 1, "the column's and button's alpha given back")
set("buttons", "shown")
assert(menuButton.parent == frame1.buttonFrame and channelButton.parent == frame1.buttonFrame, "back")
assert(quickButton.alpha == 1, "the social button back")
set("buttons", "mouseover")
runTimers()
assert(chat.glyphs[quickButton] and chat.glyphs[channelButton], "flat glyphs on the social and channel buttons")
assert(channelIcon.alpha == 0, "Blizzard's channel picture hidden")
-- The edit box above the window, and back.
set("editBoxTop", true)
assert(edit1.points[1][1] == "BOTTOMLEFT" and edit1.points[1][3] == "TOPLEFT", "above the tabs")
assert(chat.panels[frame1].points[2][5] == -pad, "no room reserved below")
set("editBoxTop", false)
set("editBoxArea", false)
assert(edit1.points[1][1] == "TOPLEFT" and edit1.points[1][4] == -5 and edit1.points[1][5] == -2, "Blizzard's place")
set("editBoxArea", true)
-- Shift+wheel.
frame1.scripts.OnMouseWheel(frame1, 1)
assert(frame1.scrolled == nil, "the wheel alone is Blizzard's")
state.shift = true
frame1.scripts.OnMouseWheel(frame1, 1)
assert(frame1.scrolled == "top")
frame1.scripts.OnMouseWheel(frame1, -1)
assert(frame1.scrolled == "bottom")
state.shift = false
-- Settings off: flat tabs and edit box, the AuroUI font, fading.
set("flatTabs", false)
assert(tab1.Left.texture == "tab:Left" and plate1.hidden, "Blizzard's tabs back")
set("flatTabs", true)
assert(tab1.Left.texture == nil and not plate1.hidden)
set("sharedFont", false)
assert(frame1.font[1] == "Fonts\\ARIALN.TTF" and frame1.font[2] == 16, "Blizzard's font at the saved size")
set("sharedFont", true)
-- CHT-10: flat tabs' names in the AuroUI font at the tab text size; the dock is laid out again.
local tabText = env.ChatFrame1Tab.Text
assert(tabText.font[1] == auroFont and tabText.font[2] == 11, "the AuroUI font at 11")
local docks = state.dockUpdates
set("tabFontSize", 14)
assert(tabText.font[2] == 14 and state.dockUpdates == docks + 1, "a new size lays the dock out again")
set("fade", false)
assert(state.dockUpdates == docks + 1, "only a change of the tab font does")
set("fade", true)
set("flatTabs", false)
assert(tabText.font[1] == "Fonts\\FRIZQT__.TTF" and tabText.font[2] == 10, "Blizzard's tabs keep Blizzard's font")
assert(setting("Tab text size").disabled(), "it needs flat tabs")
set("flatTabs", true)
assert(tabText.font[2] == 14)
set("tabFontSize", 11)
set("fade", false)
assert(frame1.fading == false)
set("fade", true)
noWrites("settings")

-- New whisper windows are dressed.
local frame4 = chatWindow(4, 1)
table.insert(env.CHAT_FRAMES, "ChatFrame4")
runTimers()
assert(env.ChatFrame4Background.texture == nil and chat.panels[frame4], "a new window is dressed")
frame4.editBox:AddHistoryLine("/say from the new window")
assert(chat.store.char.typed[#chat.store.char.typed] == "/say from the new window", "what is typed there is kept")

-- CHT-01: the main window's place (review decision 1, reversed) -----------------------------------

local Layout = engine.Layout
local column1 = frame1.buttonFrame
local function at(x, y) return frame1.points[1][1] == "BOTTOMLEFT" and frame1.points[1][2] == UIParent
    and frame1.points[1][3] == "BOTTOMLEFT" and frame1.points[1][4] == x and frame1.points[1][5] == y end
assert(at(8, 48) and frame1.width == 380 and frame1.height == 92, "Aurochs: 8, 48 at 380 x 92")
assert(frame1.clamped == false and frame1.clampInsets[1] == 0 and frame1.clampInsets[4] == 0, "unclamped")
assert(column1.points[1][1] == "TOPLEFT" and column1.points[1][2] == chat.panels[frame1]
    and column1.points[1][3] == "TOPRIGHT" and column1.points[2][3] == "BOTTOMRIGHT", "the column off the panel")
-- The buttons sit in the tab row, right of the last docked tab, in order.
local function rowAt(button, anchor, gap)
    local p = button.points[1]
    return #button.points == 1 and p[1] == "LEFT" and p[2] == anchor and p[3] == "RIGHT"
        and math.abs(p[4] - engine.Pixel:Px(gap, button)) < 0.01 and p[5] == 0
end
local tab2 = env.ChatFrame2Tab
assert(rowAt(quickButton, tab2, 4) and rowAt(channelButton, quickButton, 2) and rowAt(deafenButton, channelButton, 2)
    and rowAt(menuButton, deafenButton, 2), "the chat buttons in the tab row")
-- A tab opened or closed moves the row.
rawset(env.ChatFrame2Tab, "right", 250)
chat:RefreshTabs()
assert(rowAt(quickButton, env.ChatFrame1Tab, 4), "the row follows the last tab")
rawset(env.ChatFrame2Tab, "right", 400)
chat:RefreshTabs()
assert(rowAt(quickButton, tab2, 4))
-- More tabs than fit: the row follows Blizzard's overflow arrow, not a tab scrolled out of sight.
local overflow = guarded("Button", nil, UIParent, "dock.overflowButton")
env.GENERAL_CHAT_DOCK.overflowButton = overflow
chat:RefreshTabs()
assert(rowAt(quickButton, overflow, 4), "after the overflow arrow")
overflow:Hide()
chat:RefreshTabs()
assert(rowAt(quickButton, tab2, 4))
-- Blizzard anchors one again: put back next frame, its anchors kept to give back.
menuButton:ClearAllPoints()
menuButton:SetPoint("BOTTOM", frame1.buttonFrame, "BOTTOM", 0, 6)
runTimers()
assert(rowAt(menuButton, deafenButton, 2), "a button put back in the row")
-- AuroPanel's strip lifts it to 92.
Layout:SetInset("Panel", "BOTTOM", 44)
runTimers()
assert(at(8, 92), "the panel's inset")
Layout:SetInset("Panel", "BOTTOM", nil)
runTimers()
-- The mover.
local chatEntry = Layout:GetEntry("AuroChat:window")
assert(chatEntry and chatEntry.spec.isActive(), "the chat window is on the layout editor")
local chatWidth, chatHeight = chatEntry.spec.size()
assert(chatWidth == 380 and chatHeight == 92)
chat.db.position.x = 100
chatEntry.spec.apply()
runTimers()
assert(at(100, 48), "a drag places the window")
assert(Layout:Reset("AuroChat"))
runTimers()
assert(chat.db.position.x == 8 and at(8, 48), "reset")
-- Blizzard Classic and Modern: Blizzard's first chat window's corner and height,
-- with Blizzard's button column and its buttons shown; Aurochs brings back its own.
for _, name in ipairs({ "classic", "modern" }) do
    assert(Layout:ApplyLayout(name))
    runTimers()
    assert(chat.db.position.x == 35 and chat.db.position.y == 145 and at(35, 145), name)
    local size = name == "modern" and 170 or 120
    assert(chat.db.width == 300 and chat.db.height == size and frame1.width == 300 and frame1.height == size,
        name .. ": Blizzard's height, clear of bar 2")
    assert(not (column1.points[1] and column1.points[1][2] == chat.panels[frame1]) and not chat.rowPlaced,
        name .. ": Blizzard's column")
    assert(not rowAt(menuButton, deafenButton, 2) and menuButton.points[1][2] == column1, name .. ": buttons in it")
    assert(column1.alpha == 1 and menuButton.alpha == 1 and not engine.ModuleHandle.IsTicking(chat.handle, "buttons"),
        name .. ": shown, not on mouseover")
    assert(chat.db.buttons == "mouseover", name .. ": the saved choice kept")
end
assert(Layout:ApplyLayout("aurochs"))
runTimers()
assert(chat.db.position.x == 8 and at(8, 48))
assert(chat.db.width == 380 and chat.db.height == 92 and frame1.width == 380, "Aurochs' size")
assert(column1.points[1][2] == chat.panels[frame1] and rowAt(menuButton, deafenButton, 2), "the Aurochs tab row")
assert(engine.ModuleHandle.IsTicking(chat.handle, "buttons"), "mouseover again")
-- Blizzard re-anchors, resizes and clamps it (Edit Mode's layout, its chat code): put back next frame.
frame1:ClearAllPoints()
frame1:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 35, 145)
frame1:SetSize(440, 130)
frame1:SetClampedToScreen(true)
column1:ClearAllPoints()
column1:SetPoint("TOPRIGHT", frame1, "TOPLEFT", -2, 0)
runTimers()
assert(at(8, 48) and frame1.width == 380 and frame1.clamped == false, "put back")
assert(column1.points[1][2] == chat.panels[frame1], "the column put back")
-- Blizzard's resize handle sets the size.
frame1.width, frame1.height = 500, 150
env.FCF_SavePositionAndDimensions(frame1)
assert(chat.db.width == 500 and chat.db.height == 150, "the resize is saved")
-- A save straight after Blizzard's own resize is not the player's.
frame1:SetSize(600, 300)
env.FCF_SavePositionAndDimensions(frame1)
runTimers()
assert(chat.db.width == 500 and frame1.width == 500, "Blizzard's resize is undone, not saved")
set("width", 380)
set("height", 92)
assert(frame1.width == 380 and frame1.height == 92, "the size settings")
-- Edit Mode gets Blizzard's newest position, size, clamp and column.
engine.EditMode:Set(true)
runTimers()
assert(at(35, 145) and frame1.width == 600 and frame1.height == 300, "Edit Mode gets Blizzard's window")
assert(frame1.clamped == true and frame1.clampInsets[1] == -35, "and its clamp")
assert(column1.points[1][1] == "TOPRIGHT" and column1.points[1][2] == frame1, "and its column")
assert(menuButton.points[1][1] == "BOTTOM" and menuButton.points[1][5] == 6 and channelButton.points[1][1] == "TOP"
    and channelButton.points[1][2] == column1, "and its buttons")
env.FCF_SavePositionAndDimensions(frame1)
assert(chat.db.width == 380, "Edit Mode's saves are its own")
engine.EditMode:Set(false)
runTimers()
assert(at(8, 48) and frame1.width == 380 and frame1.clamped == false and column1.points[1][2] == chat.panels[frame1],
    "placed again after Edit Mode")
assert(rowAt(quickButton, tab2, 4) and rowAt(menuButton, deafenButton, 2), "the buttons back in the tab row")
-- Placement handed back to Blizzard and Edit Mode.
set("managePosition", false)
assert(at(35, 145) and frame1.width == 600 and frame1.clamped == true and column1.points[1][2] == frame1)
assert(not chatEntry.spec.isActive() and setting("Chat window width").disabled(), "no mover, no size")
assert(menuButton.points[1][1] == "BOTTOM" and quickButton.points[1][1] == "TOP" and quickButton.points[1][2] == column1
    and channelButton.points[1][2] == column1, "the buttons with Blizzard")
frame1:SetSize(450, 140)
runTimers()
assert(frame1.width == 450, "Blizzard's to size")
set("managePosition", true)
assert(at(8, 48) and frame1.width == 380, "placed again")
command("reset")
assert(hasOutput("chat window position and size reset"))
assert(chat.db.height == 92 and frame1.height == 92, "the slider step holds the default height")
noWrites("position")

-- The chat shortcut menu in the AuroUI look -------------------------------------------------------

local modifyMenu = state.menus.MENU_CHAT_SHORTCUTS
assert(modifyMenu, "the chat menu is modified")
local acquired, released, initializers = nil, nil, {}
local child = { AddInitializer = function(_, fn) initializers[#initializers + 1] = fn end,
    EnumerateElementDescriptions = function() return ipairs({}) end }
local root = { AddMenuAcquiredCallback = function(_, fn) acquired = fn end,
    AddMenuReleasedCallback = function(_, fn) released = fn end,
    EnumerateElementDescriptions = function() return ipairs({ child }) end }
modifyMenu(channelButton, root)
assert(acquired == nil, "other menus keep Blizzard's look")
modifyMenu(menuButton, root)
assert(acquired and released)
local menuBackground = guarded("Texture", nil, nil, "menu.background")
rawset(menuBackground, "GetAtlas", function() return "common-dropdown-bg" end)
local menu = guarded("Frame", nil, UIParent, "menu")
local attached, reinitialized = {}, 0
rawset(menu, "GetRegions", function() return menuBackground end)
rawset(menu, "AttachTexture", function()
    attached[#attached + 1] = client.widget("Texture")
    return attached[#attached]
end)
rawset(menu, "ReinitializeAll", function() reinitialized = reinitialized + 1 end)
acquired(menu)
local chatColors = engine.Skin:GetColors("AuroChat")
assert(#initializers == 1, "rows are styled as they show")
assert(menuBackground.alpha == 0 and #attached == 5 and not attached[1].hidden, "a flat surface over Blizzard's")
assert(attached[1].colorTexture[1] == chatColors.window[1] and attached[2].colorTexture[1] == chatColors.border[1])
-- A row: its label, a second (muted) text, the highlight and the submenu arrow.
local label = guarded("FontString", nil, nil, "row.fontString")
label:SetFont("Fonts\\FRIZQT__.TTF", 12, "")
label.textColor, label.text = { 1, 0.82, 0, 1 }, "Settings"
local hint = guarded("FontString", nil, nil, "row.hint")
hint:SetFont("Fonts\\FRIZQT__.TTF", 12, "")
hint.textColor = { 1, 1, 1, 1 }
local row = guarded("Button", nil, menu, "row")
rawset(row, "fontString", label)
rawset(row, "highlight", guarded("Texture", nil, row, "row.highlight"))
rawset(row, "arrow", guarded("Texture", nil, row, "row.arrow"))
rawset(row, "GetRegions", function() return label, hint end)
initializers[1](row, child, menu)
assert(label.textColor[1] == chatColors.text[1] and hint.textColor[1] == chatColors.muted[1], "palette text")
assert(label.fontObject and label.fontObject.font[1] == engine.Media:GetFont(nil, "AuroChat")
    and label.fontObject.font[2] == 12, "the AuroUI font at the row's size")
assert(row.highlight.colorTexture[1] == chatColors.hover[1] and row.arrow.texture:find("expand_more", 1, true))
chat:Repaint()
assert(reinitialized > 0, "new colors repaint the open menu")
released(menu)
assert(menuBackground.alpha == 1 and attached[1].hidden, "Blizzard's background back on release")
noWrites("menu")

-- Blizzard's chat settings on the page.
assert(setting("Timestamps").get() == "none")
setting("Timestamps").set("%H:%M ")
assert(state.cvars.showTimestamps == "%H:%M ")
state.cvars.chatClassColorOverride = "odd"
assert(setting("Class-colored names").get() == "2", "an unknown value reads as Blizzard's default")
setting("Whispers").set("popout")
assert(state.cvars.whisperMode == "popout")

-- Commands.
command("keywords mana, heal")
assert(chat.db.keywords == "mana, heal" and hasOutput("keywords: mana, heal"))
command("bogus")
assert(hasOutput("use /auro chat"))

-- Repair -----------------------------------------------------------------------------------------

local saved = chat.db
saved.padding, saved.buttons, saved.backgroundAlpha, saved.keywords, saved.fade = 2.5, "maybe", 3, 5, "yes"
local fixed = chat:Repair(saved)
assert(#fixed == 5 and saved.padding == 4 and saved.buttons == "mouseover" and saved.backgroundAlpha == 0.6)
assert(saved.keywords == "" and saved.fade == true)
saved.position, saved.width = { x = "left" }, 5000
fixed = chat:Repair(saved)
assert(#fixed == 2 and saved.position.point == "BOTTOMLEFT" and saved.position.x == 8 and saved.width == 380,
    "a damaged position and size")
local char = { history = { { text = "ok" }, "bad", { text = 5 } } }
chat.RepairHistory(char)
assert(#char.history == 1 and char.history[1].text == "ok")

-- Off: everything given back ---------------------------------------------------------------------

assert(engine:SetModuleEnabled("AuroChat", false))
runTimers()
assert(#state.errors == 0, state.errors[1])
assert(not chat.active and filterCount() == 0, "the filters are removed")
for _, frame in ipairs({ frame1, frame2, frame3, frame4 }) do
    local name = frame:GetName()
    for _, key in ipairs(FRAME_ART) do
        assert(env[name .. key].texture == "art:" .. key, name .. key .. " given back")
    end
    assert(chat.panels[frame].hidden, name .. "'s panel hidden")
    assert(frame.font[1] == "Fonts\\ARIALN.TTF", name .. "'s font given back")
    assert(frame.fading == true and frame.timeVisible == 120, name .. "'s fading given back")
    assert(frame.ScrollBar.Track.Middle.alpha == 1 and frame.ScrollToBottomButton:GetNormalTexture().alpha == 1)
end
assert(env.CombatLogQuickButtonFrame_CustomTexture.texture == "quick:strip")
assert(tab1.Left.texture == "tab:Left" and plate1.hidden, "tabs given back")
assert(env.ChatFrame1EditBoxMid.texture == "edit:Mid" and edit1.focusMid.texture == "edit:focusMid")
assert(chat.editPlates[edit1].hidden)
assert(edit1.altArrows == true and frame1.maxLines == 128, "the arrow keys and line limit given back")
assert(edit1.points[1][1] == "TOPLEFT" and edit1.points[1][4] == -5 and edit1.points[1][5] == -2,
    "the edit box goes back to Blizzard's place")
assert(edit1.font[1] == "Fonts\\ARIALN.TTF" and edit1.header.font[1] == "Fonts\\ARIALN.TTF")
assert(menuArt[1].texture == "chat:up" and menuArt[4].texture == "hilight" and glyph.hidden, "the menu button")
assert(frame1.buttonFrame.alpha == 1 and menuButton.parent == frame1.buttonFrame)
assert(at(35, 145) and frame1.width == 450 and frame1.height == 140 and frame1.clamped == true
    and frame1.clampInsets[1] == -35, "the main window back with Blizzard")
assert(column1.points[1][1] == "TOPRIGHT" and column1.points[1][2] == frame1, "the column back")
assert(menuButton.points[1][1] == "BOTTOM" and quickButton.points[1][2] == column1, "the buttons back")
assert(not chatEntry.spec.isActive(), "no mover while off")
frame1:SetSize(460, 140)
runTimers()
assert(frame1.width == 460, "the size hooks are inert")
assert(not engine.ModuleHandle.IsTicking(chat.handle, "buttons"), "the button watch stops")
-- Inert: no filters, hooks do nothing, nothing saved.
frame1:SetFont("Fonts\\FRIZQT__.TTF", 12, "")
assert(frame1.font[1] == "Fonts\\FRIZQT__.TTF", "the SetFont hook is inert")
state.shift = true
frame1.scrolled = nil
frame1.scripts.OnMouseWheel(frame1, 1)
assert(frame1.scrolled == nil, "Shift+wheel is inert")
state.shift = false
chat.store.char.history = {}
fire("PLAYER_LEAVING_WORLD")
assert(#chat.store.char.history == 0, "no history while off")
click("addon:AuroChat:url:https://example.com")
assert(box.hidden, "links inert while off")
noWrites("off again")
assert(#state.errors == 0, state.errors[1])

-- A real logout, in the client's order: leaving the world, then AceDB strips the
-- defaults, then PLAYER_LOGOUT. The history is in the saved variables after it.
assert(engine:SetModuleEnabled("AuroChat", true))
runTimers()
frame1:AddMessage("kept over a logout")
fire("PLAYER_LEAVING_WORLD")
libs.logout()
fire("PLAYER_LOGOUT")
engine.closing = nil
local savedChar = env.AuroEngineDB.namespaces.AuroChat.char[engine.characterKey]
local lastSaved = savedChar and savedChar.history and savedChar.history[#savedChar.history]
assert(lastSaved and lastSaved.text == "kept over a logout", "the history survives AceDB's logout cleanup")

-- Lines that arrive: the self-check finds a line by its ID in a window set to
-- show it, and reports three missing in a row (a filter that makes Blizzard
-- drop the line raises no error).
do
    local shownKey, realTimers = "AuroChat:line.shown CHANNEL", state.timers
    state.timers = {}
    engine.Log:Init()
    rawset(frame1, "IsEventRegistered", function(_, event) return event == "CHAT_MSG_CHANNEL" or event == "CHAT_MSG_SAY" end)
    rawset(frame1, "channelList", { "Trade - City" })
    rawset(frame1, "zoneChannelList", { 2 })
    local id = 5000
    local function arrive(show, base, zone, event)
        id = id + 1
        fire(event or "CHAT_MSG_CHANNEL", "hi", "Someone-Realm", "", "2. Trade - City", "", "", zone or 0, 2,
            base or "Trade - City", 0, id)
        if show then frame1:AddMessage("|Hplayer:Someone-Realm:" .. id .. ":CHANNEL:2|h[Someone]|h: hi") end
        runTimers()
    end
    local store = engine.Checks:Store()
    arrive(true)
    assert(store[shownKey] and store[shownKey].p == 1 and store[shownKey].f == 0)
    for _ = 1, 5 do arrive(false) end
    assert(store[shownKey].f == 0, "rests after a line that showed")
    state.now = state.now + 61
    arrive(false)
    arrive(false)
    assert(store[shownKey].f == 0, "two missing lines are not a failure yet")
    arrive(false)
    assert(store[shownKey].f == 1 and store[shownKey].l == "f")
    local last = engine.Log.entries[#engine.Log.entries]
    assert(last.event == "check.failed" and last.module == "AuroChat" and last.context, "a failure is logged with its context")
    -- A channel no window shows, and a line a window hides as a repeat, are fine.
    state.now = state.now + 61
    for _ = 1, 4 do arrive(false, "Secret Club") end
    assert(store[shownKey].f == 1)
    -- The zone channel number is enough, as for Blizzard.
    arrive(true, "Trade - Elsewhere", 2)
    assert(store[shownKey].p == 2)
    -- A window with lines that cannot be read proves nothing.
    arrive(true, nil, nil, "CHAT_MSG_SAY")
    assert(store["AuroChat:line.shown SAY"].p == 1)
    state.now = state.now + 61
    frame1:AddMessage(nil)
    for _ = 1, 4 do arrive(false) end
    assert(store[shownKey].f == 1, "unsure is not a failure")
    state.timers = realTimers
end
assert(#state.errors == 0, state.errors[1])

print("AuroChat: the look on and off, filters (links, keywords, sound, repeats, restricted text), link clicks, channel names, Alt-click invite, copy, history (and over a real logout), the copy button and tab menu, button modes, the edit box, Shift+wheel, new windows, Blizzard's settings, repair and release passed")
