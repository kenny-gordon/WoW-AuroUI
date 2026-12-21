-- Blizzard's chat shortcut menu in the AuroUI look:
-- a flat surface behind the menu and its submenus, the AuroUI font at the
-- rows' own sizes, text in the palette's colors, a flat highlight and arrow.
--
-- Only menus opened from the chat menu button are touched (Menu.ModifyMenu
-- on MENU_CHAT_SHORTCUTS). A chat tab's menu (MENU_FCF_TAB) only gains a
-- Copy chat row. Menu frames are pooled and shared with every other
-- menu, so the surface hides and Blizzard's background comes back when a menu
-- is released, and nothing is written on the menu frames.
local addonName, chat = ...
local engine = AuroEngine
local Skin, Media, Pixel = engine.Skin, engine.Media, engine.Pixel
local SafeNumber, SafeString = engine.SafeNumber, engine.SafeString
local unpack = unpack or table.unpack

local openMenus = setmetatable({}, { __mode = "k" })
local configuredRoots = setmetatable({}, { __mode = "k" })
local menuFonts, fontCount = {}, 0
local warned = {}

local function warn(key, text)
    if warned[key] then return end
    warned[key] = true
    engine.Log:Warn(addonName, "menu", text)
end

local function warnUnsupported()
    warn("menu", "The chat shortcut menu keeps Blizzard's look: this client's menu cannot be styled.")
end

-- Blizzard's menus keep their row sizes, so their text keeps its size.
local function menuFont(size, flags)
    local key = tostring(size) .. "\0" .. flags
    local font = menuFonts[key]
    if not font and type(CreateFont) == "function" then
        fontCount = fontCount + 1
        font = CreateFont("AuroChatMenuFont" .. fontCount)
        engine.Appearance:SetOwner(font, addonName)
        Media:SetFont(font, size, flags)
        menuFonts[key] = font
    end
    return font
end

local function styleRow(frame, description, menu)
    local state = openMenus[menu]
    if not (chat.active and state and state.background and frame.fontString) then return end
    local colors = Skin:GetColors(addonName)
    local normal = rawget(_G, "NORMAL_FONT_COLOR")
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "FontString" then
            local r, g, b, a = region:GetTextColor()
            r, g, b, a = SafeNumber(r), SafeNumber(g), SafeNumber(b), SafeNumber(a)
            local white = r == 1 and g == 1 and b == 1
            local gold = type(normal) == "table" and r == normal.r and g == normal.g and b == normal.b
            if chat.db.sharedFont then
                local _, size, flags = region:GetFont()
                size = SafeNumber(size)
                local font = size and size > 0 and menuFont(size, SafeString(flags, ""))
                if font then
                    region:SetFontObject(font)
                    local text = region:GetText()
                    if chat.IsString(text) then region:SetTextToFit(text) end
                elseif not size then
                    warn("font", "A chat shortcut menu label has no usable font size; it keeps Blizzard's font.")
                end
            end
            if region == frame.fontString and (white or gold) then
                region:SetTextColor(unpack(colors.text))
            elseif region ~= frame.fontString and white then
                region:SetTextColor(unpack(colors.muted))
            elseif r and g and b and a then
                region:SetTextColor(r, g, b, a)
            end
        end
    end
    if frame.highlight then
        frame.highlight:SetBlendMode("BLEND")
        frame.highlight:SetColorTexture(colors.hover[1], colors.hover[2], colors.hover[3], 1)
    end
    if frame.arrow then
        frame.arrow:SetTexture(Media.ICON_PATH .. "expand_more.tga")
        frame.arrow:SetRotation(math.pi / 2)
        frame.arrow:SetVertexColor(unpack(colors.muted))
    end
end

local function configureElements(description)
    for _, child in description:EnumerateElementDescriptions() do
        child:AddInitializer(styleRow)
        configureElements(child)
    end
end

local function showSurface(surface, shown)
    if not surface then return end
    surface.background:SetShown(shown)
    for _, edge in ipairs(surface.edges) do edge:SetShown(shown) end
end

local function createSurface(menu)
    -- Blizzard pools a menu's attached textures, so they are never tracked by
    -- the shared repaint: RefreshMenus paints the open ones.
    local surface = { background = menu:AttachTexture(), edges = {} }
    surface.background:SetDrawLayer("BACKGROUND", -8)
    surface.background:SetAllPoints(menu)
    for i = 1, 4 do
        surface.edges[i] = menu:AttachTexture()
        surface.edges[i]:SetDrawLayer("BORDER", 7)
    end
    local edges = surface.edges
    edges[1]:SetPoint("TOPLEFT"); edges[1]:SetPoint("TOPRIGHT")
    edges[2]:SetPoint("BOTTOMLEFT"); edges[2]:SetPoint("BOTTOMRIGHT")
    edges[3]:SetPoint("TOPLEFT"); edges[3]:SetPoint("BOTTOMLEFT")
    edges[4]:SetPoint("TOPRIGHT"); edges[4]:SetPoint("BOTTOMRIGHT")
    return surface
end

local function restoreBackground(state)
    local background = state.background
    if background and state.nativeAlpha ~= nil and background:GetAlpha() == 0 then
        background:SetAlpha(state.nativeAlpha)
    end
end

local function paintSurface(menu, state)
    local background = state.background
    if not (chat.active and background) then
        if chat.active and not background then warnUnsupported() end
        showSurface(state.surface, false)
        restoreBackground(state)
        return
    end
    local alpha = SafeNumber(background:GetAlpha())
    if alpha and alpha ~= 0 then state.nativeAlpha = alpha end
    background:SetAlpha(0)
    state.surface = state.surface or createSurface(menu)
    local surface, colors = state.surface, Skin:GetColors(addonName)
    surface.background:SetColorTexture(colors.window[1], colors.window[2], colors.window[3], 0.98)
    local size, edges = Pixel:Px(1, menu), surface.edges
    edges[1]:SetHeight(size); edges[2]:SetHeight(size)
    edges[3]:SetWidth(size); edges[4]:SetWidth(size)
    for _, edge in ipairs(edges) do edge:SetColorTexture(unpack(colors.border)) end
    showSurface(surface, true)
end

local function acquireMenu(menu)
    local background
    for _, region in ipairs({ menu:GetRegions() }) do
        if region.GetAtlas and region:GetAtlas() == "common-dropdown-bg" then
            background = region
            break
        end
    end
    local supported = type(menu.AttachTexture) == "function" and type(menu.ReinitializeAll) == "function"
    local state = { background = supported and background or nil }
    openMenus[menu] = state
    paintSurface(menu, state)
end

local function releaseMenu(menu)
    local state = openMenus[menu]
    if not state then return end
    showSurface(state.surface, false)
    restoreBackground(state)
    openMenus[menu] = nil
end

-- Open menus follow AuroChat turning on or off and new colors or fonts.
function chat:RefreshMenus()
    for menu, state in pairs(openMenus) do
        paintSurface(menu, state)
        if state.background then
            local ok, failure = pcall(menu.ReinitializeAll, menu)
            if not ok then chat.Report("menu", failure) end
        end
    end
end

-- Once per session; the menu's code does nothing while AuroChat is off.
local menusSetUp = false
function chat:SetupMenus()
    if menusSetUp then return end
    menusSetUp = true
    local menus = rawget(_G, "Menu")
    if not (type(menus) == "table" and type(menus.ModifyMenu) == "function") then
        if chat.Named("ChatFrameMenuButton") then warnUnsupported() end
        return
    end
    menus.ModifyMenu("MENU_CHAT_SHORTCUTS", function(owner, root)
        if owner ~= chat.Named("ChatFrameMenuButton") or configuredRoots[root] then return end
        if not (type(root.AddMenuAcquiredCallback) == "function"
            and type(root.AddMenuReleasedCallback) == "function"
            and type(root.EnumerateElementDescriptions) == "function") then
            warnUnsupported()
            return
        end
        configuredRoots[root] = true
        local configured
        root:AddMenuAcquiredCallback(function(menu)
            if not configured then
                configureElements(root)
                configured = true
            end
            acquireMenu(menu)
        end)
        root:AddMenuReleasedCallback(releaseMenu)
    end)
    -- A chat tab's right-click menu gets Copy chat for that tab's window.
    menus.ModifyMenu("MENU_FCF_TAB", function(owner, root)
        if not (chat.active and type(root) == "table" and type(root.CreateButton) == "function") then return end
        local frame
        for _, candidate in ipairs(chat.ChatFrames()) do
            if chat.Tab(candidate) == owner then frame = candidate end
        end
        if not frame then return end
        if type(root.CreateDivider) == "function" then root:CreateDivider() end
        root:CreateButton("Copy chat", function() chat:CopyChat(frame) end)
    end)
end
