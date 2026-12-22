-- The main chat window's place (CHT-01): AuroChat
-- puts ChatFrame1 (the dock) on its own spot at a saved size. The engine
-- anchors it (Layout:PlaceNative), so the layout editor's mover moves it,
-- Edit Mode gets Blizzard's own position back while it is open, and the
-- window returns when Edit Mode closes.
--
-- Blizzard sets the window's size, clamp and button column again from Edit
-- Mode and its chat code. Those are put back on the next frame, and
-- Blizzard's newer values are kept to give back when AuroChat lets go.
-- Placed, the chat buttons (social, channels, voice, menu) sit in the tab
-- row right of the last docked tab; the button column is
-- left empty beside the panel. Turning off Place the chat window hands all of
-- it back to Edit Mode.
local addonName, chat = ...
local engine = AuroEngine
local SafeNumber = engine.SafeNumber
local Try = chat.Try
local unpack = unpack or table.unpack

-- Aurochs: 380 x 92 at 8, 48. With its padding (4) and edit box area (32) the
-- panel runs from 12 to 144, as the three action bar rows. y is above AuroPanel's strip, which the engine adds as the
-- bottom inset (44), as for the action bars.
chat.DEFAULT_POSITION = { point = "BOTTOMLEFT", relPoint = "BOTTOMLEFT", x = 8, y = 48 }
chat.SIZE_LIMITS = { width = { 200, 1000, true }, height = { 60, 600, true } }
-- Each layout's window size: Aurochs as above; Blizzard Classic and Modern take
-- the height of Blizzard's first chat window in their Edit Mode layouts
-- (measured at 1080p). Blizzard's 430 width runs under bar 2 and Modern's
-- player frame, unseen as its chat has no background; AuroUI's window has one,
-- so it ends short of bar 2 (x 360).
chat.LAYOUT_SIZES = { aurochs = { 380, 92 }, classic = { 300, 120 }, modern = { 300, 170 } }

-- Blizzard Classic and Modern leave the chat buttons where Blizzard draws
-- them: shown, in the button column left of the window.
function chat:BlizzardColumn()
    return engine.Layout:IsBlizzard()
end

-- Blizzard's values while AuroChat holds the window: size, clamp, the
-- column's anchors (and whether Blizzard has moved the column since), and
-- each chat button's anchors in the tab row the same way.
local native = { row = {}, rowMoved = {} }
local applying = false
local pending = false

local function mainFrame() return chat.Named("ChatFrame1") end

local function number(object, method, fallback)
    local ok, value = Try(object, method)
    return ok and SafeNumber(value) or fallback
end

-- The window's scale against UIParent's: sizes and offsets are saved in
-- UIParent units and set in the window's own.
local function ratio(frame)
    local value = number(frame, "GetEffectiveScale", 1) / number(UIParent, "GetEffectiveScale", 1)
    return value > 0 and value or 1
end

function chat:IsPlacing()
    return self.active and self.db and self.db.managePosition and mainFrame() ~= nil or false
end

local function editing() return engine.EditMode and engine.EditMode:IsActive() or false end

-- Several changes from Blizzard in one frame put the window back once.
local function queue()
    if pending or not chat.handle then return end
    pending = true
    chat.handle:Coalesce("dock", function()
        pending = false
        if chat.active then chat:ApplyPosition() end
    end, 0)
end

local function apply(fn)
    applying = true
    local ok, failure = pcall(fn)
    applying = false
    if not ok then chat.Report("dock", failure) end
end

-- Size ------------------------------------------------------------------------------------------

local function readSize(frame)
    local width, height = number(frame, "GetWidth"), number(frame, "GetHeight")
    if width and height and width > 0 and height > 0 then return { width, height } end
end

local function setSize(frame, on)
    if on then
        native.size = native.size or readSize(frame)
        local scale = ratio(frame)
        local width, height = chat.db.width / scale, chat.db.height / scale
        local current = readSize(frame)
        if current and math.abs(current[1] - width) < 0.01 and math.abs(current[2] - height) < 0.01 then return end
        apply(function() frame:SetSize(width, height) end)
    elseif native.size then
        local size = native.size
        native.size = nil
        apply(function() frame:SetSize(size[1], size[2]) end)
    end
end

-- Clamping: Blizzard clamps the window with insets that keep its button
-- column and edit box on screen, which would push a window near the edge off
-- its spot. Placed, it is unclamped with no insets.

local function readClamp(frame)
    local ok, clamped = Try(frame, "IsClampedToScreen")
    local read, left, right, top, bottom = Try(frame, "GetClampRectInsets")
    left, right, top, bottom = SafeNumber(left), SafeNumber(right), SafeNumber(top), SafeNumber(bottom)
    return { clamped = ok and clamped == true, insets = read and left and right and top and bottom
        and { left, right, top, bottom } or nil }
end

local function setClamp(frame, on)
    if on then
        native.clamp = native.clamp or readClamp(frame)
        apply(function()
            frame:SetClampedToScreen(false)
            frame:SetClampRectInsets(0, 0, 0, 0)
        end)
    elseif native.clamp then
        local clamp = native.clamp
        native.clamp = nil
        apply(function()
            if clamp.insets then frame:SetClampRectInsets(unpack(clamp.insets)) end
            frame:SetClampedToScreen(clamp.clamped)
        end)
    end
end

-- The button column: Blizzard keeps it left of the window, off screen when
-- the window sits at the edge; placed, it hangs (empty) off the panel's right side.

local function readPoints(region)
    local list = {}
    local ok, count = Try(region, "GetNumPoints")
    for i = 1, (ok and SafeNumber(count) or 0) do
        local read, point, relative, relPoint, x, y = Try(region, "GetPoint", i)
        if read and point ~= nil then list[#list + 1] = { point, relative, relPoint, x, y } end
    end
    return list
end

local function setPoints(region, list)
    apply(function()
        region:ClearAllPoints()
        for _, p in ipairs(list) do region:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
    end)
end

local function placeColumn(frame, on)
    local column = chat.ButtonFrame(frame)
    if not column then return end
    if on then
        if not native.column or native.columnMoved then native.column = readPoints(column) end
        native.columnMoved = nil
        local anchor = chat.panels[frame] or frame
        local gap = engine.Pixel:Px(4, column)
        setPoints(column, { { "TOPLEFT", anchor, "TOPRIGHT", gap, 0 }, { "BOTTOMLEFT", anchor, "BOTTOMRIGHT", gap, 0 } })
    elseif native.column then
        local list, moved = native.column, native.columnMoved
        native.column, native.columnMoved = nil, nil
        -- Anchors Blizzard set since are already its own.
        if not moved then setPoints(column, list) end
    end
end

-- The chat buttons: in the tab row, each right of the one before, the first
-- right of the last docked tab. Blizzard anchors them again on its own
-- events; those moves are put back on the next frame.

local function shown(region)
    local ok, value = Try(region, "IsShown")
    return ok and value == true
end

-- The rightmost shown tab on the main window's tab row. With more tabs than
-- fit, Blizzard scrolls them, hidden ones and all, and shows an arrow at the
-- row's end: the buttons follow that.
local function lastTab()
    local first = chat.Tab(mainFrame())
    local top = shown(first) and number(first, "GetTop")
    if not top then return nil end
    local overflow = chat.Child(rawget(_G, "GENERAL_CHAT_DOCK"), "overflowButton")
    if overflow and shown(overflow) then return overflow end
    local best, right = first, number(first, "GetRight", 0)
    for _, frame in ipairs(chat.ChatFrames()) do
        local tab = chat.IsDocked(frame) and chat.Tab(frame) or nil
        local tabTop = shown(tab) and number(tab, "GetTop")
        local tabRight = tabTop and number(tab, "GetRight")
        if tabRight and math.abs(tabTop - top) < 4 and tabRight > right then best, right = tab, tabRight end
    end
    return best
end

local function watchButton(button)
    for _, method in ipairs({ "ClearAllPoints", "SetPoint" }) do
        chat.Hook(button, method, "dockButton" .. method, function()
            if applying or native.row[button] == nil then return end
            native.rowMoved[button] = true
            queue()
        end)
    end
    for _, script in ipairs({ "OnShow", "OnHide" }) do
        chat.HookScript(button, script, "dockButton" .. script, function()
            if not applying and native.row[button] ~= nil then queue() end
        end)
    end
end

local function placedAt(button, anchor, x)
    local list = readPoints(button)
    local p = list[1]
    return #list == 1 and p[1] == "LEFT" and p[2] == anchor and p[3] == "RIGHT"
        and math.abs((SafeNumber(p[4]) or 0) - x) < 0.01 and (SafeNumber(p[5]) or 0) == 0
end

local function placeRow(on)
    local tab = on and lastTab()
    if tab then
        local previous = tab
        for _, button in ipairs(chat.ChatButtons()) do
            if shown(button) then
                if native.row[button] == nil or native.rowMoved[button] then native.row[button] = readPoints(button) end
                native.rowMoved[button] = nil
                watchButton(button)
                local gap = engine.Pixel:Px(previous == tab and 4 or 2, button)
                if not placedAt(button, previous, gap) then
                    setPoints(button, { { "LEFT", previous, "RIGHT", gap, 0 } })
                end
                previous = button
            end
        end
        chat.rowPlaced = true
    elseif not on then
        chat.rowPlaced = nil
        for button, list in pairs(native.row) do
            native.row[button] = nil
            -- Anchors Blizzard set since are already its own.
            if not native.rowMoved[button] then setPoints(button, list) end
            native.rowMoved[button] = nil
        end
    end
end

-- Watching Blizzard -----------------------------------------------------------------------------

local function watch(frame)
    -- What Blizzard sets becomes its value to give back; the window goes back on the next frame.
    local sizeArgs = { SetSize = { 1, 2 }, SetWidth = { 1 }, SetHeight = { 2 } }
    for method, slots in pairs(sizeArgs) do
        chat.Hook(frame, method, "dock" .. method, function(_, ...)
            if applying or not native.size then return end
            for i, slot in ipairs(slots) do
                local value = SafeNumber((select(i, ...)))
                if value and value > 0 then native.size[slot] = value end
            end
            queue()
        end)
    end
    chat.Hook(frame, "SetClampedToScreen", "dockClamped", function(_, clamped)
        if applying or not native.clamp then return end
        native.clamp.clamped = clamped == true
        queue()
    end)
    chat.Hook(frame, "SetClampRectInsets", "dockInsets", function(_, ...)
        if applying or not native.clamp then return end
        local insets = { ... }
        for i = 1, 4 do insets[i] = SafeNumber(insets[i]) end
        if insets[1] and insets[2] and insets[3] and insets[4] then native.clamp.insets = insets end
        queue()
    end)
    local column = chat.ButtonFrame(frame)
    for _, method in ipairs({ "ClearAllPoints", "SetPoint" }) do
        chat.Hook(column, method, "dockColumn" .. method, function()
            if applying or not native.column then return end
            native.columnMoved = true
            queue()
        end)
    end
end

-- A resize with Blizzard's own handle is saved as the window's size. Blizzard
-- also saves from its own code; a save right after it resized the window
-- (and before AuroChat put it back) is not the player's.
local saveHooked = false
local function onSave(frame)
    if not chat.active or applying or pending or frame ~= mainFrame() or not chat:IsPlacing() or editing() then
        return
    end
    local size = readSize(frame)
    if not size then return end
    local scale, limits = ratio(frame), chat.SIZE_LIMITS
    local width = math.floor(math.max(limits.width[1], math.min(limits.width[2], size[1] * scale)) + 0.5)
    local height = math.floor(math.max(limits.height[1], math.min(limits.height[2], size[2] * scale)) + 0.5)
    if width == chat.db.width and height == chat.db.height then return end
    chat.db.width, chat.db.height = width, height
    chat:ApplyPosition()
end

local function hookSave()
    if saveHooked or type(rawget(_G, "FCF_SavePositionAndDimensions")) ~= "function" then return end
    saveHooked = true
    hooksecurefunc("FCF_SavePositionAndDimensions", onSave)
end

-- Applying --------------------------------------------------------------------------------------

function chat:ApplyPosition()
    local frame = mainFrame()
    if not frame then return end
    -- Whatever was queued is done now (and a queue cancelled with the module is forgotten).
    pending = false
    local placing = self:IsPlacing()
    if placing then
        watch(frame)
        hookSave()
        local position, scale = self.db.position, ratio(frame)
        local ok, failure = self.handle:PlaceNative(frame, { point = position.point,
            relPoint = position.relPoint or position.point, x = position.x / scale, y = position.y / scale })
        if ok then
            self.placed = true
        elseif failure and failure ~= self.placeFailure then
            self.placeFailure = failure
            chat.Say(failure)
        end
    elseif self.placed then
        self.handle:ReleaseNative(frame)
        self.placed = nil
    end
    -- Edit Mode gets Blizzard's size, clamp and column with its position.
    local on = placing and not editing()
    setSize(frame, on)
    setClamp(frame, on)
    -- Blizzard's layouts keep Blizzard's column and its buttons.
    local moveButtons = on and not self:BlizzardColumn()
    placeColumn(frame, moveButtons)
    placeRow(moveButtons)
end

-- A change of tabs moves the row that follows the last one.
function chat:PlaceButtonRow()
    if self:IsPlacing() and not editing() and not self:BlizzardColumn() then placeRow(true) end
end
