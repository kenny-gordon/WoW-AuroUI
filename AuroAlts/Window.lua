-- The AuroAlts window (ALT-06): a character sidebar, view tabs, a banner for
-- the selected character and one sortable list. Built on first open, from
-- the engine's flat controls. Place, size, tab and character sort are kept
-- account-wide in the module's global store (view).
local addonName, alts = ...
local engine = AuroEngine
local UI, Skin = engine.UI, engine.Skin
local Data, List = alts.Data, AuroEngine.List

local WIDTH, HEIGHT, MIN_W, MIN_H, MAX_H = 1020, 600, 920, 480, 1000
local PAD, TITLE_H, SIDEBAR_W, TAB_H, BANNER_H, TOOLBAR_H, HINT_H = 12, 40, 220, 26, 62, 26, 18
local SEARCH_W, TAB_GAP = 150, 4
-- Content widens the window only this far (and never past three quarters of
-- the screen); beyond it the widest column gives way and its row tooltip has
-- the full text.
local MAX_AUTO_W, MAX_SIDEBAR_W = 1200, 260
-- Status colors from the shared skin.
local GREEN, YELLOW, RED, GREY = Skin:Hex("good"), Skin:Hex("caution"), Skin:Hex("bad"), Skin:Hex("dim")
local MAIL_WARN_DAYS = 3

local Window = { selected = "ALL" }
alts.Window = Window

Window.TABS = {
    { id = "overview", label = "Overview" },
    { id = "items", label = "Inventory" },
    { id = "currencies", label = "Currencies" },
    { id = "professions", label = "Professions" },
    { id = "cooldowns", label = "Cooldowns" },
    { id = "recipes", label = "Recipe items" },
    { id = "lockouts", label = "Lockouts" },
}
local TAB_IDS = {}
for _, tab in ipairs(Window.TABS) do TAB_IDS[tab.id] = true end
Window.CHAR_SORTS = {
    { value = "name", label = "Name" }, { value = "level", label = "Level" },
    { value = "gold", label = "Gold" }, { value = "seen", label = "Recent" },
}
local LOCATIONS = {
    { value = nil, label = "Everywhere" }, { value = "bags", label = "Bags only" }, { value = "bank", label = "Bank only" },
    { value = "equipped", label = "Worn only" }, { value = "mail", label = "Mail only" },
}
local DEFAULT_SORTS = {
    overview = { key = "name" }, currencies = { key = "name" }, items = { key = "name" },
    professions = { key = "name" }, recipes = { key = "learnable", desc = true }, lockouts = { key = "reset" },
    cooldowns = { key = "left" },
}
-- Columns whose natural order is largest first.
local DESCENDING = { level = true, gold = true, seen = true, free = true, quantity = true, total = true,
    bags = true, bank = true, equipped = true, mail = true, owners = true, skill = true, weekSort = true,
    learnable = true, held = true, rested = true, count = true }

local function copySorts()
    local sorts = {}
    for tab, sort in pairs(DEFAULT_SORTS) do sorts[tab] = { key = sort.key, desc = sort.desc } end
    return sorts
end

local state = { tab = "overview", sorts = copySorts(), location = 1, expanded = {}, learnableOnly = false }
Window.state = state

local function view() return alts.data and alts.data.view or {} end

local function muted() return Skin.colors.muted end

local function now() return time() end

-- Frames are built on first open, so a character that never opens the
-- window pays nothing for it.
local window, search, list, charList

function Window.RefreshSidebar() end
function Window.RefreshContent() end

local measurers = {}
local function measure(size, text)
    if not window then return 0 end
    return List.TextWidth(window, measurers, size, text)
end

-- Widens a button to its label and to the other labels it switches to.
local function fitButton(button, minWidth, others)
    local need = measure("label", button:GetText())
    for _, label in ipairs(others or {}) do need = math.max(need, measure("label", label)) end
    button:SetWidth(math.max(minWidth or 0, need + 16))
    return button:GetWidth()
end

-- The screen width in the window's own units.
local function screenWidth()
    local ok, width = pcall(function()
        return UIParent:GetWidth() * UIParent:GetEffectiveScale() / window:GetEffectiveScale()
    end)
    width = ok and engine.SafeNumber(width) or nil
    return width and width > 0 and math.floor(width) or 1400
end

-- A button that stays lit while on.
local function stateButton(parent, text, width, height, get, set)
    local button = UI.Button(parent, text, width, height, function(self)
        set(not get())
        self:Refresh()
    end)
    function button:Refresh()
        local on = get()
        Skin:Flat(self, on and "hover" or "control", on and "accent" or "border")
        Skin:Text(self.label, on and "accent" or "text")
    end
    button:Refresh()
    return button
end

local function line(tooltip, label, value) tooltip:AddDoubleLine(label, value, 0.8, 0.8, 0.8, 1, 1, 1) end

local function mutedLine(tooltip, text, wrap)
    local color = muted()
    tooltip:AddLine(text, color[1], color[2], color[3], wrap)
end

local function plural(n, one, many) return Data.Grouped(n) .. " " .. (n == 1 and one or many) end

local function duration(seconds)
    local days, hours = math.floor(seconds / Data.DAY), math.floor(seconds % Data.DAY / 3600)
    if days > 0 then return days .. "d " .. hours .. "h" end
    return hours .. "h " .. math.floor(seconds % 3600 / 60) .. "m"
end

local function daysLeft(timestamp)
    if not tonumber(timestamp) then return nil end
    return math.max(0, math.floor((timestamp - now()) / Data.DAY))
end

-- Names for one cell: two at most, then a count; the row tooltip has them all.
local function nameList(names)
    if #names <= 2 then return table.concat(names, ", ") end
    return names[1] .. ", " .. names[2] .. GREY .. " +" .. (#names - 2) .. " more|r"
end

local function count(n) return n > 0 and Data.Grouped(n) or (GREY .. "-|r") end

local function qualityName(item)
    local colors = rawget(_G, "ITEM_QUALITY_COLORS")
    local quality = type(colors) == "table" and colors[item.quality]
    return type(quality) == "table" and type(quality.hex) == "string" and (quality.hex .. item.name .. "|r") or item.name
end

local function itemLink(itemID)
    local _, link = Data.ItemInfo(itemID)
    if not engine.IsSecret(link) and type(link) == "string" then return link end
end

local function pressed(name)
    local check = rawget(_G, name)
    return type(check) == "function" and rawequal(Data.Call(check), true)
end

local function itemClick(item, mouse)
    if mouse ~= "LeftButton" or not item.itemID then return end
    local link = itemLink(item.itemID)
    if not link then return end
    local modified = rawget(_G, "IsModifiedClick")
    if pressed("IsShiftKeyDown") or (type(modified) == "function" and rawequal(Data.Call(modified, "CHATLINK"), true)) then
        Data.Call(rawget(_G, "ChatEdit_InsertLink"), link)
    elseif pressed("IsControlKeyDown") then
        Data.Call(rawget(_G, "DressUpItemLink"), link)
    end
end

local function itemTooltip(tooltip, item)
    -- Tooltip.lua lists every character for this window's rows.
    local owner = tooltip:GetOwner()
    if owner then owner.fullAltCounts = true end
    if item.itemID and tooltip.SetItemByID then
        tooltip:SetItemByID(item.itemID)
    else
        tooltip:SetText(item.plain or item.name or "", 1, 1, 1)
    end
end

local function breakdown(tooltip, entries, label)
    if not entries or #entries == 0 then return end
    tooltip:AddLine(" ")
    mutedLine(tooltip, label)
    for _, entry in ipairs(entries) do
        local r, g, b = Data.ClassColor(entry.class)
        tooltip:AddDoubleLine(Data.ShortName(entry.key), Data.Grouped(entry.amount), r, g, b, 1, 1, 1)
    end
end

function Window.Select(key)
    Window.selected = key
    Window.RefreshSidebar()
    Window.RefreshContent()
end

-- Views ------------------------------------------------------------------------------------------
-- Each returns rows, columns, a summary, the empty text and a hint.

local views = {}

local function restedText(char, live)
    local rested = Data.Rested(char, live)
    if not rested then return GREY .. "-|r" end
    if rested >= 150 then return GREEN .. "Full|r" end
    return string.format("%d%%", rested) .. (char.resting and (" " .. GREY .. "z|r") or "")
end

local function characterTooltip(tooltip, entry, char)
    tooltip:SetText(Data.ColoredName(entry.key, entry.class, true))
    line(tooltip, "Level", tostring(entry.level))
    local xp, xpMax = tonumber(char.xp) or 0, tonumber(char.xpMax) or 0
    if xpMax > 0 and not char.maxLevel then
        line(tooltip, "Experience", Data.Grouped(xp) .. " / " .. Data.Grouped(xpMax)
            .. string.format("  (%d%%)", math.floor(xp / xpMax * 100)))
    end
    local rested, fullIn = Data.Rested(char, entry.current)
    if rested then
        line(tooltip, "Rested", string.format("%d%%", rested) .. (char.resting and "  (resting)" or "")
            .. (fullIn > 0 and ("  full in " .. duration(fullIn)) or "  full"))
    end
    if char.zone then
        line(tooltip, "Location", char.zone .. (char.subzone and char.subzone ~= char.zone and (", " .. char.subzone) or ""))
    end
    if char.bind then line(tooltip, "Hearthstone", char.bind) end
    line(tooltip, "Gold", Data.Money(entry.gold))
    line(tooltip, "Last 7 days", Data.MoneyDelta(Data.GoldDelta(char, 7)))
    line(tooltip, "Last 30 days", Data.MoneyDelta(Data.GoldDelta(char, 30)))
    if type(char.bagSlots) == "table" and tonumber(char.bagSlots.total) then
        line(tooltip, "Bag slots", (entry.lowBags and RED or "") .. entry.free .. " free of " .. char.bagSlots.total
            .. (entry.lowBags and "|r" or ""))
    end
    line(tooltip, "Bank recorded", char.bankSeen and Data.TimeAgo(char.bankSeen) or (next(char.bank) and "Yes" or "Not yet"))
    line(tooltip, "Mailbox", char.mailSeen and Data.TimeAgo(char.mailSeen) or (next(char.mail) and "Mail sent here" or "Not yet"))
    local days = daysLeft(char.mailExpires)
    if days then
        local warn = days <= MAIL_WARN_DAYS
        line(tooltip, "Mail expires", (warn and RED or "") .. "in " .. days .. " days" .. (warn and "|r" or ""))
    end
    if (tonumber(char.mailMoney) or 0) > 0 then line(tooltip, "Gold in mail", Data.Money(char.mailMoney)) end
    line(tooltip, "Last seen", entry.current and "Online" or Data.TimeAgo(char.lastSeen))
    local profs = {}
    for name, prof in pairs(char.professions) do profs[#profs + 1] = { name = name, prof = prof } end
    table.sort(profs, function(a, b) return a.name < b.name end)
    if #profs > 0 then tooltip:AddLine(" ") end
    for _, pair in ipairs(profs) do
        local prof = pair.prof
        tooltip:AddDoubleLine(pair.name, (tonumber(prof.max) or 0) > 0 and (prof.skill .. " / " .. prof.max) or "",
            1, 0.82, 0, 1, 1, 1)
    end
    if #entry.unrecorded > 0 then
        mutedLine(tooltip, "Recipes not recorded yet: open " .. table.concat(entry.unrecorded, ", ")
            .. " once on this character.", true)
    end
    tooltip:AddLine(" ")
    mutedLine(tooltip, "Click to view this character.")
end

views.overview = function()
    local current = alts.CurrentKey()
    local entries = Data.Roster(alts.data, state.search, state.sorts.overview, current)
    local rows = {}
    for _, entry in ipairs(entries) do
        local char = entry.data
        -- Main professions only, to keep the column narrow; secondary ones
        -- show when there is nothing else, and the tooltip lists them all.
        local profs = entry.primary or (entry.professions ~= "" and (GREY .. entry.professions .. "|r"))
            or (GREY .. "None recorded|r")
        if #entry.unrecorded > 0 then profs = YELLOW .. "!|r " .. profs end
        rows[#rows + 1] = {
            key = entry.key, selected = entry.key == Window.selected,
            cells = {
                (entry.hidden and (GREY .. entry.key .. " (hidden)|r") or Data.ColoredName(entry.key, entry.class, true))
                    .. (entry.current and ("  " .. GREY .. "(current)|r") or "")
                    .. (entry.lowBags and ("  " .. RED .. "bags|r") or ""),
                tostring(entry.level), restedText(char, entry.current), Data.MoneyShort(entry.gold),
                Data.MoneyDelta(entry.week), profs, entry.location ~= "" and entry.location or (GREY .. "-|r"),
                entry.current and "Online" or Data.TimeAgo(char.lastSeen),
            },
            roles = { nil, nil, nil, nil, nil, "muted", "muted" },
            onClick = function(item, mouse)
                if mouse == "LeftButton" then Window.Select(item.key ~= Window.selected and item.key or "ALL") end
            end,
            tooltip = function(tooltip) characterTooltip(tooltip, entry, char) end,
        }
    end
    local columns = {
        { label = "Character", sortKey = "name" },
        { label = "Level", width = 36, align = "RIGHT", sortKey = "level" },
        { label = "Rested", width = 50, align = "RIGHT", sortKey = "rested" },
        { label = "Gold", width = 80, align = "RIGHT", sortKey = "gold" },
        { label = "7 days", width = 56, align = "RIGHT", sortKey = "weekSort" },
        { label = "Professions", width = 130 },
        { label = "Location", width = 104, sortKey = "location" },
        { label = "Last seen", width = 60, align = "RIGHT", sortKey = "seen" },
    }
    return rows, columns, plural(#entries, "character", "characters"),
        state.search and "No characters match this search." or "No characters recorded yet.",
        "Click a character to view it. Rested is estimated for offline characters (z = logged out resting). "
            .. "! = recipes to record."
end

views.currencies = function(scope, isAll)
    local entries = Data.Currencies(scope, state.search, state.sorts.currencies)
    local rows = {}
    for _, entry in ipairs(entries) do
        rows[#rows + 1] = {
            icon = entry.icon or 134400,
            cells = isAll and { entry.name, tostring(entry.owners or 1), Data.Grouped(entry.quantity) }
                or { entry.name, Data.Grouped(entry.quantity) },
            roles = isAll and { nil, "muted" } or nil,
            tooltip = function(tooltip)
                tooltip:SetText(entry.name, 1, 0.82, 0)
                line(tooltip, isAll and "Account total" or "Amount", Data.Grouped(entry.quantity))
                if isAll then breakdown(tooltip, entry.breakdown, "Held by") end
            end,
        }
    end
    local columns = { { label = "Currency", sortKey = "name" } }
    if isAll then columns[#columns + 1] = { label = "Characters", width = 74, align = "RIGHT", sortKey = "owners" } end
    columns[#columns + 1] = { label = "Amount", width = 100, align = "RIGHT", sortKey = "quantity" }
    return rows, columns, plural(#entries, "currency", "currencies"),
        state.search and "No currencies match this search."
            or "No currencies recorded. They update when you log in on the character.",
        isAll and "Hover a currency to see who holds it." or ""
end

views.items = function(scope, isAll)
    local where = LOCATIONS[state.location].value
    local entries = Data.Items(scope, state.search, state.sorts.items, where)
    local rows, units = {}, 0
    for _, entry in ipairs(entries) do
        units = units + entry.total
        local cells = { qualityName(entry), count(entry.bags), count(entry.bank), count(entry.equipped),
            count(entry.mail), Data.Grouped(entry.total) }
        if isAll then table.insert(cells, 2, tostring(entry.owners or 1)) end
        rows[#rows + 1] = {
            icon = entry.icon or 134400, itemID = entry.itemID, plain = entry.name, cells = cells,
            roles = isAll and { nil, "muted", "muted", "muted", "muted", "muted" }
                or { nil, "muted", "muted", "muted", "muted" },
            onClick = itemClick, tooltip = itemTooltip,
        }
    end
    local columns = {
        { label = "Item", sortKey = "name" },
        { label = "Bags", width = 54, align = "RIGHT", sortKey = "bags" },
        { label = "Bank", width = 54, align = "RIGHT", sortKey = "bank" },
        { label = "Worn", width = 44, align = "RIGHT", sortKey = "equipped" },
        { label = "Mail", width = 44, align = "RIGHT", sortKey = "mail" },
        { label = "Total", width = 60, align = "RIGHT", sortKey = "total" },
    }
    if isAll then table.insert(columns, 2, { label = "Characters", width = 70, align = "RIGHT", sortKey = "owners" }) end
    local summary = plural(#entries, "item", "different items") .. ", " .. Data.Grouped(units) .. " in total"
    if not isAll then
        local char = scope[1].data
        summary = summary .. "  ·  bank " .. (char.bankSeen and Data.TimeAgo(char.bankSeen)
            or (next(char.bank) and "recorded" or "not recorded yet"))
            .. "  ·  mail " .. (char.mailSeen and Data.TimeAgo(char.mailSeen) or "not checked yet")
    end
    local empty = state.search and "No items match this search."
        or (where == "bank" and "No bank items recorded. Open the bank on a character to record it.")
        or (where == "mail" and "No mail recorded. Open a mailbox on a character to record it.")
        or "No items recorded yet."
    return rows, columns, summary, empty, "Shift-click an item to link it in chat. Ctrl-click to preview it."
end

-- Stock that counts for crafting in this view: the character's own, or the account's.
local function makesText(recipe, holdings, key)
    local makes, missing = Data.Materials(recipe, holdings, key)
    if not makes then return "" end
    if makes > 0 then return GREEN .. "Can make " .. makes .. "|r" end
    return GREY .. "Missing " .. #missing .. (#missing == 1 and " material" or " materials") .. "|r"
end

local function recipeTooltip(tooltip, item, holdings, key)
    itemTooltip(tooltip, item)
    local reagents = item.recipe.reagents
    if type(reagents) ~= "table" or #reagents == 0 then return end
    tooltip:AddLine(" ")
    mutedLine(tooltip, key and ("Materials (" .. Data.ShortName(key) .. " / account)") or "Materials (account)")
    for _, reagent in ipairs(reagents) do
        local held = reagent.itemID and holdings[reagent.itemID]
        local own = held and (key and (held.chars[key] or 0) or held.total) or 0
        local total = held and held.total or 0
        local color = own >= reagent.count and GREEN or (total >= reagent.count and YELLOW or RED)
        local counts = key and (own .. " / " .. total) or tostring(total)
        tooltip:AddDoubleLine(reagent.count .. " x " .. Data.ReagentName(reagent), color .. counts .. "|r", 1, 1, 1, 1, 1, 1)
    end
    if key then mutedLine(tooltip, "Yellow: enough on the account but not on this character.", true) end
end

local OPEN_ONCE = "  " .. YELLOW .. "(open once to record)|r"

local function skillText(entry)
    if entry.max > 0 then return entry.skill .. " / " .. entry.max end
    return entry.skill > 0 and tostring(entry.skill) or ""
end

local function skillBar(entry, column)
    return entry.max > 0 and { column = column, value = entry.skill / entry.max } or nil
end

local function coloredNames(people)
    local names = {}
    for i, person in ipairs(people) do names[i] = Data.ColoredName(person.key or person.owner, person.class) end
    return names
end

-- Every character: each profession once. Opened, it lists its characters
-- with their skill, then its recipes, each once with who knows it.
local function accountProfessions(scope)
    local entries = Data.ProfessionSummary(scope, state.search, state.sorts.professions)
    local holdings = Data.Holdings(alts.data)
    local rows, ids, allOpen, recipes = {}, {}, true, 0
    for _, entry in ipairs(entries) do
        ids[entry.id] = true
        local open = state.search ~= nil or state.expanded[entry.id] == true
        allOpen = allOpen and open
        recipes = recipes + #entry.recipes
        local several = #entry.members > 1
        local label = (open and "-  " or "+  ") .. entry.name
        if entry.unrecorded > 0 then
            label = label .. (several and ("  " .. YELLOW .. "(" .. entry.unrecorded .. " to record)|r") or OPEN_ONCE)
        end
        rows[#rows + 1] = {
            icon = entry.icon or 134400, header = true, roles = { "accent" },
            cells = { label, nameList(coloredNames(entry.members)), skillText(entry) }, bar = skillBar(entry, 3),
            onClick = function(_, mouse)
                if mouse ~= "LeftButton" then return end
                state.expanded[entry.id] = not open
                Window.RefreshContent(true)
            end,
            tooltip = function(tooltip)
                tooltip:SetText(entry.name, 1, 0.82, 0)
                for _, member in ipairs(entry.members) do
                    local r, g, b = Data.ClassColor(member.class)
                    tooltip:AddDoubleLine(Data.ShortName(member.owner), skillText(member)
                        .. (member.unrecorded and ("  " .. YELLOW .. "not recorded|r") or ""), r, g, b, 1, 1, 1)
                end
                if not entry.gathering then line(tooltip, "Different recipes", tostring(#entry.recipes)) end
                if entry.name == Data.UNSORTED then
                    mutedLine(tooltip, "Recorded before the profession name could be read. Open each profession once "
                        .. "to sort them.", true)
                elseif entry.unrecorded > 0 then
                    mutedLine(tooltip, "Not recorded: open this profession once on that character.", true)
                end
                tooltip:AddLine(" ")
                mutedLine(tooltip, open and "Click to collapse." or "Click to expand.")
            end,
        }
        -- One character is already on the profession's own row; a search for a
        -- recipe goes straight to the recipes.
        if open and several and entry.nameMatches then
            for _, member in ipairs(entry.members) do
                rows[#rows + 1] = {
                    indent = 1, bar = skillBar(member, 3),
                    cells = { Data.ColoredName(member.owner, member.class) .. (member.unrecorded and OPEN_ONCE or ""),
                        "", skillText(member) },
                    onClick = function(_, mouse)
                        if mouse == "LeftButton" then Window.Select(member.owner) end
                    end,
                    tooltip = function(tooltip)
                        tooltip:SetText(Data.ColoredName(member.owner, member.class, true))
                        line(tooltip, entry.name, skillText(member))
                        if not entry.gathering then line(tooltip, "Recipes recorded", tostring(member.known)) end
                        mutedLine(tooltip, "Click to view this character's professions.")
                    end,
                }
            end
        end
        for _, known in ipairs(open and entry.recipes or {}) do
            local recipe = known.recipe
            rows[#rows + 1] = {
                icon = recipe.icon or 134400, indent = 1, itemID = recipe.itemID, plain = recipe.name, recipe = recipe,
                cells = { recipe.name, nameList(coloredNames(known.knownBy)), makesText(recipe, holdings) },
                onClick = itemClick,
                tooltip = function(tooltip, item)
                    recipeTooltip(tooltip, item, holdings)
                    tooltip:AddLine(" ")
                    tooltip:AddLine("Known by: " .. table.concat(coloredNames(known.knownBy), ", "), 1, 1, 1, true)
                end,
            }
        end
    end
    state.groupIds, state.allExpanded = ids, allOpen and next(ids) ~= nil
    return rows, {
        { label = "Profession / recipe", sortKey = "name" },
        { label = "Characters", width = 180 },
        { label = "Best skill / materials", width = 130, align = "RIGHT", sortKey = "skill" },
    }, plural(#entries, "profession", "professions") .. ", " .. plural(recipes, "recipe", "recipes"),
        state.search and "No professions or recipes match this search."
            or "No professions recorded. Open a profession window on the character to record its recipes.",
        "Materials count everything on the account. Select a character to count only theirs."
end

views.professions = function(scope, isAll)
    if isAll then return accountProfessions(scope) end
    local groups = Data.Professions(scope, state.search, state.sorts.professions)
    local holdings = Data.Holdings(alts.data)
    local rows, ids, allOpen, recipes = {}, {}, true, 0
    for _, group in ipairs(groups) do
        ids[group.id] = true
        local open = state.expanded[group.id]
        if open == nil then open = true end
        if state.search then open = true end
        allOpen = allOpen and open
        recipes = recipes + group.known
        local skill = skillText(group)
        local label = group.name
        if group.known == 0 and not group.gathering and group.name ~= Data.UNSORTED then
            label = label .. OPEN_ONCE
        end
        local cells = { (open and "-  " or "+  ") .. label, skill }
        rows[#rows + 1] = {
            icon = group.icon or 134400, header = true, cells = cells, roles = { "accent" },
            bar = skillBar(group, 2),
            onClick = function(_, mouse)
                if mouse ~= "LeftButton" then return end
                state.expanded[group.id] = not open
                Window.RefreshContent(true)
            end,
            tooltip = function(tooltip)
                tooltip:SetText(group.name, 1, 0.82, 0)
                if skill ~= "" then line(tooltip, "Skill", skill) end
                if not group.gathering then line(tooltip, "Recipes recorded", tostring(group.known)) end
                if group.name == Data.UNSORTED then
                    mutedLine(tooltip, "Recorded before the profession name could be read. Open each profession once "
                        .. "to sort them.", true)
                elseif group.known == 0 and not group.gathering then
                    mutedLine(tooltip, "Open this profession on the character to record its recipes.", true)
                end
                tooltip:AddLine(" ")
                mutedLine(tooltip, open and "Click to collapse." or "Click to expand.")
            end,
        }
        if open then
            local key = group.owner
            for _, recipe in ipairs(group.recipes) do
                rows[#rows + 1] = {
                    icon = recipe.icon or 134400, indent = 1, itemID = recipe.itemID, plain = recipe.name,
                    cells = { recipe.name, makesText(recipe, holdings, key) }, recipe = recipe, onClick = itemClick,
                    tooltip = function(tooltip, item) recipeTooltip(tooltip, item, holdings, key) end,
                }
            end
        end
    end
    state.groupIds, state.allExpanded = ids, allOpen and next(ids) ~= nil
    local columns = {
        { label = "Profession / recipe", sortKey = "name" },
        { label = "Skill / materials", width = 130, align = "RIGHT", sortKey = "skill" },
    }
    return rows, columns, plural(#groups, "profession", "professions") .. ", " .. plural(recipes, "recipe", "recipes"),
        state.search and "No professions or recipes match this search."
            or "No professions recorded. Open a profession window on the character to record its recipes.",
        "Materials count this character's bags, bank and mail. Hover a recipe for the full list."
end

local function learnersCell(entry)
    local can, need, known = {}, 0, 0
    for _, learner in ipairs(entry.learners) do
        if learner.status == "learn" then
            can[#can + 1] = Data.ColoredName(learner.key, learner.class)
        elseif learner.status == "skill" then
            need = need + 1
        else
            known = known + 1
        end
    end
    if #can > 0 then return nameList(can) end
    if need > 0 then return YELLOW .. "Needs more skill|r" end
    if known > 0 then return GREY .. "Already known|r" end
    return GREY .. "No one has " .. entry.profession .. "|r"
end

views.recipes = function()
    local entries = Data.RecipeItems(alts.data, state.search, state.sorts.recipes, alts.CurrentKey(), state.learnableOnly)
    local rows, ready = {}, 0
    for _, entry in ipairs(entries) do
        local holders = {}
        for key, amount in pairs(entry.holders) do
            local char = alts.data.chars[key]
            holders[#holders + 1] = Data.ColoredName(key, char and char.class) .. (amount > 1 and (" x" .. amount) or "")
        end
        table.sort(holders)
        if entry.learnable > 0 then ready = ready + 1 end
        rows[#rows + 1] = {
            icon = entry.icon or 134400, itemID = entry.itemID, plain = entry.name,
            cells = { qualityName(entry), entry.profession, entry.skill > 0 and tostring(entry.skill) or "-",
                nameList(holders), learnersCell(entry) },
            roles = { nil, "muted", "muted" },
            onClick = itemClick, tooltip = itemTooltip,
        }
    end
    local columns = {
        { label = "Recipe", sortKey = "name" },
        { label = "Profession", width = 100, sortKey = "profession" },
        { label = "Skill", width = 40, align = "RIGHT", sortKey = "skill" },
        { label = "Held by", width = 120, sortKey = "held" },
        { label = "Can learn now", width = 140, sortKey = "learnable" },
    }
    return rows, columns, plural(#entries, "recipe", "recipes") .. " held on the account, " .. ready .. " learnable now",
        state.search and "No recipes match this search."
            or (state.learnableOnly and "No held recipe can be learned by any character right now.")
            or "No recipe items in any character's bags, bank or mail.",
        "Recipes in bags, bank and mail across the account. Hover one to see every character's status; "
            .. "mail it to whoever can learn it."
end

local function resetText(seconds)
    if seconds <= 0 then return GREY .. "Reset|r" end
    return duration(seconds)
end

views.lockouts = function(scope, isAll)
    local entries = Data.Lockouts(scope, state.search, state.sorts.lockouts)
    local rows = {}
    for _, entry in ipairs(entries) do
        local saved = {}
        for _, s in ipairs(entry.saved) do
            saved[#saved + 1] = Data.ColoredName(s.key, s.class)
                .. (s.encounters > 0 and (" " .. GREY .. s.progress .. "/" .. s.encounters .. "|r") or "")
        end
        local free = {}
        for _, c in ipairs(entry.free) do free[#free + 1] = Data.ColoredName(c.key, c.class) end
        local cells = { entry.name .. (entry.difficulty and (" " .. GREY .. "(" .. entry.difficulty .. ")|r") or ""),
            nameList(saved), resetText(entry.reset) }
        if isAll then table.insert(cells, 3, #free > 0 and nameList(free) or (GREY .. "-|r")) end
        rows[#rows + 1] = {
            cells = cells,
            tooltip = function(tooltip)
                tooltip:SetText(entry.name, 1, 0.82, 0)
                if entry.difficulty then tooltip:AddLine(entry.difficulty, 1, 1, 1) end
                line(tooltip, "Resets in", resetText(entry.reset))
                tooltip:AddLine(" ")
                mutedLine(tooltip, "Saved")
                for _, s in ipairs(entry.saved) do
                    local r, g, b = Data.ClassColor(s.class)
                    tooltip:AddDoubleLine(Data.ShortName(s.key),
                        s.encounters > 0 and (s.progress .. " / " .. s.encounters .. " bosses") or "Saved", r, g, b, 1, 1, 1)
                end
                if #entry.free > 0 then
                    tooltip:AddLine(" ")
                    mutedLine(tooltip, "Free this reset (at the level cap)")
                    for _, c in ipairs(entry.free) do
                        local r, g, b = Data.ClassColor(c.class)
                        tooltip:AddLine(Data.ShortName(c.key), r, g, b)
                    end
                end
            end,
        }
    end
    local columns = {
        { label = "Instance", sortKey = "name" },
        { label = "Saved", width = 200, sortKey = "count" },
        { label = "Resets in", width = 80, align = "RIGHT", sortKey = "reset" },
    }
    if isAll then table.insert(columns, 3, { label = "Free (raids)", width = 150 }) end
    return rows, columns, plural(#entries, "lockout", "lockouts"),
        state.search and "No lockouts match this search."
            or "No active lockouts. Lockouts are recorded when you log in on a character and after boss kills.",
        "Free lists characters at the level cap who are not saved to that raid this reset."
end
views.cooldowns = function(scope)
    local entries = Data.Cooldowns(scope, state.search, state.sorts.cooldowns)
    local rows, ready = {}, 0
    for _, entry in ipairs(entries) do
        if entry.left <= 0 then ready = ready + 1 end
        rows[#rows + 1] = {
            cells = { entry.name, Data.ColoredName(entry.key, entry.class), entry.profession,
                entry.left <= 0 and ("|cff40d060Ready|r") or duration(entry.left) },
            tooltip = function(tooltip)
                tooltip:SetText(entry.name, 1, 0.82, 0)
                line(tooltip, "Character", Data.ShortName(entry.key))
                line(tooltip, "Profession", entry.profession)
                line(tooltip, "Ready", entry.left <= 0 and "Now" or date("%Y-%m-%d %H:%M", entry.readyAt))
            end,
        }
    end
    local columns = {
        { label = "Cooldown", sortKey = "name" },
        { label = "Character", width = 150, sortKey = "character" },
        { label = "Profession", width = 120, sortKey = "profession" },
        { label = "Ready in", width = 90, align = "RIGHT", sortKey = "left" },
    }
    return rows, columns, plural(#entries, "cooldown", "cooldowns") .. ", " .. ready .. " ready",
        state.search and "No cooldowns match this search."
            or "No profession cooldowns recorded. Open a profession with a cooldown (a transmute, Mooncloth) on "
                .. "each character once.",
        "Recorded when a profession window opens; times count down from there."
end
Window.views = views

-- Building ---------------------------------------------------------------------------------------

local function charSortLabel()
    local current = view().charSort or "name"
    for _, choice in ipairs(Window.CHAR_SORTS) do
        if choice.value == current then return "Sort: " .. choice.label end
    end
    return "Sort: Name"
end

local function saveSize()
    local saved = view()
    saved.w, saved.h = math.floor(window:GetWidth() + 0.5), math.floor(window:GetHeight() + 0.5)
end

-- The saved size and place, clamped to what the screen allows.
local function applyView()
    local saved = view()
    local w, h = engine.SafeNumber(saved.w), engine.SafeNumber(saved.h)
    if w and h then
        window:SetSize(math.max(MIN_W, math.min(screenWidth(), w)), math.max(MIN_H, math.min(MAX_H, h)))
    end
    UI.RememberPosition(window, saved)
end
Window.ApplyView = function() if window then applyView() end end

local function build()
    if window then return end
    window = CreateFrame("Frame", "AuroAltsFrame", UIParent)
    Window.frame = window
    engine.Appearance:SetOwner(window, addonName)
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER")
    window:SetFrameStrata("HIGH")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetResizable(true)
    if window.SetResizeBounds then window:SetResizeBounds(MIN_W, MIN_H, math.max(MIN_W, screenWidth()), MAX_H) end
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    Skin:Flat(window, "window", "border")
    Skin:Shadow(window)
    window:Hide()
    engine.Pixel:RegisterWindow(window)
    local special = rawget(_G, "UISpecialFrames")
    if type(special) == "table" then special[#special + 1] = "AuroAltsFrame" end

    local title, close = UI.TitleBar(window, "Alts", { left = PAD + 2, top = 12 })
    local subtitle = UI.Text(window, "Your characters", "body", "muted")
    subtitle:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 8, 0)
    local options = UI.Button(window, "Settings", 76, 22, function() engine:ToggleOptions(true) end)
    fitButton(options, 76)
    options:SetPoint("RIGHT", close, "LEFT", -6, 0)
    UI.Tooltip(options, "AuroUI settings", "Alts' minimap button and item tooltip options are under Interface.")
    window.grip = UI.ResizeGrip(window, saveSize)

    -- Sidebar: characters.
    local sidebar = CreateFrame("Frame", nil, window)
    sidebar:SetPoint("TOPLEFT", PAD, -TITLE_H)
    sidebar:SetPoint("BOTTOMLEFT", PAD, PAD)
    sidebar:SetWidth(SIDEBAR_W)
    Skin:Flat(sidebar, "panel", "border")
    local sideTitle = UI.Text(sidebar, "Characters", "small", "muted")
    sideTitle:SetPoint("TOPLEFT", 10, -12)

    local charSort = UI.Button(sidebar, charSortLabel(), 96, 20, function(self)
        local saved, at = view(), 1
        for i, choice in ipairs(Window.CHAR_SORTS) do
            if choice.value == (saved.charSort or "name") then at = i end
        end
        saved.charSort = Window.CHAR_SORTS[at % #Window.CHAR_SORTS + 1].value
        self:SetText(charSortLabel())
        Window.RefreshSidebar()
    end)
    charSort:SetPoint("TOPRIGHT", -6, -6)
    local sortLabels = {}
    for i, choice in ipairs(Window.CHAR_SORTS) do sortLabels[i] = "Sort: " .. choice.label end
    fitButton(charSort, 96, sortLabels)
    UI.Tooltip(charSort, "Sort characters",
        "Cycles between name (current character first), level, gold and most recently played.")
    window.charSort = charSort

    local footer = CreateFrame("Frame", nil, sidebar)
    footer:SetPoint("BOTTOMLEFT")
    footer:SetPoint("BOTTOMRIGHT")
    footer:SetHeight(46)
    local footerRule = footer:CreateTexture(nil, "ARTWORK")
    footerRule:SetPoint("TOPLEFT", 1, 0)
    footerRule:SetPoint("TOPRIGHT", -1, 0)
    footerRule:SetHeight(engine.Pixel:Px(1, window))
    Skin:Texture(footerRule, "line")
    local totalLabel = UI.Text(footer, "Account gold", "small", "muted")
    totalLabel:SetPoint("TOPLEFT", 10, -8)
    local totalGold = UI.Text(footer, "", "label")
    totalGold:SetPoint("BOTTOMLEFT", 10, 8)
    totalGold:SetPoint("BOTTOMRIGHT", -10, 8)
    totalGold:SetWordWrap(false)
    window.totalGold = totalGold

    charList = List.Create(sidebar, {
        rowHeight = 38,
        empty = "No characters yet. Log in on a character to record it.",
        build = function(row)
            row.name = UI.Text(row, "", "label")
            row.name:SetWordWrap(false)
            row.sub = UI.Text(row, "", "small", "muted")
            row.sub:SetPoint("BOTTOMLEFT", 10, 6)
            row.sub:SetPoint("BOTTOMRIGHT", -10, 6)
            row.sub:SetWordWrap(false)
            row.gold = UI.Text(row, "", "small")
            row.gold:SetPoint("TOPRIGHT", -10, -6)
            row.gold:SetJustifyH("RIGHT")
            row.name:SetPoint("TOPLEFT", 10, -5)
            row.name:SetPoint("RIGHT", row.gold, "LEFT", -6, 0)
        end,
        fill = function(row, item)
            row.key = item.key
            row.name:SetText(item.title)
            row.sub:SetText(item.sub)
            row.gold:SetText(item.gold or "")
        end,
    })
    charList.frame:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 1, -32)
    charList.frame:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", -1, 48)
    Window.charList = charList

    -- The main column: tabs, search, banner, toolbar and the list.
    local main = CreateFrame("Frame", nil, window)
    main:SetPoint("TOPLEFT", PAD + SIDEBAR_W + PAD, -TITLE_H)
    main:SetPoint("BOTTOMRIGHT", -PAD, PAD)

    local tabs, tabsRight = {}, 0
    local function paintTab(tab)
        local active = state.tab == tab.id
        Skin:Text(tab.label, active and "accent" or "text")
        Skin:Flat(tab, active and "hover" or "control", active and "accent" or "border")
    end
    for i, spec in ipairs(Window.TABS) do
        local tab = UI.Button(main, spec.label, 72, TAB_H, function() Window.SelectTab(spec.id) end)
        tab.id = spec.id
        fitButton(tab, 72)
        tab:SetPoint("TOPLEFT", tabsRight, 0)
        tabsRight = tabsRight + tab:GetWidth() + TAB_GAP
        tab.Refresh = paintTab
        tabs[i] = tab
    end
    window.tabs = tabs

    search = UI.SearchBox(main, SEARCH_W, TAB_H, "Search this view")
    search:SetPoint("TOPRIGHT")
    search:HookScript("OnTextChanged", function(self)
        local text = self:GetText()
        state.search = text ~= "" and text:lower() or nil
        Window.RefreshContent()
    end)
    search:SetScript("OnEscapePressed", function(self)
        if self:GetText() ~= "" then self:SetText("") end
        self:ClearFocus()
    end)
    window.search = search

    local banner = CreateFrame("Frame", nil, main)
    banner:SetPoint("TOPLEFT", 0, -(TAB_H + 8))
    banner:SetPoint("TOPRIGHT", 0, -(TAB_H + 8))
    banner:SetHeight(BANNER_H)
    Skin:Flat(banner, "panel", "border")
    local bannerName = UI.Text(banner, "", "heading")
    bannerName:SetPoint("TOPLEFT", 12, -9)
    bannerName:SetWordWrap(false)
    -- Two short detail lines rather than one that runs out of room.
    local bannerMeta = UI.Text(banner, "", "small", "muted")
    bannerMeta:SetPoint("TOPLEFT", bannerName, "BOTTOMLEFT", 0, -5)
    bannerMeta:SetWordWrap(false)
    local bannerMeta2 = UI.Text(banner, "", "small", "muted")
    bannerMeta2:SetPoint("TOPLEFT", bannerMeta, "BOTTOMLEFT", 0, -3)
    bannerMeta2:SetWordWrap(false)
    local bannerGold = UI.Text(banner, "", "label")
    bannerGold:SetJustifyH("RIGHT")
    window.bannerName, window.bannerMeta, window.bannerMeta2, window.bannerGold =
        bannerName, bannerMeta, bannerMeta2, bannerGold

    local forget = UI.ConfirmButton(banner, "Forget", 90, 22, function()
        if Window.selected ~= "ALL" then alts.Forget(Window.selected) end
    end)
    fitButton(forget, 90, { "Click again to confirm" })
    UI.Tooltip(forget, "Forget this character", "Deletes this character's saved bags, bank, currencies and recipes "
        .. "from AuroAlts. Logging in on it records it again. Click twice to confirm.")
    local hide = UI.Button(banner, "Hide", 70, 22, function()
        if Window.selected ~= "ALL" then alts.ToggleHidden(Window.selected) end
    end)
    fitButton(hide, 60, { "Unhide" })
    hide:SetPoint("RIGHT", -12, 0)
    UI.Tooltip(hide, "Hide or show this character", "Hidden characters stay in the sidebar but leave account totals, "
        .. "the All characters views and item tooltips. Useful for bank alts and retired characters.")
    window.forget, window.hide = forget, hide
    local function anchorGold()
        forget:ClearAllPoints()
        if hide:IsShown() then forget:SetPoint("RIGHT", hide, "LEFT", -6, 0) else forget:SetPoint("RIGHT", -12, 0) end
        local anchor = (forget:IsShown() and forget) or (hide:IsShown() and hide) or nil
        bannerGold:ClearAllPoints()
        if anchor then bannerGold:SetPoint("RIGHT", anchor, "LEFT", -12, 0) else bannerGold:SetPoint("RIGHT", -12, 0) end
    end
    anchorGold()
    bannerName:SetPoint("RIGHT", bannerGold, "LEFT", -12, 0)
    bannerMeta:SetPoint("RIGHT", bannerGold, "LEFT", -12, 0)
    bannerMeta2:SetPoint("RIGHT", bannerGold, "LEFT", -12, 0)

    local toolbar = CreateFrame("Frame", nil, main)
    toolbar:SetPoint("TOPLEFT", banner, "BOTTOMLEFT", 0, -6)
    toolbar:SetPoint("TOPRIGHT", banner, "BOTTOMRIGHT", 0, -6)
    toolbar:SetHeight(TOOLBAR_H)
    local status = UI.Text(toolbar, "", "body", "muted")
    status:SetWordWrap(false)
    window.status = status

    local location = UI.Button(toolbar, LOCATIONS[1].label, 120, 22, function(self)
        state.location = state.location % #LOCATIONS + 1
        self:SetText(LOCATIONS[state.location].label)
        Window.RefreshContent()
    end)
    local locationLabels = {}
    for i, choice in ipairs(LOCATIONS) do locationLabels[i] = choice.label end
    fitButton(location, 120, locationLabels)
    location:SetPoint("RIGHT")
    UI.Tooltip(location, "Where to count", "Items from everywhere together, or from bags, bank, worn gear or mail only.")

    local learnable = stateButton(toolbar, "Can learn only", 120, 22,
        function() return state.learnableOnly end,
        function(value)
            state.learnableOnly = value
            Window.RefreshContent()
        end)
    fitButton(learnable, 120)
    learnable:SetPoint("RIGHT")
    UI.Tooltip(learnable, "Can learn only", "Only recipes that at least one character can learn now.")

    local expandAll = UI.Button(toolbar, "Expand all", 120, 22, function()
        local collapse = state.allExpanded
        for id in pairs(state.groupIds or {}) do state.expanded[id] = not collapse end
        Window.RefreshContent()
    end)
    fitButton(expandAll, 120, { "Collapse all" })
    expandAll:SetPoint("RIGHT")
    window.location, window.learnable, window.expandAll = location, learnable, expandAll

    local hint = UI.Text(main, "", "small", "muted")
    hint:SetPoint("BOTTOMLEFT", 2, 0)
    hint:SetPoint("BOTTOMRIGHT", -20, 0)
    hint:SetHeight(HINT_H - 4)
    hint:SetWordWrap(false)
    window.hint = hint

    local listPanel = CreateFrame("Frame", nil, main)
    listPanel:SetPoint("TOPLEFT", 0, -(TAB_H + 8 + BANNER_H + 6 + TOOLBAR_H + 6))
    listPanel:SetPoint("BOTTOMRIGHT", 0, HINT_H)
    Skin:Flat(listPanel, "panel", "border")
    list = List.Create(listPanel, {
        rowHeight = 24, header = true,
        onSort = function(key) Window.SortBy(key) end,
    })
    list.frame:SetPoint("TOPLEFT", listPanel, "TOPLEFT", 1, -4)
    list.frame:SetPoint("BOTTOMRIGHT", listPanel, "BOTTOMRIGHT", -3, 4)
    Window.list = list

    -- The second line of a sidebar entry: level and last seen, or the most urgent warning.
    local function characterSub(key, char, current)
        local days = tonumber(char.mailExpires) and math.floor((char.mailExpires - now()) / Data.DAY)
        if days and days <= MAIL_WARN_DAYS then return RED .. "Mail expires in " .. math.max(0, days) .. "d|r" end
        local slots = char.bagSlots
        local free = type(slots) == "table" and tonumber(slots.total) and tonumber(slots.used)
            and (slots.total - slots.used) or nil
        if free and free <= Data.LOW_BAG_SLOTS then return RED .. "Bags nearly full (" .. free .. " free)|r" end
        return "Level " .. (char.level or "?") .. "  ·  " .. (key == current and "Online" or Data.TimeAgo(char.lastSeen))
    end

    function Window.RefreshSidebar()
        if not alts.data or not window then return end
        local data, current = alts.data, alts.CurrentKey()
        local chars, hidden = {}, {}
        for _, entry in ipairs(Data.Characters(data, view().charSort or "name", current, true)) do
            local into = Data.IsHidden(data, entry.key) and hidden or chars
            into[#into + 1] = entry
        end
        local shown = #chars
        for _, entry in ipairs(hidden) do chars[#chars + 1] = entry end
        local items = { {
            key = "ALL", selected = Window.selected == "ALL", title = "All characters",
            sub = shown .. (shown == 1 and " character" or " characters")
                .. (#hidden > 0 and ("  ·  " .. #hidden .. " hidden") or ""),
            onClick = function(_, mouse) if mouse == "LeftButton" then Window.Select("ALL") end end,
        } }
        for _, entry in ipairs(chars) do
            local key, char = entry.key, entry.data
            local isHidden = Data.IsHidden(data, key)
            items[#items + 1] = {
                key = key, selected = Window.selected == key,
                title = (isHidden and (GREY .. Data.ShortName(key) .. "|r") or Data.ColoredName(key, char.class))
                    .. (key == current and " |cff808080*|r" or ""),
                sub = isHidden and (GREY .. "Hidden|r") or characterSub(key, char, current),
                gold = Data.MoneyShort(char.gold),
                onClick = function(item, mouse)
                    if mouse == "RightButton" and pressed("IsShiftKeyDown") then
                        alts.ConfirmForget(item.key)
                    elseif mouse == "LeftButton" then
                        Window.Select(item.key)
                    end
                end,
                tooltip = function(tooltip)
                    tooltip:SetText(Data.ColoredName(key, char.class, true))
                    line(tooltip, "Gold", Data.Money(char.gold))
                    tooltip:AddLine(" ")
                    mutedLine(tooltip, "Click to view. Shift-right-click to forget.")
                end,
            }
        end
        charList:SetItems(items, true)
        totalGold:SetText(Data.Money(Data.TotalGold(data)))
        -- Wide enough for the longest name beside its gold, and for every second line.
        local need = measure("small", sideTitle:GetText()) + 10 + charSort:GetWidth() + 6
        need = math.max(need, measure("label", totalGold:GetText()) + 20)
        for _, item in ipairs(items) do
            local nameRow = measure("label", item.title) + (item.gold and (6 + measure("small", item.gold)) or 0)
            need = math.max(need, nameRow + 26, measure("small", item.sub) + 26)
        end
        sidebar:SetWidth(math.min(MAX_SIDEBAR_W, math.max(SIDEBAR_W, need)))
        main:SetPoint("TOPLEFT", window, "TOPLEFT", PAD + sidebar:GetWidth() + PAD, -TITLE_H)
        charSort:SetText(charSortLabel())
    end

    local function goldText(gold, delta, mail)
        local text = Data.Money(gold)
        if delta then text = Data.MoneyDelta(delta) .. " this week   " .. text end
        if (tonumber(mail) or 0) > 0 then text = text .. "\n|cffa0a0a0+ " .. Data.Money(mail) .. " in mail|r" end
        return text
    end

    local function updateBanner(scope, isAll)
        local data = alts.data
        if isAll then
            local realms, realmCount = {}, 0
            for _, entry in ipairs(scope) do
                local realm = entry.key:match("%-(.+)$") or ""
                if not realms[realm] then realms[realm], realmCount = true, realmCount + 1 end
            end
            bannerName:SetText("All characters")
            bannerMeta:SetText(#scope .. (#scope == 1 and " character" or " characters")
                .. (realmCount > 1 and ("  ·  " .. realmCount .. " realms") or ""))
            bannerMeta2:SetText("Account summary")
            bannerGold:SetText(goldText(Data.TotalGold(data), Data.AccountDelta(data, 7), Data.MailGold(data)))
            forget:Hide()
            hide:Hide()
            anchorGold()
            return
        end
        local key, char = scope[1].key, scope[1].data
        local current = key == alts.CurrentKey()
        bannerName:SetText(Data.ColoredName(key, char.class, true))
        local names = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
        local class = type(names) == "table" and char.class and names[char.class]
        local parts = { "Level " .. (char.level or "?") .. (type(class) == "string" and (" " .. class) or "") }
        if char.faction then parts[#parts + 1] = char.faction end
        parts[#parts + 1] = (current and "Online now" or ("Seen " .. Data.TimeAgo(char.lastSeen)))
            .. (char.zone and (" in " .. char.zone) or "")
        local identity = #parts
        if char.bind then parts[#parts + 1] = "Hearth: " .. char.bind end
        if Data.IsHidden(data, key) then parts[#parts + 1] = YELLOW .. "Hidden|r" end
        local slots = char.bagSlots
        if type(slots) == "table" and tonumber(slots.total) and tonumber(slots.used) then
            local free = slots.total - slots.used
            local low = free <= Data.LOW_BAG_SLOTS
            parts[#parts + 1] = (low and RED or "") .. free .. " bag slots free" .. (low and "|r" or "")
        end
        local mailCount = 0
        for _, value in pairs(char.mail) do mailCount = mailCount + Data.Count(value) end
        local days = daysLeft(char.mailExpires)
        if mailCount > 0 or (tonumber(char.mailMoney) or 0) > 0 then
            local warn = days and days <= MAIL_WARN_DAYS
            parts[#parts + 1] = "mail: " .. (mailCount > 0 and (mailCount .. " items") or "gold")
                .. (days and ((warn and RED or "") .. ", expires in " .. days .. "d" .. (warn and "|r" or "")) or "")
        end
        bannerMeta:SetText(table.concat(parts, "  ·  ", 1, identity))
        bannerMeta2:SetText(identity < #parts and table.concat(parts, "  ·  ", identity + 1) or "")
        bannerGold:SetText(goldText(char.gold, Data.GoldDelta(char, 7), char.mailMoney))
        -- The character being played cannot be forgotten: it would be recorded again at once.
        forget:SetShown(not current)
        hide:Show()
        hide:SetText(Data.IsHidden(data, key) and "Unhide" or "Hide")
        anchorGold()
    end

    function Window.RefreshContent(keepScroll)
        if not alts.data or not window then return end
        if Window.selected ~= "ALL" and not alts.data.chars[Window.selected] then
            Window.selected = "ALL"
            Window.RefreshSidebar()
        end
        local scope, isAll = Data.Scope(alts.data, Window.selected)
        updateBanner(scope, isAll)
        for _, tab in ipairs(tabs) do paintTab(tab) end
        if not views[state.tab] then state.tab = "overview" end
        local rows, columns, summary, empty, tip = views[state.tab](scope, isAll)
        Window.rows = rows
        list:SetColumns(columns)
        list:SetSort(state.sorts[state.tab])
        list:SetEmptyText(empty)
        list:SetItems(rows, keepScroll)
        status:SetText(summary)
        hint:SetText(tip or "")
        location:SetShown(state.tab == "items")
        learnable:SetShown(state.tab == "recipes")
        learnable:Refresh()
        expandAll:SetShown(state.tab == "professions" and not state.search and next(state.groupIds or {}) ~= nil)
        expandAll:SetText(state.allExpanded and "Collapse all" or "Expand all")
        local tool = (location:IsShown() and location) or (learnable:IsShown() and learnable)
            or (expandAll:IsShown() and expandAll) or nil
        status:ClearAllPoints()
        status:SetPoint("LEFT", toolbar, "LEFT", 2, 0)
        if tool then status:SetPoint("RIGHT", tool, "LEFT", -8, 0) else status:SetPoint("RIGHT", toolbar, "RIGHT") end

        -- Widen the window until every part of the main column fits.
        local bannerRight = 12 + measure("label", bannerGold:GetText())
            + (forget:IsShown() and (12 + forget:GetWidth()) or 0) + (hide:IsShown() and (6 + hide:GetWidth() + 12) or 12)
        local bannerLeft = 12 + math.max(measure("heading", bannerName:GetText()),
            measure("small", bannerMeta:GetText()), measure("small", bannerMeta2:GetText()))
        local mainNeed = math.max(tabsRight + 8 + SEARCH_W, bannerLeft + 12 + bannerRight,
            2 + measure("body", status:GetText()) + 8 + (tool and tool:GetWidth() or 0),
            2 + measure("small", hint:GetText()) + 20, list:NeededWidth() + 4)
        local maxW = math.max(MIN_W, screenWidth())
        local autoW = math.max(MIN_W, math.min(MAX_AUTO_W, math.floor(maxW * 0.75)))
        local minW = math.min(autoW, math.max(MIN_W, math.ceil(PAD + sidebar:GetWidth() + PAD + mainNeed + PAD)))
        if window.SetResizeBounds then window:SetResizeBounds(minW, MIN_H, maxW, MAX_H) end
        if window:GetWidth() < minW then window:SetWidth(minW) end
    end

    window:HookScript("OnShow", function()
        -- "Last seen" times move on while the window is closed.
        Window.RefreshSidebar()
    end)
    window:HookScript("OnHide", function()
        search:ClearFocus()
        -- Only a tooltip one of the window's rows opened.
        local owner = GameTooltip:GetOwner()
        for _ = 1, 16 do
            if owner == nil then return end
            if owner == window then
                GameTooltip:Hide()
                return
            end
            owner = owner.GetParent and owner:GetParent() or nil
        end
    end)
    applyView()
end
Window.Build = build

function Window.SortBy(key)
    local sort = state.sorts[state.tab]
    if sort.key == key then
        sort.desc = not sort.desc
    else
        sort.key, sort.desc = key, DESCENDING[key] or false
    end
    Window.RefreshContent()
end

function Window.SelectTab(id)
    if not TAB_IDS[id] then return end
    state.tab = id
    view().tab = id
    Window.RefreshContent()
end

-- Reads the saved tab; size and place apply once the window exists.
function Window.Restore()
    local tab = view().tab
    if TAB_IDS[tab] then state.tab = tab end
    if window then applyView() end
end

-- Coalesces bursts of game events into one redraw while the window is open.
function Window.RequestRefresh()
    if not window or not window:IsShown() or not alts.handle then return end
    alts.handle:Coalesce("window", function()
        if window:IsShown() then
            Window.RefreshSidebar()
            Window.RefreshContent(true)
        end
    end, 0.1)
end

function Window.Show()
    build()
    Window.RefreshSidebar()
    Window.RefreshContent()
    window:Show()
end

function Window.ShowTab(id)
    if TAB_IDS[id] then state.tab = id end
    Window.Show()
end

-- The Inventory tab on a character ("ALL" for everyone), a search and a place
-- (a LOCATIONS value; anything else is everywhere).
function Window.ShowInventory(key, text, where)
    build()
    Window.selected = alts.data.chars[key] and key or "ALL"
    state.location = 1
    for i, choice in ipairs(LOCATIONS) do
        if choice.value and choice.value == where then state.location = i end
    end
    window.location:SetText(LOCATIONS[state.location].label)
    state.search = type(text) == "string" and text ~= "" and text:lower() or nil
    search:SetText(text or "")
    Window.ShowTab("items")
end

function Window.Hide()
    if window then window:Hide() end
end

function Window.Toggle()
    if window and window:IsShown() then window:Hide() else Window.Show() end
end

function Window.SetSearch(text)
    build()
    search:SetText(text or "")
end

function Window.IsShown() return window ~= nil and window:IsShown() == true end

-- After a character is forgotten or hidden.
function Window.Changed()
    if Window.IsShown() then
        Window.RefreshSidebar()
        Window.RefreshContent()
    end
end
