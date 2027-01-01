-- AuroNavigation's arrow (Decision 4): a flat round dial with a thin ring,
-- the pointer turned toward the waypoint (or the route's next step), the
-- distance, the title, the travel hint and the time to arrive. On arrival the
-- pointer becomes a pin. Other addons may take the arrow over, as with
-- TomTom's crazy arrow.
local addonName, nav = ...
local engine = AuroEngine
local UI, Skin = engine.UI, engine.Skin
local Geo, Route = nav.Geo, nav.Route

local MEDIA = "Interface\\AddOns\\" .. addonName .. "\\Media\\"
local DIAL, WIDTH = 56, 190
local arrow

local function textHeight(fontString)
    return fontString:IsShown() and math.max(12, engine.SafeNumber(fontString:GetStringHeight(), 12)) or 0
end

-- Turns and tints the pointer for a state:
--   { mode = "point" | "arrived" | "far" | "step" | "none", turn, distance, title, hint, time }
local function show(state)
    local db = nav.db
    arrow.state = state
    if state.mode == "none" then arrow:Hide() return end
    arrow:Show()
    local pointer, pin = arrow.pointer, arrow.pin
    pointer:SetShown(state.mode == "point")
    pin:SetShown(state.mode == "arrived")
    arrow.dot:SetShown(state.mode == "far" or state.mode == "step")
    if state.mode == "point" then
        pointer:SetRotation(state.turn or 0)
        local behind = state.turn and math.abs(((state.turn + math.pi) % (2 * math.pi)) - math.pi) > math.pi / 2
        Skin:Vertex(pointer, state.color or (behind and "warning" or "accent"))
    end
    arrow.ring:SetShown(db.ring)
    arrow.distance:SetShown(db.showDistance and state.distance ~= nil)
    arrow.distance:SetText(state.distance or "")
    arrow.title:SetShown(db.showTitle and state.title ~= nil)
    arrow.title:SetText(state.title or "")
    arrow.hint:SetShown(db.showHint and state.hint ~= nil)
    arrow.hint:SetText(state.hint or "")
    arrow.time:SetShown(db.showTime and state.time ~= nil)
    arrow.time:SetText(state.time or "")
    arrow:SetHeight(DIAL + 6 + textHeight(arrow.distance) + textHeight(arrow.title) + textHeight(arrow.hint)
        + textHeight(arrow.time))
end
nav.ShowArrowState = function(_, state) if arrow then show(state) end end

-- Time to arrive from how fast the distance has been falling.
local function timeLeft(distance, now)
    local sample = nav.lastSample
    if sample and sample.uid == nav.arrow and now > sample.time then
        local speed = (sample.distance - distance) / (now - sample.time)
        nav.speed = nav.speed and (nav.speed * 0.8 + speed * 0.2) or speed
    end
    if not sample or now - sample.time >= 0.5 or sample.uid ~= nav.arrow then
        nav.lastSample = { uid = nav.arrow, distance = distance, time = now }
    end
    if nav.speed and nav.speed > 0.5 then return Geo.FormatTime(distance / nav.speed) end
end

-- What the arrow shows now.
function nav:ArrowState(now)
    local uid = self.arrow
    if not uid or not self:IsValid(uid) then return { mode = "none" } end
    local db = self.db
    local title = uid.arrowTitle or uid.title or "Waypoint"
    local distance, direction = self:Distance(uid)
    local text = distance and Geo.FormatDistance(distance, db.metric)
    if distance and distance <= (uid.arrivaldistance or db.arrivalDistance) then
        return { mode = "arrived", distance = text, title = title, hint = "You have arrived" }
    end
    local step = Route.Current(self.route)
    local hint
    if step and self.route and not self.route.failed then
        local final = step == self.route.steps[#self.route.steps]
        hint = not final and step.text or nil
        if not final then
            local stepDistance, stepDirection
            if step.mapID then stepDistance, stepDirection = Geo.ToMapPosition(step.mapID, step.x, step.y) end
            if stepDirection and (stepDistance or 0) > Route.REACH then
                direction = stepDirection
            elseif hint then
                return { mode = "step", distance = text, title = title, hint = hint }
            end
        end
    end
    if not distance then
        local where = Geo.PlayerWorld() and "On another continent; no straight line to point"
            or "Your position is not known here"
        return { mode = hint and "step" or "far", title = title, hint = hint or where }
    end
    local turn = Geo.Turn(direction, Geo.Facing())
    if not turn then return { mode = "far", distance = text, title = title, hint = hint } end
    return { mode = "point", turn = turn, distance = text, title = title, hint = hint,
        time = timeLeft(distance, now) }
end

-- The "Send to" entries for uid: one per channel you can send to now.
local function sendEntries(root, uid)
    if not uid then return end
    for _, entry in ipairs(nav:ShareChannels()) do
        root:CreateButton("Send to " .. entry[2]:lower(), function() nav:SendWaypoint(uid, entry[1]) end)
    end
end

local function menu(owner)
    local util = rawget(_G, "MenuUtil")
    if type(util) ~= "table" or type(util.CreateContextMenu) ~= "function" then
        if nav.arrow then nav:Remove(nav.arrow) end
        return
    end
    util.CreateContextMenu(owner, function(_, root)
        root:CreateTitle("Navigation")
        root:CreateButton("Remove this waypoint", function() if nav.arrow then nav:Remove(nav.arrow) end end)
        root:CreateButton("Point to the closest", function() nav:SetArrow(nav:Closest()) end)
        root:CreateButton("Remove all waypoints", function() nav:ClearAll() end)
        sendEntries(root, nav.arrow)
        root:CreateButton("Settings", function()
            engine:SelectOptionsPage(addonName)
            engine:ToggleOptions(true)
        end)
    end)
end

-- A pin's right-click: remove it, or send it. Without menus, it removes.
function nav:PinMenu(owner, uid)
    local util = rawget(_G, "MenuUtil")
    if type(util) ~= "table" or type(util.CreateContextMenu) ~= "function" or #self:ShareChannels() == 0 then
        self:Remove(uid)
        return
    end
    util.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(uid.title or "Waypoint")
        root:CreateButton("Remove", function() nav:Remove(uid) end)
        root:CreateButton("Point the arrow here", function() nav:SetArrow(uid) end)
        sendEntries(root, uid)
    end)
end

function nav:BuildArrow()
    if arrow then return arrow end
    arrow = CreateFrame("Button", "AuroNavigationArrow", UIParent)
    self.arrowFrame = arrow
    engine.Appearance:SetOwner(arrow, addonName)
    arrow:SetSize(WIDTH, DIAL)
    arrow:SetFrameStrata("MEDIUM")
    arrow:SetClampedToScreen(true)
    arrow:RegisterForClicks("RightButtonUp")
    arrow:SetScript("OnClick", function(self) menu(self) end)
    arrow:Hide()
    local face = arrow:CreateTexture(nil, "BACKGROUND")
    face:SetTexture(MEDIA .. "Disc")
    face:SetSize(DIAL, DIAL)
    face:SetPoint("TOP")
    Skin:Vertex(face, "window")
    arrow.face = face
    local ring = arrow:CreateTexture(nil, "BORDER")
    ring:SetTexture(MEDIA .. "Ring")
    ring:SetAllPoints(face)
    Skin:Vertex(ring, "line")
    arrow.ring = ring
    local pointer = arrow:CreateTexture(nil, "ARTWORK")
    pointer:SetTexture(MEDIA .. "Arrow")
    pointer:SetSize(DIAL * 0.62, DIAL * 0.62)
    pointer:SetPoint("CENTER", face)
    Skin:Vertex(pointer, "accent")
    arrow.pointer = pointer
    local pin = arrow:CreateTexture(nil, "ARTWORK")
    pin:SetTexture(MEDIA .. "Pin")
    pin:SetSize(DIAL * 0.55, DIAL * 0.55)
    pin:SetPoint("CENTER", face)
    Skin:Vertex(pin, "accent")
    arrow.pin = pin
    local dot = arrow:CreateTexture(nil, "ARTWORK")
    dot:SetTexture(MEDIA .. "Dot")
    dot:SetSize(DIAL * 0.22, DIAL * 0.22)
    dot:SetPoint("CENTER", face)
    Skin:Vertex(dot, "muted")
    arrow.dot = dot
    local function line(font, role, anchor)
        local text = UI.Text(arrow, "", font, role)
        text:SetPoint("TOP", anchor, "BOTTOM", 0, anchor == face and -4 or -1)
        text:SetWidth(WIDTH)
        text:SetJustifyH("CENTER")
        text:SetWordWrap(true)
        return text
    end
    arrow.distance = line("body", "text", face)
    arrow.title = line("small", "text", arrow.distance)
    arrow.hint = line("small", "accent", arrow.title)
    arrow.time = line("small", "muted", arrow.hint)
    -- TomTom's name for its arrow, for addons that look for it.
    if rawget(_G, "TomTomCrazyArrow") == nil then _G.TomTomCrazyArrow = arrow end
    return arrow
end

function nav:PlaceArrow()
    if not arrow then return end
    arrow:SetScale(self.db.arrowScale)
    engine.Layout:Place(arrow, self.db.arrowPosition)
end

-- In a battleground the client gives no position to point from, and the
-- arrow's place at the top is where the score sits. So it hides there, and
-- keeps its waypoint for when you leave.
function nav:InBattleground()
    if type(IsInInstance) ~= "function" then return false end
    local ok, _, kind = pcall(IsInInstance)
    return ok and not engine.IsSecret(kind) and kind == "pvp"
end

-- Each frame while there is a waypoint: the arrow, unless taken over.
function nav:UpdateArrow(elapsed, now)
    if not arrow then return end
    if self:InBattleground() then arrow:Hide() return end
    if self.hijack then
        arrow:Show()
        local ok, failure = pcall(self.hijack, arrow, elapsed)
        if not ok then
            self.handle:Log("warn", "arrow.hijack", tostring(failure))
            self.hijack = nil
        end
        return
    end
    if not self.db.showArrow then arrow:Hide() return end
    show(self:ArrowState(now))
end

function nav:RefreshArrow()
    if not arrow or self.hijack then return end
    if not self.active or not self.db.showArrow or self:InBattleground() then arrow:Hide() return end
    show(self:ArrowState(GetTime()))
end

-- TomTom's arrow controls, for addons that take it over.
function nav:SetArrowDirection(turn)
    if not arrow then return end
    arrow.pointer:Show()
    arrow.pin:Hide()
    arrow.pointer:SetRotation(engine.SafeNumber(turn, 0))
end

function nav:SetArrowColor(r, g, b, a)
    if not arrow then return end
    Skin:Unbind(arrow.pointer)
    arrow.pointer:SetVertexColor(r or 1, g or 1, b or 1, a or 1)
end

function nav:SetArrowText(title, status, time)
    if not arrow then return end
    arrow.title:SetShown(title ~= nil)
    arrow.title:SetText(title or "")
    arrow.distance:SetShown(status ~= nil)
    arrow.distance:SetText(status or "")
    arrow.time:SetShown(time ~= nil)
    arrow.time:SetText(time or "")
    arrow.hint:Hide()
end

function nav:Hijack(onUpdate)
    if type(onUpdate) ~= "function" then return false end
    self.hijack = onUpdate
    return true
end

function nav:ReleaseHijack()
    self.hijack = nil
    if arrow then Skin:Vertex(arrow.pointer, "accent") end
    self:RefreshArrow()
end
