-- AuroGuild's bank scan (GLD-01): when the guild bank opens (after a short
-- wait) or by hand, each log the player may view is asked for in turn with
-- QueryGuildBankLog and read on GUILDBANKLOG_UPDATE. A query from anyone
-- else stops the scan rather than read their reply as ours.
local addonName, guild = ...
local engine = AuroEngine
local Data = guild.Data
local IsSecret = engine.IsSecret

local OPEN_DELAY, TIMEOUT, RETRY, STEP = 0.75, 6, 0.25, 0.5
local REQUIRED = { "QueryGuildBankLog", "GetNumGuildBankTabs", "GetGuildBankTabInfo", "GetNumGuildBankTransactions",
    "GetGuildBankTransaction", "GetNumGuildBankMoneyTransactions", "GetGuildBankMoneyTransaction", "GetGuildBankMoney" }

local function now() return time() end

-- Sets the status line. quiet: no chat line; failed: a scan failure (said
-- once per visit when neither the window nor the bank button shows).
function guild:SetStatus(message, quiet, failed)
    self.status = message
    if failed ~= nil then self.scanError = failed end
    if failed then self.handle:Log("warn", "bank.scan-failed", message) end
    self:Refresh()
    if quiet == nil then quiet = self.scanQuiet end
    local visible = self:WindowShown() or self:ButtonShown()
    if failed and quiet and not self.errorSaid and not visible then
        self.errorSaid = true
        self.handle:Say(message)
    end
    if not quiet and not self:WindowShown() then self.handle:Say(message) end
end

local function stop(message)
    local quiet = guild.scanQuiet
    guild.pending, guild.queue, guild.scanQuiet = nil, nil, nil
    guild:SetStatus(message, quiet, true)
end

function guild:InstallQueryHook()
    if self.queryHooked or type(rawget(_G, "QueryGuildBankLog")) ~= "function" then return end
    hooksecurefunc("QueryGuildBankLog", function()
        if guild.ownQuery or not guild.active then return end
        guild.openToken = nil
        if guild.pending or guild.queue then stop("Another bank-log request interrupted the scan. Refresh to try again.") end
    end)
    self.queryHooked = true
end

function guild:IsBankOpen()
    local kind = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.GuildBanker
    local manager = rawget(_G, "C_PlayerInteractionManager")
    if kind and manager and manager.IsInteractingWithNpcOfType then
        local ok, open = pcall(manager.IsInteractingWithNpcOfType, kind)
        if ok and not IsSecret(open) then return open == true end
    end
    return self.bankOpen == true
end

function guild:Record()
    return Data.Guild(self.store)
end

function guild:NextQuery()
    if not self:IsBankOpen() or not self.queue or self.pending then return end
    local tab = table.remove(self.queue, 1)
    if not tab then
        self.queue = nil
        local record = self:Record()
        if record then record.lastCompleteScan = now() end
        local quiet = self.scanQuiet
        self.scanQuiet = nil
        self.handle:Log("action", "bank.scan-complete", "Guild-bank logs scanned.")
        self:SetStatus("Scan complete. History is limited to the logs you can view.", quiet)
        if self.sync and self.sync:Active() then self.sync:Hello() end
        return
    end
    local record, key = self:Record()
    if not record then stop("No guild; the scan stopped.") return end
    local request = { tab = tab, key = key }
    self.pending = request
    self:SetStatus("Scanning log " .. (self.scanDone + 1) .. " of " .. self.scanTotal
        .. (tab == Data.MoneyTab() and " (gold)..." or " (items)..."))
    self.ownQuery = true
    QueryGuildBankLog(tab)
    self.ownQuery = nil
    self.handle:After(TIMEOUT, function()
        if guild.pending ~= request then return end
        stop(request.readError or "The bank log did not answer, or you may not view it. Open the bank and try again.")
    end)
end

function guild:Scan(quiet)
    if not self:IsBankOpen() then self:SetStatus("Open your guild bank to scan its logs.", quiet) return end
    if self.pending or self.queue then self:SetStatus("A scan is already running.") return end
    local record = self:Record()
    if not record then self:SetStatus("You are not in a guild.", quiet, true) return end
    for _, name in ipairs(REQUIRED) do
        if type(rawget(_G, name)) ~= "function" then
            self:SetStatus("This client has no " .. name .. ".", quiet, true)
            return
        end
    end
    self:InstallQueryHook()
    self.handle:Log("action", "bank.scan-start", "Scanning guild-bank logs; their contents are not logged.")
    self.openToken = nil
    self.scanQuiet = quiet == true
    self.queue = { Data.MoneyTab() }
    local tabs = engine.SafeNumber(GetNumGuildBankTabs(), 0)
    for tab = 1, tabs do
        local _, _, viewable = GetGuildBankTabInfo(tab)
        if not IsSecret(viewable) and viewable then self.queue[#self.queue + 1] = tab end
    end
    self.scanDone, self.scanTotal = 0, #self.queue
    record.viewableTabs, record.totalTabs = #self.queue - 1, tabs
    local balance = GetGuildBankMoney()
    if not IsSecret(balance) and type(balance) == "number" then record.balance, record.balanceStamp = balance, now() end
    self:SetStatus("Scanning the logs you can view...", nil, false)
    self:NextQuery()
end

local function readPending(request)
    if guild.pending ~= request or not guild:IsBankOpen() then return end
    local record, key = guild:Record()
    if not record or key ~= request.key then stop("The guild changed; the scan stopped.") return end
    local entries, problem, loading = Data.ReadLog(request.tab, now())
    if not entries and loading then
        request.readError = problem
        guild:SetStatus("Waiting for names and items in the bank log...")
        if not request.retrying then
            request.retrying = true
            guild.handle:After(RETRY, function()
                request.retrying = nil
                readPending(request)
            end)
        end
        return
    end
    guild.pending = nil
    if not entries then stop(problem) return end
    local imported, importProblem = Data.Import(record, request.tab, entries, now())
    if not imported then stop(importProblem) return end
    if request.tab == Data.MoneyTab() then guild:CheckWithdrawals() end
    guild.scanDone = guild.scanDone + 1
    guild:Refresh()
    local queue = guild.queue
    guild.handle:After(STEP, function()
        if guild.queue == queue then guild:NextQuery() end
    end)
end

function guild:OnLogUpdate()
    if self.pending then readPending(self.pending) end
end

function guild:BankOpened()
    local already = self.bankOpen
    self.bankOpen = true
    self:InstallQueryHook()
    self:EnsureButton()
    if already then return end
    self.errorSaid = nil
    if not self.db.autoScan then
        self:SetStatus("Bank open. Scanning when the bank opens is off; use Refresh.", true)
        return
    end
    self:SetStatus("Bank open. The logs you can view will scan in the background.", true)
    local _, key = self:Record()
    local token = {}
    self.openToken = token
    self.handle:After(OPEN_DELAY, function()
        local _, current = guild:Record()
        if guild.openToken ~= token or current ~= key or not guild.db.autoScan or not guild:IsBankOpen()
            or guild.pending or guild.queue then return end
        guild:Scan(true)
    end)
end

function guild:BankClosed()
    if not self.bankOpen and not self.pending and not self.queue then return end
    self.bankOpen, self.pending, self.queue, self.openToken, self.scanQuiet = nil, nil, nil, nil, nil
    self:SetStatus("Bank closed. Showing what was recorded.", true)
end

function guild:OnBalance()
    if not self:IsBankOpen() then return end
    local record = self:Record()
    local balance = GetGuildBankMoney and GetGuildBankMoney()
    if record and not IsSecret(balance) and type(balance) == "number" then
        record.balance, record.balanceStamp = balance, now()
        self:Refresh()
    end
end

function guild:OnGuildChanged()
    self.pending, self.queue, self.openToken, self.scanQuiet = nil, nil, nil, nil
    if self.sync then self.sync:ScheduleHello() end
    self:SetStatus("Guild updated. Showing this guild's records.", true)
end

-- Everything stops: turned off.
function guild:StopScan()
    self.pending, self.queue, self.openToken, self.scanQuiet, self.bankOpen = nil, nil, nil, nil, nil
end
