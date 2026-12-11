local _, engine = ...

SLASH_AUROENGINE1 = "/auro"
SlashCmdList.AUROENGINE = function(message)
    local command, rest = (message or ""):match("^%s*(%S*)%s*(.-)%s*$")
    command = command:lower()
    if command == "" or command == "options" then
        engine:ToggleOptions()
    elseif command == "help" then
        print("AuroUI: /auro opens settings; use /auro modules, /auro profile, or /auro allow <module>.")
    elseif command == "modules" then
        local modules = engine:GetModules()
        if #modules == 0 then print("AuroUI: no modules are installed.") end
        for _, module in ipairs(modules) do
            print("AuroUI: " .. module.name .. " - " .. module.status)
        end
    elseif command == "allow" then
        local ok, failure = engine:AllowModule(rest)
        if not ok then print("AuroUI: " .. failure) end
    elseif command == "profile" then
        if not engine.db then
            print("AuroUI: settings are not initialized.")
            return
        end
        local action, name = rest:match("^(%S*)%s*(.-)%s*$")
        action = action:lower()
        if action == "" then
            local pending = engine:GetPendingProfile()
            print("AuroUI: profile " .. engine.profileName
                .. (pending and ("; reload to switch to " .. pending) or ""))
            print("Use /auro profile list, create <name>, copy <name>, use <name>, or delete <name>.")
        elseif action == "list" and name == "" then
            local names = {}
            for profile in pairs(engine.db.profiles) do names[#names + 1] = profile end
            table.sort(names)
            print("AuroUI profiles: " .. table.concat(names, ", "))
        elseif action == "create" or action == "copy" or action == "use" or action == "delete" then
            local ok, failure
            if action == "create" then
                ok, failure = engine:CreateProfile(name)
            elseif action == "copy" then
                ok, failure = engine:CopyProfile(engine.profileName, name)
            elseif action == "delete" then
                ok, failure = engine:RequestDeleteProfile(name)
            else
                ok, failure = engine:QueueProfile(name)
            end
            if not ok then
                print("AuroUI: " .. failure)
            elseif action == "create" then
                print("AuroUI: profile created: " .. name)
            elseif action == "copy" then
                print("AuroUI: active profile copied to " .. name .. ".")
            elseif action == "delete" then
                print("AuroUI: confirm profile deletion in the dialog.")
            elseif engine:GetPendingProfile() then
                print("AuroUI: reload to switch to profile " .. name .. ".")
            else
                print("AuroUI: no profile switch is pending.")
            end
            engine:RefreshOptions()
        else
            print("AuroUI: use /auro profile list, create <name>, copy <name>, use <name>, or delete <name>.")
        end
    else
        local module = engine:GetModuleByCommand(command)
        if not module then
            print("AuroUI: unknown command. Use /auro help.")
        elseif module.status ~= "ready" then
            print("AuroUI: " .. module.name .. " is " .. module.status .. ".")
        else
            module.options.onCommand(rest)
            engine:RefreshOptions()
        end
    end
end
