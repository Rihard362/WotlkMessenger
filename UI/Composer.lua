local ADDON, ns = ...

local Util, L, Theme, Widgets = ns.Util, ns.L, ns.Theme, ns.Widgets
local C = {}
ns.Composer = C

local edit, send, bar

local function currentName()
	local key = ns.cdb.selected
	if ns.Data.IsArchive(key) then
		return nil
	end
	local c = ns.Data.Lookup(key)
	return c and c.name
end

local function sendTo(name, text)
	local key = ns.cdb.selected
	if ns.Data.IsChannel(key) then
		return ns.SendChannel(key, text)
	end
	return ns.Send(name, text)
end

local function updateState()
	if not edit then
		return
	end
	local has = Util.Trim(edit:GetText()) ~= "" and currentName() ~= nil
	if has then
		send:SetEnabledState(true)
	else
		send:SetEnabledState(false)
	end
end

local function doSend()
	local name = currentName()
	local text = edit:GetText()
	if not name or Util.Trim(text) == "" then
		return
	end
	if sendTo(name, text) then
		edit:AddHistoryLine(text)
		edit:SetText("")
		edit:SetFocus()
	end
	updateState()
end

-- force=true: explicit user action (click, /wm name); otherwise obeys the auto-focus setting
-- Focus is applied a couple of frames later: when the window is opened with a hotkey, the character of that
-- key arrives in the same input pass and would otherwise be typed into the freshly focused box.
local pendingFocus = 0
local focusDriver = CreateFrame("Frame")
focusDriver:SetScript("OnUpdate", function()
	if pendingFocus > 0 then
		pendingFocus = pendingFocus - 1
		if pendingFocus == 0 and edit and currentName() and ns.Window.frame:IsShown() and not ns.Window.inSettings then
			edit:SetFocus()
		end
	end
end)

function C.Focus(force)
	if edit and currentName() and ns.Window.frame:IsShown() and not ns.Window.inSettings then
		pendingFocus = 2
	end
end

-- "Nick, " at the start of the input (reply to a message in a group / guild chat)
function C.Reply(name)
	if not edit or not name or name == "" then
		return
	end
	name = name:match("^[^%-]+") or name
	local prefix = name .. ", "
	local text = edit:GetText() or ""
	if text:sub(1, #prefix) ~= prefix then
		edit:SetText(prefix .. text)
	end
	edit:SetFocus()
	edit:SetCursorPosition(#(edit:GetText() or ""))
end

function C.InsertLink(link)
	if edit and GetCurrentKeyBoardFocus() == edit then
		edit:Insert(link)
		return true
	end
	return false
end

local function build()
	local right = ns.Window.right

	send = Widgets.Button(right, {
		name = "WotlkMessengerSend", text = L.send, icon = Theme.MEDIA .. "send", kind = "accent", w = 96, h = 28,
		tip = L.send, tipAnchor = "ANCHOR_TOP",
		onClick = function()
			doSend()
		end,
	})
	send:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -8, 9)
	Theme.Bind(function(t)
		if t.style == "flat" then
			send.opts.text = nil
			send:SetWidth(40)
		else
			send.opts.text = L.send
			send:SetWidth(96)
		end
		send:Refresh()
	end)

	edit = Widgets.EditBox(right, { name = "WotlkMessengerInput", h = 28, maxLetters = 1000 })
	edit:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 8, 9)
	edit:SetPoint("RIGHT", send, "LEFT", -6, 0)
	edit:SetHistoryLines(30)
	edit:SetAltArrowKeyMode(false)
	edit:SetScript("OnEnterPressed", doSend)
	edit:SetScript("OnTextChanged", updateState)

	local ph = edit:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	ph:SetPoint("LEFT", edit, "LEFT", 8, 0)
	ph:SetText(L.placeholder)
	edit:SetScript("OnEditFocusGained", function()
		ph:Hide()
	end)
	edit:SetScript("OnEditFocusLost", function(self)
		if self:GetText() == "" then
			ph:Show()
		end
	end)
	edit:HookScript("OnTextChanged", function(self, userInput)
		local text = self:GetText()
		if text ~= "" then
			ph:Hide()
			local key = ns.cdb.selected
			if userInput ~= false and ns.Comm and key and not ns.Data.IsChannel(key) and not ns.Data.IsArchive(key) and text:sub(1, 1) ~= "/" then
				local c = ns.Data.Lookup(key)
				if c and c.name then
					ns.Comm.Typing(c.name)
				end
			end
		end
	end)

	-- archived chat: no input, only "Restore" / "Close"
	bar = CreateFrame("Frame", nil, right)
	bar:SetHeight(28)
	bar:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 8, 9)
	bar:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -8, 9)
	bar.close = Widgets.Button(bar, {
		text = L.btn_close_arc, w = 90, h = 28,
		onClick = function()
			ns.Window.CloseArchive(true)
		end,
	})
	bar.close:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
	bar.restore = Widgets.Button(bar, {
		text = L.btn_restore, w = 120, h = 28, kind = "accent",
		onClick = function()
			local key = ns.cdb.selected
			if ns.Data.IsArchive(key) and ns.Archive.RestoreView(key) then
				ns.Window.CloseArchive(true)
			end
		end,
	})
	bar.restore:SetPoint("RIGHT", bar.close, "LEFT", -6, 0)
	bar.text = ns.Theme.Text(bar, "ARTWORK")
	bar.text:SetPoint("LEFT", bar, "LEFT", 4, 0)
	bar.text:SetPoint("RIGHT", bar.restore, "LEFT", -8, 0)
	bar.text:SetJustifyH("LEFT")
	bar.text:SetText(L.arc_view_ro)
	Theme.Bind(function(t)
		bar.text:SetFont(t.font, 12, "")
		bar.text:SetTextColor(t.c.muted[1], t.c.muted[2], t.c.muted[3])
	end)
	bar:Hide()

	updateState()
	C.UpdateMode()
end

function C.UpdateMode()
	if not bar then
		return
	end
	if ns.Data.IsArchive(ns.cdb.selected) then
		edit:ClearFocus()
		edit:Hide()
		send:Hide()
		bar:Show()
	else
		bar:Hide()
		edit:Show()
		send:Show()
	end
end

ns.On("SELECTION_CHANGED", function() C.UpdateMode() end)
ns.On("WINDOW_SHOWN", function() C.UpdateMode() end)
ns.On("WINDOW_BUILT", build)
ns.On("SELECTION_CHANGED", function()
	updateState()
	C.Focus(true)
end)

-- Blizzard code (quest log, achievements, ...) only inserts links when a chat edit box is "active";
-- while our input box has the keyboard focus we report it as the active one, otherwise
-- shift+click on a quest would untrack it instead of linking it.
if ChatEdit_GetActiveWindow then
	local origActive = ChatEdit_GetActiveWindow
	ChatEdit_GetActiveWindow = function(...)
		local res = origActive(...)
		if res then
			return res
		end
		if edit and edit:IsVisible() and GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() == edit then
			return edit
		end
		return nil
	end
end

-- shift+click on items/spells/quests anywhere in the UI: insert into our input box when it is focused
if ChatEdit_InsertLink then
	local orig = ChatEdit_InsertLink
	ChatEdit_InsertLink = function(text, ...)
		if text and C.InsertLink(text) then
			return true
		end
		return orig(text, ...)
	end
end
ns.On("WINDOW_SHOWN", function()
	C.Focus(true)
end)
ns.On("CONTACT_REMOVED", updateState)
