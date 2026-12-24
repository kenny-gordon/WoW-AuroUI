-- Names dev/tools/client-api.lua accepts although Blizzard's code does not
-- show them. Add one only with its reason.
return {
    -- Tooltip methods built into the client: Blizzard's Lua calls them, its
    -- documentation leaves them out.
    AddDoubleLine = true, ClearLines = true, NumLines = true, SetItemByID = true,
    -- Called only where the frame has them (older or later clients).
    GetSwipeColor = true, SetMinResize = true,
    -- The aura container's own full update (warcraft.wiki.gg, AuraContainer;
    -- oUF uses it). Called in a pcall that logs a refusal.
    UpdateAllAuras = true,
    -- Blizzard's table of bag role names (ContainerFrame.lua), not an event.
    BAG_FILTER_LABELS = true,
}
