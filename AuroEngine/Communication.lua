local _, engine = ...
local transport = assert(LibStub("AuroComm-1.0"))
local isSecret = assert(LibStub("AuroClient-1.0").Secret.IsSecret)
local handlers, endpoint = {}, nil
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
    if not endpoint then
        local fault
        endpoint, fault = transport:Register("AUROUI", {
            protocol = 1, maxMessageBytes = maxBytes,
            authorize = authorize, onMessage = received, onError = report,
        })
        if not endpoint then return nil, fault end
    end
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
    if not next(handlers) then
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
        or (options.receipt ~= nil and options.receipt ~= false) then
        return failure("E_ARGUMENT", "Messages require bytes, completion and consent callbacks; receipts are not supported.")
    end
    if #payload > handler.maxBytes then return failure("E_OVERSIZE", "Message exceeds its type limit.") end
    engine.Log:Note(owner, "sending " .. kind .. " (" .. #payload .. " bytes)")
    return endpoint:Send(kind, payload, route, {
        onComplete = options.onComplete, onError = options.onError, onProgress = options.onProgress,
        priority = options.priority, deadline = options.deadline, single = options.single,
        canSend = function(context)
            return handlers[kind] == handler and ready(handler) and options.canSend(context) == true
        end,
    })
end
