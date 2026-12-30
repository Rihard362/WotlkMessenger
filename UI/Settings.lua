local ADDON, ns = ...

-- Settings view: side navigation + one scrollable page per section.
-- Pages are described declaratively below; every control reads/writes ns.db through ns.Get / ns.Set.
local Theme, Anim, Data, L, Widgets, Util = ns.Theme, ns.Anim, ns.Data, ns.L, ns.Widgets, ns.Util
local S = {}
ns.Settings = S

local NAV_W = 176

local SOUNDS = {
	{ "TellMessage", "snd_whisper" },
	{ "MapPing", "snd_ping" },
	{ "ReadyCheck", "snd_ready" },
	{ "RaidWarning", "snd_raid" },
	{ "igPlayerInvite", "snd_invite" },
	{ "AuctionWindowOpen", "snd_auction" },
	{ "igQuestListOpen", "snd_quest" },
}

function ns.PlaySound(name)
	if name and name ~= "none" and PlaySound then
		PlaySound(name)
	end
end

---------------------------------------------------------------- control helpers (build a row inside `page`)
local function pageApi(page)
	local api = { frame = page.frame }
	local function push(row)
		page.rows[#page.rows + 1] = row
		return row
	end
	function api.header(key)
		return push(Widgets.Header(page.frame, L[key]))
	end
	function api.note(key)
		return push(Widgets.Note(page.frame, L[key]))
	end
	function api.toggle(key, tipKey)
		return push(Widgets.Toggle(page.frame, {
			label = L["opt_" .. key],
			tip = tipKey and L[tipKey] or (rawget(L, "tip_" .. key) and L["tip_" .. key]),
			get = function()
				return ns.Get(key) ~= false and ns.Get(key) ~= nil
			end,
			set = function(v)
				ns.Set(key, v)
			end,
		}))
	end
	function api.slider(key, min, max, step, fmt, decimals)
		return push(Widgets.Slider(page.frame, {
			label = L["opt_" .. key], min = min, max = max, step = step, decimals = decimals, fmt = fmt,
			get = function()
				return ns.Get(key)
			end,
			set = function(v)
				ns.Set(key, v)
			end,
		}))
	end
	function api.choice(key, options, onSet)
		return push(Widgets.Choice(page.frame, {
			label = L["opt_" .. key], options = options,
			get = function()
				return ns.Get(key)
			end,
			set = function(v)
				if onSet then
					onSet(v)
				else
					ns.Set(key, v)
				end
			end,
		}))
	end
	function api.text(key)
		return push(Widgets.TextField(page.frame, {
			label = L["opt_" .. key], maxLetters = 500,
			get = function()
				return ns.Get(key)
			end,
			set = function(v)
				ns.Set(key, v)
			end,
		}))
	end
	function api.action(labelKey, buttonKey, onClick, kind, tipKey)
		return push(Widgets.ActionRow(page.frame, {
			label = L[labelKey], button = L[buttonKey], onClick = onClick, kind = kind, tip = tipKey and L[tipKey],
		}))
	end
	function api.custom(row)
		return push(row)
	end
	function api.stat(key)
		return push(Widgets.Stat(page.frame, {
			label = L["opt_" .. key],
			get = function()
				return ns.Get(key) or 0
			end,
		}))
	end
	return api
end

local function pct(v)
	return string.format("%d%%", math.floor(v * 100 + 0.5))
end
local function plain(v)
	return tostring(v)
end

---------------------------------------------------------------- hotkey row
local BIND = "WOTLKMESSENGER_TOGGLE"
local MODIFIER_KEYS = { LSHIFT = 1, RSHIFT = 1, LCTRL = 1, RCTRL = 1, LALT = 1, RALT = 1 }

local function bindText()
	local key = GetBindingKey and GetBindingKey(BIND)
	if not key then
		return L.bind_none
	end
	return GetBindingText and GetBindingText(key, "KEY_") or key
end

local function saveBindings()
	if SaveBindings and GetCurrentBindingSet then
		SaveBindings(GetCurrentBindingSet())
	end
end

local function hotkeyRow(a)
	local row = a.action("opt_bindToggle", "bind_none", nil, nil, "tip_bindToggle")
	local b = row.button
	local capturing = false
	local function refresh()
		capturing = false
		b:EnableKeyboard(false)
		b.opts.text = bindText()
		b:Refresh()
	end
	b.opts.onClick = function()
		capturing = true
		b.opts.text = L.bind_press
		b:Refresh()
		b:EnableKeyboard(true)
	end
	b:SetScript("OnKeyDown", function(self, key)
		if not capturing or MODIFIER_KEYS[key] then
			return
		end
		if key ~= "ESCAPE" then
			local combo = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
			-- one key for this action: drop the old ones first
			local old = { GetBindingKey(BIND) }
			for _, k in ipairs(old) do
				SetBinding(k)
			end
			SetBinding(combo, BIND)
			saveBindings()
		end
		refresh()
	end)
	b:SetScript("OnHide", refresh)
	b.opts.text = bindText()
	b:Refresh()
	local clear = a.action("opt_bindClear", "bind_clear", function()
		for _, k in ipairs({ GetBindingKey(BIND) }) do
			SetBinding(k)
		end
		saveBindings()
		refresh()
	end)
end

---------------------------------------------------------------- pages
local PAGES = {
	{
		id = "general", icon = "nav_general",
		build = function(a)
			a.header("sec_storage")
			a.slider("maxHistory", 0, 5000, 100, function(v)
				return v == 0 and L.unlimited or tostring(v)
			end)
			a.slider("maxConversations", 50, 2000, 50, plain)
			a.toggle("clearOnLogout")
			a.header("sec_time")
			a.toggle("time24")
			a.choice("language", {
				{ value = "auto", label = L.lang_auto },
				{ value = "enUS", label = "English" },
				{ value = "ruRU", label = "Русский" },
			})
			a.note("note_reload")
			a.action("opt_reload", "reload_ui", function()
				ReloadUI()
			end)
			a.header("sec_data")
			a.action("opt_clearAll", "btn_archive", function()
				ns.Prompt.Show({
					text = ns.Archive.Text("confirm_clearAll"),
					onAccept = function()
						Data.Wipe()
					end,
				})
			end, "danger")
		end,
	},
	{
		id = "appearance", icon = "nav_appearance",
		build = function(a)
			a.header("sec_theme")
			local opts = {}
			for _, t in ipairs(Theme.List()) do
				local def = Theme.themes[t.id]
				opts[#opts + 1] = { value = t.id, label = rawget(L, "theme_" .. t.id) and L["theme_" .. t.id] or def.name }
			end
			a.choice("theme", opts, function(v)
				Theme.Set(v)
			end)
			a.header("sec_size")
			a.slider("scale", 0.7, 1.3, 0.05, pct, 2)
			a.slider("windowAlpha", 0.4, 1, 0.05, pct, 2)
			a.slider("fontSize", 10, 18, 1, plain)
			a.slider("bubbleWidth", 50, 90, 2, function(v)
				return v .. "%"
			end)
			a.header("sec_chat")
			a.toggle("showTimestamps")
			a.toggle("showAvatars")
			a.toggle("bubblesLeft")
			a.toggle("messageIcons")
			a.toggle("showPresence")
			a.toggle("mergeMessages")
			a.toggle("animations")
		end,
	},
	{
		id = "notifications", icon = "nav_notifications",
		build = function(a)
			a.header("sec_sound")
			a.toggle("sound")
			local opts = { { value = "none", label = L.snd_none } }
			for _, s in ipairs(SOUNDS) do
				opts[#opts + 1] = { value = s[1], label = L[s[2]] }
			end
			a.choice("soundName", opts, function(v)
				ns.Set("soundName", v)
				ns.PlaySound(v)
			end)
			a.toggle("soundOnSend")
			a.header("sec_alerts")
			a.toggle("chatNotice")
			if FlashClientIcon then
				a.toggle("flashTaskbar")
			end
		end,
	},
	{
		id = "whispers", icon = "nav_whispers",
		build = function(a)
			a.header("sec_incoming")
			a.toggle("hideFromChat")
			a.toggle("menuWhisper")
			a.toggle("autoOpenIncoming")
			a.toggle("autoOpenOutgoing")
			a.toggle("friendsToContacts")
			a.header("sec_special")
			a.toggle("showAutoReplies")
			a.toggle("showOfflineNotice")
		end,
	},
	{
		id = "channels", icon = "nav_channels",
		build = function(a)
			a.header("sec_channels")
			a.toggle("chanGroup")
			a.toggle("chanGuild")
			a.toggle("chanGlobal")
			a.toggle("guildOnlyOnline")
			a.note("note_channels")
		end,
	},
	{
		id = "behavior", icon = "nav_behavior",
		build = function(a)
			a.header("sec_window")
			hotkeyRow(a)
			a.toggle("escapeCloses")
			a.toggle("hideInCombat")
			a.toggle("dimWhenMoving")
			a.toggle("lockWindow")
			a.action("opt_resetWindow", "btn_reset", function()
				ns.Window.ResetPosition()
			end)
			a.header("sec_input")
			a.toggle("autoFocus")
			a.toggle("deselectOnSend")
		end,
	},
	{
		id = "filters", icon = "nav_filters",
		build = function(a)
			a.header("sec_rules")
			a.toggle("filterEnabled")
			a.text("filterWords")
			a.note("note_filters")
			a.stat("blockedCount")
			a.action("opt_resetBlocked", "btn_reset", function()
				ns.Set("blockedCount", 0)
				S.SyncPage()
			end)
		end,
	},
	{
		id = "archive", icon = "nav_archive",
		build = function(a)
			a.toggle("archiveEnabled")
			a.toggle("archiveGroupOnLeave")
			a.action("opt_archiveClear", "btn_delete", function()
				if ns.Archive.Count() == 0 then
					return
				end
				ns.Prompt.Show({
					text = L.arc_clear_confirm,
					onAccept = function()
						ns.Archive.Clear()
						S.Relayout()
					end,
				})
			end, "danger")
			a.custom(ns.ArchiveList(a.frame))
		end,
	},
	{
		id = "experimental", icon = "nav_experimental",
		build = function(a)
			a.header("sec_experimental")
			a.note("note_experimental")
			a.toggle("experimentalCopy")
			a.header("sec_comm")
			a.toggle("addonComm")
			a.toggle("sendTyping")
			a.toggle("sendRead")
			a.toggle("showReadMarks")
			a.toggle("showInviteLink")
		end,
	},
	{
		id = "icon", icon = "nav_icons",
		build = function(a)
			a.header("sec_look")
			a.toggle("showIcon")
			a.slider("iconScale", 0.6, 1.6, 0.1, pct, 1)
			a.toggle("showBadge")
			a.toggle("iconPulse")
			a.header("sec_position")
			a.toggle("lockIcon")
			a.action("opt_resetIcon", "btn_reset", function()
				ns.Icon.ResetPosition()
			end)
		end,
	},
}
S.pages = PAGES

---------------------------------------------------------------- view
local nav, navRows, pageHolder, scroll, child, titleFs, hintFs, versionFs
local current

local function layoutPage(page)
	if not page or not page.rows or not scroll then
		return
	end
	local width = math.max(200, scroll:GetWidth() - 4)
	local y = 4
	for _, row in ipairs(page.rows) do
		-- the last row may fill what is left of the page (the archive list scrolls inside it)
		local h = row:Layout(width, scroll:GetHeight() - y - 13)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", page.frame, "TOPLEFT", 0, -y)
		y = y + h
	end
	page.frame:SetSize(width, y + 4)
	child:SetHeight(y + 12)
	page.height = y
end

function S.Relayout()
	if current and PAGES[current] then
		layoutPage(PAGES[current])
	end
end

function S.SyncPage()
	local page = current and PAGES[current]
	if page and page.rows then
		for _, row in ipairs(page.rows) do
			if row.Sync then
				row:Sync()
			end
		end
	end
end

local function updateNav()
	local t = Theme.Get()
	for i, r in ipairs(navRows) do
		local active = PAGES[i].id == (current and PAGES[current].id)
		Theme.Fill(r.bg, t.c.navActive)
		Theme.Fill(r.bar, t.c.accent)
		r.hover:SetTexture(Theme.WHITE)
		Anim.SetHoverColor(r.hover, t.c.rowHover)
		if active then
			r.bg:Show()
			r.bar:Show()
		else
			r.bg:Hide()
			r.bar:Hide()
		end
		local tc = active and t.c.navTextActive or t.c.navText
		r.label:SetFont(t.font, 13, "")
		r.label:SetTextColor(tc[1], tc[2], tc[3])
		local ic = active and t.c.accent or t.c.icon
		r.icon:SetVertexColor(ic[1], ic[2], ic[3], 1)
	end
end

function S.Show(index)
	index = index or current or 1
	local page = PAGES[index]
	if not page then
		return
	end
	for i, p in ipairs(PAGES) do
		if p.frame then
			p.frame:Hide()
		end
	end
	if not page.frame then
		page.frame = CreateFrame("Frame", nil, child)
		page.frame:SetPoint("TOPLEFT", child, "TOPLEFT", 0, 0)
		page.rows = {}
		page.build(pageApi(page))
	end
	current = index
	page.frame:Show()
	titleFs:SetText(L["nav_" .. page.id])
	hintFs:SetText(L["hint_" .. page.id])
	updateNav()
	layoutPage(page)
	S.SyncPage()
	scroll:SetVerticalScroll(0)
	local a = Theme.Get().anim
	page.frame:SetAlpha(0)
	Anim.Fade(page.frame, 1, a.hover * 1.5)
end

local function makeNavRow(i, page)
	local r = CreateFrame("Button", nil, nav)
	r:SetHeight(28)
	r:SetPoint("TOPLEFT", nav, "TOPLEFT", 4, -(6 + (i - 1) * 30))
	r:SetPoint("TOPRIGHT", nav, "TOPRIGHT", -4, -(6 + (i - 1) * 30))
	r.bg = r:CreateTexture(nil, "BACKGROUND")
	r.bg:SetAllPoints(r)
	r.hover = r:CreateTexture(nil, "BORDER")
	r.hover:SetAllPoints(r)
	r.bar = r:CreateTexture(nil, "ARTWORK")
	r.bar:SetWidth(3)
	r.bar:SetPoint("TOPLEFT", r, "TOPLEFT", 0, -4)
	r.bar:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 4)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(18, 18)
	r.icon:SetPoint("LEFT", r, "LEFT", 12, 0)
	r.icon:SetTexture(Theme.MEDIA .. page.icon)
	r.label = ns.Theme.Text(r, "ARTWORK")
	r.label:SetPoint("LEFT", r.icon, "RIGHT", 10, 0)
	r.label:SetPoint("RIGHT", r, "RIGHT", -6, 0)
	r.label:SetJustifyH("LEFT")
	r.label:SetText(L["nav_" .. page.id])
	r:SetScript("OnEnter", function(self)
		Anim.Hover(self.hover, true, Theme.Get().anim.hover)
	end)
	r:SetScript("OnLeave", function(self)
		Anim.Hover(self.hover, false, Theme.Get().anim.hover)
	end)
	r:SetScript("OnClick", function()
		S.Show(i)
	end)
	return r
end

local function build()
	local host = ns.Window.settingsHost

	nav = ns.Window.MakePanel(host)
	nav:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
	nav:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 0)
	nav:SetWidth(NAV_W)
	navRows = {}
	for i, page in ipairs(PAGES) do
		navRows[i] = makeNavRow(i, page)
	end
	versionFs = ns.Theme.Text(nav, "ARTWORK")
	versionFs:SetPoint("BOTTOMLEFT", nav, "BOTTOMLEFT", 14, 10)
	versionFs:SetText(L.title .. "  " .. string.format(L.version, ns.version))

	pageHolder = ns.Window.MakePanel(host)
	pageHolder:SetPoint("TOPLEFT", nav, "TOPRIGHT", 6, 0)
	pageHolder:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)

	titleFs = ns.Theme.Text(pageHolder, "ARTWORK")
	titleFs:SetPoint("TOPLEFT", pageHolder, "TOPLEFT", 16, -12)
	hintFs = ns.Theme.Text(pageHolder, "ARTWORK")
	hintFs:SetPoint("TOPLEFT", titleFs, "BOTTOMLEFT", 0, -3)
	hintFs:SetPoint("RIGHT", pageHolder, "RIGHT", -16, 0)
	hintFs:SetJustifyH("LEFT")
	local sep = pageHolder:CreateTexture(nil, "ARTWORK")
	sep:SetHeight(1)
	sep:SetPoint("TOPLEFT", pageHolder, "TOPLEFT", 8, -58)
	sep:SetPoint("TOPRIGHT", pageHolder, "TOPRIGHT", -8, -58)

	local holder
	holder, scroll, child = Widgets.ScrollFrame(pageHolder, "WotlkMessengerSettingsScroll")
	holder:SetPoint("TOPLEFT", pageHolder, "TOPLEFT", 8, -64)
	holder:SetPoint("BOTTOMRIGHT", pageHolder, "BOTTOMRIGHT", -4, 6)
	child:SetSize(300, 10)
	scroll.onResize = function()
		layoutPage(PAGES[current])
	end

	Theme.Bind(function(t)
		titleFs:SetFont(t.font, 17, "")
		titleFs:SetTextColor(t.c.title[1], t.c.title[2], t.c.title[3])
		hintFs:SetFont(t.font, 12, "")
		hintFs:SetTextColor(t.c.muted[1], t.c.muted[2], t.c.muted[3])
		versionFs:SetFont(t.font, 10, "")
		versionFs:SetTextColor(t.c.muted[1], t.c.muted[2], t.c.muted[3])
		Theme.Fill(sep, t.c.separator)
		if navRows then
			updateNav()
		end
	end)
	current = 1
	updateNav()
end

ns.On("WINDOW_BUILT", build)
ns.On("VIEW_CHANGED", function(inSettings)
	if inSettings and nav then
		S.Show(current)
	end
end)
ns.On("THEME_CHANGED", function()
	if current and PAGES[current] and PAGES[current].rows then
		-- widgets re-skin themselves; only the row geometry may change
		layoutPage(PAGES[current])
		S.SyncPage()
	end
end)
