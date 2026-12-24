local _, engine = ...

local function say(message) print("AuroUI: " .. message) end

local function report(ok, failure, success)
    if not ok then
        say(failure)
    elseif success then
        say(success)
    end
    return ok
end

local function findModule(text)
    return engine:FindModule(text)
end

local PROFILE_HELP = "use /auro profile list, use <name>, new <name>, copy <name>, from <name>,"
    .. " delete <name>, character, shared, or spec on|off."

local function profileCommand(rest)
    local action, name = rest:match("^(%S*)%s*(.-)%s*$")
    action = action:lower()
    if action == "" then
        say("profile " .. engine.profileName .. (engine.pendingProfile
            and ("; reload to switch to " .. engine.pendingProfile) or "") .. ".")
        say(PROFILE_HELP)
    elseif action == "list" then
        say("profiles: " .. table.concat(engine:GetProfiles(), ", "))
    elseif action == "use" then
        report(engine:SetProfile(name))
    elseif action == "new" then
        report(engine:CreateProfile(name), nil, "created and switched to profile " .. name .. ".")
    elseif action == "copy" then
        report(engine:CreateProfile(name, true), nil, "copied the current settings into new profile " .. name .. ".")
    elseif action == "from" then
        report(engine:CopyProfile(name), nil, "copied " .. name .. " into profile " .. engine.profileName .. ".")
    elseif action == "delete" then
        report(engine:RequestDeleteProfile(name))
    elseif action == "character" then
        report(engine:UseCharacterProfile())
    elseif action == "shared" then
        report(engine:UseSharedProfile())
    elseif action == "spec" then
        local value = name:lower()
        if value ~= "on" and value ~= "off" then
            say("use /auro profile spec on or /auro profile spec off.")
        else
            report(engine:SetDualSpecEnabled(value == "on"), nil,
                "dual-spec profiles " .. (value == "on" and "on." or "off."))
        end
    else
        say(PROFILE_HELP)
    end
    engine:RefreshOptions()
end

-- /auro blizzard: hide and restore the Cleaner's groups by hand, for checking
-- in game that hiding and restoring leaves Blizzard's frames working. Lasts
-- until /reload; modules' own requests are not affected.
local BLIZZARD_OWNER = "/auro blizzard"
local function blizzardCommand(rest)
    local action, group = rest:match("^(%S*)%s*(%S*)")
    action = action:lower()
    if action == "hide" or action == "restore" then
        local groups = {}
        if group:lower() == "all" then
            for name in pairs(engine.Cleaner.groups) do groups[#groups + 1] = name end
            table.sort(groups)
        elseif engine.Cleaner.groups[group] then
            groups[1] = group
        else
            say("use /auro blizzard " .. action .. " <group|all>; /auro blizzard lists the groups.")
            return
        end
        for _, name in ipairs(groups) do
            if action == "hide" then engine.Cleaner:Hide(BLIZZARD_OWNER, name)
            else engine.Cleaner:Restore(BLIZZARD_OWNER, name) end
        end
        say((action == "hide" and "hid " or "restored ") .. table.concat(groups, ", ")
            .. (InCombatLockdown() and " after combat." or "."))
        return
    end
    for _, row in ipairs(engine.Cleaner:Describe()) do
        local frames = {}
        for _, frame in ipairs(row.frames) do
            if frame.exists then frames[#frames + 1] = frame.name .. (frame.where ~= "native" and " (" .. frame.where .. ")" or "") end
        end
        say(row.group .. " [" .. row.strategy .. "]: " .. (#frames > 0 and table.concat(frames, ", ") or "none on this client")
            .. (#row.owners > 0 and "; hidden by " .. table.concat(row.owners, ", ") or ""))
    end
    say("use /auro blizzard hide|restore <group|all> to check hiding by hand (until /reload).")
end

-- A module's command, from /auro <command> or its shortcut (ENG-11).
function engine:RunModuleCommand(module, rest)
    if not self.ace then
        say((self.dbError or "AuroUI has not started yet.") .. " Type /auro db for details.")
    elseif module.status ~= "ready" then
        say(self:ModuleTitle(module.name) .. " is " .. module.status .. (module.problem and (": " .. module.problem) or "."))
    else
        module.options.onCommand(rest)
        self:RefreshOptions()
    end
end

local function run(message)
    local command, rest = (message or ""):match("^%s*(%S*)%s*(.-)%s*$")
    command = command:lower()
    if command == "help" then
        say("/auro opens settings; /auro welcome shows the first-login welcome again.")
        say("/auro profile manages profiles; /auro reset [module] restores defaults.")
        say("/auro unlock and /auro lock move frames; /auro grid toggles the alignment grid;"
            .. " /auro positions [module] resets positions;"
            .. " /auro layout aurochs|classic|modern picks a layout.")
        say("Each module's command also works as /a<command>, such as /abags or /achat, unless another addon uses it.")
        say("/auro modules lists modules; /auro enable|disable <module|all> turns modules on or off;"
            .. " /auro allow <module> runs one that a conflict paused.")
        say("/auro export shows this profile as text to share; /auro import adds a pasted profile.")
        say("/auro minimap shows or hides the minimap button; /auro controls shows every AuroUI control.")
        say("/auro cpu [reset] reports memory and CPU per addon; /auro probe reports what this client supports.")
        say("/auro blizzard lists the Blizzard frames AuroUI can hide; hide|restore <group|all> tests them.")
        say("/auro logs [errors|warnings|others|module] shows diagnostics; /auro report builds a bug report;"
            .. " /auro debug turns detailed logging on or off.")
        say("/auro bug <what is wrong> notes a problem with a screenshot, for a developer to read later.")
        say("/auro report code makes a code with self-checks and errors to paste to a developer;"
            .. " /auro report clear starts the self-checks afresh.")
        say("/auro version lists versions (/auro version notice turns the newer-version notice on or off); /auro db shows saved-settings status.")
        return
    elseif command == "db" then
        for _, line in ipairs(engine:GetDatabaseStatus()) do say(line) end
        return
    elseif command == "bug" then
        local _, message = engine.Report:Bug(rest)
        say(message)
        return
    end
    if not engine.ace then
        say((engine.dbError or "AuroUI has not started yet.") .. " Type /auro db for details.")
        return
    end
    if command == "" or command == "options" then
        engine:ToggleOptionsHome()
    elseif command == "welcome" then
        engine.Welcome:Show()
    elseif command == "layout" and rest ~= "" then
        local name = rest:lower()
        local _, message = engine.Layout:ChooseLayout(name)
        say(message)
    elseif command == "unlock" or command == "layout" or command == "lock" then
        report(engine.Layout:SetUnlocked(command ~= "lock"))
    elseif command == "grid" then
        if report(engine.Layout:SetOption("grid")) then
            say("alignment grid " .. (engine.settings.layout.grid and "on" or "off")
                .. (engine.Layout:IsUnlocked() and "." or "; it shows while frames are unlocked."))
        end
    elseif command == "positions" then
        local owner
        if rest ~= "" then
            for _, name in ipairs(engine.Layout:GetOwners()) do
                if name:lower() == rest:lower() then owner = name; break end
            end
            if not owner then
                say("no movable frames are registered for " .. rest .. ".")
                return
            end
        end
        local count, failure = engine.Layout:Reset(owner)
        if not count then
            say(failure)
        else
            say("reset " .. count .. " frame position" .. (count == 1 and "" or "s")
                .. (owner and (" for " .. owner) or "") .. ".")
        end
    elseif command == "modules" then
        local modules = engine:GetModules()
        if #modules == 0 then say("no modules are installed.") end
        for _, module in ipairs(modules) do
            local state = module.status
            if state == "ready" then state = module.active and "on" or "off" end
            if module.reloadNeeded then state = state .. ", reload to finish" end
            local command = module.options.command
            say(engine:ModuleTitle(module.name) .. (command and (" (" .. command .. ")") or "") .. " - " .. state)
        end
    elseif command == "enable" or command == "disable" then
        local name = findModule(rest)
        if rest:lower() == "all" then
            local on = command == "enable"
            local changed = engine:SetAllModulesEnabled(on)
            say(changed == 0 and ("every module is already " .. (on and "on." or "off."))
                or ((on and "turned on " or "turned off ") .. changed .. " module(s)."))
        elseif not name then
            say("use /auro " .. command .. " <module> or all; /auro modules lists them.")
        else
            engine.modules[name]:SetEnabled(command == "enable")
        end
    elseif command == "logs" then
        local filters = { errors = "error", error = "error", warnings = "warn", warn = "warn", others = "Other" }
        local filter = filters[rest:lower()] or findModule(rest)
        if rest ~= "" and not filter then
            say("use /auro logs, /auro logs errors, /auro logs warnings, /auro logs others or /auro logs <module>.")
        else
            engine:ShowLogs(filter)
        end
    elseif command == "controls" then
        engine:ShowControls()
    elseif command == "export" then
        engine:ShowProfileExport()
    elseif command == "import" then
        engine:ShowProfileImport()
    elseif command == "minimap" then
        local show = not engine.Launcher:IsShown()
        engine.Launcher:SetShown(show)
        say(show and "minimap button shown." or "minimap button hidden; /auro minimap shows it again.")
    elseif command == "version" then
        if rest:lower() == "notice" then
            local on = not engine:VersionNoticeOn()
            if on then engine.ace.global.versionNotice = nil else engine.ace.global.versionNotice = false end
            say(on and "newer-version notice on." or "newer-version notice off; /auro version notice turns it on.")
            return
        end
        for _, entry in ipairs(engine:GetVersions()) do
            say(entry.name .. " " .. entry.version .. (entry.matches and "" or " (does not match AuroEngine)"))
        end
    elseif command == "cpu" then
        if rest:lower() == "reset" then
            local _, message = engine.Performance:Reset()
            say(message)
        else
            for _, line in ipairs((engine.Performance:Report())) do say(line) end
        end
    elseif command == "report" then
        local action = rest:lower()
        if action == "code" then
            engine.Report:Show()
        elseif action == "clear" then
            engine.Checks:Clear()
            say("self-check results cleared; new ones are recorded as you play.")
        else
            engine.Diagnostics:ShowReport()
        end
    elseif command == "debug" then
        local on = engine.Log:SetDebug(not engine.Log.debug)
        say(on and "detailed logging on; it stays on until /auro debug again." or "detailed logging off.")
    elseif command == "probe" then
        engine.Probe:Run()
        say("probe done; it is also saved for reading after /reload.")
    elseif command == "blizzard" then
        blizzardCommand(rest)
    elseif command == "allow" then
        report(engine:AllowModule(rest))
    elseif command == "profile" then
        profileCommand(rest)
    elseif command == "reset" then
        if rest == "" then
            report(engine:RequestResetProfile())
        else
            local name = findModule(rest)
            report(engine:ResetModule(name or rest), nil,
                engine:ModuleTitle(name or rest) .. " settings restored to defaults.")
        end
    else
        local module = engine:GetModuleByCommand(command)
        if not module then
            say("unknown command. Use /auro help.")
        else
            engine:RunModuleCommand(module, rest)
        end
    end
end

-- Commands that ran to the end are self-check evidence (Report.lua): the
-- command and its first word, such as "/auro report code" or "/auro bags sort".
local engineCommands = { allow = true, blizzard = true, bug = true, controls = true, cpu = true, db = true, debug = true,
    disable = true, enable = true, export = true, grid = true, help = true, import = true, layout = true,
    lock = true, logs = true, minimap = true, modules = true, options = true, positions = true, probe = true,
    profile = true, report = true, reset = true, unlock = true, version = true, welcome = true }

local moduleVerbs = {}
for word in ("on off enable disable show hide toggle open close sort reset lock unlock copy report list clear"
    .. " bind feeds find stop restock unit test scan sync export import history window status help stats"):gmatch("%S+") do
    moduleVerbs[word] = true
end

SLASH_AUROENGINE1 = "/auro"
SlashCmdList.AUROENGINE = function(message)
    run(message)
    local command, first = (message or ""):lower():match("^%s*(%S*)%s*([%w]*)")
    if not engine.Checks or not engine.ace then return end
    if command == "" then command = "options" end
    local isModule = not engineCommands[command] and engine:GetModuleByCommand(command)
    if engineCommands[command] or isModule then
        -- A module's next word can be a player's name (/auro nav <name>); only
        -- common verbs are kept for modules.
        -- The words of a bug note stay in the note.
        local keep = first ~= "" and #first <= 12 and command ~= "bug" and (not isModule or moduleVerbs[first])
        engine.Checks:Command("/auro " .. command .. (keep and (" " .. first) or ""))
    end
end
