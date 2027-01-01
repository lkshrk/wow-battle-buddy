-- Raises one marked error through every callback route; scripts/ui-sim-check.py --canary wants each in the log.
local K = BBSim
local function Boom(kind) return function() error("CANARY[" .. kind .. "]") end end
local function Nothing() end

local function Scroll(setUp)
    local box = CreateFrame("Frame", nil, UIParent, "WowScrollBoxList")
    box:SetSize(100, 100)
    box:SetPoint("CENTER")
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(20)
    view:SetElementInitializer("Button", Nothing)
    setUp(view)
    ScrollUtil.InitScrollBoxListWithScrollBar(box, CreateFrame("EventFrame", nil, UIParent, "MinimalScrollBar"), view)
    box:SetDataProvider(CreateDataProvider({ 1 }))
    K.Pump()
    return box
end

local function OpenMenu(fill)
    MenuUtil.CreateContextMenu(UIParent, function(_, root) fill(root) end)
    K.Pump()
end

-- A route the simulator reports by raising into its caller is caught here, as a hook or a range would catch it.
local routes = {
    function() CanaryGlobal = Nothing; hooksecurefunc("CanaryGlobal", Boom("hook")); CanaryGlobal() end,
    function() local t = { f = Nothing }; hooksecurefunc(t, "f", Boom("method-hook")); t.f() end,
    function() local f = CreateFrame("Frame", nil, UIParent); hooksecurefunc(f, "Show", Boom("widget-hook")); f:Show() end,
    function() secureexecuterange({ 1 }, Boom("range")) end,
    function() securecallfunction(Boom("secure-call")) end,
    function() securecallmethod({ f = Boom("secure-method") }, "f") end,
    function()
        EventRegistry:RegisterCallback("BBCanary.Event", Boom("registry"), "canary")
        EventRegistry:TriggerEvent("BBCanary.Event")
    end,
    function()
        EventRegistry:RegisterFrameEventAndCallback("PLAYER_MONEY", Boom("registry-event"), "canary-event")
        A_Admin.FireEvent("PLAYER_MONEY")
    end,
    function()
        K.True(not C_AddOns.IsAddOnLoaded("Blizzard_InspectUI"), "pick an addon that is not loaded yet")
        EventUtil.ContinueOnAddOnLoaded("Blizzard_InspectUI", Boom("addon-loaded"))
        C_AddOns.LoadAddOn("Blizzard_InspectUI")
        K.Pump()
    end,
    function() EventUtil.ContinueOnAddOnLoaded("Blizzard_Collections", Boom("addon-already-loaded")) end,
    function() Scroll(function(view) view:SetElementInitializer("Button", Boom("row")) end) end,
    function() Scroll(function(view) view:SetElementExtentCalculator(Boom("row-height")) end) end,
    function()
        local box = Scroll(Nothing)
        box:RegisterCallback("OnScroll", Boom("scroll-callback"), {})
        box:TriggerEvent("OnScroll")
    end,
    function() MenuUtil.CreateContextMenu(UIParent, Boom("menu")) end,
    function() OpenMenu(function(root) root:CreateRadio("radio", Boom("menu-radio"), Nothing) end) end,
    function()
        OpenMenu(function(root) root:CreateButton("sub"):CreateRadio("radio", Boom("submenu-radio"), Nothing) end)
        local button = K.Button(_G.Menu.GetManager():GetOpenMenu(), "sub")
        button:GetScript("OnMouseDown")(button, "LeftButton")
        K.Pump(1)
    end,
    function()
        OpenMenu(function(root) root:CreateButton("tip"):SetTooltip(Boom("menu-tooltip")) end)
        local button = K.Button(_G.Menu.GetManager():GetOpenMenu(), "tip")
        button:GetScript("OnEnter")(button)
        K.Pump()
    end,
    function()
        local dropdown = CreateFrame("DropdownButton", nil, UIParent, "WowStyle1DropdownTemplate")
        dropdown:SetupMenu(Boom("dropdown"))
        dropdown:OpenMenu()
    end,
    -- The simulator reports these itself; the run relies on that.
    function()
        -- _G.MenuUtil goes past the guard, which would otherwise log the click itself.
        _G.MenuUtil.CreateContextMenu(UIParent, function(_, root) root:CreateButton("click", Boom("menu-click")) end)
        K.Pump()
        K.Button(_G.Menu.GetManager():GetOpenMenu(), "click"):Click()
        K.Pump()
    end,
    function()
        local f = CreateFrame("Frame", nil, UIParent)
        f:Hide()
        f:HookScript("OnShow", Boom("hook-script"))
        f:Show()
    end,
    function()
        local f = CreateFrame("Frame")
        f:RegisterEvent("PLAYER_MONEY")
        f:SetScript("OnEvent", Boom("event"))
        A_Admin.FireEvent("PLAYER_MONEY")
        f:UnregisterAllEvents()
    end,
    function() local f = CreateFrame("Button", nil, UIParent); f:SetScript("OnClick", Boom("script")); f:Click() end,
    function() C_Timer.After(0, Boom("timer")); K.Pump() end,
}

test("every callback route raises its canary", function()
    C_AddOns.LoadAddOn("Blizzard_Collections")
    for _, route in ipairs(routes) do
        pcall(route)
        _G.Menu.GetManager():CloseMenus()
    end
end)
