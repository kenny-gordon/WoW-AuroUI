-- Blizzard's combat lockdown, for the widget mocks.
--
-- In combat the client refuses (ADDON_ACTION_BLOCKED) what insecure code does
-- to a protected frame: show, hide, move, resize, rescale, reparent or set an
-- attribute. A frame is protected when it comes from a Secure* template
-- (SecureActionButtonTemplate, SecureHandlerStateTemplate, the group headers,
-- ...) or a test marks it with lockdown:Protect, as Blizzard's action buttons
-- are. A protected frame makes its parents protected too, so a holder of
-- secure buttons is locked as well. The mock raises an error where the client
-- would block, so a missing combat check fails a test instead of only the
-- game. Addon code often runs inside pcall (setting changes, events), which
-- would swallow an error, so a strict lockdown (the default) prints the call
-- path and ends the suite at once; lockdown.strict = false raises an error
-- instead, for tests of the mock itself.
--
-- Creating bag item buttons (ContainerFrameItemButtonTemplate) in combat is
-- refused as well: Bagnon found they must be made before combat to work.
--
--   local lockdown = dofile("dev/tests/support/lockdown.lua").new(function() return combat end)
--   lockdown:Adopt(frame, parent)       -- record a new frame and its parent
--   lockdown:Guard(frame, "SetPoint")   -- errors if the client would block it
--   lockdown:AsBlizzard(fn, ...)        -- secure code (headers, state drivers)
local unpack = table.unpack or unpack
local function pack(...) return { n = select("#", ...), ... } end
local M = {}

M.GUARDED = { "Show", "Hide", "SetShown", "SetPoint", "ClearAllPoints", "SetAllPoints", "SetSize", "SetWidth",
    "SetHeight", "SetScale", "SetParent", "SetAttribute" }

local Lockdown = {}
Lockdown.__index = Lockdown

function M.new(inCombat)
    return setmetatable({
        inCombat = inCombat,
        depth = 0,
        explicit = setmetatable({}, { __mode = "k" }),
        kids = setmetatable({}, { __mode = "k" }),
        parents = setmetatable({}, { __mode = "k" }),
        blocked = {},
        strict = true,
    }, Lockdown)
end

function M.isSecureTemplate(template)
    return type(template) == "string" and template:find("Secure", 1, true) ~= nil
end

function Lockdown:Combat()
    return self.depth == 0 and self.inCombat() and true or false
end

function Lockdown:Protect(frame, template)
    if template == nil or M.isSecureTemplate(template) then self.explicit[frame] = true end
end

function Lockdown:Adopt(frame, parent)
    local old = self.parents[frame]
    if old and self.kids[old] then self.kids[old][frame] = nil end
    self.parents[frame] = parent
    if type(parent) == "table" then
        self.kids[parent] = self.kids[parent] or setmetatable({}, { __mode = "k" })
        self.kids[parent][frame] = true
    end
end

-- Protected itself, or the parent (at any depth) of a protected frame.
function Lockdown:IsProtected(frame, seen)
    if self.explicit[frame] then return true end
    seen = seen or {}
    if seen[frame] then return false end
    seen[frame] = true
    for kid in pairs(self.kids[frame] or {}) do
        if self:IsProtected(kid, seen) then return true end
    end
    return false
end

function Lockdown:Guard(frame, method)
    if not self:Combat() or not self:IsProtected(frame) then return end
    local name = (type(frame.GetName) == "function" and frame:GetName()) or frame.name or "a protected frame"
    self.blocked[#self.blocked + 1] = tostring(name) .. ":" .. method
    self:Fail("ADDON_ACTION_BLOCKED: " .. tostring(name) .. ":" .. method .. "() on a protected frame in combat")
end

function Lockdown:GuardCreate(template)
    if not self:Combat() then return end
    if template == "ContainerFrameItemButtonTemplate" then
        self:Fail("ADDON_ACTION_BLOCKED: bag item buttons cannot be created in combat")
    end
end

function Lockdown:Fail(message)
    if not self.strict then error(message, 4) end
    io.stderr:write(debug.traceback(message, 3), "\n")
    os.exit(1)
end

function Lockdown:AsBlizzard(fn, ...)
    self.depth = self.depth + 1
    local results = pack(pcall(fn, ...))
    self.depth = self.depth - 1
    if not results[1] then error(results[2], 0) end
    return unpack(results, 2, results.n)
end

-- Wraps the guarded methods of a method table (or one frame).
function Lockdown:Wrap(methods)
    for _, method in ipairs(M.GUARDED) do
        local original = rawget(methods, method)
        if type(original) == "function" then
            local lock = self
            methods[method] = function(frame, ...)
                lock:Guard(frame, method)
                if method == "SetParent" then lock:Adopt(frame, (...)) end
                return original(frame, ...)
            end
        end
    end
end

return M
