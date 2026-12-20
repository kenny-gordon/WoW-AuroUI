local H = dofile("dev/tests/comm-harness.lua")
local root = "AuroEngine/Libs/LibAuro/"
local files = {
    "AuroThrottle-1.0/AuroThrottle-1.0.lua",
    "AuroComm-1.0/AuroComm-1.0.lua",
    "AuroClient-1.0/AuroClient-1.0.lua",
}
local world = H.world(root, "LibStub/LibStub.lua")
local errors = {}
world.errorHandler = function(err) errors[#errors + 1] = tostring(err) end

-- What Communication needs from the engine: Protect (as in Log.lua), the
-- trail and the release-build flag (as in Version.lua). Reported failures are
-- kept as { module, event, err }.
local function engineStub(reportError)
    local stub = { modules = { Feature = { status = "ready" } }, notes = {}, reports = {},
        version = "0.1.0-dev", RELEASE_VERSION = "^%d+%.%d+%.%d+$" }
    function stub:IsReleaseBuild() return self.version:match(self.RELEASE_VERSION) ~= nil end
    stub.Log = { Note = function(_, module, message) stub.notes[#stub.notes + 1] = module .. ": " .. message end }
    function stub:ReportError(module, event, err)
        self.reports[#self.reports + 1] = { module = module, event = event, err = tostring(err) }
        if reportError then reportError(err) end
    end
    function stub:Protect(module, event, fn, ...)
        local result = { pcall(fn, ...) }
        if not result[1] then
            self:ReportError(module, event, result[2])
            return false
        end
        return (table.unpack or unpack)(result)
    end
    return stub
end

local function makePeer(name, registerResult)
    local client = world:client(name, files, function(env)
        env.C_ChatInfo.RegisterAddonMessagePrefix = function(prefix)
            assert(prefix == "AUROUI")
            return registerResult or 0
        end
    end)
    local engine = engineStub(function(err) client.env.geterrorhandler()(err) end)
    local chunk
    if setfenv then
        chunk = assert(loadfile("AuroEngine/Communication.lua"))
        setfenv(chunk, client.env)
    else
        chunk = assert(loadfile("AuroEngine/Communication.lua", "t", client.env))
    end
    chunk("AuroEngine", engine)
    local peer = { client = client, engine = engine, allowed = true, messages = {} }
    function peer:register(limit)
        return engine:RegisterMessageType("Feature", "Shared", {
            maxBytes = limit,
            authorize = function(_, context) return self.allowed and context.channel == "GUILD" end,
            onMessage = function(payload, context)
                self.messages[#self.messages + 1] = { payload = payload, peer = context.peer }
            end,
        })
    end
    return peer
end

local alice, bob = makePeer("Alice"), makePeer("Bob")
assert(alice:register(10) and bob:register(5))
local ok, failure = alice:register(10)
assert(not ok and failure.code == "E_REGISTERED")
ok, failure = alice.engine:RegisterMessageType("Missing", "Other", {})
assert(not ok and failure.code == "E_ARGUMENT")
ok, failure = alice.engine:RegisterMessageType("Feature", "receipt", {})
assert(not ok and failure.code == "E_ARGUMENT")
local done, sendFailure
local options = {
    canSend = function() return true end,
    onComplete = function(result) done = result.delivery end,
    onError = function(err) sendFailure = err.code end,
}
ok, failure = alice.engine:SendMessage("Feature", "Shared", "hello", {channel = "GUILD"}, {
    canSend = options.canSend, onComplete = options.onComplete, receipt = true,
})
assert(not ok and failure.code == "E_ARGUMENT")
ok, failure = alice.engine:SendMessage("Feature", "Shared", string.rep("x", 11), {channel = "GUILD"}, options)
assert(not ok and failure.code == "E_OVERSIZE")
assert(alice.engine:SendMessage("Feature", "Shared", "hello", {channel = "GUILD"}, options))
assert(world:runUntil(function() return done and #bob.messages == 1 end, 10))
assert(done == "sent" and bob.messages[1].payload == "hello" and bob.messages[1].peer == "Alice")

-- ENG-107: a receipt is passed to the transport on whispers, and the
-- completion waits for the peer's confirmation.
ok, failure = alice.engine:SendMessage("Feature", "Shared", "hello", {channel = "WHISPER", target = "Bob"}, {
    canSend = options.canSend, onComplete = options.onComplete, receipt = "yes",
})
assert(not ok and failure.code == "E_ARGUMENT")
local whispered = {}
for _, peer in ipairs({ alice, bob }) do
    assert(peer.engine:RegisterMessageType("Feature", "Direct", {
        maxBytes = 10, authorize = function(_, context) return context.channel == "WHISPER" end,
        onMessage = function(payload) whispered[#whispered + 1] = payload end,
    }))
end
done = nil
assert(alice.engine:SendMessage("Feature", "Direct", "hi", {channel = "WHISPER", target = "Bob"}, {
    canSend = options.canSend, onComplete = options.onComplete, onError = options.onError, receipt = true,
}))
assert(world:runUntil(function() return done end, 20))
assert(done == "received" and whispered[1] == "hi", tostring(done))
assert(alice.engine:UnregisterMessageType("Feature", "Direct") and bob.engine:UnregisterMessageType("Feature", "Direct"))

done, bob.allowed = nil, false
assert(alice.engine:SendMessage("Feature", "Shared", "hello", {channel = "GUILD"}, options))
assert(world:runUntil(function() return done end, 10))
world:run(1)
assert(#bob.messages == 1)

done, bob.allowed = nil, true
assert(alice.engine:SendMessage("Feature", "Shared", "123456", {channel = "GUILD"}, options))
assert(world:runUntil(function() return done and #errors > 0 end, 10))
assert(#bob.messages == 1 and errors[#errors]:find("exceeds its message limit", 1, true))

done = nil
assert(alice.engine:SendMessage("Feature", "Shared", "hello", {channel = "GUILD"}, options))
alice.engine.modules.Feature.status = "failed"
assert(world:runUntil(function() return sendFailure end, 10))
assert(sendFailure == "E_CANCELLED" and #bob.messages == 1)
alice.engine.modules.Feature.status = "ready"
sendFailure = nil
assert(alice.engine:SendMessage("Feature", "Shared", "hello", {channel = "GUILD"}, {
    canSend = function() return false end, onComplete = options.onComplete, onError = options.onError,
}))
assert(world:runUntil(function() return sendFailure end, 10))
assert(sendFailure == "E_CANCELLED" and #bob.messages == 1)
assert(alice.engine:RegisterMessageType("Feature", "Other", {
    maxBytes = 5, authorize = function() return false end, onMessage = function() end,
}))
sendFailure = nil
assert(alice.engine:SendMessage("Feature", "Shared", "hello", {channel = "GUILD"}, options))
assert(alice.engine:UnregisterMessageType("Feature", "Shared"))
assert(alice:register(10))
assert(world:runUntil(function() return sendFailure end, 10))
assert(sendFailure == "E_CANCELLED" and #bob.messages == 1)
assert(alice.engine:UnregisterMessageType("Feature", "Other"))
ok, failure = alice.engine:UnregisterMessageType("Other", "Shared")
assert(not ok and failure.code == "E_NOT_FOUND")
assert(alice.engine:UnregisterMessageType("Feature", "Shared"))
assert(alice:register(10))
assert(alice.engine:UnregisterMessageType("Feature", "Shared"))
assert(bob.engine:UnregisterMessageType("Feature", "Shared"))

local rejected = makePeer("Charlie", 2)
ok, failure = rejected:register(5)
assert(not ok and failure.code == "E_UNAVAILABLE")

-- ENG-105: the endpoint answers version queries; a reply reaches OnPeerVersion
-- and the service keeps the endpoint open without message types.
local older, newer = makePeer("Dana"), makePeer("Evan")
older.engine.version, newer.engine.version = "1.2.0", "1.3.0"
local seen = {}
older.engine.OnPeerVersion = function(_, info) seen[#seen + 1] = info end
assert(newer.engine:AskVersions())
assert(newer:register(5) and newer.engine:UnregisterMessageType("Feature", "Shared"))
assert(older.engine:AskVersions({ channel = "GUILD" }))
assert(world:runUntil(function() return #seen > 0 end, 20))
assert(seen[1].release == "1.3.0" and seen[1].comparison == 1)

local registrations = {}
local fakeEnv = setmetatable({}, { __index = _G })
fakeEnv.LibStub = function(name)
    if name == "AuroClient-1.0" then return { Secret = { IsSecret = function() return false end } } end
    return { Register = function(_, _, callbacks)
        registrations[#registrations + 1] = callbacks
        return { Close = function() return true end }
    end }
end
local fake = engineStub()
local chunk
if setfenv then
    chunk = assert(loadfile("AuroEngine/Communication.lua"))
    setfenv(chunk, fakeEnv)
else
    chunk = assert(loadfile("AuroEngine/Communication.lua", "t", fakeEnv))
end
chunk("AuroEngine", fake)
local deliveries = 0
local definition = {
    maxBytes = 10, authorize = function() return true end,
    onMessage = function() deliveries = deliveries + 1 end,
}
assert(fake:RegisterMessageType("Feature", "Shared", definition))
local context = { peer = "Alice", channel = "GUILD", messageType = "Shared" }
assert(registrations[1].authorize("Alice", context))
assert(fake:UnregisterMessageType("Feature", "Shared"))
assert(fake:RegisterMessageType("Feature", "Shared", definition))
registrations[1].onMessage({type = "Shared", payload = "old"}, context)
assert(deliveries == 0)
local current = { peer = "Alice", channel = "GUILD", messageType = "Shared" }
assert(registrations[2].authorize("Alice", current))
registrations[2].onMessage({type = "Shared", payload = "new"}, current)
assert(deliveries == 1)
assert(fake.notes[#fake.notes] == "Feature: received Shared (3 bytes)")
assert(fake:UnregisterMessageType("Feature", "Shared"))

-- A module's failing handler is logged under the module and the message
-- dropped; a failing authorize refuses the message.
assert(fake:RegisterMessageType("Feature", "Shared", {
    maxBytes = 10, authorize = function() error("bad check") end, onMessage = function() end,
}))
local refused = { peer = "Alice", channel = "GUILD", messageType = "Shared" }
assert(not registrations[3].authorize("Alice", refused))
assert(fake.reports[1].module == "Feature" and fake.reports[1].event == "comm.authorize"
    and fake.reports[1].err:find("bad check", 1, true))
assert(fake:UnregisterMessageType("Feature", "Shared"))
assert(fake:RegisterMessageType("Feature", "Shared", {
    maxBytes = 10, authorize = function() return true end, onMessage = function() error("bad payload") end,
}))
local failing = { peer = "Alice", channel = "GUILD", messageType = "Shared" }
assert(registrations[4].authorize("Alice", failing))
registrations[4].onMessage({type = "Shared", payload = "x"}, failing)
assert(fake.reports[2].module == "Feature" and fake.reports[2].event == "comm.Shared"
    and fake.reports[2].err:find("bad payload", 1, true))
for _, note in ipairs(fake.notes) do assert(not note:find("Alice", 1, true)) end
print("AuroEngine: typed communication, authorization, limits, lifecycle and version service passed")
