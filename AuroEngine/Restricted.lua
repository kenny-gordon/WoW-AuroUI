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
