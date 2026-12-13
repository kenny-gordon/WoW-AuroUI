-- The chat buttons (CHT-02, CHT-08): flat glyphs on Blizzard's chat menu button and
-- each window's scroll-to-bottom button, and a choice of shown, on mouseover
-- or hidden for the button column.
--
-- Blizzard already fades an undocked window's button column on hover; a
-- docked window's column stays at full alpha, so "mouseover" drives only
-- those. "hidden" parks the buttons through the engine's Cleaner
-- (chatButtons group): the chat menu stays one /command away.
local addonName, chat = ...
local engine = AuroEngine
local UI, Skin = engine.UI, engine.Skin
local Try, Region, ClearArt, HideArt = chat.Try, chat.Region, chat.ClearArt, chat.HideArt

chat.BUTTON_MODES = {
    { value = "shown", label = "Always" }, { value = "mouseover", label = "On mouseover" },
    { value = "hidden", label = "Hidden" },
}

local glyphs = setmetatable({}, { __mode = "k" })
chat.glyphs = glyphs

local STATES = { "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }

local function states(button)
    local list = {}
    for _, getter in ipairs(STATES) do
        local ok, texture = Try(button, getter)
        if ok and type(texture) == "table" then list[#list + 1] = texture end
    end
    return list
end

local function paintGlyph(button)
    local glyph = glyphs[button]
    if not glyph then return end
    local hot = button.IsMouseOver and button:IsMouseOver()
    Skin:Vertex(glyph, hot and "accent" or "text")
end

-- A flat glyph over a Blizzard button. `atlas` buttons have their state
-- textures turned to alpha 0 (an atlas cannot be given back by file); file
-- buttons have their files cleared.
local function skinButton(button, icon, size, on, atlas)
    if type(button) ~= "table" then return end
    for _, texture in ipairs(states(button)) do
        if atlas then HideArt(texture, on) else ClearArt(texture, on) end
    end
    -- The scroll bar's steppers draw through a Texture child.
    if atlas then HideArt(Region(button, "Texture"), on) end
    if on and not glyphs[button] then
        local glyph = UI.Glyph(button, icon, size, "text")
        glyph:SetPoint("CENTER")
        glyphs[button] = glyph
        chat.HookScript(button, "OnEnter", "glyphEnter", paintGlyph)
        chat.HookScript(button, "OnLeave", "glyphLeave", paintGlyph)
    end
    if glyphs[button] then
        glyphs[button]:SetShown(on and true or false)
        if on then paintGlyph(button) end
    end
end

-- Mouseover mode ---------------------------------------------------------------------------------

local columns = setmetatable({}, { __mode = "k" })

local function hovered(frame, column)
    if column:IsMouseOver() then return true end
    local ok, over = Try(frame, "IsMouseOver", 28, -2, -2, 2)
    if ok and over then return true end
    local edit = chat.EditBox(frame)
    return edit ~= nil and edit:IsShown() and edit:IsMouseOver()
end

local function setColumnAlpha(column, alpha)
    if columns[column] == nil then
        local ok, native = Try(column, "GetAlpha")
        columns[column] = ok and engine.SafeNumber(native) or 1
    end
    if column:GetAlpha() ~= alpha then column:SetAlpha(alpha) end
end

local function releaseColumns()
    for column, alpha in pairs(columns) do column:SetAlpha(alpha) end
    for column in pairs(columns) do columns[column] = nil end
end

local function tick()
    if not chat.active or chat.db.buttons ~= "mouseover" then
        releaseColumns()
        return false
    end
    for _, frame in ipairs(chat.ChatFrames()) do
        local column = chat.ButtonFrame(frame)
        if column and chat.IsDocked(frame) then
            setColumnAlpha(column, (frame:IsShown() and hovered(frame, column)) and 1 or 0)
        elseif column and columns[column] ~= nil then
            -- Undocked now: Blizzard fades it again.
            column:SetAlpha(columns[column])
            columns[column] = nil
        end
    end
end

-- Applying --------------------------------------------------------------------------------------

function chat:ApplyButtons()
    local on = self.active
    skinButton(Region(nil, "ChatFrameMenuButton"), "menu", 16, on, false)
    for _, frame in ipairs(chat.ChatFrames()) do
        skinButton(Region(frame, "ScrollToBottomButton"), "keyboard_double_arrow_down", 14, on, true)
        local bar = Region(frame, "ScrollBar")
        skinButton(chat.Child(bar, "Back"), "expand_less", 10, on, true)
        skinButton(chat.Child(bar, "Forward"), "expand_more", 10, on, true)
    end
    local mode = on and self.db.buttons or "shown"
    if mode == "hidden" then self.handle:HideBlizzard("chatButtons") else self.handle:RestoreBlizzard("chatButtons") end
    if mode == "mouseover" then
        if not self.handle:IsTicking("buttons") then self.handle:Ticker("buttons", 0.1, tick) end
        tick()
    else
        self.handle:StopTicker("buttons")
        releaseColumns()
    end
end
