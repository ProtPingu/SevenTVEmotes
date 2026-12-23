local addonName, ns = ...

local MEDIA = "Interface\\AddOns\\" .. addonName .. "\\Media\\"
local WIDTH, HEIGHT, SIDEBAR = 640, 470, 140
local COLUMNS, ROWS, CELL = 10, 7, 46
local ACCENT = { 0.16, 0.71, 0.96 }
local MAX_RECENT = 30

local window

---------------------------------------------------------------------------
-- Small flat widgets
---------------------------------------------------------------------------
local function Fill(parent, layer, r, g, b, a)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetAllPoints()
    texture:SetColorTexture(r, g, b, a or 1)
    return texture
end

local function Label(parent, text, font, r, g, b)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    label:SetText(text or "")
    if r then label:SetTextColor(r, g, b) end
    return label
end

local function CreateSwitch(parent, title, description, key, onChange)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(WIDTH - SIDEBAR - 40, 40)
    local hover = Fill(row, "HIGHLIGHT", 1, 1, 1, 0.04)
    hover:SetPoint("TOPLEFT", -8, 0)
    Label(row, title):SetPoint("TOPLEFT", 0, -5)
    Label(row, description, "GameFontHighlightSmall", 0.6, 0.62, 0.68):SetPoint("TOPLEFT", 0, -22)
    local track = CreateFrame("Frame", nil, row)
    track:SetSize(36, 18)
    track:SetPoint("RIGHT", -4, 0)
    local color = Fill(track, "BACKGROUND", 0.25, 0.27, 0.32)
    local knob = track:CreateTexture(nil, "ARTWORK")
    knob:SetSize(14, 14)
    knob:SetColorTexture(1, 1, 1, 1)
    row.key = key
    function row.Sync()
        local on = ns.db[key]
        knob:ClearAllPoints()
        knob:SetPoint(on and "RIGHT" or "LEFT", on and -2 or 2, 0)
        if on then color:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
        else color:SetColorTexture(0.25, 0.27, 0.32, 1) end
    end
    row:SetScript("OnClick", function()
        ns.db[key] = not ns.db[key]
        ns.Refresh()
        if onChange then onChange() end
        window.Sync()
    end)
    return row
end

local function CreateSlider(parent, width, height, orientation)
    local slider = CreateFrame("Slider", nil, parent)
    slider:SetOrientation(orientation)
    slider:SetSize(width, height)
    Fill(slider, "BACKGROUND", 1, 1, 1, 0.08)
    local thumb = slider:CreateTexture(nil, "ARTWORK")
    thumb:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    if orientation == "VERTICAL" then thumb:SetSize(width, 44) else thumb:SetSize(10, height + 8) end
    slider:SetThumbTexture(thumb)
    slider:EnableMouse(true)
    return slider
end

---------------------------------------------------------------------------
-- Favourites and recently used
---------------------------------------------------------------------------
function ns.ToggleFavourite(emote)
    ns.db.favourites[emote.name] = not ns.db.favourites[emote.name] or nil
end

function ns.AddRecent(emote)
    local recent = ns.db.recent
    for index = #recent, 1, -1 do
        if recent[index] == emote.name then table.remove(recent, index) end
    end
    table.insert(recent, 1, emote.name)
    recent[MAX_RECENT + 1] = nil
    if window and window:IsShown() and window.tab == "recent" then window.Reload() end
end

function ns.EmotesForTab(tab, query)
    local found = ns.Search(query)
    if tab == "all" then return found end
    local result = {}
    if tab == "favourites" then
        for _, emote in ipairs(found) do
            if ns.db.favourites[emote.name] then result[#result + 1] = emote end
        end
    else
        local matches = {}
        for _, emote in ipairs(found) do matches[emote] = true end
        for _, name in ipairs(ns.db.recent) do
            local emote = ns.byName[name]
            if emote and matches[emote] then result[#result + 1] = emote end
        end
    end
    return result
end

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------
local function CreateBrowser(parent)
    local page = CreateFrame("Frame", nil, parent)
    page:SetPoint("TOPLEFT", SIDEBAR, 0)
    page:SetPoint("BOTTOMRIGHT")

    local search = CreateFrame("EditBox", nil, page)
    search:SetPoint("TOPLEFT", 14, -14)
    search:SetSize(CELL * COLUMNS - 50, 26)
    search:SetFontObject("GameFontHighlight")
    search:SetTextInsets(10, 10, 0, 0)
    search:SetAutoFocus(false)
    Fill(search, "BACKGROUND", 1, 1, 1, 0.07)
    local hint = Label(search, "Search emotes...", "GameFontDisable")
    hint:SetPoint("LEFT", 10, 0)
    search:SetScript("OnEscapePressed", function(self)
        if self:GetText() ~= "" then self:SetText("") else self:ClearFocus() end
    end)
    search:SetScript("OnEnterPressed", search.ClearFocus)

    local buttons, results, offset = {}, {}, 0
    local scroll = CreateSlider(page, 6, CELL * ROWS - 4, "VERTICAL")
    scroll:SetPoint("TOPRIGHT", -8, -52)
    scroll:SetValueStep(1)
    scroll:SetObeyStepOnDrag(true)

    local empty = Label(page, "", "GameFontDisable")
    empty:SetPoint("CENTER", 0, 20)

    -- Footer: a large preview of the emote under the mouse.
    local footer = CreateFrame("Frame", nil, page)
    footer:SetPoint("BOTTOMLEFT")
    footer:SetPoint("BOTTOMRIGHT")
    footer:SetHeight(82)
    Fill(footer, "BACKGROUND", 0, 0, 0, 0.25)
    local preview = ns.CreateEmoteButton(footer, 64, function() end)
    preview:SetPoint("LEFT", 14, 0)
    preview:EnableMouse(false)
    local name = Label(footer, "", "GameFontNormalLarge", 1, 1, 1)
    name:SetPoint("TOPLEFT", 92, -20)
    local help = Label(footer, "", "GameFontHighlightSmall", 0.6, 0.62, 0.68)
    help:SetPoint("TOPLEFT", 92, -44)

    local function Preview(emote)
        if not emote then
            ns.ShowEmote(preview, nil)
            name:SetText("")
            help:SetText("Point at an emote to preview it.")
            return
        end
        ns.ShowEmote(preview, emote, 60, GetTime())
        name:SetText(ns.Code(emote))
        help:SetText("Click to add to chat.  Right-click to "
            .. (ns.db.favourites[emote.name] and "remove from" or "add to") .. " favourites.")
    end

    local function Draw()
        local now = GetTime()
        for index, button in ipairs(buttons) do
            local emote = results[offset * COLUMNS + index]
            ns.ShowEmote(button, emote, CELL - 10, now)
            button.star:SetShown(emote ~= nil and ns.db.favourites[emote.name] == true)
        end
    end

    function page.Reload(keepOffset)
        results = ns.EmotesForTab(window.tab, search:GetText() or "")
        local last = math.max(0, math.ceil(#results / COLUMNS) - ROWS)
        offset = keepOffset and math.min(offset, last) or 0
        scroll:SetMinMaxValues(0, last)
        scroll:SetValue(offset)
        scroll:SetShown(last > 0)
        if #results > 0 then empty:SetText("")
        elseif (search:GetText() or "") ~= "" then empty:SetText("No emotes found")
        elseif window.tab == "favourites" then empty:SetText("Right-click an emote to add it here")
        else empty:SetText("Emotes you pick will show up here") end
        Draw()
    end

    for index = 1, COLUMNS * ROWS do
        local button = ns.CreateEmoteButton(page, CELL - 4, ns.InsertEmote)
        button:SetPoint("TOPLEFT", 14 + (index - 1) % COLUMNS * CELL,
            -52 - math.floor((index - 1) / COLUMNS) * CELL)
        button.star = button:CreateTexture(nil, "OVERLAY")
        button.star:SetSize(6, 6)
        button.star:SetPoint("TOPRIGHT", -2, -2)
        button.star:SetColorTexture(1, 0.82, 0.2, 1)
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:SetScript("OnClick", function(self, mouse)
            if mouse == "RightButton" then
                local emote = self.emote
                ns.ToggleFavourite(emote)
                page.Reload(true)
                Preview(emote)
            else
                ns.InsertEmote(self.emote)
            end
        end)
        button:SetScript("OnEnter", function(self) Preview(self.emote) end)
        button:SetScript("OnLeave", nil)
        buttons[index] = button
    end
    local animated = { preview }
    for _, button in ipairs(buttons) do animated[#animated + 1] = button end
    ns.AnimateAll(page, animated)
    Preview(nil)
    page.preview = preview

    scroll:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value + 0.5)
        if value ~= offset then
            offset = value
            Draw()
        end
    end)
    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel", function(_, delta) scroll:SetValue(offset - delta) end)
    search:SetScript("OnTextChanged", function(self)
        hint:SetShown(self:GetText() == "")
        page.Reload()
    end)
    return page
end

local function CreateSettings(parent)
    local page = CreateFrame("Frame", nil, parent)
    page:SetPoint("TOPLEFT", SIDEBAR, 0)
    page:SetPoint("BOTTOMRIGHT")
    Label(page, "Settings", "GameFontNormalLarge", 1, 1, 1):SetPoint("TOPLEFT", 20, -18)

    page.switches = {
        CreateSwitch(page, "Show emotes", "Turn emote names in chat into pictures", "enabled"),
        CreateSwitch(page, "Animate emotes", "Turn off to show still pictures", "animate"),
        CreateSwitch(page, "Speech bubbles", "Also show emotes in bubbles above characters", "bubbles"),
        CreateSwitch(page, "Everyday words without colons", "Let words like ok, hi and classic become emotes", "words"),
        CreateSwitch(page, "Minimap button", "You can also open this window with /7tv", "minimap",
            function() ns.UpdateMinimapButton() end),
    }
    for index, switch in ipairs(page.switches) do
        switch:SetPoint("TOPLEFT", 20, -48 - (index - 1) * 46)
    end

    Label(page, "Emote size"):SetPoint("TOPLEFT", 20, -292)
    local value = Label(page, "", "GameFontHighlight", ACCENT[1], ACCENT[2], ACCENT[3])
    value:SetPoint("TOPRIGHT", -24, -292)
    local slider = CreateSlider(page, WIDTH - SIDEBAR - 44, 6, "HORIZONTAL")
    slider:SetPoint("TOPLEFT", 20, -318)
    slider:SetMinMaxValues(12, 64)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)

    local box = CreateFrame("Frame", nil, page)
    box:SetPoint("BOTTOMLEFT", 20, 16)
    box:SetPoint("BOTTOMRIGHT", -20, 16)
    box:SetHeight(104)
    Fill(box, "BACKGROUND", 0, 0, 0, 0.35)
    Label(box, "Preview", "GameFontHighlightSmall", 0.6, 0.62, 0.68):SetPoint("TOPLEFT", 10, -8)
    local sample = Label(box, "", "ChatFontNormal")
    sample:SetPoint("LEFT", 10, -8)
    page.sample = sample

    local sampleText = "|cffaad372[Party]|r nice pull"
    for index, emote in ipairs({ ns.byName.KEKW or false, ns.byName.catJAM or false, ns.byName.ok or false }) do
        if emote and index <= 3 then sampleText = sampleText .. " " .. emote.name end
    end
    sample:SetText(sampleText)

    slider:SetScript("OnValueChanged", function(_, size)
        size = math.floor(size + 0.5)
        value:SetText(size)
        if size ~= ns.db.size then
            ns.db.size = size
            ns.Refresh()
        end
    end)
    local elapsed = 0
    page:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < 0.05 then return end
        elapsed = 0
        ns.UpdateFontString(sample, GetTime(), true)
    end)
    function page.Sync()
        for _, switch in ipairs(page.switches) do switch.Sync() end
        slider:SetValue(ns.db.size)
        value:SetText(ns.db.size)
    end
    return page
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local TABS = {
    { "all", "All emotes" }, { "favourites", "Favourites" }, { "recent", "Recent" }, { "settings", "Settings" },
}

local function CreateWindow()
    window = CreateFrame("Frame", "SevenTVEmotesWindow", UIParent)
    window:SetSize(WIDTH, HEIGHT)
    window:SetFrameStrata("DIALOG")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint()
        ns.db.position = { point, relative, x, y }
    end)
    local position = ns.db.position
    if position[1] then window:SetPoint(position[1], UIParent, position[2], position[3], position[4])
    else window:SetPoint("CENTER") end
    tinsert(UISpecialFrames, "SevenTVEmotesWindow") -- Escape closes it

    local border = window:CreateTexture(nil, "BACKGROUND", nil, -8)
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    border:SetColorTexture(0.22, 0.24, 0.3, 1)
    Fill(window, "BACKGROUND", 0.075, 0.08, 0.1, 1)

    local sidebar = CreateFrame("Frame", nil, window)
    sidebar:SetPoint("TOPLEFT")
    sidebar:SetPoint("BOTTOMLEFT")
    sidebar:SetWidth(SIDEBAR)
    Fill(sidebar, "BACKGROUND", 0.045, 0.05, 0.065, 1)
    local logo = sidebar:CreateTexture(nil, "ARTWORK")
    logo:SetSize(56, 56)
    logo:SetPoint("TOP", 0, -12)
    logo:SetTexture(MEDIA .. "Logo.tga")
    Label(sidebar, "Emotes", "GameFontNormalLarge", 1, 1, 1):SetPoint("TOP", 0, -68)
    Label(sidebar, #ns.emotes .. " emotes", "GameFontHighlightSmall", 0.45, 0.47, 0.53):SetPoint("BOTTOM", 0, 12)

    window.tab = "all"
    window.tabs = {}
    local browser = CreateBrowser(window)
    local settings = CreateSettings(window)
    window.browser, window.settings = browser, settings
    window.Reload = browser.Reload

    function window.Sync()
        for _, tab in ipairs(window.tabs) do
            local selected = tab.key == window.tab
            tab.mark:SetShown(selected)
            tab.back:SetShown(selected)
            tab.label:SetAlpha(selected and 1 or 0.65)
        end
        settings.Sync()
    end
    function window.Select(key)
        window.tab = key
        browser:SetShown(key ~= "settings")
        settings:SetShown(key == "settings")
        if key ~= "settings" then browser.Reload() end
        window.Sync()
    end

    for index, info in ipairs(TABS) do
        local tab = CreateFrame("Button", nil, sidebar)
        tab:SetSize(SIDEBAR, 34)
        tab:SetPoint("TOPLEFT", 0, -100 - (index - 1) * 36)
        tab.key = info[1]
        tab.back = Fill(tab, "BACKGROUND", 1, 1, 1, 0.07)
        Fill(tab, "HIGHLIGHT", 1, 1, 1, 0.05)
        tab.mark = tab:CreateTexture(nil, "ARTWORK")
        tab.mark:SetSize(3, 34)
        tab.mark:SetPoint("LEFT")
        tab.mark:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
        tab.label = Label(tab, info[2])
        tab.label:SetPoint("LEFT", 18, 0)
        tab:SetScript("OnClick", function() window.Select(info[1]) end)
        window.tabs[index] = tab
    end

    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetFrameLevel(window:GetFrameLevel() + 20)
    close:SetScript("OnClick", function() window:Hide() end)

    window.Select("all")
end

-- Opens or closes the window; with a tab, always opens it there.
function ns.ToggleWindow(tab)
    local created = not window
    if created then CreateWindow() end
    if tab then
        window.Select(tab)
        window:Show()
    elseif created or not window:IsShown() then
        if window.tab ~= "settings" then window.Reload() end
        window.Sync()
        window:Show()
    else
        window:Hide()
    end
end

-- Called by the game's AddOns dropdown on the minimap.
function SevenTVEmotes_Toggle(_, mouse)
    ns.ToggleWindow(mouse == "RightButton" and "settings" or nil)
end

-- Entry under Options > AddOns.
function ns.RegisterOptions()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local panel = CreateFrame("Frame")
    panel:Hide()
    local logo = panel:CreateTexture(nil, "ARTWORK")
    logo:SetSize(64, 64)
    logo:SetPoint("TOPLEFT", 16, -16)
    logo:SetTexture(MEDIA .. "Icon.tga")
    Label(panel, "7TV Emotes", "GameFontNormalLarge", 1, 1, 1):SetPoint("TOPLEFT", 92, -24)
    Label(panel, "Type an emote's name in chat, or /7tv to browse them all."):SetPoint("TOPLEFT", 92, -48)
    for index, info in ipairs({ { "Open settings", "settings" }, { "Browse emotes", "all" } }) do
        local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        button:SetSize(140, 26)
        button:SetPoint("TOPLEFT", 16 + (index - 1) * 150, -96)
        button:SetText(info[1])
        button:SetScript("OnClick", function() ns.ToggleWindow(info[2]) end)
    end
    Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(panel, "7TV Emotes"))
end

---------------------------------------------------------------------------
-- Minimap button
---------------------------------------------------------------------------
local minimapButton

-- Some addons collect minimap buttons into their own panel and place them there.
local function OnMinimap()
    return minimapButton:GetParent() == Minimap
end

local function PlaceMinimapButton()
    local angle = math.rad(ns.db.minimapAngle)
    local radius = Minimap:GetWidth() / 2 + 6
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function FollowCursor()
    if not OnMinimap() then return end
    local x, y = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    local centerX, centerY = Minimap:GetCenter()
    ns.db.minimapAngle = math.deg(math.atan2(y / scale - centerY, x / scale - centerX))
    PlaceMinimapButton()
end

function ns.UpdateMinimapButton()
    if not Minimap then return end
    if not minimapButton then
        if not ns.db.minimap then return end
        local button = CreateFrame("Button", "SevenTVEmotesMinimapButton", Minimap)
        minimapButton = button
        button:SetSize(31, 31)
        button:SetFrameStrata("MEDIUM")
        button:SetFrameLevel(8)
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:RegisterForDrag("LeftButton")
        local back = button:CreateTexture(nil, "BACKGROUND")
        back:SetSize(24, 24)
        back:SetPoint("CENTER")
        back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
        local icon = button:CreateTexture(nil, "ARTWORK")
        button.icon = icon
        icon:SetSize(18, 18)
        icon:SetPoint("CENTER")
        icon:SetTexture(MEDIA .. "Logo.tga")
        local ring = button:CreateTexture(nil, "OVERLAY")
        ring:SetSize(50, 50)
        ring:SetPoint("TOPLEFT")
        ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
        button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
        button:SetScript("OnClick", function(_, mouse)
            ns.ToggleWindow(mouse == "RightButton" and "settings" or nil)
        end)
        button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", FollowCursor) end)
        button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText("7TV Emotes")
            GameTooltip:AddLine("Click: emotes", 1, 1, 1)
            GameTooltip:AddLine("Right-click: settings", 1, 1, 1)
            if OnMinimap() then GameTooltip:AddLine("Drag: move this button", 1, 1, 1) end
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        PlaceMinimapButton()
    end
    minimapButton:SetShown(ns.db.minimap)
end
