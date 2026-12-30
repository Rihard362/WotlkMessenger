local ADDON, ns = ...

-- The content of the "Archive" settings page: sections of archived dialogs, group chats and guild chats,
-- each record with "Restore" and "Delete" (only here things are deleted for good).
local Theme, Widgets, L, Arc = ns.Theme, ns.Widgets, ns.L, ns.Archive

local ROW_H, HEAD_H = 50, 30
local BTN_RESTORE_W, BTN_DELETE_W = 108, 76

function ns.ArchiveList(parent)
	local r = CreateFrame("Frame", nil, parent)
	r.items = {}
	r.itemsUsed = 0

	r.empty = ns.Theme.Text(r, "ARTWORK")
	r.empty:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -10)
	r.empty:SetText(L.arc_empty_tab)

	Theme.Bind(function(t)
		r.empty:SetFont(t.font, 12, "")
		r.empty:SetTextColor(t.c.muted[1], t.c.muted[2], t.c.muted[3])
	end)

	-- a row in the style of the contact list: avatar, name, preview line, hover, separator
	local function item(av, label, sub, onOpen, onRestore, onDelete)
		r.itemsUsed = r.itemsUsed + 1
		local it = r.items[r.itemsUsed]
		if not it then
			it = CreateFrame("Button", nil, r)
			it:SetHeight(ROW_H)
			it.hover = it:CreateTexture(nil, "BORDER")
			it.hover:SetAllPoints(it)
			it.line = it:CreateTexture(nil, "BORDER")
			it.line:SetHeight(1)
			it.line:SetPoint("BOTTOMLEFT", it, "BOTTOMLEFT", 8, 0)
			it.line:SetPoint("BOTTOMRIGHT", it, "BOTTOMRIGHT", -8, 0)
			it.avatar = it:CreateTexture(nil, "ARTWORK")
			it.avatar:SetSize(32, 32)
			it.avatar:SetPoint("LEFT", it, "LEFT", 9, 0)
			it.label = ns.Theme.Text(it, "ARTWORK")
			it.label:SetPoint("TOPLEFT", it, "TOPLEFT", 49, -9)
			it.label:SetJustifyH("LEFT")
			it.label:SetHeight(14)
			it.sub = ns.Theme.Text(it, "ARTWORK")
			it.sub:SetPoint("BOTTOMLEFT", it, "BOTTOMLEFT", 49, 9)
			it.sub:SetJustifyH("LEFT")
			it.sub:SetHeight(12)
			it.delete = Widgets.Button(it, { text = L.btn_delete, w = BTN_DELETE_W, h = 24, kind = "danger" })
			it.delete:SetPoint("RIGHT", it, "RIGHT", -8, 0)
			it.restore = Widgets.Button(it, { text = L.btn_restore, w = BTN_RESTORE_W, h = 24 })
			it.restore:SetPoint("RIGHT", it.delete, "LEFT", -6, 0)
			it:RegisterForClicks("LeftButtonUp")
			it:SetScript("OnEnter", function(self)
				ns.Anim.Hover(self.hover, true, Theme.Get().anim.hover)
			end)
			it:SetScript("OnLeave", function(self)
				ns.Anim.Hover(self.hover, false, Theme.Get().anim.hover)
			end)
			it:SetScript("OnClick", function(self)
				if self.onOpen then
					self.onOpen()
				end
			end)
			Theme.Bind(function(t)
				it.hover:SetTexture(Theme.WHITE)
				ns.Anim.SetHoverColor(it.hover, t.c.rowHover)
				Theme.Fill(it.line, t.c.separator)
				it.label:SetFont(t.font, 13, "")
				it.sub:SetFont(t.font, 10, "")
				it.sub:SetTextColor(t.c.muted[1], t.c.muted[2], t.c.muted[3])
				it.styled = true
			end)
			r.items[r.itemsUsed] = it
		end
		local w = math.max(60, (r.itemW or 400) - 49 - BTN_RESTORE_W - BTN_DELETE_W - 28)
		it.label:SetWidth(w)
		it.sub:SetWidth(w)
		it.label:SetText(label)
		it.sub:SetText(sub)
		if av.class ~= nil or av.dialog then
			ns.ContactList.SetAvatar(it.avatar, av.class)
			local cr, cg, cb = ns.Util.ClassColor(av.class)
			it.label:SetTextColor(cr, cg, cb)
		else
			it.avatar:SetTexture(av.icon)
			it.avatar:SetTexCoord(0.07, 0.93, 0.07, 0.93)
			local c = Theme.Get().c.title
			it.label:SetTextColor(c[1], c[2], c[3])
		end
		if ns.db.showAvatars == false then it.avatar:Hide() else it.avatar:Show() end
		it.onOpen = onOpen
		it.restore.opts.onClick = onRestore
		it.delete.opts.onClick = onDelete
		it:Show()
		return it
	end

	local function confirmDelete(title, doDelete)
		ns.Prompt.Show({
			text = string.format(L.arc_delete_confirm, title),
			onAccept = function()
				doDelete()
				if ns.Settings and ns.Settings.Relayout then
					ns.Settings.Relayout()
				end
			end,
		})
	end

	local function done()
		if ns.Settings and ns.Settings.Relayout then
			ns.Settings.Relayout()
		end
	end

	local function info(e)
		return string.format(L.arc_messages, e.count or (e.history and #e.history) or 0)
			.. " - " .. string.format(L.arc_since, date("%d.%m.%Y", e.archived or e.t or 0))
	end

	-- tabs: conversations / group chats / guild chats (the same look as the tabs of the contact list)
	local TAB_H = 26
	local TABS = { "dialogs", "groups", "guilds" }
	local TAB_LABEL = { dialogs = "arc_dialogs", groups = "arc_groups", guilds = "arc_guilds" }
	r.tabs = {}
	r.counts = { dialogs = 0, groups = 0, guilds = 0 }

	local function paintTabs()
		local t = Theme.Get()
		for _, name in ipairs(TABS) do
			local b = r.tabs[name]
			if b and b.line then -- the theme callback also runs while the tabs are still being created
				local active = (ns.ArchiveTab or "dialogs") == name
				b.active = active
				local c = active and t.c.title or t.c.muted
				b.text:SetTextColor(c[1], c[2], c[3])
				if active then
					Theme.Fill(b.line, t.c.accent)
					b.line:Show()
				else
					b.line:Hide()
				end
			end
		end
	end

	for _, name in ipairs(TABS) do
		local b = CreateFrame("Button", nil, r)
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
			ns.Anim.SetHoverColor(b.hover, t.c.rowHover)
			paintTabs()
		end)
		b:SetScript("OnEnter", function(self)
			ns.Anim.Hover(self.hover, true, Theme.Get().anim.hover)
			if not self.active then
				local c = Theme.Get().c.text
				self.text:SetTextColor(c[1], c[2], c[3])
			end
		end)
		b:SetScript("OnLeave", function(self)
			ns.Anim.Hover(self.hover, false, Theme.Get().anim.hover)
			if not self.active then
				local c = Theme.Get().c.muted
				self.text:SetTextColor(c[1], c[2], c[3])
			end
		end)
		b:SetScript("OnClick", function()
			if ns.ArchiveTab ~= name then
				ns.ArchiveTab = name
				if ns.Settings and ns.Settings.Relayout then
					ns.Settings.Relayout()
				end
			end
		end)
		r.tabs[name] = b
	end
	r.tabLine = r:CreateTexture(nil, "ARTWORK")
	r.tabLine:SetHeight(1)
	Theme.Bind(function(t)
		Theme.Fill(r.tabLine, t.c.separator)
	end)

	-- builds the rows of the open tab and returns their total height
	function r:Layout(width)
		self:SetWidth(width)
		self.itemW = width
		self.itemsUsed = 0
		for _, it in ipairs(self.items) do it:Hide() end
		if not ns.ArchiveTab then ns.ArchiveTab = "dialogs" end
		local dialogs, groups, guilds = Arc.Dialogs(), Arc.Groups(), Arc.Guilds()
		self.counts.dialogs, self.counts.groups, self.counts.guilds = #dialogs, #groups, #guilds
		-- tab bar
		local tw = width / #TABS
		for i, name in ipairs(TABS) do
			local b = self.tabs[name]
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", self, "TOPLEFT", (i - 1) * tw, 0)
			b:SetWidth(tw)
			b.text:SetText(L[TAB_LABEL[name]])
			b:Show()
		end
		self.tabLine:ClearAllPoints()
		self.tabLine:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -(TAB_H + 1))
		self.tabLine:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, -(TAB_H + 1))
		self.tabLine:Show()
		paintTabs()

		local y = TAB_H + 4
		local function place(frame, h)
			frame:ClearAllPoints()
			frame:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -y)
			frame:SetWidth(width)
			y = y + h
		end
		local tab = ns.ArchiveTab
		if self.counts[tab] == 0 then
			self.empty:ClearAllPoints()
			self.empty:SetPoint("TOPLEFT", self, "TOPLEFT", 8, -(y + 10))
			self.empty:Show()
			y = y + 40
			self:SetHeight(y)
			return y
		end
		self.empty:Hide()
		if tab == "dialogs" then
			for _, d in ipairs(dialogs) do
				local key = d.key
				place(item({ dialog = true, class = d.e.class }, d.e.name or key, info(d.e), function()
					ns.Window.OpenArchive(Arc.ViewKey("d", key))
				end, function()
					Arc.RestoreDialog(key)
					done()
				end, function()
					confirmDelete(d.e.name or key, function() Arc.DeleteDialog(key) end)
				end), ROW_H)
			end
		elseif tab == "groups" then
			for _, g in ipairs(groups) do
				local id, title = g.key, Arc.GroupTitle(g.e)
				place(item({ icon = "Interface\\Icons\\INV_Misc_GroupLooking" }, string.format(L.arc_group_head, date("%d.%m.%Y %H:%M", g.e.t or 0)),
					string.format(L.arc_leader, g.e.leader or L.arc_unknown) .. " - " .. string.format(L.arc_messages, g.e.count or #g.e.history), function()
					ns.Window.OpenArchive(Arc.ViewKey("p", id))
				end, function()
					Arc.RestoreGroup(id)
					done()
				end, function()
					confirmDelete(title, function() Arc.DeleteGroup(id) end)
				end), ROW_H)
			end
		else
			for _, g in ipairs(guilds) do
				local key = g.key
				local title = string.format("%s (%s)", g.e.name or "?", date("%d.%m.%Y %H:%M", g.e.t or 0))
				place(item({ icon = "Interface\\Icons\\INV_Shirt_GuildTabard_01" }, title, string.format(L.arc_messages, g.e.count or #g.e.history), function()
					ns.Window.OpenArchive(Arc.ViewKey("g", key))
				end, function()
					Arc.RestoreGuild(key)
					done()
				end, function()
					confirmDelete(title, function() Arc.DeleteGuild(key) end)
				end), ROW_H)
			end
		end
		self:SetHeight(y)
		return y
	end

	return r
end
