-- Native frames: a module may place a Blizzard frame (a bar, the minimap)
-- instead of rebuilding it. Blizzard keeps owning the frame; the engine only
-- anchors it, remembers where Blizzard put it, and puts it back on release.
--
-- Rules (see Docs/Reviews/M4-Engine-Blizzard.md):
--   * Nothing is written to the frame: no fields, and no Edit Mode metadata
--     (systemInfo, ignoreFramePositionManager). Writing those tainted Edit
--     Mode in EverSuit.
--   * ClearAllPoints, SetPoint and their Base variants are watched with
--     hooksecurefunc. Blizzard re-anchors Edit Mode frames through the Base
--     methods after a loading screen, so both are needed.
--   * A position Blizzard sets becomes the frame's native position. A placed
--     frame is put back where its module wants it on the next frame, and
--     after combat when the frame is protected.
local _, engine = ...
local Layout = engine.Layout

local native = setmetatable({}, { __mode = "k" }) -- frame -> state
local dirty = setmetatable({}, { __mode = "k" })
local queued = false
local editMode = false

local function frameKey(frame)
    return "AuroEngine:native:" .. (frame.GetName and frame:GetName() or tostring(frame))
end

local function readPoints(frame)
    local points = {}
    local ok, count = pcall(frame.GetNumPoints, frame)
    count = ok and engine.SafeNumber(count, 0) or 0
    for i = 1, count do
        local read, point, relative, relativePoint, x, y = pcall(frame.GetPoint, frame, i)
        x, y = engine.SafeNumber(x), engine.SafeNumber(y)
        if read and engine.SafeString(point) and x and y and not engine.IsSecret(relative) then
            points[#points + 1] = { point, relative, engine.SafeString(relativePoint, point), x, y }
        end
    end
    return points
end

local function setPoints(frame, state, points)
    state.applying = true
    local ok, err = pcall(function()
        frame:ClearAllPoints()
        for _, p in ipairs(points) do frame:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
    end)
    state.applying = nil
    if not ok then
        engine.Log:Write("warn", state.owner or "AuroEngine", "native",
            "Could not anchor " .. (frame:GetName() or "a Blizzard frame") .. ": "
            .. engine.SafeString(err, "restricted error"))
    end
    return ok
end

-- Points anchored to UIParent's top or bottom edge move by that edge's inset
-- (the strip a panel reserves). Returns the points and whether any moved.
local function shifted(points)
    local top, bottom = Layout:GetInset("TOP"), Layout:GetInset("BOTTOM")
    local result, moved = {}, false
    for i, p in ipairs(points) do
        local y = p[5]
        if p[2] == UIParent or p[2] == "UIParent" then
            if p[3]:find("TOP", 1, true) then y = y - top
            elseif p[3]:find("BOTTOM", 1, true) then y = y + bottom end
        end
        moved = moved or y ~= p[5]
        result[i] = { p[1], p[2], p[3], p[4], y }
    end
    return result, moved
end

local function placed(state)
    local p = state.position
    return shifted({ { p.point, UIParent, p.relPoint or p.point, p.x, p.y } })
end

-- Whether the engine positions the frame (outside Edit Mode).
local function managed(state)
    return (state.owner and state.position) or next(state.followers or {}) ~= nil
end

-- Puts the frame where its state says, now or after combat.
local function apply(frame)
    local state = native[frame]
    if not state then return end
    engine:WhenSafe(frameKey(frame), function()
        if state.owner and state.position and not editMode then
            if setPoints(frame, state, placed(state)) then state.atNative = false end
        elseif managed(state) and not editMode and #state.points > 0 then
            local points, moved = shifted(state.points)
            if setPoints(frame, state, points) then state.atNative = not moved end
        elseif state.restore and #state.points > 0 then
            if setPoints(frame, state, state.points) then state.atNative = true end
        end
        state.restore = nil
    end)
end

local function flush()
    queued = false
    for frame in pairs(dirty) do
        dirty[frame] = nil
        local state = native[frame]
        if state then
            local points = readPoints(frame)
            -- A clear with no new anchor yet keeps the last native position.
            if #points > 0 then state.points = points end
            if managed(state) and not editMode then apply(frame) end
        end
    end
end

local function changed(frame)
    local state = native[frame]
    if not state or state.applying then return end
    dirty[frame] = true
    if not queued then
        queued = true
        C_Timer.After(0, flush)
    end
end

local function watch(frame)
    if native[frame] then return native[frame] end
    local state = { points = readPoints(frame) }
    native[frame] = state
    for _, method in ipairs({ "ClearAllPoints", "SetPoint", "ClearAllPointsBase", "SetPointBase" }) do
        if type(frame[method]) == "function" then hooksecurefunc(frame, method, changed) end
    end
    return state
end

local function usable(frame)
    local kind = type(frame)
    if (kind ~= "table" and kind ~= "userdata") or type(frame.GetNumPoints) ~= "function" then
        return nil, "That is not a frame."
    end
    if frame.IsForbidden and frame:IsForbidden() then return nil, "This client forbids access to that frame." end
    return true
end

local function validPosition(position)
    return type(position) == "table" and engine.SafeString(position.point) and engine.SafeNumber(position.x)
        and engine.SafeNumber(position.y) and (position.relPoint == nil or engine.SafeString(position.relPoint))
end

-- The frame's current position as {point, relPoint, x, y} on UIParent, for a
-- module's default or first saved position.
function Layout:CaptureNativePosition(frame)
    local ok, failure = usable(frame)
    if not ok then return nil, failure end
    local state = native[frame]
    local points = state and #state.points > 0 and state.points or readPoints(frame)
    if #points == 1 and (points[1][2] == UIParent or points[1][2] == "UIParent") then
        local p = points[1]
        return { point = p[1], relPoint = p[3], x = p[4], y = p[5] }
    end
    -- GetLeft and GetTop are in the frame's own scale, as SetPoint offsets are.
    local left, top = engine.SafeNumber(frame:GetLeft()), engine.SafeNumber(frame:GetTop())
    if not left or not top then return nil, "The frame's screen position is not available yet." end
    return { point = "TOPLEFT", relPoint = "BOTTOMLEFT", x = left, y = top }
end

-- Anchors frame for owner at position ({point, relPoint, x, y} on UIParent,
-- offsets in the frame's own scale, as SetPoint takes them).
-- One owner per frame. Waits for combat to end when the frame is protected.
function Layout:PlaceNative(owner, frame, position)
    assert(type(owner) == "string" and owner ~= "", "AuroEngine: a native frame owner is required.")
    local ok, failure = usable(frame)
    if not ok then return nil, failure end
    if not validPosition(position) then return nil, "A position needs point, x and y." end
    local state = watch(frame)
    if state.owner and state.owner ~= owner then
        return nil, (frame:GetName() or "That frame") .. " is already placed by " .. state.owner .. "."
    end
    state.owner = owner
    state.position = { point = position.point, relPoint = position.relPoint, x = position.x, y = position.y }
    apply(frame)
    return true
end

-- Gives the frame back to Blizzard at its native position.
function Layout:ReleaseNative(owner, frame)
    local state = native[frame]
    if not state or state.owner ~= owner then return false end
    state.owner, state.position, state.restore = nil, nil, true
    apply(frame)
    return true
end

function Layout:ReleaseNativeOwner(owner)
    for frame, state in pairs(native) do
        if state.owner == owner then self:ReleaseNative(owner, frame) end
        if state.followers and state.followers[owner] then self:StopFollowingInsets(owner, frame) end
    end
end

function Layout:GetNativeOwner(frame)
    local state = native[frame]
    return state and state.owner
end

-- Edit Mode open: placed frames go back to Blizzard's position so Edit Mode
-- moves them from there. Closed: what Edit Mode left becomes the native
-- position, and placed frames return to their module's spot.
function Layout:SetNativeEditMode(active)
    active = not not active
    if editMode == active then return end
    editMode = active
    for frame, state in pairs(native) do
        if managed(state) then
            if active then
                state.restore = true
            else
                local points = readPoints(frame)
                -- Only a frame that really went back has Edit Mode's position.
                if #points > 0 and state.atNative then state.points = points end
            end
            apply(frame)
        end
    end
end

-- A Blizzard frame nobody places (the minimap, buffs) moves with the insets
-- while any module asks. The frame keeps Blizzard's position otherwise.
function Layout:FollowInsets(owner, frame)
    assert(type(owner) == "string" and owner ~= "", "AuroEngine: an owner is required.")
    local ok, failure = usable(frame)
    if not ok then return nil, failure end
    local state = watch(frame)
    state.followers = state.followers or {}
    state.followers[owner] = true
    apply(frame)
    return true
end

function Layout:StopFollowingInsets(owner, frame)
    local state = native[frame]
    if not state or not (state.followers and state.followers[owner]) then return false end
    state.followers[owner] = nil
    if not managed(state) then state.restore = true end
    apply(frame)
    return true
end

-- Re-anchor every frame the engine positions when an inset changes.
engine:On("InsetsChanged", function()
    for frame, state in pairs(native) do
        if managed(state) then apply(frame) end
    end
end)

local Handle = engine.ModuleHandle
function Handle:PlaceNative(frame, position) return Layout:PlaceNative(self.name, frame, position) end
function Handle:ReleaseNative(frame) return Layout:ReleaseNative(self.name, frame) end
function Handle:FollowInsets(frame) return Layout:FollowInsets(self.name, frame) end
function Handle:StopFollowingInsets(frame) return Layout:StopFollowingInsets(self.name, frame) end
