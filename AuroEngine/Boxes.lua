-- Boxes: plain flat panels the player draws behind or among AuroUI's frames
-- (Docs/Reviews/Boxes-2026-12.md). Up to eight per profile, each moved in the
-- layout editor with its own place in every layout; a size, a layer, the suite's
-- colors or a custom one, an opacity, a border and when to show. No scripts
-- and no anchoring to other addons' frames. Not secure: they show and hide in
-- combat freely.
local _, engine = ...
local Boxes = {}
engine.Boxes = Boxes

local COUNT = 8
local OWNER = "Boxes"
Boxes.COUNT = COUNT

local LIMITS = { width = { 4, 2000 }, height = { 4, 1200 }, opacity = { 0, 100 } }
Boxes.LIMITS = LIMITS

Boxes.COLORS = {
    { value = "surface", label = "Surface (suite)" },
    { value = "panel", label = "Panel (suite)" },
    { value = "accent", label = "Accent (suite)" },
    { value = "custom", label = "Custom color" },
}
Boxes.LAYERS = {
    { value = "BACKGROUND", label = "Behind everything" },
    { value = "LOW", label = "Behind bars and frames" },
    { value = "MEDIUM", label = "Among bars and frames" },
}
Boxes.SHOW = {
    { value = "always", label = "Always" },
    { value = "combat", label = "In combat" },
    { value = "ooc", label = "Out of combat" },
}

local function valid(choices, value)
    for _, choice in ipairs(choices) do
        if choice.value == value then return true end
    end
    return false
end

local function defaultsFor(index)
    return {
        enabled = false, name = "", width = 240, height = 60, color = "surface", custom = { 0, 0, 0 },
        opacity = 70, border = true, layer = "BACKGROUND", show = "always", positions = {},
    }, index
end

-- Each box starts at the screen's centre, stacked so new boxes do not cover each other.
local function defaultPosition(index)
    return { point = "CENTER", x = 0, y = 150 - (index - 1) * 70 }
end
Boxes.DefaultPosition = function(_, index) return defaultPosition(index) end

local function number(value, range, fallback)
    if type(value) ~= "number" or value ~= value or value % 1 ~= 0 or value < range[1] or value > range[2] then
        return fallback
    end
    return value
end

-- The saved box, repaired and filled in place (AceDB keeps what the profile holds).
function Boxes:Get(index)
    local settings = engine.settings
    if not settings then return nil end
    settings.boxes = type(settings.boxes) == "table" and settings.boxes or {}
    local box = settings.boxes[index]
    local base = defaultsFor(index)
    if type(box) ~= "table" then
        box = base
        settings.boxes[index] = box
    end
    if type(box.enabled) ~= "boolean" then box.enabled = base.enabled end
    if type(box.border) ~= "boolean" then box.border = base.border end
    if type(box.name) ~= "string" or engine.IsSecret(box.name) then box.name = base.name end
    box.width = number(box.width, LIMITS.width, base.width)
    box.height = number(box.height, LIMITS.height, base.height)
    box.opacity = number(box.opacity, LIMITS.opacity, base.opacity)
    if not valid(self.COLORS, box.color) then box.color = base.color end
    if not valid(self.LAYERS, box.layer) then box.layer = base.layer end
    if not valid(self.SHOW, box.show) then box.show = base.show end
    local custom = box.custom
    if type(custom) ~= "table" or type(custom[1]) ~= "number" or type(custom[2]) ~= "number"
        or type(custom[3]) ~= "number" then
        box.custom = base.custom
    end
    if type(box.positions) ~= "table" then box.positions = {} end
    return box
end

-- The box's place in the active layout; a layout it has no place in yet starts at the default.
function Boxes:Position(index)
    local box = self:Get(index)
    if not box then return defaultPosition(index) end
    local layout = engine.Layout:GetActiveLayout()
    local position = box.positions[layout]
    if not engine.Layout:IsValidPosition(position) then
        position = defaultPosition(index)
        box.positions[layout] = position
    end
    return position
end

function Boxes:Label(index)
    local box = self:Get(index)
    local name = box and box.name ~= "" and box.name or nil
    return "Box " .. index .. (name and (": " .. name) or "")
end

-- Frames -----------------------------------------------------------------------------------------

Boxes.frames = {}

local function frameFor(index)
    local frame = Boxes.frames[index]
    if frame then return frame end
    frame = CreateFrame("Frame", nil, UIParent)
    frame:Hide()
    frame.fill = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    frame.fill:SetAllPoints(frame)
    Boxes.frames[index] = frame
    return frame
end

local function inCombat()
    return (InCombatLockdown and InCombatLockdown()) or Boxes.combat == true
end

local function wanted(box)
    if not box.enabled then return false end
    if box.show == "combat" then return inCombat() end
    if box.show == "ooc" then return not inCombat() end
    return true
end

-- Lays a box's look and visibility; its place comes from the layout editor.
function Boxes:Apply(index)
    local box = self:Get(index)
    if not box then return end
    local entry = self.entries and self.entries[index]
    if entry then entry.spec.label = self:Label(index) end
    -- A box never turned on gets no frame.
    if not box.enabled and not Boxes.frames[index] then return end
    local frame = frameFor(index)
    local Skin = engine.Skin
    frame:SetSize(box.width, box.height)
    frame:SetFrameStrata(box.layer)
    frame:SetFrameLevel(1)
    Skin:Flat(frame, box.color == "custom" and "surface" or box.color, "border")
    local alpha = box.opacity / 100
    if box.color == "custom" then
        Skin:SetFillAlpha(frame, 0)
        frame.fill:SetColorTexture(box.custom[1], box.custom[2], box.custom[3], alpha)
        frame.fill:Show()
    else
        Skin:SetFillAlpha(frame, alpha)
        frame.fill:Hide()
    end
    if box.border then Skin:SetBorderColor(frame, nil) else Skin:SetBorderColor(frame, 0, 0, 0, 0) end
    -- Editing the layout shows every box that is on, whatever its condition, so it can be moved.
    frame:SetShown(wanted(box) or (box.enabled and engine.Layout:IsUnlocked()))
    engine.Layout:Place(frame, self:Position(index))
end

function Boxes:ApplyAll()
    if not engine.settings then return end
    for index = 1, COUNT do
        self:Apply(index)
    end
end

-- Registers the eight boxes with the layout editor once the profile is loaded
-- (engine:OnLogin).
function Boxes:Init()
    if self.entries or not engine.settings then return end
    self.entries = {}
    for index = 1, COUNT do
        self.entries[index] = engine.Layout:Register(OWNER, "box" .. index, {
            label = self:Label(index),
            default = defaultPosition(index),
            -- Placed by the player, so choosing a layout or resetting every
            -- position leaves them; Reset Boxes puts them back.
            userPlaced = true,
            get = function() return Boxes:Position(index) end,
            size = function()
                local box = Boxes:Get(index)
                if not box then return 0, 0 end
                return box.width, box.height
            end,
            apply = function()
                local frame = Boxes.frames[index]
                if frame then engine.Layout:Place(frame, Boxes:Position(index)) end
            end,
            isActive = function()
                local box = Boxes:Get(index)
                return box ~= nil and box.enabled
            end,
        })
    end
    self:ApplyAll()
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    Boxes.combat = event == "PLAYER_REGEN_DISABLED"
    if Boxes.entries then
        for index = 1, COUNT do Boxes:Apply(index) end
    end
end)
engine:On("ProfileChanged", function() if Boxes.entries then Boxes:ApplyAll() end end)
engine:On("LayoutPresetChanged", function() if Boxes.entries then Boxes:ApplyAll() end end)
engine:On("LayoutUnlocked", function() if Boxes.entries then Boxes:ApplyAll() end end)

-- Settings (the Layout page's Boxes section) ------------------------------------------------------

Boxes.selected = 1

function Boxes:BuildSettings()
    local function current() return Boxes:Get(Boxes.selected) end
    local function field(name) return function() local box = current(); return box and box[name] end end
    local function store(name)
        return function(value)
            local box = current()
            if not box then return end
            box[name] = value
            Boxes:Apply(Boxes.selected)
            if name == "width" or name == "height" then engine.Layout:Refresh() end
        end
    end
    local function off() local box = current(); return not (box and box.enabled) end
    local offReason = "Turn on Show this box first."
    local function boxChoices()
        local list = {}
        for index = 1, COUNT do
            local box = Boxes:Get(index)
            list[#list + 1] = { value = index,
                label = Boxes:Label(index) .. ((box and box.enabled) and "" or " (off)") }
        end
        return list
    end
    return {
        { type = "header", label = "Boxes" },
        { type = "note", label = "Boxes intro",
          text = "Plain flat panels to draw behind or among your frames, such as a backdrop behind the action "
              .. "bars or a frame around chat and the meter. Each profile has eight; each keeps its own place in "
              .. "every layout. Move them with Unlock frames." },
        { type = "select", label = "Box", choices = boxChoices,
          get = function() return Boxes.selected end, set = function(value) Boxes.selected = value end,
          description = "The box the settings below change." },
        { type = "toggle", label = "Show this box", get = field("enabled"), set = store("enabled") },
        { type = "text", label = "Box name", maxLetters = 40, get = field("name"), set = store("name"),
          description = "Your own label, shown here and on its mover.", disabled = off, disabledReason = offReason },
        { type = "range", label = "Box width", min = LIMITS.width[1], max = LIMITS.width[2], step = 1,
          get = field("width"), set = store("width"), disabled = off, disabledReason = offReason },
        { type = "range", label = "Box height", min = LIMITS.height[1], max = LIMITS.height[2], step = 1,
          get = field("height"), set = store("height"), disabled = off, disabledReason = offReason },
        { type = "select", label = "Box color", choices = Boxes.COLORS, get = field("color"), set = store("color"),
          description = "The suite's colors follow the Appearance page.", disabled = off,
          disabledReason = offReason },
        { type = "color", label = "Box custom color",
          hidden = function() local box = current(); return not (box and box.color == "custom") end,
          get = function()
              local box = current()
              return box and { box.custom[1], box.custom[2], box.custom[3] } or { 0, 0, 0 }
          end,
          set = function(color) store("custom")({ color[1], color[2], color[3] }) end },
        { type = "range", label = "Box opacity", min = 0, max = 100, step = 5,
          format = function(value) return value .. "%" end,
          get = field("opacity"), set = store("opacity"), disabled = off, disabledReason = offReason },
        { type = "toggle", label = "Box border", get = field("border"), set = store("border"),
          description = "The suite's 1-pixel border.", disabled = off, disabledReason = offReason },
        { type = "select", label = "Box layer", choices = Boxes.LAYERS, get = field("layer"), set = store("layer"),
          description = "Behind everything suits backdrops; Among bars and frames can cover them.",
          disabled = off, disabledReason = offReason },
        { type = "select", label = "Show box", choices = Boxes.SHOW, get = field("show"), set = store("show"),
          description = "Unlock frames shows every box that is on, so it can be moved.",
          disabled = off, disabledReason = offReason },
        { type = "button", label = "Reset this box's place",
          description = "Back to the screen's centre in the active layout.",
          disabled = off, disabledReason = offReason,
          action = function()
              local box = current()
              if not box then return end
              box.positions[engine.Layout:GetActiveLayout()] = defaultPosition(Boxes.selected)
              Boxes:ApplyAll()
              engine.Layout:Refresh()
          end },
    }
end
