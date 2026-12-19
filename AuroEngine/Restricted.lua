-- Restricted ("secret") values: the client can hand addons values they may
-- pass along but not inspect. Modules use these helpers, never the client
-- library or issecretvalue directly, so the rule lives in one place.
local _, engine = ...
local client = LibStub("AuroClient-1.0", true)
local isSecret = client and client.Secret and client.Secret.IsSecret
    or function(value) return issecretvalue ~= nil and issecretvalue(value) or false end

function engine.IsSecret(value)
    return isSecret(value) == true
end

-- The frame under the cursor, or nil when none takes the mouse (the world).
local mouseFocus = client and client.UI and client.UI.GetMouseFocus
function engine.GetMouseFocus()
    if mouseFocus then return mouseFocus() end
    if type(GetMouseFoci) == "function" then
        local foci = GetMouseFoci()
        return type(foci) == "table" and foci[1] or nil
    end
    return type(GetMouseFocus) == "function" and GetMouseFocus() or nil
end

-- A plain number, or fallback when the value is restricted, not a number or NaN.
function engine.SafeNumber(value, fallback)
    if isSecret(value) or type(value) ~= "number" or value ~= value then return fallback end
    return value
end

-- A plain non-empty string, or fallback.
function engine.SafeString(value, fallback)
    if isSecret(value) or type(value) ~= "string" or value == "" then return fallback end
    return value
end

-- True when t is a table the addon may index: restricted tables (whole
-- tooltip data tables, aura data) error when read.
local canAccess = client and client.Secret and client.Secret.CanAccessTable
function engine.CanAccessTable(t)
    if type(t) ~= "table" or isSecret(t) then return false end
    if canAccess then return canAccess(t) == true end
    return true
end
