-- M16: AuroGuild. Reading the guild bank's logs (restricted, unreadable,
-- still-loading and unknown entries); removing overlap with the last read and
-- marking gaps; scanning when the bank opens, the time-out and a query from
-- someone else interrupting it; sums, buckets and the budget; sharing
-- (authorization, the announce, request and paged ledger, merging, the
-- snapshot round trip and pages); the window's views and filters; bank
-- contents, export and withdrawal warnings; the bank button; commands;
-- repair; and turning the module off.
-- Usage: lua dev/tests/guild.lua
local unpack = table.unpack or unpack
local client = dofile("dev/tests/support/client.lua")

local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.IsLoggedIn = function() return false end
local secret = setmetatable({}, { __tostring = function() return "secret" end })
local NOW = 1800000000
local state = { combat = false, errors = {}, output = {}, timers = {}, now = NOW, queries = {}, bank = false,
    tabs = 2, viewable = { true, false }, logs = {}, money = 5000000, sent = {}, tooltip = {} }
env.print = function(message) state.output[#state.output + 1] = tostring(message) end
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.GetTime = function() return state.now end
env.time = function() return math.floor(state.now) end
env.date = os.date
local function timer(fn, delay)
    local t = { fn = fn, at = state.now + delay }
    function t:Cancel() self.cancelled = true end
    state.timers[#state.timers + 1] = t
    return t
end
env.C_Timer = {
    After = function(delay, fn) timer(fn, delay) end,
    NewTimer = function(delay, fn) return timer(fn, delay) end,
    NewTicker = function(delay, fn) local t = timer(fn, delay); t.ticker = true; return t end,
}
-- Moves the clock on, running the timers that fall due.
local function wait(seconds)
    local target = state.now + seconds
    for _ = 1, 500 do
        local nextTimer
        for _, t in ipairs(state.timers) do
            if not t.cancelled and not t.ticker and t.at <= target and (not nextTimer or t.at < nextTimer.at) then
                nextTimer = t
            end
        end
        if not nextTimer then break end
        nextTimer.cancelled = true
        state.now = math.max(state.now, nextTimer.at)
        nextTimer.fn()
    end
    state.now = target
end

-- The player and the guild ---------------------------------------------------------------------

env.UnitName = function() return "Me" end
env.UnitFullName = function() return "Me", "TestRealm" end
env.GetRealmName = function() return "Test Realm" end
env.GetGuildInfo = function() if state.guild ~= false then return state.guild or "Aurochs Bank", "Member", 3 end end
state.roster = { "Me-TestRealm", "Alice-TestRealm", "Bob-TestRealm", "Dave-TestRealm" }
env.GetNumGuildMembers = function() return #state.roster end
env.GetGuildRosterInfo = function(i) return state.roster[i] end
env.MAX_GUILDBANK_TABS = 8
env.Enum = { PlayerInteractionType = { GuildBanker = 10, Banker = 8 } }
env.C_PlayerInteractionManager = { IsInteractingWithNpcOfType = function(kind) return kind == 10 and state.bank end }

-- The guild bank's logs: state.logs[tab] = list of transactions, newest last.
local function link(id) return "|cffffffff|Hitem:" .. id .. "::::::::60:::::|h[Item " .. id .. "]|h|r" end
local function money(kind, player, amount, days, hours)
    return { kind, player, amount, 0, 0, days or 0, hours or 0 }
end
local function item(kind, player, id, count, days, hours)
    return { kind, player, id and link(id), count, 1, nil, 0, 0, days or 0, hours or 0 }
end
env.QueryGuildBankLog = function(tab) state.queries[#state.queries + 1] = tab end
env.GetNumGuildBankTabs = function() return state.tabs end
env.GetGuildBankTabInfo = function(tab) return "Tab " .. tab, "", state.viewable[tab] end
env.GetGuildBankMoney = function() return state.money end
env.GetNumGuildBankTransactions = function(tab) return #(state.logs[tab] or {}) end
env.GetGuildBankTransaction = function(tab, i) return unpack(state.logs[tab][i], 1, 10) end
env.GetNumGuildBankMoneyTransactions = function() return #(state.logs[9] or {}) end
env.GetGuildBankMoneyTransaction = function(i) return unpack(state.logs[9][i], 1, 7) end
-- The tab the bank shows and its slots: state.slots[tab][slot] = { id, count }.
state.currentTab, state.slots = 1, {}
env.GetCurrentGuildBankTab = function() return state.currentTab end
env.GetGuildBankItemLink = function(tab, slot)
    local held = state.slots[tab] and state.slots[tab][slot]
    if held == secret then return secret end
    return held and ("|cffffffff|Hitem:" .. held[1] .. "::::::::60:::::|h[Item " .. held[1] .. "]|h|r") or nil
end
env.GetGuildBankItemInfo = function(tab, slot)
    local held = state.slots[tab] and state.slots[tab][slot]
    return "icon", held and held[2] or 0, false
end

-- hooksecurefunc over the environment's globals.
env.hooksecurefunc = function(name, hook)
    local real = env[name]
    env[name] = function(...)
        local results = { real(...) }
        hook(...)
        return unpack(results)
    end
end

local created = client.install(env)
local tip = env.GameTooltip
function tip:SetOwner(owner) self.owner = owner; state.tooltip = {} end
function tip:SetText(text) state.tooltip[#state.tooltip + 1] = tostring(text) end
function tip:AddLine(text) state.tooltip[#state.tooltip + 1] = tostring(text) end
function tip:AddDoubleLine(left, right) state.tooltip[#state.tooltip + 1] = tostring(left) .. " = " .. tostring(right) end
local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
env.LibStub = setmetatable({}, { __call = function(_, name, silent)
    if name ~= "AuroClient-1.0" then return realLibStub(name, silent) end
    return { Secret = { IsSecret = function(value) return value == secret end, CanAccessTable = function() return true end } }
end, __index = realLibStub })

-- AuroEngine and AuroGuild ---------------------------------------------------------------------

local function load(path, addon, namespace)
    local chunk
    if setfenv then
        chunk = assert(loadfile(path))
        setfenv(chunk, env)
    else
        chunk = assert(loadfile(path, "t", env))
    end
    chunk(addon, namespace)
end
local engine, guild = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
end
env.AuroEngine = env.AuroEngine or engine

-- The message router, recording: what AuroGuild registers and sends.
local handlers = {}
state.registerFails = false
function engine:RegisterMessageType(owner, kind, definition)
    if state.registerFails then return nil, { message = "The channel is closed." } end
    assert(owner == "AuroGuild" and not handlers[kind], "one registration per type: " .. kind)
    assert(definition.maxBytes <= 262144, "within the router's limit")
    handlers[kind] = definition
    return true
end
function engine:UnregisterMessageType(owner, kind)
    assert(owner == "AuroGuild")
    handlers[kind] = nil
    return true
end
function engine:SendMessage(owner, kind, payload, route, options)
    assert(owner == "AuroGuild" and handlers[kind], "sent on a registered type: " .. kind)
    state.sent[#state.sent + 1] = { kind = kind, payload = payload, route = route, options = options }
    if state.holdSends then return true end -- finished later by the test
    if options and options.canSend and not options.canSend() then return true end
    if options and options.onComplete then options.onComplete() end
    return true
end
local function deliver(kind, payload, channel, peer)
    local handler = handlers[kind]
    if not handler then return false end
    local context = { peer = peer, channel = channel, messageType = kind }
    if not handler.authorize(peer, context) then return false end
    handler.onMessage(payload, context)
    return true
end

for _, file in ipairs({ "Data", "Scan", "Sync", "Contents", "Window", "Core" }) do
    load("AuroGuild/" .. file .. ".lua", "AuroGuild", guild)
end
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
wait(0)
local function fire(event, ...)
    for _, frame in ipairs(created) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end
local function hasOutput(fragment)
    for _, line in ipairs(state.output) do
        if line:find(fragment, 1, true) then return true end
    end
    return false
end
local function command(text) env.SlashCmdList.AUROENGINE("guild " .. text) wait(0) end
local Data, Sync = guild.Data, guild.SyncClass
local KEY = "Test Realm:Aurochs Bank"

-- Off by default -------------------------------------------------------------------------------

assert(engine.modules.AuroGuild and engine.modules.AuroGuild.status == "ready", "AuroGuild registered")
assert(not engine:IsModuleEnabled("AuroGuild"), "off by default")
assert(guild.sync and guild.queryHooked, "sharing made and the query hook installed at setup")
assert(next(handlers) == nil, "no message types while off")
local selfTest = dofile("dev/tests/support/selftest.lua")
assert(selfTest(engine, "AuroGuild"):find("pass Sharing is set up.", 1, true), "the module check")
command("scan")
assert(hasOutput("turn AuroGuild on first"), "commands wait for it to be on")
state.bank = true
fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10)
wait(2)
assert(#state.queries == 0, "no scan while off")
state.bank = false
assert(env.SLASH_AUROUI_AGUILD1 == "/aguild", "the shortcut")

-- Scanning -------------------------------------------------------------------------------------

command("enable")
assert(guild.active and handlers.guildAnnounce and handlers.guildLedger, "on: message types registered")
state.logs[9] = {
    money("deposit", "Alice-TestRealm", 500000, 2, 3),
    money("withdraw", "Bob-TestRealm", 200000, 1, 0),
    money("repair", "Bob-TestRealm", 30000, 0, 5),
    money("buyTab", "Me-TestRealm", nil, 0, 4),
}
state.logs[1] = {
    item("deposit", "Alice-TestRealm", 2589, 20, 1, 2),
    item("withdraw", "Bob-TestRealm", 2589, 5, 0, 1),
    item("move", "Bob-TestRealm", 2589, 1, 0, 1),
}
state.bank = true
fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10)
assert(#state.queries == 0 and guild.status:find("background", 1, true), "waits a moment after the bank opens")
wait(1)
assert(#state.queries == 1 and state.queries[1] == 9, "the gold log first")
fire("GUILDBANKLOG_UPDATE")
wait(1)
assert(#state.queries == 2 and state.queries[2] == 1, "then each tab the player may view")
fire("GUILDBANKLOG_UPDATE")
wait(1)
assert(#state.queries == 2, "tab 2 is not viewable")
local record = guild:Record()
assert(record and guild.store.guilds[KEY] == record, "one record per guild, account-wide")
assert(record.lastCompleteScan == state.now - 1 or record.lastCompleteScan, "the scan completed")
assert(guild.status:find("Scan complete", 1, true), "status says so")
assert(#record.entries == 6 and record.balance == 5000000 and record.viewableTabs == 1, "everything recorded")
assert(Data.HasMoneyScan(record), "gold totals are known")
local summary = Data.Summary(record, 7, "gold", state.now)
assert(summary.deposits == 500000 and summary.withdrawals == 230000 and summary.repairs == 30000, "sums")
assert(summary.members["Bob-TestRealm"].goldOut == 230000 and summary.members["Alice-TestRealm"].goldIn == 500000,
    "per member")
local items = Data.Summary(record, 7, "items", state.now)
assert(items.items["2589"].deposits == 20 and items.items["2589"].withdrawals == 5, "items; moves are not counted")
local timeline = Data.Timeline(summary, 7, state.now)
assert(#timeline == 7 and timeline.step == 1 and timeline.maximum == 500000, "one bucket a day")
assert(Data.Timeline(Data.Summary(record, 30, "gold", state.now), 30, state.now).step == 3, "at most 14 buckets")

-- A second read: overlap removed, the new entry added.
state.logs[9][#state.logs[9] + 1] = money("deposit", "Dave-TestRealm", 10000, 0, 0)
state.queries = {}
command("scan")
fire("GUILDBANKLOG_UPDATE")
wait(1)
fire("GUILDBANKLOG_UPDATE")
wait(1)
assert(#record.entries == 7 and not record.gap, "only the new entry added")
-- A read sharing nothing with the last one: a gap.
state.logs[1] = { item("deposit", "Alice-TestRealm", 2592, 3, 0, 0) }
command("scan")
fire("GUILDBANKLOG_UPDATE")
wait(1)
fire("GUILDBANKLOG_UPDATE")
wait(1)
assert(#record.entries == 8 and record.gap, "a gap is marked")

-- Restricted and unknown entries stop the read and keep the records.
state.logs[1][2] = { "deposit", secret, link(2589), 1, 1, nil, 0, 0, 0, 0 }
command("scan")
fire("GUILDBANKLOG_UPDATE")
wait(1)
fire("GUILDBANKLOG_UPDATE")
assert(guild.scanError and guild.status:find("could not be read", 1, true) and #record.entries == 8,
    "a restricted entry stops the read")
state.logs[1][2] = item("deposit", "Bob-TestRealm", 2589, 1, 0, 0)
state.logs[9][#state.logs[9] + 1] = money("bribe", "Bob-TestRealm", 1, 0, 0)
command("scan")
fire("GUILDBANKLOG_UPDATE")
assert(guild.status:find("does not know", 1, true) and #record.entries == 8, "an unknown kind stops it")
table.remove(state.logs[9])
-- A name still loading: waits, then reads.
state.logs[1][2] = item("deposit", nil, 2589, 1, 0, 0)
command("scan")
fire("GUILDBANKLOG_UPDATE")
wait(1)
fire("GUILDBANKLOG_UPDATE")
assert(guild.status:find("Waiting for names", 1, true) and guild.pending, "waits for names")
state.logs[1][2] = item("deposit", "Bob-TestRealm", 2589, 1, 0, 0)
wait(0.3)
wait(1)
assert(not guild.pending and not guild.queue and #record.entries == 9, "then reads")
-- No answer: the time-out.
command("scan")
wait(7)
assert(not guild.queue and guild.status:find("did not answer", 1, true), "the time-out")
-- Someone else's query interrupts.
command("scan")
env.QueryGuildBankLog(1)
assert(not guild.queue and not guild.pending and guild.status:find("interrupted", 1, true), "another query stops it")
-- The bank closing stops everything.
command("scan")
state.bank = false
fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 10)
assert(not guild.queue and not guild.pending and guild.status:find("Bank closed", 1, true), "closing stops it")
state.output = {}
command("scan")
assert(hasOutput("Open your guild bank"), "scanning needs the bank")
-- Scanning on open can be turned off.
engine:SetOption("AuroGuild", "autoScan", false)
state.bank = true
state.queries = {}
fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10)
wait(2)
assert(#state.queries == 0 and guild.status:find("off", 1, true), "no scan when it is off")
engine:SetOption("AuroGuild", "autoScan", true)
fire("GUILDBANK_UPDATE_MONEY")
state.money = 6000000
fire("GUILDBANK_UPDATE_MONEY")
assert(record.balance == 6000000, "the balance follows the bank")

-- The budget -----------------------------------------------------------------------------------

assert(Data.ParseBudget("12.5") == 125000 and not Data.ParseBudget("-3") and not Data.ParseBudget("1.23456")
    and not Data.ParseBudget("abc"), "budget parsing")
command("budget 30")
assert(record.budget == 300000 and hasOutput("budget set to 30g"), "budget command")
local budget = Data.BudgetState(record, state.now)
assert(budget.spent == 230000 and budget.left == 70000 and budget.known, "budget state")
command("budget 0")
assert(record.budget == 0 and not Data.BudgetState(record, state.now), "0 turns it off")
command("budget lots")
assert(hasOutput("Enter a budget"), "bad budgets are refused")
command("budget 20")
assert(Data.BudgetState(record, state.now).left == -30000, "over budget")

-- The window -----------------------------------------------------------------------------------

command("")
assert(guild:WindowShown(), "/auro guild opens the dashboard")
local rows = guild:Rows("overview")
assert(#rows == 2 and rows[1].member == "Alice-TestRealm" and rows[2].member == "Dave-TestRealm",
    "top contributors by gold")
local cards = guild:Cards()
assert(cards[1].value == Data.Money(6000000) and cards[2].value == Data.Money(510000)
    and cards[5].value:find("over", 1, true), "cards")
rows = guild:Rows("members")
assert(#rows == 4, "every member, with activity or not")
rows = guild:Rows("ledger")
assert(#rows == 5 and rows[1].cells[3] == "Deposit", "the ledger, newest first")
guild.store.view.order = "oldest"
assert(guild:Rows("ledger")[1].cells[2] == "Alice-TestRealm", "oldest first")
guild.store.view.metric = "items"
assert(#guild:Rows("items") == 2, "items view")
guild.search = "bob"
assert(#guild:Rows("ledger") == 2, "search")
guild.search = nil
guild.member = "Bob-TestRealm"
guild.store.view.metric = "gold"
assert(#guild:Rows("ledger") == 2 and guild:Cards()[3].value == Data.Money(230000), "one member")
guild.member = nil
guild.store.view.period = 0
for _, tab in ipairs(guild.TABS) do
    guild.store.view.tab = tab.id
    guild:Refresh()
end
guild.store.view.tab, guild.store.view.period, guild.store.view.order = "overview", 7, "newest"
command("show")
assert(not guild:WindowShown(), "toggles")

-- Contents, export and warnings ---------------------------------------------------------------

state.bank = true
fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10)
wait(2)
state.slots[1] = { [1] = { 2589, 20 }, [2] = { 2589, 15 }, [7] = { 4306, 5 } }
fire("GUILDBANKBAGSLOTS_CHANGED")
wait(1)
assert(record.contents[1] and record.contents[1].used == 3 and record.contents[1].name == "Tab 1", "tab 1 recorded")
-- Tab 2 is not viewable: nothing recorded.
state.currentTab, state.slots[2] = 2, { [1] = { 2589, 1 } }
fire("GUILDBANKBAGSLOTS_CHANGED")
wait(1)
assert(not record.contents[2], "a tab you can't view is not recorded")
state.viewable[2] = true
fire("GUILDBANKBAGSLOTS_CHANGED")
wait(1)
rows = guild:Rows("contents")
assert(#rows == 2 and rows[1].cells[1] == "Item 2589" and rows[1].cells[2] == "36" and rows[1].cells[3] == "Tab 1, Tab 2"
    and rows[2].cells[2] == "5", "counts across tabs")
guild.search = "4306"
assert(#guild:Rows("contents") == 1, "search")
guild.search = nil
-- A restricted slot keeps the last record; a later read replaces it.
state.slots[2] = { [1] = secret }
fire("GUILDBANKBAGSLOTS_CHANGED")
wait(1)
assert(record.contents[2].used == 1, "kept")
state.slots[2] = {}
fire("GUILDBANKBAGSLOTS_CHANGED")
wait(1)
assert(record.contents[2].used == 0 and guild:Rows("contents")[1].cells[2] == "35", "re-read")
state.output = {}
command("contents")
assert(hasOutput("Tab 1: 3 slots used") and hasOutput("Tab 2: 0 slots used"), "the contents command")
-- A tab the guild lost goes.
state.tabs = 1
state.currentTab = 1
fire("GUILDBANKBAGSLOTS_CHANGED")
wait(1)
assert(not record.contents[2], "lost tabs go")
state.tabs, state.currentTab, state.viewable[2] = 2, 1, false
-- The bank closed: nothing is read.
state.bank = false
fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 10)
assert(not guild:ReadContents(), "only with the bank open")
guild.store.view.tab = "contents"
command("")
assert(guild:WindowShown())
-- An item's tooltip lists the tabs that hold it.
local contentsRow = guild.list.items[1]
assert(contentsRow and contentsRow.contents and contentsRow.tooltip, "a contents row with a tooltip")
local tipItemByID = tip.SetItemByID
tip.SetItemByID = function(self) state.tooltip = state.tooltip or {} end
state.tooltip = {}
contentsRow.tooltip(tip, contentsRow)
tip.SetItemByID = tipItemByID
assert(table.concat(state.tooltip, "|"):find("Tab 1 = ", 1, true), "where it is, tab by tab")
command("show")

-- Export: the view as comma-separated text.
guild.store.view.period, guild.store.view.metric = 0, "all"
local text, count = guild:ExportText("ledger")
assert(count == #guild:Rows("ledger") and select(2, text:gsub("\n", "")) == count, "a line per row and a header")
assert(text:find("^Date,Member,Action,Asset,In,Out,Source\n"), "the header")
assert(text:find("Item 2589", 1, true) and not text:find("|c", 1, true), "plain text")
local quoted = guild:ExportText("contents")
assert(quoted:find("Item,Count,Tabs", 1, true), "contents export")
command("export ledger")
assert(env.AuroEngineShare and env.AuroEngineShare:IsShown(), "the export window")
assert(env.AuroEngineShare.text:GetText() == text, "with the text")
env.AuroEngineShare:Hide()
guild.store.view.period, guild.store.view.metric = 7, "items"

-- Warnings: off by default, once each.
state.output = {}
assert(guild:CheckWithdrawals() == 0, "off by default")
assert(engine:SetOption("AuroGuild", "warnGold", 10))
assert(guild:CheckWithdrawals() == 1 and hasOutput("Bob-TestRealm took"), "a 20g withdrawal over 10g")
assert(guild:CheckWithdrawals() == 0, "said once")
-- After a scan, a new one is said (and then taken back out, for the tests below).
local keptEntries, keptLog = { unpack(record.entries) }, record.logs[9]
state.logs[9][#state.logs[9] + 1] = money("withdraw", "Dave-TestRealm", 150000, 0, 0)
state.bank = true
state.output = {}
command("scan")
fire("GUILDBANKLOG_UPDATE")
wait(1)
fire("GUILDBANKLOG_UPDATE")
wait(1)
assert(hasOutput("Dave-TestRealm took") and not hasOutput("Bob-TestRealm took"), "a new withdrawal after a scan")
assert(engine:SetOption("AuroGuild", "warnGold", 0))
table.remove(state.logs[9])
record.entries, record.logs[9] = keptEntries, keptLog
state.bank = false
fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 10)

-- The bank button ------------------------------------------------------------------------------

env.GuildBankFrame = client.widget("Frame", "GuildBankFrame", env.UIParent)
fire("ADDON_LOADED", "Blizzard_GuildBankUI")
assert(guild.button and guild:ButtonShown(), "a Guild ledger button under the bank")
assert(rawget(env.GuildBankFrame, "AuroGuild") == nil, "nothing written on Blizzard's frame")
env.GuildBankFrame:Hide()
state.bank = false
fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 10)
assert(not guild:ButtonShown(), "hidden with the bank")
env.GuildBankFrame:Show()
engine:SetOption("AuroGuild", "bankButton", false)
assert(not guild:ButtonShown(), "the setting hides it")
engine:SetOption("AuroGuild", "bankButton", true)

-- Sharing --------------------------------------------------------------------------------------

local sync = guild.sync
assert(not sync:Active() and not record.autoSync, "sharing is off by default")
assert(not deliver("guildAnnounce", "1\t5-1\t123", "GUILD", "Dave-TestRealm") or not sync.offers["Dave-TestRealm"],
    "announces are ignored while sharing is off")
local snapshot = sync:BuildSnapshot()
local parsed, problem, moneyKnown = sync:ParseSnapshot(snapshot)
assert(parsed and #parsed == 9 and moneyKnown, "snapshot round trip (moves left out): " .. tostring(problem))
assert(not sync:ParseSnapshot(snapshot:gsub("Aurochs", "Other", 1)), "another guild's snapshot is refused")
assert(not sync:ParseSnapshot(snapshot .. "\ndeposit\tX"), "malformed lines are refused")
local big = {}
for i = 1, 3000 do big[i] = string.rep("x", 199) end
local text = table.concat(big, "\n")
local pages = Sync.Pages(text)
assert(#pages == 3 and table.concat(pages, "\n") == text, "pages split at line ends and join back")
for _, page in ipairs(pages) do assert(#page <= 200000, "pages fit") end

state.sent = {}
command("sync")
assert(sync:Active() and #state.sent == 1 and state.sent[1].kind == "guildAnnounce"
    and state.sent[1].route.channel == "GUILD", "Sync now announces on the guild channel")
local helloID = sync.helloID
-- Authorization: members only, announces on GUILD, the rest by whisper.
assert(not deliver("guildRequest", helloID .. "\t9-1", "WHISPER", "Stranger-TestRealm"), "non-members are refused")
assert(not deliver("guildAnnounce", "1\t9-1\t1", "WHISPER", "Dave-TestRealm"), "announces only on GUILD")
assert(not deliver("guildRequest", helloID .. "\t9-1", "GUILD", "Dave-TestRealm"), "requests only by whisper")
-- Dave asks for ours: the ledger goes back in pages.
state.sent = {}
assert(deliver("guildRequest", helloID .. "\t9-1", "WHISPER", "Dave-TestRealm"), "a member's request")
assert(#state.sent == 1 and state.sent[1].kind == "guildLedger" and state.sent[1].route.target == "Dave-TestRealm"
    and state.sent[1].payload == "9-1\t1\t1\n" .. sync.pages[1], "the ledger, paged")
-- Dave offers his, which has one entry we never saw.
local daves = snapshot .. "\n" .. table.concat({ "deposit", "Erin-TestRealm", "7", "2589", "1", "0",
    tostring(NOW - 3600), tostring(NOW - 60), tostring(NOW - 7200), tostring(NOW - 3000), "Dave-TestRealm" }, "\t")
state.sent = {}
deliver("guildAnnounce", table.concat({ 1, "8-1", Sync.Checksum(daves) }, "\t"), "GUILD", "Dave-TestRealm")
assert(#state.sent == 1 and state.sent[1].kind == "guildRequest" and state.sent[1].payload:match("^8%-1\t"),
    "we ask Dave for his")
local requestID = sync.incoming.id
deliver("guildLedger", requestID .. "\t1\t1\n" .. daves, "WHISPER", "Dave-TestRealm")
assert(not sync.incoming and sync.status:find("1 added, 9 matched", 1, true), "merged: " .. tostring(sync.status))
assert(#record.entries == 10 and record.lastSync, "the shared entry added")
local shared = record.entries[#record.entries]
assert(shared.localSeen == false and shared.origin == "Dave-TestRealm", "marked as shared")
guild.store.view.metric = "items"
assert(#guild:Rows("ledger") == 5, "shared entries listed")
guild.store.view.source = "local"
assert(#guild:Rows("ledger") == 4, "local only leaves shared entries out")
guild.store.view.source, guild.store.view.metric = "all", "gold"
-- A ledger that does not match its checksum is dropped whole.
deliver("guildAnnounce", table.concat({ 1, "8-2", "12345" }, "\t"), "GUILD", "Dave-TestRealm")
deliver("guildLedger", sync.incoming.id .. "\t1\t1\n" .. daves, "WHISPER", "Dave-TestRealm")
assert(sync.status:find("did not arrive whole", 1, true) and #record.entries == 10, "a bad checksum adds nothing")
-- Someone leaving the guild is no longer heard.
table.remove(state.roster, 4)
assert(not deliver("guildRequest", helloID .. "\t9-2", "WHISPER", "Dave-TestRealm"), "former members are refused")
state.roster[4] = "Dave-TestRealm"
-- Dave leaves while our ledger is still on its way to him: the transfer
-- ends, and the next member is answered rather than told we are busy.
state.sent, state.holdSends = {}, true
assert(deliver("guildRequest", helloID .. "\t9-3", "WHISPER", "Dave-TestRealm") and sync.outgoing, "sending to Dave")
local held = state.sent[1].options
state.holdSends = false
table.remove(state.roster, 4)
held.onComplete()
state.roster[4] = "Dave-TestRealm"
assert(not sync.outgoing, "a send that finishes after Dave left ends the transfer")
state.sent = {}
assert(deliver("guildRequest", helloID .. "\t9-4", "WHISPER", "Alice-TestRealm"))
assert(#state.sent == 1 and state.sent[1].kind == "guildLedger", "Alice gets the ledger, not busy")
-- A transfer whose sends never report back still ends with the window.
state.sent, state.holdSends = {}, true
assert(deliver("guildRequest", helloID .. "\t9-5", "WHISPER", "Bob-TestRealm") and sync.outgoing, "sending to Bob")
state.holdSends = false
wait(3601)
assert(not sync.outgoing, "the transfer ends with the Sync now window")
-- Auto sync for this guild.
command("budget 20")
local autoSetting
for _, entry in ipairs(engine.modules.AuroGuild.options.settings) do
    if entry.label == "Auto sync for this guild" then autoSetting = entry end
end
autoSetting.set(true)
assert(record.autoSync and autoSetting.get(), "auto sync per guild")
autoSetting.set(false)
assert(not record.autoSync and not sync:Active() or sync.manualUntil, "and off")

-- Changing guild --------------------------------------------------------------------------------

state.guild = "Other Guild"
fire("PLAYER_GUILD_UPDATE")
local other = guild:Record()
assert(other ~= record and #other.entries == 0 and guild.store.guilds[KEY] == record, "each guild its own record")
state.guild = nil
fire("PLAYER_GUILD_UPDATE")

-- Repair and profiles ---------------------------------------------------------------------------

local saved = { autoScan = "yes", bankButton = true, warnGold = -5 }
local fixed = guild:Repair(saved)
assert(#fixed == 2 and saved.autoScan == true and saved.warnGold == 0, "repair")
local store = { guilds = { good = { entries = {}, budget = -4, contents = { [1] = { name = "A", stamp = 1,
    items = { [5] = { link = "x", count = 2 }, [6] = "bad" } }, [2] = "bad" } }, bad = "x", worse = { entries = 3 } } }
guild:RepairStore(store)
assert(store.guilds.good and store.guilds.good.budget == 0 and store.guilds.good.logs
    and not store.guilds.bad and not store.guilds.worse, "damaged guild records are dropped")
local contents = store.guilds.good.contents
assert(contents[1].items[5] and not contents[1].items[6] and not contents[2] and contents[1].used == 0,
    "damaged contents are cleaned")

-- Turning it off --------------------------------------------------------------------------------

command("")
state.bank = true
fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10)
command("disable")
assert(not guild.active and not guild:WindowShown() and not guild:ButtonShown(), "off closes everything")
assert(next(handlers) == nil, "message types unregistered")
state.queries = {}
fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10)
wait(2)
assert(#state.queries == 0, "no scans while off")
env.QueryGuildBankLog(1)
assert(guild.store.guilds[KEY] == record, "records are kept")
-- The router refusing: sharing reports it, scans still work.
state.registerFails = true
command("enable")
assert(guild.active and not sync.registered, "on without sharing")
state.output = {}
command("sync")
assert(hasOutput("The channel is closed"), "Sync now says why")
state.registerFails = false
command("disable")
command("enable")
assert(sync.registered, "sharing back")
assert(#state.errors == 0, "no errors: " .. tostring(state.errors[1]))

print("AuroGuild: logs, scans, overlap, sums, budget, contents, export, warnings, sharing, window, button, commands,"
    .. " repair and turning off passed")
