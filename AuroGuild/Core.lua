-- AuroGuild: settings, repair, events, commands and module registration
-- (/auro guild, /aguild). Records live account-wide in store.global, one per
-- guild, so a profile reset never touches them.
local addonName, guild = ...
local engine = AuroEngine
local Data = guild.Data
local handle

local WARN_MAX = 10000
local defaults = { autoScan = true, bankButton = true, warnGold = 0 }

local function repair(saved)
    local fixed = {}
    local warn = saved.warnGold
    if type(warn) ~= "number" or warn ~= warn or warn < 0 or warn > WARN_MAX then
        saved.warnGold = defaults.warnGold
        fixed[#fixed + 1] = "warnGold"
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

-- Drops damaged guild records; keeps the rest.
local function repairStore(store)
    if type(store.guilds) ~= "table" then store.guilds = {} end
    for key, record in pairs(store.guilds) do
        if type(key) ~= "string" or type(record) ~= "table" or type(record.entries) ~= "table" then
            store.guilds[key] = nil
        else
            if type(record.logs) ~= "table" then record.logs = {} end
            if type(record.budget) ~= "number" or record.budget ~= record.budget or record.budget < 0 then
                record.budget = 0
            end
            if record.autoSync ~= nil and type(record.autoSync) ~= "boolean" then record.autoSync = false end
            Data.RepairContents(record)
        end
    end
end

function guild:ButtonShown() return self.button ~= nil and self.button:IsShown() == true end

local function onCommand(rest)
    local command, argument = rest:match("^(%S*)%s*(.-)%s*$")
    command = (command or ""):lower()
    if command == "enable" or command == "disable" then
        handle:SetEnabled(command == "enable")
        return
    end
    if not handle:IsEnabled() then return handle:Say("turn AuroGuild on first: /auro enable guild.") end
    if command == "" or command == "show" then
        guild:Toggle()
    elseif command == "scan" then
        guild:Scan()
    elseif command == "sync" then
        guild.sync:Hello(true)
    elseif command == "export" then
        guild:Export(argument ~= "" and argument:lower() or nil)
    elseif command == "contents" then
        local record = guild:Record()
        local seen = record and guild:ContentsSeen(record) or {}
        if #seen == 0 then return handle:Say("no bank tabs recorded yet: open the guild bank and click each tab.") end
        for _, tab in ipairs(seen) do
            handle:Say(tab.name .. ": " .. tab.used .. " slots used, seen " .. date("%Y-%m-%d %H:%M", tab.stamp) .. ".")
        end
    elseif command == "budget" then
        if guild:SetBudget(argument) then
            local record = guild:Record()
            handle:Say(record.budget > 0 and ("seven-day budget set to " .. Data.Money(record.budget) .. ".")
                or "budget off.")
        end
    else
        handle:Say("use /auro guild [show], scan, sync, contents, export, budget <gold>, enable or disable.")
    end
end

local function refreshButton() guild:EnsureButton() end

local settings = {
    { type = "header", label = "General" },
    { type = "toggle", key = "autoScan", label = "Scan when the bank opens", safe = true,
      description = "Reads the logs you can view in the background each time you open the guild bank." },
    { type = "toggle", key = "bankButton", label = "Show the ledger button on the bank", safe = true,
      apply = refreshButton,
      description = "A Guild ledger button under the guild bank opens the dashboard." },
    { type = "range", key = "warnGold", label = "Warn about withdrawals over", min = 0, max = WARN_MAX, step = 10,
      format = function(value) return value == 0 and "Off" or (value .. " g") end,
      description = "After a scan, gold taken out over this amount in the last seven days is said in chat, "
        .. "once each. 0 turns it off." },
    { type = "header", label = "Sharing" },
    { type = "note", label = "What is shared", text = "Sharing sends this guild's recorded log entries to guild "
        .. "members who use AuroGuild and share too. They can then see bank tabs you can see and they cannot. "
        .. "Shared records are what others saw, not an audit." },
    { type = "toggle", label = "Auto sync for this guild",
      description = "Share with other members whenever you log in or scan. Set for each guild.",
      get = function()
          local record = guild:Record()
          return record ~= nil and record.autoSync == true
      end,
      set = function(value)
          if guild.sync then guild.sync:SetAuto(value) end
      end,
      disabled = function() return guild:Record() == nil end,
      disabledReason = "Join a guild first." },
}

local function onBankShow(_, kind)
    local types = Enum and Enum.PlayerInteractionType
    if types and kind == types.GuildBanker then guild:BankOpened() end
end

local function onBankHide(_, kind)
    local types = Enum and Enum.PlayerInteractionType
    if types and kind == types.GuildBanker then
        guild:BankClosed()
        guild:EnsureButton()
    end
end

handle = engine:RegisterModule(addonName, {
    title = "Guild Bank",
    minApi = 1,
    version = 1,
    enabledByDefault = false,
    defaults = defaults,
    globalDefaults = {},
    category = "Tools",
    command = "guild",
    description = "A ledger of the guild bank's gold and items, with its contents, rankings, a budget, export and "
        .. "optional sharing.",
    settings = settings,
    about = "Reads the guild bank's logs when you open the bank and keeps them past Blizzard's short history. "
        .. "Shows who put in and took out gold and items, what each bank tab held when you last looked, a "
        .. "seven-day budget reminder and large-withdrawal warnings, exports any view as text, and can compare "
        .. "records with guild members who also use AuroGuild.",
    controls = {
        { label = function() return "Open window" end, action = function() if guild.active then guild:Show() end end,
          description = "Also /auro guild, or the Guild ledger button at the guild bank." },
    },
    selfTest = function(add)
        if guild.sync then add("pass", "Sharing is set up.") else add("fail", "Sharing was not set up.") end
        if type(rawget(_G, "QueryGuildBankLog")) == "function" then add("pass", "The bank-log API exists.")
        else add("warn", "This client has no QueryGuildBankLog; scans cannot run.") end
    end,
    setup = function(saved, store)
        repair(saved)
        repairStore(store.global)
        guild.db, guild.store, guild.handle = saved, store.global, handle
        guild.sync = guild:CreateSync()
        guild:InstallQueryHook()
    end,
    onEnable = function()
        guild.active = true
        guild.sync:Register()
        handle:RegisterEvent("GUILDBANKFRAME_OPENED", function() guild:BankOpened() end)
        handle:RegisterEvent("GUILDBANKFRAME_CLOSED", function() guild:BankClosed(); guild:EnsureButton() end)
        handle:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", onBankShow)
        handle:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", onBankHide)
        handle:RegisterEvent("GUILDBANKLOG_UPDATE", function() guild:OnLogUpdate() end)
        handle:RegisterEvent("GUILDBANK_UPDATE_MONEY", function() guild:OnBalance() end)
        handle:RegisterEvent("GUILDBANKBAGSLOTS_CHANGED", function()
            handle:Coalesce("contents", function() guild:ReadContents() end, 0.2)
        end)
        handle:RegisterEvent("PLAYER_GUILD_UPDATE", function() guild:OnGuildChanged() end)
        handle:RegisterEvent("GUILD_ROSTER_UPDATE", function()
            guild.sync:CheckGuild()
            guild.sync:NextPeer()
        end)
        handle:RegisterEvent("ADDON_LOADED", function(_, name)
            if name == "Blizzard_GuildBankUI" then guild:EnsureButton() end
        end)
        guild:EnsureButton()
        guild.sync:ScheduleHello()
    end,
    onDisable = function()
        guild.active = false
        guild:StopScan()
        guild.sync:Unregister()
        guild:HideWindow()
        if guild.button then guild.button:Hide() end
    end,
    onProfile = function(saved)
        repair(saved)
        guild.db = saved
        guild:EnsureButton()
    end,
    onCommand = onCommand,
})
guild.module = handle
guild.Repair = function(_, saved) return repair(saved) end
guild.RepairStore = function(_, store) return repairStore(store) end
