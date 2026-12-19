-- AuroClick's editor: its own flat window (question 1), opened from the
-- settings page or /auro click editor.
--   Bindings  the set in view, its bindings with Remove, and the form to add
--             one: record a click, the wheel or a key; choose an action; type
--             or find a spell (or drop one from the spellbook).
--   Frames    the unit buttons AuroClick binds, where each came from, and
--             exclusion by name.
-- The Blizzard Click Casting pause shows on top with its import buttons.
local addonName, click = ...
local engine = AuroEngine
local UI, Skin = engine.UI, engine.Skin

local E = { set = "general", kind = "spell", view = "bindings" }
click.Editor = E

local WIDTH, HEIGHT, PAD = 640, 560, 16
local ROW, SPELL_ROWS = 26, 6
local MODIFIER_KEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    LMETA = true, RMETA = true }

local function setChoices()
    local list = {}
    for _, set in ipairs(click.SETS) do list[#list + 1] = { value = set, label = click.SET_LABELS[set] } end
    return list
end

local function message(text)
    if E.frame then E.frame.message:SetText(text or "") end
end

-- The window ------------------------------------------------------------------------------------

local function buildBanner(frame)
    local banner = CreateFrame("Frame", nil, frame)
    banner:SetPoint("TOPLEFT", PAD, -44)
    banner:SetPoint("TOPRIGHT", -PAD, -44)
    banner:SetHeight(58)
    Skin:Flat(banner, "panel", "accent")
    banner.text = UI.Text(banner, "", "body", "text")
    banner.text:SetPoint("TOPLEFT", 8, -6)
    banner.text:SetPoint("RIGHT", -8, 0)
    banner.text:SetWordWrap(true)
    banner.import = UI.Button(banner, "Import", 110, 22, function()
        local _, text = click:ImportNative(false)
        message(text)
    end)
    banner.import:SetPoint("BOTTOMLEFT", 8, 6)
    UI.Tooltip(banner.import, "Import", "Copy Blizzard's spells, macros and clicks into All units. Your AuroClick "
        .. "actions on the same click are kept. Blizzard's settings are not changed.")
    banner.clear = UI.ConfirmButton(banner, "Import and clear", 150, 22, function()
        local _, text = click:ImportNative(true)
        message(text)
    end)
    banner.clear:SetPoint("LEFT", banner.import, "RIGHT", 8, 0)
    UI.Tooltip(banner.clear, "Import and clear", "Import, then reset Blizzard Click Casting to left Target and "
        .. "right Unit menu so AuroClick resumes. Only when every Blizzard binding was imported.")
    frame.banner = banner
end

local function buildTabs(frame)
    frame.bindingsTab = UI.Button(frame, "Bindings", 100, 24, function() E:Show("bindings") end)
    frame.framesTab = UI.Button(frame, "Frames", 100, 24, function() E:Show("frames") end)
    frame.setCycle = UI.Cycle(frame, 220, 24, setChoices, function() return E.set end, function(value)
        E.set = value
        E:Refresh()
    end)
    frame.profile = UI.Text(frame, "", "body", "muted")
    frame.profile:SetJustifyH("RIGHT")
end

local function buildList(frame)
    local area = UI.ScrollArea(frame)
    frame.area, frame.rows = area, {}
    frame.empty = UI.Text(area.content, "", "body", "muted")
    frame.empty:SetPoint("TOPLEFT", 4, -4)
    frame.empty:SetPoint("RIGHT", -4, 0)
    frame.empty:SetWordWrap(true)
end

local function row(frame, i)
    local entry = frame.rows[i]
    if entry then return entry end
    entry = CreateFrame("Frame", nil, frame.area.content)
    entry:SetHeight(ROW - 2)
    entry:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
    entry:SetPoint("RIGHT")
    Skin:Flat(entry, "control", "border")
    entry.combo = UI.Text(entry, "", "label", "accent")
    entry.combo:SetPoint("LEFT", 8, 0)
    entry.combo:SetWidth(150)
    entry.combo:SetWordWrap(false)
    entry.remove = UI.Button(entry, "Remove", 74, ROW - 6)
    entry.remove:SetPoint("RIGHT", -2, 0)
    entry.action = UI.Text(entry, "", "label", "text")
    entry.action:SetPoint("LEFT", entry.combo, "RIGHT", 8, 0)
    entry.action:SetPoint("RIGHT", entry.remove, "LEFT", -8, 0)
    entry.action:SetWordWrap(false)
    frame.rows[i] = entry
    return entry
end

local function buildForm(frame)
    local form = CreateFrame("Frame", nil, frame)
    form:SetPoint("BOTTOMLEFT", PAD, 34)
    form:SetPoint("BOTTOMRIGHT", -PAD, 34)
    form:SetHeight(254)
    frame.form = form
    form.header = UI.Header(form, "Add a binding")
    form.header:SetPoint("TOPLEFT")
    form.header:SetPoint("TOPRIGHT")

    -- Recording: click it with the button and modifiers you want, scroll over it, or arm the key.
    local capture = UI.Button(form, "", 260, 26)
    capture:SetPoint("TOPLEFT", 0, -44)
    capture:RegisterForClicks("AnyUp")
    capture:EnableMouseWheel(true)
    capture.onClick = function(_, mouseButton)
        if E.recordingKey then return end
        E:SetCombo(click:ComboFromClick(mouseButton))
    end
    capture:SetScript("OnMouseWheel", function(_, delta) E:SetCombo(click:ComboFromWheel(delta)) end)
    capture:SetScript("OnReceiveDrag", function() E:TakeCursor() end)
    UI.Tooltip(capture, "Record a click", "Click here with the mouse button and Shift, Ctrl or Alt you want, or "
        .. "scroll the wheel over it. Use Record a key for a keyboard key.")
    form.capture = capture

    local key = UI.Button(form, "Record a key", 120, 26)
    key:SetPoint("LEFT", capture, "RIGHT", 8, 0)
    key.onClick = function() E:RecordKey(not E.recordingKey) end
    key:SetScript("OnKeyDown", function(self, pressed)
        if pressed == "ESCAPE" then E:RecordKey(false); return end
        if MODIFIER_KEYS[pressed] then return end
        local combo = click:ComboFromKey(pressed)
        if combo then
            E:SetCombo(combo)
            E:RecordKey(false)
        else
            message(tostring(pressed) .. " cannot be bound; letters, numbers, F-keys, the numpad and navigation keys can.")
        end
    end)
    key:SetScript("OnHide", function() E:RecordKey(false) end)
    form.key = key

    form.kind = UI.Cycle(form, 200, 26, click.ACTION_TYPES, function() return E.kind end, function(value)
        E.kind = value
        E:RefreshForm()
    end)
    form.kind:SetPoint("TOPLEFT", 0, -80)

    form.value = UI.SearchBox(form, 300, 26, "Spell, item or macro")
    form.value:SetPoint("LEFT", form.kind, "RIGHT", 8, 0)
    form.value:SetMaxLetters(255)
    form.value:HookScript("OnTextChanged", function() E:RefreshSpells() end)
    form.value:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        E:BindCurrent()
    end)
    form.value:SetScript("OnReceiveDrag", function() E:TakeCursor() end)

    form.bind = UI.Button(form, "Bind", 90, 26, function() E:BindCurrent() end)
    form.bind:SetPoint("TOPRIGHT", 0, -80)

    form.spells = {}
    for i = 1, SPELL_ROWS do
        local button = UI.Button(form, "", 100, 22)
        button:SetPoint("TOPLEFT", 0, -112 - (i - 1) * 24)
        button:SetPoint("RIGHT", form, "RIGHT", 0, 0)
        button.label:SetJustifyH("LEFT")
        button.onClick = function(self)
            if not self.spell then return end
            E.kind = "spell"
            form.value:SetText(self.spell.name)
            form.value:ClearFocus()
            E:RefreshForm()
            if E.combo then E:BindCurrent() end
        end
        form.spells[i] = button
    end
    form.spellNote = UI.Text(form, "", "body", "muted")
    form.spellNote:SetPoint("TOPLEFT", 0, -114)
    form.spellNote:SetPoint("RIGHT")
end

local function build()
    local frame = UI.Window("AuroClickEditor", WIDTH, HEIGHT, "AuroClick bindings")
    buildBanner(frame)
    buildTabs(frame)
    buildList(frame)
    buildForm(frame)
    frame.message = UI.Text(frame, "", "body", "muted")
    frame.message:SetPoint("BOTTOMLEFT", PAD, 10)
    frame.message:SetPoint("RIGHT", -PAD, 0)
    frame.message:SetWordWrap(true)
    frame:SetScript("OnShow", function() E:Refresh() end)
    frame:SetScript("OnHide", function() E:RecordKey(false) end)
    E.frame = frame
    if click.db then UI.RememberPosition(frame, click.db.editor) end
    return frame
end

-- Layout ----------------------------------------------------------------------------------------

function E:Layout()
    local frame = self.frame
    local top = 44
    if frame.banner:IsShown() then top = top + 66 end
    frame.bindingsTab:ClearAllPoints()
    frame.bindingsTab:SetPoint("TOPLEFT", PAD, -top)
    frame.framesTab:ClearAllPoints()
    frame.framesTab:SetPoint("LEFT", frame.bindingsTab, "RIGHT", 6, 0)
    frame.setCycle:ClearAllPoints()
    frame.setCycle:SetPoint("LEFT", frame.framesTab, "RIGHT", 16, 0)
    frame.profile:ClearAllPoints()
    frame.profile:SetPoint("LEFT", frame.setCycle, "RIGHT", 8, 0)
    frame.profile:SetPoint("RIGHT", -PAD, 0)
    frame.area:ClearAllPoints()
    frame.area:SetPoint("TOPLEFT", PAD, -(top + 34))
    if self.view == "bindings" then
        frame.area:SetPoint("BOTTOMRIGHT", frame.form, "TOPRIGHT", 0, 8)
    else
        frame.area:SetPoint("BOTTOMRIGHT", -PAD, 34)
    end
end

-- Filling ---------------------------------------------------------------------------------------

local function fillBindings(frame)
    local entries = click:Entries(E.set)
    local index = click:KnownSpellIndex()
    for i, entry in ipairs(entries) do
        local line = row(frame, i)
        line.combo:SetText(click:ComboLabel(entry.combo))
        local text = click:ActionLabel(entry.action)
        if entry.isDefault then text = text .. "  (default)" end
        local inactive = false
        if entry.action.type == "spell" and not click:SpellKnown(entry.action.spell, index) then
            text, inactive = text .. "  (not learned)", true
        elseif click:IgnoredByBlizzard(entry.combo, entry.action, E.set) then
            text, inactive = text .. "  (ignored by Blizzard)", true
        end
        line.action:SetText(text)
        Skin:Text(line.action, (inactive or entry.isDefault) and "muted" or "text")
        line.remove:SetText(entry.isDefault and "Clear" or "Remove")
        line.remove.onClick = function()
            if entry.isDefault then
                -- A default goes by binding Do nothing over it.
                click:Bind(E.set, entry.combo, { type = "none" })
                message(click:ComboLabel(entry.combo) .. " does nothing now. Remove that to bring the default back.")
            else
                click:Unbind(E.set, entry.combo)
                message("Removed " .. click:ComboLabel(entry.combo) .. ".")
            end
            E:Refresh()
        end
        line:Show()
    end
    for i = #entries + 1, #frame.rows do frame.rows[i]:Hide() end
    frame.empty:SetShown(#entries == 0)
    frame.empty:SetText(E.set == "global"
        and "No Anywhere bindings. They are keys and the wheel that act on the unit under the mouse, in the world too."
        or "No bindings in this set.")
    return #entries
end

local function fillFrames(frame)
    local list = click:FrameList()
    for i, entry in ipairs(list) do
        local line = row(frame, i)
        line.combo:SetText(entry.name)
        line.action:SetText(table.concat(entry.sources, ", ") .. (entry.excluded and "  (excluded)" or ""))
        Skin:Text(line.action, entry.excluded and "muted" or "text")
        line.remove:SetText(entry.excluded and "Include" or "Exclude")
        line.remove:SetEnabled(entry.named)
        line.remove.onClick = function()
            local _, text = click:SetExcluded(entry.name, not entry.excluded)
            message(text)
            E:Refresh()
        end
        line:Show()
    end
    for i = #list + 1, #frame.rows do frame.rows[i]:Hide() end
    frame.empty:SetShown(#list == 0)
    frame.empty:SetText("No unit buttons yet. AuroUI's unit frames, Blizzard's and addons that use ClickCastFrames "
        .. "show here.")
    return #list
end

function E:Refresh()
    local frame = self.frame
    if not frame or not frame:IsShown() or not click.db then return end
    local status = click.nativeConflict and click:NativeStatus()
    frame.banner:SetShown(status ~= nil and status ~= false)
    if status then frame.banner.text:SetText(status) end
    frame.setCycle:SetShown(self.view == "bindings")
    frame.setCycle:Refresh()
    -- Bindings are kept per class, and per talent group with that option.
    local className = engine.SafeString((UnitClass("player")), "Class")
    frame.profile:SetText(className .. " bindings" .. (click.db.perSpec
        and (", " .. (click.specLabel or "this talent group")) or ""))
    frame.form:SetShown(self.view == "bindings")
    Skin:Flat(frame.bindingsTab, "control", self.view == "bindings" and "accent" or "border")
    Skin:Flat(frame.framesTab, "control", self.view == "frames" and "accent" or "border")
    self:Layout()
    local count = self.view == "bindings" and fillBindings(frame) or fillFrames(frame)
    frame.area.content:SetHeight(math.max(1, count * ROW))
    frame.area:Update()
    if self.view == "bindings" then self:RefreshForm() end
end

function E:RefreshForm()
    local form = self.frame and self.frame.form
    if not form then return end
    form.capture:SetText(self.combo and click:ComboLabel(self.combo) or "Click, scroll or drop a spell here")
    form.key:SetText(self.recordingKey and "Press a key..." or "Record a key")
    form.kind:Refresh()
    local needs = click.NEEDS_VALUE[self.kind] == true
    if needs then form.value:Enable() else form.value:Disable() end
    if not needs and form.value:GetText() ~= "" then form.value:SetText("") end
    form.value:UpdatePlaceholder()
    form.bind:SetEnabled(self.combo ~= nil)
    self:RefreshSpells()
end

function E:RefreshSpells()
    local form = self.frame and self.frame.form
    if not form then return end
    local found, problem = {}, nil
    if self.kind == "spell" then found, problem = click:SearchSpells(form.value:GetText(), SPELL_ROWS) end
    for i, button in ipairs(form.spells) do
        local spell = found[i]
        button.spell = spell
        button:SetShown(spell ~= nil)
        if spell then button:SetText(spell.name) end
    end
    form.spellNote:SetShown(self.kind == "spell" and #found == 0)
    form.spellNote:SetText(problem or "No learned spell matches. Type the spell's name or ID and press Bind.")
end

-- Actions ---------------------------------------------------------------------------------------

function E:SetCombo(combo)
    if not combo then return end
    if self.set == "global" and not click:IsKeyCombo(combo) then
        message("Anywhere bindings are keys and the wheel only.")
        return
    end
    self.combo = combo
    local existing = click:Set(self.set)[combo]
    message(existing and (click:ComboLabel(combo) .. " is bound to " .. click:ActionLabel(existing)
        .. " here; Bind replaces it.") or "")
    self:RefreshForm()
end

function E:RecordKey(on)
    local form = self.frame and self.frame.form
    if not form then return end
    self.recordingKey = on and true or nil
    form.key:EnableKeyboard(on and true or false)
    if form.key.SetPropagateKeyboardInput then pcall(form.key.SetPropagateKeyboardInput, form.key, not on) end
    self:RefreshForm()
end

-- A spell, item or macro dragged from the spellbook, bags or macro window.
function E:TakeCursor()
    if type(GetCursorInfo) ~= "function" then return end
    local kind, a, b, c, d = GetCursorInfo()
    local form = self.frame.form
    if kind == "spell" then
        local id = type(d) == "number" and d or (type(c) == "number" and c) or nil
        if not id and type(a) == "number" and type(GetSpellBookItemInfo) == "function" then
            local _, spellID = GetSpellBookItemInfo(a, b)
            id = spellID
        end
        local name = id and click:SpellName(id)
        if name then
            self.kind = "spell"
            form.value:SetText(name)
        end
    elseif kind == "item" then
        local name = type(b) == "string" and b:match("%[(.-)%]") or a
        self.kind = "item"
        form.value:SetText(tostring(name))
    elseif kind == "macro" and type(GetMacroInfo) == "function" then
        local name = GetMacroInfo(a)
        if name then
            self.kind = "macro"
            form.value:SetText(name)
        end
    end
    if ClearCursor then ClearCursor() end
    self:RefreshForm()
end

function E:BindCurrent()
    if not self.combo then return message("Record a click, the wheel or a key first.") end
    local form = self.frame.form
    local action, problem = click:MakeAction(self.kind, form.value:GetText())
    if not action then return message(problem) end
    local ok, text = click:Bind(self.set, self.combo, action)
    message(text)
    if ok then
        self.combo = nil
        form.value:SetText("")
    end
    self:Refresh()
end

-- Opening ---------------------------------------------------------------------------------------

function E:Show(view)
    if view then self.view = view end
    local frame = self.frame or build()
    if frame:IsShown() then self:Refresh() else frame:Show() end
end

function E:Toggle()
    if self.frame and self.frame:IsShown() then self.frame:Hide() else self:Show() end
end

function E:OnProfile()
    if self.frame and click.db then UI.RememberPosition(self.frame, click.db.editor) end
    self:Refresh()
end

function click:OpenEditor(view)
    if not self.db then return print("AuroClick: not ready yet.") end
    engine:MinimiseOptions()
    E:Show(view)
end
