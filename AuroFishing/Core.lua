-- AuroFishing: settings, repair, commands and module registration
-- (/auro fishing). Cast.lua casts, lures and loots; Gear.lua swaps gear and
-- turns the splash up; Log.lua keeps the catch log.
local addonName, fishing = ...
local engine = AuroEngine
local handle

local WINDOW = { 0.1, 0.8 }
local VOLUME = { 0.1, 1 }
local defaults = {
    button = "LeftButton", click = "double", window = 0.4,
    lures = true, lureChoice = "smart", autoLoot = true,
    loudSplash = false, splashVolume = 1, quietOthers = true, catchLog = true,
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
    for key, limits in pairs({ window = WINDOW, splashVolume = VOLUME }) do
        local value = saved[key]
        if type(value) ~= "number" or value ~= value or value < limits[1] or value > limits[2] then
            saved[key] = defaults[key]
            fixed[#fixed + 1] = key
        end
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

-- The character's gear and sound records (store.char), kept well-formed.
local function repairChar(char)
    for _, key in ipairs({ "gear", "swapped", "sound" }) do
        local value = char[key]
        if value ~= nil and type(value) ~= "table" then char[key] = nil end
        for slot, link in pairs(type(char[key]) == "table" and char[key] or {}) do
            if type(slot) ~= (key == "sound" and "string" or "number") or type(link) ~= "string" then
                char[key][slot] = nil
            end
        end
    end
    char.gear = char.gear or {}
end

local function lureLine()
    local total = 0
    for _, lure in ipairs(fishing:Lures()) do total = total + lure.count end
    return "Lures you can use in your bags: " .. total .. "."
end

local function gearCommand(rest)
    if rest == "save" then
        local count, why = fishing:SaveGear()
        return handle:Say(count and ("saved what you wear as your fishing gear (" .. count .. " items).") or why)
    elseif rest == "clear" then
        fishing.char.gear, fishing.char.swapped = {}, nil
        return handle:Say("fishing gear forgotten.")
    elseif rest ~= "" then
        return handle:Say("use /auro fishing gear (swap), gear save or gear clear.")
    end
    handle:Say(fishing:SwapGear())
end

local function logCommand(rest)
    if rest == "clear" then
        fishing:ClearLog()
        return handle:Say("catch log cleared.")
    elseif rest == "all" then
        local zones = fishing:LogZones()
        if #zones == 0 then return handle:Say("no catches logged yet.") end
        for _, entry in ipairs(zones) do handle:Say(entry.zone .. ": " .. entry.catches .. " catches.") end
        return
    elseif rest ~= "" then
        return handle:Say("use /auro fishing log, log all or log clear.")
    end
    for _, line in ipairs(fishing:LogLines(fishing.ZoneName())) do handle:Say(line) end
end

local function onCommand(rest)
    local command, more = rest:lower():match("^(%S*)%s*(.-)%s*$")
    if command == "gear" or command == "log" then
        if not handle:IsEnabled() then return handle:Say("turn AuroFishing on first: /auro enable fishing.") end
        return (command == "gear" and gearCommand or logCommand)(more)
    end
    command = rest:lower()
    if command == "enable" or command == "disable" then
        handle:SetEnabled(command == "enable")
    elseif command == "" or command == "status" then
        if not handle:IsEnabled() then return handle:Say("turn AuroFishing on first: /auro enable fishing.") end
        handle:Say(fishing:Status())
        handle:Say(lureLine())
        if (fishing.session or 0) > 0 then handle:Say("Catches this session: " .. fishing.session .. ".") end
    elseif command == "pause" or command == "resume" then
        fishing:SetPaused(command == "pause")
        handle:Say(command == "pause" and "paused; /auro fishing resume casts again." or "casting again.")
    else
        handle:Say("use /auro fishing [status], pause, resume, gear, log, enable or disable.")
    end
end

local function changed() fishing.ClearBinding() end
local function setting(entry)
    entry.apply, entry.safe = changed, true
    return entry
end
local function doubleOff() return fishing.db and fishing.db.click ~= "double" end
local function luresOff() return fishing.db and not fishing.db.lures end
local function splashOff() return fishing.db and not fishing.db.loudSplash end
local function soundChanged() if fishing.db and not fishing.db.loudSplash then fishing:RestoreSound() end end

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
    { type = "header", label = "Gear" },
    { type = "note", label = "Gear note", text = function()
        if not fishing.char or not fishing:HasGear() then
            return "Wear your pole and fishing clothes, then press Save my fishing gear. Swap gear puts them on "
                .. "and takes them off again (/auro fishing gear)."
        end
        return fishing:WearingGear() and "Your fishing gear is on. Swap gear puts your usual gear back."
            or "Fishing gear saved. Swap gear puts it on and remembers what it replaced."
    end },
    { type = "button", label = "Save my fishing gear", description = "Remembers what you wear now for this character.",
      action = function() handle:Say(select(2, fishing:SaveGear()) or "fishing gear saved.") end },
    { type = "button", label = "Swap gear", description = "Puts your fishing gear on, or your usual gear back. "
        .. "Not in combat.", action = function() handle:Say(fishing:SwapGear()) end },
    { type = "header", label = "Sound" },
    { type = "toggle", key = "loudSplash", label = "Louder splashes", apply = soundChanged,
      description = "While you fish, sound effects go up so the bobber's splash is easy to hear. Your own "
        .. "levels come back " .. fishing.SOUND_RESTORE .. " seconds after the last cast, or when combat starts." },
    { type = "range", key = "splashVolume", label = "Effects volume while fishing", min = VOLUME[1], max = VOLUME[2],
      step = 0.05, format = function(value) return math.floor(value * 100 + 0.5) .. "%" end,
      description = "How loud sound effects are while you fish.",
      disabled = splashOff, disabledReason = "Turn on Louder splashes first." },
    { type = "toggle", key = "quietOthers", label = "Mute music and ambience while fishing",
      description = "They come back with your own sound levels.",
      disabled = splashOff, disabledReason = "Turn on Louder splashes first." },
    { type = "header", label = "Catch log" },
    { type = "toggle", key = "catchLog", label = "Keep a catch log",
      description = "Counts what you catch in each zone, for all your characters. /auro fishing log shows "
        .. "this zone; log all lists every zone." },
    { type = "button", label = "Clear the catch log", confirm = true,
      description = "Forgets every catch, for all your characters.", action = function()
        fishing:ClearLog()
        handle:Say("catch log cleared.")
    end },
}

handle = engine:RegisterModule(addonName, {
    title = "Fishing",
    minApi = 1,
    version = 1,
    enabledByDefault = false,
    defaults = defaults,
    category = "Tools",
    command = "fishing",
    description = "Click the water to cast, with lures put on for you and the catch looted.",
    settings = settings,
    secure = true,
    about = "Casts Fishing when you click the water with a fishing pole equipped, puts a lure on first when the "
        .. "pole has none, and loots the catch. It can swap your fishing gear on and off, turn the splash up "
        .. "while you fish, and log what each zone gives. It never acts in combat.",
    selfTest = function(add)
        if fishing.owner and fishing.button then add("pass", "The cast button and binding owner exist.")
        else add("fail", "The cast button was not created.") end
    end,
    setup = function(saved, store)
        repair(saved)
        repairChar(store.char)
        fishing.RepairLog(store.global)
        fishing.db, fishing.handle, fishing.char, fishing.log = saved, handle, store.char, store.global
        fishing:Build()
        -- Levels left turned up by a /reload mid-cast come back now.
        fishing:RestoreSound()
    end,
    onEnable = function()
        for _, event in ipairs({ "GLOBAL_MOUSE_DOWN", "GLOBAL_MOUSE_UP" }) do
            handle:RegisterEvent(event, function(_, which) fishing:OnMouse(event, which) end)
        end
        for _, event in ipairs({ "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED" }) do
            handle:RegisterEvent(event, function() fishing:OnLoot(event) end)
        end
        for _, event in ipairs({ "PLAYER_REGEN_ENABLED", "PLAYER_STARTED_MOVING" }) do
            handle:RegisterEvent(event, fishing.ClearBinding)
        end
        handle:RegisterEvent("PLAYER_REGEN_DISABLED", function()
            fishing.ClearBinding()
            fishing:RestoreSound()
        end)
        handle:RegisterEvent("PLAYER_EQUIPMENT_CHANGED", function()
            fishing.ClearBinding()
            if not fishing:PoleEquipped() then fishing:RestoreSound() end
        end)
        handle:RegisterUnitEvent("UNIT_SPELLCAST_START", "player", fishing.ClearBinding)
        handle:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player", function(event, _, _, spellID)
            fishing.ClearBinding()
            fishing:OnChannel(event, spellID)
        end)
        handle:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player", function(event)
            fishing:OnChannel(event)
        end)
    end,
    onDisable = function()
        fishing:Stop()
        fishing.casting = false
        fishing:RestoreSound()
    end,
    onProfile = function(saved)
        repair(saved)
        fishing.db = saved
        if not saved.loudSplash then fishing:RestoreSound() end
        fishing.ClearBinding()
    end,
    onCommand = onCommand,
})
fishing.module = handle
fishing.Repair = function(_, saved) return repair(saved) end
