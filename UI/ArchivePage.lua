local ADDON, ns = ...

-- The content of the "Archive" settings page: sections of archived dialogs, group chats and guild chats,
-- each record with "Restore" and "Delete" (only here things are deleted for good).
local Theme, Widgets, L, Arc = ns.Theme, ns.Widgets, ns.L, ns.Archive

local ROW_H, HEAD_H = 50, 30
local BTN_RESTORE_W, BTN_DELETE_W = 108, 76

function ns.ArchiveList(parent)
	local r = CreateFrame("Frame", nil, parent)
	r.heads, r.items = {}, {}
	r.headsUsed, r.itemsUsed = 0, 0

	r.empty = ns.Theme.Text(r, "ARTWORK")
	r.empty:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -10)
	r.empty:SetText(L.arc_empty)

	Theme.Bind(function(t)
		r.empty:SetFont(t.font, 12, "")
		r.empty:SetTextColor(t.c.muted[1], t.c.muted[2], t.c.muted[3])
	end)

	local function head(text)
		r.headsUsed = r.headsUsed + 1
		local h = r.heads[r.headsUsed]
		if not h then
			h = Widgets.Header(r, "")
			r.heads[r.headsUsed] = h
		end
		h.text:SetText(text)
		h:Show()
		return h
	end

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

	-- builds the rows for the current archive and returns their total height
	function r:Layout(width)
		self:SetWidth(width)
		self.itemW = width
		self.headsUsed, self.itemsUsed = 0, 0
		for _, h in ipairs(self.heads) do h:Hide() end
		for _, it in ipairs(self.items) do it:Hide() end
		local y = 0
		local function place(frame, h)
			frame:ClearAllPoints()
			frame:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -y)
			frame:SetWidth(width)
			y = y + h
		end
		local dialogs, groups, guilds = Arc.Dialogs(), Arc.Groups(), Arc.Guilds()
		if #dialogs + #groups + #guilds == 0 then
			self.empty:Show()
			self:SetHeight(40)
			return 40
		end
		self.empty:Hide()
		if #dialogs > 0 then
			place(head(string.format("%s (%d)", L.arc_dialogs, #dialogs)), HEAD_H)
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
		end
		if #groups > 0 then
			place(head(string.format("%s (%d)", L.arc_groups, #groups)), HEAD_H)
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
		end
		if #guilds > 0 then
			place(head(string.format("%s (%d)", L.arc_guilds, #guilds)), HEAD_H)
			for _, g in ipairs(guilds) do
				local key = g.key
				place(item({ icon = "Interface\\Icons\\INV_Shirt_GuildTabard_01" }, g.e.name or key, info(g.e), function()
					ns.Window.OpenArchive(Arc.ViewKey("g", key))
				end, function()
					Arc.RestoreGuild(key)
					done()
				end, function()
					confirmDelete(g.e.name or key, function() Arc.DeleteGuild(key) end)
				end), ROW_H)
			end
		end
		self:SetHeight(y)
		return y
	end

	return r
end
