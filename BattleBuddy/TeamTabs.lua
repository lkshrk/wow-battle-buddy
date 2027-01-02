BattleBuddyTeamTabs = { Limit = 16, buttons = {} }

local Tabs, T, Theme = BattleBuddyTeamTabs, BattleBuddyTeams, BattleBuddyTheme

local function Build()
    Tabs.frame = CreateFrame("Frame", nil, BattleBuddyTeamsPanel.frame)
    Tabs.frame:SetSize(36, 44)
end

local function BuildTab(index)
    local tab = CreateFrame("Button", nil, Tabs.frame)
    tab:SetSize(36, 40)
    tab:SetPoint("TOPLEFT", Tabs.frame, "TOPLEFT", 0, -(index - 1) * 44)
    tab.fill = Theme.Fill(tab, "window")
    tab.icon = Theme.Icon(tab, 28, 1)
    tab.icon:SetPoint("CENTER")
    tab:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    tab:SetScript("OnClick", function(self, button)
        if button == "RightButton" then BattleBuddyTeamsPanel.GroupMenu(self, self.data.groupID)
        elseif BattleBuddyTeamsPanel.DraggedTeam() then BattleBuddyTeamsPanel.Drop(self)
        else BattleBuddyTeamsPanel.ShowGroup(self.data.groupID) end
    end)
    tab:SetScript("OnEnter", function(self)
        Theme.Paint(tab.fill, "hover")
        if BattleBuddyTeamsPanel.DraggedTeam() then BattleBuddyTeamsPanel.DragOver(self) end
    end)
    tab:SetScript("OnLeave", function(self)
        Theme.Paint(tab.fill, "window")
        BattleBuddyTeamsPanel.DragOut(self)
    end)
    Theme.Tooltip(tab, function() return tab.data.group.name .. " (" .. #tab.data.group.teams .. ")" end)
    Tabs.buttons[index] = tab
    return tab
end

function Tabs.Visible()
    local count = 0
    for _, tab in ipairs(Tabs.buttons) do if tab:IsShown() then count = count + 1 end end
    return count
end

function Tabs.Refresh(store)
    if not Tabs.frame then Build() end
    local count = 0
    for _, group in ipairs(store and T.ListGroups(store) or {}) do
        if group.showTab and count < Tabs.Limit then
            count = count + 1
            local tab = Tabs.buttons[count] or BuildTab(count)
            tab.data = { kind = "group", groupID = group.groupID, group = group }
            tab.icon.texture:SetTexture(group.icon or "Interface\\Icons\\INV_Pet_BattlePetTraining")
            tab:Show()
        end
    end
    for index = count + 1, #Tabs.buttons do Tabs.buttons[index]:Hide() end
    local scale = ({ [13] = 0.9, [14] = 0.85, [15] = 0.8, [16] = 0.75 })[count] or 1
    Tabs.frame:SetScale(scale)
    Tabs.frame:ClearAllPoints()
    Tabs.frame:SetPoint("TOPLEFT", BattleBuddyWindow.frame, "TOPRIGHT", -1, (count < 12 and -64 or -24) / scale)
end
