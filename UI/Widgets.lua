local ADDON, ns = ...

-- Themed widget set (buttons, toggles, sliders, choices, edit boxes, scroll frames).
-- Every widget re-skins itself on theme changes: "blizzard" style uses the stock
-- panel/check/slider textures, "flat" style draws plain coloured surfaces.
local Theme, Anim = ns.Theme, ns.Anim
local Widgets = {}
ns.Widgets = Widgets

local WHITE = Theme.WHITE
local function C(name)
	return Theme.Get().c[name]
end
local function setColor(fs, c)
	fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
end
Widgets.SetColor = setColor

local function showTip(owner, title, text, anchor)
	if not title then
		return
	end
	GameTooltip:SetOwner(owner, anchor or "ANCHOR_TOP")
	GameTooltip:SetText(title, 1, 1, 1)
	if text and text ~= "" then
		GameTooltip:AddLine(text, 0.8, 0.8, 0.8, true)
	end
	GameTooltip:Show()
end

---------------------------------------------------------------- Button
local PANEL = "Interface\\Buttons\\UI-Panel-Button-"

-- o: text, icon (flat style icon), iconBlizz / iconBlizzDown (blizzard style icon, optional),
--    w, h, kind ("normal"|"accent"|"danger"|"ghost"), onClick, tip, tipText, name
function Widgets.Button(parent, o)
	local b = CreateFrame("Button", o.name, parent)
	b:SetSize(o.w or 90, o.h or 24)
	b:RegisterForClicks("LeftButtonUp")
	b.opts = o

	b.sliceL = b:CreateTexture(nil, "BACKGROUND")
	b.sliceM = b:CreateTexture(nil, "BACKGROUND")
	b.sliceR = b:CreateTexture(nil, "BACKGROUND")
	b.sliceL:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
	b.sliceL:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
	b.sliceL:SetWidth(12)
	b.sliceR:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
	b.sliceR:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
	b.sliceR:SetWidth(12)
	b.sliceM:SetPoint("TOPLEFT", b.sliceL, "TOPRIGHT", 0, 0)
	b.sliceM:SetPoint("BOTTOMRIGHT", b.sliceR, "BOTTOMLEFT", 0, 0)

	b.hov = b:CreateTexture(nil, "BORDER")
	b.hov:SetAllPoints(b)

	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.text = ns.Theme.Text(b, "OVERLAY")
	b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
	b.pressed = false

	function b:Refresh()
		local t = Theme.Get()
		local flat = t.style == "flat"
		local kind = self.opts.kind or "normal"
		local enabled = self:IsEnabled() and true or false
		local hasText = self.opts.text ~= nil
		self.text:SetText(self.opts.text or "")
		Theme.Font(self.text, "small", "")
		self.text:SetFont(t.font, 12, "")
		self.text:ClearAllPoints()
		self.text:SetPoint("CENTER", self, "CENTER", 0, self.pressed and -1 or 0)
		if flat then
			self.sliceL:Hide()
			self.sliceM:Hide()
			self.sliceR:Hide()
			local bg, border = t.c.btnBg, t.c.btnBorder
			local txt = t.c.btnText
			if kind == "accent" then
				bg, border, txt = t.c.accent, t.c.accent, t.c.accentText
			elseif kind == "danger" then
				bg, txt = t.c.danger, t.c.text
			elseif kind == "ghost" then
				bg, border = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
			end
			if not enabled then
				bg = Theme.Mix(bg, { 0.1, 0.1, 0.1, bg[4] or 1 }, 0.5)
				txt = t.c.btnTextDisabled
			end
			Theme.Backdrop(self, t.bd.button, bg, border)
			self.hov:SetBlendMode("BLEND")
			self.hov:SetTexture(WHITE)
			self.hov:SetTexCoord(0, 1, 0, 1)
			self.hov:ClearAllPoints()
			self.hov:SetPoint("TOPLEFT", self, "TOPLEFT", 1, -1)
			self.hov:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -1, 1)
			Anim.SetHoverColor(self.hov, kind == "accent" and { 1, 1, 1, 0.18 } or (kind == "ghost" and { 1, 1, 1, 0.10 } or t.c.btnHover))
			setColor(self.text, txt)
			if self.opts.icon then
				self.icon:SetTexture(self.opts.icon)
				self.icon:SetTexCoord(0, 1, 0, 1)
				local s = math.min(self:GetHeight() - 10, 20)
				self.icon:SetSize(s, s)
				self.icon:ClearAllPoints()
				self.icon:SetPoint("CENTER", self, "CENTER", 0, self.pressed and -1 or 0)
				local ic = (kind == "accent") and t.c.accentText or t.c.icon
				self.icon:SetVertexColor(ic[1], ic[2], ic[3], enabled and 1 or 0.4)
				self.icon:Show()
			else
				self.icon:Hide()
			end
		else
			self:SetBackdrop(nil)
			self.hov:SetBlendMode("ADD")
			local cb = t.chrome and t.chrome.button
			if hasText or not self.opts.iconBlizz or cb then
				if cb then
					-- DragonUI red three-slice; the right cap is the left one mirrored
					local st = cb[not enabled and "disabled" or (self.pressed and "pressed" or "normal")]
					local h = self:GetHeight()
					local cap = cb.capW * h / cb.artH
					local w = self:GetWidth()
					if w > 0 and cap * 2 > w * 0.8 then
						cap = w * 0.4
					end
					self.sliceL:SetWidth(cap)
					self.sliceR:SetWidth(cap)
					self.sliceL:SetTexture(cb.file)
					self.sliceL:SetTexCoord(st.cap[1], st.cap[2], st.cap[3], st.cap[4])
					self.sliceR:SetTexture(cb.file)
					self.sliceR:SetTexCoord(st.cap[2], st.cap[1], st.cap[3], st.cap[4])
					self.sliceM:SetTexture(cb.file)
					self.sliceM:SetTexCoord(st.mid[1], st.mid[2], st.mid[3], st.mid[4])
					local shade = enabled and 1 or 0.6
					self.sliceL:SetVertexColor(shade, shade, shade)
					self.sliceM:SetVertexColor(shade, shade, shade)
					self.sliceR:SetVertexColor(shade, shade, shade)
					self.hov:SetTexture(cb.file)
					self.hov:SetTexCoord(cb.hl[1], cb.hl[2], cb.hl[3], cb.hl[4])
				else
					local suffix = not enabled and "Disabled" or (self.pressed and "Down" or "Up")
					local path = PANEL .. suffix
					self.sliceL:SetWidth(12)
					self.sliceR:SetWidth(12)
					self.sliceL:SetVertexColor(1, 1, 1)
					self.sliceM:SetVertexColor(1, 1, 1)
					self.sliceR:SetVertexColor(1, 1, 1)
					self.sliceL:SetTexture(path)
					self.sliceL:SetTexCoord(0, 0.09375, 0, 0.6875)
					self.sliceM:SetTexture(path)
					self.sliceM:SetTexCoord(0.09375, 0.53125, 0, 0.6875)
					self.sliceR:SetTexture(path)
					self.sliceR:SetTexCoord(0.53125, 0.625, 0, 0.6875)
					self.hov:SetTexture(PANEL .. "Highlight")
					self.hov:SetTexCoord(0, 0.625, 0, 0.6875)
				end
				self.sliceL:Show()
				self.sliceM:Show()
				self.sliceR:Show()
				self.hov:ClearAllPoints()
				self.hov:SetAllPoints(self)
				Anim.SetHoverColor(self.hov, { 1, 1, 1, 1 })
				setColor(self.text, enabled and (kind == "danger" and { 1, 0.4, 0.4, 1 } or t.c.btnText) or t.c.btnTextDisabled)
				self.icon:Hide()
				if not hasText and self.opts.icon then
					-- icon-only button without a stock icon: show the flat icon in white
					self.icon:SetTexture(self.opts.icon)
					self.icon:SetTexCoord(0, 1, 0, 1)
					self.icon:SetSize(14, 14)
					self.icon:ClearAllPoints()
					self.icon:SetPoint("CENTER", self, "CENTER", 0, self.pressed and -1 or 0)
					self.icon:SetVertexColor(1, 0.82, 0, 1)
					self.icon:Show()
				end
			else
				self.sliceL:Hide()
				self.sliceM:Hide()
				self.sliceR:Hide()
				local path = (self.pressed and self.opts.iconBlizzDown) or self.opts.iconBlizz
				self.icon:SetTexture(path)
				local uv = self.opts.iconBlizzCoords
				if uv then
					self.icon:SetTexCoord(uv[1], uv[2], uv[3], uv[4])
				else
					self.icon:SetTexCoord(0, 1, 0, 1)
				end
				self.icon:SetVertexColor(1, 1, 1, enabled and 1 or 0.4)
				self.icon:ClearAllPoints()
				if uv then
					local inset = self.pressed and 3 or 2
					self.icon:SetPoint("TOPLEFT", self, "TOPLEFT", inset, -inset)
					self.icon:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -inset, inset)
				else
					self.icon:SetAllPoints(self)
				end
				self.icon:Show()
				self.hov:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
				self.hov:SetTexCoord(0, 1, 0, 1)
				self.hov:ClearAllPoints()
				self.hov:SetAllPoints(self)
				Anim.SetHoverColor(self.hov, { 1, 1, 1, 0.8 })
			end
		end
	end

	function b:SetLabel(text)
		self.opts.text = text
		self:Refresh()
	end

	function b:SetEnabledState(v)
		if v then
			self:Enable()
		else
			self:Disable()
		end
		self:Refresh()
	end

	b:SetScript("OnEnter", function(self)
		Anim.Hover(self.hov, true, Theme.Get().anim.hover)
		if self.opts.tip then
			showTip(self, self.opts.tip, self.opts.tipText, self.opts.tipAnchor)
		end
	end)
	b:SetScript("OnLeave", function(self)
		Anim.Hover(self.hov, false, Theme.Get().anim.hover)
		if self.opts.tip then
			GameTooltip:Hide()
		end
	end)
	b:SetScript("OnMouseDown", function(self)
		if self:IsEnabled() then
			self.pressed = true
			self:Refresh()
		end
	end)
	b:SetScript("OnMouseUp", function(self)
		self.pressed = false
		self:Refresh()
	end)
	b:SetScript("OnClick", function(self, button)
		if self.opts.onClick then
			self.opts.onClick(self, button)
		end
	end)
	Theme.Bind(function()
		b:Refresh()
	end)
	return b
end

---------------------------------------------------------------- Toggle (switch in flat style, check box in blizzard style)
function Widgets.Toggle(parent, o)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(28)
	r:RegisterForClicks("LeftButtonUp")
	r.opts = o
	r.checked = false

	r.hover = r:CreateTexture(nil, "BACKGROUND")
	r.hover:SetAllPoints(r)

	r.label = ns.Theme.Text(r, "ARTWORK")
	r.label:SetPoint("LEFT", r, "LEFT", 8, 0)
	r.label:SetJustifyH("LEFT")
	r.label:SetText(o.label)

	-- flat switch
	r.track = r:CreateTexture(nil, "ARTWORK")
	r.track:SetSize(34, 16)
	r.track:SetPoint("RIGHT", r, "RIGHT", -8, 0)
	r.knob = r:CreateTexture(nil, "OVERLAY")
	r.knob:SetSize(12, 12)
	-- blizzard check box
	r.box = r:CreateTexture(nil, "ARTWORK")
	r.box:SetSize(24, 24)
	r.box:SetPoint("RIGHT", r, "RIGHT", -6, 0)
	r.check = r:CreateTexture(nil, "OVERLAY")
	r.check:SetSize(24, 24)
	r.check:SetPoint("CENTER", r.box, "CENTER", 0, 0)
	r.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")

	local function knobPos(on)
		return on and 20 or 2
	end

	function r:Paint(progress)
		local t = Theme.Get()
		local on = self.checked
		if t.style == "flat" then
			self.box:Hide()
			self.check:Hide()
			self.track:Show()
			self.knob:Show()
			local p = progress or (on and 1 or 0)
			local col = Theme.Mix(t.c.toggleOff, t.c.toggleOn, p)
			Theme.Fill(self.track, col)
			Theme.Fill(self.knob, t.c.knob)
			self.knob:ClearAllPoints()
			self.knob:SetPoint("LEFT", self.track, "LEFT", 2 + 18 * p, 0)
		else
			self.track:Hide()
			self.knob:Hide()
			self.box:Show()
			local cbx = t.chrome and t.chrome.checkbox
			if cbx then
				self.box:SetTexture(cbx.file)
				self.box:SetTexCoord(cbx.box[1], cbx.box[2], cbx.box[3], cbx.box[4])
				self.check:SetTexture(cbx.file)
				self.check:SetTexCoord(cbx.check[1], cbx.check[2], cbx.check[3], cbx.check[4])
			else
				self.box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
				self.box:SetTexCoord(0, 1, 0, 1)
				self.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
				self.check:SetTexCoord(0, 1, 0, 1)
			end
			if on then
				self.check:Show()
			else
				self.check:Hide()
			end
		end
	end

	function r:Skin()
		local t = Theme.Get()
		Theme.Font(self.label, "text")
		self.label:SetFont(t.font, 13, "")
		setColor(self.label, t.c.text)
		self.hover:SetTexture(WHITE)
		Anim.SetHoverColor(self.hover, t.c.rowHover)
		self:Paint()
	end

	function r:SetChecked(v, animate)
		v = v and true or false
		if self.checked == v then
			return
		end
		self.checked = v
		local t = Theme.Get()
		if animate and t.style == "flat" and Anim.Enabled() then
			local from = v and 0 or 1
			Anim.Run(self, "knob", t.anim.toggle, function(p)
				self:Paint(from + (1 - 2 * from) * p)
			end, function()
				self:Paint()
			end)
		else
			Anim.Cancel(self, "knob")
			self:Paint()
		end
	end
	function r:GetChecked()
		return self.checked
	end
	function r:Sync()
		local v = self.opts.get and self.opts.get()
		self.checked = nil
		self:SetChecked(v, false)
	end
	function r:Layout(width)
		self:SetWidth(width)
		self.label:SetWidth(math.max(40, width - 70))
		return 28
	end

	r:SetScript("OnClick", function(self)
		self:SetChecked(not self.checked, true)
		if self.opts.set then
			self.opts.set(self.checked)
		end
	end)
	r:SetScript("OnEnter", function(self)
		Anim.Hover(self.hover, true, Theme.Get().anim.hover)
		showTip(self, self.opts.label, self.opts.tip, "ANCHOR_RIGHT")
	end)
	r:SetScript("OnLeave", function(self)
		Anim.Hover(self.hover, false, Theme.Get().anim.hover)
		GameTooltip:Hide()
	end)
	Theme.Bind(function()
		r:Skin()
	end)
	r:Sync()
	return r
end

---------------------------------------------------------------- Slider
function Widgets.Slider(parent, o)
	local r = CreateFrame("Frame", nil, parent)
	r:SetHeight(46)
	r.opts = o

	r.label = ns.Theme.Text(r, "ARTWORK")
	r.label:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -4)
	r.label:SetText(o.label)
	r.value = ns.Theme.Text(r, "ARTWORK")
	r.value:SetPoint("TOPRIGHT", r, "TOPRIGHT", -8, -4)
	r.value:SetJustifyH("RIGHT")

	local s = CreateFrame("Slider", nil, r)
	s:SetOrientation("HORIZONTAL")
	s:SetHeight(16)
	s:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 10, 6)
	s:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -10, 6)
	s:SetMinMaxValues(o.min, o.max)
	s:SetValueStep(o.step or 1)
	s:EnableMouse(true)
	r.slider = s

	s.track = s:CreateTexture(nil, "BACKGROUND")
	s.track:SetHeight(4)
	s.track:SetPoint("LEFT", s, "LEFT", 0, 0)
	s.track:SetPoint("RIGHT", s, "RIGHT", 0, 0)
	s.fill = s:CreateTexture(nil, "BORDER")
	s.fill:SetHeight(4)
	s.fill:SetPoint("LEFT", s, "LEFT", 0, 0)
	s:SetThumbTexture(WHITE)
	s.thumb = s:GetThumbTexture()

	local function fmt(v)
		if o.fmt then
			return o.fmt(v)
		end
		return tostring(v)
	end

	function r:UpdateFill()
		local t = Theme.Get()
		local lo, hi = o.min, o.max
		local v = s:GetValue() or lo
		local frac = hi > lo and (v - lo) / (hi - lo) or 0
		if t.style == "flat" then
			local w = s:GetWidth() or 0
			s.fill:SetWidth(math.max(1, frac * math.max(0, w - 10) + 5))
			s.fill:Show()
		else
			s.fill:Hide()
		end
		self.value:SetText(fmt(v))
	end

	function r:Skin()
		local t = Theme.Get()
		Theme.Font(self.label, "text")
		self.label:SetFont(t.font, 13, "")
		setColor(self.label, t.c.text)
		self.value:SetFont(t.font, 12, "")
		setColor(self.value, t.c.accent)
		if t.style == "flat" then
			s:SetBackdrop(nil)
			Theme.Fill(s.track, t.c.scrollTrack, 2)
			s.track:Show()
			Theme.Fill(s.fill, t.c.accent)
			s.thumb:SetTexture(WHITE)
			s.thumb:SetTexCoord(0, 1, 0, 1)
			s.thumb:SetVertexColor(t.c.knob[1], t.c.knob[2], t.c.knob[3], 1)
			s.thumb:SetSize(10, 16)
		else
			s.track:Hide()
			s:SetBackdrop({
				bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
				edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
				tile = true, tileSize = 8, edgeSize = 8,
				insets = { left = 3, right = 3, top = 6, bottom = 6 },
			})
			s.thumb:SetTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
			s.thumb:SetTexCoord(0, 1, 0, 1)
			s.thumb:SetVertexColor(1, 1, 1, 1)
			s.thumb:SetSize(26, 26)
		end
		self:UpdateFill()
	end

	function r:Sync()
		s.updating = true
		s:SetValue(o.get() or o.min)
		s.updating = false
		self:UpdateFill()
	end
	function r:Layout(width)
		self:SetWidth(width)
		self:UpdateFill()
		return 46
	end

	s:SetScript("OnValueChanged", function(self, v)
		if self.updating then
			return
		end
		local step = o.step or 1
		v = math.floor(v / step + 0.5) * step
		if o.decimals then
			v = tonumber(string.format("%." .. o.decimals .. "f", v))
		end
		r:UpdateFill()
		if o.set and v ~= self.last then
			self.last = v
			o.set(v)
		end
	end)
	s:SetScript("OnSizeChanged", function()
		r:UpdateFill()
	end)
	Theme.Bind(function()
		r:Skin()
	end)
	r:Sync()
	return r
end

---------------------------------------------------------------- Choice (row of chips)
function Widgets.Choice(parent, o)
	local r = CreateFrame("Frame", nil, parent)
	r.opts = o
	r.label = ns.Theme.Text(r, "ARTWORK")
	r.label:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -4)
	r.label:SetText(o.label)
	r.chips = {}

	for i, opt in ipairs(o.options) do
		local chip = Widgets.Button(r, {
			text = opt.label,
			w = 60,
			h = 22,
			onClick = function()
				if o.set then
					o.set(opt.value)
				end
				r:Sync()
			end,
		})
		chip.value = opt.value
		r.chips[i] = chip
	end

	function r:Sync()
		local cur = o.get()
		for _, chip in ipairs(self.chips) do
			chip.opts.kind = (chip.value == cur) and "accent" or "normal"
			chip:Refresh()
		end
	end
	function r:Skin()
		local t = Theme.Get()
		self.label:SetFont(t.font, 13, "")
		setColor(self.label, t.c.text)
		self:Sync()
	end
	function r:Layout(width)
		self:SetWidth(width)
		local x, y, rowH = 8, -26, 24
		for _, chip in ipairs(self.chips) do
			local w = math.max(56, chip.text:GetStringWidth() + 24)
			chip:SetWidth(w)
			if x + w > width - 8 and x > 8 then
				x = 8
				y = y - rowH - 2
			end
			chip:ClearAllPoints()
			chip:SetPoint("TOPLEFT", self, "TOPLEFT", x, y)
			x = x + w + 6
		end
		local h = -y + rowH + 6
		self:SetHeight(h)
		return h
	end
	Theme.Bind(function()
		r:Skin()
	end)
	return r
end

---------------------------------------------------------------- EditBox
function Widgets.EditBox(parent, o)
	o = o or {}
	local e = CreateFrame("EditBox", o.name, parent)
	e:SetHeight(o.h or 24)
	e:SetAutoFocus(false)
	e:SetFontObject("ChatFontNormal")
	e:SetTextInsets(8, 8, 0, 0)
	if o.maxLetters then
		e:SetMaxLetters(o.maxLetters)
	end
	Theme.Bind(function(t)
		Theme.Backdrop(e, t.bd.field, t.c.fieldBg, t.c.fieldBorder)
		e:SetTextColor(t.c.text[1], t.c.text[2], t.c.text[3])
	end)
	e:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	return e
end

function Widgets.TextField(parent, o)
	local r = CreateFrame("Frame", nil, parent)
	r.opts = o
	r.label = ns.Theme.Text(r, "ARTWORK")
	r.label:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -4)
	r.label:SetText(o.label)
	local e = Widgets.EditBox(r, { h = 26, maxLetters = o.maxLetters or 400 })
	e:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -24)
	e:SetPoint("TOPRIGHT", r, "TOPRIGHT", -8, -24)
	r.edit = e
	local function commit(self)
		if o.set then
			o.set(self:GetText())
		end
	end
	e:SetScript("OnEnterPressed", function(self)
		commit(self)
		self:ClearFocus()
	end)
	e:SetScript("OnEditFocusLost", commit)
	function r:Sync()
		e:SetText(o.get() or "")
		e:SetCursorPosition(0)
	end
	function r:Layout(width)
		self:SetWidth(width)
		return 56
	end
	Theme.Bind(function(t)
		r.label:SetFont(t.font, 13, "")
		setColor(r.label, t.c.text)
	end)
	r:SetHeight(56)
	r:Sync()
	return r
end

---------------------------------------------------------------- static rows
function Widgets.Header(parent, text)
	local r = CreateFrame("Frame", nil, parent)
	r.text = ns.Theme.Text(r, "ARTWORK")
	r.text:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 8, 4)
	r.text:SetText(text)
	r.line = r:CreateTexture(nil, "ARTWORK")
	r.line:SetHeight(1)
	r.line:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 8, 0)
	r.line:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -8, 0)
	Theme.Bind(function(t)
		r.text:SetFont(t.font, 12, "")
		setColor(r.text, t.c.accent)
		Theme.Fill(r.line, t.c.separator)
	end)
	function r:Layout(width)
		self:SetWidth(width)
		self:SetHeight(30)
		return 30
	end
	return r
end

function Widgets.Note(parent, text)
	local r = CreateFrame("Frame", nil, parent)
	r.text = ns.Theme.Text(r, "ARTWORK")
	r.text:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -2)
	r.text:SetJustifyH("LEFT")
	r.text:SetText(text)
	Theme.Bind(function(t)
		r.text:SetFont(t.font, 11, "")
		setColor(r.text, t.c.muted)
	end)
	function r:Layout(width)
		self:SetWidth(width)
		self.text:SetWidth(width - 16)
		local h = self.text:GetStringHeight() + 8
		self:SetHeight(h)
		return h
	end
	return r
end

-- label (+ optional hint) on the left, button on the right
function Widgets.ActionRow(parent, o)
	local r = CreateFrame("Frame", nil, parent)
	r:SetHeight(34)
	r.label = ns.Theme.Text(r, "ARTWORK")
	r.label:SetPoint("LEFT", r, "LEFT", 8, 0)
	r.label:SetJustifyH("LEFT")
	r.label:SetText(o.label)
	r.button = Widgets.Button(r, { text = o.button, w = o.buttonWidth or 120, h = 24, kind = o.kind, onClick = o.onClick, tip = o.label, tipText = o.tip })
	r.button:SetPoint("RIGHT", r, "RIGHT", -8, 0)
	Theme.Bind(function(t)
		r.label:SetFont(t.font, 13, "")
		setColor(r.label, t.c.text)
	end)
	function r:Layout(width)
		self:SetWidth(width)
		self.label:SetWidth(math.max(40, width - (o.buttonWidth or 120) - 30))
		return 34
	end
	return r
end

-- read-only value on the right (counters)
function Widgets.Stat(parent, o)
	local r = CreateFrame("Frame", nil, parent)
	r:SetHeight(26)
	r.label = ns.Theme.Text(r, "ARTWORK")
	r.label:SetPoint("LEFT", r, "LEFT", 8, 0)
	r.label:SetText(o.label)
	r.value = ns.Theme.Text(r, "ARTWORK")
	r.value:SetPoint("RIGHT", r, "RIGHT", -8, 0)
	Theme.Bind(function(t)
		r.label:SetFont(t.font, 13, "")
		setColor(r.label, t.c.text)
		r.value:SetFont(t.font, 13, "")
		setColor(r.value, t.c.accent)
	end)
	function r:Sync()
		self.value:SetText(tostring(o.get()))
	end
	function r:Layout(width)
		self:SetWidth(width)
		return 26
	end
	r:Sync()
	return r
end

---------------------------------------------------------------- ScrollFrame with a thin themed scrollbar
-- returns holder (anchor it), scroll, child
function Widgets.ScrollFrame(parent, name)
	local holder = CreateFrame("Frame", nil, parent)
	local scroll = CreateFrame("ScrollFrame", name, holder)
	scroll:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
	scroll:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -10, 0)
	local child = CreateFrame("Frame", nil, scroll)
	child:SetSize(10, 10)
	scroll:SetScrollChild(child)

	local bar = CreateFrame("Slider", nil, holder)
	bar:SetOrientation("VERTICAL")
	bar:SetWidth(6)
	bar:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -1, -2)
	bar:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -1, 2)
	bar:SetMinMaxValues(0, 1)
	bar:SetValueStep(1)
	bar:SetValue(0)
	bar:EnableMouse(true)
	bar.track = bar:CreateTexture(nil, "BACKGROUND")
	bar.track:SetAllPoints(bar)
	bar:SetThumbTexture(WHITE)
	bar.thumb = bar:GetThumbTexture()
	bar.thumb:SetSize(6, 36)
	bar:Hide()

	Theme.Bind(function(t)
		Theme.Fill(bar.track, t.c.scrollTrack)
		bar.thumb:SetTexture(WHITE)
		local c = t.c.scrollThumb
		bar.thumb:SetVertexColor(c[1], c[2], c[3], c[4])
	end)
	bar:SetScript("OnEnter", function(self)
		local c = Theme.Get().c.scrollThumbHover
		self.thumb:SetVertexColor(c[1], c[2], c[3], c[4])
	end)
	bar:SetScript("OnLeave", function(self)
		local c = Theme.Get().c.scrollThumb
		self.thumb:SetVertexColor(c[1], c[2], c[3], c[4])
	end)

	local syncing = false
	bar:SetScript("OnValueChanged", function(self, v)
		if syncing then
			return
		end
		scroll:SetVerticalScroll(v)
	end)
	scroll:SetScript("OnVerticalScroll", function(self, offset)
		syncing = true
		bar:SetValue(offset)
		syncing = false
	end)
	scroll:SetScript("OnScrollRangeChanged", function(self, xr, yr)
		yr = yr or self:GetVerticalScrollRange() or 0
		syncing = true
		bar:SetMinMaxValues(0, math.max(0, yr))
		bar:SetValue(math.min(self:GetVerticalScroll() or 0, yr))
		syncing = false
		if yr > 1 then
			bar:Show()
		else
			bar:Hide()
		end
	end)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local range = self:GetVerticalScrollRange() or 0
		local cur = self:GetVerticalScroll() or 0
		local nv = math.max(0, math.min(range, cur - delta * 40))
		self:SetVerticalScroll(nv)
	end)
	scroll:SetScript("OnSizeChanged", function(self, w, h)
		if w and w > 0 then
			child:SetWidth(w)
		end
		if self.onResize then
			self.onResize(w, h)
		end
	end)
	return holder, scroll, child
end
