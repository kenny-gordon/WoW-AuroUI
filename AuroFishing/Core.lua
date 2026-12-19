-- AuroFishing: settings, repair, commands and module registration
-- (/auro fishing). Cast.lua casts, lures and loots.
-- Docs/Reviews/M17-AuroFishing.md.
local addonName, fishing = ...
local engine = AuroEngine
local handle

local WINDOW = { 0.1, 0.8 }
local defaults = {
    button = "LeftButton", click = "double", window = 0.4,
    lures = true, lureChoice = "smart", autoLoot = true,
}
local CHOICES = { button = fishing.BUTTONS, click = fishing.CLICKS, lureChoice = fishing.LURE_CHOICES }

local function repair(saved)
    local fixed = {}
    for key, choices in pairs(CHOICES) do
        local valid = false
        for _, choice in ipairs(choices) do valid = valid or choice.value == saved[key] end
        if not valid then
            saved[key] = defaults[key]
            fixed[#fixed + 1] = key
        end
    end
    local window = saved.window
    if type(window) ~= "number" or window ~= window or window < WINDOW[1] or window > WINDOW[2] then
        saved.window = defaults.window
        fixed[#fixed + 1] = "window"
    end
    for key, value in pairs(defaults) do
        if type(value) == "boolean" and type(saved[key]) ~= "boolean" then
            saved[key] = value
            fixed[#fixed + 1] = key
        end
    end
    if #fixed > 0 then
        engine.Log:Warn(addonName, "settings.repair", "Restored defaults for damaged settings: "
            .. table.concat(fixed, ", ") .. ".")
    end
    return fixed
end

local function lureLine()
    local total = 0
    for _, lure in ipairs(fishing:Lures()) do total = total + lure.count end
    return "Lures you can use in your bags: " .. total .. "."
end

local function onCommand(rest)
    local command = rest:lower()
    if command == "enable" or command == "disable" then
        handle:SetEnabled(command == "enable")
    elseif command == "" or command == "status" then
        if not handle:IsEnabled() then return handle:Say("turn AuroFishing on first: /auro enable fishing.") end
        handle:Say(fishing:Status())
        handle:Say(lureLine())
    elseif command == "pause" or command == "resume" then
        fishing:SetPaused(command == "pause")
        handle:Say(command == "pause" and "paused; /auro fishing resume casts again." or "casting again.")
    else
        handle:Say("use /auro fishing [status], pause, resume, enable or disable.")
    end
end

local function changed() fishing.ClearBinding() end
local function setting(entry)
    entry.apply, entry.safe = changed, true
    return entry
end
local function doubleOff() return fishing.db and fishing.db.click ~= "double" end
local function luresOff() return fishing.db and not fishing.db.lures end

local settings = {
    { type = "header", label = "General" },
    setting({ type = "select", key = "button", label = "Cast with", choices = fishing.BUTTONS,
      description = "The mouse button that casts when you click the water with a fishing pole equipped." }),
    setting({ type = "select", key = "click", label = "Click", choices = fishing.CLICKS,
      description = "A double click keeps ordinary clicks for moving the camera; a single click casts at once." }),
    setting({ type = "range", key = "window", label = "Double-click window", min = WINDOW[1], max = WINDOW[2],
      step = 0.05, format = function(value) return string.format("%.2f s", value) end,
      description = "How quickly the second click must follow the first.",
      disabled = doubleOff, disabledReason = "Choose Double click first." }),
    { type = "note", label = "Casting note", text = "Casting only happens out of combat, standing still, with the "
        .. "cursor over the world and not on a unit. /auro fishing tells you what stops it." },
    { type = "header", label = "Lures" },
    setting({ type = "toggle", key = "lures", label = "Use lures automatically",
      description = "When the pole has no lure, the next click puts one on before you cast." }),
    setting({ type = "select", key = "lureChoice", label = "Lure choice", choices = fishing.LURE_CHOICES,
      description = "Smart saves lures once your skill is at its maximum and uses the weakest one before that.",
      disabled = luresOff, disabledReason = "Turn on Use lures automatically first." }),
    { type = "header", label = "Loot" },
    setting({ type = "toggle", key = "autoLoot", label = "Loot automatically",
      description = "While a fishing pole is equipped, the catch goes straight into your bags." }),
}

handle = engine:RegisterModule(addonName, {
    title = "Fishing",
    minApi = 3,
    version = 1,
    enabledByDefault = false,
    defaults = defaults,
    category = "Tools",
    command = "fishing",
    description = "Click the water to cast, with lures put on for you and the catch looted.",
    settings = settings,
    secure = true,
    about = "Casts Fishing when you click the water with a fishing pole equipped, puts a lure on first when the "
        .. "pole has none, and loots the catch. It never acts in combat.",
    selfTest = function(add)
        if fishing.owner and fishing.button then add("pass", "The cast button and binding owner exist.")
        else add("fail", "The cast button was not created.") end
    end,
    setup = function(saved)
        repair(saved)
        fishing.db, fishing.handle = saved, handle
        fishing:Build()
    end,
    onEnable = function()
        for _, event in ipairs({ "GLOBAL_MOUSE_DOWN", "GLOBAL_MOUSE_UP" }) do
            handle:RegisterEvent(event, function(_, which) fishing:OnMouse(event, which) end)
        end
        for _, event in ipairs({ "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED" }) do
            handle:RegisterEvent(event, function() fishing:OnLoot(event) end)
        end
        for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_STARTED_MOVING",
            "PLAYER_EQUIPMENT_CHANGED" }) do
            handle:RegisterEvent(event, fishing.ClearBinding)
        end
        for _, event in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START" }) do
            handle:RegisterUnitEvent(event, "player", fishing.ClearBinding)
        end
    end,
    onDisable = function() fishing:Stop() end,
    onProfile = function(saved)
        repair(saved)
        fishing.db = saved
        fishing.ClearBinding()
    end,
    onCommand = onCommand,
})
fishing.module = handle
fishing.Repair = function(_, saved) return repair(saved) end
