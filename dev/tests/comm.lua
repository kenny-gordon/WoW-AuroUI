local H = dofile("dev\\tests\\comm-harness.lua")
local root = "AuroEngine\\Libs\\LibAuro\\"
local files = {
    "AuroThrottle-1.0\\AuroThrottle-1.0.lua",
    "AuroComm-1.0\\AuroComm-1.0.lua",
    "AuroClient-1.0\\AuroClient-1.0.lua",
}
local world = H.world(root, "LibStub\\LibStub.lua")
local errors = {}
world.errorHandler = function(err) errors[#errors + 1] = tostring(err) end

local function makePeer(name, registerResult)
    local client = world:client(name, files, function(env)
        env.C_ChatInfo.RegisterAddonMessagePrefix = function(prefix)
            assert(prefix == "AUROUI")
            return registerResult or 0
        end
    end)
    local engine = { modules = { Feature = { status = "ready" } } }
    function engine:ReportError(_, _, err) client.env.geterrorhandler()(err) end
    local chunk
    if setfenv then
        chunk = assert(loadfile("AuroEngine\\Communication.lua"))
        setfenv(chunk, client.env)
    else
        chunk = assert(loadfile("AuroEngine\\Communication.lua", "t", client.env))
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

local registrations = {}
local fakeEnv = setmetatable({}, { __index = _G })
fakeEnv.LibStub = function(name)
    if name == "AuroClient-1.0" then return { Secret = { IsSecret = function() return false end } } end
    return { Register = function(_, _, callbacks)
        registrations[#registrations + 1] = callbacks
        return { Close = function() return true end }
    end }
end
local fake = { modules = { Feature = { status = "ready" } } }
local chunk
if setfenv then
    chunk = assert(loadfile("AuroEngine\\Communication.lua"))
    setfenv(chunk, fakeEnv)
else
    chunk = assert(loadfile("AuroEngine\\Communication.lua", "t", fakeEnv))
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
print("AuroEngine: typed communication, authorization, limits and lifecycle passed")
