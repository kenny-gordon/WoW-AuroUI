-- Chat history and copying (CHT-07, CHT-11, CHT-03).
--
-- History: the main window's lines are read from Blizzard's own buffer when
-- the character leaves the world (a logout, a reload or a loading screen),
-- kept per character, and added back once at the next login. Not at
-- PLAYER_LOGOUT: AceDB strips the defaults from saved settings first, so the
-- "Keep chat history" switch reads as off there and nothing was ever kept. Nothing hooks AddMessage (hooking it
-- taints chat). Lines with restricted values or Battle.net
-- name tokens (|K, valid for one session only) are never kept.
--
-- Copying: any window's lines as plain text in a box to select and copy,
-- with a search that keeps only the lines that match; links clicked in chat
-- open the same box with the link alone.
local addonName, chat = ...
local engine = AuroEngine
local UI, Skin = engine.UI, engine.Skin
local SafeNumber = engine.SafeNumber
local isString = chat.IsString

chat.HISTORY_MARKER = "-- end of chat history --"

-- Lines a window holds now, oldest first: { text, r, g, b }.
function chat.ReadLines(frame, limit)
    local lines = {}
    local okCount, count = chat.Try(frame, "GetNumMessages")
    count = okCount and SafeNumber(count) or 0
    local first = limit and math.max(1, count - limit + 1) or 1
    for i = first, count do
        local ok, text, r, g, b = chat.Try(frame, "GetMessageInfo", i)
        if ok and isString(text) and text ~= "" then
            lines[#lines + 1] = { text = text, r = SafeNumber(r, 1), g = SafeNumber(g, 1), b = SafeNumber(b, 1) }
        end
    end
    return lines
end

local function keepable(text)
    return not text:find("|K", 1, true) and not text:find(chat.HISTORY_MARKER, 1, true)
end

-- On leaving the world: the main window's last lines into the character's history.
function chat:SaveHistory()
    local store = self.store
    if not (store and self.active) or engine.closing then return end
    if not self.db.history then
        store.char.history = {}
        return
    end
    local frame = chat.Named("ChatFrame1")
    if not frame then return end
    local kept = {}
    for _, line in ipairs(chat.ReadLines(frame)) do
        if keepable(line.text) then kept[#kept + 1] = line end
    end
    local saved = {}
    for i = math.max(1, #kept - self.db.historyLines + 1), #kept do saved[#saved + 1] = kept[i] end
    store.char.history = saved
end

-- A player link ends in the line's ID, which the client counts anew each
-- session: kept, a right-click on an old name could report another player's line.
local function withoutLineIDs(text)
    return (text:gsub("|H(player:[^:|]+):[^|]*|h", "|H%1|h"))
end

-- Once per session, at login or a reload: the saved lines back into the
-- main window, above what it already shows (a login's first messages). Turned on mid-session, AuroChat skips it: old lines would
-- land under the live ones.
local replayed = false
function chat:ReplayHistory(atLogin)
    -- historyDue: the last session kept a history, so some must be here now.
    if not replayed and atLogin and self.active and self.store then
        local char = self.store.char
        if self.db.history and char.historyDue then
            engine:Verify(addonName, "history.kept", type(char.history) == "table" and #char.history > 0,
                "Chat history was on last session but nothing was saved.")
        end
        char.historyDue = self.db.history and true or nil
    end
    if replayed or not (self.active and self.db.history and self.store) then return end
    replayed = true
    if not atLogin then return end
    local history = self.store.char.history
    local frame = chat.Named("ChatFrame1")
    if type(history) ~= "table" or #history == 0 or not frame then return end
    local lines = {}
    for _, line in ipairs(history) do
        if type(line) == "table" and isString(line.text) and keepable(line.text) then
            lines[#lines + 1] = { withoutLineIDs(line.text), SafeNumber(line.r, 1), SafeNumber(line.g, 1),
                SafeNumber(line.b, 1) }
        end
    end
    if #lines == 0 then return end
    local muted = Skin:GetColors(addonName).muted
    lines[#lines + 1] = { chat.HISTORY_MARKER, muted[1], muted[2], muted[3] }
    -- BackFillMessage adds above the oldest line, so the newest goes first.
    for i = #lines, 1, -1 do
        local line = lines[i]
        frame:BackFillMessage(line[1], line[2], line[3], line[4])
    end
end

function chat:ClearHistory()
    if self.store then
        self.store.char.history, self.store.char.historyDue = {}, nil
        self.store.char.typed = {}
    end
end

-- Typed history (CHT-11): what you sent from the edit boxes comes back to
-- the Up arrow after a reload or the next login. Blizzard adds every sent
-- line with the edit box's AddHistoryLine; a post-hook keeps a copy. Its edit
-- boxes remember 32 lines.
chat.TYPED_LIMIT = 32
local restoring = false

local function keepTyped(_, text)
    local store = chat.store
    if restoring or not (store and chat.db.typedHistory) or not isString(text) or text == ""
        or text:find("|K", 1, true) then return end
    local typed = store.char.typed
    if typed[#typed] == text then return end
    typed[#typed + 1] = text
    while #typed > chat.TYPED_LIMIT do table.remove(typed, 1) end
end

-- Every dressed window's edit box, whisper windows opened later included.
function chat.WatchTyped(edit)
    chat.Hook(edit, "AddHistoryLine", "typedHistory", keepTyped)
end

local typedRestored = false
function chat:RestoreTyped(atLogin)
    if typedRestored or not (self.active and self.db.typedHistory and self.store) then return end
    typedRestored = true
    if not atLogin then return end
    local typed = self.store.char.typed
    if #typed == 0 then return end
    restoring = true
    for _, frame in ipairs(chat.ChatFrames()) do
        local edit = chat.EditBox(frame)
        if edit and type(edit.AddHistoryLine) == "function" then
            for _, text in ipairs(typed) do pcall(edit.AddHistoryLine, edit, text) end
        end
    end
    restoring = false
end

-- The history saved for this character, repaired: plain lines only.
function chat.RepairHistory(char)
    local typed = {}
    if type(char.typed) == "table" then
        for _, text in ipairs(char.typed) do
            if type(text) == "string" and text ~= "" then typed[#typed + 1] = text end
        end
    end
    while #typed > chat.TYPED_LIMIT do table.remove(typed, 1) end
    char.typed = typed
    if type(char.history) ~= "table" then
        char.history = {}
        return
    end
    local clean = {}
    for _, line in ipairs(char.history) do
        if type(line) == "table" and type(line.text) == "string" and line.text ~= "" then clean[#clean + 1] = line end
    end
    char.history = clean
end

-- The copy box ----------------------------------------------------------------------------------

local window

local function fit()
    local edit, area = window.edit, window.area
    edit:SetWidth(area:Width())
    area.content:SetHeight(math.max(edit:GetHeight() or 1, area:GetHeight() or 1))
    area:Update()
end

local function ensureWindow()
    if window then return window end
    window = UI.Window("AuroChatCopy", 560, 420, "Copy chat")
    engine.Appearance:SetOwner(window, addonName)
    window.search = UI.SearchBox(window, 200, 22, "Keep lines with...")
    window.search:SetPoint("TOPRIGHT", -36, -8)
    window.search:HookScript("OnTextChanged", function(self, typed)
        if typed and window.source then chat:CopyChat(window.source, self:GetText()) end
    end)
    window.area = UI.ScrollArea(window)
    window.area:SetPoint("TOPLEFT", 16, -40)
    window.area:SetPoint("BOTTOMRIGHT", -12, 12)
    local edit = CreateFrame("EditBox", nil, window.area.content)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(0)
    edit:SetPoint("TOPLEFT")
    engine.Media:SetFont(edit, "label")
    Skin:Text(edit, "text")
    edit:SetScript("OnEscapePressed", function() window:Hide() end)
    -- The box is for copying: typing puts the text back.
    edit:SetScript("OnTextChanged", function(self, typed)
        if typed and window.text and self:GetText() ~= window.text then self:SetText(window.text) end
        fit()
    end)
    window.edit = edit
    window.area:HookScript("OnSizeChanged", fit)
    window:HookScript("OnHide", function() window.source, window.text = nil, nil end)
    return window
end

-- Opens the copy box with text selected. multiLine shows the search and
-- scrolls to the end (a window's lines); a single value (a link) shows alone.
-- typing: the search changed the text, and keeps the focus.
function chat:ShowCopy(title, text, multiLine, typing)
    ensureWindow()
    window.title:SetText(title)
    window.search:SetShown(multiLine and true or false)
    if not multiLine then window.source = nil end
    window.text = text
    window.edit:SetText(text)
    window:Show()
    fit()
    window.area:Scroll(multiLine and window.area:GetRange() or 0)
    if not typing then
        window.edit:SetFocus()
        window.edit:HighlightText()
    end
end

-- A window's lines as plain text; query keeps lines that contain it.
function chat:CopyChat(frame, query)
    frame = frame or self.SelectedFrame()
    if not frame then return false end
    query = isString(query) and query:lower() or ""
    local out = {}
    for _, line in ipairs(chat.ReadLines(frame, self.db.copyLines)) do
        local text = chat.Plain(line.text)
        if query == "" or text:lower():find(query, 1, true) then out[#out + 1] = text end
    end
    local okTab, label = chat.Try(chat.Tab(frame), "GetText")
    local title = "Copy chat" .. ((okTab and isString(label) and label ~= "") and (": " .. label) or "")
    local typing = window ~= nil and window:IsShown() and window.source == frame
    ensureWindow()
    if not typing then window.search:SetText(query) end
    self:ShowCopy(title, table.concat(out, "\n"), true, typing)
    window.source = frame
    return true
end

function chat.SelectedFrame()
    local selected = rawget(_G, "FCFDock_GetSelectedWindow")
    local dock = rawget(_G, "GENERAL_CHAT_DOCK")
    if type(selected) == "function" and dock then
        local ok, frame = pcall(selected, dock)
        if ok and type(frame) == "table" then return frame end
    end
    return rawget(_G, "SELECTED_CHAT_FRAME") or chat.Named("ChatFrame1")
end

function chat:HideCopy()
    if window then window:Hide() end
end
