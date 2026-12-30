local ADDON, ns = ...

-- The content of the "Archive" settings page: three tabs (conversations, group chats, guild chats), each
-- record with "Restore" and "Delete" (only here things are deleted for good). A record opens on a click.
--
-- The list is virtual like the contact list: only the rows that are on screen exist (a small pool that is
-- reused while scrolling), the records are sorted once when the archive changes, and a row is filled only
-- when it gets another record.
local Theme, Widgets, L, Arc = ns.Theme, ns.Widgets, ns.L, ns.Archive

local ROW_H, TAB_H = 50, 26
local BTN_RESTORE_W, BTN_DELETE_W = 108, 76
local TABS = { "dialogs", "groups", "guilds" }
local TAB_LABEL = { dialogs = "arc_dialogs", groups = "arc_groups", guilds = "arc_guilds" }
local KIND = { dialogs = "d", groups = "p", guilds = "g" }
local ICON = {
	groups = "Interface\\Icons\\INV_Misc_GroupLooking",
	guilds = "Interface\\Icons\\INV_Shirt_GuildTabard_01",
}

function ns.ArchiveList(parent)
	local r = CreateFrame("Frame", nil, parent)
	r.view, r.dirty, r.stamp = nil, true, 1
	r.pool, r.poolSize = {}, 0
	r.listW, r.viewH = 400, 200

	r.empty = ns.Theme.Text(r, "ARTWORK")
	r.empty:SetText(L.arc_empty_tab)

	Theme.Bind(function(t)
		r.empty:SetFont(t.font, 12, "")
		r.empty:SetTextColor(t.c.muted[1], t.c.muted[2], t.c.muted[3])
	end)

	-- the tabs stay in place, only the list below them scrolls
	r.holder, r.scroll, r.listChild = Widgets.ScrollFrame(r, nil)
	r.holder:SetPoint("TOPLEFT", r, "TOPLEFT", 0, -(TAB_H + 4))
	r.holder:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 0)

	local function done()
		if ns.Settings and ns.Settings.Relayout then
			ns.Settings.Relayout()
		end
	end

	local function confirmDelete(title, doDelete)
		ns.Prompt.Show({
			text = string.format(L.arc_delete_confirm, title),
			onAccept = function()
				doDelete()
				done()
			end,
		})
	end

	---------------------------------------------------------------- the data of the open tab
	local function rebuild()
		local tab = ns.ArchiveTab
		if tab == "groups" then
			r.view = Arc.Groups()
		elseif tab == "guilds" then
			r.view = Arc.Guilds()
		else
			r.view = Arc.Dialogs()
		end
		r.viewTab = tab
		r.dirty = false
		r.stamp = r.stamp + 1
	end

	---------------------------------------------------------------- rows
	-- the handlers are shared: they read the record the row shows at the moment
	local function onOpen(it)
		if it.key ~= nil then
			ns.Window.OpenArchive(Arc.ViewKey(KIND[it.tab], it.key))
		end
	end

	local function onRestore(it)
		local tab, key = it.tab, it.key
		if tab == "dialogs" then Arc.RestoreDialog(key)
		elseif tab == "groups" then Arc.RestoreGroup(key)
		else Arc.RestoreGuild(key) end
		done()
	end

	local function onDelete(it)
		local tab, key = it.tab, it.key
		confirmDelete(it.title, function()
			if tab == "dialogs" then Arc.DeleteDialog(key)
			elseif tab == "groups" then Arc.DeleteGroup(key)
			else Arc.DeleteGuild(key) end
		end)
	end

	local function newRow()
		local it = CreateFrame("Button", nil, r.listChild)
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
		it.delete = Widgets.Button(it, { text = L.btn_delete, w = BTN_DELETE_W, h = 24, kind = "danger", onClick = function() onDelete(it) end })
		it.delete:SetPoint("RIGHT", it, "RIGHT", -8, 0)
		it.restore = Widgets.Button(it, { text = L.btn_restore, w = BTN_RESTORE_W, h = 24, onClick = function() onRestore(it) end })
		it.restore:SetPoint("RIGHT", it.delete, "LEFT", -6, 0)
		it:RegisterForClicks("LeftButtonUp")
		it:SetScript("OnEnter", function(self)
			ns.Anim.Hover(self.hover, true, Theme.Get().anim.hover)
		end)
		it:SetScript("OnLeave", function(self)
			ns.Anim.Hover(self.hover, false, Theme.Get().anim.hover)
		end)
		it:SetScript("OnClick", function(self)
			onOpen(self)
		end)
		Theme.Bind(function(t)
			it.hover:SetTexture(Theme.WHITE)
			ns.Anim.SetHoverColor(it.hover, t.c.rowHover)
			Theme.Fill(it.line, t.c.separator)
			it.label:SetFont(t.font, 13, "")
			it.sub:SetFont(t.font, 10, "")
			it.sub:SetTextColor(t.c.muted[1], t.c.muted[2], t.c.muted[3])
		end)
		return it
	end

	-- puts one record into a row
	local function fill(it, index, rec)
		local tab, e = ns.ArchiveTab, rec.e
		it.tab, it.key, it.idx, it.stamp = tab, rec.key, index, r.stamp
		it:ClearAllPoints()
		it:SetPoint("TOPLEFT", r.listChild, "TOPLEFT", 0, -(index - 1) * ROW_H)
		it:SetWidth(r.listW)
		local w = math.max(60, r.listW - 49 - BTN_RESTORE_W - BTN_DELETE_W - 28)
		it.label:SetWidth(w)
		it.sub:SetWidth(w)
		local label, sub
		if tab == "dialogs" then
			label = e.name or rec.key
			sub = string.format(L.arc_messages, e.count or (e.history and #e.history) or 0)
				.. " - " .. string.format(L.arc_since, date("%d.%m.%Y", e.archived or e.t or 0))
			it.title = label
			ns.ContactList.SetAvatar(it.avatar, e.class)
			local cr, cg, cb = ns.Util.ClassColor(e.class)
			it.label:SetTextColor(cr, cg, cb)
		else
			local count = string.format(L.arc_messages, e.count or (e.history and #e.history) or 0)
			local when = date("%d.%m.%Y %H:%M", e.t or 0)
			if tab == "groups" then
				label = string.format(L.arc_group_head, when)
				sub = string.format(L.arc_leader, e.leader or L.arc_unknown) .. " - " .. count
				it.title = Arc.GroupTitle(e)
			else
				label = string.format("%s (%s)", e.name or "?", when)
				sub = count
				it.title = label
			end
			it.avatar:SetTexture(ICON[tab])
			it.avatar:SetTexCoord(0.07, 0.93, 0.07, 0.93)
			local c = Theme.Get().c.title
			it.label:SetTextColor(c[1], c[2], c[3])
		end
		it.label:SetText(label)
		it.sub:SetText(sub)
		if ns.db.showAvatars == false then it.avatar:Hide() else it.avatar:Show() end
		it:Show()
	end

	-- fills just the rows that are visible
	local function refresh()
		local view = r.view
		if not view then
			return
		end
		local n = #view
		local need = math.ceil(r.viewH / ROW_H) + 2
		if need > r.poolSize then
			for i = r.poolSize + 1, need do
				r.pool[i] = newRow()
			end
			r.poolSize = need
			r.stamp = r.stamp + 1 -- the slot of every record changes with the pool size
		end
		local offset = r.scroll:GetVerticalScroll() or 0
		local first = math.max(1, math.floor(offset / ROW_H) + 1)
		local last = math.min(n, first + r.poolSize - 1)
		local used = {}
		for i = first, last do
			local it = r.pool[(i - 1) % r.poolSize + 1]
			used[it] = true
			if it.idx ~= i or it.stamp ~= r.stamp or it.tab ~= ns.ArchiveTab then
				fill(it, i, view[i])
			elseif not it:IsShown() then
				it:Show()
			end
		end
		for i = 1, r.poolSize do
			local it = r.pool[i]
			if not used[it] and it.idx then
				it:Hide()
				it.idx, it.key = nil, nil
			end
		end
	end
	r.refresh = refresh

	r.scroll:HookScript("OnVerticalScroll", refresh)
	-- a theme change repaints the colours that are set while filling
	Theme.Bind(function()
		r.stamp = r.stamp + 1
		refresh()
	end)
	ns.On("ARCHIVE_CHANGED", function()
		r.dirty = true
	end)

	---------------------------------------------------------------- tabs (the same look as the contact list tabs)
	r.tabs = {}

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
		b.text:SetText(L[TAB_LABEL[name]])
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
				done()
			end
		end)
		r.tabs[name] = b
	end
	r.tabLine = r:CreateTexture(nil, "ARTWORK")
	r.tabLine:SetHeight(1)
	Theme.Bind(function(t)
		Theme.Fill(r.tabLine, t.c.separator)
	end)

	---------------------------------------------------------------- layout
	-- "avail" is the height that is left on the page below the rows above: the list fills it
	function r:Layout(width, avail)
		local h = math.max(160, avail or 300)
		self:SetWidth(width)
		self:SetHeight(h)
		if not ns.ArchiveTab then ns.ArchiveTab = "dialogs" end

		local tw = width / #TABS
		for i, name in ipairs(TABS) do
			local b = self.tabs[name]
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", self, "TOPLEFT", (i - 1) * tw, 0)
			b:SetWidth(tw)
			b:Show()
		end
		self.tabLine:ClearAllPoints()
		self.tabLine:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -(TAB_H + 1))
		self.tabLine:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, -(TAB_H + 1))
		self.tabLine:Show()
		paintTabs()

		-- the records are sorted again only when the archive or the tab changed
		local tab = ns.ArchiveTab
		if self.dirty or self.viewTab ~= tab or not self.view then
			rebuild()
			if self.shownTab ~= tab then
				self.shownTab = tab
				self.scroll:SetVerticalScroll(0)
			end
		end
		local newW, newH = width - 10, h - TAB_H - 4 -- the scroll bar takes 10
		if newW ~= self.listW then
			self.listW = newW
			self.stamp = self.stamp + 1
		end
		self.viewH = newH
		local n = #self.view
		self.empty:ClearAllPoints()
		self.empty:SetPoint("TOPLEFT", self, "TOPLEFT", 8, -(TAB_H + 14))
		if n == 0 then
			self.empty:Show()
		else
			self.empty:Hide()
		end
		self.listChild:SetWidth(newW)
		self.listChild:SetHeight(math.max(1, n * ROW_H))
		-- after a deletion the list may be shorter than the position it was scrolled to
		local range = math.max(0, n * ROW_H - newH)
		if (self.scroll:GetVerticalScroll() or 0) > range then
			self.scroll:SetVerticalScroll(range)
		end
		refresh()
		return h
	end

	return r
end
