-- Click-frame registry (ENG-125): unit frame modules register their secure
-- unit buttons; a click-casting module (AuroClick) binds whatever is
-- registered and follows ClickFrameRegistered(frame, owner) and
-- ClickFrameUnregistered(frame, owner). Frames are held weakly, so a frame a
-- module drops is not kept alive here, and a module turning off takes its
-- frames out.
local _, engine = ...
local ClickFrames = {}
engine.ClickFrames = ClickFrames

local registry = setmetatable({}, { __mode = "k" }) -- frame -> owner

function ClickFrames:Register(owner, frame)
    assert(type(owner) == "string" and owner ~= "", "AuroEngine: a click-frame owner is required.")
    local kind = type(frame)
    if (kind ~= "table" and kind ~= "userdata") or type(frame.GetAttribute) ~= "function"
        or type(frame.SetAttribute) ~= "function" then
        return nil, "Only secure unit buttons can be registered for click casting."
    end
    if frame.IsForbidden and frame:IsForbidden() then return nil, "That frame is forbidden on this client." end
    local current = registry[frame]
    if current == owner then return true end
    if current then return nil, "That frame is already registered by " .. current .. "." end
    registry[frame] = owner
    engine:Fire("ClickFrameRegistered", frame, owner)
    return true
end

function ClickFrames:Unregister(owner, frame)
    if registry[frame] ~= owner then return false end
    registry[frame] = nil
    engine:Fire("ClickFrameUnregistered", frame, owner)
    return true
end

function ClickFrames:IsRegistered(frame)
    return registry[frame] ~= nil
end

-- Calls fn(frame, owner) for each registered frame. A frame unregistered by an
-- earlier call is skipped.
function ClickFrames:Each(fn)
    local frames = {}
    for frame in pairs(registry) do frames[#frames + 1] = frame end
    for _, frame in ipairs(frames) do
        if registry[frame] then fn(frame, registry[frame]) end
    end
end

function ClickFrames:Count()
    local count = 0
    for _ in pairs(registry) do count = count + 1 end
    return count
end

function ClickFrames:ReleaseOwner(owner)
    local frames = {}
    for frame, current in pairs(registry) do
        if current == owner then frames[#frames + 1] = frame end
    end
    for _, frame in ipairs(frames) do self:Unregister(owner, frame) end
end

local Handle = engine.ModuleHandle
function Handle:RegisterClickFrame(frame) return ClickFrames:Register(self.name, frame) end
function Handle:UnregisterClickFrame(frame) return ClickFrames:Unregister(self.name, frame) end
