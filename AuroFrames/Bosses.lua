-- AuroFrames' boss frames (M5e): boss1 to boss5 in a line at the top right,
-- one of the grids in Groups.lua. Each is an engine unit frame with unit
-- watching, so the client shows and hides it, in combat too, with a portrait
-- and a cast bar to its left, as Blizzard's boss frames.
--
-- The line keeps room for five; the bosses that are up sit at its start,
-- centre or end, or spread along it. Bosses fill boss1, boss2 and so on, so
-- the highest one up is the count. They usually appear in combat, so where
-- the client runs secure snippets (checked live, out of combat), a secure
-- state handler moves them from offsets worked out beforehand.
-- Otherwise they are aligned out of combat only, and a boss
-- that appears in combat takes its slot from the start of the line.
--
-- The flag carriers (FlagCarriers.lua) are built here too, on arena1 to arena5,
-- always from the start of their line.
local _, frames = ...
local engine = AuroEngine
local UnitFrame, CastBar = engine.UnitFrame, engine.CastBar

local CAST_GAP = 4
local BOSS_COUNT = "[@boss5,exists]5;[@boss4,exists]4;[@boss3,exists]3;[@boss2,exists]2;[@boss1,exists]1;0"
local SNIPPET = [[
    local n = tonumber(newstate) or 0
    local point = self:GetAttribute("corner")
    for i = 1, 5 do
        local f = self:GetFrameRef("boss" .. i)
        local x, y = self:GetAttribute("x-" .. n .. "-" .. i), self:GetAttribute("y-" .. n .. "-" .. i)
        if f and point and x and y then
            f:ClearAllPoints()
            f:SetPoint(point, "$parent", point, x, y)
        end
    end
]]

-- Slot of boss i when n of `slots` are up, in steps from the line's start.
function frames.BossSlot(align, i, n, slots)
    if n < 1 or i > n or align == "start" then return i - 1 end
    if align == "end" then return slots - n + i - 1 end
    if align == "spread" then
        if n == 1 then return (slots - 1) / 2 end
        return (i - 1) * (slots - 1) / (n - 1)
    end
    return (slots - n) / 2 + i - 1
end

-- Where boss i of n sits in the grid's container: its corner and offsets.
function frames:BossPoint(info, db, i, n)
    local layout = self:GridLayout(info, db)
    local slot = frames.BossSlot(db.units[info.unit].align or "start", i, n, info.count)
    return layout.corner, slot * layout.along[1], slot * layout.along[2]
end

local function present(count)
    for i = count, 1, -1 do
        local ok, exists = pcall(UnitExists, "boss" .. i)
        if ok and not engine.IsSecret(exists) and exists == true then return i end
    end
    return 0
end

local function handlerOf(grid)
    if grid.handler ~= nil then return grid.handler end
    grid.handler = false
    if type(RegisterStateDriver) ~= "function" or not engine:SecureSnippetsRun() then return false end
    local ok, handler = pcall(CreateFrame, "Frame", nil, grid.container, "SecureHandlerStateTemplate")
    if not ok or not handler or type(handler.SetFrameRef) ~= "function" then return false end
    for i, frame in ipairs(grid.bosses) do handler:SetFrameRef("boss" .. i, frame) end
    handler:SetAttribute("_onstate-bosscount", SNIPPET)
    grid.handler = handler
    return handler
end

-- Places the bosses now (out of combat), and gives the handler every slot.
function frames:PlaceBosses(grid, info, db)
    local handler = db.units[info.unit].align and handlerOf(grid)
    if handler then
        handler:SetAttribute("corner", self:GridLayout(info, db).corner)
        for n = 0, info.count do
            for i = 1, info.count do
                local _, x, y = self:BossPoint(info, db, i, n)
                handler:SetAttribute("x-" .. n .. "-" .. i, x)
                handler:SetAttribute("y-" .. n .. "-" .. i, y)
            end
        end
        RegisterStateDriver(handler, "bosscount", BOSS_COUNT)
    end
    local n = db.units[info.unit].align and present(info.count) or 0
    for i, frame in ipairs(grid.bosses) do
        local point, x, y = self:BossPoint(info, db, i, n)
        frame:ClearAllPoints()
        frame:SetPoint(point, grid.container, point, x, y)
    end
end

local function createBoss(grid, info, i)
    local frame = UnitFrame:Create("AuroFrames", "AuroFrames" .. info.name .. i, (info.token or "boss") .. i, {
        parent = grid.container,
        onUpdate = function(self)
            if self.castBar then CastBar:Update(self.castBar) end
            if self.note then frames:UpdateCarrier(self) end
        end,
    })
    frame.castBar = CastBar:Create("AuroFrames", frame, frame.unit)
    frame.note = false
    if info.unit == "flag" then frames:DecorateCarrier(frame) end
    return frame
end

-- Builds or reconfigures the five frames. Out of combat.
function frames:StartBosses(grid, info, db)
    local cfg, shared = db.units[info.unit], self:SharedFor(info, db)
    grid.bosses = grid.bosses or {}
    grid.container:Show()
    for i = 1, info.count do
        local frame = grid.bosses[i] or createBoss(grid, info, i)
        grid.bosses[i] = frame
        UnitFrame:Configure(frame, cfg, shared)
        if UnitFrame:IsActive(frame) then UnitFrame:Update(frame) else UnitFrame:Activate(frame) end
        if frame.note then self:ConfigureCarrier(frame, cfg, db.textStyle) end
        if self.handle then self.handle:RegisterClickFrame(frame) end
        -- Blizzard's boss frames cast to their left on a bar as wide as the frame. In a row
        -- (Aurochs) the bar sits above each boss instead, clear of its neighbour.
        local bar = frame.castBar
        bar:ClearAllPoints()
        if cfg.growth == "left" or cfg.growth == "right" then
            bar:SetPoint("BOTTOM", frame, "TOP", 0, CAST_GAP)
        else
            bar:SetPoint("RIGHT", frame, "LEFT", -CAST_GAP, 0)
        end
        bar:SetWidth(cfg.width)
        self:ConfigureFrameCast(frame, db, db.showCastBars and cfg.showCast)
    end
    grid.active = true
    if info.unit == "flag" then self:ShowCarriers() end
    self:PlaceGroups(db)
    return true
end

function frames:StopBosses(grid)
    if grid.handler then UnregisterStateDriver(grid.handler, "bosscount") end
    for _, frame in ipairs(grid.bosses or {}) do
        self:ConfigureFrameCast(frame, self.db, false)
        if UnitFrame:IsActive(frame) then UnitFrame:Deactivate(frame) end
        if self.handle then self.handle:UnregisterClickFrame(frame) end
    end
end

-- Bosses that appear out of combat (before a pull) take their aligned slots.
local watcher = CreateFrame("Frame")
for _, event in ipairs({ "INSTANCE_ENCOUNTER_ENGAGE_UNIT", "PLAYER_REGEN_ENABLED", "UNIT_TARGETABLE_CHANGED" }) do
    pcall(watcher.RegisterEvent, watcher, event)
end
watcher:SetScript("OnEvent", function()
    if InCombatLockdown() or not frames.db then return end
    for _, info in ipairs(frames.groups) do
        local grid = frames.grids[info.unit]
        if info.kind == "boss" and grid and grid.active then frames:PlaceBosses(grid, info, frames.db) end
    end
end)
