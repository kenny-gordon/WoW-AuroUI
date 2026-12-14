-- AuroChat's access to Blizzard's chat frames (Docs/Reviews/M11-AuroChat.md).
--
-- Rules: Blizzard's frames get their own API calls only, never fields;
-- everything changed is recorded in AuroChat's weak tables and given back
-- when AuroChat turns off. Hooks are installed once and do nothing while it
-- is off. Nothing hooks or replaces AddMessage or a click handler.
local _, chat = ...
local engine = AuroEngine
local SafeNumber, SafeString = engine.SafeNumber, engine.SafeString
local unpack = unpack or table.unpack

local function weak() return setmetatable({}, { __mode = "k" }) end

-- Calls object:method(...) when it exists; returns ok and the results.
function chat.Try(object, method, ...)
    if type(object) ~= "table" or type(object[method]) ~= "function" then return false end
    return pcall(object[method], object, ...)
end
local Try = chat.Try

-- A region from a global name or a field of a frame (read raw: Blizzard's
-- parentKey children are plain fields).
function chat.Region(owner, key)
    local region
    if owner == nil then
        region = rawget(_G, key)
    elseif type(owner) == "table" then
        region = rawget(owner, key)
    end
    if type(region) == "table" and type(region.GetParent) == "function" then return region end
end
local Region = chat.Region

function chat.Named(name)
    return type(name) == "string" and Region(nil, name) or nil
end

-- A field of a frame that may be missing (nil when the frame is).
function chat.Child(owner, key)
    if owner == nil then return nil end
    return Region(owner, key)
end

-- Hooks ------------------------------------------------------------------------------------------

local hooked = {}
local function once(key, frame)
    hooked[key] = hooked[key] or weak()
    if hooked[key][frame] then return false end
    hooked[key][frame] = true
    return true
end

-- Post-hooks a method once per frame and key; runs only while AuroChat is on.
function chat.Hook(frame, method, key, fn)
    if type(frame) ~= "table" or type(frame[method]) ~= "function" or not once(key, frame) then return end
    hooksecurefunc(frame, method, function(...) if chat.active then fn(...) end end)
end

function chat.HookScript(frame, script, key, fn)
    if type(frame) ~= "table" or type(frame.HookScript) ~= "function" or not once(key, frame) then return end
    frame:HookScript(script, function(...) if chat.active and not AuroEngine.closing then fn(...) end end)
end

-- Art: cleared files and zero alphas, recorded and given back ---------------------------------

-- Blizzard animates the chat art's alpha on hover but never changes its
-- files: clearing the file hides it for good.
local files = weak()
function chat.ClearArt(region, clear)
    if type(region) ~= "table" or type(region.SetTexture) ~= "function" then return end
    if clear then
        if files[region] == nil then
            local ok, file = Try(region, "GetTextureFileID")
            if not (ok and SafeNumber(file)) then ok, file = Try(region, "GetTexture") end
            -- Art whose file cannot be read stays: it could not be given back.
            if not (ok and file ~= nil and not engine.IsSecret(file)) then return end
            files[region] = file
        end
        Try(region, "SetTexture", nil)
    elseif files[region] ~= nil then
        local file = files[region]
        files[region] = nil
        Try(region, "SetTexture", file)
    end
end

-- Atlas art that Blizzard swaps on hover (the scroll bar) goes to alpha 0.
local alphas = weak()
function chat.HideArt(region, hide)
    if type(region) ~= "table" or type(region.SetAlpha) ~= "function" then return end
    if hide then
        if alphas[region] == nil then
            local ok, alpha = Try(region, "GetAlpha")
            alphas[region] = ok and SafeNumber(alpha) or 1
        end
        region:SetAlpha(0)
    elseif alphas[region] ~= nil then
        region:SetAlpha(alphas[region])
        alphas[region] = nil
    end
end

function chat.ArtCleared(region) return files[region] ~= nil end
function chat.ArtHidden(region) return alphas[region] ~= nil end

-- Anchors ---------------------------------------------------------------------------------------

local points = weak()
function chat.SavePoints(frame)
    if points[frame] then return end
    local list = {}
    local ok, count = Try(frame, "GetNumPoints")
    for i = 1, (ok and SafeNumber(count) or 0) do list[i] = { frame:GetPoint(i) } end
    points[frame] = list
end

function chat.RestorePoints(frame)
    local list = points[frame]
    if not list then return end
    points[frame] = nil
    frame:ClearAllPoints()
    for _, point in ipairs(list) do frame:SetPoint(unpack(point)) end
end

function chat.PointsSaved(frame) return points[frame] ~= nil end

-- Chat frames ----------------------------------------------------------------------------------

local function usable(frame)
    return type(frame) == "table" and type(frame.GetName) == "function"
        and not (frame.IsForbidden and frame:IsForbidden())
end

-- Every chat window: the numbered ones and Blizzard's temporary ones (whisper
-- tabs), in CHAT_FRAMES order.
function chat.ChatFrames()
    local list, seen = {}, {}
    local function add(frame)
        if usable(frame) and not seen[frame] then
            seen[frame] = true
            list[#list + 1] = frame
        end
    end
    local names = rawget(_G, "CHAT_FRAMES")
    if type(names) == "table" then
        for _, name in ipairs(names) do add(chat.Named(name)) end
    end
    for i = 1, SafeNumber(rawget(_G, "NUM_CHAT_WINDOWS"), 10) do add(chat.Named("ChatFrame" .. i)) end
    return list
end

function chat.FrameName(frame)
    local ok, name = Try(frame, "GetName")
    return ok and SafeString(name) or ""
end

function chat.Tab(frame) return chat.Named(chat.FrameName(frame) .. "Tab") end

function chat.EditBox(frame)
    return Region(frame, "editBox") or chat.Named(chat.FrameName(frame) .. "EditBox")
end

function chat.ButtonFrame(frame)
    return Region(frame, "buttonFrame") or chat.Named(chat.FrameName(frame) .. "ButtonFrame")
end

function chat.IsCombatLog(frame)
    return frame ~= nil and (frame == rawget(_G, "COMBATLOG") or frame == rawget(_G, "ChatFrame2"))
end

-- Blizzard marks a docked window with isDocked = 1 (nil when undocked).
function chat.IsDocked(frame) return rawget(frame, "isDocked") ~= nil and rawget(frame, "isDocked") ~= false end

-- The window a docked tab shows now; an undocked window is its own.
function chat.IsSelected(frame)
    if not chat.IsDocked(frame) then return true end
    local selected = rawget(_G, "FCFDock_GetSelectedWindow")
    local dock = rawget(_G, "GENERAL_CHAT_DOCK")
    if type(selected) == "function" and dock then
        local ok, window = pcall(selected, dock)
        if ok then return window == frame end
    end
    return frame == rawget(_G, "SELECTED_CHAT_FRAME")
end

-- Blizzard's saved message size for a window.
function chat.FontSize(frame)
    local ok, id = Try(frame, "GetID")
    id = ok and SafeNumber(id) or nil
    if id and id > 0 and type(GetChatWindowInfo) == "function" then
        local okInfo, _, size = pcall(GetChatWindowInfo, id)
        size = okInfo and SafeNumber(size) or nil
        if size and size > 0 then return size end
    end
    local okFont, _, size = Try(frame, "GetFont")
    return okFont and SafeNumber(size, 14) or 14
end

function chat.Report(phase, failure)
    if chat.handle then
        chat.handle:Log("warn", "chat." .. phase, SafeString(failure, "restricted error"))
    end
end
