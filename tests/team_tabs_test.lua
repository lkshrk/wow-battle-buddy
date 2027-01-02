local root = (... or ".")
local Frames = dofile(root .. "/tests/support/frames.lua")
Frames.AllowUnknownMethods()
GameTooltip = CreateFrame and CreateFrame("GameTooltip") or Frames.Create("GameTooltip")
local create = Frames.Create
CreateFrame = function(...)
    local f = create(...)
    function f:SetScale(value) self.scale = value end
    function f:RegisterForClicks() end
    function f:SetHighlightTexture(value) self.highlight = value end
    local texture = f.CreateTexture
    function f:CreateTexture(...)
        local t = texture(self, ...)
        function t:AddMaskTexture(mask) self.mask = mask end
        return t
    end
    function f:CreateMaskTexture() return create("MaskTexture", nil, self) end
    return f
end
local function Equal(a, b) assert(a == b, tostring(a) .. " ~= " .. tostring(b)) end
for _, file in ipairs({ "Compatibility", "Store", "Teams", "Theme", "TeamTabs" }) do dofile(root .. "/BattleBuddy/" .. file .. ".lua") end
local T, Tabs = BattleBuddyTeams, BattleBuddyTeamTabs
local db = assert(T.Initialize())
local log = {}
local function Log(name) return function(...) log[#log + 1] = { name, ... } end end
BattleBuddyWindow = { frame = create("Frame") }
BattleBuddyTeamsPanel = { frame = create("Frame", nil, BattleBuddyWindow.frame), ShowGroup = Log("show"), GroupMenu = Log("menu"),
    Drop = Log("drop"), DragOver = Log("over"), DragOut = Log("out"), DraggedTeam = function() return BattleBuddyTeamsPanel.dragged end }
Tabs.Refresh(db)
Equal(Tabs.Visible(), 0)
local groups = {}
local function Add(count)
    for _ = 1, count do
        groups[#groups + 1] = assert(T.CreateGroup(db, { name = "Group " .. #groups + 1, showTab = true, icon = #groups == 0 and 42 or nil }))
    end
    Tabs.Refresh(db)
end
Add(2)
Equal(Tabs.Visible(), 2)
local first, second = Tabs.buttons[1], Tabs.buttons[2]
Frames.AssertSize(first, 36, 40)
Equal(first.icon.texture.texture, 42); assert(second.icon.texture.texture)
Frames.AssertAnchor(Tabs.frame, 1, { "TOPLEFT", BattleBuddyWindow.frame, "TOPRIGHT", -1, -64 })
Frames.AssertAnchor(second, 1, { "TOPLEFT", Tabs.frame, "TOPLEFT", 0, -44 })
Equal(Tabs.frame.scale, 1)
Frames.Fire(second, "OnClick", "LeftButton")
Equal(log[1][1], "show"); Equal(log[1][2], groups[2].groupID)
Frames.Fire(second, "OnClick", "RightButton")
Equal(log[2][1], "menu"); Equal(log[2][2], second); Equal(log[2][3], groups[2].groupID)
BattleBuddyTeamsPanel.dragged = true
Frames.Fire(first, "OnEnter"); Equal(log[3][1], "over"); Equal(log[3][2], first)
Frames.Fire(first, "OnClick", "LeftButton"); Equal(log[4][1], "drop")
Frames.Fire(first, "OnLeave"); Equal(log[5][1], "out")
assert(T.EditGroup(db, groups[1].groupID, { showTab = false }))
Tabs.Refresh(db)
Equal(Tabs.Visible(), 1); Equal(Tabs.buttons[1].data.groupID, groups[2].groupID)
Add(15)
Equal(Tabs.Visible(), 16); assert(Tabs.frame.scale < 0.85)
assert(24 + 16 * 44 * Tabs.frame.scale < 620, "All tabs fit beside the window")
Tabs.Refresh(nil); Equal(Tabs.Visible(), 0)
print("team_tabs_test: ok")
