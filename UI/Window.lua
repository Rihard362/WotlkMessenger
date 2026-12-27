local ADDON, ns = ...

local Theme, Anim, Data, L, Widgets = ns.Theme, ns.Anim, ns.Data, ns.L, ns.Widgets
local W = {}
ns.Window = W

local LEFT_W = 270
local MIN_W, MIN_H, MAX_W, MAX_H = 680, 420, 1100, 800

---------------------------------------------------------------- position
local function savePosition(f)
	local p, _, rp, x, y = f:GetPoint(1)
	ns.db.window.point = { p = p, rp = rp, x = x, y = y }
end

local function applyPosition(f)
	f:ClearAllPoints()
	local pos = ns.db.window.point
	if pos and pos.p then
		f:SetPoint(pos.p, UIParent, pos.rp or pos.p, pos.x or 0, pos.y or 0)
	else
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
	end
end

function W.ResetPosition()
	ns.db.window.point = nil
	if W.frame then
		applyPosition(W.frame)
	end
end

function W.BaseAlpha()
	return ns.db.windowAlpha or 1
end

-- Esc goes through UISpecialFrames, which hides every listed frame that is shown. A hidden-by-Esc
-- proxy frame lets the first press close the open dialog and the next one close the window.
local escProxy
local function setEscape(on)
	local name = "WotlkMessengerEscape"
	for i = #UISpecialFrames, 1, -1 do
		if UISpecialFrames[i] == name or UISpecialFrames[i] == "WotlkMessengerWindow" then
			table.remove(UISpecialFrames, i)
		end
	end
	if not escProxy then
		escProxy = CreateFrame("Frame", name, UIParent)
		escProxy:SetSize(1, 1)
		escProxy:Hide()
		escProxy:SetScript("OnHide", function(self)
			if W.frame and W.frame:IsShown() then
				if ns.cdb.selected and not W.inSettings then
					if Data.IsArchive(ns.cdb.selected) then
						W.CloseArchive(true) -- back to the archive list
					else
						ns.cdb.lastContact = nil -- closed on purpose: not restored
						W.Select(nil)
					end
					self:Show() -- one press closed the dialog only; the window stays
				else
					W.frame:Hide()
				end
			end
		end)
	end
	if on then
		tinsert(UISpecialFrames, name)
		if W.frame and W.frame:IsShown() then escProxy:Show() end
	else
		escProxy:Hide()
	end
end

function W.SyncEscape()
	if escProxy and W.frame and W.frame:IsShown() and ns.db.escapeCloses ~= false then
		escProxy:Show()
	end
end

function W.MakePanel(parent)
	local p = CreateFrame("Frame", nil, parent)
	Theme.Bind(function(t)
		Theme.Backdrop(p, t.bd.panel, t.c.panelBg, t.c.panelBorder)
	end)
	return p
end

---------------------------------------------------------------- chrome (title bar, buttons) per theme style
function W.ApplySkin(ch)
	Theme.ApplySkin(W.frame, ch, 1)
end

local function applyChrome(t)
	local f = W.frame
	if not f then
		return
	end
	local flat = t.style == "flat"
	local lay = t.layout

	local ch = t.chrome
	if ch then
		f:SetBackdrop(nil)
	else
		Theme.Backdrop(f, t.bd.window, t.c.windowBg, t.c.windowBorder)
	end
	W.ApplySkin(ch)

	-- content area
	W.content:ClearAllPoints()
	W.content:SetPoint("TOPLEFT", f, "TOPLEFT", lay.padX, -lay.top)
	W.content:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -lay.padX, lay.bottom)

	if ch then
		W.plate:Hide()
		W.barLine:Hide()
		W.barIcon:Hide()
		W.title:ClearAllPoints()
		W.title:SetPoint("TOP", f, "TOP", 0, ch.titleY)
		W.title:SetFont(t.font, 13, "")
		W.title:SetTextColor(t.c.title[1], t.c.title[2], t.c.title[3])
		local sz = ch.btnSize
		W.close:SetSize(sz, sz)
		W.close:ClearAllPoints()
		W.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", ch.closeX, ch.closeY)
		W.gear:SetSize(sz, sz)
		W.gear:ClearAllPoints()
		W.gear:SetPoint("RIGHT", W.close, "LEFT", -2, 0)
		W.back:SetSize(sz, sz)
		W.back:ClearAllPoints()
		W.back:SetPoint("TOPLEFT", f, "TOPLEFT", ch.backX, ch.closeY)
	elseif flat then
		W.plate:Hide()
		W.barLine:Show()
		W.barIcon:Show()
		Theme.Fill(W.barLine, t.c.separator)
		W.title:ClearAllPoints()
		W.title:SetPoint("LEFT", W.barIcon, "RIGHT", 8, 0)
		W.title:SetFont(t.font, 14, "")
		W.title:SetTextColor(t.c.title[1], t.c.title[2], t.c.title[3])
		W.close:SetSize(24, 24)
		W.close:ClearAllPoints()
		W.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -5)
		W.gear:SetSize(24, 24)
		W.gear:ClearAllPoints()
		W.gear:SetPoint("RIGHT", W.close, "LEFT", -4, 0)
		W.back:SetSize(24, 24)
		W.back:ClearAllPoints()
		W.back:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -5)
	else
		W.plate:Show()
		W.barLine:Hide()
		W.barIcon:Hide()
		W.title:ClearAllPoints()
		W.title:SetPoint("TOP", W.plate, "TOP", 0, -14)
		W.title:SetFont(t.font, 14, "")
		W.title:SetTextColor(1, 0.82, 0)
		W.close:SetSize(32, 32)
		W.close:ClearAllPoints()
		W.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -5, -5)
		W.gear:SetSize(24, 24)
		W.gear:ClearAllPoints()
		W.gear:SetPoint("RIGHT", W.close, "LEFT", -2, 0)
		W.back:SetSize(24, 24)
		W.back:ClearAllPoints()
		W.back:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -12)
	end
	W.close:Refresh()
	W.gear:Refresh()
	W.back:Refresh()
	W.UpdateView()
end

---------------------------------------------------------------- views (messenger / settings)
function W.UpdateView()
	if not W.frame then
		return
	end
	local flat = Theme.Get().style == "flat"
	local inSettings = W.inSettings
	if inSettings then
		W.left:Hide()
		W.right:Hide()
		W.settingsHost:Show()
		W.title:SetText(L.settings)
		W.back:Show()
		W.gear:Hide()
		W.barIcon:Hide()
		if flat then
			W.title:ClearAllPoints()
			W.title:SetPoint("LEFT", W.back, "RIGHT", 8, 0)
		end
	else
		W.left:Show()
		W.right:Show()
		W.settingsHost:Hide()
		W.title:SetText(L.title)
		W.back:Hide()
		W.gear:Show()
		if flat then
			W.barIcon:Show()
			W.title:ClearAllPoints()
			W.title:SetPoint("LEFT", W.barIcon, "RIGHT", 8, 0)
		end
	end
end

function W.ShowSettings(on)
	W.inSettings = on and true or false
	W.UpdateView()
	ns.Fire("VIEW_CHANGED", W.inSettings)
end

---------------------------------------------------------------- build
local function build()
	local db = ns.db
	local f = CreateFrame("Frame", "WotlkMessengerWindow", UIParent)
	W.frame = f
	f:SetSize(db.window.w or 700, db.window.h or 470)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetMovable(true)
	f:SetResizable(true)
	f:SetMinResize(MIN_W, MIN_H)
	f:SetMaxResize(MAX_W, MAX_H)
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:SetScale(db.scale or 1)
	applyPosition(f)
	f:Hide()
	setEscape(db.escapeCloses ~= false)

	-- chrome pieces
	W.plate = f:CreateTexture(nil, "ARTWORK")
	W.plate:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
	W.plate:SetSize(300, 64)
	W.plate:SetPoint("TOP", f, "TOP", 0, 12)
	W.barIcon = f:CreateTexture(nil, "ARTWORK")
	W.barIcon:SetTexture(Theme.MEDIA .. "icon")
	W.barIcon:SetSize(22, 22)
	W.barIcon:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -6)
	W.barLine = f:CreateTexture(nil, "ARTWORK")
	W.barLine:SetHeight(1)
	W.barLine:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -34)
	W.barLine:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -34)
	W.title = ns.Theme.Text(f, "OVERLAY")
	W.title:SetText(L.title)

	W.content = CreateFrame("Frame", nil, f)

	W.close = Widgets.Button(f, {
		kind = "ghost", icon = Theme.MEDIA .. "close",
		iconBlizz = "Interface\\Buttons\\UI-Panel-MinimizeButton-Up", iconBlizzDown = "Interface\\Buttons\\UI-Panel-MinimizeButton-Down",
		tip = L.close, tipAnchor = "ANCHOR_BOTTOM",
		onClick = function()
			f:Hide()
		end,
	})
	W.gear = Widgets.Button(f, {
		kind = "ghost", icon = Theme.MEDIA .. "settings",
		iconBlizz = "Interface\\Icons\\INV_Misc_Gear_01", iconBlizzDown = "Interface\\Icons\\INV_Misc_Gear_01", iconBlizzCoords = { 0.08, 0.92, 0.08, 0.92 },
		tip = L.settings, tipAnchor = "ANCHOR_BOTTOM",
		onClick = function()
			W.ShowSettings(true)
		end,
	})
	W.back = Widgets.Button(f, {
		kind = "ghost", icon = Theme.MEDIA .. "back",
		iconBlizz = "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up", iconBlizzDown = "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Down",
		tip = L.back, tipAnchor = "ANCHOR_BOTTOM",
		onClick = function()
			W.ShowSettings(false)
		end,
	})
	W.back:Hide()

	-- panels
	W.left = W.MakePanel(W.content)
	W.left:SetPoint("TOPLEFT", W.content, "TOPLEFT", 0, 0)
	W.left:SetPoint("BOTTOMLEFT", W.content, "BOTTOMLEFT", 0, 0)
	W.left:SetWidth(LEFT_W)
	W.right = W.MakePanel(W.content)
	W.right:SetPoint("TOPLEFT", W.left, "TOPRIGHT", 6, 0)
	W.right:SetPoint("BOTTOMRIGHT", W.content, "BOTTOMRIGHT", 0, 0)
	W.settingsHost = CreateFrame("Frame", nil, W.content)
	W.settingsHost:SetAllPoints(W.content)
	W.settingsHost:Hide()

	-- dragging / resizing
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self)
		if not db.lockWindow then
			self:StartMoving()
		end
	end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		savePosition(self)
	end)
	local grip = CreateFrame("Button", nil, f)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -5, 5)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	-- Resizing is done by hand: the built-in StartSizing jumps (the width suddenly grows) when the
	-- window is anchored to its centre or scaled. The window is pinned by its top-left corner and
	-- follows the cursor, clamped to the allowed size.
	local sizing
	grip:SetScript("OnMouseDown", function()
		if db.lockWindow then
			return
		end
		local left, top = f:GetLeft(), f:GetTop()
		if left and top then
			f:ClearAllPoints()
			f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
		end
		local cx, cy = GetCursorPosition()
		sizing = { x = cx, y = cy, w = f:GetWidth(), h = f:GetHeight(), scale = f:GetEffectiveScale() }
	end)
	grip:SetScript("OnUpdate", function()
		if not sizing then
			return
		end
		local cx, cy = GetCursorPosition()
		local w = sizing.w + (cx - sizing.x) / sizing.scale
		local h = sizing.h + (sizing.y - cy) / sizing.scale
		f:SetSize(math.max(MIN_W, math.min(MAX_W, w)), math.max(MIN_H, math.min(MAX_H, h)))
	end)
	grip:SetScript("OnMouseUp", function()
		if not sizing then
			return
		end
		sizing = nil
		db.window.w, db.window.h = math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5)
		savePosition(f)
		ns.Fire("WINDOW_RESIZED")
	end)
	grip:SetScript("OnHide", function()
		sizing = nil
	end)
	W.grip = grip

	-- dim while moving
	local acc, dimmed = 0, false
	f:SetScript("OnUpdate", function(self, elapsed)
		if not db.dimWhenMoving then
			if dimmed then
				dimmed = false
				Anim.Fade(self, W.BaseAlpha(), 0.2)
			end
			return
		end
		acc = acc + elapsed
		if acc < 0.2 then
			return
		end
		acc = 0
		local moving = GetUnitSpeed and (GetUnitSpeed("player") or 0) > 0
		if moving ~= dimmed then
			dimmed = moving
			Anim.Fade(self, moving and W.BaseAlpha() * 0.45 or W.BaseAlpha(), 0.25)
		end
	end)

	f:SetScript("OnShow", function(self)
		ns.activeKey = ns.cdb.selected
		if ns.activeKey then
			Data.MarkRead(ns.activeKey)
		end
		W.SyncEscape()
		ns.Fire("WINDOW_SHOWN")
		local t = Theme.Get().anim
		local base = W.BaseAlpha()
		local p, _, rp, x, y = self:GetPoint(1)
		if p and Anim.Enabled() then
			Anim.Run(self, "open", t.window, function(pr)
				self:SetAlpha(pr * base)
				self:ClearAllPoints()
				self:SetPoint(p, UIParent, rp, x, y - (1 - pr) * 14)
			end, function()
				self:SetAlpha(base)
				self:ClearAllPoints()
				self:SetPoint(p, UIParent, rp, x, y)
			end)
		else
			self:SetAlpha(base)
		end
	end)
	f:SetScript("OnHide", function(self)
		Anim.Cancel(self, "open")
		if escProxy then escProxy:Hide() end
		Anim.Cancel(self, "fade")
		self:SetAlpha(W.BaseAlpha())
		ns.activeKey = nil
		W.inSettings = false
		W.UpdateView()
		ns.Fire("WINDOW_HIDDEN")
	end)

	Theme.Bind(applyChrome)
	return f
end

---------------------------------------------------------------- selection / open / close
function W.Select(key)
	W.archivePrev = nil
	ns.cdb.selected = key
	if key and key:sub(1, 1) ~= "@" and key:sub(1, 1) ~= "#" then
		ns.cdb.lastContact = key -- reopened when the contacts tab is entered again
	end
	if W.frame and W.frame:IsShown() then
		ns.activeKey = key
		if key then
			Data.MarkRead(key)
		end
	end
	ns.Fire("SELECTION_CHANGED", key)
end

-- an archived chat (read only) is shown in the conversation view; the open dialog is remembered
function W.OpenArchive(key)
	if not Data.IsArchive(key) or not ns.Archive.View(key) then
		return
	end
	if not Data.IsArchive(ns.cdb.selected) then
		W.archivePrev = { sel = ns.cdb.selected }
	end
	ns.Archive.ResetView(key)
	W.inSettings = false
	W.UpdateView()
	ns.Fire("VIEW_CHANGED", false)
	ns.cdb.selected = key
	ns.activeKey = nil
	ns.Fire("SELECTION_CHANGED", key)
end

function W.CloseArchive(toSettings)
	if not Data.IsArchive(ns.cdb.selected) then
		return
	end
	local prev = W.archivePrev
	local sel = prev and prev.sel
	if sel and not (Data.Lookup(sel) or Data.IsChannel(sel)) then
		sel = nil
	end
	W.Select(sel)
	if toSettings then
		W.ShowSettings(true)
	end
end

ns.On("WINDOW_HIDDEN", function()
	if Data.IsArchive(ns.cdb.selected) then
		W.CloseArchive(false)
	end
end)

function W.Show()
	W.frame:Show()
end

function W.Hide()
	W.frame:Hide()
end

function W.Toggle()
	if not W.frame then
		return
	end
	if W.frame:IsShown() then
		W.frame:Hide()
	else
		W.frame:Show()
	end
end

function ns.OpenConversation(name, focus)
	-- no contact is created here: it appears with the first message
	local c, key = Data.Draft(name)
	if not c then
		return
	end
	W.inSettings = false
	W.UpdateView()
	if not W.frame:IsShown() then
		W.frame:Show()
	end
	W.Select(key)
	if focus ~= false and ns.Composer then
		ns.Composer.Focus(true)
	end
end

function ns.Toggle()
	W.Toggle()
end

ns.On("DB_READY", function()
	build()
	ns.Fire("WINDOW_BUILT")
end)

ns.On("SETTING_CHANGED", function(key, value)
	local f = W.frame
	if not f then
		return
	end
	if key == "scale" then
		f:SetScale(value)
	elseif key == "windowAlpha" then
		f:SetAlpha(value)
	elseif key == "escapeCloses" then
		setEscape(value ~= false)
	elseif key == "lockWindow" then
		if value then
			W.grip:Hide()
		else
			W.grip:Show()
		end
	end
end)
