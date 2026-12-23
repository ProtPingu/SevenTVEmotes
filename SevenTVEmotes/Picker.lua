local addonName, ns = ...

local MAX_SUGGESTIONS = 8

local function Locked()
    return C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
end

-- Prefix matches first, then matches anywhere in the name.
function ns.Search(query, limit)
    query = query:lower()
    local first, rest = {}, {}
    for _, emote in ipairs(ns.emotes) do
        local at = emote.lower:find(query, 1, true)
        if at == 1 then first[#first + 1] = emote
        elseif at then rest[#rest + 1] = emote end
    end
    for _, emote in ipairs(rest) do first[#first + 1] = emote end
    while limit and #first > limit do first[#first] = nil end
    return first
end

function ns.InsertEmote(emote)
    if Locked() then
        ns.Print("the game doesn't let addons use chat right now. You can still type " .. ns.Code(emote) .. ".")
        return
    end
    local util = ChatFrameUtil or {}
    local getActive = util.GetActiveWindow or ChatEdit_GetActiveWindow
    local open = util.OpenChat or ChatFrame_OpenChat
    local box = getActive()
    if not box then
        -- The game applies this text on the next frame, replacing anything
        -- inserted before then, so the emote has to be part of it.
        open(ns.Code(emote) .. " ")
        ns.AddRecent(emote)
        return
    end
    box:SetFocus()
    local text = box:GetText()
    if ns.IsSecret(text) then return end
    local before = text:sub(1, box:GetCursorPosition())
    box:Insert((before:find("%S$") and " " or "") .. ns.Code(emote) .. " ")
    ns.AddRecent(emote)
end

function ns.ShowEmote(button, emote, size, now)
    button.emote = emote
    if not emote then button:Hide() return end
    local width, height = size, size * emote.cellH / emote.cellW
    if height > size then width, height = size * emote.cellW / emote.cellH, size end
    button.icon:SetSize(width, height)
    button.icon:SetTexture(emote.texture)
    ns.Animate(button, now)
    button:Show()
end

function ns.Animate(button, now)
    local emote = button.emote
    if not emote then return end
    local left, right, top, bottom = ns.FrameRect(emote, now)
    button.icon:SetTexCoord(left / emote.sheetW, right / emote.sheetW, top / emote.sheetH, bottom / emote.sheetH)
end

function ns.CreateEmoteButton(parent, size, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(size, size)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("CENTER")
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.15)
    button:SetScript("OnClick", function(self) onClick(self.emote) end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(ns.Code(self.emote))
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return button
end

function ns.AnimateAll(frame, buttons)
    local elapsed = 0
    frame:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < 0.05 then return end
        elapsed = 0
        local now = GetTime()
        for _, button in ipairs(buttons) do
            if button:IsShown() then ns.Animate(button, now) end
        end
    end)
end

---------------------------------------------------------------------------
-- Suggestions while typing ":kek", and an emote button beside the chat box
---------------------------------------------------------------------------
local suggestions

-- Splits "gg :kek" into "gg " and "kek"; nil when nothing should be suggested.
function ns.PendingWord(text)
    if text:sub(1, 1) == "/" then return nil end
    local start, query = text:match("^(.-):([^%s:|]+)$")
    if not start or #query < 2 or start:find("%S$") then return nil end
    return start, query
end

local function Suggest(box)
    if not suggestions then
        suggestions = CreateFrame("Frame", nil, UIParent)
        suggestions:SetFrameStrata("DIALOG")
        local background = suggestions:CreateTexture(nil, "BACKGROUND")
        background:SetAllPoints()
        background:SetColorTexture(0, 0, 0, 0.85)
        suggestions.buttons = {}
        for index = 1, MAX_SUGGESTIONS do
            local button = ns.CreateEmoteButton(suggestions, 34, function(emote)
                local current = suggestions.box
                local text = current:GetText()
                if ns.IsSecret(text) or Locked() then return end
                local start = ns.PendingWord(text)
                if start then
                    current:SetText(start .. ns.Code(emote) .. " ")
                    ns.AddRecent(emote)
                end
            end)
            button:SetPoint("LEFT", 4 + (index - 1) * 36, 0)
            suggestions.buttons[index] = button
        end
        ns.AnimateAll(suggestions, suggestions.buttons)
    end
    local text = box:GetText()
    local query
    if not ns.IsSecret(text) and type(text) == "string" and ns.db.enabled and not Locked() then
        local _
        _, query = ns.PendingWord(text)
    end
    local found = query and ns.Search(query, MAX_SUGGESTIONS) or {}
    if #found == 0 then suggestions:Hide() return end
    local now = GetTime()
    for index, button in ipairs(suggestions.buttons) do ns.ShowEmote(button, found[index], 30, now) end
    suggestions.box = box
    suggestions:SetSize(#found * 36 + 6, 40)
    suggestions:ClearAllPoints()
    suggestions:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 0, 4)
    suggestions:Show()
end

local function HideSuggestions()
    if suggestions then suggestions:Hide() end
end

local attached = {}
function ns.AttachEditBox(box)
    if not box or attached[box] then return end
    attached[box] = true
    box:HookScript("OnTextChanged", Suggest)
    box:HookScript("OnHide", HideSuggestions)
    box:HookScript("OnEditFocusLost", HideSuggestions)

    local opener = ns.CreateEmoteButton(box, 26, function() ns.ToggleWindow() end)
    opener:SetPoint("LEFT", box, "RIGHT", 2, 0)
    opener:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("7TV emotes")
        GameTooltip:Show()
    end)
    opener.icon:SetSize(22, 22)
    opener.icon:SetTexture("Interface\\AddOns\\" .. addonName .. "\\Media\\Icon.tga")
end
