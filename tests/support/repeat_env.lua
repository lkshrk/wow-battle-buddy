return function(root)
    for _, file in ipairs({ "Config", "Compatibility" }) do dofile(root .. "/BattleBuddy/" .. file .. ".lua") end
    BattleBuddyTheme, BattleBuddyLoadout = {}, {}
    dofile(root .. "/BattleBuddy/Repeat.lua")
end
