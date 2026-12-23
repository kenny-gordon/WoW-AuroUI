-- AuroBars' bars: Blizzard's own action, pet and stance buttons on AuroBars'
-- secure bar frames (M7 review, answer 1). The buttons stay Blizzard's, so
-- Blizzard keeps their actions, cooldowns, restricted values, keybindings and
-- press and hold casting; AuroBars owns where they sit, how many show, their
-- size and when the bar shows. Blizzard's bar frames are parked (still
-- getting events) through the Cleaner and come back, working, when AuroBars
-- turns off or Blizzard's Edit Mode opens.
--
-- Paging (answer 3, Blizzard's paging only): a button takes its page from
-- its parent ("useparent-actionpage"), as it did on Blizzard's bar, so the
-- page lives on AuroBars' bar frame: the bar's fixed page, or for bar 1 a
-- secure page driver with Blizzard's rules (vehicles and possess, the page
-- arrows, stance and form pages).
--
-- Taint: AuroBars never sets an attribute on Blizzard's buttons that makes
-- them recompute their action, and never calls Blizzard's bar methods. Either
-- runs Blizzard's UpdateAction and UpdateShownButtons as AuroBars' code, which
-- leaves tainted values in Blizzard's bars (the button's action, the divider
-- pool) and blocks every SetShown the next page change makes in combat. The
-- bar frame starts on the page Blizzard's buttons already show, so moving
-- them changes nothing; only the secure page driver moves them on.
--
-- Every change to these frames waits for combat to end.
local addonName, bars = ...
local engine = AuroEngine
local SafeNumber, IsSecret = engine.SafeNumber, engine.IsSecret
local unpack = unpack or table.unpack

-- Blizzard's numbering and pages: a spell on Blizzard's "Action Bar 2" shows
-- on AuroBars' Bar 2. Bars 6 to 8 only where the client has them.
bars.SPECS = {
    { key = "1", label = "Bar 1", prefix = "ActionButton", count = 12, page = 1, paging = true, size = 45, native = "MainActionBar" },
    { key = "2", label = "Bar 2", prefix = "MultiBarBottomLeftButton", count = 12, page = 6, size = 45, native = "MultiBarBottomLeft" },
    { key = "3", label = "Bar 3", prefix = "MultiBarBottomRightButton", count = 12, page = 5, size = 45, native = "MultiBarBottomRight" },
    { key = "4", label = "Bar 4", prefix = "MultiBarRightButton", count = 12, page = 3, size = 45, native = "MultiBarRight" },
    { key = "5", label = "Bar 5", prefix = "MultiBarLeftButton", count = 12, page = 4, size = 45, native = "MultiBarLeft" },
    { key = "6", label = "Bar 6", prefix = "MultiBar5Button", count = 12, page = 13, size = 45, native = "MultiBar5" },
    { key = "7", label = "Bar 7", prefix = "MultiBar6Button", count = 12, page = 14, size = 45, native = "MultiBar6" },
    { key = "8", label = "Bar 8", prefix = "MultiBar7Button", count = 12, page = 15, size = 45, native = "MultiBar7" },
    { key = "pet", label = "Pet bar", prefix = "PetActionButton", count = 10, size = 30, native = "PetActionBar",
      visibility = "[novehicleui,@pet,exists,nopossessbar]show;hide" },
    { key = "stance", label = "Stance bar", prefix = "StanceButton", count = 10, size = 30, native = "StanceBar",
      stance = true, visibility = "[vehicleui][overridebar][possessbar]hide;show" },
    { key = "vehicle", label = "Vehicle exit", single = "MainMenuBarVehicleLeaveButton", count = 1, size = 30 },
}
bars.byKey = {}
for _, spec in ipairs(bars.SPECS) do bars.byKey[spec.key] = spec end

-- Blizzard's rules for bar 1: vehicles, override and possess bars first, then
-- the page arrows, then the stance and form pages (6 + the bonus bar).
bars.PAGE_DRIVER = "[vehicleui][possessbar][overridebar][shapeshift]possess;[bonusbar:5]possess;"
    .. "[bar:2]2;[bar:3]3;[bar:4]4;[bar:5]5;[bar:6]6;[bonusbar:1]7;[bonusbar:2]8;[bonusbar:3]9;[bonusbar:4]10;1"

-- BAR-18: bar 1's driver from its paging options. Every default gives
-- PAGE_DRIVER exactly; a custom condition replaces the rules.
bars.PAGE_PARTS = {
    possess = "[vehicleui][possessbar][overridebar][shapeshift]possess;[bonusbar:5]possess;",
    arrows = "[bar:2]2;[bar:3]3;[bar:4]4;[bar:5]5;[bar:6]6;",
    stance = "[bonusbar:1]7;[bonusbar:2]8;[bonusbar:3]9;[bonusbar:4]10;",
}
bars.PAGE_MODIFIERS = { { key = "pageAlt", mod = "alt" }, { key = "pageCtrl", mod = "ctrl" },
    { key = "pageShift", mod = "shift" } }

function bars:PageDriver(cfg)
    cfg = cfg or self:Config("1")
    if type(cfg.pageCustom) == "string" and cfg.pageCustom:match("%S") then return cfg.pageCustom end
    local parts = {}
    if cfg.pagePossess ~= false then parts[#parts + 1] = bars.PAGE_PARTS.possess end
    for _, modifier in ipairs(bars.PAGE_MODIFIERS) do
        local page = math.floor(tonumber(cfg[modifier.key]) or 0)
        if page >= 1 then parts[#parts + 1] = string.format("[mod:%s]%d;", modifier.mod, page) end
    end
    if cfg.pageArrows ~= false then parts[#parts + 1] = bars.PAGE_PARTS.arrows end
    if cfg.pageStance ~= false then parts[#parts + 1] = bars.PAGE_PARTS.stance end
    parts[#parts + 1] = "1"
    return table.concat(parts)
end

local PAGE_SNIPPET = [[
    local page = newstate
    if page == "possess" then
        page = nil
        if HasVehicleActionBar and HasVehicleActionBar() then
            page = GetVehicleBarIndex()
        elseif HasOverrideActionBar and HasOverrideActionBar() then
            page = GetOverrideBarIndex()
        elseif HasTempShapeshiftActionBar and HasTempShapeshiftActionBar() then
            page = GetTempShapeshiftBarIndex()
        elseif HasBonusActionBar and HasBonusActionBar() then
            page = GetBonusBarIndex()
        end
    end
    page = tonumber(page) or 1
    if page == self:GetAttribute("actionpage") then return end
    self:SetAttribute("actionpage", page)
    self:SetAttribute("auro-page", page)
    local spare = self:GetFrameRef("spare")
    if spare then spare:SetAttribute("actionpage", page) end
    -- The buttons read the page from their parent; any attribute change makes
    -- them recompute their action, here in the secure handler.
    for i = 1, self:GetAttribute("auro-buttons") or 0 do
        local button = self:GetFrameRef("button" .. i)
        if button then button:SetAttribute("auro-page", page) end
    end
]]
bars.PAGE_SNIPPET = PAGE_SNIPPET

local SHOW_RULES = { combat = "[nocombat]hide", nocombat = "[combat]hide" }

local list = {}      -- key -> { spec, header, buttons, adopted }
bars.list = list
local natives = setmetatable({}, { __mode = "k" }) -- button -> what Blizzard had

local function usable(frame)
    return type(frame) == "table" and type(frame.GetParent) == "function"
        and not (frame.IsForbidden and frame:IsForbidden())
end

local function buttonsOf(spec)
    local found = {}
    if spec.single then
        if usable(_G[spec.single]) then found[1] = _G[spec.single] end
        return found
    end
    for i = 1, spec.count do
        local button = _G[spec.prefix .. i]
        if not usable(button) then break end
        found[i] = button
    end
    return found
end

function bars:Available(key)
    local spec = self.byKey[key]
    return spec ~= nil and #buttonsOf(spec) > 0
end

function bars:Config(key) return self.db.bars[key] end


-- Blizzard's bar shapes (Blizzard_ActionBar; the Edit Mode presets): rows
-- of 12 buttons of 45 with 2 between, bars 4 and 5 as columns, the pet and
-- stance bars at 30, the vehicle exit at 32.
local BLIZZARD_SHAPE = { buttons = 12, rows = 1, size = 45, padding = 2, scale = 1, growH = "RIGHT", growV = "DOWN" }
local BLIZZARD_SHAPES = {
    ["4"] = { rows = 12 }, ["5"] = { rows = 12 },
    pet = { buttons = 10, size = 30 }, stance = { buttons = 10, size = 30 }, vehicle = { buttons = 1, size = 32 },
}

-- What decides a bar's shape (buttons, rows, size, padding, scale, growth):
-- Blizzard's in Blizzard's layouts (Classic, Modern), otherwise the bar's own
-- settings, which stay saved for Aurochs. Other keys read through to the
-- bar's settings; the skin stays AuroUI's in every layout.
function bars:Shape(key)
    local cfg = self:Config(key)
    if not engine.Layout:IsBlizzard() then return cfg end
    local shape = {}
    for name, value in pairs(BLIZZARD_SHAPE) do shape[name] = value end
    for name, value in pairs(BLIZZARD_SHAPES[key] or {}) do shape[name] = value end
    return setmetatable(shape, { __index = cfg })
end

local function stanceCount()
    if type(GetNumShapeshiftForms) ~= "function" then return 0 end
    local ok, forms = pcall(GetNumShapeshiftForms)
    return ok and SafeNumber(forms, 0) or 0
end

-- How many buttons show: the bar's setting; a stance bar's forms.
function bars:ButtonCount(key)
    local bar, spec = list[key], self.byKey[key]
    local total = bar and #bar.buttons or #buttonsOf(spec)
    if spec.single then return math.min(1, total) end
    if spec.stance then return math.min(stanceCount(), total) end
    local wanted = SafeNumber(self:Shape(key).buttons, spec.count)
    return math.max(1, math.min(wanted, total))
end

-- The bar's button size in UI units: its own, or the shared size, times its scale.
function bars:ButtonSize(key)
    local cfg = self:Shape(key)
    local size = SafeNumber(cfg.size, 0)
    if size <= 0 then size = self.db.buttonSize end
    return size * SafeNumber(cfg.scale, 1)
end

-- The grid's outer size in UI units for count buttons.
function bars:Footprint(key)
    local cfg, count = self:Shape(key), self:ButtonCount(key)
    if count <= 0 then return 0, 0 end
    local size, pad = self:ButtonSize(key), SafeNumber(cfg.padding, 0) * SafeNumber(cfg.scale, 1)
    local rows = math.max(1, math.min(SafeNumber(cfg.rows, 1), count))
    local perRow = math.ceil(count / rows)
    rows = math.ceil(count / perRow)
    return perRow * size + (perRow - 1) * pad, rows * size + (rows - 1) * pad, perRow, size, pad
end

-- Frames ---------------------------------------------------------------------------------------

-- Buttons past the bar's count wait on a hidden child of the bar, which
-- carries the bar's page too, so their action stays the same. It is a secure
-- frame: bar 1's page snippet reaches it in combat, and the game refuses a
-- plain frame there ("Invalid frame handle"), which stopped the snippet
-- before the buttons got their new page.
local function spareOf(bar)
    if not bar.spare then
        bar.spare = CreateFrame("Frame", nil, bar.header, "SecureFrameTemplate")
        bar.spare:Hide()
        if bar.spec.page then bar.header:SetFrameRef("spare", bar.spare) end
    end
    return bar.spare
end

-- The page Blizzard's main bar shows now (Blizzard keeps it current).
local function nativePage()
    local main = MainActionBar
    local page = usable(main) and type(main.GetAttribute) == "function" and main:GetAttribute("actionpage")
    page = SafeNumber(page, 1)
    return page > 0 and page or 1
end

local function setPage(bar, page)
    bar.header:SetAttribute("actionpage", page)
    spareOf(bar):SetAttribute("actionpage", page)
end

local function header(spec)
    local bar = list[spec.key]
    if bar then return bar end
    local frame = CreateFrame("Frame", "AuroBars" .. (spec.single and "VehicleExit" or ("Bar" .. spec.key)), UIParent,
        "SecureHandlerStateTemplate")
    frame:SetSize(1, 1)
    frame:SetClampedToScreen(true)
    frame:Hide()
    engine.Appearance:SetOwner(frame, addonName)
    if spec.paging then frame:SetAttribute("_onstate-page", PAGE_SNIPPET) end
    bar = { spec = spec, header = frame, buttons = {}, adopted = false, drivers = {} }
    list[spec.key] = bar
    return bar
end

-- What Blizzard had, once per button, so it can go back.
local function remember(button)
    if natives[button] then return natives[button] end
    local saved = { parent = button:GetParent(), scale = button:GetScale(), points = {} }
    for i = 1, button:GetNumPoints() do saved.points[i] = { button:GetPoint(i) } end
    -- The empty slot Blizzard leaves behind would take the clicks.
    local container = saved.parent
    if usable(container) and container ~= UIParent and type(container.IsMouseEnabled) == "function" then
        saved.container, saved.containerMouse = container, container:IsMouseEnabled()
    end
    natives[button] = saved
    return saved
end

local function setDriver(bar, state, driver)
    if bar.drivers[state] == driver then return end
    if bar.drivers[state] then UnregisterStateDriver(bar.header, state) end
    bar.drivers[state] = driver
    if driver then RegisterStateDriver(bar.header, state, driver) end
end

-- Blizzard re-anchors buttons on its own layout passes (forms, Edit Mode):
-- AuroBars lays them out again after combat.
local watched = setmetatable({}, { __mode = "k" })
local function watch(bar, button)
    if watched[button] then return end
    watched[button] = true
    hooksecurefunc(button, "SetPoint", function(_, _, relative)
        if bars.laying or not (bars.active and list[bar.spec.key].adopted) then return end
        if relative ~= list[bar.spec.key].header then bars:Queue() end
    end)
end

local function adopt(bar)
    local spec, frame = bar.spec, bar.header
    bar.buttons = buttonsOf(spec)
    local count = bars:ButtonCount(spec.key)
    -- The page first, before any button moves in (see the top of this file).
    if spec.paging then
        if not bar.drivers.page then setPage(bar, nativePage()) end
    elseif spec.page then
        setPage(bar, spec.page)
    end
    local spare = spareOf(bar)
    for i, button in ipairs(bar.buttons) do
        local saved = remember(button)
        if saved.container and saved.container.EnableMouse then saved.container:EnableMouse(false) end
        watch(bar, button)
        if i <= count then
            if button:GetParent() ~= frame then button:SetParent(frame) end
        elseif button:GetParent() ~= spare then
            button:SetParent(spare)
        end
        if spec.page then
            frame:SetFrameRef("button" .. i, button)
            local flyout = bars:Config(spec.key).flyout
            if flyout and button:GetAttribute("flyoutDirection") ~= flyout then
                button:SetAttribute("flyoutDirection", flyout)
            end
        end
    end
    if spec.page then frame:SetAttribute("auro-buttons", #bar.buttons) end
    if spec.paging then setDriver(bar, "page", bars:PageDriver()) end
    bar.adopted = true
end

local function release(bar)
    if not bar.adopted then return end
    bar.adopted = false
    setDriver(bar, "page", nil)
    setDriver(bar, "visibility", nil)
    bar.header:Hide()
    bars.laying = true
    for _, button in ipairs(bar.buttons) do
        local saved = natives[button]
        if saved then
            button:SetParent(saved.parent)
            button:SetScale(saved.scale or 1)
            button:ClearAllPoints()
            for _, point in ipairs(saved.points) do button:SetPoint(unpack(point)) end
            if saved.container and saved.container.EnableMouse then saved.container:EnableMouse(saved.containerMouse) end
        end
    end
    bars.laying = false
end

-- Grid from the first button: rows fill toward the chosen side, then grow
-- up or down. Blizzard's buttons keep their native size and are scaled, so
-- their art stays whole.
local function layout(bar)
    local spec, frame, cfg = bar.spec, bar.header, bars:Shape(bar.spec.key)
    local width, height, perRow, size, pad = bars:Footprint(spec.key)
    frame:SetSize(math.max(width, 1), math.max(height, 1))
    bar.width, bar.height = width, height
    if not perRow then return end
    local left, down = cfg.growH ~= "LEFT", cfg.growV ~= "UP"
    local point = (down and "TOP" or "BOTTOM") .. (left and "LEFT" or "RIGHT")
    bars.laying = true
    for i = 1, bars:ButtonCount(spec.key) do
        local button = bar.buttons[i]
        local native = SafeNumber(button:GetWidth(), 0)
        if native <= 0 or IsSecret(native) then native = spec.size end
        if not bar.nativeSize then bar.nativeSize = native end
        local scale = size / bar.nativeSize
        local column, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
        local x, y = column * (size + pad), row * (size + pad)
        button:SetScale(scale)
        button:ClearAllPoints()
        button:SetPoint(point, frame, point, (left and x or -x) / scale, (down and -y or y) / scale)
    end
    bars.laying = false
end

-- Secure visibility. Pet battles always hide; the bar's rule, a custom
-- condition, hiding in vehicles, then the bar's own (pet, stance).
function bars:VisibilityDriver(key)
    local cfg, spec = self:Config(key), self.byKey[key]
    if spec.stance and self:ButtonCount(key) == 0 then return "hide" end
    local parts = { "[petbattle]hide" }
    if cfg.hideVehicle then parts[#parts + 1] = "[vehicleui][overridebar]hide" end
    local rule = cfg.show
    if rule == "hidden" then return "hide" end
    if rule == "custom" then
        local custom = type(cfg.showCondition) == "string" and cfg.showCondition:match("^%s*(.-)%s*$") or ""
        if custom ~= "" then parts[#parts + 1] = custom end
    elseif SHOW_RULES[rule] then
        parts[#parts + 1] = SHOW_RULES[rule]
    end
    if spec.visibility then
        parts[#parts + 1] = spec.visibility
    else
        parts[#parts + 1] = "show"
    end
    return table.concat(parts, ";")
end

-- Positions ------------------------------------------------------------------------------------
-- The Aurochs layout: bars 1 to 3 as centred rows along the bottom, then bars 6
-- to 8, stance and pet above them; bars 4 and 5 as columns at the right
-- edge; the vehicle exit beside bar 1. A bar not moved in the layout editor
-- follows the bars below it, as the sizes change.
--
-- Blizzard Classic and Modern share their
-- bars: fixed spots from Blizzard's presets, captured at 1920x1080. Bar 1's
-- right edge meets the micro menu, the bag bar follows it at Blizzard's
-- scale, the status bars span the row from bar 1's left edge to the bags,
-- bars 2 and 3 share the row above with the same outer edges (bar 2 starts
-- at bar 1's left edge, bar 3 ends where the status bars end), stance and
-- pet sit on top of bar 2 at its edges, bars 4 and 5
-- are columns at the right edge and bars 6 to 8 are rows at the centre.
-- These spots do not follow the sizes; a frame of another size keeps the
-- edge Blizzard anchors.

local STACK = { "1", "2", "3", "6", "7", "8", "stance", "pet", "totem", "status" }
bars.defaults = {}    -- key -> the layout entry's defaults by layout; Aurochs' is computed in place

local BLIZZARD = {
    ["1"] = { point = "BOTTOMRIGHT", relPoint = "BOTTOM", x = -39, y = 2 },
    ["2"] = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = -601, y = 88 },
    ["3"] = { point = "BOTTOMRIGHT", relPoint = "BOTTOM", x = 591, y = 88 },
    ["4"] = { point = "RIGHT", relPoint = "RIGHT", x = -5, y = -77 },
    ["5"] = { point = "RIGHT", relPoint = "RIGHT", x = -55, y = -77 },
    ["6"] = { point = "CENTER", relPoint = "CENTER", x = 0, y = -22.5 },
    ["7"] = { point = "CENTER", relPoint = "CENTER", x = 0, y = -72.5 },
    ["8"] = { point = "CENTER", relPoint = "CENTER", x = 0, y = -122.5 },
    stance = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = -601, y = 137 },
    pet = { point = "BOTTOMRIGHT", relPoint = "BOTTOM", x = -39, y = 137 },
    vehicle = { point = "BOTTOMRIGHT", relPoint = "BOTTOM", x = -605, y = 2 },
    status = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = -601, y = 51 },
    micro = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = -34.5, y = 6 },
    bags = { point = "BOTTOMLEFT", relPoint = "BOTTOM", x = 274.5, y = 2 },
    -- Blizzard's Modern preset: its right edge just left of the screen's middle.
    totem = { point = "RIGHT", relPoint = "BOTTOM", x = -28, y = 128 },
}
bars.BLIZZARD_POSITIONS = BLIZZARD

-- A part's default in the active layout.
local function activeDefault(key)
    local default = bars.defaults[key]
    return default and engine.Layout:ResolveDefault(default)
end
bars.ActiveDefault = function(_, key) return activeDefault(key) end

-- Parts that are not button bars (the status bars, the micro menu, the bag
-- bar) join the layout through an extra: { frame, config(), size(), shown(),
-- apply(own), default() for those outside the bottom stack }.
bars.extras = {}
function bars:RegisterExtra(key, extra)
    self.extras[key] = extra
end

local function configOf(key)
    local extra = bars.extras[key]
    if extra then return extra.config() end
    return bars.byKey[key] and bars:Config(key)
end
bars.ConfigOf = function(_, key) return configOf(key) end
bars.FrameOf = function(_, key)
    local extra = bars.extras[key]
    if extra then return extra.frame end
    return list[key] and list[key].header
end

local function frameOf(key)
    local extra = bars.extras[key]
    if extra then return extra.frame end
    return list[key] and list[key].header
end

local function enabled(key)
    return bars.active and bars:Config(key).enabled and bars:Available(key) and not bars.released
end
bars.IsShownBar = function(_, key)
    local extra = bars.extras[key]
    if extra then return bars.active and not bars.released and extra.shown() end
    return enabled(key)
end

-- The height and width a part takes in the stack, and whether it takes room.
local function stackSize(key)
    local extra = bars.extras[key]
    if extra then
        local width, height = extra.size()
        return width, height, bars:IsShownBar(key)
    end
    if not bars.byKey[key] then return 0, 0, false end
    local width, height = bars:Footprint(key)
    return width, height, enabled(key)
end

local function setDefault(key, point, x, y)
    local default = bars.defaults[key]
    if not default then
        local blizzard = BLIZZARD[key]
        default = { aurochs = {} }
        if blizzard then
            for _, name in ipairs({ "classic", "modern" }) do
                default[name] = { point = blizzard.point, relPoint = blizzard.relPoint, x = blizzard.x, y = blizzard.y }
            end
        end
        bars.defaults[key] = default
    end
    local aurochs = default.aurochs
    aurochs.point, aurochs.relPoint, aurochs.x, aurochs.y, aurochs.stack = point, nil, x, y, nil
end

local function same(a, b)
    return a and b and a.point == b.point and (a.relPoint or a.point) == (b.relPoint or b.point)
        and math.abs((a.x or 0) - b.x) < 0.01 and math.abs((a.y or 0) - b.y) < 0.01
end
bars.SamePosition = function(_, a, b) return same(a, b) end

-- Default spots and the bottom stack's top, from the current sizes.
function bars:ComputeDefaults()
    local db = self.db
    local y, top = db.bottomOffset, 0
    for _, key in ipairs(STACK) do
        local _, height, shown = stackSize(key)
        setDefault(key, "BOTTOM", 0, y)
        local cfg = configOf(key)
        if shown and height > 0 and cfg and not cfg.moved then
            top = math.max(top, y + height)
            y = y + height + db.rowSpacing
        end
    end
    -- The columns stand on the main bars' bottom edge, or on the micro menu
    -- and bags while those hold the corner.
    local x, corner = -4, self:CornerTop()
    for _, key in ipairs({ "4", "5" }) do
        local width = self:Footprint(key)
        setDefault(key, "BOTTOMRIGHT", x, corner)
        if enabled(key) and width > 0 and not self:Config(key).moved then x = x - width - db.barSpacing end
    end
    local mainWidth = enabled("1") and self:Footprint("1") or 12 * db.buttonSize + 11 * 4
    local exitWidth = self:Footprint("vehicle")
    setDefault("vehicle", "BOTTOM", -(mainWidth / 2 + db.barSpacing + exitWidth / 2), db.bottomOffset)
    for key, extra in pairs(self.extras) do
        if extra.default then setDefault(key, extra.default()) end
    end
    if self.LineUpMenus then self:LineUpMenus(bars.defaults) end
    -- Blizzard's spots are fixed: the stack's top is the highest bar on the bottom edge.
    if engine.Layout:GetActiveLayout() ~= "aurochs" then
        top = 0
        for _, key in ipairs(STACK) do
            local _, height, shown = stackSize(key)
            local cfg, default = configOf(key), activeDefault(key)
            local relative = default.relPoint or default.point
            if shown and height > 0 and cfg and not cfg.moved and relative:find("BOTTOM") then
                top = math.max(top, default.y + height)
            end
        end
    end
    return top
end

-- A bar the editor has not moved sits at its default in the active layout.
local function place(key)
    local cfg, default = configOf(key), activeDefault(key)
    if not cfg.moved then
        local position = cfg.position
        position.point, position.relPoint, position.x, position.y, position.stack =
            default.point, default.relPoint, default.x, default.y, nil
    end
    engine.Layout:Place(frameOf(key), cfg.position)
end

-- The editor moved, nudged, reset or undid a bar: moved unless it is back at
-- its default spot.
function bars:OnLayoutChanged(key)
    local cfg = configOf(key)
    if cfg then cfg.moved = not same(cfg.position, activeDefault(key)) end
end

-- Applying -------------------------------------------------------------------------------------

-- Everything, out of combat. shown: the module is on (onDisable passes false).
function bars:ApplyNow(shown)
    if not self.db then return end
    if shown == nil then shown = self.handle:IsEnabled() end
    self.active = shown and true or false
    -- Blizzard's Edit Mode moves Blizzard's bars while it is open. Without
    -- secure snippets bar 1 cannot page, so Blizzard keeps every bar.
    local snippets = engine:SecureSnippetsRun()
    if self.active and not snippets and not self.warnedSnippets then
        self.warnedSnippets = true
        engine.Log:Warn(addonName, "bars.snippets", "Secure snippets do not run on this client; Blizzard's bars stay.")
    end
    self.released = self.active and (engine.EditMode:IsActive() or not snippets)
    local own = self.active and not self.released
    for _, spec in ipairs(self.SPECS) do
        local bar = header(spec)
        if own and enabled(spec.key) then adopt(bar) else release(bar) end
    end
    if own then
        self.handle:HideBlizzard("bars")
    else
        self.handle:RestoreBlizzard("bars")
    end
    -- Sizes first: the positions depend on the bars below and beside each one.
    for _, bar in pairs(list) do if bar.adopted then layout(bar) end end
    -- The extras size themselves first (the status bars follow bar 1's width).
    for key, extra in pairs(self.extras) do extra.apply(own and self:IsShownBar(key)) end
    local top = self:ComputeDefaults()
    for key, bar in pairs(list) do
        if bar.adopted then
            place(key)
            setDriver(bar, "visibility", self:VisibilityDriver(key))
        end
    end
    for key in pairs(self.extras) do
        if own and self:IsShownBar(key) then place(key) end
    end
    engine.Layout:SetBottomStack(addonName, own and top > 0 and top or nil)
    if self.ApplyHotkeys then self:ApplyHotkeys() end
    -- The skin last: font sizes follow each button's scale.
    if self.ApplySkin then self:ApplySkin() end
    if self.ApplyFade then self:ApplyFade() end
end

-- /auro report: every bar that should show holds Blizzard's buttons.
function bars:SelfTest(add)
    if self.released then
        add("warn", "Blizzard's bars are shown: Edit Mode is open or secure snippets do not run.")
        return
    end
    local shown = 0
    for _, spec in ipairs(self.SPECS) do
        local bar = list[spec.key]
        -- A character with no forms or stances has nothing to hold: the bar hides.
        local formless = spec.stance and stanceCount() == 0
        if enabled(spec.key) and not formless then
            shown = shown + 1
            local count = bar and bar.adopted and math.floor(math.min(self:ButtonCount(spec.key), #bar.buttons)) or 0
            local held = 0
            for i = 1, count do
                if bar.buttons[i]:GetParent() == bar.header then held = held + 1 end
            end
            if count == 0 then
                add("fail", spec.label .. " is on but holds none of Blizzard's buttons.")
            elseif held < count then
                add("warn", string.format("%s: %d of %d buttons were taken back by another addon or Blizzard.",
                    spec.label, count - held, count))
            end
        end
    end
    if self.MenuSelfTest then self:MenuSelfTest(add) end
    if self.LootSelfTest then self:LootSelfTest(add) end
    if self.DurabilitySelfTest then self:DurabilitySelfTest(add) end
    add("pass", shown .. " bar(s) on.")
end

-- The engine's WhenSafe, not the handle's: turning off in combat must still
-- hand the bars back once combat ends. The latest call wins.
function bars:Apply(shown)
    engine:WhenSafe(addonName .. ":apply", function() bars:ApplyNow(shown) end)
end

-- Native layout passes and form changes: one pass after combat.
function bars:Queue()
    if self.queued then return end
    self.queued = true
    engine:WhenSafe(addonName .. ":queue", function()
        bars.queued = false
        if bars.active then bars:ApplyNow() end
    end)
end
