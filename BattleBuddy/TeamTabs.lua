-- luacheck: globals BattleBuddyTeams BattleBuddyTeamsPanel BattleBuddyWindow CreateFrame GameTooltip
BattleBuddyTeamTabs = { Limit = 16, buttons = {} }

local Tabs, T = BattleBuddyTeamTabs, BattleBuddyTeams

local function Build()
    Tabs.frame = CreateFrame("Frame", nil, BattleBuddyTeamsPanel.frame)
    Tabs.frame:SetSize(36, 44)
end

local function BuildTab(index)
    local tab = CreateFrame("Button", nil, Tabs.frame)
    tab:SetSize(36, 44)
    tab:SetPoint("TOPLEFT", Tabs.frame, "TOPLEFT", 0, -(index - 1) * 44)
    local back = tab:CreateTexture(nil, "BACKGROUND")
    back:SetSize(64, 64)
    back:SetPoint("TOPLEFT", tab, "TOPLEFT", -1, 6)
    back:SetTexture("Interface\\SpellBook\\SpellBook-SkillLineTab")
    tab.icon = tab:CreateTexture(nil, "ARTWORK")
    tab.icon:SetSize(30, 30)
    tab.icon:SetPoint("TOPLEFT", tab, "TOPLEFT", 2, -5)
    tab:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    tab:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    tab:SetScript("OnClick", function(self, button)
        if button == "RightButton" then BattleBuddyTeamsPanel.GroupMenu(self, self.data.groupID)
        elseif BattleBuddyTeamsPanel.DraggedTeam() then BattleBuddyTeamsPanel.Drop(self)
        else BattleBuddyTeamsPanel.ShowGroup(self.data.groupID) end
    end)
    tab:SetScript("OnEnter", function(self)
        if BattleBuddyTeamsPanel.DraggedTeam() then BattleBuddyTeamsPanel.DragOver(self) end
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.data.group.name .. " (" .. #self.data.group.teams .. ")")
        GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", function(self)
        BattleBuddyTeamsPanel.DragOut(self)
        if GameTooltip then GameTooltip:Hide() end
    end)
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
            tab.icon:SetTexture(group.icon or "Interface\\Icons\\INV_Pet_BattlePetTraining")
            tab:Show()
        end
    end
    for index = count + 1, #Tabs.buttons do Tabs.buttons[index]:Hide() end
    local scale = ({ [13] = 0.9, [14] = 0.85, [15] = 0.8, [16] = 0.75 })[count] or 1
    Tabs.frame:SetScale(scale)
    Tabs.frame:ClearAllPoints()
    Tabs.frame:SetPoint("TOPLEFT", BattleBuddyWindow.frame, "TOPRIGHT", -1, (count < 12 and -64 or -24) / scale)
end
