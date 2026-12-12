-- Hand-off to Blizzard's Edit Mode (ENG-68). While it is open AuroUI's movers
-- are locked, placed Blizzard frames are back at Blizzard's position and
-- hidden unit frames are shown, so Edit Mode can move them. When it closes
-- (one frame later, after Blizzard's own save and revert handlers), Edit
-- Mode's positions become the native ones and AuroUI places its frames again.
-- Modules listen to the EditModeChanged(active) engine event.
local _, engine = ...
local EditMode = {}
engine.EditMode = EditMode

local active, wanted, exitQueued = false, false, false
local eventSeen = false
local registry, manager

function EditMode:IsActive()
    return active
end

local function applyState(value)
    active = value
    if value and engine.Layout:IsUnlocked() then engine.Layout:SetUnlocked(false) end
    engine.Layout:SetNativeEditMode(value)
    engine.Cleaner:SetEditMode(value)
    engine.Log:Action("AuroEngine", "editmode", value and "Edit Mode opened." or "Edit Mode closed.")
    engine:Fire("EditModeChanged", value)
end

function EditMode:Set(value)
    value = not not value
    wanted = value
    if value then
        if not active then applyState(true) end
    elseif active and not exitQueued then
        exitQueued = true
        C_Timer.After(0, function()
            exitQueued = false
            if not wanted and active then applyState(false) end
        end)
    end
end

-- EventRegistry callbacks when the client has them; the manager's show and
-- hide otherwise (or as well, when the callbacks never fire).
function EditMode:Hook()
    local events = _G.EventRegistry
    if events and events ~= registry and type(events.RegisterCallback) == "function" then
        registry = events
        local owner = {}
        pcall(events.RegisterCallback, events, "EditMode.Enter", function()
            eventSeen = true
            EditMode:Set(true)
        end, owner)
        pcall(events.RegisterCallback, events, "EditMode.Exit", function()
            eventSeen = true
            EditMode:Set(false)
        end, owner)
    end
    local frame = _G.EditModeManagerFrame
    if not frame or frame == manager or type(frame.HookScript) ~= "function" then return end
    if frame.IsForbidden and frame:IsForbidden() then return end
    manager = frame
    local function sync()
        local value
        if type(frame.IsEditModeActive) == "function" then
            local ok, result = pcall(frame.IsEditModeActive, frame)
            if ok and not engine.IsSecret(result) then value = result end
        end
        if value == nil then
            if eventSeen then return end
            value = frame:IsShown()
        end
        EditMode:Set(value)
    end
    frame:HookScript("OnShow", sync)
    frame:HookScript("OnHide", sync)
    if frame:IsShown() then sync() end
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("ADDON_LOADED")
watcher:RegisterEvent("PLAYER_LOGIN")
watcher:SetScript("OnEvent", function() EditMode:Hook() end)
