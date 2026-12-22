-- Boxes: plain flat panels the player draws behind or among AuroUI's frames
--. Up to eight per profile, each moved in the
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

local LIMITS = { width = { 4, 2000 }, height = { 4, 1200 }, opacity = { 0, 100 }, margin = { 0, 40 } }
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
-- Fit around: the box follows frames' edges (a margin out) instead of its own
-- place and size. "bottom" is the group Blizzard's bar art backed: bars 1 to
-- 3, the status bars, the micro menu and the bag bar; any layout entry's id
-- ("AuroChat:window") fits one frame.
local GROUPS = {
    bottom = { label = "Bottom action bars (group)",
        ids = { "AuroBars:bar1", "AuroBars:bar2", "AuroBars:bar3", "AuroBars:status", "AuroBars:micro",
            "AuroBars:bags" } },
}
Boxes.GROUPS = GROUPS

Boxes.LAYOUTS = {
    { value = "all", label = "Every layout" },
    { value = "aurochs", label = "Aurochs" },
    { value = "blizzard", label = "Blizzard Classic and Modern" },
}

local function valid(choices, value)
    for _, choice in ipairs(choices) do
        if choice.value == value then return true end
    end
    return false
end

-- Box 1 out of the box: the backdrop behind Blizzard Classic's and Modern's
-- bottom bars, as Blizzard's bar art had. It spans bar 2's left edge (-601)
-- to bar 3's right edge (591) with 4 to spare, from the screen's bottom to the
-- top of the bars 2 and 3 row (88 + 36) and 4 more. Off in Aurochs.
local BLIZZARD_BACKDROP = { point = "BOTTOM", x = -5, y = 0 }
Boxes.VERSION = 3

local function defaultsFor(index)
    local box = {
        enabled = false, name = "", width = 240, height = 60, color = "surface", custom = { 0, 0, 0 },
        opacity = 70, border = true, layer = "BACKGROUND", show = "always", layouts = "all", fit = "none",
        margin = 4, positions = {},
    }
    if index == 1 then
        box.enabled, box.name, box.width, box.height, box.layouts = true, "Bar backdrop", 1200, 128, "blizzard"
        box.fit = "bottom"
    end
    return box
end
Boxes.Defaults = function(_, index) return defaultsFor(index) end

local function copy(position)
    return { point = position.point, relPoint = position.relPoint, x = position.x, y = position.y }
end

-- A box's first place in a layout: box 1 behind Blizzard's bars in Classic
-- and Modern; otherwise the screen's centre, stacked so new boxes do not
-- cover each other.
local function defaultPosition(index, layout)
    if index == 1 and engine.Layout:IsBlizzard(layout) then return copy(BLIZZARD_BACKDROP) end
    return { point = "CENTER", x = 0, y = 150 - (index - 1) * 70 }
end
Boxes.DefaultPosition = function(_, index, layout) return defaultPosition(index, layout) end

-- The defaults by layout, for the layout editor's resets.
local function defaultsByLayout(index)
    local list = {}
    for _, layout in ipairs(engine.Layout.LAYOUTS) do list[layout.value] = defaultPosition(index, layout.value) end
    return list
end

-- Profiles from before box 1's backdrop (version 1) made box 1 off and
-- untouched: those take the new box 1. A box 1 the player changed stays.
-- Version 3: box 1's backdrop fits around the bottom bars; a box 1 with its
-- fixed version-2 size takes that, any other box 1 and the rest fit nothing.
local function upgrade(settings)
    local version = tonumber(settings.boxesVersion) or 1
    if version >= Boxes.VERSION then return end
    settings.boxesVersion = Boxes.VERSION
    local old = type(settings.boxes) == "table" and settings.boxes[1]
    if version < 2 and type(old) == "table" and old.enabled == false and (old.name == nil or old.name == "")
        and (old.width == nil or old.width == 240) and (old.height == nil or old.height == 60) then
        settings.boxes[1] = nil
        return
    end
    for index, box in pairs(type(settings.boxes) == "table" and settings.boxes or {}) do
        if type(box) == "table" and box.fit == nil then
            box.fit = (index == 1 and box.width == 1200 and box.height == 128) and "bottom" or "none"
        end
    end
end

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
    upgrade(settings)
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
    box.margin = number(box.margin, LIMITS.margin, base.margin)
    if type(box.fit) ~= "string" or engine.IsSecret(box.fit)
        or not (box.fit == "none" or GROUPS[box.fit] or box.fit:match("^[%w_]+:[%w_]+$")) then
        box.fit = base.fit
    end
    if not valid(self.COLORS, box.color) then box.color = base.color end
    if not valid(self.LAYERS, box.layer) then box.layer = base.layer end
    if not valid(self.SHOW, box.show) then box.show = base.show end
    if not valid(self.LAYOUTS, box.layouts) then box.layouts = base.layouts end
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
    local layout = engine.Layout:GetActiveLayout()
    if not box then return defaultPosition(index, layout) end
    local position = box.positions[layout]
    if not engine.Layout:IsValidPosition(position) then
        position = defaultPosition(index, layout)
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

-- The edges of the frames a box fits around, in UIParent units from its
-- centre: left, right, bottom, top; nil when none of them is shown. The
-- layout editor's own geometry, so it agrees with the movers.
function Boxes:FitBounds(fit)
    local ids = GROUPS[fit] and GROUPS[fit].ids or { fit }
    local left, right, bottom, top
    for _, id in ipairs(ids) do
        local entry = engine.Layout:GetEntry(id)
        local spec = entry and entry.spec
        if spec and entry.owner ~= OWNER and (spec.isActive == nil or spec.isActive()) then
            local width, height = spec.size()
            width, height = engine.SafeNumber(width, 0), engine.SafeNumber(height, 0)
            local position = spec.get()
            if width > 0 and height > 0 and engine.Layout:IsValidPosition(position) then
                local x, y = engine.Layout:CentreOf(position, width, height)
                local inset = engine.SafeNumber(spec.inset, 0)
                local l, r = x - width / 2 + inset, x + width / 2 - inset
                local b, t = y - height / 2 + inset, y + height / 2 - inset
                left, right = math.min(left or l, l), math.max(right or r, r)
                bottom, top = math.min(bottom or b, b), math.max(top or t, t)
            end
        end
    end
    if not left then return nil end
    return left, right, bottom, top
end

local function fitted(box) return box.fit ~= "none" end
Boxes.IsFitted = function(_, box) return fitted(box) end

-- Places a box: around its frames, or at its own place and size.
local function place(index, box, frame)
    if fitted(box) then
        local left, right, bottom, top = Boxes:FitBounds(box.fit)
        if not left then
            frame.fitMissing = true
            return false
        end
        frame.fitMissing = nil
        local margin = box.margin
        local width, height = right - left + 2 * margin, top - bottom + 2 * margin
        local x, y = (left + right) / 2, (bottom + top) / 2
        if frame.fitKey ~= string.format("%.2f %.2f %.2f %.2f", x, y, width, height) then
            frame.fitKey = string.format("%.2f %.2f %.2f %.2f", x, y, width, height)
            frame:SetSize(width, height)
            frame:ClearAllPoints()
            frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
        end
        return true
    end
    frame.fitKey, frame.fitMissing = nil, nil
    frame:SetSize(box.width, box.height)
    engine.Layout:Place(frame, Boxes:Position(index))
    return true
end

-- On, and meant for the active layout.
local function inLayout(box)
    if not box.enabled then return false end
    if box.layouts == "all" then return true end
    local blizzard = engine.Layout:IsBlizzard()
    return (box.layouts == "blizzard") == (blizzard and true or false)
end
Boxes.InLayout = function(_, box) return inLayout(box) end

local function wanted(box)
    if not inLayout(box) then return false end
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
    -- A box never shown in this layout gets no frame yet.
    if not inLayout(box) and not Boxes.frames[index] then return end
    local frame = frameFor(index)
    local Skin = engine.Skin
    frame.fitKey = nil
    local placed = place(index, box, frame)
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
    -- In the Aurochs theme a bordered box wears the iron rim, as windows do.
    if box.border then engine.Theme:Rim(frame) else engine.Theme:Unrim(frame) end
    -- Editing the layout shows every box that is on, whatever its condition, so it can be moved.
    frame:SetShown(placed and (wanted(box) or (inLayout(box) and engine.Layout:IsUnlocked())))
end

-- Fitted boxes follow their frames as bars resize and move: a light check
-- four times a second, only while a fitted box is on in this layout.
local elapsedFit = 0
local function followFits(_, elapsed)
    elapsedFit = elapsedFit + elapsed
    if elapsedFit < 0.25 then return end
    elapsedFit = 0
    for index = 1, COUNT do
        local box, frame = Boxes:Get(index), Boxes.frames[index]
        if box and frame and inLayout(box) and fitted(box) then
            local was = frame.fitMissing
            local placed = place(index, box, frame)
            if was ~= frame.fitMissing then
                frame:SetShown(placed and (wanted(box) or engine.Layout:IsUnlocked()))
            end
        end
    end
end
Boxes.FollowFits = function() elapsedFit = 1; followFits(nil, 0) end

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
    -- Boxes keep their own defaults (per box and layout), never the layout
    -- editor's default-position migrations or its notice about them.
    local layout = engine.settings.layout
    if type(layout) == "table" and type(layout.versions) == "table" then
        layout.versions[OWNER] = engine.Layout.DEFAULTS_VERSION
    end
    for index = 1, COUNT do
        self.entries[index] = engine.Layout:Register(OWNER, "box" .. index, {
            label = self:Label(index),
            default = defaultsByLayout(index),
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
                local frame, box = Boxes.frames[index], Boxes:Get(index)
                if frame and box then place(index, box, frame) end
            end,
            -- A fitted box follows its frames, so it has no mover.
            isActive = function()
                local box = Boxes:Get(index)
                return box ~= nil and inLayout(box) and not fitted(box)
            end,
        })
    end
    self:ApplyAll()
    self.ticker:SetScript("OnUpdate", followFits)
end

Boxes.ticker = CreateFrame("Frame")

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

-- Out-of-box states: one box, or every box, back to its defaults, its
-- settings and its place in every layout.
function Boxes:ResetBox(index)
    if not engine.settings then return false end
    engine.settings.boxes = type(engine.settings.boxes) == "table" and engine.settings.boxes or {}
    engine.settings.boxes[index] = defaultsFor(index)
    self:Apply(index)
    engine.Layout:Refresh()
    return true
end

function Boxes:ResetAll()
    if not engine.settings then return false end
    engine.settings.boxes = {}
    engine.settings.boxesVersion = Boxes.VERSION
    for index = 1, COUNT do self:Apply(index) end
    engine.Layout:Refresh()
    return true
end

-- Settings (the Layout page's Boxes section) ------------------------------------------------------

Boxes.selected = 1

function Boxes:BuildSettings()
    local function current() return Boxes:Get(Boxes.selected) end
    local function field(name) return function() local box = current(); return box and box[name] end end
    -- These change which movers show, their size or their label.
    local moves = { enabled = true, fit = true, layouts = true, width = true, height = true, name = true }
    local function store(name)
        return function(value)
            local box = current()
            if not box then return end
            box[name] = value
            Boxes:Apply(Boxes.selected)
            if moves[name] then engine.Layout:Refresh() end
        end
    end
    local function off() local box = current(); return not (box and box.enabled) end
    local function sized() local box = current(); return off() or (box and fitted(box)) end
    local function sizedReason()
        if off() then return "Turn on Show this box first." end
        return "Set Fit around to Nothing to size and move it yourself."
    end
    local function fitChoices()
        local list = { { value = "none", label = "Nothing (move it yourself)" } }
        for key, group in pairs(GROUPS) do list[#list + 1] = { value = key, label = group.label } end
        local frames = {}
        for _, owner in ipairs(engine.Layout:GetOwners()) do
            if owner ~= OWNER then
                for _, entry in ipairs(engine.Layout:GetEntries(owner)) do
                    frames[#frames + 1] = { value = entry.id,
                        label = engine:ModuleTitle(owner) .. ": " .. entry.spec.label }
                end
            end
        end
        table.sort(frames, function(a, b) return a.label < b.label end)
        for _, choice in ipairs(frames) do list[#list + 1] = choice end
        local box = current()
        if box and box.fit ~= "none" and not GROUPS[box.fit] and not engine.Layout:GetEntry(box.fit) then
            list[#list + 1] = { value = box.fit, label = box.fit .. " (not loaded)" }
        end
        return list
    end
    local function report(text) if engine.SetOptionsStatus then engine:SetOptionsStatus(text) end end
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
        { type = "select", label = "Fit around", choices = fitChoices, get = field("fit"), set = store("fit"),
          description = "The box follows those frames' edges as they move and resize. A frame that is hidden "
              .. "is left out; with none shown, the box hides.", disabled = off, disabledReason = offReason },
        { type = "range", label = "Fit margin", min = LIMITS.margin[1], max = LIMITS.margin[2], step = 1,
          get = field("margin"), set = store("margin"), description = "Room between the frames and the box's edge.",
          hidden = function() local box = current(); return not (box and fitted(box)) end,
          disabled = off, disabledReason = offReason },
        { type = "range", label = "Box width", min = LIMITS.width[1], max = LIMITS.width[2], step = 1,
          get = field("width"), set = store("width"), disabled = sized, disabledReason = sizedReason },
        { type = "range", label = "Box height", min = LIMITS.height[1], max = LIMITS.height[2], step = 1,
          get = field("height"), set = store("height"), disabled = sized, disabledReason = sizedReason },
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
          description = "The suite's 1-pixel border, and the iron rim in the Aurochs theme.", disabled = off,
          disabledReason = offReason },
        { type = "select", label = "Box layer", choices = Boxes.LAYERS, get = field("layer"), set = store("layer"),
          description = "Behind everything suits backdrops; Among bars and frames can cover them.",
          disabled = off, disabledReason = offReason },
        { type = "select", label = "Show box", choices = Boxes.SHOW, get = field("show"), set = store("show"),
          description = "Unlock frames shows every box that is on, so it can be moved.",
          disabled = off, disabledReason = offReason },
        { type = "select", label = "Show in layouts", choices = Boxes.LAYOUTS, get = field("layouts"),
          set = store("layouts"), disabled = off, disabledReason = offReason,
          description = "Box 1 starts as the backdrop behind Blizzard Classic's and Modern's bars." },
        { type = "button", label = "Reset this box's place",
          description = "Back to its first place in the active layout.",
          disabled = sized, disabledReason = sizedReason,
          action = function()
              local box = current()
              if not box then return end
              local layout = engine.Layout:GetActiveLayout()
              box.positions[layout] = defaultPosition(Boxes.selected, layout)
              Boxes:ApplyAll()
              engine.Layout:Refresh()
              report(Boxes:Label(Boxes.selected) .. " is back at its place in this layout.")
          end },
        { type = "button", label = "Reset this box", confirm = true,
          description = "Its settings and its place in every layout back to how AuroUI starts.",
          action = function()
              Boxes:ResetBox(Boxes.selected)
              report(Boxes:Label(Boxes.selected) .. " is back to its defaults.")
          end },
        { type = "button", label = "Reset all boxes", confirm = true,
          description = "Every box back to how AuroUI starts: box 1 behind Blizzard's bars in Classic and Modern, "
              .. "the others off.",
          action = function()
              Boxes:ResetAll()
              report("Every box is back to its defaults.")
          end },
    }
end
