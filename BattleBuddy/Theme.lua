BattleBuddyTheme = {}

local Theme = BattleBuddyTheme
local CROP = { 0.07, 0.93, 0.07, 0.93 }
local families = { "Humanoid", "Dragon", "Flying", "Undead", "Critter", "Magical", "Elemental", "Beast", "Water", "Mechanical" }

Theme.colors = {
    window = { 0.105, 0.105, 0.115 }, panel = { 0.065, 0.065, 0.07 }, row = { 0.125, 0.125, 0.135 },
    group = { 0.17, 0.17, 0.18 }, hover = { 0.22, 0.22, 0.235 }, picked = { 0.20, 0.165, 0.055 }, line = { 0.26, 0.26, 0.28 },
    accent = { 1, 0.82, 0 }, text = { 0.95, 0.95, 0.95 }, muted = { 0.66, 0.66, 0.68 }, dim = { 0.5, 0.5, 0.52 },
    good = { 0.35, 0.85, 0.35 }, hurt = { 1, 0.64, 0.1 }, bad = { 1, 0.35, 0.3 },
}
Theme.families = { "Humanoid", "Dragonkin", "Flying", "Undead", "Critter", "Magic", "Elemental", "Beast", "Aquatic", "Mechanical" }
Theme.qualities = {
    { "Poor", { 0.62, 0.62, 0.62 } }, { "Common", { 0.92, 0.92, 0.92 } }, { "Uncommon", { 0.12, 1, 0 } },
    { "Rare", { 0.25, 0.6, 1 } },
}

function Theme.FamilyIcon(family)
    return families[family] and "Interface\\Icons\\Pet_Type_" .. families[family] or nil
end

local handed, painted = {}, setmetatable({}, { __mode = "k" })

--- Passes a control to the skin, also when the skin arrives later.
local function Hand(kind, object)
    handed[#handed + 1] = { kind, object }
    if Theme.skin then Theme.skin(kind, object) end
end

function Theme.EachHanded(visit)
    for _, entry in ipairs(handed) do visit(entry[1], entry[2]) end
end

function Theme.SetSkin(skin)
    Theme.skin = skin
    Theme.EachHanded(skin)
end

function Theme.Repaint()
    for region, color in pairs(painted) do Theme.Paint(region, color) end
end

function Theme.Paint(region, color)
    local c = Theme.colors[color] or color
    painted[region] = Theme.colors[color] and color or nil
    if region:GetObjectType() == "Texture" then region:SetColorTexture(c[1], c[2], c[3], 1)
    else region:SetTextColor(c[1], c[2], c[3]) end
end

function Theme.Text(parent, font, color, width, justify)
    local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    text:SetJustifyH(justify or "LEFT")
    text:SetWordWrap(false)
    if width then text:SetWidth(width) end
    Hand("text", text)
    -- Blizzard's golden fonts are the accent.
    color = color or type(font) == "string" and font:match("^GameFontNormal") and "accent"
    if color then Theme.Paint(text, color) end
    return text
end

function Theme.Fill(frame, color, layer)
    local fill = frame:CreateTexture(nil, layer or "BACKGROUND")
    fill:SetAllPoints()
    Theme.Paint(fill, color)
    return fill
end

function Theme.Panel(parent, width, height)
    local panel = CreateFrame("Frame", nil, parent)
    if width then panel:SetSize(width, height) end
    panel.fill = Theme.Fill(panel, "panel")
    return panel
end

--- A cropped icon in a frame of one color.
function Theme.Icon(parent, size, thickness)
    local icon = CreateFrame("Frame", nil, parent)
    icon:SetSize(size, size)
    icon.rim = Theme.Fill(icon, "line")
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetPoint("TOPLEFT", thickness or 1, -(thickness or 1))
    icon.texture:SetPoint("BOTTOMRIGHT", -(thickness or 1), thickness or 1)
    icon.texture:SetTexCoord(unpack(CROP))
    return icon
end

local function PaintButton(button)
    local enabled = button:IsEnabled()
    button.art:SetAtlas(not enabled and "common-button-tertiary-disabled"
        or button.hovered and "common-button-tertiary-hover" or "common-button-tertiary-normal")
    Theme.Paint(button.label, (not enabled or button.quiet) and "dim" or button.primary and "accent" or "text")
    button.icon:SetDesaturated(not enabled or button.quiet == true)
    button.icon:SetAlpha(enabled and not button.quiet and 1 or 0.55)
end

local function PlaceLabel(button)
    button.label:ClearAllPoints()
    button.label:SetPoint("CENTER", button.icon:IsShown() and 10 or 0, 0)
end

function Theme.Button(parent, text, width, height, icon, template, kind)
    local button = CreateFrame(kind or "Button", nil, parent, template)
    button:SetSize(width, height or 26)
    button.art = button:CreateTexture(nil, "BACKGROUND")
    button.art:SetAllPoints()
    -- Skins hide textures that lie directly on a button.
    button.face = CreateFrame("Frame", nil, button)
    button.face:SetAllPoints()
    button.label = Theme.Text(button.face, "GameFontHighlight", nil, nil, "CENTER")
    button.icon = button.face:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(16, 16)
    button.icon:SetPoint("RIGHT", button.label, "LEFT", -5, 0)
    button.icon:SetTexCoord(unpack(CROP))
    button.icon:SetTexture(icon)
    button.icon:SetShown(icon ~= nil)
    PlaceLabel(button)
    button.label:SetText(text or "")
    button.SetText = function(_, value) button.label:SetText(value) end
    button.GetText = function() return button.label:GetText() end
    button.SetPrimary = function(_, primary) button.primary = primary; PaintButton(button) end
    button.SetQuiet = function(_, quiet) button.quiet = quiet == true; PaintButton(button) end
    button:SetMotionScriptsWhileDisabled(true)
    button:HookScript("OnEnter", function() button.hovered = true; PaintButton(button) end)
    button:HookScript("OnLeave", function() button.hovered = false; PaintButton(button) end)
    button:HookScript("OnEnable", PaintButton)
    button:HookScript("OnDisable", PaintButton)
    PaintButton(button)
    Hand("button", button)
    return button
end

--- A button that only holds a sign from the game's atlas. With a menu, a second click closes it again.
function Theme.SignButton(parent, atlas, size, width, height, down, menu)
    local button = Theme.Button(parent, "", width, height, nil, nil, menu and "DropdownButton")
    if menu then button:SetupMenu(menu) end
    button.sign = button.face:CreateTexture(nil, "ARTWORK")
    button.sign:SetSize(size, size)
    button.sign:SetPoint("CENTER")
    button.sign:SetAtlas(atlas)
    if down then button.sign:SetRotation(-math.pi / 2) end
    return button
end

--- A button with an arrow at its right end. With a menu, a second click closes it again.
function Theme.ArrowButton(parent, text, width, height, menu)
    local button = Theme.SignButton(parent, "common-dropdown-icon-next", 12, width, height, menu ~= nil, menu)
    button.sign:ClearAllPoints()
    button.sign:SetPoint("RIGHT", -9, 0)
    button.label:ClearAllPoints()
    button.label:SetPoint("LEFT", 12, 0)
    button:SetText(text)
    return button
end

function Theme.Search(parent, width, hint)
    local edit = CreateFrame("EditBox", nil, parent, "SearchBoxTemplate")
    edit:SetSize(width, 22)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(256)
    edit.Instructions:SetText(hint)
    edit:SetScript("OnEscapePressed", edit.ClearFocus)
    Hand("edit", edit)
    return edit
end

--- A dark field with a thin edge.
function Theme.Well(parent, width, height, kind)
    local well = CreateFrame(kind or "Frame", nil, parent)
    well:SetSize(width, height)
    well.rim = Theme.Fill(well, "line")
    well.fill = well:CreateTexture(nil, "BORDER")
    well.fill:SetPoint("TOPLEFT", 1, -1)
    well.fill:SetPoint("BOTTOMRIGHT", -1, 1)
    Theme.Paint(well.fill, "panel")
    Hand(kind == "EditBox" and "edit" or "well", well)
    return well
end

function Theme.Edit(parent, width)
    local edit = Theme.Well(parent, width, 22, "EditBox")
    edit:SetAutoFocus(false)
    edit:SetFontObject("GameFontHighlight")
    edit:SetTextInsets(8, 8, 0, 0)
    edit:SetJustifyH("LEFT")
    -- A skin hides the rim, but not what lies on a child frame.
    edit.focus = Theme.Layer(edit):CreateTexture(nil, "OVERLAY")
    edit.focus:SetPoint("BOTTOMLEFT")
    edit.focus:SetPoint("BOTTOMRIGHT")
    edit.focus:SetHeight(2)
    Theme.Paint(edit.focus, "accent")
    edit.focus:Hide()
    local function Focus(focused)
        Theme.Paint(edit.rim, focused and "accent" or "line")
        edit.focus:SetShown(focused and Theme.skin ~= nil)
    end
    edit:SetScript("OnEditFocusGained", function() Focus(true) end)
    edit:SetScript("OnEditFocusLost", function() Focus(false) end)
    return edit
end

--- Several lines of text in a well, with its own scroll bar.
function Theme.TextArea(parent, width, height)
    local area = Theme.Well(parent, width, height)
    area.scroll = CreateFrame("ScrollFrame", nil, area)
    area.scroll:SetPoint("TOPLEFT", 8, -8)
    area.scroll:SetPoint("BOTTOMRIGHT", -18, 8)
    local edit = CreateFrame("EditBox", nil, area.scroll)
    area.edit = edit
    edit:SetSize(width - 26, 20)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject("ChatFontNormal")
    edit:SetJustifyH("LEFT")
    edit:SetJustifyV("TOP")
    area.scroll:SetScrollChild(edit)
    local bar = CreateFrame("EventFrame", nil, area, "MinimalScrollBar")
    bar:SetPoint("TOPRIGHT", -5, -8)
    bar:SetPoint("BOTTOMRIGHT", -5, 8)
    bar:SetHideIfUnscrollable(true)
    ScrollUtil.InitScrollFrameWithScrollBar(area.scroll, bar)
    Hand("scrollbar", bar)
    edit:SetScript("OnCursorChanged", function(_, _, y, _, cursor)
        local public = BattleBuddyCompatibility.PublicValueOfType
        y, cursor = public(y, "number"), public(cursor, "number")
        local top, visible = public(area.scroll:GetVerticalScroll(), "number"), public(area.scroll:GetHeight(), "number")
        if not y or not cursor or not top or not visible then return end
        if -y < top then area.scroll:SetVerticalScroll(math.max(0, -y))
        elseif -y + cursor > top + visible then area.scroll:SetVerticalScroll(-y + cursor - visible) end
    end)
    area:EnableMouse(true)
    area:SetScript("OnMouseDown", function() edit:SetFocus() end)
    return area
end

--- A box to tick, or one of several choices.
function Theme.Check(parent, text, radio)
    local check = CreateFrame("CheckButton", nil, parent, not radio and "MinimalCheckboxTemplate" or nil)
    check:SetSize(radio and 16 or 24, radio and 16 or 24)
    if radio then
        local circle = check:CreateTexture(nil, "ARTWORK")
        circle:SetAllPoints()
        circle:SetAtlas("common-radiobutton-circle")
        local dot = check:CreateTexture(nil, "OVERLAY")
        dot:SetAllPoints()
        dot:SetAtlas("common-radiobutton-dot")
        check:SetCheckedTexture(dot)
    end
    check.label = Theme.Text(check, "GameFontHighlightSmall")
    check.label:SetPoint("LEFT", check, "RIGHT", 5, 0)
    check.label:SetText(text or "")
    check:SetHitRectInsets(0, -math.ceil(check.label:GetStringWidth()) - 5, 0, 0)
    if not radio then Hand("check", check) end
    return check
end

local function Framed(button)
    button.rim = Theme.Fill(button, "line")
    button.fill = button:CreateTexture(nil, "BORDER")
    button.fill:SetPoint("TOPLEFT", 1, -1)
    button.fill:SetPoint("BOTTOMRIGHT", -1, 1)
    button.SetPicked = function(_, picked)
        button.picked = picked
        Theme.Paint(button.rim, picked and "accent" or "line")
        button:PaintFill()
    end
    button.PaintFill = function()
        Theme.Paint(button.fill, button.picked and "picked" or button.hovered and "hover" or button.calm or "row")
        if button.label then Theme.Paint(button.label, button.picked and "accent" or "text") end
    end
    button:SetScript("OnEnter", function() button.hovered = true; button:PaintFill() end)
    button:SetScript("OnLeave", function() button.hovered = false; button:PaintFill() end)
end

--- One of several options next to each other.
function Theme.FamilyPick(parent, family)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(24, 24)
    button.calm = "panel"
    Framed(button)
    button.face = CreateFrame("Frame", nil, button)
    button.face:SetAllPoints()
    button.icon = button.face:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(18, 18)
    button.icon:SetPoint("CENTER")
    button.icon:SetTexture(Theme.FamilyIcon(family))
    -- Dimmed when other families are picked instead.
    button.SetPick = function(_, picked, others)
        button:SetPicked(picked)
        button.rim:SetShown(picked)
        button.icon:SetAlpha(others and not picked and 0.4 or 1)
    end
    button:SetPick(false, false)
    return button
end

--- An active filter; a click removes it.
function Theme.Chip(parent)
    local chip = CreateFrame("Button", nil, parent)
    chip:SetHeight(22)
    chip.fill = Theme.Fill(chip, "picked")
    chip.face = CreateFrame("Frame", nil, chip)
    chip.face:SetAllPoints()
    chip.label = Theme.Text(chip.face, "GameFontHighlightSmall", "accent")
    chip.label:SetPoint("LEFT", 8, 0)
    chip.cross = chip.face:CreateTexture(nil, "ARTWORK")
    chip.cross:SetSize(10, 10)
    chip.cross:SetPoint("RIGHT", -7, 0)
    chip.cross:SetAtlas("common-search-clearbutton")
    chip.SetText = function(_, text)
        chip.label:SetText(text)
        chip:SetWidth(math.ceil(chip.label:GetStringWidth()) + 30)
    end
    chip:SetScript("OnEnter", function() Theme.Paint(chip.fill, "hover") end)
    chip:SetScript("OnLeave", function() Theme.Paint(chip.fill, "picked") end)
    return chip
end

function Theme.ScrollList(parent, view)
    local box = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
    local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 2, 0)
    bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 2, 0)
    bar:SetHideIfUnscrollable(true)
    ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
    Hand("scrollbar", bar)
    return box, bar
end

--- Lies over a shelf without taking the mouse from it.
function Theme.Card(parent, width, height)
    local card = CreateFrame("Frame", nil, parent, "TooltipBorderedFrameTemplate")
    card:Hide()
    card:SetFrameStrata("DIALOG")
    card:SetSize(width, height)
    local back = card:CreateTexture(nil, "BACKGROUND", nil, -8)
    back:SetPoint("TOPLEFT", 4, -4)
    back:SetPoint("BOTTOMRIGHT", -4, 4)
    Theme.Paint(back, "window")
    return card
end

function Theme.Layer(parent)
    local layer = CreateFrame("Frame", nil, parent)
    layer:SetAllPoints()
    return layer
end

function Theme.Rule(parent, width, y)
    -- Skins hide textures that lie directly on a window.
    local line = Theme.Layer(parent):CreateTexture(nil, "ARTWORK")
    line:SetSize(width, 1)
    line:SetPoint("TOP", 0, y)
    Theme.Paint(line, "line")
    return line
end

--- A heading that switches what a shelf shows.
function Theme.Tab(parent, text)
    local tab = CreateFrame("Button", nil, parent)
    tab.label = Theme.Text(tab, "GameFontNormalLarge")
    tab.label:SetPoint("TOP", 0, -3)
    tab.line = tab:CreateTexture(nil, "ARTWORK")
    tab.line:SetHeight(3)
    tab.line:SetPoint("BOTTOMLEFT")
    tab.line:SetPoint("BOTTOMRIGHT")
    Theme.Paint(tab.line, "accent")
    local function Paint() Theme.Paint(tab.label, tab.selected and "accent" or tab.hovered and "text" or "dim") end
    tab.GetText = function() return tab.label:GetText() end
    tab.SetText = function(_, value)
        tab.label:SetText(value)
        tab:SetSize(math.ceil(tab.label:GetStringWidth()) + 20, 26)
    end
    tab.SetSelected = function(_, selected)
        tab.selected = selected
        tab.line:SetShown(selected)
        Paint()
    end
    tab:SetScript("OnEnter", function() tab.hovered = true; Paint() end)
    tab:SetScript("OnLeave", function() tab.hovered = false; Paint() end)
    tab:SetText(text)
    tab:SetSelected(false)
    return tab
end

local STAT_ICONS = { power = { 0, 0 }, speed = { 0, 0.5 }, health = { 0.5, 0.5 } }
function Theme.StatIcon(texture, stat)
    local at = STAT_ICONS[stat]
    texture:SetTexture("Interface\\PetBattles\\PetBattle-StatIcons")
    texture:SetTexCoord(at[1], at[1] + 0.5, at[2], at[2] + 0.5)
end

function Theme.HealthBar(parent, width)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(width, 14)
    Theme.Fill(bar, "row")
    bar.fill = bar:CreateTexture(nil, "BORDER")
    bar.fill:SetPoint("LEFT")
    bar.fill:SetHeight(14)
    bar.text = Theme.Text(bar, "GameFontHighlightSmall", nil, width, "CENTER")
    bar.text:SetPoint("CENTER")
    function bar:SetHealth(health, maximum)
        local known = health and maximum and maximum > 0
        local share = known and math.min(health / maximum, 1) or 0
        self.fill:SetShown(share > 0)
        if share > 0 then
            self.fill:SetWidth(width * share)
            Theme.Paint(self.fill, share < 0.5 and { 0.72, 0.42, 0.06 } or { 0.16, 0.5, 0.18 })
        end
        self.text:SetText(not known and "" or health == 0 and "Dead"
            or (share < 1 and "Hurt  " or "") .. ("%.0f / %.0f"):format(health, maximum))
        Theme.Paint(self.text, known and health == 0 and "bad" or "text")
    end
    return bar
end

function Theme.Tooltip(owner, content, anchor)
    function owner.ShowTip()
        local title, detail = content()
        if not title then return end
        GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1, 1, true)
        if detail then GameTooltip:AddLine(detail, Theme.colors.muted[1], Theme.colors.muted[2], Theme.colors.muted[3], true) end
        GameTooltip:Show()
    end
    owner:HookScript("OnEnter", function() owner.ShowTip() end)
    owner:HookScript("OnLeave", function()
        if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
    end)
end

--- Named windows close with Escape, except those with a template of their own.
function Theme.Window(name, width, height, title, parent, template)
    local window = CreateFrame("Frame", name, parent or UIParent,
        "DefaultPanelFlatTemplate" .. (template and "," .. template or ""))
    window:Hide()
    window:SetSize(width, height)
    window:EnableMouse(true)
    window.TitleText = window.TitleContainer.TitleText
    window.TitleText:SetText(title)
    Theme.Paint(window.TitleText, "accent")
    Hand("text", window.TitleText)
    local back = window:CreateTexture(nil, "BACKGROUND", nil, -8)
    back:SetPoint("TOPLEFT", 4, -4)
    back:SetPoint("BOTTOMRIGHT", -4, 4)
    Theme.Paint(back, "window")
    window.close = CreateFrame("Button", nil, window)
    window.close:SetSize(22, 20)
    window.close:SetPoint("TOPRIGHT", -4, -1)
    window.close:SetFrameLevel(window.TitleContainer:GetFrameLevel() + 10)
    window.close.cross = window.close:CreateTexture(nil, "ARTWORK")
    window.close.cross:SetSize(14, 14)
    window.close.cross:SetPoint("CENTER")
    window.close.cross:SetAtlas("uitools-icon-close")
    window.close:SetScript("OnClick", function() window:Hide() end)
    if name and not template then table.insert(UISpecialFrames, name) end
    Hand("window", window)
    return window
end
