-- DMme: Buttons, quick replies, emoji picker, whisper windows and tabs.
-- Part of DMme; loads after the files before it in DMme.toc and shares
-- names with them through the addon namespace (ns).
local ADDON, ns = ...

-- from earlier files (these never change after loading)
local ApplyUIAccent = ns.ApplyUIAccent
local BACKDROP_TEMPLATE = ns.BACKDROP_TEMPLATE
local BNInfo = ns.BNInfo
local BNResolve = ns.BNResolve
local C = ns.C
local ClassRGB = ns.ClassRGB
local Colorize = ns.Colorize
local Emoji = ns.Emoji
local FLAT = ns.FLAT
local FormatEntry = ns.FormatEntry
local FullName = ns.FullName
local Lower = ns.Lower
local GuildInviteName = ns.GuildInviteName
local HEADER_H = ns.HEADER_H
local HandleLink = ns.HandleLink
local IsBN = ns.IsBN
local IsGameStyle = ns.IsGameStyle
local KeyColorize = ns.KeyColorize
local KeyHighlight = ns.KeyHighlight
local KeyInfo = ns.KeyInfo
local KeyRGB = ns.KeyRGB
local KeyUnread = ns.KeyUnread
local L = ns.L
local MEDIA_GEAR = ns.MEDIA_GEAR
local OnTheme = ns.OnTheme
local PartyInviteName = ns.PartyInviteName
local Print = ns.Print
local SendWhisperTo = ns.SendWhisperTo
local ShortName = ns.ShortName
local ShowPlayerMenu = ns.ShowPlayerMenu
local Skin = ns.Skin
local SkinHeader = ns.SkinHeader
local TOOLTIP_BD = ns.TOOLTIP_BD
local UIAccent = ns.UIAccent
local WHITE = ns.WHITE
local WhoName = ns.WhoName
local msgFont = ns.msgFont
local windows = ns.windows

----------------------------------------------------------------------
-- Widgets
----------------------------------------------------------------------
-- Every DMme tooltip has the same layout: a white title (players in their
-- class colour), light grey text, then the controls as "input ... action"
-- with the input in gold. One or two controls are always shown. A longer
-- list waits behind "Hold Shift for controls", so the tooltip stays small.
local MAX_PLAIN_CONTROLS = 2
local tipOwner, tipAnchor, tipDraw -- the tooltip on screen, to draw again when Shift changes

-- controls: { { "Right-click", "close tab" }, ... }
local function AddControls(controls)
    if not controls or #controls == 0 then return end
    if GameTooltip:NumLines() > 1 then GameTooltip:AddLine(" ") end
    if #controls > MAX_PLAIN_CONTROLS and not IsShiftKeyDown() then
        GameTooltip:AddLine(L["Hold Shift for controls"], 0.6, 0.6, 0.65)
        return
    end
    for _, c in ipairs(controls) do
        GameTooltip:AddDoubleLine(L[c[1]], L[c[2]], 1, 0.82, 0, 0.8, 0.8, 0.8)
    end
end

-- draw() fills the tooltip; it runs again when Shift is pressed or let go.
local function OpenTooltip(owner, anchor, draw)
    tipOwner, tipAnchor, tipDraw = owner, anchor, draw
    GameTooltip:SetOwner(owner, anchor)
    draw()
    GameTooltip:Show()
end

local function HideTooltip()
    tipOwner, tipDraw = nil, nil
    GameTooltip:Hide()
end

local shiftWatch = CreateFrame("Frame")
shiftWatch:RegisterEvent("MODIFIER_STATE_CHANGED")
local function RedrawTooltip(_, _, key)
    if not tipOwner or (key ~= "LSHIFT" and key ~= "RSHIFT") then return end
    -- only while it is still ours: another addon may be using GameTooltip now
    if not (GameTooltip:IsShown() and GameTooltip:IsOwned(tipOwner)) then return end
    OpenTooltip(tipOwner, tipAnchor, tipDraw)
end
shiftWatch:SetScript("OnEvent", RedrawTooltip)

-- title / text / controls are English; translated through ns.L (Locales.lua)
local function ShowTooltip(owner, title, text, controls)
    OpenTooltip(owner, "ANCHOR_TOP", function()
        GameTooltip:SetText(L[title], 1, 1, 1)
        if text then GameTooltip:AddLine(L[text], 0.8, 0.8, 0.8, true) end
        AddControls(controls)
    end)
end

-- Who a conversation is with: name, level, race and class, guild, zone.
-- whoHint: say that the Who button finds what is missing.
local function ShowPlayerTooltip(owner, anchor, key, controls, whoHint)
    OpenTooltip(owner, anchor, function()
        local r, g, b = KeyRGB(key)
        GameTooltip:SetText(ShortName(key), r or 1, g or 1, b or 1)
        local p = ns.DB.profiles[key]
        local _, locClass, locRace, level = KeyInfo(key)
        local parts = {}
        if level then parts[#parts + 1] = "Level " .. level end
        if locRace then parts[#parts + 1] = locRace end
        if locClass then parts[#parts + 1] = locClass end
        if #parts > 0 then GameTooltip:AddLine(table.concat(parts, " "), 1, 1, 1) end
        if p then
            if p.guild and p.guild ~= "" then GameTooltip:AddLine("<" .. p.guild .. ">", 0.25, 1, 0.25) end
            if p.zone and p.zone ~= "" then GameTooltip:AddLine(p.zone, 0.8, 0.8, 0.8) end
            local ago = math.floor((time() - (p.t or time())) / 60)
            GameTooltip:AddLine("From /who " .. (ago < 1 and "just now" or (ago .. " min ago")), 0.6, 0.6, 0.65)
        elseif locClass and whoHint then
            GameTooltip:AddLine(level and "Click Who for guild and zone." or "Click Who for level, guild and zone.", 0.6, 0.6, 0.65)
        end
        AddControls(controls)
    end)
end

-- Flat button with hover highlight and optional tooltip.
-- opts: { width, tooltip, tooltipText, controls, bare (no background), hoverColor }
local function FlatButton(parent, text, opts)
    opts = opts or {}
    local b = CreateFrame("Button", nil, parent, BACKDROP_TEMPLATE)
    local function normal()
        if opts.bare then
            b:SetBackdropColor(0, 0, 0, 0)
            b:SetBackdropBorderColor(0, 0, 0, 0)
        else
            b:SetBackdropColor(unpack(C.button))
            b:SetBackdropBorderColor(unpack(C.border))
        end
        b.label:SetTextColor(unpack(C.btnText))
    end
    b.cwFlat = true
    b.label = b:CreateFontString(nil, "OVERLAY", opts.font or "GameFontHighlightSmall")
    b.label:SetPoint("CENTER")
    b.label:SetText(L[text])
    b:SetSize(opts.width or (b.label:GetStringWidth() + 18), opts.height or 20)
    OnTheme(function(classic)
        b:SetBackdrop((classic and not opts.bare) and TOOLTIP_BD or FLAT)
        normal()
    end)

    b:SetScript("OnEnter", function(self)
        local hc = opts.hoverColor or self.accent or { UIAccent() }
        self:SetBackdropColor(unpack(C.buttonHi))
        self:SetBackdropBorderColor(hc[1], hc[2], hc[3], 1)
        self.label:SetTextColor(1, 1, 1)
        if opts.tooltip then ShowTooltip(self, opts.tooltip, opts.tooltipText, opts.controls) end
    end)
    b:SetScript("OnLeave", function()
        normal()
        HideTooltip()
    end)
    b:SetScript("OnMouseDown", function(self) self.label:SetPoint("CENTER", 1, -1) end)
    b:SetScript("OnMouseUp", function(self) self.label:SetPoint("CENTER", 0, 0) end)
    return b
end

-- Small icon button for a whisper window's header: grey until hovered,
-- then full colour with a tooltip (like the gear). `f` is the window.
local function IconButton(f, texture, title, tip, onClick, id, controls)
    local b = CreateFrame("Button", nil, f)
    b:SetSize(16, 16)
    b.id = id
    local t = b:CreateTexture(nil, "ARTWORK")
    t:SetAllPoints()
    t:SetTexture(texture)
    t:SetDesaturated(true)
    t:SetAlpha(0.75)
    b:SetScript("OnEnter", function(self)
        t:SetDesaturated(false); t:SetAlpha(1)
        ShowTooltip(self, title, tip, controls)
    end)
    b:SetScript("OnLeave", function() t:SetDesaturated(true); t:SetAlpha(0.75); HideTooltip() end)
    b:SetScript("OnMouseDown", function() t:SetPoint("TOPLEFT", 1, -1); t:SetPoint("BOTTOMRIGHT", 1, -1) end)
    b:SetScript("OnMouseUp", function() t:SetPoint("TOPLEFT", 0, 0); t:SetPoint("BOTTOMRIGHT", 0, 0) end)
    b:SetScript("OnClick", onClick)
    b:Hide()
    return b
end

----------------------------------------------------------------------
-- Quick replies: saved messages you can send with one click
-- (the "Replies" button in a whisper window). Stored in DB.replies.
----------------------------------------------------------------------
local MAX_REPLIES = 20
local DEFAULT_REPLIES = {
    "Thanks!",
    "On my way!",
    "Sorry, busy right now - I'll get back to you soon.",
    "Can't right now, maybe later.",
}
-- shared between files: ns.replyMenu
local REPLY_ROW_H = 20

local function Trim(s) return (s or ""):match("^%s*(.-)%s*$") end

local function CreateReplyMenu()
    local m = CreateFrame("Frame", "DMmeReplies", UIParent, BACKDROP_TEMPLATE)
    m:SetWidth(260)
    Skin(m, "list")
    m:SetFrameStrata("FULLSCREEN_DIALOG")
    m:SetToplevel(true)
    m:SetClampedToScreen(true)
    m:EnableMouse(true)
    m:Hide()
    tinsert(UISpecialFrames, "DMmeReplies")
    m.rows = {}

    local title = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", 10, -8)
    title:SetText("Quick replies")
    local hint = m:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPRIGHT", -10, -8)
    m.hint = hint -- text set in Refresh (depends on the Shift-to-send setting)

    m.empty = m:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    m.empty:SetPoint("TOPLEFT", 10, -28)
    m.empty:SetPoint("RIGHT", -10, 0)
    m.empty:SetJustifyH("LEFT")
    m.empty:SetText("No saved replies yet.")

    -- save whatever is typed in the whisper box as a new quick reply
    local add = FlatButton(m, "+ Save typed text", { tooltip = "Save a quick reply",
        tooltipText = "Type a message in the whisper box, then click this to save it as a quick reply." })
    add:SetPoint("BOTTOMLEFT", 8, 8)
    add:SetPoint("BOTTOMRIGHT", -8, 8)
    add:SetScript("OnClick", function()
        local f = m.owner
        if not f then return end
        local text = Trim(f.edit:GetText())
        if text == "" then
            Print("Type the reply in the whisper box first, then click |cffffd100+ Save typed text|r.")
            f.edit:SetFocus()
            return
        end
        for _, r in ipairs(ns.DB.replies) do
            if r == text then Print("That reply is already saved."); return end
        end
        if #ns.DB.replies >= MAX_REPLIES then
            Print("You can save up to " .. MAX_REPLIES .. " quick replies. Delete one first (the x next to it).")
            return
        end
        tinsert(ns.DB.replies, text)
        f.edit:SetText("")
        m:Refresh()
    end)

    local function Row(i)
        local row = m.rows[i]
        if row then return row end
        row = CreateFrame("Button", nil, m, BACKDROP_TEMPLATE)
        row:SetHeight(REPLY_ROW_H)
        row:SetPoint("TOPLEFT", 4, -(24 + (i - 1) * REPLY_ROW_H))
        row:SetPoint("TOPRIGHT", -4, -(24 + (i - 1) * REPLY_ROW_H))
        row:SetBackdrop({ bgFile = WHITE })
        row:SetBackdropColor(0, 0, 0, 0)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.text:SetPoint("LEFT", 8, 0)
        row.text:SetPoint("RIGHT", -58, 0)
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(false)
        row.del = FlatButton(row, "x", { bare = true, width = 18, height = 18, hoverColor = { 0.9, 0.25, 0.25 },
            tooltip = "Delete", tooltipText = "Remove this quick reply." })
        row.del:SetPoint("RIGHT", -2, 0)
        row.del:SetScript("OnClick", function()
            tremove(ns.DB.replies, row.index)
            m:Refresh()
        end)
        -- move up / down
        local function Arrow(up)
            local a = CreateFrame("Button", nil, row)
            a:SetSize(16, 16)
            local base = up and "Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-" or "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-"
            a:SetNormalTexture(base .. "Up")
            a:SetPushedTexture(base .. "Down")
            a:SetDisabledTexture(base .. "Disabled")
            a:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
            a:SetScript("OnClick", function()
                local idx = row.index
                local j = up and idx - 1 or idx + 1
                local list = ns.DB.replies
                if list[idx] and list[j] then
                    list[idx], list[j] = list[j], list[idx]
                    m:Refresh()
                end
            end)
            a:SetScript("OnEnter", function(self) ShowTooltip(self, up and "Move up" or "Move down") end)
            a:SetScript("OnLeave", function() HideTooltip() end)
            return a
        end
        row.down = Arrow(false)
        row.down:SetPoint("RIGHT", row.del, "LEFT", -1, 0)
        row.up = Arrow(true)
        row.up:SetPoint("RIGHT", row.down, "LEFT", 0, 0)
        row:SetScript("OnEnter", function(self)
            self:SetBackdropColor(1, 1, 1, 0.08)
            -- the whole reply; what the clicks do is written at the top of the list
            OpenTooltip(self, "ANCHOR_RIGHT", function()
                GameTooltip:SetText(self.reply or "", 1, 1, 1, 1, true)
            end)
        end)
        row:SetScript("OnLeave", function(self)
            self:SetBackdropColor(0, 0, 0, 0)
            HideTooltip()
        end)
        row:SetScript("OnClick", function(self, button)
            local f = m.owner
            if not (f and self.reply) then return end
            m:Hide()
            local send
            if ns.DB.replyShiftSend then
                -- safety on: only Shift + left-click sends
                send = button == "LeftButton" and IsShiftKeyDown()
            else
                send = button == "LeftButton" and not IsShiftKeyDown()
            end
            if not send then
                f.edit:SetText(self.reply)
                f.edit:SetFocus()
                f.edit:SetCursorPosition(#self.reply)
            else
                SendWhisperTo(f.key, self.reply)
            end
        end)
        m.rows[i] = row
        return row
    end

    function m:Refresh()
        self.hint:SetText(ns.DB.replyShiftSend and "click: edit   shift-click: send" or "click: send   right-click: edit")
        local n = #ns.DB.replies
        for i = 1, n do
            local row = Row(i)
            row.index = i
            row.reply = ns.DB.replies[i]
            row.text:SetText(Emoji.Render(ns.DB.replies[i]))
            row.up:SetEnabled(i > 1)
            row.down:SetEnabled(i < n)
            row:Show()
        end
        for i = n + 1, #self.rows do self.rows[i]:Hide() end
        self.empty:SetShown(n == 0)
        self:SetHeight(24 + math.max(n, 1) * REPLY_ROW_H + 36)
    end

    ns.replyMenu = m
    return m
end

-- Open/close the quick reply list for whisper window f, under `anchor`.
local function ToggleReplies(f, anchor)
    local m = ns.replyMenu or CreateReplyMenu()
    if m:IsShown() and m.owner == f then m:Hide(); return end
    m.owner, m.anchor = f, anchor
    m:SetScale(ns.DB.scale or 1)
    m:ClearAllPoints()
    if anchor:GetParent() == f then
        m:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 4, -6) -- header icon (right side of the window)
    else
        m:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    end
    m:Refresh()
    m:Show()
    m:Raise()
end

-- Emoji picker: a grid of every emoji; clicking one types its shortcut into
-- the whisper box (the other player sees the shortcut, e.g. ":fire:", unless
-- they use DMme too).
Emoji.COLS, Emoji.CELL = 8, 26
function Emoji.CreatePicker()
    local EMOJI_COLS, EMOJI_CELL = Emoji.COLS, Emoji.CELL
    local p = CreateFrame("Frame", "DMmeEmoji", UIParent, BACKDROP_TEMPLATE)
    local rows = math.ceil(#Emoji.LIST / EMOJI_COLS)
    p:SetSize(EMOJI_COLS * EMOJI_CELL + 12, rows * EMOJI_CELL + 12)
    Skin(p, "list")
    p:SetFrameStrata("FULLSCREEN_DIALOG")
    p:SetToplevel(true)
    p:SetClampedToScreen(true)
    p:EnableMouse(true)
    p:Hide()
    tinsert(UISpecialFrames, "DMmeEmoji")
    for i, e in ipairs(Emoji.LIST) do
        local b = CreateFrame("Button", nil, p)
        b:SetSize(EMOJI_CELL, EMOJI_CELL)
        local col, row = (i - 1) % EMOJI_COLS, math.floor((i - 1) / EMOJI_COLS)
        b:SetPoint("TOPLEFT", 6 + col * EMOJI_CELL, -6 - row * EMOJI_CELL)
        local t = b:CreateTexture(nil, "ARTWORK")
        t:SetPoint("TOPLEFT", 3, -3)
        t:SetPoint("BOTTOMRIGHT", -3, 3)
        t:SetTexture(Emoji.PATH .. e[1])
        b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        b:SetScript("OnEnter", function(self)
            ShowTooltip(self, table.concat(e[3], "   "))
        end)
        b:SetScript("OnLeave", function() HideTooltip() end)
        b:SetScript("OnClick", function()
            local f = p.owner
            if not f then return end
            local cur = f.edit:GetText() or ""
            local sep = (cur ~= "" and not cur:find("%s$")) and " " or ""
            f.edit:SetFocus()
            f.edit:Insert(sep .. e[3][1] .. " ")
            if not IsShiftKeyDown() then p:Hide() end -- Shift-click: pick several
        end)
    end
    Emoji.picker = p
    return p
end

function Emoji.TogglePicker(f, anchor)
    local p = Emoji.picker or Emoji.CreatePicker()
    if p:IsShown() and p.owner == f then p:Hide(); return end
    p.owner, p.anchor = f, anchor
    p:SetScale(ns.DB.scale or 1)
    p:ClearAllPoints()
    p:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 4, 4)
    p:Show()
    p:Raise()
end

-- Show/hide the picker button in a whisper window (follows the setting).
function Emoji.LayoutButton(f)
    local on = Emoji.On()
    f.emojiBtn:SetShown(on)
    ns.LayoutInput(f)
    if not on and Emoji.picker and Emoji.picker.owner == f then Emoji.picker:Hide() end
end

----------------------------------------------------------------------
-- Window
----------------------------------------------------------------------
-- Compact mode (Settings > Look): smaller header and less padding.
local COMPACT_HEADER_H = 26
-- game styles get a slightly taller header: the dialog border eats ~6px of it
local function HeaderH()
    local h = ns.DB.compact and COMPACT_HEADER_H or HEADER_H
    if IsGameStyle() then h = h + (ns.DB.compact and 4 or 2) end
    return h
end

-- Screen size in f's own coordinates (f may have its own scale).
local function ScreenSize(f)
    local s = UIParent:GetEffectiveScale() / f:GetEffectiveScale()
    return UIParent:GetWidth() * s, UIParent:GetHeight() * s
end

-- Anchor f's top-left corner at (left, top), measured from the screen's
-- bottom-left like GetLeft() / GetTop().
local function PlaceTopLeft(f, left, top)
    local _, sh = ScreenSize(f)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left, top - sh)
end

-- Tabbed mode keeps its tabs in groups: one group per tabbed window.
-- groups[1] is the main window; the others are tabs dragged off into
-- windows of their own (see "Tabbed mode" further down).
local groups, groupOf = {}, {} -- groupOf[key] = the group that has the key's tab

-- Saved from where the window actually is on screen, always as a TOPLEFT
-- anchor, so it is put back exactly there (ApplyPosition anchors a point
-- to the same point on UIParent).
local function SavePosition(f)
    local left, top = f:GetLeft(), f:GetTop()
    if not (left and top) then return end
    local _, sh = ScreenSize(f)
    local x, y = left, top - sh
    local w, h = f:GetWidth(), f.minimized and f.restoreHeight or f:GetHeight()
    if ns.DB.tabbed then
        -- each tabbed window has one spot shared by its tabs; the main
        -- window's spot is saved, the others last until /reload
        local p = { "TOPLEFT", x, y, w, h }
        local g = groupOf[f.key]
        if g then g.pos = p end
        if not g or g == groups[1] then ns.DB.tabPos = p end
    else
        ns.DB.positions[f.key] = { "TOPLEFT", x, y, w, h, f.minimized }
    end
end

-- Moving and resizing are done here, by following the cursor, instead of
-- WoW's StartMoving / StartSizing. WoW's drag state could get stuck during
-- a long session and make the window jump on the next drag until a /reload.
local MIN_W, MIN_H, MAX_W, MAX_H = 380, 170, 900, 700
local mover = CreateFrame("Frame")
local drag -- { f, sizing, plain, cx, cy, left, top, w, h, moved } while a drag is on
local MOVE_START = 3 -- pixels the mouse moves while held before a press moves the window
local lastMoved = 0 -- GetTime() when a move ended: the click that ends it is no click

-- A move starts at the press itself (see BeginMove) rather than with the
-- game's drag events, which only begin after the mouse has moved a little.
-- Until the mouse moves MOVE_START pixels it is just a click.
ns.JustMoved = function() return GetTime() - lastMoved < 0.3 end

-- Let DMme's other windows (History, Settings, small lists) be dragged the
-- same way, by pressing on any free spot of the window. Also raises it.
ns.MakeMovable = function(f)
    f:EnableMouse(true)
    f:SetScript("OnMouseDown", function(self, button)
        self:Raise()
        if button == "LeftButton" then ns.BeginMove(self, nil, true) end
    end)
    f:SetScript("OnMouseUp", function() ns.EndMove() end)
    -- hidden mid-drag (Escape): stop following the cursor
    f:HookScript("OnHide", function(self)
        if drag and drag.f == self then ns.EndMove() end
    end)
end

local function EndMove()
    local d = drag
    if not d then return end
    drag = nil
    mover:SetScript("OnUpdate", nil)
    if not (d.sizing or d.moved) then return end -- a click: nothing moved
    if d.moved then lastMoved = GetTime() end
    if d.plain then return end -- not a whisper window: it keeps no saved spot
    SavePosition(d.f)
    if ns.DB.tabbed and ns.RefreshTabs then ns.RefreshTabs() end
end

local function DragUpdate()
    local d = drag
    if not d or not IsMouseButtonDown("LeftButton") then EndMove(); return end
    local f = d.f
    local s = f:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    local dx, dy = cx / s - d.cx, cy / s - d.cy
    if not (d.sizing or d.moved) then
        if math.abs(dx) * s < MOVE_START and math.abs(dy) * s < MOVE_START then return end
        d.moved = true -- the window catches up with the pixels moved so far
        PlaceTopLeft(f, d.left, d.top) -- move from a plain top-left anchor
    end
    local sw, sh = ScreenSize(f)
    if d.sizing then
        -- top-left stays put; the bottom-right corner follows the cursor
        local w = math.max(MIN_W, math.min(MAX_W, d.w + dx, sw - d.left))
        local h = math.max(MIN_H, math.min(MAX_H, d.h - dy, d.top))
        f:SetSize(w, h)
    else
        local w, h = f:GetWidth(), f:GetHeight()
        local left = math.max(0, math.min(d.left + dx, sw - w))
        local top = math.min(sh, math.max(d.top + dy, h))
        PlaceTopLeft(f, left, top)
    end
end

local function BeginMove(f, sizing, plain)
    if drag then EndMove() end
    local left, top = f:GetLeft(), f:GetTop()
    if not (left and top) then return end
    local s = f:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    drag = {
        f = f, sizing = sizing, plain = plain, cx = cx / s, cy = cy / s,
        left = left, top = top, w = f:GetWidth(), h = f:GetHeight(),
    }
    if sizing then PlaceTopLeft(f, left, top) end -- size from a plain top-left anchor
    mover:SetScript("OnUpdate", DragUpdate)
end

-- Place a window: its tabbed window's spot, or its own saved spot.
local function ApplyPosition(f)
    local g = ns.DB.tabbed and groupOf[f.key]
    local p
    if ns.DB.tabbed then
        p = g and g.pos or ns.DB.tabPos
    else
        p = ns.DB.positions[f.key]
    end
    local w, h = ns.DB.width, ns.DB.height
    f:ClearAllPoints()
    if p then
        f:SetPoint(p[1], UIParent, p[1], p[2], p[3])
        w, h = p[4] or w, p[5] or h
    elseif ns.DB.tabbed then
        -- extra tabbed windows without a spot (after /dm reset) don't stack exactly
        local offset = 0
        if g and g ~= groups[1] then offset = 24 * ((ns.IndexOf(groups, g) or 1) - 1) end
        f:SetPoint("CENTER", UIParent, "CENTER", offset, -offset)
    else
        local offset = ((ns.windowCount - 1) % 8) * 24
        f:SetPoint("CENTER", UIParent, "CENTER", offset, -offset)
    end
    f:SetWidth(w)
    if f.minimized then
        f.restoreHeight = h
        f:SetHeight(HeaderH())
    else
        f:SetHeight(h)
    end
end

-- The box you type in: one line high, grows with the text up to
-- MAX_INPUT_LINES (less in a low window, so messages stay visible) and
-- scrolls after that. The message area above it makes room.
local MAX_INPUT_LINES = 6

-- scroll so the line with the cursor is in view
local function ScrollToCursor(f)
    local sf = f.inputScroll
    local height = f.inputShown or sf:GetHeight()
    local range = math.max(0, f.edit:GetHeight() - height)
    local top, y, h = sf:GetVerticalScroll(), f.cursorY or 0, f.cursorH or 0
    if y < top then
        top = y
    elseif y + h > top + height then
        top = y + h - height
    end
    sf:SetVerticalScroll(math.max(0, math.min(top, range)))
end

function ns.LayoutInput(f)
    local compact = ns.DB.compact
    local pad, gap, base = compact and 4 or 8, compact and 4 or 6, compact and 20 or 24
    local _, line = msgFont:GetFont()
    line = line or 14
    local textH = f.edit:GetText() == "" and line or math.max(line, f.edit:GetHeight())
    local maxH = math.min(MAX_INPUT_LINES * line + 8, f:GetHeight() - HeaderH() - 90)
    local boxH = base
    if textH > line * 1.5 then boxH = math.max(base, math.min(textH + 8, maxH)) end
    local shown = math.min(textH, boxH > base and boxH - 8 or boxH)
    f.inputShown = shown

    f.inputBox:SetHeight(boxH)
    f.inset:SetPoint("BOTTOMRIGHT", f.body, "BOTTOMRIGHT", -pad, pad + boxH + gap)

    -- emoji button and part counter stay on the bottom line
    local right = Emoji.On() and 26 or 8
    f.emojiBtn:ClearAllPoints()
    f.emojiBtn:SetPoint("BOTTOMRIGHT", -4, (base - 18) / 2)
    f.partCount:ClearAllPoints()
    f.partCount:SetPoint("RIGHT", f.inputBox, "BOTTOMRIGHT", -right, base / 2)
    if f.partCount:IsShown() then right = right + 24 end

    local v = (boxH - shown) / 2
    f.inputScroll:ClearAllPoints()
    f.inputScroll:SetPoint("TOPLEFT", 8, -v)
    f.inputScroll:SetPoint("BOTTOMRIGHT", -right, v)
    ScrollToCursor(f)
end

-- Screen pixels per unit of frame f.
local function PixelsPerUnit(f)
    local _, screenH
    if GetPhysicalScreenSize then _, screenH = GetPhysicalScreenSize() end
    if not screenH or screenH <= 0 then return 1 end
    return f:GetEffectiveScale() * screenH / 768
end

-- Lay out a whisper window: header size (compact mode), action buttons
-- (a row of text buttons under the header, or icons in the header next to
-- the gear) and the message / input areas. Called on creation and whenever
-- one of those settings changes.
local function LayoutButtons(f)
    local compact = ns.DB.compact
    local hh = HeaderH()
    local pad = compact and 4 or 8

    -- header
    -- Everything around the icon is measured in whole screen pixels. Parts of a
    -- pixel get rounded differently per edge, which makes the gaps uneven and
    -- one side of the class colour frame thicker than the others.
    local k = PixelsPerUnit(f)
    local function Px(units) return math.max(1, math.floor(units * k + 0.5)) end
    local game = IsGameStyle()
    local lineY = Px(hh - 1) -- top of the line under the header
    f.header:SetHeight(lineY / k - (f.header.pad or 1))
    f.accentLine:SetHeight(Px(1) / k)
    if f.minimized then f:SetHeight(hh) end
    -- the band starts where the window border ends; the game's dialog border
    -- covers 5 units
    local top = Px(game and 5 or 1)
    local ringPx = Px(compact and 18 or (game and 22 or 24))
    if (lineY - top - ringPx) % 2 == 1 then ringPx = ringPx - 1 end -- same gap above and below
    local gapPx = (lineY - top - ringPx) / 2
    local ring = ringPx / k
    local ringX = (game and top + gapPx or Px(6)) / k
    local ringY = (top + gapPx) / k
    local cy = ringY + ring / 2 -- middle of the header band, from the top of the frame
    f.iconRing:SetSize(ring, ring)
    f.iconRing:ClearAllPoints()
    f.iconRing:SetPoint("TOPLEFT", f, "TOPLEFT", ringX, -ringY)
    local edge = Px(1) / k
    for _, t in ipairs({ f.iconBack, f.icon }) do
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", edge, -edge)
        t:SetPoint("BOTTOMRIGHT", -edge, edge)
    end
    f.close:ClearAllPoints()
    f.close:SetPoint("RIGHT", f, "TOPRIGHT", -6, -cy)
    f.body:ClearAllPoints()
    f.body:SetPoint("TOPLEFT", 0, -hh)
    f.body:SetPoint("BOTTOMRIGHT", 0, 0)

    -- action buttons
    local icons = ns.DB.actionIcons
    local prevText, prevIcon, iconsW = nil, f.gear, 0
    for i, btn in ipairs(f.actionButtons) do
        local on = ns.DB.buttons[btn.id]
        btn:SetShown(on and not icons)
        if on and not icons then
            btn:ClearAllPoints()
            if prevText then
                btn:SetPoint("LEFT", prevText, "RIGHT", 4, 0)
            else
                btn:SetPoint("TOPLEFT", f.body, "TOPLEFT", pad, compact and -4 or -7)
            end
            prevText = btn
        end
        f.actionIcons[i]:Hide()
    end
    if icons then
        -- right to left from the gear, so they read in the same order as the text buttons
        for i = #f.actionIcons, 1, -1 do
            local ib = f.actionIcons[i]
            if ns.DB.buttons[ib.id] then
                ib:ClearAllPoints()
                ib:SetPoint("RIGHT", prevIcon, "LEFT", -5, 0)
                ib:Show()
                prevIcon = ib
                iconsW = iconsW + 21
            end
        end
    end

    -- name and subtitle stop before the header buttons (one line each, cut
    -- off with "..." when too long, so they never run into anything)
    local right = -(76 + iconsW)
    f.title:ClearAllPoints()
    f.subtitle:ClearAllPoints()
    -- the two lines need 23 units, also next to a smaller icon
    local textH = math.max(ring, 23)
    local over = (textH - ring) / 2
    f.subtitle:SetPoint("BOTTOMLEFT", f.iconRing, "BOTTOMRIGHT", 7, -over)
    f.subtitle:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", right, -(cy + textH / 2))
    if compact then
        -- one line: just the name, centred in the header (details are in its tooltip)
        f.title:SetPoint("LEFT", f.iconRing, "RIGHT", 7, 0)
        f.title:SetPoint("RIGHT", f, "TOPRIGHT", right, -cy)
        f.subtitle:Hide()
    else
        f.title:SetPoint("TOPLEFT", f.iconRing, "TOPRIGHT", 7, over)
        f.title:SetPoint("TOPRIGHT", f, "TOPRIGHT", right, -(cy - textH / 2))
        f.subtitle:Show()
    end

    -- message area and input box
    f.inset:ClearAllPoints()
    f.inset:SetPoint("TOPLEFT", f.body, "TOPLEFT", pad, prevText and (compact and -28 or -33) or -pad)
    local mx, my = compact and 4 or 7, compact and 3 or 6
    local searching = f.searchBar and f.searchBar:IsShown()
    if f.searchBar then
        f.searchBar:ClearAllPoints()
        f.searchBar:SetPoint("TOPLEFT", mx - 2, -(my - 2))
        f.searchBar:SetPoint("TOPRIGHT", -(mx - 2), -(my - 2))
    end
    f.msg:ClearAllPoints()
    f.msg:SetPoint("TOPLEFT", mx, -(my + (searching and 24 or 0)))
    f.msg:SetPoint("BOTTOMRIGHT", -mx, my)
    f.inputBox:ClearAllPoints()
    f.inputBox:SetPoint("BOTTOMLEFT", pad, pad)
    f.inputBox:SetPoint("BOTTOMRIGHT", -(pad + 16), pad)
    ns.LayoutInput(f) -- height, and the bottom of the message area
end

local function UpdateTitle(f)
    local name = ShortName(f.key)
    local classFile, locClass, locRace, level = KeyInfo(f.key)
    local r, g, b = ClassRGB(classFile)
    f.title:SetText(Colorize(name, r, g, b))

    local sub = (locRace and locClass) and (locRace .. " " .. locClass) or "Whisper"
    local p = ns.DB.profiles[f.key]
    if p or level then
        -- "Level 60 Human Warrior  <Guild>": level from the whisper itself
        -- (12.1.5+) or the last /who, guild only from /who
        local parts = {}
        if level then parts[#parts + 1] = "Level " .. level end
        if locRace then parts[#parts + 1] = locRace end
        if locClass then parts[#parts + 1] = Colorize(locClass, r, g, b) end
        sub = #parts > 0 and table.concat(parts, " ") or sub
        if p and p.guild and p.guild ~= "" then sub = sub .. "  |cff40ff40<" .. p.guild .. ">|r" end
        -- (zone is shown in the name tooltip; it made the line too long)
    end
    local bn = IsBN(f.key)
    if bn then
        -- Battle.net: blue name, Battle.net icon, and the character they play (if any)
        f.title:SetText(Colorize(name, C.bn[1], C.bn[2], C.bn[3]))
        local info = BNInfo(BNResolve(f.key))
        local ga = info and info.gameAccountInfo
        sub = "|cff82c4ffBattle.net|r"
        if not info or (ga and ga.isOnline == false) then
            sub = sub .. "  (offline)"
        elseif ga and ga.characterName and ga.characterName ~= "" then
            local same = p and p.character == ga.characterName
            local lvl = (same and p.level) and (" " .. p.level) or ""
            sub = sub .. "  -  " .. Colorize(ga.characterName, r, g, b) .. lvl .. (locClass and (" " .. locClass) or "")
            if same and p.guild and p.guild ~= "" then sub = sub .. "  |cff40ff40<" .. p.guild .. ">|r" end
        end
    end
    if f.unread > 0 and f.minimized then
        sub = sub .. "  " .. KeyColorize(f.key, "(" .. f.unread .. " new)")
    end
    f.subtitle:SetText(sub)

    if bn then
        f.icon:SetTexture("Interface\\FriendsFrame\\Battlenet-Battleneticon")
        f.icon:SetTexCoord(0, 1, 0, 1)
    elseif classFile and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classFile] then
        f.icon:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
        f.icon:SetTexCoord(unpack(CLASS_ICON_TCOORDS[classFile]))
    else
        f.icon:SetTexture("Interface\\Icons\\INV_Letter_15")
        f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end

    -- accent colour follows the class colour (Battle.net: always blue)
    local acc = bn and C.bn or (r and { r, g, b } or C.accent)
    f.accent = acc
    -- game styles: gold line like the game's windows (the name already shows the class)
    local line = IsGameStyle() and C.accent or acc
    f.accentLine:SetVertexColor(line[1], line[2], line[3], 0.9)
    f.iconFrame:SetVertexColor(acc[1], acc[2], acc[3], 1)
    f.glow:SetBackdropBorderColor(acc[1], acc[2], acc[3], 1)
    for _, btn in ipairs(f.actionButtons) do btn.accent = acc end
    if f.edit:HasFocus() then
        f.inputBox:SetBackdropBorderColor(acc[1], acc[2], acc[3], 1)
    end
end

local function StopFlash(f)
    local had = f.unread > 0
    f.unread = 0
    if f.flashAnim:IsPlaying() then f.flashAnim:Stop() end
    f.glow:Hide()
    UpdateTitle(f)
    if had and ns.UpdateSessionUI then ns.UpdateSessionUI() end
end

local function StartFlash(f)
    f.glow:Show()
    if not f.flashAnim:IsPlaying() then f.flashAnim:Play() end
end

local function SetMinimized(f, minimized)
    f.minimized = minimized
    if minimized then
        f.restoreHeight = f:GetHeight()
        f.body:Hide()
        f:SetHeight(HeaderH())
        f.minBtn.label:SetText("+")
    else
        f.body:Show()
        f:SetHeight(f.restoreHeight or ns.DB.height)
        f.minBtn.label:SetText("-")
        StopFlash(f)
    end
    SavePosition(f)
    UpdateTitle(f)
end

-- (Re)draw a window's messages: this session's messages (kept across /reload)
-- and, before them, the last few saved history messages (dimmed) when logging is on.
-- Called on creation and whenever colours change (setting toggled, class learned).
-- "Today", "Yesterday" or the date, for the line between days.
local function DayLabel(t)
    local d = date("%Y%m%d", t)
    if d == date("%Y%m%d") then return "Today" end
    if d == date("%Y%m%d", time() - 86400) then return "Yesterday" end
    return date("%a %d %b", t)
end

-- Add a faint divider to window f when message time t is on a different
-- day than the message before it (none above today's first message).
local function DayBreak(f, t)
    t = t or time()
    local d = date("%Y%m%d", t)
    if d == f.lastDay then return end
    if f.lastDay or d ~= date("%Y%m%d") then
        f.msg:AddMessage("|cff4a4a55-------------  " .. DayLabel(t) .. "  -------------|r")
    end
    f.lastDay = d
end

-- After a refill or a move (search bar opened / closed) the message frame
-- can keep stale line positions until it is resized, drawing lines above
-- its top edge; force a relayout now and once more on the next frame.
local function RelayoutMessages(msg)
    local function relayout()
        if msg.MarkLayoutDirty then msg:MarkLayoutDirty() end
        if msg.MarkDisplayDirty then msg:MarkDisplayDirty() end
        if msg.RefreshLayout then msg:RefreshLayout() end
        msg:ScrollToBottom()
    end
    relayout()
    if C_Timer then C_Timer.After(0, relayout) end
end

local function FillMessages(f)
    local key, msg = f.key, f.msg
    msg:Clear()
    f.lastDay = nil
    local s = ns.session[key]
    local lines = s and s.lines
    local sessionStart = lines and lines[1] and lines[1].t or math.huge
    local log = ns.DB.logEnabled and ns.DB.log[key]
    local q = f.searchQuery
    if q then
        -- searching this window: only matching messages, from all saved
        -- history (dimmed) and this session
        local found = 0
        local function consider(e, dim)
            if not e.sys and ns.SearchText(e):find(q, 1, true) then
                DayBreak(f, e.t)
                msg:AddMessage(FormatEntry(key, e, dim))
                found = found + 1
            end
        end
        if log then
            for _, e in ipairs(log.entries) do
                if e.t < sessionStart then consider(e, true) end
            end
        end
        for _, e in ipairs(lines or {}) do consider(e) end
        if found == 0 then
            msg:AddMessage("|cff8a8a98No messages with \"" .. q:gsub("|", "||") .. "\".|r")
        end
        f.searchBar.count:SetText(found == 1 and "1 found" or (found .. " found"))
    elseif log and #log.entries > 0 then
        local older = {}
        for _, e in ipairs(log.entries) do
            if e.t < sessionStart then older[#older + 1] = e end
        end
        if #older > 0 then
            for j = math.max(1, #older - 29), #older do
                DayBreak(f, older[j].t)
                msg:AddMessage(FormatEntry(key, older[j], true))
            end
            msg:AddMessage("|cff4a4a55-------------  earlier  -------------|r")
        end
    end
    if lines and not q then
        for _, e in ipairs(lines) do
            DayBreak(f, e.t)
            msg:AddMessage(FormatEntry(key, e))
        end
    end
    msg:ScrollToBottom()
    RelayoutMessages(msg)
end

-- Open / close the search bar at the top of window f (Search button, Ctrl+F).
-- Closing it brings back the normal conversation.
local function SetSearch(f, open)
    local bar = f.searchBar
    if open then
        if f.minimized then SetMinimized(f, false) end
        bar:Show()
        LayoutButtons(f)
        RelayoutMessages(f.msg)
        bar.edit:SetFocus()
        bar.edit:HighlightText()
        return
    end
    if bar.timer then bar.timer:Cancel(); bar.timer = nil end
    local was = f.searchQuery
    f.searchQuery = nil
    bar.edit:SetText("")
    bar.count:SetText("")
    bar:Hide()
    LayoutButtons(f)
    if was then FillMessages(f) else RelayoutMessages(f.msg) end
end

-- Re-colour everything after a colour-related change.
local function RecolorAll()
    ApplyUIAccent() -- Settings / History / whisper list accents
    for _, f in pairs(windows) do
        FillMessages(f)
        UpdateTitle(f)
    end
    if ns.RefreshTabs then ns.RefreshTabs() end
    if ns.UpdateSessionUI then ns.UpdateSessionUI() end
end

local function CreateWindow(key)
    ns.windowCount = ns.windowCount + 1
    local f = CreateFrame("Frame", "DMmeConv" .. ns.windowCount, UIParent, BACKDROP_TEMPLATE)
    f.key = key
    f.unread = 0
    f.actionButtons = {}
    f.accent = C.accent
    Skin(f, "window")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetScale(ns.DB.scale or 1)
    f:EnableMouse(true)
    -- forget any spot WoW remembered for this frame from older versions
    -- (moving is done by DMme now, see BeginMove)
    f:SetMovable(true)
    if f.SetUserPlaced then f:SetUserPlaced(false) end
    f:SetScript("OnMouseDown", function(self, button)
        self:Raise()
        StopFlash(self)
        if button == "LeftButton" then BeginMove(self) end -- moves once the mouse moves
    end)
    f:SetScript("OnMouseUp", EndMove)
    f:SetScript("OnEnter", function(self) if not self.minimized then StopFlash(self) end end)

    ApplyPosition(f)

    -- Soft drop shadow
    local shadow = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    shadow:SetTexture(WHITE)
    shadow:SetVertexColor(0, 0, 0, 0.35)
    shadow:SetPoint("TOPLEFT", -3, 3)
    shadow:SetPoint("BOTTOMRIGHT", 4, -4)
    OnTheme(function(classic) shadow:SetShown(not classic) end) -- game windows have no drop shadow

    -- Unread glow (pulsing accent border)
    local glow = CreateFrame("Frame", nil, f, BACKDROP_TEMPLATE)
    OnTheme(function(classic)
        -- game styles: a soft tooltip-style glow around the border, not a hard line
        local out = classic and 4 or 2
        glow:ClearAllPoints()
        glow:SetPoint("TOPLEFT", -out, out)
        glow:SetPoint("BOTTOMRIGHT", out, -out)
        if classic then
            glow:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16 })
        else
            glow:SetBackdrop({ edgeFile = WHITE, edgeSize = 2 })
        end
        local a = f.accent or C.accent
        glow:SetBackdropBorderColor(a[1], a[2], a[3], 1)
    end)
    glow:SetFrameLevel(f:GetFrameLevel() + 20)
    glow:EnableMouse(false)
    glow:Hide()
    f.glow = glow
    local flash = glow:CreateAnimationGroup()
    flash:SetLooping("BOUNCE")
    local fa = flash:CreateAnimation("Alpha")
    fa:SetFromAlpha(0.15)
    fa:SetToAlpha(1)
    fa:SetDuration(0.7)
    f.flashAnim = flash

    -- Fade in when shown
    local fadeIn = f:CreateAnimationGroup()
    local fi = fadeIn:CreateAnimation("Alpha")
    fi:SetFromAlpha(0)
    fi:SetToAlpha(1)
    fi:SetDuration(0.18)
    f:SetScript("OnShow", function()
        fadeIn:Play()
        if ns.StartFade then ns.StartFade() end -- idle fade timer runs only while a window is shown
    end)

    ------------------------------------------------------------------
    -- Header
    ------------------------------------------------------------------
    local header = f:CreateTexture(nil, "BORDER")
    SkinHeader(header, function() return HeaderH() - 1 end)
    f.header = header

    local accentLine = f:CreateTexture(nil, "ARTWORK")
    accentLine:SetTexture(WHITE)
    accentLine:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    accentLine:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)
    accentLine:SetHeight(1)
    f.accentLine = accentLine

    -- class colour square, black square on top, then the icon
    -- (sizes and places: LayoutButtons)
    local iconRing = CreateFrame("Frame", nil, f)
    iconRing:SetSize(24, 24)
    f.iconRing = iconRing
    f.iconFrame = iconRing:CreateTexture(nil, "BACKGROUND")
    f.iconFrame:SetTexture(WHITE)
    f.iconFrame:SetAllPoints()
    f.iconBack = iconRing:CreateTexture(nil, "BORDER")
    f.iconBack:SetTexture(WHITE)
    f.iconBack:SetVertexColor(0, 0, 0, 1)
    f.icon = iconRing:CreateTexture(nil, "ARTWORK")

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetJustifyH("LEFT") -- placed by LayoutButtons
    -- single line, cut off with "..." instead of wrapping over the other line
    f.title:SetHeight(14)
    f.title:SetWordWrap(false)
    if f.title.SetMaxLines then f.title:SetMaxLines(1) end

    f.subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.subtitle:SetJustifyH("LEFT") -- placed by LayoutButtons
    f.subtitle:SetTextColor(unpack(C.muted))
    f.subtitle:SetHeight(11)
    f.subtitle:SetWordWrap(false)
    if f.subtitle.SetMaxLines then f.subtitle:SetMaxLines(1) end

    -- Right-click the icon/name in the title bar -> the game's player menu.
    -- Left-drag still moves the window.
    local nameBtn = CreateFrame("Button", nil, f)
    nameBtn:SetPoint("TOPLEFT", iconRing, "TOPLEFT", 0, 0)
    nameBtn:SetPoint("BOTTOMRIGHT", f.subtitle, "BOTTOMRIGHT", 0, 0)
    nameBtn:RegisterForClicks("RightButtonUp")
    nameBtn:SetScript("OnClick", function() ShowPlayerMenu(f.key, f) end)
    nameBtn:SetScript("OnMouseDown", function(_, button)
        f:Raise()
        StopFlash(f)
        if button == "LeftButton" then BeginMove(f) end -- moves once the mouse moves
    end)
    nameBtn:SetScript("OnMouseUp", EndMove)
    nameBtn:SetScript("OnEnter", function(self)
        ShowPlayerTooltip(self, "ANCHOR_BOTTOMLEFT", f.key, { { "Right-click", "player menu" } }, true)
    end)
    nameBtn:SetScript("OnLeave", function() HideTooltip() end)

    local close = FlatButton(f, "x", { bare = true, width = 20, height = 20,
        font = "GameFontHighlight", hoverColor = { 0.9, 0.25, 0.25 } })
    f.close = close -- placed by LayoutButtons
    close:SetScript("OnClick", function()
        if not ns.DB.tabbed then
            f:Hide()
        elseif ns.DB.closeAllTabs then
            ns.CloseGroup(f.key) -- X closes the whole tabbed window (Settings > General)
        else
            ns.CloseTab(f.key)
        end
    end)

    local minBtn = FlatButton(f, "-", { bare = true, width = 20, height = 20, font = "GameFontHighlight" })
    minBtn:SetPoint("RIGHT", close, "LEFT", -2, 0)
    minBtn:SetScript("OnClick", function() SetMinimized(f, not f.minimized) end)
    f.minBtn = minBtn

    -- Settings (gear)
    local gear = CreateFrame("Button", nil, f)
    gear:SetSize(14, 14)
    gear:SetPoint("RIGHT", minBtn, "LEFT", -6, 0)
    local gtex = gear:CreateTexture(nil, "ARTWORK")
    gtex:SetAllPoints()
    gtex:SetTexture(MEDIA_GEAR)
    gtex:SetVertexColor(0.6, 0.6, 0.68)
    gear:SetScript("OnEnter", function(self)
        local a = f.accent
        gtex:SetVertexColor(a[1], a[2], a[3])
        ShowTooltip(self, "Settings", "Buttons, tabs, sound, logging...")
    end)
    gear:SetScript("OnLeave", function() gtex:SetVertexColor(0.6, 0.6, 0.68); HideTooltip() end)
    gear:SetScript("OnMouseDown", function() gtex:SetPoint("TOPLEFT", 1, -1); gtex:SetPoint("BOTTOMRIGHT", 1, -1) end)
    gear:SetScript("OnMouseUp", function() gtex:SetPoint("TOPLEFT", 0, 0); gtex:SetPoint("BOTTOMRIGHT", 0, 0) end)
    gear:SetScript("OnClick", function() ns.ShowSettings() end)
    f.gear = gear

    ------------------------------------------------------------------
    -- Body (hidden when minimised)
    ------------------------------------------------------------------
    local body = CreateFrame("Frame", nil, f) -- placed by LayoutButtons
    f.body = body

    -- Action buttons: text buttons in a row under the header, or the same
    -- actions as small icons in the header (Settings > Look > Window buttons)
    local actions = {
        { "guild", "Guild Invite", "Guild Invite", "Shows the /ginvite command ready to copy and paste in chat.\n(The game only allows guild invites you send yourself.)", function() GuildInviteName(f.key) end, "Interface\\GossipFrame\\TabardGossipIcon" },
        { "party", "Invite", "Party Invite", "Invite this player to your group.", function() PartyInviteName(f.key) end, "Interface\\GossipFrame\\BattleMasterGossipIcon" },
        { "who", "Who", "Who", "Look up level, class and zone.", function() WhoName(f.key) end, "Interface\\Common\\UI-Searchbox-Icon" },
        { "history", "History", "History and search", "Search this conversation, including saved history.",
            function(_, button)
                if button == "RightButton" then ns.ShowHistory(f.key) else SetSearch(f, not f.searchBar:IsShown()) end
            end, "Interface\\GossipFrame\\PetitionGossipIcon",
            { { "Right-click", "History window" }, { "Ctrl+F in the text box", "search" } } },
        { "replies", "Replies", "Quick replies", "Send a saved reply with one click, or save what you have typed for next time.", function(self) ToggleReplies(f, self) end, "Interface\\GossipFrame\\GossipGossipIcon" },    }
    f.actionIcons = {}
    for _, a in ipairs(actions) do
        local btn = FlatButton(body, a[2], { tooltip = a[3], tooltipText = a[4], controls = a[7] })
        btn.id = a[1]
        btn:SetScript("OnClick", a[5])
        f.actionButtons[#f.actionButtons + 1] = btn
        f.actionIcons[#f.actionIcons + 1] = IconButton(f, a[6], a[3], a[4], a[5], a[1], a[7])
        if a[1] == "history" then -- right-click opens the History window
            btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            f.actionIcons[#f.actionIcons]:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        end
    end

    -- Message area inset (placed by LayoutButtons)
    local inset = CreateFrame("Frame", nil, body, BACKDROP_TEMPLATE)
    f.inset = inset
    Skin(inset, "inset")

    local msg = CreateFrame("ScrollingMessageFrame", nil, inset)
    msg:SetFontObject(msgFont)
    msg:SetJustifyH("LEFT")
    msg:SetFading(false)
    msg:SetMaxLines(500)
    msg:SetSpacing(3)
    msg:EnableMouse(true)
    if msg.SetIndentedWordWrap then msg:SetIndentedWordWrap(true) end
    if msg.SetHyperlinksEnabled then msg:SetHyperlinksEnabled(true) end
    msg:SetScript("OnHyperlinkClick", HandleLink)
    f.msg = msg

    -- "Jump to new messages" pill
    local jump = FlatButton(inset, "New messages  v", { tooltip = "Jump to latest" })
    jump:SetPoint("BOTTOM", 0, 6)
    jump:SetFrameLevel(msg:GetFrameLevel() + 5)
    jump:Hide()
    jump:SetScript("OnClick", function(self) msg:ScrollToBottom(); self:Hide() end)
    f.jump = jump

    -- Search bar (hidden until Search / Ctrl+F; placed by LayoutButtons)
    local searchBar = CreateFrame("Frame", nil, inset, BACKDROP_TEMPLATE)
    searchBar:SetHeight(20)
    Skin(searchBar, "input")
    searchBar:Hide()
    f.searchBar = searchBar
    local sClose = FlatButton(searchBar, "x", { bare = true, width = 18, height = 18,
        hoverColor = { 0.9, 0.25, 0.25 }, tooltip = "Close search" })
    sClose:SetPoint("RIGHT", -1, 0)
    sClose:SetScript("OnClick", function() SetSearch(f, false) end)
    -- book: the full History window for this person
    local book = CreateFrame("Button", nil, searchBar)
    book:SetSize(14, 14)
    book:SetPoint("RIGHT", sClose, "LEFT", -2, 0)
    local bt = book:CreateTexture(nil, "ARTWORK")
    bt:SetAllPoints()
    bt:SetTexture("Interface\\Icons\\INV_Misc_Book_09") -- same icon as the History window
    bt:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    bt:SetAlpha(0.8)
    book:SetScript("OnEnter", function(self)
        bt:SetAlpha(1)
        ShowTooltip(self, "Open History", "All saved conversations in the History window.")
    end)
    book:SetScript("OnLeave", function() bt:SetAlpha(0.8); HideTooltip() end)
    book:SetScript("OnClick", function() ns.ShowHistory(f.key) end)
    searchBar.count = searchBar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    searchBar.count:SetPoint("RIGHT", book, "LEFT", -6, 0)
    local sEdit = CreateFrame("EditBox", nil, searchBar)
    sEdit:SetPoint("TOPLEFT", 6, 0)
    sEdit:SetPoint("BOTTOMRIGHT", searchBar.count, "BOTTOMLEFT", -6, -3)
    sEdit:SetFontObject(ChatFontNormal)
    sEdit:SetAutoFocus(false)
    searchBar.edit = sEdit
    local sHint = searchBar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sHint:SetPoint("LEFT", 7, 0)
    sHint:SetText("Search this conversation...")
    OnTheme(function() sHint:SetTextColor(unpack(C.muted)) end)
    searchBar:EnableMouse(true)
    searchBar:SetScript("OnMouseDown", function() sEdit:SetFocus() end)
    sEdit:SetScript("OnTextChanged", function(self)
        local text = self:GetText()
        sHint:SetShown(text == "")
        if searchBar.timer then searchBar.timer:Cancel() end
        searchBar.timer = C_Timer.NewTimer(0.15, function()
            searchBar.timer = nil
            local q = Lower(Trim(text))
            f.searchQuery = q ~= "" and q or nil
            if not f.searchQuery then searchBar.count:SetText("") end
            FillMessages(f)
        end)
    end)
    sEdit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    sEdit:SetScript("OnEscapePressed", function() SetSearch(f, false) end)

    msg:EnableMouseWheel(true)
    msg:SetScript("OnMouseWheel", function(self, delta)
        if IsShiftKeyDown() then
            if delta > 0 then self:ScrollToTop() else self:ScrollToBottom() end
        elseif delta > 0 then
            self:ScrollUp(); self:ScrollUp()
        else
            self:ScrollDown(); self:ScrollDown()
        end
        if self:AtBottom() then jump:Hide() end
    end)

    -- Input box
    local inputBox = CreateFrame("Frame", nil, body, BACKDROP_TEMPLATE) -- placed by LayoutButtons
    Skin(inputBox, "input")
    f.inputBox = inputBox

    local inputScroll = CreateFrame("ScrollFrame", nil, inputBox) -- placed by LayoutInput
    f.inputScroll = inputScroll
    local edit = CreateFrame("EditBox", nil, inputScroll)
    edit:SetMultiLine(true)
    edit:SetWidth(300) -- follows inputScroll
    edit:SetFontObject(msgFont)
    inputScroll:SetScrollChild(edit)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(ns.MAX_MESSAGE)
    edit:SetTextInsets(0, 0, 0, 0)
    -- arrow keys reach OnArrowPressed (Up / Down: sent messages, see below)
    edit:SetAltArrowKeyMode(false)
    f.edit = edit

    -- emoji picker button, inside the right end of the box
    local emojiBtn = CreateFrame("Button", nil, inputBox)
    emojiBtn:SetSize(18, 18)
    emojiBtn:SetPoint("RIGHT", -4, 0)
    local et = emojiBtn:CreateTexture(nil, "ARTWORK")
    et:SetAllPoints()
    et:SetTexture(Emoji.PATH .. "smile")
    et:SetDesaturated(true)
    et:SetAlpha(0.7)
    emojiBtn:SetScript("OnEnter", function(self)
        et:SetDesaturated(false); et:SetAlpha(1)
        ShowTooltip(self, "Emoji", "Pick an emoji to add to your message.", { { "Shift-click one", "pick several" } })
    end)
    emojiBtn:SetScript("OnLeave", function() et:SetDesaturated(true); et:SetAlpha(0.7); HideTooltip() end)
    emojiBtn:SetScript("OnClick", function(self) Emoji.TogglePicker(f, self) end)
    f.emojiBtn = emojiBtn

    -- "x2": a long message, will be sent as 2 whispers
    local partCount = inputBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    partCount:Hide()
    f.partCount = partCount
    Emoji.LayoutButton(f)

    inputScroll:SetScript("OnSizeChanged", function(_, w)
        if w > 0 and math.abs(w - edit:GetWidth()) > 0.5 then edit:SetWidth(w) end
    end)
    inputScroll:EnableMouseWheel(true)
    inputScroll:SetScript("OnMouseWheel", function(self, delta)
        local range = math.max(0, edit:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScroll() - delta * 20, range)))
    end)
    edit:SetScript("OnSizeChanged", function() ns.LayoutInput(f) end)
    f:HookScript("OnSizeChanged", function() ns.LayoutInput(f) end)
    edit:SetScript("OnCursorChanged", function(_, _, y, _, h)
        f.cursorY, f.cursorH = -y, h
        ScrollToCursor(f)
    end)

    local placeholder = inputBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    placeholder:SetPoint("LEFT", 9, 0)
    placeholder:SetText("Whisper " .. ShortName(key) .. "...")
    OnTheme(function() placeholder:SetTextColor(unpack(C.muted)) end)

    inputBox:EnableMouse(true)
    inputBox:SetScript("OnMouseDown", function() edit:SetFocus() end)
    msg:SetScript("OnMouseDown", function() f:Raise(); StopFlash(f); edit:SetFocus() end)

    edit:SetScript("OnTextChanged", function(self, userInput)
        placeholder:SetShown(self:GetText() == "" and not self:HasFocus())
        -- a whisper is one line: pasted line breaks become spaces
        local text = self:GetText()
        if text:find("[\r\n]") then
            local pos = self:GetCursorPosition()
            self:SetText(text:match("%S") and (text:gsub("[\r\n]+", " ")) or "")
            self:SetCursorPosition(pos)
            return
        end
        local n = #ns.SplitMessage(text)
        partCount:SetText("x" .. n)
        if partCount:IsShown() ~= (n > 1) then
            partCount:SetShown(n > 1)
        end
        ns.LayoutInput(f)
        if userInput then f.histPos = nil end -- typing: Up starts from the newest again
    end)

    -- Up / Down: step through the messages you sent in this conversation
    -- (this session, also kept through /reload). Down past the newest
    -- brings back what you were typing.
    edit:SetScript("OnArrowPressed", function(self, k)
        if k ~= "UP" and k ~= "DOWN" then return end
        -- several lines of your own text: the keys move between the lines
        local _, line = msgFont:GetFont()
        if not f.histPos and self:GetText() ~= "" and self:GetHeight() > (line or 14) * 1.5 then return end
        local sent = {}
        local s = ns.session[f.key]
        for _, e in ipairs(s and s.lines or {}) do
            if not e.i and not e.sys and e.m and e.m ~= sent[#sent] then sent[#sent + 1] = e.m end
        end
        if #sent == 0 then return end
        local pos = f.histPos
        if k == "UP" then
            if pos then
                pos = math.max(1, pos - 1)
            else
                f.histDraft = self:GetText()
                pos = #sent
            end
        else
            if not pos then return end
            pos = pos + 1
            if pos > #sent then pos = nil end
        end
        f.histPos = pos
        self:SetText(pos and sent[pos] or f.histDraft or "")
        self:SetCursorPosition(#self:GetText())
    end)
    edit:SetScript("OnEditFocusGained", function()
        placeholder:Hide()
        local a = f.accent
        inputBox:SetBackdropBorderColor(a[1], a[2], a[3], 1)
        StopFlash(f)
    end)
    edit:SetScript("OnEditFocusLost", function(self)
        placeholder:SetShown(self:GetText() == "")
        inputBox:SetBackdropBorderColor(unpack(C.border))
    end)
    edit:SetScript("OnEnterPressed", function(self)
        local text = (self:GetText() or ""):gsub("[\r\n]+", " ")
        if text:match("%S") then
            if f.searchBar:IsShown() then SetSearch(f, false) end -- back to the conversation
            -- not sent (paused in a battleground): keep the text in the box
            if SendWhisperTo(f.key, text) == false then return end
        end
        f.histPos, f.histDraft = nil, nil
        self:SetText("")
    end)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    -- Ctrl+F (Cmd+F on a Mac): search this conversation
    edit:HookScript("OnKeyDown", function(_, k)
        if k == "F" and (IsControlKeyDown() or (IsMetaKeyDown and IsMetaKeyDown())) then
            SetSearch(f, true)
        end
    end)

    -- Resize grip
    local grip = CreateFrame("Button", nil, body)
    grip:SetSize(14, 14)
    grip:SetPoint("BOTTOMRIGHT", -4, 4)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() BeginMove(f, "BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", EndMove)

    -- Escape closes the window
    tinsert(UISpecialFrames, f:GetName())

    -- runs now and again on every theme switch (the icon sits differently
    -- inside the game-style border)
    OnTheme(function() LayoutButtons(f) end)
    -- the header is laid out in screen pixels, so redo it when their size changes
    local scaleWatch = CreateFrame("Frame", nil, f)
    scaleWatch:RegisterEvent("UI_SCALE_CHANGED")
    scaleWatch:RegisterEvent("DISPLAY_SIZE_CHANGED")
    scaleWatch:SetScript("OnEvent", function()
        C_Timer.After(0, function() LayoutButtons(f) end)
    end)

    FillMessages(f)
    -- restore the unread count saved before a /reload
    local s = ns.session[key]
    if s and s.unread then
        f.unread = s.unread
        s.unread = nil
    end

    windows[key] = f
    UpdateTitle(f)
    local pos = ns.DB.positions[key]
    if not ns.DB.tabbed and pos and pos[6] then SetMinimized(f, true) end
    f:Hide() -- callers decide when to show it
    f:HookScript("OnHide", function()
        -- hidden mid-drag (tab switch, Escape): end the drag and keep the spot
        if drag and drag.f == f then EndMove() end
        if ns.ForgetHeld then ns.ForgetHeld(f.key) end -- closed in combat: stays closed
        if ns.UpdateSessionUI then ns.UpdateSessionUI() end
        if ns.replyMenu and ns.replyMenu.owner == f then ns.replyMenu:Hide() end
        if Emoji.picker and Emoji.picker.owner == f then Emoji.picker:Hide() end
    end)
    return f
end

local function GetWindow(key, show)
    local f = windows[key] or CreateWindow(key)
    if show and not f:IsShown() then f:Show() end
    return f
end

----------------------------------------------------------------------
-- Tabbed mode: conversations are tabs of a tabbed window. Only the
-- active tab's window is shown, with the tab strip on top of it.
-- A tab dragged off the strip gets a tabbed window of its own; dragged
-- onto another tabbed window's tabs (or title bar) it moves there.
-- Every tabbed window is a group: { order = keys in tab order,
-- active = key shown, pos = spot shared by its tabs, strip = its tabs }.
-- groups[1] is the main window, where new tabs open.
----------------------------------------------------------------------
local focusGroup -- the tabbed window last switched in (key bindings act on it)

local function IndexOf(list, value)
    for i, v in ipairs(list) do if v == value then return i end end
end

local function ActiveFrame(g)
    g = g or focusGroup or groups[1]
    return g and g.active and windows[g.active]
end

local function NewGroup(pos)
    local g = { order = {}, pos = pos }
    groups[#groups + 1] = g
    return g
end

local freeStrips = {} -- tab strips of closed tabbed windows, used again

local function RemoveGroup(g)
    local i = IndexOf(groups, g)
    if not i then return end
    tremove(groups, i)
    if g.strip then
        g.strip:Hide()
        g.strip.group = nil
        freeStrips[#freeStrips + 1] = g.strip
        g.strip = nil
    end
    -- the main window closed: the next one becomes the main one, and its spot is saved
    if i == 1 and groups[1] and groups[1].pos then ns.DB.tabPos = groups[1].pos end
    if focusGroup == g then focusGroup = groups[1] end
    ns.activeKey = focusGroup and focusGroup.active
end

-- Add a key to a group's tabs (the main window if none is given). Pinned
-- people go after the other pinned tabs at the front, everyone else at
-- the end, unless a place is given. A key already in a group stays there.
local function InsertTab(key, g, at)
    if groupOf[key] then return groupOf[key] end
    g = g or groups[1] or NewGroup(ns.DB.tabPos)
    local order = g.order
    if not at then
        if ns.DB.pinned[key] then
            at = 1
            while order[at] and ns.DB.pinned[order[at]] do at = at + 1 end
        else
            at = #order + 1
        end
    end
    tinsert(order, math.max(1, math.min(at, #order + 1)), key)
    groupOf[key] = g
    return g
end
ns.InsertTab = InsertTab

-- Take a key out of its group. Returns the group and where the tab was.
local function TakeTab(key)
    local g = groupOf[key]
    if not g then return end
    local idx = IndexOf(g.order, key)
    if idx then tremove(g.order, idx) end
    groupOf[key] = nil
    return g, idx
end

-- Show a group's tab in its window, without moving the key binding focus.
local function ShowInGroup(g, key)
    local f = windows[key] or CreateWindow(key)
    local cur = g.active and windows[g.active]
    if cur and cur ~= f then cur:Hide() end
    g.active = key
    ApplyPosition(f)
    f:Show()
    f:Raise()
    StopFlash(f)
    return f
end

ns.ActivateTab = function(key)
    if not windows[key] then CreateWindow(key) end
    local g = InsertTab(key)
    local f = ShowInGroup(g, key)
    focusGroup = g
    ns.activeKey = key
    ns.RefreshTabs()
    return f
end

-- Add a tab without switching to it (unless its window shows nothing).
local function AddTab(key)
    local f = windows[key] or CreateWindow(key)
    local g = InsertTab(key)
    local cur = ActiveFrame(g)
    if not cur or not cur:IsShown() then return ns.ActivateTab(key) end
    ns.RefreshTabs()
    return f
end

-- After a tab left group g from place idx: close g if it is empty,
-- else show the tab next to it if the one that left was showing.
local function AfterTabLeft(g, idx, key)
    if not g then return end
    if #g.order == 0 then
        RemoveGroup(g)
    elseif g.active == key then
        g.active = nil
        local nextKey = idx and (g.order[idx] or g.order[idx - 1]) or g.order[1]
        ShowInGroup(g, nextKey)
        if focusGroup == g then ns.activeKey = nextKey end
    end
end

ns.CloseTab = function(key)
    local g, idx = TakeTab(key)
    if ns.ForgetHeld then ns.ForgetHeld(key) end -- closed in combat: stays closed
    local f = windows[key]
    if f then f:Hide() end
    AfterTabLeft(g, idx, key)
    ns.RefreshTabs()
end

ns.HasTab = function(key) return groupOf[key] ~= nil end

-- /dm reset: every tabbed window back to the default spot.
ns.ResetTabPositions = function()
    for _, g in ipairs(groups) do g.pos = nil end
end

-- Pinned or unpinned: put the tab back where InsertTab would.
ns.RepinTab = function(key)
    local g = TakeTab(key)
    if g then InsertTab(key, g) end
end

local function CloseAllWindows()
    for _, f in pairs(windows) do f:Hide() end
    if ns.ForgetHeld then ns.ForgetHeld() end -- closed in combat: stays closed
    for i = #groups, 1, -1 do RemoveGroup(groups[i]) end
    wipe(groupOf)
    focusGroup = nil
    ns.activeKey = nil
    if ns.RefreshTabs then ns.RefreshTabs() end
end

-- Close every tab of the tabbed window that has key's tab.
ns.CloseGroup = function(key)
    local g = groupOf[key]
    if not g or #groups < 2 then CloseAllWindows(); return end
    for _, k in ipairs(g.order) do
        if windows[k] then windows[k]:Hide() end
        if ns.ForgetHeld then ns.ForgetHeld(k) end
        groupOf[k] = nil
    end
    RemoveGroup(g)
    ns.RefreshTabs()
end

-- Move a tab into another tabbed window, at place at (else at the end).
local function MoveTab(key, target, at)
    local src, idx = TakeTab(key)
    if src == target then InsertTab(key, src, idx); return end
    AfterTabLeft(src, idx, key)
    InsertTab(key, target, at or #target.order + 1)
    ns.ActivateTab(key)
end

-- Inside a tab, right to left: the close "x" (only while hovered), the
-- unread count badge, then the name (cut off with "..." if it doesn't fit).
local function LayoutTabInner(b)
    local hover = b.hover
    b.close:SetShown(hover)
    local anchor, point, x = b, "RIGHT", -8
    if hover then anchor, point, x = b.close, "LEFT", -2 end
    if b.badge:IsShown() then
        b.badge:ClearAllPoints()
        b.badge:SetPoint("RIGHT", anchor, point, hover and -1 or -5, 0)
        anchor, point, x = b.badge, "LEFT", -4
    end
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", 8, 0)
    b.label:SetPoint("RIGHT", anchor, point, x, 0)
end

local function StyleTab(b)
    local hover = b.hover
    local f = windows[b.key]
    local g = groupOf[b.key]
    local active = g and b.key == g.active
    local r, g2, bl = KeyRGB(b.key)
    local unread = f and f.unread or 0
    local name = ShortName(b.key)
    if ns.DB.pinned[b.key] then name = ns.PIN_ICON .. name end
    b.badge:Hide()
    if active then
        b:SetBackdropColor(unpack(C.tabOn))
        b:SetBackdropBorderColor(unpack(C.border))
        b.line:SetVertexColor(r or C.accent[1], g2 or C.accent[2], bl or C.accent[3], 1)
        b.line:Show()
        b.label:SetText(Colorize(name, r or 1, g2 or 1, bl or 1))
    else
        b:SetBackdropColor(unpack(hover and C.tabHover or C.tabOff))
        b.line:Hide()
        if unread > 0 then
            local hr, hg, hb = KeyHighlight(b.key)
            b:SetBackdropBorderColor(hr, hg, hb, 1)
            b.label:SetText(KeyColorize(b.key, name))
            -- unread count as a small badge in the player's colour
            b.badge.text:SetText(unread > 99 and "99+" or unread)
            b.badge:SetWidth(math.max(14, b.badge.text:GetStringWidth() + 8))
            b.badge:SetBackdropColor(hr * 0.7, hg * 0.7, hb * 0.7, 0.95)
            b.badge:Show()
        else
            b:SetBackdropBorderColor(unpack(C.border))
            b.label:SetText((hover and "|cffd0d0d8" or "|cff9a9aa8") .. name .. "|r")
        end
    end
    LayoutTabInner(b)
end

----------------------------------------------------------------------
-- Dragging tabs. Along its own strip a tab swaps places with the tab the
-- cursor moves past the middle of. Pulled off the strip, the tab gets a
-- tabbed window of its own and that window follows the cursor. Let go
-- over another tabbed window's tabs or title bar and the tab moves there;
-- anywhere else the new window stays where it is.
----------------------------------------------------------------------
local tabDrag -- { key, floating, dx, dy } while a tab is held
local dragDriver = CreateFrame("Frame")
local dropMark
local TEAR_PAD = 8 -- how far above or below its strip a tab is pulled before it comes off
local DRAG_START = 3 -- pixels the mouse moves while held before it counts as a drag
local justDragged = 0 -- GetTime() when a tab drag ended: the click that ends it is no click

-- Is the cursor over frame (made taller by padY above and below)?
local function CursorIn(frame, padY)
    if not (frame and frame:IsVisible()) then return false end
    local l, r, t, b = frame:GetLeft(), frame:GetRight(), frame:GetTop(), frame:GetBottom()
    if not (l and r and t and b) then return false end
    local s = frame:GetEffectiveScale()
    local x, y = GetCursorPosition()
    x, y = x / s, y / s
    padY = padY or 0
    return x >= l and x <= r and y <= t + padY and y >= b - padY
end

-- Over the title bar of window f?
local function CursorInHeader(f)
    if not CursorIn(f) then return false end
    local _, y = GetCursorPosition()
    return y / f:GetEffectiveScale() >= f:GetTop() - HeaderH()
end

-- The other tabbed window a tab from src would be dropped on.
local function DropTarget(src)
    for _, g in ipairs(groups) do
        local f = ActiveFrame(g)
        if g ~= src and f and f:IsVisible() and (CursorIn(g.strip, 4) or CursorInHeader(f)) then
            return g
        end
    end
end

-- Where in target's tabs the cursor is: before the first shown tab
-- whose middle is right of the cursor.
local function DropIndex(target)
    local s = target.strip
    if not (s and s:IsVisible()) then return end
    local cx = GetCursorPosition() / s:GetEffectiveScale()
    local best
    for i, b in ipairs(s.buttons) do
        local l, r = b:GetLeft(), b:GetRight()
        if b:IsShown() and l and cx < (l + r) / 2 and (not best or i < best) then best = i end
    end
    return best
end

-- Outline the strip (or title bar) a tab would be dropped on; nil hides it.
local function MarkDrop(g)
    if not g then
        if dropMark then dropMark:Hide() end
        return
    end
    if not dropMark then
        dropMark = CreateFrame("Frame", nil, UIParent, BACKDROP_TEMPLATE)
        dropMark:SetFrameStrata("FULLSCREEN_DIALOG")
        dropMark:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
    end
    local a = C.accent
    dropMark:SetBackdropColor(a[1], a[2], a[3], 0.15)
    dropMark:SetBackdropBorderColor(a[1], a[2], a[3], 0.9)
    dropMark:ClearAllPoints()
    if g.strip and g.strip:IsVisible() then
        dropMark:SetAllPoints(g.strip)
    else
        local f = ActiveFrame(g)
        dropMark:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        dropMark:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, -HeaderH())
    end
    dropMark:Show()
end

-- The tab came off its strip: from now on its window follows the cursor.
-- A tab of a window with more tabs first gets a tabbed window of its own,
-- placed so the tab stays under the cursor.
local function StartFloat(d)
    local src = groupOf[d.key]
    local f = windows[d.key]
    if not (src and f) then return end
    local s = f:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    cx, cy = cx / s, cy / s
    if #src.order > 1 then
        local _, sh = ScreenSize(f)
        local w = f:GetWidth()
        local h = f.minimized and f.restoreHeight or f:GetHeight()
        local th = ns.DB.compact and 18 or 22
        -- the new window's only tab spans its width, starting at its left
        -- edge; the strip sits on top of the window. Keep the cursor on the
        -- same spot of the tab it grabbed, so the window doesn't jump sideways.
        d.dx = math.max(12, math.min(d.grabX or 40, w - 12))
        d.dy = th - 1 - math.max(2, math.min(d.grabY or th / 2, th - 2))
        local _, idx = TakeTab(d.key)
        AfterTabLeft(src, idx, d.key)
        InsertTab(d.key, NewGroup({ "TOPLEFT", cx - d.dx, cy - d.dy - sh, w, h }))
        ns.ActivateTab(d.key)
    else
        -- the window's only tab: carry the window, with the cursor on the
        -- spot it pressed (so the window catches up with the few pixels
        -- moved before the drag began)
        d.dx, d.dy = d.offX or (cx - f:GetLeft()), d.offY or (cy - f:GetTop())
    end
    d.floating = true
end

-- Move the carried window with the cursor and mark where it would drop.
local function FloatUpdate(d)
    local f = windows[d.key]
    local g = groupOf[d.key]
    if not (f and g) then return end
    local s = f:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    cx, cy = cx / s, cy / s
    local sw, sh = ScreenSize(f)
    local th = ns.DB.compact and 18 or 22
    local left = math.max(0, math.min(cx - d.dx, sw - f:GetWidth()))
    local top = math.min(sh - th, math.max(cy - d.dy, f:GetHeight()))
    PlaceTopLeft(f, left, top)
    local target = DropTarget(g)
    MarkDrop(target)
    -- see-through over a window it would join, so its tabs show through
    f:SetAlpha(target and 0.5 or 1)
end

local function EndTabDrag(drop)
    local d = tabDrag
    tabDrag = nil
    dragDriver:SetScript("OnUpdate", nil)
    MarkDrop(nil)
    if not d then return end
    if d.moved then justDragged = GetTime() end
    local f = windows[d.key]
    if f then f:SetAlpha(1) end
    local g = groupOf[d.key]
    if not (d.floating and g and f) then return end -- never left its strip: reordered in place
    local target = drop and DropTarget(g)
    if target then
        MoveTab(d.key, target, DropIndex(target))
    else
        SavePosition(f) -- the window stays where it was let go
        ns.RefreshTabs()
    end
end

local function TabDragUpdate()
    local d = tabDrag
    if not d then return end
    if not IsMouseButtonDown("LeftButton") then EndTabDrag(true); return end
    local g = groupOf[d.key]
    if not g then EndTabDrag(); return end
    if not d.moved then
        -- held but not moved yet: a click, unless it moves a few pixels
        local x, y = GetCursorPosition()
        if math.abs(x - d.sx) < DRAG_START and math.abs(y - d.sy) < DRAG_START then return end
        d.moved = true
        HideTooltip()
        -- a window's only tab has nothing to reorder: carry the window at once
        if #g.order == 1 then StartFloat(d) end
    end
    if d.floating then FloatUpdate(d); return end
    local strip = g.strip
    if not CursorIn(strip, TEAR_PAD) then
        StartFloat(d)
        if d.floating then FloatUpdate(d) end
        return
    end
    local from = IndexOf(g.order, d.key)
    if not from then return end
    local cx = GetCursorPosition() / strip:GetEffectiveScale()
    for i, b in ipairs(strip.buttons) do
        local l, r = b:GetLeft(), b:GetRight()
        if b:IsShown() and i ~= from and l and cx >= l and cx <= r then
            local mid = (l + r) / 2
            if (i > from and cx > mid) or (i < from and cx < mid) then
                tremove(g.order, from)
                tinsert(g.order, i, d.key)
                ns.RefreshTabs()
            end
            return
        end
    end
end

local TAB_CONTROLS = {
    { "Left-click", "switch" },
    { "Right-click", "close tab" },
    { "Mouse wheel", "next / previous tab" },
    { "Drag along the tabs", "reorder" },
    { "Drag off the tabs", "own window" },
    { "Drag onto a window", "move it there" },
}

local function GetTabButton(strip, i)
    local b = strip.buttons[i]
    if b then return b end
    b = CreateFrame("Button", nil, strip, BACKDROP_TEMPLATE)
    b:SetHeight(22)
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetTexture(WHITE)
    b.line:SetHeight(2)
    OnTheme(function(classic)
        b:SetBackdrop(classic and TOOLTIP_BD or FLAT)
        local pad = classic and 3 or 1
        b.line:ClearAllPoints()
        b.line:SetPoint("TOPLEFT", pad, -pad)
        b.line:SetPoint("TOPRIGHT", -pad, -pad)
        if b.key and groupOf[b.key] then StyleTab(b) end
    end)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetJustifyH("LEFT")
    b.label:SetWordWrap(false)
    -- unread count badge
    b.badge = CreateFrame("Frame", nil, b, BACKDROP_TEMPLATE)
    b.badge:SetHeight(13)
    b.badge:SetBackdrop({ bgFile = WHITE })
    b.badge.text = b.badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.badge.text:SetPoint("CENTER", 0, 0)
    b.badge:Hide()
    -- close "x", shown while the mouse is over the tab
    local function EndHover()
        if b:IsMouseOver() then return end -- still on the tab (or its x)
        b.hover = nil
        StyleTab(b)
    end
    b.close = FlatButton(b, "x", { bare = true, width = 14, height = 14, hoverColor = { 0.9, 0.25, 0.25 } })
    b.close:SetPoint("RIGHT", -3, 0)
    b.close:SetScript("OnClick", function() ns.CloseTab(b.key) end)
    b.close:HookScript("OnLeave", EndHover)
    b.close:Hide()
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    b:SetScript("OnClick", function(self, button)
        if button == "LeftButton" then
            -- letting go after a drag is not a click (the button may hold another tab by now)
            if (tabDrag and tabDrag.moved) or GetTime() - justDragged < 0.3 then return end
            ns.ActivateTab(self.key)
        else
            ns.CloseTab(self.key)
        end
    end)
    b:SetScript("OnEnter", function(self)
        self.hover = true
        StyleTab(self)
        ShowPlayerTooltip(self, "ANCHOR_TOP", self.key, TAB_CONTROLS)
    end)
    b:SetScript("OnLeave", function() HideTooltip(); EndHover() end)
    b:SetScript("OnHide", function(self) self.hover = nil end)
    -- Dragging is followed from the press itself, not the game's drag
    -- events: those start only after the mouse has moved a little, and they
    -- end when the held tab is hidden or moves to another strip (as it does
    -- when it comes off). TabDragUpdate follows it until the button is up.
    b:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" or not self.key then return end
        local f = windows[self.key]
        local sc = self:GetEffectiveScale()
        local x, y = GetCursorPosition()
        local cx, cy = x / sc, y / sc
        local l, t = self:GetLeft(), self:GetTop()
        tabDrag = {
            key = self.key, sx = x, sy = y,
            -- where on the tab it was pressed, so a torn-off window keeps it there
            grabX = l and (cx - l), grabY = t and (t - cy),
            -- and where on the window, for carrying a window's only tab
            offX = f and f:GetLeft() and (cx - f:GetLeft()),
            offY = f and f:GetTop() and (cy - f:GetTop()),
        }
        dragDriver:SetScript("OnUpdate", TabDragUpdate)
    end)
    strip.buttons[i] = b
    return b
end

----------------------------------------------------------------------
-- Tab list: with TAB_MENU_AT or more tabs, tabs keep a readable width and
-- the ones that don't fit move into a dropdown list (button at the right
-- end of the tab strip). The list shows every tab of that window.
----------------------------------------------------------------------
local TAB_MENU_AT = 7
local TAB_MENU_MIN = 4 -- tabs kept on the strip when the list is in use
local TAB_MENU_ROW_H = 20
local TAB_MENU_MAX_ROWS = 15 -- taller lists scroll
local tabMenu

local function CreateTabMenu()
    local m = CreateFrame("Frame", "DMmeTabList", UIParent, BACKDROP_TEMPLATE)
    m:SetWidth(180)
    Skin(m, "list")
    m:SetFrameStrata("FULLSCREEN_DIALOG")
    m:SetToplevel(true)
    m:SetClampedToScreen(true)
    m:EnableMouse(true)
    m:Hide()
    tinsert(UISpecialFrames, "DMmeTabList")
    m.rows = {}

    local function Row(i)
        local row = m.rows[i]
        if row then return row end
        row = CreateFrame("Button", nil, m, BACKDROP_TEMPLATE)
        row:SetHeight(TAB_MENU_ROW_H)
        row:SetPoint("TOPLEFT", 4, -(4 + (i - 1) * TAB_MENU_ROW_H))
        row:SetPoint("TOPRIGHT", -4, -(4 + (i - 1) * TAB_MENU_ROW_H))
        row:SetBackdrop({ bgFile = WHITE })
        row:SetBackdropColor(0, 0, 0, 0)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
        row.mark = row:CreateTexture(nil, "ARTWORK") -- accent bar on the active conversation
        row.mark:SetTexture(WHITE)
        row.mark:SetWidth(2)
        row.mark:SetPoint("TOPLEFT", 0, -3)
        row.mark:SetPoint("BOTTOMLEFT", 0, 3)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.text:SetPoint("LEFT", 8, 0)
        row.text:SetPoint("RIGHT", -22, 0)
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(false)
        row.del = FlatButton(row, "x", { bare = true, width = 18, height = 18, hoverColor = { 0.9, 0.25, 0.25 },
            tooltip = "Close tab", tooltipText = "Your whispers stay in the whisper list." })
        row.del:SetPoint("RIGHT", -2, 0)
        row.del:SetScript("OnClick", function() ns.CloseTab(row.key) end)
        row:SetScript("OnEnter", function(self)
            self:SetBackdropColor(1, 1, 1, 0.08)
            ShowPlayerTooltip(self, "ANCHOR_TOP", self.key,
                { { "Shift-click", "keep this list open" }, { "Right-click", "close tab" } })
        end)
        row:SetScript("OnLeave", function(self)
            self:SetBackdropColor(0, 0, 0, 0)
            HideTooltip()
        end)
        row:SetScript("OnClick", function(self, button)
            if button == "LeftButton" then
                if IsShiftKeyDown() then
                    -- Shift: switch but keep the list open, to go through several
                    m.keepOpen = true
                    ns.ActivateTab(self.key)
                    m.keepOpen = nil
                    m:Raise()
                else
                    m:Hide()
                    ns.ActivateTab(self.key)
                end
            else
                ns.CloseTab(self.key)
            end
        end)
        m.rows[i] = row
        return row
    end

    -- more than TAB_MENU_MAX_ROWS conversations: the list scrolls (mouse wheel)
    m.offset = 0
    m.more = m:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    m.more:SetPoint("BOTTOM", 0, 5)
    m:EnableMouseWheel(true)
    m:SetScript("OnMouseWheel", function(self, delta)
        self.offset = self.offset - delta
        self:Refresh()
    end)

    function m:Refresh()
        local g = self.group
        if not (g and IndexOf(groups, g)) then self:Hide(); return end
        local order = g.order
        local n, w = #order, 140
        local rows = math.min(n, TAB_MENU_MAX_ROWS)
        self.offset = math.max(0, math.min(self.offset, n - rows))
        for i = 1, rows do
            local key = order[self.offset + i]
            local row = Row(i)
            row.key = key
            local f = windows[key]
            local unread = f and f.unread or 0
            local name = ShortName(key)
            local r, gr, bl = KeyRGB(key)
            if key == g.active then
                row.text:SetText(Colorize(name, r or 1, gr or 1, bl or 1))
            elseif unread > 0 then
                row.text:SetText(KeyColorize(key, name .. " (" .. unread .. ")"))
            else
                row.text:SetText("|cff9a9aa8" .. name .. "|r")
            end
            w = math.max(w, row.text:GetStringWidth() + 40)
            row.mark:SetVertexColor(r or C.accent[1], gr or C.accent[2], bl or C.accent[3], 1)
            row.mark:SetShown(key == g.active)
            row:Show()
        end
        for i = rows + 1, #self.rows do self.rows[i]:Hide() end
        local scrolls = n > rows
        self.more:SetShown(scrolls)
        if scrolls then
            self.more:SetText(("Scroll for more  (%d-%d of %d)"):format(self.offset + 1, self.offset + rows, n))
            w = math.max(w, self.more:GetStringWidth() + 16)
        end
        self:SetWidth(math.min(w, 260))
        self:SetHeight(8 + rows * TAB_MENU_ROW_H + (scrolls and 14 or 0))
    end

    tabMenu = m
    return m
end

local function ToggleTabMenu(btn)
    local m = tabMenu or CreateTabMenu()
    local g = btn.strip.group
    if m:IsShown() and m.group == g then m:Hide(); return end
    if not g then return end
    m.group = g
    m.anchor = btn
    m:SetScale(ns.DB.scale or 1)
    m:ClearAllPoints()
    m:SetPoint("TOPRIGHT", btn, "BOTTOMRIGHT", 0, -2)
    -- start scrolled so the conversation you're on is in view
    local idx = IndexOf(g.order, g.active) or 1
    m.offset = math.max(0, idx - TAB_MENU_MAX_ROWS)
    m:Refresh()
    m:Show()
    m:Raise()
end

-- "+3" (tabs not shown), coloured like an unread tab if one of them has unread whispers
local function StyleTabMenuBtn(b, hover)
    local hidden = b.hidden or {}
    local hl
    for _, key in ipairs(hidden) do
        local f = windows[key]
        if f and (f.unread or 0) > 0 then hl = key; break end
    end
    b:SetBackdropColor(unpack(hover and C.tabHover or C.tabOff))
    if hl then
        b:SetBackdropBorderColor(KeyHighlight(hl))
    else
        b:SetBackdropBorderColor(unpack(C.border))
    end
    local text = #hidden > 0 and ("+" .. #hidden) or "All"
    if b.arrow then
        local v = hover and 1 or 0.6
        b.arrow:SetVertexColor(v, v, v + 0.05)
    end
    if hl then
        b.label:SetText(KeyColorize(hl, text))
    else
        b.label:SetText((hover and "|cffffffff" or "|cff9a9aa8") .. text .. "|r")
    end
end

local function GetTabMenuButton(strip)
    if strip.menuBtn then return strip.menuBtn end
    local b = CreateFrame("Button", nil, strip, BACKDROP_TEMPLATE)
    b.strip = strip
    b:SetSize(46, 22)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetPoint("LEFT", 7, 0)
    -- small plain chevron: the dropdown-menu arrow (points right), turned to point down
    b.arrow = b:CreateTexture(nil, "ARTWORK")
    b.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    b.arrow:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
    b.arrow:SetSize(12, 12)
    b.arrow:SetPoint("RIGHT", -6, 0)
    OnTheme(function(classic)
        b:SetBackdrop(classic and TOOLTIP_BD or FLAT)
        StyleTabMenuBtn(b)
    end)
    b:SetScript("OnClick", function(self)
        if not ns.JustMoved() then ToggleTabMenu(self) end -- letting go after a move is no click
    end)
    b:SetScript("OnEnter", function(self)
        StyleTabMenuBtn(self, true)
        local count = #(self.hidden or {})
        local g = self.strip.group
        ShowTooltip(self, "All conversations (" .. (g and #g.order or 0) .. ")",
            count > 0 and (count .. " more not shown as tabs.") or nil, { { "Drag", "move window" } })
    end)
    b:SetScript("OnLeave", function(self) StyleTabMenuBtn(self); HideTooltip() end)
    -- dragging it moves the whole tabbed window (from the press, see BeginMove)
    b:SetScript("OnMouseDown", function(self, button)
        local f = button == "LeftButton" and self.strip.group and ActiveFrame(self.strip.group)
        if f then BeginMove(f) end
    end)
    b:SetScript("OnMouseUp", EndMove)
    strip.menuBtn = b
    return b
end

local function GetStrip(g)
    if g.strip then return g.strip end
    local s = tremove(freeStrips)
    if not s then
        s = CreateFrame("Frame", nil, UIParent)
        s:SetHeight(22)
        s.buttons = {}
        -- the strip hides with the window (and on a tab switch): take the list with it
        s:SetScript("OnHide", function(self)
            if tabMenu and tabMenu.anchor == self.menuBtn and not tabMenu.keepOpen then tabMenu:Hide() end
        end)
        -- mouse wheel over the tabs: next / previous tab
        s:EnableMouseWheel(true)
        s:SetScript("OnMouseWheel", function(self, delta)
            if self.group then ns.CycleTab(-delta, self.group) end
        end)
    end
    s.group = g
    g.strip = s
    return s
end

local function RefreshGroup(g)
    local host = ActiveFrame(g)
    -- a lone conversation needs no tab: the strip appears from two tabs up,
    -- or as soon as there is more than one tabbed window (so a tab can be
    -- dragged from one to the other)
    if not host or (#g.order < 2 and #groups < 2) then
        if g.strip then g.strip:Hide() end
        return
    end
    local strip = GetStrip(g)
    strip:SetParent(host)
    strip:ClearAllPoints()
    strip:SetPoint("BOTTOMLEFT", host, "TOPLEFT", 0, -1)
    strip:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", 0, -1)
    strip:SetFrameLevel(host:GetFrameLevel() + 2)
    local th = ns.DB.compact and 18 or 22 -- tab height (compact mode: lower)
    strip:SetHeight(th)
    strip:Show()

    local order = g.order
    local buttons = strip.buttons
    local n, gap = #order, 2
    local avail = host:GetWidth()
    local widths = {}
    for i, key in ipairs(order) do
        local b = GetTabButton(strip, i)
        b.key = key
        b:SetHeight(th)
        StyleTab(b)
        local badgeW = b.badge:IsShown() and (b.badge:GetWidth() + 4) or 0
        local w = math.max(60, math.min(140 + badgeW, b.label:GetStringWidth() + 18 + badgeW))
        widths[i] = w
    end
    -- Under TAB_MENU_AT tabs: every tab gets a button.
    -- From TAB_MENU_AT up: tabs keep their width, as many as fit next to the
    -- list button (always including the active one); the rest are in the list.
    local useMenu = n >= TAB_MENU_AT
    local shown = {}
    local room = avail
    if useMenu then
        -- as many as fit at their own width, but at least TAB_MENU_MIN; they
        -- are then stretched evenly so the row is filled up to the list button
        room = avail - GetTabMenuButton(strip):GetWidth() - gap
        local k, used = 0, 0
        for i = 1, n do
            if used + widths[i] > room then break end
            k = i
            used = used + widths[i] + gap
        end
        k = math.max(k, math.min(TAB_MENU_MIN, n))
        -- the active tab first, then tabs with unread whispers (so a new
        -- whisper never hides in the list), then the rest in tab order
        local activeIdx = IndexOf(order, g.active)
        if activeIdx then shown[1] = activeIdx end
        for i, key in ipairs(order) do
            if #shown >= k then break end
            if i ~= activeIdx and KeyUnread(key) > 0 then shown[#shown + 1] = i end
        end
        for i = 1, n do
            if #shown >= k then break end
            if not IndexOf(shown, i) then shown[#shown + 1] = i end
        end
        table.sort(shown)
    else
        for i = 1, n do shown[i] = i end
    end

    -- the shown tabs share the row evenly, filling the window's width
    local k = #shown
    local even = math.floor((room - gap * (k - 1)) / k)
    local x = 0
    local isShown = {}
    for j, i in ipairs(shown) do
        isShown[i] = true
        local b = buttons[i]
        local w = even
        if j == k then w = room - x end -- last tab takes the rounding leftover
        b:SetWidth(w)
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", x, 0)
        b:Show()
        x = x + w + gap
    end
    for i = 1, #buttons do
        if not isShown[i] then buttons[i]:Hide() end
    end

    local menuBtn = strip.menuBtn
    if useMenu then
        local hidden = {}
        for i, key in ipairs(order) do
            if not isShown[i] then hidden[#hidden + 1] = key end
        end
        menuBtn.hidden = hidden
        menuBtn:SetHeight(th)
        menuBtn:ClearAllPoints()
        menuBtn:SetPoint("BOTTOMRIGHT", strip, "BOTTOMRIGHT", 0, 0)
        StyleTabMenuBtn(menuBtn)
        menuBtn:Show()
        if tabMenu and tabMenu:IsShown() and tabMenu.group == g then tabMenu:Refresh() end
    else
        if menuBtn then menuBtn:Hide() end
        if tabMenu and tabMenu.group == g then tabMenu:Hide() end
    end
end

ns.RefreshTabs = function()
    if ns.DB.tabbed then
        for _, g in ipairs(groups) do RefreshGroup(g) end
    end
    if tabMenu and tabMenu:IsShown() and not IndexOf(groups, tabMenu.group) then tabMenu:Hide() end
    if ns.UpdateSessionUI then ns.UpdateSessionUI() end
end

-- Next (step 1) / previous (step -1) tab of a tabbed window (the one last
-- switched in if none is given), wrapping around.
ns.CycleTab = function(step, g)
    g = g or focusGroup or groups[1]
    if not ns.DB.tabbed or not g or #g.order == 0 then return end
    local order = g.order
    local n = #order
    local i = IndexOf(order, g.active)
    if i then
        i = (i - 1 + step) % n + 1
    else
        i = step > 0 and 1 or n
    end
    ns.ActivateTab(order[i])
end

-- Jump to the next conversation with unread whispers: the next unread tab
-- after the one you're on, else the most recent unread whisper.
ns.NextUnread = function()
    if ns.DB.tabbed then
        -- every tabbed window's tabs, one after the other
        local all = {}
        for _, g in ipairs(groups) do
            for _, key in ipairs(g.order) do all[#all + 1] = key end
        end
        local n = #all
        local cur = IndexOf(all, ns.activeKey) or 0
        for s = 1, n do
            local key = all[(cur - 1 + s) % n + 1]
            if key ~= ns.activeKey and KeyUnread(key) > 0 then ns.ActivateTab(key); return end
        end
    end
    local best
    for key, s in pairs(ns.session) do
        if KeyUnread(key) > 0 and (not best or s.t > ns.session[best].t) then best = key end
    end
    if best then ns.OpenWindow(best) else Print("No unread whispers.") end
end

-- Show / hide the whisper windows. Hiding keeps the tabs (and, without
-- tabs, remembers which windows were open), so the next press brings the
-- same ones back. With nothing to bring back it opens the most recent
-- conversation, or the whisper list when there are none yet.
local toggledOff = {}
ns.ToggleWindows = function()
    local shown = {}
    for key, f in pairs(windows) do
        if f:IsShown() then shown[#shown + 1] = key end
    end
    if #shown > 0 then
        toggledOff = shown
        for _, key in ipairs(shown) do windows[key]:Hide() end
        return
    end

    if ns.DB.tabbed then
        if #groups > 0 then
            -- every tabbed window back, the main one last (on top, with the focus)
            for i = #groups, 1, -1 do
                local g = groups[i]
                ns.ActivateTab(g.active or g.order[1])
            end
            return
        end
    else
        local any = false
        for _, key in ipairs(toggledOff) do
            local f = windows[key]
            if f then f:Show(); f:Raise(); any = true end
        end
        toggledOff = {}
        if any then return end
    end

    local best
    for key, s in pairs(ns.session) do
        if not best or (s.t or 0) > (ns.session[best].t or 0) then best = key end
    end
    if best then
        if ns.DB.tabbed then
            ns.ActivateTab(best)
        else
            GetWindow(best, true):Raise()
        end
    elseif ns.ToggleSessionPanel then
        ns.ToggleSessionPanel()
    end
end

-- Open the conversation with whoever last whispered you, ready to type.
-- After a /reload: the most recent conversation whose last line was theirs.
-- With text (/dm r <message>): also send it to them.
ns.ReplyLast = function(text)
    local key = ns.lastIncoming
    if not (key and ns.session[key]) then
        key = nil
        for k, s in pairs(ns.session) do
            if s.incoming and (not key or (s.t or 0) > (ns.session[key].t or 0)) then key = k end
        end
    end
    if not key then Print("No whispers to reply to yet."); return end
    local f
    if ns.DB.tabbed then f = ns.ActivateTab(key) else f = GetWindow(key, true) end
    if f.minimized then SetMinimized(f, false) end
    f:Raise()
    if type(text) == "string" and text:match("%S") then SendWhisperTo(key, text) end
    f.edit:SetFocus()
    return f
end

-- The window a key binding acts on: the active tab, or without tabs the
-- shown window under the mouse, else the one with the newest message.
local function TargetWindow()
    if ns.DB.tabbed then
        -- the tabbed window under the mouse, else the one last switched in
        for _, g in ipairs(groups) do
            local f = ActiveFrame(g)
            if f and f:IsShown() and f:IsMouseOver() then return f end
        end
        local f = ActiveFrame()
        if f and f:IsShown() then return f end
        for _, g in ipairs(groups) do
            f = ActiveFrame(g)
            if f and f:IsShown() then return f end
        end
        return nil
    end
    local best
    for key, f in pairs(windows) do
        if f:IsShown() then
            if f:IsMouseOver() then return f end
            local t = ns.session[key] and ns.session[key].t or 0
            if not best or t > best.t then best = { f = f, t = t } end
        end
    end
    return best and best.f
end

ns.CloseCurrent = function()
    local f = TargetWindow()
    if not f then return end
    if ns.DB.tabbed then ns.CloseTab(f.key) else f:Hide() end
end

ns.MinimizeCurrent = function()
    local f = TargetWindow()
    if f then SetMinimized(f, not f.minimized) end
end

-- Key bindings (Bindings.xml; Options > Keybindings > DMme)
BINDING_NAME_DMME_TOGGLE = "Show / hide windows"
BINDING_NAME_DMME_REPLY = "Reply to last whisper"
BINDING_NAME_DMME_LIST = "Show / hide list"
BINDING_NAME_DMME_CLOSE = "Close current tab / window"
BINDING_NAME_DMME_MINIMIZE = "Minimize / restore window"
BINDING_NAME_DMME_MARK_READ = "Mark all as read"
function DMme_ToggleWindows() ns.ToggleWindows() end
function DMme_ReplyLast() ns.ReplyLast() end
function DMme_ToggleList() ns.ToggleSessionPanel() end
function DMme_CloseCurrent() ns.CloseCurrent() end
function DMme_MinimizeCurrent() ns.MinimizeCurrent() end
function DMme_MarkAllRead() ns.ClearAllUnread() end
BINDING_NAME_DMME_NEXT_TAB = "Next tab"
BINDING_NAME_DMME_PREV_TAB = "Previous tab"
BINDING_NAME_DMME_NEXT_UNREAD = "Next unread whisper"
function DMme_NextTab() ns.CycleTab(1) end
function DMme_PrevTab() ns.CycleTab(-1) end
function DMme_NextUnread() ns.NextUnread() end

-- Clicking anywhere outside the tab list, quick replies or emoji picker
-- closes it (clicks on the button that opened it, or on its whisper
-- window, don't). GLOBAL_MOUSE_DOWN is missing on some old clients: then
-- they close the old way (Escape or their button).
do
    local function CloseIfOutside(m, ...)
        if not (m and m:IsShown()) or m:IsMouseOver() then return end
        for i = 1, select("#", ...) do
            local o = select(i, ...)
            if o and o:IsVisible() and o:IsMouseOver() then return end
        end
        m:Hide()
    end
    local watcher = CreateFrame("Frame")
    if pcall(watcher.RegisterEvent, watcher, "GLOBAL_MOUSE_DOWN") then
        watcher:SetScript("OnEvent", function()
            if tabMenu then CloseIfOutside(tabMenu, tabMenu.anchor) end
            local r = ns.replyMenu
            if r then CloseIfOutside(r, r.anchor, r.owner) end
            local p = Emoji.picker
            if p then CloseIfOutside(p, p.anchor, p.owner) end
        end)
    end
end

local function SetTabbed(on)
    CloseAllWindows()
    ns.DB.tabbed = on and true or false
    for _, f in pairs(windows) do ApplyPosition(f) end
    Print("Tabbed window: " .. (ns.DB.tabbed and "ON" or "OFF"))
end

ns.OpenWindow = function(name)
    local key = FullName(name)
    if not key then return end
    local f
    if ns.DB.tabbed then f = ns.ActivateTab(key) else f = GetWindow(key, true) end
    if f.minimized then SetMinimized(f, false) end
    f:Raise()
    f.edit:SetFocus()
end

-- shared with the files after this one (see their 'from earlier files')
ns.ShowTooltip = ShowTooltip
ns.OpenTooltip = OpenTooltip
ns.HideTooltip = HideTooltip
ns.RedrawTooltip = RedrawTooltip
ns.AddTooltipControls = AddControls
ns.ShowPlayerTooltip = ShowPlayerTooltip
ns.FlatButton = FlatButton
ns.DEFAULT_REPLIES = DEFAULT_REPLIES
ns.Trim = Trim
ns.ApplyPosition = ApplyPosition
ns.BeginMove = BeginMove
ns.EndMove = EndMove
ns.LayoutButtons = LayoutButtons
ns.DayBreak = DayBreak
ns.UpdateTitle = UpdateTitle
ns.StartFlash = StartFlash
ns.StopFlash = StopFlash
ns.FillMessages = FillMessages
ns.RecolorAll = RecolorAll
ns.GetWindow = GetWindow
ns.IndexOf = IndexOf
ns.AddTab = AddTab
ns.CloseAllWindows = CloseAllWindows
ns.SetTabbed = SetTabbed
