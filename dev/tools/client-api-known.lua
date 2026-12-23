-- Names dev/tools/client-api.lua accepts although Blizzard's code does not
-- show them. Add one only with its reason.
return {
    -- Tooltip methods built into the client: Blizzard's Lua calls them, its
    -- documentation leaves them out.
    AddDoubleLine = true, ClearLines = true, NumLines = true, SetItemByID = true,
    -- Called only where the frame has them (older or later clients).
    GetSwipeColor = true, SetMinResize = true,
    -- Blizzard's table of bag role names (ContainerFrame.lua), not an event.
    BAG_FILTER_LABELS = true,
}
