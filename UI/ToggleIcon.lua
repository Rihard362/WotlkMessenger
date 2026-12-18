local ADDON, ns = ...

-- Draggable launcher button with an unread badge and a pulsing glow.
local Theme, Anim, Data, L = ns.Theme, ns.Anim, ns.Data, ns.L
local Icon = {}
ns.Icon = Icon

local button, badge, glow, bgTex, icTex, ringTex
local SIZE = 34

local function savePosition(self)
	local p, _, rp, x, y = self:GetPoint(1)
	ns.db.icon = { p = p, rp = rp, x = x, y = y }
end

local function restorePosition()
	button:ClearAllPoints()
	local pos = ns.db.icon
	if pos and pos.p then
		button:SetPoint(pos.p, UIParent, pos.rp or pos.p, pos.x or 0, pos.y or 0)
	else
		button:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -215, -190)
	end
end

function Icon.ResetPosition()
	ns.db.icon = nil
	if button then
		restorePosition()
	end
end

local function updateBadge(animate)
	if not button then
		return
	end
	local n = Data.TotalUnread()
	if n > 0 and ns.db.showBadge ~= false then
		badge.text:SetText(n > 99 and "99+" or tostring(n))
		badge:SetWidth(math.max(18, badge.text:GetStringWidth() + 10))
		if not badge:IsShown() then
			badge:Show()
		end
		if animate and Anim.Enabled() then
			Anim.Run(badge, "pop", Theme.Get().anim.badge, function(p)
				badge:SetScale(1.6 - 0.6 * p)
			end, function()
				badge:SetScale(1)
			end)
		end
	else
		badge:Hide()
	end
	-- glow pulses while there is something unread and the window is closed
	local window = ns.Window and ns.Window.frame
	if n > 0 and ns.db.iconPulse ~= false and not (window and window:IsShown()) then
		glow:Show()
		Anim.Loop(glow, "pulse", 1.4, function(phase)
			glow:SetAlpha(0.25 + 0.55 * (0.5 + 0.5 * math.sin(phase * 2 * math.pi)))
		end)
		if not Anim.Enabled() then
			glow:SetAlpha(0.7)
		end
	else
		Anim.Cancel(glow, "pulse")
		glow:Hide()
	end
end

local function build()
	local b = CreateFrame("Button", "WotlkMessengerIcon", UIParent)
	b:SetSize(SIZE, SIZE)
	b:SetFrameStrata("MEDIUM")
	b:SetMovable(true)
	b:SetClampedToScreen(true)
	b:EnableMouse(true)
	b:RegisterForClicks("LeftButtonUp")
	b:RegisterForDrag("LeftButton")

	bgTex = b:CreateTexture(nil, "BACKGROUND")
	icTex = b:CreateTexture(nil, "ARTWORK")
	ringTex = b:CreateTexture(nil, "OVERLAY")

	glow = b:CreateTexture(nil, "OVERLAY")
	glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	glow:SetBlendMode("ADD")
	glow:SetPoint("CENTER", b, "CENTER", 0, 0)
	glow:SetAlpha(0)
	glow:Hide()

	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	hl:SetBlendMode("ADD")
	hl:SetAllPoints(b)

	badge = CreateFrame("Frame", nil, b)
	badge:SetHeight(18)
	badge:SetWidth(18)
	badge:SetPoint("TOPRIGHT", b, "TOPRIGHT", 6, 4)
	badge:Hide()
	badge.text = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	badge.text:SetPoint("CENTER", badge, "CENTER", 0, 0)
	Theme.Bind(function(t)
		Theme.Backdrop(badge, t.bd.badge, t.c.badge, t.c.badgeBorder)
		badge.text:SetTextColor(t.c.badgeText[1], t.c.badgeText[2], t.c.badgeText[3])
		local a = t.c.accent
		glow:SetVertexColor(a[1], a[2], a[3])
		-- launcher always keeps the classic look, whatever the theme
		b:SetSize(SIZE, SIZE)
		bgTex:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
		bgTex:SetSize(SIZE - 12, SIZE - 12)
		bgTex:ClearAllPoints()
		bgTex:SetPoint("TOPLEFT", b, "TOPLEFT", 7, -5)
		bgTex:Show()
		icTex:SetTexture("Interface\\Icons\\INV_Letter_15")
		icTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		icTex:SetSize(SIZE - 14, SIZE - 14)
		icTex:ClearAllPoints()
		icTex:SetPoint("TOPLEFT", b, "TOPLEFT", 8, -6)
		ringTex:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
		ringTex:SetSize(58, 58)
		ringTex:ClearAllPoints()
		ringTex:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
		ringTex:Show()
		glow:SetSize(SIZE + 18, SIZE + 18)
	end)

	b:SetScript("OnDragStart", function(self)
		if ns.db.lockIcon then
			return
		end
		self.dragging = true
		GameTooltip:Hide()
		self:StartMoving()
	end)
	b:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		savePosition(self)
		self.dragEnd = GetTime()
		self.dragging = false
	end)
	b:SetScript("OnClick", function(self)
		if self.dragging or (self.dragEnd and GetTime() - self.dragEnd < 0.15) then
			return
		end
		ns.Window.Toggle()
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine(L.title, 1, 1, 1)
		local n = Data.TotalUnread()
		if n > 0 then
			GameTooltip:AddLine(string.format(L.icon_unread, n), 1, 0.82, 0)
		end
		GameTooltip:AddLine(L.icon_tip, 0.7, 0.7, 0.7, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	return b
end

local function applySettings()
	if not button then
		return
	end
	button:SetScale(ns.db.iconScale or 1)
	if ns.db.showIcon == false then
		button:Hide()
	else
		button:Show()
	end
	updateBadge(false)
end

ns.On("DB_READY", function()
	button = build()
	restorePosition()
	applySettings()
end)
ns.On("SETTING_CHANGED", function(key)
	if key == "iconScale" or key == "showIcon" or key == "showBadge" or key == "iconPulse" then
		applySettings()
	end
end)
ns.On("THEME_CHANGED", function()
	updateBadge(false)
end)

ns.On("UNREAD_CHANGED", function(key)
	if ns.Data.IsChannel(key) then
		return -- channel tabs never touch the launcher icon
	end
	updateBadge(true)
end)
ns.On("WINDOW_SHOWN", function()
	updateBadge(false)
end)
ns.On("WINDOW_HIDDEN", function()
	updateBadge(false)
end)
