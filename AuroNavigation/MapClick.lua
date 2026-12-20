-- Ctrl+right-click on the world map drops a waypoint at the cursor, as
-- TomTom's does. On OpenMap's stitched map OpenMap's own pins do this, so the
-- click is left to it.
local _, nav = ...
local SafeNumber = AuroEngine.SafeNumber

-- The click: mapID and the cursor's 0-1 position on it. Returns true when it
-- added a waypoint (the map then does not zoom out).
function nav:MapClick(button, x, y, mapID)
    if not self.active or not self.db.worldClick or button ~= "RightButton" then return false end
    if not (IsControlKeyDown and IsControlKeyDown()) then return false end
    if nav.StitchedMap and nav.StitchedMap() then return false end
    x, y, mapID = SafeNumber(x), SafeNumber(y), SafeNumber(mapID)
    if not mapID or not x or not y or x < 0 or x > 1 or y < 0 or y > 1 then return false end
    return self:Add(mapID, x, y, { from = "the world map" }) ~= nil
end

local function shownMapID(map)
    local ok, mapID = pcall(map.GetMapID, map)
    return ok and mapID or nil
end

-- Hooks the world map once it exists: through its click handlers where the
-- client has them, else after its scroll container's mouse up.
function nav:HookWorldMap()
    if self.mapHooked then return true end
    local map = rawget(_G, "WorldMapFrame")
    if type(map) ~= "table" then return false end
    if type(map.AddCanvasClickHandler) == "function" then
        map:AddCanvasClickHandler(function(canvas, button, x, y)
            return nav:MapClick(button, x, y, shownMapID(canvas))
        end)
    else
        local container = map.ScrollContainer
        if type(container) ~= "table" or type(container.HookScript) ~= "function"
            or type(container.GetNormalizedCursorPosition) ~= "function" then
            return false
        end
        container:HookScript("OnMouseUp", function(self, button)
            local ok, x, y = pcall(self.GetNormalizedCursorPosition, self)
            if ok then nav:MapClick(button, x, y, shownMapID(map)) end
        end)
    end
    self.mapHooked = true
    return true
end
