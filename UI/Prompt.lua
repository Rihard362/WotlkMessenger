local ADDON, ns = ...

-- Small modal-ish dialog: text + optional edit box + OK / Cancel.
local Theme, L, Widgets = ns.Theme, ns.L, ns.Widgets
local Prompt = {}
ns.Prompt = Prompt

local frame

local function build()
	local f = CreateFrame("Frame", "WotlkMessengerPrompt", UIParent)
	f:SetSize(330, 150)
	f:SetFrameStrata("FULLSCREEN_DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetClampedToScreen(true)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
	f:Hide()
	tinsert(UISpecialFrames, "WotlkMessengerPrompt")

	Theme.Bind(function(t)
		if t.chrome then
			f:SetBackdrop(nil)
		else
			Theme.Backdrop(f, t.bd.window, t.c.windowBg, t.c.windowBorder)
		end
		Theme.ApplySkin(f, t.chrome, 0.5)
		if f.text then
			f.text:SetFont(t.font, 13, "")
			f.text:SetTextColor(t.c.text[1], t.c.text[2], t.c.text[3])
		end
	end)

	f.text = ns.Theme.Text(f, "ARTWORK")
	f.text:SetPoint("TOP", f, "TOP", 0, -26)
	f.text:SetWidth(290)
	f.text:SetJustifyH("CENTER")
	f.text:SetFont(Theme.Get().font, 13, "")
	f.text:SetTextColor(Theme.Get().c.text[1], Theme.Get().c.text[2], Theme.Get().c.text[3])

	local eb = Widgets.EditBox(f, { name = "WotlkMessengerPromptEdit", h = 26, maxLetters = 48 })
	eb:SetWidth(230)
	eb:SetPoint("TOP", f.text, "BOTTOM", 0, -12)
	eb:SetScript("OnEnterPressed", function()
		f.accept()
	end)
	eb:SetScript("OnEscapePressed", function()
		f:Hide()
	end)
	f.edit = eb
	eb:HookScript("OnTextChanged", function(self)
		local keep = self.copyText
		if keep and self:GetText() ~= keep then
			self:SetText(keep)
			self:HighlightText()
		end
	end)

	-- Ctrl+C has done its job (the key is released): close the copy window
	eb:HookScript("OnKeyUp", function(self, key)
		if self.copyText and key == "C" and IsControlKeyDown() then
			f:Hide()
		end
	end)

	f.ok = Widgets.Button(f, { name = "WotlkMessengerPromptOK", text = L.accept, w = 110, h = 26, kind = "accent", onClick = function()
		f.accept()
	end })
	f.ok:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -6, 18)
	local cancel = Widgets.Button(f, { name = "WotlkMessengerPromptCancel", text = L.cancel, w = 110, h = 26, onClick = function()
		f:Hide()
	end })
	cancel:SetPoint("BOTTOMLEFT", f, "BOTTOM", 6, 18)
	f.cancel = cancel

	f.accept = function()
		local cb = f.onAccept
		local value = f.edit:IsShown() and f.edit:GetText() or nil
		f:Hide()
		if cb then
			cb(value)
		end
	end

	f:SetScript("OnShow", function(self)
		if ns.Anim then
			self:SetAlpha(0)
			ns.Anim.Fade(self, 1, 0.12)
		end
		if self.edit:IsShown() then
			self.edit:SetFocus()
		end
	end)
	f:SetScript("OnHide", function(self)
		self.edit:ClearFocus()
		self.onAccept = nil
	end)
	return f
end

-- OK + Cancel (default) or a single centred OK
local function layoutButtons(single)
	frame.ok:ClearAllPoints()
	if single then
		frame.cancel:Hide()
		frame.ok:SetPoint("BOTTOM", frame, "BOTTOM", 0, 18)
	else
		frame.cancel:Show()
		frame.ok:SetPoint("BOTTOMRIGHT", frame, "BOTTOM", -6, 18)
	end
end

-- opts: text, edit (bool), onAccept(value), single (only OK), width
function Prompt.Show(opts)
	frame = frame or build()
	local width = opts.width or 330
	frame:SetWidth(width)
	frame.text:SetWidth(width - 40)
	frame.text:SetText(opts.text or "")
	layoutButtons(opts.single)
	frame.onAccept = opts.onAccept
	frame.edit.copyText = nil
	frame.edit:SetMaxLetters(48)
	frame.edit:SetWidth(230)
	if opts.single then
		-- a notice: the height follows the text
		frame.edit:Hide()
		frame:SetHeight(math.max(120, (frame.text:GetStringHeight() or 40) + 92))
	elseif opts.edit then
		frame.edit:SetText("")
		frame.edit:Show()
		frame.edit:ClearAllPoints()
		frame.edit:SetPoint("TOP", frame.text, "BOTTOM", 0, -12)
		frame:SetHeight(150)
	else
		frame.edit:Hide()
		frame:SetHeight(120)
	end
	frame:Show()
end

-- 3.3.5a has no clipboard API: show the address selected in an edit box, the user presses Ctrl+C
function Prompt.ShowCopy(url, label)
	frame = frame or build()
	frame.text:SetText(label or L.url_copy)
	frame.onAccept = nil
	layoutButtons(false)
	frame.edit.copyText = nil
	frame.edit:SetMaxLetters(0)
	frame:SetWidth(430)
	frame.text:SetWidth(390)
	frame.edit:SetWidth(380)
	frame.edit:SetText(url)
	frame.edit.copyText = url
	frame.edit:Show()
	frame.edit:ClearAllPoints()
	frame.edit:SetPoint("TOP", frame.text, "BOTTOM", 0, -12)
	frame:SetHeight(150)
	frame:Show()
	frame.edit:SetFocus()
	frame.edit:HighlightText()
end

---------------------------------------------------------------- one-time notice about the Windows UTF-8 option
local delay
local function showCopyNotice()
	if ns.db.copyNoticeShown or not ns.FEATURE_COPY then
		return
	end
	ns.db.copyNoticeShown = true
	Prompt.Show({ text = L.copy_notice, single = true, width = 460 })
end
ns.On("DB_READY", function()
	if not ns.db.copyNoticeShown and ns.FEATURE_COPY then
		delay = 4 -- not in the middle of the loading screen
	end
end)
ns.On("SETTING_CHANGED", function(key, value)
	if key == "experimentalCopy" and value and not ns.db.copyNoticeShown then
		showCopyNotice()
	end
end)
local df = CreateFrame("Frame")
df:SetScript("OnUpdate", function(_, dt)
	if delay then
		delay = delay - dt
		if delay <= 0 then
			delay = nil
			showCopyNotice()
		end
	end
end)
