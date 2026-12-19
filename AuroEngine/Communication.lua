local _, engine = ...
local transport = assert(LibStub("AuroComm-1.0"))
local isSecret = assert(LibStub("AuroClient-1.0").Secret.IsSecret)
local handlers, endpoint = {}, nil
local versionService, open, openFault = false, nil, nil
local authorizationKey = {}
local maxBytes = 262144

local function failure(code, message)
    return nil, { code = code, message = message, retryable = false }
end

local function ready(handler)
    local module = handler and engine.modules[handler.owner]
    return module and module.status == "ready"
end

-- A module's authorize answer, protected: a failing check refuses the message
-- and is logged under the module.
local function allows(handler, peer, context)
    local ok, allowed = engine:Protect(handler.owner, "comm.authorize", handler.authorize, peer, context)
    return ok and allowed == true
end

local function authorize(peer, context)
    if context.messageType == "versionQuery" or context.messageType == "versionReply" then
        return versionService
    end
    -- ENG-107: the confirmation of a whisper the module already accepted
    -- (sent), or of one of our own (received); the transport matches it to
    -- the waiting message and peer.
    if context.messageType == "receipt" then
        return context.channel == "WHISPER"
    end
    local handler = handlers[context.messageType]
    local allowed = ready(handler) and allows(handler, peer, context) or false
    if allowed then context[authorizationKey] = handler end
    return allowed
end

local function received(message, context)
    local handler = handlers[message.type]
    if context[authorizationKey] ~= handler or not ready(handler) then return end
    context[authorizationKey] = nil
    if not allows(handler, context.peer, context) then return end
    if #message.payload > handler.maxBytes then
        engine:ReportError(handler.owner, "comm.oversize", "AuroEngine: incoming " .. message.type
            .. " exceeds its message limit.")
        return
    end
    engine.Log:Note(handler.owner, "received " .. message.type .. " (" .. #message.payload .. " bytes)")
    engine:Protect(handler.owner, "comm." .. message.type, handler.onMessage, message.payload, context)
end

local function report(fault)
    engine:ReportError("AuroEngine", "comm.error", "AuroEngine: communication " .. tostring(fault.code) .. ": "
        .. tostring(fault.message))
end

-- The endpoint answers version queries with this release (ENG-105) when the
-- version is a plain x.y.z; replies to our own queries go to OnPeerVersion.
local function releaseOptions()
    local release = engine.version
    if type(release) ~= "string" or not release:match("^%d+%.%d+%.%d+$") then return nil end
    return {
        release = release, build = 0,
        onVersion = function(info) if engine.OnPeerVersion then engine:OnPeerVersion(info) end end,
    }
end

function open()
    if endpoint then return endpoint end
    local fault
    endpoint, fault = transport:Register("AUROUI", {
        protocol = 1, maxMessageBytes = maxBytes,
        authorize = authorize, onMessage = received, onError = report, version = releaseOptions(),
    })
    openFault = fault
    return endpoint, fault
end

-- Keeps the endpoint open for the session so other AuroUI users can ask our
-- version, then asks route (GUILD, PARTY, RAID) when given.
function engine:AskVersions(route)
    versionService = true
    local opened, fault = open()
    if not opened then return nil, fault end
    if not route then return true end
    return opened:CheckVersions(route, {
        onComplete = function() end, onError = function() end, canSend = function() return true end,
    })
end

-- For /auro report and /auro probe: the channel's state and who uses it.
function engine:DescribeComm()
    local types = {}
    for kind, handler in pairs(handlers) do types[#types + 1] = kind .. " (" .. handler.owner .. ")" end
    table.sort(types)
    return { open = endpoint ~= nil, versionService = versionService, answers = releaseOptions() ~= nil,
        fault = openFault and tostring(openFault.message or openFault.code) or nil, types = types }
end

function engine:RegisterMessageType(owner, kind, definition)
    if type(owner) ~= "string" or not self.modules[owner]
        or type(kind) ~= "string" or #kind < 1 or #kind > 16 or not kind:match("^[%w_]+$")
        or kind == "receipt" or kind == "versionQuery" or kind == "versionReply"
        or type(definition) ~= "table" or type(definition.authorize) ~= "function"
        or type(definition.onMessage) ~= "function" or type(definition.maxBytes) ~= "number"
        or definition.maxBytes % 1 ~= 0 or definition.maxBytes < 1 or definition.maxBytes > maxBytes then
        return failure("E_ARGUMENT", "Invalid message type, owner, callbacks, or size limit.")
    end
    if handlers[kind] then return failure("E_REGISTERED", "Message type is already registered.") end
    local opened, fault = open()
    if not opened then return nil, fault end
    handlers[kind] = {
        owner = owner, maxBytes = definition.maxBytes,
        authorize = definition.authorize, onMessage = definition.onMessage,
    }
    return true
end

function engine:UnregisterMessageType(owner, kind)
    local handler = handlers[kind]
    if not handler or handler.owner ~= owner then
        return failure("E_NOT_FOUND", "Message type is not registered by this module.")
    end
    handlers[kind] = nil
    if not next(handlers) and not versionService then
        local closing = endpoint
        endpoint = nil
        return closing:Close()
    end
    return true
end

function engine:SendMessage(owner, kind, payload, route, options)
    local handler = handlers[kind]
    if not handler or handler.owner ~= owner or not ready(handler) then
        return failure("E_NOT_FOUND", "Message type is not available to this module.")
    end
    if isSecret(payload) or type(payload) ~= "string" or type(options) ~= "table"
        or type(options.onComplete) ~= "function" or type(options.canSend) ~= "function"
        or (options.receipt ~= nil and options.receipt ~= false and options.receipt ~= true) then
        return failure("E_ARGUMENT", "Messages require bytes, completion and consent callbacks.")
    end
    -- ENG-107: the transport confirms delivery only on whispers; the
    -- completion then reports "received" once the peer has the message.
    local receipt = options.receipt == true
    if receipt and (type(route) ~= "table" or route.channel ~= "WHISPER") then
        return failure("E_ARGUMENT", "Receipts are only available on whispers.")
    end
    if #payload > handler.maxBytes then return failure("E_OVERSIZE", "Message exceeds its type limit.") end
    engine.Log:Note(owner, "sending " .. kind .. " (" .. #payload .. " bytes)")
    return endpoint:Send(kind, payload, route, {
        onComplete = options.onComplete, onError = options.onError, onProgress = options.onProgress,
        priority = options.priority, deadline = options.deadline, single = options.single,
        receipt = receipt,
        canSend = function(context)
            return handlers[kind] == handler and ready(handler) and options.canSend(context) == true
        end,
    })
end
