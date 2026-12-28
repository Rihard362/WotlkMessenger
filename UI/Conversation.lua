local ADDON, ns = ...

local Theme, Anim, Data, Util, L, Widgets = ns.Theme, ns.Anim, ns.Data, ns.Util, ns.L, ns.Widgets
local Conv = {}
ns.Conversation = Conv

local scroll, child, header, hint, holder, jump
local items, used = {}, 0
local S = {} -- layout state: y, lastDay, lastDir, lastT, width, who
local pendingBottom, relayoutAt = 0, nil
local following, programmatic = true, false

---------------------------------------------------------------- item pool
local function newItem()
	local it = CreateFrame("Frame", nil, child)
	it.box = CreateFrame("Frame", nil, it)
	it.text = ns.Theme.Text(it.box, "ARTWORK")
	it.box.text = it.text
	it.text:SetJustifyH("LEFT")
	it.text:SetJustifyV("TOP")
	it.time = ns.Theme.Text(it.box, "ARTWORK")
	it.time:SetJustifyH("RIGHT")
	it.label = ns.Theme.Text(it, "ARTWORK")
	it.label:SetJustifyH("CENTER")
	it.lineL = it:CreateTexture(nil, "ARTWORK")
	it.lineR = it:CreateTexture(nil, "ARTWORK")

	-- copy / reply buttons next to the bubble, shown while the mouse is over it
	it.actions = CreateFrame("Frame", nil, it)
	it.actions:SetHeight(22)
	it.actions:Hide()
	local function maybeHide()
		if not (MouseIsOver(scroll) and (MouseIsOver(it.box) or MouseIsOver(it.actions))) then
			it.actions:Hide()
		end
	end
	-- OnLeave is not always delivered (fast moves, gaps between the bubble and
	-- the buttons, scrolling under a still mouse), so poll while shown
	local acc = 0
	it.actions:SetScript("OnUpdate", function(_, dt)
		acc = acc + dt
		if acc >= 0.08 then
			acc = 0
			maybeHide()
		end
	end)
	it.actions:SetScript("OnShow", function() acc = 0 end)
	local function action(icon, tip, onClick)
		local b = CreateFrame("Button", nil, it.actions)
		b:SetSize(18, 18)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints(b)
		b.icon:SetTexture(Theme.MEDIA .. icon)
		b:SetScript("OnEnter", function(self)
			local c = Theme.Get().c.title
			self.icon:SetVertexColor(c[1], c[2], c[3])
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(tip(), 1, 1, 1)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function(self)
			local c = Theme.Get().c.muted
			self.icon:SetVertexColor(c[1], c[2], c[3])
			GameTooltip:Hide()
			maybeHide()
		end)
		b:SetScript("OnClick", function()
			if it.entry then
				onClick(it.entry)
			end
		end)
		return b
	end
	it.copyBtn = action("copy", function() return L.tip_copy end, function(e)
		ns.Prompt.ShowCopy(Util.PlainText(e.m or ""), L.msg_copy)
	end)
	it.copyBtn:SetPoint("LEFT", it.actions, "LEFT", 2, 0)
	it.replyBtn = action("reply", function() return L.tip_reply end, function(e)
		if e.s then
			ns.Composer.Reply(e.s)
		end
	end)
	it.replyBtn:SetPoint("LEFT", it.copyBtn, "RIGHT", 4, 0)
	it.box.onHover = function(_, on)
		if on then
			if it.hasActions then
				local c = Theme.Get().c.muted
				it.copyBtn.icon:SetVertexColor(c[1], c[2], c[3])
				it.replyBtn.icon:SetVertexColor(c[1], c[2], c[3])
				it.actions:Show()
			end
		else
			maybeHide()
		end
	end
	return it
end

local function acquire()
	used = used + 1
	local it = items[used]
	if not it then
		it = newItem()
		items[used] = it
	end
	Anim.Cancel(it.box, "in")
	Anim.Cancel(it, "fade")
	it:SetAlpha(1)
	if it.icon then it.icon:Hide() end
	it.hasActions, it.entry = false, nil
	it.actions:Hide()
	it:Show()
	return it
end

local function releaseAll()
	for i = 1, #items do
		items[i]:Hide()
		Anim.Cancel(items[i].box, "in")
	end
	used = 0
end

---------------------------------------------------------------- layout
local function contentWidth()
	return math.max(120, scroll:GetWidth())
end

local function placeItem(it, h)
	it:ClearAllPoints()
	it:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -S.y)
	it:SetSize(S.width, h)
	S.y = S.y + h
end

-- a separator line with a centred label: the day, or "New messages"
local function addLine(label, labelColor, lineColor)
	local th = Theme.Get()
	local it = acquire()
	it.box:Hide()
	it.label:Show()
	it.lineL:Show()
	it.lineR:Show()
	Theme.Font(it.label, "small")
	it.label:SetTextColor(labelColor[1], labelColor[2], labelColor[3])
	it.label:SetText(label)
	it.label:ClearAllPoints()
	it.label:SetPoint("CENTER", it, "CENTER", 0, 0)
	Theme.Fill(it.lineL, lineColor)
	Theme.Fill(it.lineR, lineColor)
	it.lineL:SetHeight(1)
	it.lineR:SetHeight(1)
	it.lineL:ClearAllPoints()
	it.lineR:ClearAllPoints()
	local half = it.label:GetStringWidth() / 2 + 10
	it.lineL:SetPoint("LEFT", it, "LEFT", 14, 0)
	it.lineL:SetPoint("RIGHT", it, "CENTER", -half, 0)
	it.lineR:SetPoint("LEFT", it, "CENTER", half, 0)
	it.lineR:SetPoint("RIGHT", it, "RIGHT", -14, 0)
	S.y = S.y + 6
	placeItem(it, 22)
	S.y = S.y + 2
	S.lastDir = nil
	return it
end

local function addDay(t)
	local th = Theme.Get()
	return addLine(Util.DayLabel(t, L), th.c.muted, th.c.separator)
end

local function addNewMarker()
	local th = Theme.Get()
	return addLine(L.new_messages, th.c.accent, th.c.accent)
end

local function addSystem(entry)
	local th = Theme.Get()
	local it = acquire()
	it.box:Hide()
	it.lineL:Hide()
	it.lineR:Hide()
	it.label:Show()
	Theme.Font(it.label, "small")
	it.label:SetTextColor(th.c.system[1], th.c.system[2], th.c.system[3])
	it.label:ClearAllPoints()
	it.label:SetPoint("TOP", it, "TOP", 0, 0)
	it.label:SetWidth(S.width - 40)
	it.label:SetText(entry.m)
	local h = it.label:GetStringHeight() + 8
	S.y = S.y + 4
	placeItem(it, h)
	S.lastDir = "sys"
	return it
end

local ICON, ICON_GAP = 28, 6

local function addMessage(entry, grouped, showIcon)
	local th = Theme.Get()
	local pad = th.bubble
	local c = th.c
	local out = entry.d == "out"
	local leftMode = ns.db.bubblesLeft == true
	local right = out and not leftMode -- the side of the bubble
	local withIcons = ns.db.messageIcons == true
	local indent = withIcons and (ICON + ICON_GAP) or 0
	local it = acquire()
	it.label:Hide()
	it.lineL:Hide()
	it.lineR:Hide()
	local box = it.box
	box:Show()
	Theme.Backdrop(box, th.bd.bubble, out and c.bubbleOut or c.bubbleIn, out and c.bubbleOutBorder or c.bubbleInBorder)

	Theme.Font(it.text, "text")
	Theme.Font(it.time, "small")
	it.text:SetTextColor(c.bubbleText[1], c.bubbleText[2], c.bubbleText[3])
	it.time:SetTextColor(c.timestamp[1], c.timestamp[2], c.timestamp[3])
	local showTime = ns.db.showTimestamps ~= false
	local clock = showTime and Util.Clock(entry.t) or ""
	if out and showTime and ns.db.showReadMarks ~= false and entry.t <= (S.peerRead or -1) then
		clock = clock .. " |TInterface\\Buttons\\UI-CheckBox-Check:12:12:0:-1|t"
	end
	it.time:SetText(clock)

	local frac = (ns.db.bubbleWidth or 74) / 100
	local maxTW = math.floor((S.width - indent) * frac) - pad.padX * 2
	it.text:SetWidth(0)
	it.text:SetHeight(0)
	local body = Util.Linkify(entry.m or "")
	if entry.s and not out then
		-- channel message: author on the first line, in class colour
		local r, g, b = Util.ClassColor(entry.cl)
		body = Util.Hex(r, g, b) .. entry.s .. "|r\n" .. body
	end
	it.text:SetText(body)
	local nat = it.text:GetStringWidth()
	local tw = math.min(nat + 2, maxTW)
	it.text:SetWidth(tw)
	local textH = it.text:GetStringHeight()
	do
		local _, fsz = it.text:GetFont()
		local _, nl = body:gsub("\n", "")
		local minH = (fsz or 12) * (nl + 1)
		if not textH or textH < minH then
			textH = minH
		end
	end
	local timeW = showTime and it.time:GetStringWidth() or 0
	local bw = math.max(tw, timeW) + pad.padX * 2
	local timeH = showTime and 12 or 0
	local bh = pad.padY + textH + (showTime and 2 or 0) + timeH + pad.padY

	it.text:ClearAllPoints()
	it.text:SetPoint("TOPLEFT", box, "TOPLEFT", pad.padX, -pad.padY)
	it.text:SetHeight(textH + 2)
	it.time:ClearAllPoints()
	it.time:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -pad.padX, pad.padY)
	it.time:SetWidth(math.max(timeW, 20))
	box:SetSize(bw, bh)
	box.side = right and "TOPRIGHT" or "TOPLEFT"
	box.baseX = (right and -8 or 8) + (right and -indent or indent)
	box:ClearAllPoints()
	box:SetPoint(box.side, it, box.side, box.baseX, 0)

	-- class icon next to the first message of a series
	if withIcons then
		if not it.icon then
			it.icon = it:CreateTexture(nil, "ARTWORK")
			it.icon:SetSize(ICON, ICON)
		end
		if showIcon then
			local cls
			if out then
				cls = S.myClass
			else
				cls = entry.s and entry.cl or S.class
			end
			ns.ContactList.SetAvatar(it.icon, cls)
			it.icon:ClearAllPoints()
			it.icon:SetPoint(box.side, it, box.side, right and -8 or 8, 0)
			it.icon:Show()
		else
			it.icon:Hide()
		end
	end

	S.y = S.y + (grouped and 3 or 7)
	placeItem(it, math.max(bh, (withIcons and showIcon) and ICON or 0))
	S.lastDir = entry.d
	ns.Links.Attach(box, (not out) and (entry.s or S.who) or nil)

	-- copy always; reply only to somebody else's message in a group / guild chat
	local canCopy = ns.FEATURE_COPY and true or false
	local canReply = ((not out) and entry.s and Data.IsChannel(ns.cdb.selected)) and true or false
	it.entry, it.hasActions = entry, (canCopy or canReply)
	if canCopy then
		it.copyBtn:Show()
	else
		it.copyBtn:Hide()
	end
	if canReply then
		it.replyBtn:ClearAllPoints()
		if canCopy then
			it.replyBtn:SetPoint("LEFT", it.copyBtn, "RIGHT", 4, 0)
		else
			it.replyBtn:SetPoint("LEFT", it.actions, "LEFT", 2, 0)
		end
		it.replyBtn:Show()
	else
		it.replyBtn:Hide()
	end
	it.actions:SetWidth(2 + (canCopy and 22 or 0) + (canReply and 22 or 0))
	it.actions:ClearAllPoints()
	if right then
		it.actions:SetPoint("TOPRIGHT", box, "TOPLEFT", 1, 0)
	else
		it.actions:SetPoint("TOPLEFT", box, "TOPRIGHT", -1, 0)
	end
	return it, box, right
end

local function animateIn(it, box, out)
	local th = Theme.Get().anim
	if not Anim.Enabled() then
		return
	end
	local side = box.side
	local base = box.baseX or (out and -8 or 8)
	local dx = out and th.slide or -th.slide
	it:SetAlpha(0)
	Anim.Run(box, "in", th.bubble, function(p)
		it:SetAlpha(p)
		box:ClearAllPoints()
		box:SetPoint(side, it, side, base + dx * (1 - p), 0)
	end, function()
		it:SetAlpha(1)
		box:ClearAllPoints()
		box:SetPoint(side, it, side, base, 0)
	end)
end

local function layoutEntry(entry, animate, idx)
	if idx then
		S.ys[idx] = S.y
	end
	if S.lastDay ~= Util.DayKey(entry.t) then
		S.lastDay = Util.DayKey(entry.t)
		addDay(entry.t)
	end
	if idx and idx == S.unreadFrom then
		S.divY = S.y
		addNewMarker()
	end
	if entry.d == "sys" then
		return addSystem(entry)
	end
	local grouped = S.lastDir == entry.d and S.lastT and (entry.t - S.lastT) < 120
	local showIcon = (not grouped) or entry.s ~= S.lastSender
	local it, box, out = addMessage(entry, grouped, showIcon)
	S.lastT = entry.t
	S.lastSender = entry.s
	if animate then
		animateIn(it, box, out)
	end
	return it
end

local function finishHeight()
	child:SetHeight(math.max(1, S.y + 10))
end

local function scrollToBottom()
	following = true
	pendingBottom = 3
end

---------------------------------------------------------------- last seen message, "jump to latest" button
-- index of the last message that is on screen (its top is above the bottom edge of the view)
local function bottomIdx()
	if not S.ys or not S.first then
		return nil
	end
	local yb = (scroll:GetVerticalScroll() or 0) + (scroll:GetHeight() or 0)
	for idx = S.last, S.first, -1 do
		local ey = S.ys[idx]
		if ey and ey < yb - 10 then
			return idx
		end
	end
	return S.first
end

-- remembers where the reader is, so the chat opens there next time (not for global channels)
local function trackSeen()
	local key = ns.cdb.selected
	local c = key and Data.Lookup(key)
	if not c or Data.IsGlobal(key) or not S.first then
		return
	end
	local n = #Data.GetHistory(key)
	local idx = bottomIdx()
	if not idx then
		return
	end
	local range = scroll:GetVerticalScrollRange() or 0
	if S.last >= n and (scroll:GetVerticalScroll() or 0) >= range - 6 then
		idx = n
	end
	c.seen = idx
end

function Conv.UpdateJump()
	if not jump then
		return
	end
	local key = ns.cdb.selected
	local n = key and #Data.GetHistory(key) or 0
	if not S.first or n == 0 or hint:IsShown() then
		jump:Hide()
		return
	end
	local range = scroll:GetVerticalScrollRange() or 0
	local off = scroll:GetVerticalScroll() or 0
	if S.last >= n and off >= range - 40 then
		jump:Hide()
		return
	end
	-- incoming messages below the visible part that are new in this visit
	local h = Data.GetHistory(key)
	local count = 0
	local from = math.max((bottomIdx() or 0) + 1, S.newStart or (n + 1))
	for idx = n, from, -1 do
		if h[idx].d == "in" then
			count = count + 1
		end
	end
	if count > 0 then
		jump.badge.text:SetText(count > 99 and "99+" or tostring(count))
		jump.badge:SetWidth(math.max(18, jump.badge.text:GetStringWidth() + 10))
		jump.badge:Show()
	else
		jump.badge:Hide()
	end
	jump:Show()
end

-- puts the view on the first unread message (divider) or on the message that was seen last
local function applyTarget()
	if not S.target or not S.ys then
		return
	end
	scroll:UpdateScrollChildRect()
	local range = scroll:GetVerticalScrollRange() or 0
	local viewH = scroll:GetHeight() or 300
	local y
	if S.target == "divider" and S.divY then
		y = S.divY - viewH * 0.2
	elseif S.target == "seen" and S.seenIdx then
		y = (S.ys[S.seenIdx + 1] or S.y) - viewH
	end
	if not y then
		return
	end
	y = math.max(0, math.min(y, range))
	programmatic = true
	scroll:SetVerticalScroll(y)
	programmatic = false
	local key = ns.cdb.selected
	following = S.last >= (key and #Data.GetHistory(key) or 0) and y >= range - 6
	trackSeen()
	Conv.UpdateJump()
end

-- the history of the open conversation was changed from outside (restored, moved): open it afresh
function Conv.Invalidate()
	S.fresh = true
end

function Conv.JumpToLatest()
	local key = ns.cdb.selected
	S.target = nil
	S.targetTicks = 0
	S.first, S.last = nil, nil
	S.newStart = (key and #Data.GetHistory(key) or 0) + 1
	following = true
	local c = key and Data.Lookup(key)
	if c and not Data.IsGlobal(key) then
		c.seen = #Data.GetHistory(key) -- the reader is at the end now
	end
	Conv.Render()
	trackSeen()
end

---------------------------------------------------------------- render
function Conv.UpdateHeader()
	local key = ns.cdb.selected
	local c = Data.Lookup(key)
	if header.badge then header.badge:Hide() end
	if not c then
		header:Hide()
		return
	end
	header:Show()
	if Data.IsArchive(key) then
		-- an archived chat (read only)
		if header.clear then header.clear:Hide() end
		if header.dot then header.dot:Hide(); header.dot.ring:Hide() end
		if c.kind == "d" then
			ns.ContactList.SetAvatar(header.avatar, c.class)
			local r, g, b = Util.ClassColor(c.class)
			header.name:SetTextColor(r, g, b)
		else
			header.avatar:SetTexture(c.kind == "g" and "Interface\\Icons\\INV_Shirt_GuildTabard_01" or "Interface\\Icons\\INV_Misc_GroupLooking")
			header.avatar:SetTexCoord(0.07, 0.93, 0.07, 0.93)
			local t = Theme.Get().c.title
			header.name:SetTextColor(t[1], t[2], t[3])
		end
		header.name:SetText(c.name)
		header.sub:SetText((c.sub and (c.sub .. "  |  ") or "") .. L.arc_view_ro)
		if ns.db.showAvatars ~= false then header.avatar:Show() else header.avatar:Hide() end
		return
	end
	if header.clear then
		header.clear.opts.tip = ns.Archive.Text("clear_history")
		if Data.IsChannel(key) then header.clear:Show() else header.clear:Hide() end
	end
	if Data.IsChannel(key) then
		if header.dot then header.dot:Hide(); header.dot.ring:Hide() end
		header.avatar:SetTexture(key == "@guild" and "Interface\\Icons\\INV_Shirt_GuildTabard_01"
			or (Data.IsGlobal(key) and "Interface\\Icons\\INV_Misc_Note_05" or "Interface\\Icons\\INV_Misc_GroupLooking"))
		header.avatar:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		local t = Theme.Get().c.title
		header.name:SetTextColor(t[1], t[2], t[3])
		header.name:SetText(Data.ChannelName(key))
		if Data.IsGlobal(key) then
			header.sub:SetText(L.chan_sub_global)
		elseif key == "@guild" then
			header.sub:SetText(L.chan_sub_guild)
		elseif GetNumRaidMembers and GetNumRaidMembers() > 0 then
			header.sub:SetText(L.chan_sub_raid)
		elseif GetNumPartyMembers and GetNumPartyMembers() > 0 then
			header.sub:SetText(L.chan_sub_party)
		else
			header.sub:SetText(L.chan_none)
		end
		if ns.db.showAvatars ~= false then header.avatar:Show() else header.avatar:Hide() end
		return
	end
	ns.ContactList.SetAvatar(header.avatar, c.class)
	if not header.dot then
		header.dot = ns.ContactList.MakeDot(header, 11)
	end
	local st = ns.ContactList.SetDot(header.dot, c.name, false)
	ns.ContactList.PlaceDot(header.dot, header.avatar, "CENTER", "BOTTOMRIGHT", -2, 2)
	if ns.db.showAvatars == false then header.dot:Hide(); header.dot.ring:Hide() end
	local r, g, b = Util.ClassColor(c.class)
	header.name:SetTextColor(r, g, b)
	header.name:SetText(c.name)
	if ns.db.showAvatars ~= false then
		header.avatar:Show()
	else
		header.avatar:Hide()
	end
	local cls = c.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c.class]
	local stText = st and L["st_" .. st]
	if ns.Comm and ns.db.addonComm ~= false and ns.Comm.IsTyping(c.name) then
		header.sub:SetText("|cff7fd1ff" .. L.typing .. "|r")
	elseif stText and cls then
		header.sub:SetText(cls .. "  |  " .. stText)
	else
		header.sub:SetText(stText or cls or "")
	end
	Conv.UpdateBadge(c)
end

-- "(Uses WM)" / "(Invite to WM)" / "(Invite sent)" next to the name
function Conv.UpdateBadge(c)
	local b = header and header.badge
	if not b then
		return
	end
	if not c or Data.IsChannel(ns.cdb.selected) or not ns.Comm or ns.db.addonComm == false then
		b:Hide()
		return
	end
	local mode
	if ns.Comm.HasAddon(c.name) then
		mode = "uses"
	elseif ns.db.showInviteLink ~= false and (c.inviteSent or (ns.Comm.NoAnswer(c.name) and not (ns.Presence and ns.Presence.Get(c.name) == "off"))) then
		mode = c.inviteSent and "sent" or "invite"
	end
	if not mode then
		b:Hide()
		return
	end
	local t = Theme.Get()
	local col = t.c.muted
	local text = L.wm_uses
	if mode == "invite" then
		col, text = t.c.accent, L.wm_invite
	elseif mode == "sent" then
		text = L.wm_invite_sent
	end
	b.mode = mode
	b.fs:SetFont(t.font, 11, "")
	b.fs:SetText("(" .. text .. ")")
	b.fs:SetTextColor(col[1], col[2], col[3])
	b:SetSize(math.max(20, b.fs:GetStringWidth() + 2), 14)
	b:ClearAllPoints()
	b:SetPoint("LEFT", header.name, "LEFT", (header.name:GetStringWidth() or 0) + 8, 0)
	b:EnableMouse(mode == "invite")
	b:Show()
end

-- Only a window of the history is drawn: the newest PAGE messages first, older/newer pages are
-- loaded while scrolling and the ones that are far away are dropped again (at most MAXW stay).
local PAGE, MAXW = 50, 150

-- which entry is at the top of the viewport and how far it is scrolled
local function captureAnchor()
	if not S.first or not S.ys then
		return nil
	end
	local y = scroll:GetVerticalScroll() or 0
	local best
	for idx = S.first, S.last do
		local ey = S.ys[idx]
		if ey and ey <= y then
			best = idx
		else
			break
		end
	end
	if best then
		return { idx = best, off = y - S.ys[best] }
	end
end

function Conv.Render(anchor)
	if not child then
		return
	end
	local key = ns.cdb.selected
	local c = Data.Lookup(key)
	local h = c and Data.GetHistory(key) or {}
	local n = #h
	if key ~= S.key or S.fresh then
		-- the conversation is opened: like in Telegram it opens on the first unread message (with a
		-- "New messages" line) or where the reader stopped last time; otherwise on the newest message
		S.key, S.fresh = key, false
		S.first, S.last, S.ys = nil, nil, nil
		S.unreadFrom, S.target, S.seenIdx, S.divY = nil, nil, nil, nil
		following = true
		anchor = nil
		local stash = key and Data.unreadFrom[key]
		if key then Data.unreadFrom[key] = nil end
		if c and n > 0 and not Data.IsGlobal(key) then
			local seen = c.seen and c.seen > 0 and c.seen < n and c.seen or nil
			if seen and (not stash or seen < stash - 1) then
				-- the reader left the chat scrolled up (above the unread ones): come back to that place;
				-- the button counter and the line still show what is new
				S.seenIdx, S.target = seen, "seen"
				if stash and stash <= n then S.unreadFrom = stash end
				S.first = math.max(1, seen - PAGE + 1)
				S.last = math.min(n, seen + PAGE)
				following = false
			elseif stash and stash <= n then
				S.unreadFrom, S.target = stash, "divider"
				S.first = math.max(1, stash - 20)
				S.last = math.min(n, S.first + PAGE + 19)
				following = false
			end
		end
		S.newStart = S.unreadFrom or (n + 1)
	end
	if not anchor and not following then
		anchor = captureAnchor()
	end
	-- the window of drawn messages
	if not S.first then
		S.last = n
		S.first = math.max(1, n - PAGE + 1)
	elseif following then
		S.last = n
		if n - S.first + 1 > MAXW + PAGE then
			S.first = math.max(1, n - PAGE * 2 + 1)
		end
		S.first = math.min(S.first, math.max(1, n))
	else
		S.last = math.min(S.last, n)
		S.first = math.min(S.first, math.max(1, S.last))
	end
	releaseAll()
	S.ys = {}
	S.divY = nil
	S.y, S.lastDay, S.lastDir, S.lastT, S.lastSender = 0, nil, nil, nil, nil
	S.width = contentWidth()
	child:SetWidth(S.width)
	local plain = c and not Data.IsChannel(key) and not Data.IsArchive(key)
	S.who = plain and c.name or nil
	S.class = (plain or (c and c.kind == "d")) and c.class or nil
	S.myClass = select(2, UnitClass("player"))
	S.peerRead = plain and c.peerRead or nil
	Conv.UpdateHeader()
	if not c then
		hint:SetText(L.select_hint)
		hint:Show()
		finishHeight()
		Conv.UpdateJump()
		return
	end
	if n == 0 then
		hint:SetText(Data.IsChannel(key) and L.chan_empty or L.empty_chat)
		hint:Show()
	else
		hint:Hide()
		for i = S.first, S.last do
			layoutEntry(h[i], false, i)
		end
	end
	finishHeight()
	if S.target then
		S.targetTicks = 3
		applyTarget()
	elseif following then
		scrollToBottom()
	else
		pendingBottom = 0
		scroll:UpdateScrollChildRect()
		local target
		if anchor and S.ys[anchor.idx] then
			target = S.ys[anchor.idx] + anchor.off
		else
			target = scroll:GetVerticalScroll() or 0
		end
		programmatic = true
		scroll:SetVerticalScroll(math.max(0, math.min(target, scroll:GetVerticalScrollRange() or 0)))
		programmatic = false
	end
	Conv.UpdateJump()
end

function Conv.Window()
	return S.first, S.last
end

local function loadOlder()
	local key = ns.cdb.selected
	if not S.first or S.first <= 1 then
		return
	end
	local anchor = captureAnchor()
	S.first = math.max(1, S.first - PAGE)
	if S.last - S.first + 1 > MAXW then
		S.last = S.first + MAXW - 1
	end
	Conv.Render(anchor)
end

local function loadNewer()
	local key = ns.cdb.selected
	local n = key and #Data.GetHistory(key) or 0
	if not S.last or S.last >= n then
		return
	end
	local anchor = captureAnchor()
	S.last = math.min(n, S.last + PAGE)
	if S.last - S.first + 1 > MAXW then
		S.first = S.last - MAXW + 1
	end
	Conv.Render(anchor)
end

local function onMessage(key, entry)
	if key ~= ns.cdb.selected or not ns.Window.frame:IsShown() then
		return
	end
	local n = #Data.GetHistory(key)
	-- the new message is drawn only when the end of the history is on screen; otherwise it is
	-- loaded when the user scrolls down to it
	if S.last and S.last >= n - 1 then
		hint:Hide()
		S.last = n
		layoutEntry(entry, true, n)
		finishHeight()
		if following or entry.d == "out" then
			following = true
			scrollToBottom()
			local cc = Data.Lookup(key)
			if cc and not Data.IsGlobal(key) then cc.seen = n end
		end
		if S.last - S.first + 1 > MAXW + PAGE and following then
			Conv.Render()
		end
	elseif entry.d == "out" then
		following = true
		Conv.Render()
	end
	if entry.d == "in" then
		Data.MarkRead(key)
		Data.unreadFrom[key] = nil -- it is on screen already
	end
	Conv.UpdateHeader()
	Conv.UpdateJump()
end

---------------------------------------------------------------- build
local function build()
	local right = ns.Window.right

	header = CreateFrame("Frame", nil, right)
	header:SetPoint("TOPLEFT", right, "TOPLEFT", 4, -4)
	header:SetPoint("TOPRIGHT", right, "TOPRIGHT", -4, -4)
	header:SetHeight(40)
	header.avatar = header:CreateTexture(nil, "ARTWORK")
	header.avatar:SetSize(30, 30)
	header.avatar:SetPoint("LEFT", header, "LEFT", 8, 0)
	header.name = ns.Theme.Text(header, "ARTWORK")
	header.name:SetPoint("TOPLEFT", header.avatar, "TOPRIGHT", 8, 1)
	header.name:SetJustifyH("LEFT")
	header.badge = CreateFrame("Button", nil, header)
	header.badge.fs = header.badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	header.badge.fs:SetPoint("LEFT", header.badge, "LEFT", 0, 0)
	header.badge:Hide()
	header.badge:SetScript("OnClick", function(self)
		local key = ns.cdb.selected
		local c = Data.Lookup(key)
		if self.mode == "invite" and c and not Data.IsChannel(key) then
			c.inviteSent = true
			ns.Send(c.name, L.wm_invite_text)
			Conv.UpdateBadge(c)
		end
	end)
	header.badge:SetScript("OnEnter", function(self)
		if self.mode == "invite" then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(L.wm_invite_tip, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	header.badge:SetScript("OnLeave", function() GameTooltip:Hide() end)
	header.sub = ns.Theme.Text(header, "ARTWORK")
	header.sub:SetPoint("BOTTOMLEFT", header.avatar, "BOTTOMRIGHT", 8, -1)
	local sep = right:CreateTexture(nil, "ARTWORK")
	sep:SetHeight(1)
	sep:SetPoint("TOPLEFT", right, "TOPLEFT", 8, -46)
	sep:SetPoint("TOPRIGHT", right, "TOPRIGHT", -8, -46)
	Theme.Bind(function(t)
		Theme.Fill(sep, t.c.separator)
		header.name:SetFont(t.font, 16, "")
		header.sub:SetFont(t.font, 11, "")
		header.sub:SetTextColor(t.c.muted[1], t.c.muted[2], t.c.muted[3])
	end)
	header.clear = Widgets.Button(header, {
		w = 26, h = 24, text = "x", icon = Theme.MEDIA .. "remove", kind = "ghost", tip = L.clear_history, tipAnchor = "ANCHOR_LEFT",
		onClick = function()
			local key = ns.cdb.selected
			if not key or not Data.IsChannel(key) then
				return
			end
			ns.Prompt.Show({
				text = string.format(ns.Archive.Text("clear_confirm"), Data.ChannelName(key)),
				onAccept = function()
					Data.ClearChannel(key)
				end,
			})
		end,
	})
	header.clear:SetPoint("RIGHT", header, "RIGHT", -8, 0)
	header.clear:Hide()
	header:Hide()

	holder, scroll, child = Widgets.ScrollFrame(right, "WotlkMessengerChatScroll")
	holder:SetPoint("TOPLEFT", right, "TOPLEFT", 4, -50)
	holder:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -3, 50)
	child:SetSize(300, 1)

	-- round-ish button at the bottom right: scrolls to the newest message, badge = new messages below
	jump = CreateFrame("Button", nil, right)
	jump:SetSize(32, 32)
	jump:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -18, 10)
	jump:SetFrameLevel(holder:GetFrameLevel() + 20)
	jump.icon = jump:CreateTexture(nil, "ARTWORK")
	jump.icon:SetSize(18, 18)
	jump.icon:SetPoint("CENTER", jump, "CENTER", 0, 0)
	jump.icon:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
	jump.badge = CreateFrame("Frame", nil, jump)
	jump.badge:SetHeight(18)
	jump.badge:SetPoint("BOTTOM", jump, "TOP", 0, 3)
	jump.badge.text = jump.badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	jump.badge.text:SetPoint("CENTER", jump.badge, "CENTER", 0, 0)
	Theme.Bind(function(t)
		Theme.Backdrop(jump, t.bd.bubble, t.c.bubbleIn, t.c.bubbleInBorder)
		local m = t.c.muted
		jump.icon:SetVertexColor(m[1], m[2], m[3])
		Theme.Backdrop(jump.badge, t.bd.badge, t.c.badge, t.c.badgeBorder)
		jump.badge.text:SetTextColor(t.c.badgeText[1], t.c.badgeText[2], t.c.badgeText[3])
	end)
	jump:SetScript("OnEnter", function(self)
		local c = Theme.Get().c.title
		self.icon:SetVertexColor(c[1], c[2], c[3])
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText(L.tip_jump, 1, 1, 1)
		GameTooltip:Show()
	end)
	jump:SetScript("OnLeave", function(self)
		local m = Theme.Get().c.muted
		self.icon:SetVertexColor(m[1], m[2], m[3])
		GameTooltip:Hide()
	end)
	jump:SetScript("OnClick", function() Conv.JumpToLatest() end)
	jump:Hide()

	hint = ns.Theme.Text(right, "ARTWORK")
	hint:SetPoint("CENTER", holder, "CENTER", 0, 0)
	hint:SetWidth(260)
	Theme.Bind(function(t)
		hint:SetFont(t.font, 13, "")
		hint:SetTextColor(t.c.muted[1], t.c.muted[2], t.c.muted[3])
	end)

	local driver = CreateFrame("Frame", nil, right)
	driver:SetScript("OnUpdate", function(_, elapsed)
		if relayoutAt then
			relayoutAt = relayoutAt - elapsed
			if relayoutAt <= 0 then
				relayoutAt = nil
				if ns.Window.frame:IsShown() then
					Conv.Render()
				end
			end
		end
		if S.targetTicks and S.targetTicks > 0 then
			S.targetTicks = S.targetTicks - 1
			applyTarget()
			Conv.UpdateJump()
			if S.targetTicks == 0 then
				S.target = nil
			end
		end
		if pendingBottom > 0 then
			pendingBottom = pendingBottom - 1
			if following then
				scroll:UpdateScrollChildRect()
				programmatic = true
				scroll:SetVerticalScroll(scroll:GetVerticalScrollRange() or 0)
				programmatic = false
				trackSeen()
				Conv.UpdateJump()
			end
		end
	end)
	-- smart autoscroll: user scrolling up pauses it, reaching the bottom resumes it
	scroll:HookScript("OnVerticalScroll", function(self, offset)
		if programmatic then
			return
		end
		offset = offset or self:GetVerticalScroll() or 0
		local range = self:GetVerticalScrollRange() or 0
		local key = ns.cdb.selected
		local atTail = not S.last or S.last >= (key and #Data.GetHistory(key) or 0)
		following = atTail and offset >= range - 6
		S.target, S.targetTicks = nil, 0 -- the reader took over
		trackSeen()
		Conv.UpdateJump()
		if offset < 100 then
			loadOlder()
		elseif offset > range - 100 and not atTail then
			loadNewer()
		end
	end)
	scroll.onResize = function(w)
		if w and S.width and math.abs(w - S.width) > 1 then
			relayoutAt = 0.08
		end
	end

	Conv.Render()
end

ns.On("WINDOW_BUILT", build)
ns.On("MESSAGE", onMessage)
ns.On("SELECTION_CHANGED", function()
	if child and ns.Window.frame:IsShown() then
		Conv.Render()
	end
end)
ns.On("WINDOW_SHOWN", function()
	Conv.Render()
end)
-- the next time the window opens the conversation is "opened" again (last seen / unread position)
ns.On("WINDOW_HIDDEN", function()
	S.fresh = true
end)
ns.On("SETTING_CHANGED", function(key)
	if key == "fontSize" or key == "bubbleWidth" or key == "showTimestamps" or key == "time24" or key == "showAvatars" or key == "experimentalCopy" or key == "bubblesLeft" or key == "messageIcons" then
		if child and ns.Window.frame:IsShown() then
			Conv.Render()
		end
	end
end)
ns.On("THEME_CHANGED", function()
	if child and ns.Window.frame:IsShown() then
		Conv.Render()
	end
end)
ns.On("CONTACT_REMOVED", function()
	if child and ns.Window.frame:IsShown() then
		Conv.Render()
	end
end)
ns.On("COMM_TYPING", function(key)
	if header and key == ns.cdb.selected then
		Conv.UpdateHeader()
	end
end)
ns.On("COMM_PEER", function(key)
	if header and key == ns.cdb.selected then
		Conv.UpdateHeader()
	end
end)
ns.On("MESSAGE_MERGED", function(key)
	if key == ns.cdb.selected and ns.Window.frame and ns.Window.frame:IsShown() then
		relayoutAt = 0.05
		if following then pendingBottom = 3 end
	end
end)
ns.On("COMM_READ", function(key)
	if key == ns.cdb.selected and ns.Window.frame and ns.Window.frame:IsShown() then
		relayoutAt = 0.1
	end
end)
ns.On("PRESENCE_CHANGED", function()
	if header and ns.cdb.selected then
		Conv.UpdateHeader()
	end
end)
