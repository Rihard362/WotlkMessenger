local ADDON, ns = ...

local Theme, Anim, Data, Util, L, Widgets = ns.Theme, ns.Anim, ns.Data, ns.Util, ns.L, ns.Widgets
local CL = {}
ns.ContactList = CL

local LEFT_W = 210
local rows = {}
local function rowH()
	return Theme.Get().layout.rowH
end
local scroll, child, empty, menu, holder
local dirty = false

local CLASS_ICONS = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"

local function setAvatar(tex, classFile)
	local coords = classFile and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classFile]
	if coords then
		tex:SetTexture(CLASS_ICONS)
		tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
	else
		tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
		tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	end
end
CL.SetAvatar = setAvatar

-- presence dot: green = online, yellow = away, red = busy, grey = offline, hidden = unknown
local DOT = "Interface\\AddOns\\" .. ADDON .. "\\Media\\dot"
local DOT_COLOR = {
	on = { 0.2, 0.85, 0.3 }, afk = { 1, 0.8, 0.1 }, dnd = { 0.9, 0.25, 0.25 }, off = { 0.55, 0.55, 0.55 },
}
function CL.MakeDot(parent, size)
	local ring = parent:CreateTexture(nil, "OVERLAY", nil, 6)
	ring:SetTexture(DOT)
	ring:SetVertexColor(0, 0, 0, 0.9)
	local dot = parent:CreateTexture(nil, "OVERLAY", nil, 7)
	dot:SetTexture(DOT)
	dot.ring = ring
	dot.size = size
	return dot
end
function CL.PlaceDot(dot, anchor, point, rel, x, y)
	dot.ring:SetSize(dot.size + 3, dot.size + 3)
	dot:SetSize(dot.size, dot.size)
	dot:ClearAllPoints()
	dot:SetPoint(point, anchor, rel, x, y)
	dot.ring:ClearAllPoints()
	dot.ring:SetPoint("CENTER", dot, "CENTER", 0, 0)
end
-- returns the status that was applied (or nil)
function CL.SetDot(dot, name, isChannel)
	local s = (not isChannel) and ns.Presence and ns.Presence.Get(name) or nil
	local c = s and DOT_COLOR[s]
	if c then
		dot:SetVertexColor(c[1], c[2], c[3], 1)
		dot:Show()
		dot.ring:Show()
	else
		dot:Hide()
		dot.ring:Hide()
	end
	return s
end

---------------------------------------------------------------- context menu
local function initMenu(self, level)
	local key = menu.targetKey
	local c = key and ns.cdb.contacts[key]
	if not c then
		return
	end
	local name = c.name
	local function add(text, func, isTitle)
		local info = UIDropDownMenu_CreateInfo and UIDropDownMenu_CreateInfo() or {}
		info.text = text
		info.notCheckable = 1
		if isTitle then
			info.isTitle = 1
		else
			info.func = func
		end
		UIDropDownMenu_AddButton(info, level)
	end
	add(name, nil, true)
	add(L.invite, function()
		local invite = InviteUnit or InviteByName
		if invite then
			invite(name)
		end
	end)
	add(L.add_friend, function()
		if AddFriend then
			AddFriend(name)
		end
	end)
	add(L.ignore, function()
		if AddIgnore then
			AddIgnore(name)
		end
	end)
	add(L.who, function()
		if SendWho then
			SendWho("n-\"" .. name .. "\"")
		end
	end)
	add(L.delete_conv, function()
		ns.Prompt.Show({
			text = string.format(L.delete_confirm, name),
			onAccept = function()
				Data.Delete(key)
			end,
		})
	end)
end

local function openMenu(key)
	if not menu then
		menu = CreateFrame("Frame", "WotlkMessengerContactMenu", UIParent, "UIDropDownMenuTemplate")
		UIDropDownMenu_Initialize(menu, initMenu, "MENU")
	end
	menu.targetKey = key
	UIDropDownMenu_Initialize(menu, initMenu, "MENU")
	ToggleDropDownMenu(1, nil, menu, "cursor", 0, 0)
end

---------------------------------------------------------------- rows
local function makeBadge(row)
	local b = CreateFrame("Frame", nil, row)
	b:SetHeight(18)
	b:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 7)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
	Theme.Bind(function(t)
		Theme.Backdrop(b, t.bd.badge, t.c.badge, t.c.badgeBorder)
		b.text:SetTextColor(t.c.badgeText[1], t.c.badgeText[2], t.c.badgeText[3])
	end)
	return b
end

local function createRow(i)
	local row = CreateFrame("Button", nil, child)
	row.index = i
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	row.sel = row:CreateTexture(nil, "BACKGROUND")
	row.sel:SetAllPoints(row)
	row.bar = row:CreateTexture(nil, "BORDER")
	row.bar:SetWidth(3)
	row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
	row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
	row.hover = row:CreateTexture(nil, "BORDER")
	row.hover:SetAllPoints(row)
	row.line = row:CreateTexture(nil, "BORDER")
	row.line:SetHeight(1)
	row.line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, 0)
	row.line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 0)

	row.avatar = row:CreateTexture(nil, "ARTWORK")
	row.avatar:SetSize(32, 32)
	row.avatar:SetPoint("LEFT", row, "LEFT", 9, 0)

	row.dot = CL.MakeDot(row, 9)
	row.time = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	row.time:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -9)
	row.time:SetJustifyH("RIGHT")

	row.name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	row.name:SetPoint("TOPLEFT", row.avatar, "TOPRIGHT", 8, -1)
	row.name:SetPoint("RIGHT", row.time, "LEFT", -4, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetHeight(14)
	row.name:SetFont(Theme.Get().font, 13, "")

	row.preview = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	row.preview:SetPoint("BOTTOMLEFT", row.avatar, "BOTTOMRIGHT", 8, 1)
	row.preview:SetJustifyH("LEFT")
	row.preview:SetHeight(12)

	row.badge = makeBadge(row)

	row:SetScript("OnEnter", function(self)
		Anim.Hover(self.hover, true, Theme.Get().anim.hover)
	end)
	row:SetScript("OnLeave", function(self)
		Anim.Hover(self.hover, false, Theme.Get().anim.hover)
	end)
	row:SetScript("OnClick", function(self, button)
		if not self.key then
			return
		end
		if button == "RightButton" then
			openMenu(self.key)
		else
			ns.Window.Select(self.key)
			if ns.Composer then
				ns.Composer.Focus()
			end
		end
	end)
	return row
end

local function applyRow(row, entry, selected)
	local c, t = entry.c, Theme.Get()
	local h = rowH()
	row.key = entry.key
	row:SetHeight(h)
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -(row.index - 1) * h)
	row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -(row.index - 1) * h)
	local showAvatar = ns.db.showAvatars ~= false
	if showAvatar then
		setAvatar(row.avatar, c.class)
		row.avatar:Show()
	else
		row.avatar:Hide()
	end
	local isChan = Data.IsChannel(entry.key)
	local st = CL.SetDot(row.dot, c.name, isChan)
	if showAvatar then
		CL.PlaceDot(row.dot, row.avatar, "CENTER", "BOTTOMRIGHT", -2, 2)
	else
		CL.PlaceDot(row.dot, row, "LEFT", "LEFT", 6, 6)
	end
	if row.avatar.SetDesaturated then
		row.avatar:SetDesaturated(st == "off")
	end
	row.avatar:SetAlpha(st == "off" and 0.65 or 1)
	row.name:ClearAllPoints()
	row.name:SetPoint("TOPLEFT", row, "TOPLEFT", showAvatar and 49 or 14, -9)
	row.name:SetPoint("RIGHT", row.time, "LEFT", -4, 0)
	local r, g, b = Util.ClassColor(c.class)
	row.name:SetTextColor(r, g, b)
	row.name:SetText(c.name)
	row.time:SetText(Util.ListTime(c.last, L))

	local unread = c.unread or 0
	local text = c.preview or ""
	if c.lastDir == "out" and text ~= "" then
		text = "|cff8ab4e8>|r " .. text
	end
	row.preview:SetText(text)
	row.preview:ClearAllPoints()
	row.preview:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", showAvatar and 49 or 14, 9)
	local previewW = row:GetWidth() - (showAvatar and 49 or 12) - 10
	if unread > 0 then
		row.badge.text:SetText(unread > 99 and "99+" or tostring(unread))
		row.badge:SetWidth(math.max(18, row.badge.text:GetStringWidth() + 10))
		row.badge:Show()
		previewW = previewW - row.badge:GetWidth() - 4
	else
		row.badge:Hide()
	end
	row.preview:SetWidth(math.max(20, previewW))

	Theme.Fill(row.sel, t.c.rowSelected)
	Theme.Fill(row.bar, t.c.accent)
	row.hover:SetTexture(Theme.WHITE)
	Anim.SetHoverColor(row.hover, t.c.rowHover)
	Theme.Fill(row.line, t.c.separator)
	row.time:SetTextColor(t.c.timestamp[1], t.c.timestamp[2], t.c.timestamp[3])
	row.preview:SetTextColor(t.c.muted[1], t.c.muted[2], t.c.muted[3])
	if selected then
		row.sel:Show()
		row.bar:Show()
	else
		row.sel:Hide()
		row.bar:Hide()
	end
	row:Show()
end

function CL.Refresh()
	if not child then
		return
	end
	local list = Data.GetContacts()
	local selected = ns.cdb.selected
	child:SetWidth(math.max(1, scroll:GetWidth()))
	local ROW_H = rowH()
	for i = 1, #list do
		rows[i] = rows[i] or createRow(i)
		applyRow(rows[i], list[i], list[i].key == selected)
	end
	for i = #list + 1, #rows do
		rows[i].key = nil
		rows[i]:Hide()
	end
	child:SetHeight(math.max(1, #list * ROW_H))
	CL.UpdateTabs()
	if #list == 0 then
		empty:Show()
	else
		empty:Hide()
	end
	dirty = false
end

function CL.Dirty()
	dirty = true
end

---------------------------------------------------------------- channel tabs (bottom of the list)
local TAB_H = 28
local tabs = {}

local function enabledTabs()
	local out = {}
	for _, key in ipairs(Data.CHANNELS) do
		if Data.ChannelEnabled(key) then
			out[#out + 1] = key
		end
	end
	return out
end

-- position the tabs and give the list the remaining height
function CL.LayoutTabs()
	local left = ns.Window.left
	if not left or not holder then
		return
	end
	local list = enabledTabs()
	for _, key in ipairs(Data.CHANNELS) do
		if tabs[key] then
			tabs[key]:Hide()
		end
	end
	local n = #list
	holder:ClearAllPoints()
	holder:SetPoint("TOPLEFT", left, "TOPLEFT", 3, -41)
	if n == 0 then
		holder:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -3, 4)
		return
	end
	holder:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -3, TAB_H + 14)
	local gap = 4
	local total = left:GetWidth() - 16
	if total < 100 then
		total = LEFT_W - 16
	end
	local w = (total - gap * (n - 1)) / n
	for i, key in ipairs(list) do
		local b = tabs[key]
		b:SetWidth(w)
		b:ClearAllPoints()
		b:SetPoint("BOTTOMLEFT", left, "BOTTOMLEFT", 8 + (i - 1) * (w + gap), 8)
		b:Show()
	end
	CL.UpdateTabs()
end

function CL.UpdateTabs()
	local list = enabledTabs()
	for _, key in ipairs(list) do
		local b = tabs[key]
		if b then
			local label = (#list > 1) and (key == "@group" and L.tab_group or L.tab_guild) or Data.ChannelName(key)
			local unread = Data.ChannelUnread(key)
			if unread > 0 then
				label = label .. " |cffffd100" .. (unread > 99 and "99+" or unread) .. "|r"
			end
			b.opts.text = label
			b.opts.kind = (ns.cdb.selected == key) and "accent" or "normal"
			b:Refresh()
		end
	end
end

local function buildTabs()
	local left = ns.Window.left
	for _, key in ipairs(Data.CHANNELS) do
		local b = Widgets.Button(left, {
			text = Data.ChannelName(key), w = 96, h = TAB_H - 2, kind = "normal",
			onClick = function()
				Data.EnsureChannel(key)
				ns.Window.Select(key)
				if ns.Composer then
					ns.Composer.Focus()
				end
			end,
		})
		b:Hide()
		tabs[key] = b
	end
end

---------------------------------------------------------------- build
local function build()
	local left = ns.Window.left

	local title = ns.Theme.Text(left, "ARTWORK")
	title:SetPoint("TOPLEFT", left, "TOPLEFT", 12, -13)
	title:SetText(L.dialogs)
	CL.title = title

	local add = Widgets.Button(left, {
		name = "WotlkMessengerNewChat", w = 26, h = 24, text = "+", icon = Theme.MEDIA .. "new_whisper", kind = "ghost",
		tip = L.new_chat, tipAnchor = "ANCHOR_RIGHT",
		onClick = function()
			ns.Prompt.Show({
				text = L.new_chat_prompt,
				edit = true,
				onAccept = function(name)
					name = Util.Trim(name or "")
					if name ~= "" then
						ns.OpenConversation(name)
					end
				end,
			})
		end,
	})
	add:SetPoint("TOPRIGHT", left, "TOPRIGHT", -6, -8)
	-- flat style shows the icon only, blizzard style the "+" text
	Theme.Bind(function(t)
		add.opts.text = (t.style == "flat") and nil or "+"
		add:Refresh()
		title:SetFont(t.font, 14, "")
		title:SetTextColor(t.c.title[1], t.c.title[2], t.c.title[3])
	end)

	local sep = left:CreateTexture(nil, "ARTWORK")
	sep:SetHeight(1)
	sep:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -38)
	sep:SetPoint("TOPRIGHT", left, "TOPRIGHT", -8, -38)
	Theme.Bind(function(t)
		Theme.Fill(sep, t.c.separator)
	end)

	holder, scroll, child = Widgets.ScrollFrame(left, "WotlkMessengerContactScroll")
	holder:SetPoint("TOPLEFT", left, "TOPLEFT", 3, -41)
	holder:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -3, 4)
	scroll.onResize = function()
		dirty = true
	end

	empty = ns.Theme.Text(left, "ARTWORK")
	empty:SetPoint("TOP", left, "TOP", 0, -76)
	empty:SetWidth(LEFT_W - 40)
	empty:SetJustifyH("CENTER")
	empty:SetText(L.no_conversations)
	Theme.Bind(function(t)
		empty:SetFont(t.font, 12, "")
		empty:SetTextColor(t.c.muted[1], t.c.muted[2], t.c.muted[3])
	end)

	buildTabs()
	CL.LayoutTabs()

	-- coalesced refresh
	local driver = CreateFrame("Frame", nil, left)
	driver:SetScript("OnUpdate", function()
		if dirty and ns.Window.frame:IsShown() then
			CL.Refresh()
		end
	end)

	CL.Refresh()
end

ns.On("WINDOW_BUILT", build)
for _, e in ipairs({ "MESSAGE", "CONTACT_ADDED", "CONTACT_REMOVED", "CONTACT_CHANGED", "UNREAD_CHANGED", "SELECTION_CHANGED", "THEME_CHANGED", "WINDOW_RESIZED", "PRESENCE_CHANGED" }) do
	ns.On(e, CL.Dirty)
end
ns.On("SETTING_CHANGED", function(key)
	if key == "showAvatars" or key == "time24" or key == "language" then
		CL.Dirty()
	elseif key == "chanGroup" or key == "chanGuild" then
		-- a disabled channel can no longer stay selected
		local sel = ns.cdb.selected
		if sel and Data.IsChannel(sel) and not Data.ChannelEnabled(sel) then
			ns.Window.Select(nil)
		end
		CL.LayoutTabs()
		CL.Dirty()
	end
end)
ns.On("THEME_CHANGED", function()
	CL.LayoutTabs()
end)
ns.On("WINDOW_RESIZED", function()
	CL.LayoutTabs()
end)
ns.On("WINDOW_SHOWN", function()
	CL.Refresh()
end)
