-- AuroGuild's sharing (GLD-04): opt-in per guild. An announce on the guild
-- channel carries a nonce and the ledger's checksum; a member who wants it
-- asks by whisper and gets the ledger back in pages. Only current guild
-- members are heard, and only while sharing is on. Everything goes through
-- the engine's message router (ENG-106) on the shared AUROUI endpoint.
local addonName, guild = ...
local engine = AuroEngine
local Data = guild.Data
local IsSecret = engine.IsSecret

local Sync = {}
Sync.__index = Sync
guild.SyncClass = Sync
local PROTOCOL = 1
local WINDOW = 3600          -- a Sync now window
local PAGE = 200000          -- bytes per ledger page
local MAX_PAGES = 12
local COOLDOWN, OFFER_LIFE, ANSWER_WAIT = 30, 120, 15
local TYPES = {
    guildAnnounce = { max = 160, channel = "GUILD" },
    guildRequest = { max = 160, channel = "WHISPER" },
    guildLedger = { max = PAGE + 200, channel = "WHISPER" },
    guildBusy = { max = 80, channel = "WHISPER" },
}
local KINDS = { deposit = true, withdraw = true, repair = true, withdrawForTab = true,
    buyTab = true, depositSummary = true, buyRename = true, refundRename = true }

local function split(text, separator)
    local result, start = {}, 1
    while true do
        local at = text:find(separator, start, true)
        if not at then result[#result + 1] = text:sub(start); return result end
        result[#result + 1], start = text:sub(start, at - 1), at + #separator
    end
end

local function encode(text)
    return (tostring(text):gsub("([^%w %.%-_:])", function(c) return string.format("%%%02X", c:byte()) end))
end

local function decode(text)
    if text:gsub("%%%x%x", ""):find("%%") then return nil end
    return (text:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

local function plain(text, limit)
    return not IsSecret(text) and type(text) == "string" and #text > 0 and #text <= limit and not text:find("[%c|]")
end

local function integer(value, low, high)
    local n = tonumber(value)
    if not n or n ~= n or n < low or n > high or n % 1 ~= 0 then return nil end
    return n
end

function Sync.Checksum(text)
    local a, b = 1, 0
    for i = 1, #text do
        a = (a + text:byte(i)) % 65521
        b = (b + a) % 65521
    end
    return string.format("%.0f", b * 65536.0 + a)
end

-- A name as Name-Realm (Forever's home-realm names stay as they are).
function Sync:FullName(name)
    if not plain(name, 100) then return nil end
    if self.realm == "" then return name end
    local character, realm = name:match("^(.-)%-(.+)$")
    if character then return character .. "-" .. realm:gsub("%s", "") end
    return name .. "-" .. self.realm
end

function Sync:Key(name)
    local full = self:FullName(name)
    return full and full:lower()
end

-- Whether sender is a current member of the guild, and not us.
function Sync:Member(sender)
    local wanted = self:Key(sender)
    if not wanted or wanted == self:Key(self.player) then return false end
    local count = GetGuildRosterInfo and engine.SafeNumber(GetNumGuildMembers and GetNumGuildMembers(), 0) or 0
    for i = 1, count do
        local name = GetGuildRosterInfo(i)
        if self:Key(name) == wanted then return true end
    end
    return false
end

function Sync:SetStatus(text)
    self.status = text
    guild:Refresh()
end

function Sync:Active()
    local record, key = guild:Record()
    return record ~= nil and guild.active == true
        and (record.autoSync == true or (self.manualKey == key and GetTime() < (self.manualUntil or 0)))
end

-- Drops every exchange in flight (guild change, sharing off, module off).
function Sync:Reset()
    self.generation = (self.generation or 0) + 1
    self.incoming, self.outgoing, self.offers, self.received = nil, nil, {}, {}
    self.helloID, self.snapshot, self.pages, self.manualKey, self.manualUntil = nil, nil, nil, nil, nil
    self.lastHello, self.pendingHello, self.waiting = nil, nil, nil
end

function Sync:CheckGuild()
    local _, key = guild:Record()
    if key ~= self.guildKey then
        self:Reset()
        self.guildKey = key
        self.status = nil
    end
    return key
end

function Sync:Fail(text)
    guild.handle:Log("warn", "sync.failed", "Guild sharing failed; no contents are logged.")
    self:SetStatus("Sharing: " .. text)
    guild.handle:Say(self.status)
end

-- The ledger as text: a header line, then one line per entry.
function Sync:BuildSnapshot()
    local record, key = guild:Record()
    if not record then return nil, "Join a guild before sharing." end
    local lines = { table.concat({ "S", encode(key), Data.HasMoneyScan(record) and "1" or "0" }, "\t") }
    for _, entry in ipairs(record.entries) do
        if entry.kind ~= "move" then
            local id = entry.item and entry.item:match("item:(%d+)") or ""
            local fields = { entry.kind, entry.player, tostring(entry.amount), id, tostring(entry.tab),
                entry.money and "1" or "0", tostring(entry.stamp), tostring(entry.observed),
                tostring(entry.earliest), tostring(entry.latest), entry.origin or self.player }
            for i = 1, #fields do fields[i] = encode(fields[i]) end
            lines[#lines + 1] = table.concat(fields, "\t")
        end
    end
    local text = table.concat(lines, "\n")
    if #text > PAGE * MAX_PAGES then return nil, "The ledger is too large to share; nothing was sent." end
    return text
end

-- The snapshot in pages of at most PAGE bytes, split at line ends.
function Sync.Pages(text)
    local pages, current, size = {}, {}, 0
    for _, line in ipairs(split(text, "\n")) do
        if size > 0 and size + #line + 1 > PAGE then
            pages[#pages + 1] = table.concat(current, "\n")
            current, size = {}, 0
        end
        current[#current + 1] = line
        size = size + #line + 1
    end
    pages[#pages + 1] = table.concat(current, "\n")
    return pages
end

function Sync:ParseSnapshot(text)
    local lines = split(text, "\n")
    if #lines > Data.MAX_ENTRIES + 1 then return nil, "Too many shared records." end
    local header = split(lines[1], "\t")
    if #header ~= 3 or header[1] ~= "S" or decode(header[2]) ~= self.guildKey
        or (header[3] ~= "0" and header[3] ~= "1") then
        return nil, "The shared ledger is for another guild or in another format."
    end
    local entries, now, moneyTab = {}, time(), Data.MoneyTab()
    for i = 2, #lines do
        local f = split(lines[i], "\t")
        if #f ~= 11 then return nil, "A shared record has the wrong fields." end
        for j = 1, #f do
            f[j] = decode(f[j])
            if not f[j] then return nil, "A shared record is not encoded properly." end
        end
        local amount, tab = integer(f[3], 0, 100000000000000), integer(f[5], 1, 100)
        local stamp, observed = integer(f[7], 0, now + 300), integer(f[8], 0, now + 300)
        local earliest, latest = integer(f[9], 0, now + 300), integer(f[10], 0, now + 300)
        local money = f[6] == "1"
        local id = f[4] ~= "" and integer(f[4], 1, 100000000) or nil
        if not KINDS[f[1]] or not plain(f[2], 100) or not plain(f[11], 100)
            or not amount or not tab or not stamp or not observed or not earliest or not latest
            or (f[6] ~= "0" and f[6] ~= "1") or earliest > stamp or stamp > latest or latest > observed + 120
            or observed - earliest > 100 * 366 * 86400.0
            or (money and (f[4] ~= "" or tab ~= moneyTab))
            or (not money and (tab >= moneyTab or not id or (f[1] ~= "deposit" and f[1] ~= "withdraw"))) then
            return nil, "A shared record has values that cannot be right."
        end
        entries[#entries + 1] = { kind = f[1], player = f[2], amount = amount, tab = tab, money = money,
            item = id and ("|Hitem:" .. id .. "|h[Item " .. id .. "]|h") or nil,
            stamp = stamp, observed = observed, earliest = earliest, latest = latest, origin = f[11] }
    end
    return entries, nil, header[3] == "1"
end

function Sync:Allowed(generation, key, target)
    if self.generation ~= generation or self:CheckGuild() ~= key or not self:Active() then return false end
    return not target or self:Member(target)
end

function Sync:Send(kind, payload, target, complete, failed)
    local generation, key = self.generation, self.guildKey
    if not self.registered or not self:Allowed(generation, key, target) then
        if failed then failed() end
        if self.generation == generation and self:CheckGuild() == key and self:Active() then
            self:Fail(target and not self:Member(target) and "That member left the guild; nothing was sent."
                or (self.problem or "Addon messages are not available."))
        end
        return false
    end
    local function onError(failure)
        if self:CheckGuild() ~= key or self.generation ~= generation then return end
        if failed then failed() end
        self:Fail((failure and failure.message or "Sending failed.") .. " Nothing partial was added.")
    end
    local route = { channel = TYPES[kind].channel, target = target }
    local record = guild:Record()
    local ok, failure = engine:SendMessage(addonName, kind, payload, route, {
        deadline = not (record and record.autoSync) and self.manualUntil or nil,
        canSend = function() return self:Allowed(generation, key, target) end,
        -- A send that finishes after sharing stopped being allowed (the member
        -- left, say) counts as failed, so no transfer stays open.
        onComplete = function()
            if self:Allowed(generation, key, target) then
                if complete then complete() end
            elseif failed then
                failed()
            end
        end,
        onError = onError,
    })
    if not ok then onError(failure) return false end
    return true
end

-- Announces our ledger to the guild. manual: opens a one-hour window.
function Sync:Hello(manual)
    guild.handle:Log("action", "sync.discovery", "Guild sharing asked who shares; contents are not logged.")
    if not self:CheckGuild() then self:Fail("Join a guild before sharing.") return false end
    if not self.registered then self:Fail(self.problem or "Addon messages are not available.") return false end
    if manual then
        self.manualKey, self.manualUntil = self.guildKey, GetTime() + WINDOW
        local key, untilTime = self.manualKey, self.manualUntil
        guild.handle:After(WINDOW, function()
            local record, current = guild:Record()
            if record and current == key and not record.autoSync and self.manualUntil == untilTime then
                self:Reset()
                self:SetStatus("The sharing window ended; anything waiting was cancelled.")
            end
        end)
    end
    if not self:Active() then return false end
    if self.lastHello and GetTime() - self.lastHello < COOLDOWN then
        if not self.waiting then
            local token, key = {}, self.guildKey
            self.waiting = token
            guild.handle:After(COOLDOWN - (GetTime() - self.lastHello), function()
                if self.waiting ~= token then return end
                self.waiting = nil
                if self:CheckGuild() == key and self:Active() then self:Hello() end
            end)
        end
        if manual then self:SetStatus("Sharing asked a moment ago; it asks again shortly.") end
        return false
    end
    if self.outgoing then self.pendingHello = true return false end
    local snapshot, problem = self:BuildSnapshot()
    if not snapshot then self:Fail(problem) return false end
    self.waiting = nil
    self.serial = self.serial + 1
    self.helloID = self.session .. "-" .. self.serial
    self.snapshot, self.pages, self.lastHello = snapshot, Sync.Pages(snapshot), GetTime()
    if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end
    if not self:Send("guildAnnounce", table.concat({ PROTOCOL, self.helloID, Sync.Checksum(snapshot) }, "\t")) then
        return false
    end
    local searching = "Looking for guild members who share..."
    self:SetStatus(searching)
    local id = self.helloID
    guild.handle:After(ANSWER_WAIT, function()
        if self.helloID == id and self.status == searching and not self.incoming and not self.outgoing then
            self:NextPeer()
            if not self.incoming then self:SetStatus("No guild member is sharing right now. Try Sync now later.") end
        end
    end)
    return true
end

function Sync:SetAuto(on)
    local record = guild:Record()
    if not record then self:Fail("Join a guild before turning sharing on.") return false end
    record.autoSync = on and true or false
    if record.autoSync then self:Hello() else self:Stop() end
    return true
end

function Sync:Stop()
    guild.handle:Log("action", "sync.stop", "Guild sharing stopped.")
    self:Reset()
    self:SetStatus("Sharing is off; anything waiting was cancelled.")
end

function Sync:ScheduleHello()
    local key = self:CheckGuild()
    guild.handle:After(math.random(5, 15), function()
        if self:CheckGuild() == key and self:Active() then self:Hello() end
    end)
end

-- Asks the next member whose ledger we have not compared yet.
function Sync:NextPeer()
    if self.incoming or not self:Active() then return end
    for sender, offer in pairs(self.offers) do
        if not offer.requested and self.received[sender] ~= offer.digest then
            if GetTime() - offer.stamp < OFFER_LIFE and self:Member(sender) then
                offer.requested = true
                self.serial = self.serial + 1
                local request = { sender = sender, id = self.session .. "-" .. self.serial,
                    guild = self.guildKey, expectedDigest = offer.digest, parts = {}, got = 0 }
                self.incoming = request
                if not self:Send("guildRequest", table.concat({ offer.nonce, request.id }, "\t"), sender, nil,
                    function() if self.incoming == request then self.incoming = nil end end) then
                    return
                end
                self:SetStatus("Comparing records with " .. sender .. "...")
                guild.handle:After(WINDOW, function()
                    if self.incoming ~= request then return end
                    self.incoming = nil
                    self:Fail("The transfer took too long; nothing partial was added.")
                    self:NextPeer()
                end)
                return
            end
            if GetTime() - offer.stamp >= OFFER_LIFE then offer.requested = true end
        end
    end
end

function Sync:Authorize(sender, context)
    if not plain(sender, 100) or type(context) ~= "table" then return false end
    local key = self:CheckGuild()
    if not key or not guild.active or not self:Member(sender) then return false end
    if context.messageType == "guildAnnounce" then return context.channel == "GUILD" end
    return context.channel == "WHISPER" and self:Active()
end

function Sync:Receive(kind, text, context)
    local sender = self:FullName(context.peer)
    if not sender then return end
    if kind == "guildAnnounce" then
        local f = split(text, "\t")
        if #f ~= 3 or not integer(f[1], 1, 9999) or not f[2]:match("^[%d-]+$") or #f[2] > 64
            or not f[3]:match("^%d+$") or #f[3] > 12 then return end
        if tonumber(f[1]) ~= PROTOCOL then
            self:SetStatus("A guild member uses another sharing version; update AuroUI to compare.")
            return
        end
        if not self:Active() then return end
        local old = self.offers[sender]
        if old and old.nonce == f[2] then return end
        local count = 0
        for _ in pairs(self.offers) do count = count + 1 end
        if count >= 1000 and not old then return end
        self.offers[sender] = { nonce = f[2], digest = f[3], stamp = GetTime() }
        if not self.lastHello or GetTime() - self.lastHello >= COOLDOWN then self:Hello() end
        self:NextPeer()
        return
    end
    if not self:Active() then return end
    if kind == "guildRequest" then
        local f = split(text, "\t")
        if #f ~= 2 or f[1] ~= self.helloID or not f[2]:match("^[%d-]+$") or #f[2] > 64 then return end
        if self.outgoing then self:Send("guildBusy", f[2], sender) return end
        if not self.pages then return end
        local job = { left = #self.pages }
        self.outgoing = job
        local function finished()
            if self.outgoing ~= job then return end
            job.left = job.left - 1
            if job.left > 0 then return end
            self.outgoing = nil
            if self.pendingHello then self.pendingHello = nil; self:Hello() end
        end
        local function failed()
            if self.outgoing == job then self.outgoing = nil end
        end
        -- However the sends end, the job never outlives a Sync now window,
        -- so other members are not told "busy" forever.
        guild.handle:After(WINDOW, failed)
        for page, part in ipairs(self.pages) do
            if not self:Send("guildLedger", table.concat({ f[2], page, #self.pages }, "\t") .. "\n" .. part,
                sender, finished, failed) then
                return
            end
        end
        return
    end
    local request = self.incoming
    if not request or self:Key(sender) ~= self:Key(request.sender) then return end
    local function reject(reason)
        self.incoming = nil
        self:Fail(reason)
        self:NextPeer()
    end
    if kind == "guildBusy" then
        if text == request.id then reject("That member is busy. Try Sync now later.") end
        return
    end
    if kind ~= "guildLedger" then return end
    local head, part = text:match("^([^\n]*)\n(.*)$")
    if not head then return end
    local f = split(head, "\t")
    local page, pages = integer(f[2], 1, MAX_PAGES), integer(f[3], 1, MAX_PAGES)
    if #f ~= 3 or f[1] ~= request.id or not page or not pages or page > pages then return end
    if request.pages and request.pages ~= pages then reject("The shared ledger changed size mid-transfer.") return end
    request.pages = pages
    if not request.parts[page] then
        request.parts[page] = part
        request.got = request.got + 1
    end
    if request.got < pages then
        self:SetStatus("Receiving records from " .. sender .. " (" .. request.got .. " of " .. pages .. ")...")
        return
    end
    local snapshot = table.concat(request.parts, "\n")
    if Sync.Checksum(snapshot) ~= request.expectedDigest then reject("The shared ledger did not arrive whole.") return end
    local entries, problem, moneyKnown = self:ParseSnapshot(snapshot)
    if not entries then reject(problem) return end
    local record, key = guild:Record()
    if key ~= request.guild or not self:Active() or not self:Member(sender) or self.incoming ~= request then return end
    local added, matched = Data.Merge(record, entries, sender)
    if not added then reject(matched) return end
    record.peerMoneyKnown = record.peerMoneyKnown or moneyKnown
    record.lastSync = time()
    self.received[sender] = request.expectedDigest
    self.incoming = nil
    self:SetStatus("Compared with " .. sender .. ": " .. added .. " added, " .. matched
        .. " matched. Shared records are what others saw, not an audit.")
    guild:Refresh()
    self:NextPeer()
end

-- Registers the message types (when the module turns on).
function Sync:Register()
    if self.registered then return true end
    for kind, spec in pairs(TYPES) do
        local ok, failure = engine:RegisterMessageType(addonName, kind, {
            maxBytes = spec.max,
            authorize = function(sender, context) return self:Authorize(sender, context) end,
            onMessage = function(payload, context)
                if type(payload) == "string" and type(context) == "table"
                    and self:Authorize(context.peer, context) then
                    self:Receive(kind, payload, context)
                end
            end,
        })
        if not ok then
            self.problem = failure and failure.message or "Addon messages are not available."
            self:Unregister()
            return false
        end
        self.kinds[kind] = true
    end
    self.registered = true
    return true
end

function Sync:Unregister()
    for kind in pairs(self.kinds) do engine:UnregisterMessageType(addonName, kind) end
    self.kinds, self.registered = {}, false
    self:Reset()
end

function guild:CreateSync()
    local name, realm
    if UnitFullName then name, realm = UnitFullName("player") end
    name = engine.SafeString(name) or UnitName("player")
    realm = engine.SafeString(realm) or GetRealmName() or ""
    local sync = setmetatable({ realm = tostring(GetRealmName() or ""):gsub("%s", ""), kinds = {},
        session = time() .. "-" .. math.random(1, 999999999), serial = 0 }, Sync)
    sync.player = sync:FullName(name .. (realm ~= "" and ("-" .. realm) or ""))
    sync:Reset()
    return sync
end
