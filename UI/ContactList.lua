local ADDON, ns = ...

local Theme, Anim, Data, Util, L, Widgets = ns.Theme, ns.Anim, ns.Data, ns.Util, ns.L, ns.Widgets
local CL = {}
ns.ContactList = CL

local LEFT_W = 265
local function rowH()
	return Theme.Get().layout.rowH
end
local scroll, child, empty, menu, holder, loading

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
	-- 3.3.5 ignores the sub-level argument, so the outline and the dot live on two different draw layers;
	-- inside one layer their order is not guaranteed and the outline could cover the dot completely
	local ring = parent:CreateTexture(nil, "ARTWORK")
	ring:SetTexture(DOT)
	ring:SetVertexColor(0, 0, 0, 0.9)
	local dot = parent:CreateTexture(nil, "OVERLAY")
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
	local c = Data.Lookup(key)
	if not c then
		return
	end
	local name = c.name
	local isGlobal = Data.IsGlobal(key)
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
	if isGlobal then
		add(Data.ChannelName(key) or name, nil, true)
		add(L.leave_channel, function()
			ns.LeaveChannel(key)
		end)
		return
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
	if ns.cdb.contacts[key] then
		add(ns.Archive.Text("delete_conv"), function()
			ns.Prompt.Show({
				text = string.format(ns.Archive.Text("delete_confirm"), name),
				onAccept = function()
					Data.Delete(key)
				end,
			})
		end)
	end
end

local function openMenu(key, name, class)
	if not Data.Lookup(key) then
		Data.Draft(name, class)
	end
	if not menu then
		menu = CreateFrame("Frame", "WotlkMessengerContactMenu", UIParent, "UIDropDownMenuTemplate")
		UIDropDownMenu_Initialize(menu, initMenu, "MENU")
	end
	menu.targetKey = key
	UIDropDownMenu_Initialize(menu, initMenu, "MENU")
	ToggleDropDownMenu(1, nil, menu, "cursor", 0, 0)
end

---------------------------------------------------------------- state of the virtual list
-- Only the rows that are on screen exist (a pool, recycled while scrolling). Data changes set a flag;
-- one pass per frame applies what changed, and only to the visible rows.
local pool, poolSize = {}, 0
local view = { n = 0, get = function() end }
local flags = {}
local stamp, styleStamp = 1, 1
local resizeAt

local function flag(name)
	flags[name] = true
	flags.any = true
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

local function createRow()
	local row = CreateFrame("Button", nil, child)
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
	row.name:SetJustifyH("LEFT")
	row.name:SetHeight(14)
	row.name:SetFont(Theme.Get().font, 13, "")

	row.preview = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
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
		local key = self.key
		if not key then
			return
		end
		if button == "RightButton" then
			if Data.IsGlobal(key) or not Data.IsChannel(key) then
				openMenu(key, self.pname, self.pclass)
			end
			return
		end
		if Data.IsChannel(key) then
			Data.EnsureChannel(key)
		elseif not ns.cdb.contacts[key] then
			-- a roster player: the chat opens, the contact appears with the first message
			Data.Draft(self.pname, self.pclass)
		end
		ns.Window.Select(key)
		if ns.Composer then
			ns.Composer.Focus()
		end
	end)
	return row
end

-- everything that only changes with the theme / avatar setting / row size
local function styleRow(row)
	local t, h = Theme.Get(), rowH()
	local showAvatar = ns.db.showAvatars ~= false
	row:SetHeight(h)
	row.showAvatar = showAvatar
	row.name:SetFont(t.font, 13, "")
	if showAvatar then row.avatar:Show() else row.avatar:Hide() end
	if showAvatar then
		CL.PlaceDot(row.dot, row.avatar, "CENTER", "BOTTOMRIGHT", -2, 2)
	else
		CL.PlaceDot(row.dot, row, "LEFT", "LEFT", 6, 6)
	end
	row.name:ClearAllPoints()
	row.name:SetPoint("TOPLEFT", row, "TOPLEFT", showAvatar and 49 or 14, -9)
	row.name:SetPoint("RIGHT", row.time, "LEFT", -4, 0)
	row.preview:ClearAllPoints()
	row.preview:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", showAvatar and 49 or 14, 9)
	Theme.Fill(row.sel, t.c.rowSelected)
	Theme.Fill(row.bar, t.c.accent)
	row.hover:SetTexture(Theme.WHITE)
	Anim.SetHoverColor(row.hover, t.c.rowHover)
	Theme.Fill(row.line, t.c.separator)
	row.time:SetTextColor(t.c.timestamp[1], t.c.timestamp[2], t.c.timestamp[3])
	row.preview:SetTextColor(t.c.muted[1], t.c.muted[2], t.c.muted[3])
	row.styleStamp = styleStamp
end

local function rosterUnread(name)
	local c = Data.GetContact(name)
	return c and c.unread or 0
end

-- entry: { key, c = contact } (contacts, channel rows) or a roster member { key, name, class, preview, online }
local function bindRow(row, entry, i)
	local c = entry.c or entry
	local isChan = entry.channel and true or false
	local h = rowH()
	if row.index ~= i then
		row.index = i
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -(i - 1) * h)
		row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -(i - 1) * h)
	end
	row.key, row.pname, row.pclass = entry.key, c.name, c.class
	local showAvatar = row.showAvatar
	if showAvatar then
		if isChan then
			row.avatar:SetTexture(entry.key == "@guild" and "Interface\\Icons\\INV_Shirt_GuildTabard_01"
				or (Data.IsGlobal(entry.key) and "Interface\\Icons\\INV_Misc_Note_05" or "Interface\\Icons\\INV_Misc_GroupLooking"))
			row.avatar:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		else
			setAvatar(row.avatar, c.class)
		end
	end
	local st = CL.SetDot(row.dot, c.name, isChan)
	if entry.roster and ns.db.showPresence ~= false and not st then
		st = entry.online and "on" or "off"
	end
	local dim = entry.roster and not entry.online or st == "off"
	if showAvatar then
		if row.avatar.SetDesaturated then
			row.avatar:SetDesaturated(dim)
		end
		row.avatar:SetAlpha(dim and 0.65 or 1)
	end
	local t = Theme.Get()
	local r, g, b = Util.ClassColor(c.class)
	if isChan then
		r, g, b = t.c.title[1], t.c.title[2], t.c.title[3]
	end
	row.name:SetTextColor(r, g, b)
	row.name:SetText(isChan and Data.ChannelName(entry.key) or c.name)
	row.time:SetText((entry.roster or isChan) and "" or Util.ListTime(c.last, L))

	local unread = entry.roster and rosterUnread(c.name) or c.unread or 0
	if isChan and Data.IsGlobal(entry.key) then
		unread = 0 -- global channels are too busy for a counter
	end
	local text = c.preview or ""
	if c.lastDir == "out" and text ~= "" then
		text = "|cff8ab4e8>|r " .. text
	end
	row.preview:SetText(Util.ReplaceIcons(text))
	local previewW = (child:GetWidth() or 200) - (showAvatar and 49 or 12) - 10
	if unread > 0 then
		row.badge.text:SetText(unread > 99 and "99+" or tostring(unread))
		row.badge:SetWidth(math.max(18, row.badge.text:GetStringWidth() + 10))
		row.badge:Show()
		previewW = previewW - row.badge:GetWidth() - 4
	else
		row.badge:Hide()
	end
	row.preview:SetWidth(math.max(20, previewW))

	if entry.key == ns.cdb.selected then
		row.sel:Show()
		row.bar:Show()
	else
		row.sel:Hide()
		row.bar:Hide()
	end
	row.stamp = stamp
	row:Show()
end

-- positions and fills just the rows that are visible
local function updateVisible()
	if not scroll then
		return
	end
	local h = rowH()
	local viewH = scroll:GetHeight() or 0
	if viewH < h then
		viewH = 400
	end
	local need = math.ceil(viewH / h) + 2
	if need > poolSize then
		poolSize = need
		for _, r in ipairs(pool) do
			r.index, r.stamp = nil, nil
		end
	end
	local off = scroll:GetVerticalScroll() or 0
	local first = math.max(1, math.floor(off / h) + 1)
	local last = math.min(view.n, first + poolSize - 1)
	for slot = 1, #pool do
		local r = pool[slot]
		if r.index and (r.index < first or r.index > last) then
			r.index, r.key = nil, nil
			r:Hide()
		end
	end
	for i = first, last do
		local slot = (i - 1) % poolSize + 1
		local r = pool[slot]
		if not r then
			r = createRow()
			pool[slot] = r
		end
		if r.index ~= i or r.stamp ~= stamp then
			if r.styleStamp ~= styleStamp then
				styleRow(r)
			end
			bindRow(r, view.get(i), i)
		end
	end
end

---------------------------------------------------------------- tabs
local TAB_H = 26
local SEARCH_H, SEARCH_TABS = 28, { contacts = true, guild = true }
local searchOpen, searchShown, query = false, 0, ""
local searchBtn, searchBox
local tabs, tabLine = {}, nil
local TAB_CHANNEL = { group = "@group", guild = "@guild" }
local TAB_ORDER = { "contacts", "group", "guild", "channels" }

local function tabEnabled(tab)
	if tab == "channels" then
		return ns.db.chanGlobal and true or false
	end
	return tab == "contacts" or Data.ChannelEnabled(TAB_CHANNEL[tab])
end

local function enabledTabs()
	local out = {}
	for _, tab in ipairs(TAB_ORDER) do
		if tabEnabled(tab) then
			out[#out + 1] = tab
		end
	end
	return out
end

function CL.Tab()
	local tab = ns.cdb and ns.cdb.tab or "contacts"
	if not tabEnabled(tab) then
		tab = "contacts"
	end
	return tab
end

function CL.SetTitle(tab, online, total)
	if not CL.title then
		return
	end
	-- the "new chat" button only makes sense on the contacts tab; elsewhere the title may use its space
	if CL.addBtn then
		if tab == "contacts" or tab == "channels" then CL.addBtn:Show() else CL.addBtn:Hide() end
		CL.addBtn.opts.tip = (tab == "channels") and L.join_channel or L.new_chat
		CL.title:SetWidth((ns.Window.left:GetWidth() or LEFT_W) - ((tab == "contacts" or tab == "channels") and 50 or 24) - (SEARCH_TABS[tab] and 28 or 0))
	end
	CL.LayoutSearchButton(tab)
	if tab == "contacts" then
		CL.title:SetText(L.dialogs)
	elseif tab == "channels" then
		CL.title:SetText(L.tab_channels)
	elseif tab == "group" then
		CL.title:SetText(L.tab_group)
	else
		local name = GetGuildInfo and GetGuildInfo("player")
		CL.title:SetText(name or L.tab_guild)
	end
end

---------------------------------------------------------------- the list content for the current tab
local function pinnedEntry(key)
	return { key = key, c = Data.EnsureChannel(key), channel = true }
end

local function makeView(pinned, a, b)
	local off = pinned and 1 or 0
	local na, nb = #a, b and #b or 0
	return {
		n = off + na + nb,
		get = function(i)
			if pinned then
				if i == 1 then
					return pinned
				end
				i = i - 1
			end
			if i <= na then
				return a[i]
			end
			return b[i - na]
		end,
	}
end

---------------------------------------------------------------- search (contacts and guild)
local function searchActive()
	return query ~= "" and SEARCH_TABS[CL.Tab()] and true or false
end

local function filtered(list)
	if not list or not searchActive() then
		return list
	end
	local out = {}
	for _, e in ipairs(list) do
		local name = e.c and e.c.name or e.key or ""
		if name:lower():find(query, 1, true) then
			out[#out + 1] = e
		end
	end
	return out
end

-- holder (and the search field) follow the current tab layout and the search animation
function CL.PlaceHolder()
	local left = ns.Window.left
	if not left or not holder then
		return
	end
	local top = CL.baseTop or 41
	holder:ClearAllPoints()
	holder:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -3, 4)
	holder:SetPoint("TOPLEFT", left, "TOPLEFT", 3, -(top + searchShown))
	if searchBox then
		searchBox:ClearAllPoints()
		searchBox:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -(top + 2))
		searchBox:SetPoint("TOPRIGHT", left, "TOPRIGHT", -8, -(top + 2))
		searchBox:SetAlpha(math.min(1, searchShown / SEARCH_H))
		if searchShown <= 0 and not searchOpen then searchBox:Hide() else searchBox:Show() end
	end
end

-- open or close the search field (animated); closing clears the filter
function CL.SetSearch(open, instant)
	if not searchBox then
		return
	end
	if open and not SEARCH_TABS[CL.Tab()] then
		open = false
	end
	if open == searchOpen and not instant then
		return
	end
	searchOpen = open
	local from, to = searchShown, open and SEARCH_H or 0
	if not open then
		searchBox:ClearFocus()
		if query ~= "" or searchBox:GetText() ~= "" then
			query = ""
			searchBox:SetText("")
			flag("rebuild")
		end
	end
	if instant then
		Anim.Cancel(CL, "search")
		searchShown = to
		CL.PlaceHolder()
		return
	end
	if open then
		searchBox:Show()
	end
	Anim.Run(CL, "search", 0.18, function(p)
		searchShown = from + (to - from) * p
		CL.PlaceHolder()
	end, function()
		searchShown = to
		CL.PlaceHolder()
		if open then
			searchBox:SetFocus()
		end
	end)
end

-- the magnifier sits left of the "+" button when that one is visible
function CL.LayoutSearchButton(tab)
	if not searchBtn then
		return
	end
	if SEARCH_TABS[tab] then
		searchBtn:ClearAllPoints()
		local hasAdd = (tab == "contacts" or tab == "channels")
		searchBtn:SetPoint("TOPRIGHT", ns.Window.left, "TOPRIGHT", hasAdd and -34 or -6, -8)
		searchBtn:Show()
	else
		searchBtn:Hide()
		if searchOpen or query ~= "" or searchShown > 0 then
			CL.SetSearch(false, true)
		end
	end
end

local function rebuildView()
	local tab = CL.Tab()
	local emptyText, showLoading, online, total
	if tab == "contacts" then
		local all = Data.GetContacts()
		local list = filtered(all)
		view = makeView(nil, list)
		if #list == 0 then
			emptyText = (#all > 0) and L.search_none or L.no_conversations
		end
	elseif tab == "channels" then
		-- channels themselves are the rows; there is no member list for them
		local list = Data.GlobalChannels()
		view = makeView(nil, list)
		if #list == 0 then
			emptyText = L.chan_global_none
		end
	elseif tab == "group" then
		local list
		list, online, total = ns.Presence.Group()
		view = makeView(#list > 0 and pinnedEntry("@group") or nil, list)
		if #list == 0 then
			emptyText = L.chan_not_in_group
		end
	else
		local list, ready, progress, inGuild
		list, online, total, ready, progress, inGuild = ns.Presence.Guild()
		if not inGuild then
			view = makeView(nil, {})
			emptyText = L.chan_not_in_guild
		else
			local searching = searchActive()
			local offline = (not ns.db.guildOnlyOnline) and ready and ns.Presence.GuildOffline() or nil
			view = makeView((not searching) and pinnedEntry("@guild") or nil, filtered(list), filtered(offline))
			if not ready then
				showLoading = true
			elseif searching then
				if view.n == 0 then
					emptyText = L.search_none
				end
			elseif view.n <= 1 then
				emptyText = L.roster_none_online
			end
		end
	end
	CL.SetTitle(tab, online, total)
	stamp = stamp + 1
	local h = rowH()
	child:SetHeight(math.max(1, view.n * h))
	if scroll then
		local range = math.max(0, view.n * h - (scroll:GetHeight() or 0))
		if (scroll:GetVerticalScroll() or 0) > range then
			scroll:SetVerticalScroll(range)
		end
	end
	-- the hint is shown only while the list has nothing to show
	if emptyText then
		empty:SetText(emptyText)
		empty:ClearAllPoints()
		empty:SetPoint("TOP", holder, "TOP", 0, view.n == 0 and -36 or -(h + 24))
		empty:Show()
	else
		empty:Hide()
	end
	loading.on = showLoading and true or false
	if showLoading then
		loading:ClearAllPoints()
		loading:SetPoint("TOP", holder, "TOP", 0, -(h + 18))
		loading:Show()
	else
		loading:Hide()
	end
end

-- a tab with new messages pulses (no counter: the width of the tabs is fixed)
local function stopPulse(b)
	if b.pulsing then
		Anim.Cancel(b, "pulse")
		b.pulsing = false
	end
end
local function startPulse(b)
	if b.pulsing then
		return
	end
	b.pulsing = true
	Anim.Loop(b, "pulse", 3, function(phase)
		local k = 0.5 - 0.5 * math.cos(phase * math.pi * 2)
		local t = Theme.Get()
		local a, c = t.c.muted, t.c.title
		b.text:SetTextColor(a[1] + (c[1] - a[1]) * k, a[2] + (c[2] - a[2]) * k, a[3] + (c[3] - a[3]) * k)
		b.line:SetVertexColor(c[1], c[2], c[3], k)
	end)
end

function CL.UpdateTabs()
	local current = CL.Tab()
	local t = Theme.Get()
	for _, tab in ipairs(enabledTabs()) do
		local b = tabs[tab]
		if b then
			local label = (tab == "contacts" and L.tab_contacts) or (tab == "group" and L.tab_group)
				or (tab == "channels" and L.tab_channels) or L.tab_guild
			local unread = (tab == "contacts") and Data.TotalUnread()
				or (tab == "channels" and Data.GlobalUnread() or Data.ChannelUnread(TAB_CHANNEL[tab]))
			b.text:SetText(label)
			b.active = (current == tab)
			local c = b.active and t.c.title or t.c.muted
			-- global channels are spam: that tab never pulses
			if unread > 0 and not b.active and tab ~= "channels" then
				if Anim.Enabled() then
					-- already pulsing: leave the colours alone (new messages must not make it jump)
					if not b.pulsing then
						Theme.Fill(b.line, t.c.accent, 0)
						b.line:Show()
						startPulse(b)
					end
				else
					-- animations off: a steady highlight instead of the pulse
					stopPulse(b)
					Theme.Fill(b.line, t.c.accent)
					c = t.c.title
					b.text:SetTextColor(c[1], c[2], c[3])
					b.line:Hide()
				end
			else
				stopPulse(b)
				Theme.Fill(b.line, t.c.accent)
				b.text:SetTextColor(c[1], c[2], c[3])
				if b.active then b.line:Show() else b.line:Hide() end
			end
		end
	end
end

function CL.SelectTab(tab)
	if not tabEnabled(tab) then
		tab = "contacts"
	end
	if ns.cdb.tab ~= tab then
		CL.SetSearch(false, true)
	end
	ns.cdb.tab = tab
	local sel = ns.cdb.selected
	if tab == "contacts" then
		if sel and Data.IsChannel(sel) then
			-- the dialog that was open (and not closed on purpose) comes back, otherwise none is picked
			local last = ns.cdb.lastContact
			ns.Window.Select(last and ns.cdb.contacts[last] and last or nil)
		end
	elseif tab == "channels" then
		if not (sel and Data.IsGlobal(sel)) then
			local first = Data.GlobalChannels()[1]
			ns.Window.Select(first and first.key or nil)
		end
	else
		local key = TAB_CHANNEL[tab]
		Data.EnsureChannel(key)
		ns.Window.Select(key)
		if ns.Presence then
			ns.Presence.Request()
		end
	end
	if scroll then
		scroll:SetVerticalScroll(0)
	end
	flag("rebuild")
	flag("tabs")
	if ns.Composer then
		ns.Composer.Focus()
	end
end

-- position the tabs and give the list the remaining height
function CL.LayoutTabs()
	local left = ns.Window.left
	if not left or not holder then
		return
	end
	local list = enabledTabs()
	for _, tab in ipairs(TAB_ORDER) do
		if tabs[tab] then
			tabs[tab]:Hide()
		end
	end
	local n = #list
	if n <= 1 then
		CL.baseTop = 41
		CL.PlaceHolder()
		tabLine:Hide()
		return
	end
	CL.baseTop = 41 + TAB_H + 3
	CL.PlaceHolder()
	tabLine:ClearAllPoints()
	tabLine:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -(41 + TAB_H + 1))
	tabLine:SetPoint("TOPRIGHT", left, "TOPRIGHT", -8, -(41 + TAB_H + 1))
	tabLine:Show()
	local total = left:GetWidth() - 12
	if total < 100 then
		total = LEFT_W - 12
	end
	local w = total / n
	for i, tab in ipairs(list) do
		local b = tabs[tab]
		b:SetWidth(w)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", left, "TOPLEFT", 6 + (i - 1) * w, -41)
		b:Show()
	end
	CL.UpdateTabs()
end

local function buildTabs()
	local left = ns.Window.left
	for _, tab in ipairs(TAB_ORDER) do
		local b = CreateFrame("Button", nil, left)
		b:SetHeight(TAB_H)
		b.text = ns.Theme.Text(b, "ARTWORK")
		b.text:SetPoint("CENTER", b, "CENTER", 0, 1)
		b.line = b:CreateTexture(nil, "ARTWORK")
		b.line:SetHeight(2)
		b.line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 8, 0)
		b.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -8, 0)
		b.hover = b:CreateTexture(nil, "BACKGROUND")
		b.hover:SetAllPoints(b)
		Theme.Bind(function(t)
			b.text:SetFont(t.font, 12, "")
			b.hover:SetTexture(Theme.WHITE)
			Anim.SetHoverColor(b.hover, t.c.rowHover)
		end)
		b:SetScript("OnEnter", function(self)
			Anim.Hover(self.hover, true, Theme.Get().anim.hover)
			if not self.active then
				local c = Theme.Get().c.text
				self.text:SetTextColor(c[1], c[2], c[3])
			end
		end)
		b:SetScript("OnLeave", function(self)
			Anim.Hover(self.hover, false, Theme.Get().anim.hover)
			if not self.active then
				local c = Theme.Get().c.muted
				self.text:SetTextColor(c[1], c[2], c[3])
			end
		end)
		b:SetScript("OnClick", function()
			CL.SelectTab(tab)
		end)
		b:SetScript("OnHide", function(self)
			stopPulse(self)
		end)
		b:SetScript("OnShow", function()
			CL.UpdateTabs()
		end)
		b:Hide()
		tabs[tab] = b
	end
	tabLine = left:CreateTexture(nil, "ARTWORK")
	tabLine:SetHeight(1)
	Theme.Bind(function(t)
		Theme.Fill(tabLine, t.c.separator)
	end)
	tabLine:Hide()
end

---------------------------------------------------------------- processing
-- legacy entry points
function CL.Dirty()
	flag("rebuild")
end

local function process()
	local f = flags
	flags = {}
	if f.layout then
		CL.LayoutTabs()
		if child and scroll then
			child:SetWidth(math.max(1, scroll:GetWidth()))
		end
		f.rebuild, f.restyle = true, true
	end
	if f.restyle then
		styleStamp = styleStamp + 1
		stamp = stamp + 1
	end
	if f.rebuild then
		rebuildView()
	elseif f.rebind then
		stamp = stamp + 1
	end
	if f.rebuild or f.rebind or f.restyle or f.layout or f.scroll then
		updateVisible()
	end
	if f.rebuild or f.rebind or f.tabs or f.layout then
		CL.UpdateTabs()
	end
end

function CL.ViewCount()
	process()
	return view and view.n or 0
end

function CL.Refresh()
	flag("rebuild")
	flag("tabs")
	process()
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
			if CL.Tab() == "channels" then
				-- join a channel by name (the password may follow after a space)
				ns.Prompt.Show({
					text = L.join_channel_prompt,
					edit = true,
					onAccept = function(text)
						local name, pass = Util.Trim(text or ""):match("^(%S+)%s*(.-)$")
						if name and name ~= "" then
							ns.JoinChannel(name, pass ~= "" and pass or nil)
						end
					end,
				})
				return
			end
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
	CL.addBtn = add
	title:SetJustifyH("LEFT")
	-- flat style shows the icon only, blizzard style the "+" text
	Theme.Bind(function(t)
		add.opts.text = (t.style == "flat") and nil or "+"
		add:Refresh()
		title:SetFont(t.font, 14, "")
		title:SetTextColor(t.c.title[1], t.c.title[2], t.c.title[3])
	end)

	searchBtn = Widgets.Button(left, {
		name = "WotlkMessengerSearch", w = 26, h = 24, icon = Theme.MEDIA .. "search", kind = "ghost",
		tip = L.tip_search, tipAnchor = "ANCHOR_RIGHT",
		onClick = function()
			CL.SetSearch(not searchOpen)
		end,
	})
	searchBtn:SetPoint("TOPRIGHT", left, "TOPRIGHT", -34, -8)
	searchBtn:Hide()
	CL.searchBtn = searchBtn

	searchBox = Widgets.EditBox(left, { name = "WotlkMessengerSearchBox", h = 24, maxLetters = 40 })
	searchBox:Hide()
	searchBox.hint = ns.Theme.Text(searchBox, "OVERLAY")
	searchBox.hint:SetPoint("LEFT", searchBox, "LEFT", 8, 0)
	searchBox.hint:SetText(L.search_ph)
	Theme.Bind(function(t)
		searchBox.hint:SetFont(t.font, 12, "")
		searchBox.hint:SetTextColor(t.c.muted[1], t.c.muted[2], t.c.muted[3])
	end)
	searchBox:SetScript("OnTextChanged", function(self)
		local text = self:GetText() or ""
		if text == "" then self.hint:Show() else self.hint:Hide() end
		local q = Util.Trim(text):lower()
		if q ~= query then
			query = q
			if scroll then scroll:SetVerticalScroll(0) end
			flag("rebuild")
		end
	end)
	searchBox:SetScript("OnEscapePressed", function()
		CL.SetSearch(false)
	end)
	searchBox:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
	end)
	CL.searchBox = searchBox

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
	-- resizing fires every frame: apply the new size once it settles
	scroll.onResize = function()
		resizeAt = 0.12
	end
	scroll:HookScript("OnVerticalScroll", function()
		if view.n > 0 then
			updateVisible()
		end
	end)

	empty = ns.Theme.Text(holder, "ARTWORK")
	empty:SetPoint("TOP", holder, "TOP", 0, -36)
	empty:SetWidth(LEFT_W - 40)
	empty:SetJustifyH("CENTER")
	empty:SetText(L.no_conversations)
	Theme.Bind(function(t)
		empty:SetFont(t.font, 12, "")
		empty:SetTextColor(t.c.muted[1], t.c.muted[2], t.c.muted[3])
	end)

	-- loading indicator (guild roster is read in slices)
	loading = CreateFrame("Frame", nil, holder)
	loading:SetSize(LEFT_W - 50, 36)
	loading.text = ns.Theme.Text(loading, "ARTWORK")
	loading.text:SetPoint("TOP", loading, "TOP", 0, 0)
	loading.track = loading:CreateTexture(nil, "ARTWORK")
	loading.track:SetHeight(4)
	loading.track:SetPoint("BOTTOMLEFT", loading, "BOTTOMLEFT", 0, 4)
	loading.track:SetPoint("BOTTOMRIGHT", loading, "BOTTOMRIGHT", 0, 4)
	loading.fill = loading:CreateTexture(nil, "OVERLAY")
	loading.fill:SetHeight(4)
	loading.fill:SetPoint("BOTTOMLEFT", loading, "BOTTOMLEFT", 0, 4)
	loading.fill:SetWidth(1)
	Theme.Bind(function(t)
		loading.text:SetFont(t.font, 12, "")
		loading.text:SetTextColor(t.c.muted[1], t.c.muted[2], t.c.muted[3])
		Theme.Fill(loading.track, t.c.scrollTrack)
		Theme.Fill(loading.fill, t.c.accent)
	end)
	loading:Hide()

	buildTabs()
	CL.LayoutTabs()

	local driver = CreateFrame("Frame", nil, left)
	local dots, shown = 0, -1
	driver:SetScript("OnUpdate", function(_, elapsed)
		if not ns.Window.frame:IsShown() then
			return
		end
		if resizeAt then
			resizeAt = resizeAt - elapsed
			if resizeAt <= 0 then
				resizeAt = nil
				flag("layout")
			end
		end
		if flags.any then
			process()
		end
		if loading.on then
			local _, _, _, _, progress = ns.Presence.Guild()
			local pct = math.floor((progress or 0) * 100)
			if pct ~= shown then
				shown = pct
				loading.text:SetText(L.roster_loading .. " " .. pct .. "%")
				loading.fill:SetWidth(math.max(1, (loading:GetWidth() or 100) * (progress or 0)))
			end
		end
	end)

	flag("rebuild")
	flag("layout")
	flag("tabs")
end

ns.On("WINDOW_BUILT", build)
-- the list follows the opened channel chat (also when it was opened from elsewhere)
ns.On("SELECTION_CHANGED", function()
	local sel = ns.cdb.selected
	if sel == "@group" and tabEnabled("group") then
		if ns.cdb.tab ~= "group" then
			ns.cdb.tab = "group"
			flag("rebuild")
		end
	elseif sel == "@guild" and tabEnabled("guild") then
		if ns.cdb.tab ~= "guild" then
			ns.cdb.tab = "guild"
			flag("rebuild")
		end
	elseif sel and Data.IsGlobal(sel) and tabEnabled("channels") then
		if ns.cdb.tab ~= "channels" then
			ns.cdb.tab = "channels"
			flag("rebuild")
		end
	end
	flag("rebind")
	flag("tabs")
end)
local function messageChanged()
	-- contacts are ordered by the last message; rosters only need a repaint
	if CL.Tab() == "contacts" then
		flag("rebuild")
	else
		flag("rebind")
	end
	flag("tabs")
end
ns.On("MESSAGE", messageChanged)
ns.On("CONTACT_ADDED", messageChanged)
ns.On("CONTACT_REMOVED", messageChanged)
ns.On("CONTACT_CHANGED", messageChanged)
ns.On("UNREAD_CHANGED", function()
	flag("rebind")
	flag("tabs")
end)
ns.On("PRESENCE_CHANGED", function()
	flag("rebind")
end)
ns.On("ROSTER_CHANGED", function()
	flag("rebuild")
end)
ns.On("CHANNELS_CHANGED", function()
	flag("rebuild")
	flag("tabs")
end)
ns.On("THEME_CHANGED", function()
	flag("layout")
end)
ns.On("WINDOW_RESIZED", function()
	flag("layout")
end)
ns.On("WINDOW_SHOWN", function()
	flag("rebuild")
	flag("tabs")
end)
ns.On("SETTING_CHANGED", function(key)
	if key == "showAvatars" or key == "time24" or key == "language" then
		flag("restyle")
	elseif key == "showPresence" then
		flag("rebind")
	elseif key == "guildOnlyOnline" then
		flag("rebuild")
	elseif key == "chanGroup" or key == "chanGuild" or key == "chanGlobal" then
		-- a disabled channel can no longer stay selected
		local sel = ns.cdb.selected
		if sel and Data.IsChannel(sel) and not Data.ChannelEnabled(sel) then
			ns.Window.Select(nil)
		end
		if not tabEnabled(ns.cdb.tab or "contacts") then
			ns.cdb.tab = "contacts"
		end
		flag("layout")
	end
end)
