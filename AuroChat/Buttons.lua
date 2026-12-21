-- The chat buttons (CHT-02, CHT-08): flat glyphs on
-- Blizzard's social, channel, voice and menu buttons and each window's
-- scroll-to-bottom button, and a choice of shown, on mouseover or hidden for
-- them and the button column. Dock.lua puts them in the tab row beside the
-- tabs while AuroChat places the main window.
--
-- AuroChat adds one button of its own, Copy chat, beside them: above the
-- menu button in Blizzard's column, last in the tab row. It follows the same
-- modes and goes away while AuroChat is off.
--
-- Blizzard already fades an undocked window's button column on hover; a
-- docked window's column stays at full alpha, so "mouseover" drives only
-- those, and the buttons themselves while they sit in the tab row. "hidden"
-- parks the buttons through the engine's Cleaner (chatButtons group) and
-- fades the social button, which that group does not list: the chat menu
-- stays one /command away.
local addonName, chat = ...
local engine = AuroEngine
local UI, Skin = engine.UI, engine.Skin
local Try, Region, ClearArt, HideArt = chat.Try, chat.Region, chat.ClearArt, chat.HideArt

chat.BUTTON_MODES = {
    { value = "shown", label = "Always" }, { value = "mouseover", label = "On mouseover" },
    { value = "hidden", label = "Hidden" },
}

-- In the order they sit in the tab row, left to right.
local BUTTON_NAMES = { "QuickJoinToastButton", "ChatFrameChannelButton", "ChatFrameToggleVoiceDeafenButton",
    "ChatFrameToggleVoiceMuteButton", "ChatFrameMenuButton", "AuroChatCopyButton" }

-- The chat buttons this client has.
function chat.ChatButtons()
    local list = {}
    for _, name in ipairs(BUTTON_NAMES) do
        local button = chat.Named(name)
        if button then list[#list + 1] = button end
    end
    return list
end

-- Glyphs AuroEngine's icons do not have.
local MEDIA = "Interface\\AddOns\\AuroChat\\Media\\"
local FILES = { forum = MEDIA .. "forum.tga", group = MEDIA .. "group.tga" }
-- Parts of the social and channel buttons that carry Blizzard's picture.
local PICTURE_KEYS = { "Icon", "icon", "Texture", "Background", "Border", "FriendsButton" }

local glyphs = setmetatable({}, { __mode = "k" })
chat.glyphs = glyphs
-- The channel button shows its own icon while voice chat is active.
local voiceActive = setmetatable({}, { __mode = "k" })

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
local function skinButton(button, icon, size, on, atlas, extra)
    if type(button) ~= "table" then return end
    extra = extra or {}
    local native = extra.voice and voiceActive[button]
    for _, texture in ipairs(states(button)) do
        if atlas then HideArt(texture, on) else ClearArt(texture, on) end
    end
    -- The scroll bar's steppers draw through a Texture child.
    if atlas then HideArt(Region(button, "Texture"), on) end
    if extra.pictures then
        for _, key in ipairs(PICTURE_KEYS) do
            HideArt(Region(button, key), on and not (native and key == "Icon"))
        end
    end
    if on and not glyphs[button] then
        local glyph = UI.Glyph(button, icon, size, "text")
        if FILES[icon] then glyph:SetTexture(FILES[icon]) end
        -- The social button keeps its friend count under the icon.
        glyph:SetPoint("CENTER", 0, extra.lift or 0)
        glyphs[button] = glyph
        chat.HookScript(button, "OnEnter", "glyphEnter", paintGlyph)
        chat.HookScript(button, "OnLeave", "glyphLeave", paintGlyph)
        if extra.voice then
            chat.Hook(button, "SetIconToState", "voiceState", function(_, active)
                voiceActive[button] = active == true
                chat:ApplyButtons()
            end)
        end
    end
    if glyphs[button] then
        glyphs[button]:SetShown(on and not native or false)
        if on then paintGlyph(button) end
    end
end

local function readVoice(button)
    if type(button) ~= "table" or voiceActive[button] ~= nil or type(rawget(button, "accessor")) ~= "function" then
        return
    end
    local ok, active = Try(button, "CallAccessor")
    if ok then voiceActive[button] = active == true end
end

-- Mouseover mode ---------------------------------------------------------------------------------

-- Columns and buttons whose alpha is changed, with Blizzard's alpha.
local columns = setmetatable({}, { __mode = "k" })

local function over(region)
    local ok, value = Try(region, "IsMouseOver")
    return ok and value == true
end

local function hovered(frame, column)
    if over(column) then return true end
    local ok, inside = Try(frame, "IsMouseOver", 28, -2, -2, 2)
    if ok and inside then return true end
    if over(chat.Tab(frame)) then return true end
    local edit = chat.EditBox(frame)
    return edit ~= nil and edit:IsShown() and edit:IsMouseOver()
end

-- The buttons, which sit away from the window in the tab row, count too (and
-- the chat menu while it is open).
local function buttonsHovered()
    local menu = chat.Named("ChatFrameMenuButton")
    local ok, open = Try(menu, "IsMenuOpen")
    if ok and open then return true end
    for _, button in ipairs(chat.ChatButtons()) do
        if over(button) then return true end
    end
    return false
end

local function setAlpha(region, alpha)
    if columns[region] == nil then
        local ok, native = Try(region, "GetAlpha")
        columns[region] = ok and engine.SafeNumber(native) or 1
    end
    if region:GetAlpha() ~= alpha then region:SetAlpha(alpha) end
end

local function releaseColumns()
    for region, alpha in pairs(columns) do region:SetAlpha(alpha) end
    for region in pairs(columns) do columns[region] = nil end
end

local function tick()
    if not chat.active or chat.db.buttons ~= "mouseover" then
        releaseColumns()
        return false
    end
    local near = buttonsHovered()
    local any = near
    for _, frame in ipairs(chat.ChatFrames()) do
        local column = chat.ButtonFrame(frame)
        if column and chat.IsDocked(frame) then
            local hot = frame:IsShown() and (near or hovered(frame, column))
            any = any or hot
            setAlpha(column, hot and 1 or 0)
        elseif column and columns[column] ~= nil then
            -- Undocked now: Blizzard fades it again.
            column:SetAlpha(columns[column])
            columns[column] = nil
        end
    end
    -- In the tab row the buttons are their own, whatever their column does.
    for _, button in ipairs(chat.ChatButtons()) do
        if chat.rowPlaced then
            setAlpha(button, any and 1 or 0)
        elseif columns[button] ~= nil then
            button:SetAlpha(columns[button])
            columns[button] = nil
        end
    end
end

-- Hidden: the engine parks the buttons it lists; the social button is faded
-- and made click-through.
local clicks = setmetatable({}, { __mode = "k" })
local function parkSocial(park)
    local button = chat.Named("QuickJoinToastButton")
    if not button then return end
    if park then
        setAlpha(button, 0)
        if clicks[button] == nil then
            local ok, enabled = Try(button, "IsMouseEnabled")
            clicks[button] = ok and enabled == true
            if clicks[button] then Try(button, "EnableMouse", false) end
        end
    elseif clicks[button] ~= nil then
        if clicks[button] then Try(button, "EnableMouse", true) end
        clicks[button] = nil
    end
end

-- The copy button ---------------------------------------------------------------------------------

local copyButton

local function ensureCopyButton()
    if copyButton then return copyButton end
    local column = chat.ButtonFrame(chat.Named("ChatFrame1"))
    local menu = chat.Named("ChatFrameMenuButton")
    if not (column and menu) then return nil end
    local ok, width = Try(menu, "GetWidth")
    local size = ok and engine.SafeNumber(width) or 26
    if size < 16 then size = 26 end
    copyButton = CreateFrame("Button", "AuroChatCopyButton", column)
    copyButton:SetSize(size, size)
    copyButton:SetPoint("BOTTOM", menu, "TOP", 0, 2)
    engine.Appearance:SetOwner(copyButton, addonName)
    local glyph = UI.Glyph(copyButton, "content_copy", 14, "text")
    glyph:SetPoint("CENTER")
    glyphs[copyButton] = glyph
    copyButton:SetScript("OnEnter", paintGlyph)
    copyButton:SetScript("OnLeave", paintGlyph)
    copyButton:SetScript("OnClick", function() chat:CopyChat() end)
    UI.Tooltip(copyButton, "Copy chat", "This window's lines as plain text, ready to copy. "
        .. "Right-click a chat tab for the same.")
    return copyButton
end

local function showCopyButton(on)
    local button = on and ensureCopyButton() or copyButton
    if button then
        button:SetShown(on)
        if on then paintGlyph(button) end
    end
end

-- Applying --------------------------------------------------------------------------------------

function chat:ApplyButtons()
    local on = self.active
    skinButton(Region(nil, "ChatFrameMenuButton"), "menu", 16, on, false)
    local channel = Region(nil, "ChatFrameChannelButton")
    readVoice(channel)
    skinButton(channel, "forum", 16, on, true, { pictures = true, voice = true })
    skinButton(Region(nil, "QuickJoinToastButton"), "group", 12, on, true, { pictures = true, lift = 4 })
    for _, frame in ipairs(chat.ChatFrames()) do
        skinButton(Region(frame, "ScrollToBottomButton"), "keyboard_double_arrow_down", 14, on, true)
        local bar = Region(frame, "ScrollBar")
        skinButton(chat.Child(bar, "Back"), "expand_less", 10, on, true)
        skinButton(chat.Child(bar, "Forward"), "expand_more", 10, on, true)
    end
    local mode = on and self.db.buttons or "shown"
    if self:BlizzardColumn() then mode = "shown" end
    showCopyButton(on and mode ~= "hidden")
    if mode == "hidden" then self.handle:HideBlizzard("chatButtons") else self.handle:RestoreBlizzard("chatButtons") end
    if mode == "mouseover" then
        if not self.handle:IsTicking("buttons") then self.handle:Ticker("buttons", 0.1, tick) end
        tick()
    else
        self.handle:StopTicker("buttons")
        releaseColumns()
    end
    parkSocial(mode == "hidden")
end
