local ADDON, ns = ...

-- 3.3.5a only makes hyperlinks clickable on SimpleHTML / ScrollingMessageFrame.
-- Message bubbles are plain FontStrings, so the text layout is simulated
-- (greedy word wrap with real glyph widths) to find the link under the cursor.
local Links = {}
ns.Links = Links

local floor = math.floor
local MAX_TEXT = 6000

---------------------------------------------------------------- glyph widths
local probe
local function getProbe()
	if not probe then
		local holder = CreateFrame("Frame", nil, UIParent)
		holder:SetSize(1, 1)
		holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
		holder:SetAlpha(0)
		probe = ns.Theme.Text(holder, "OVERLAY")
		probe:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 0)
	end
	return probe
end

local widthCache = {}
local function glyphWidth(font, size, flags, ch)
	local fk = tostring(font) .. "|" .. tostring(size) .. "|" .. tostring(flags)
	local per = widthCache[fk]
	if not per then
		per = {}
		widthCache[fk] = per
	end
	local w = per[ch]
	if w then
		return w
	end
	local p = getProbe()
	p:SetFont(font, size, flags or "")
	if ch == " " then
		p:SetText(". .")
		w = p:GetStringWidth()
		p:SetText("..")
		w = w - p:GetStringWidth()
	else
		p:SetText(ch)
		w = p:GetStringWidth()
	end
	w = w or 0
	per[ch] = w
	return w
end

---------------------------------------------------------------- parsing / layout
local function parse(text, size)
	local chars, links = {}, {}
	local i, n = 1, #text
	local current
	while i <= n do
		local c = text:sub(i, i)
		if c == "|" then
			local nx = text:sub(i + 1, i + 1)
			if nx == "c" then
				i = i + 10
			elseif nx == "r" then
				i = i + 2
			elseif nx == "H" then
				local j = text:find("|h", i + 2, true)
				if not j then
					break
				end
				links[#links + 1] = { data = text:sub(i + 2, j - 1), text = "" }
				current = #links
				i = j + 2
			elseif nx == "h" then
				current = nil
				i = i + 2
			elseif nx == "T" then
				local j = text:find("|t", i + 2, true)
				if not j then
					break
				end
				chars[#chars + 1] = { c = "\1", w = size, link = current }
				i = j + 2
			elseif nx == "n" then
				chars[#chars + 1] = { c = "\n", link = current }
				i = i + 2
			elseif nx == "|" then
				chars[#chars + 1] = { c = "|", link = current }
				i = i + 2
			else
				i = i + 1
			end
		else
			local b = c:byte()
			local len = 1
			if b >= 240 then
				len = 4
			elseif b >= 224 then
				len = 3
			elseif b >= 192 then
				len = 2
			end
			local ch = text:sub(i, i + len - 1)
			chars[#chars + 1] = { c = ch, link = current }
			if current then
				links[current].text = links[current].text .. ch
			end
			i = i + len
		end
	end
	return chars, links
end

local function layout(region, text)
	local font, size, flags = region:GetFont()
	if not font then
		return nil
	end
	local wrapW = region:GetWidth() or 0
	local key = text .. "\0" .. tostring(font) .. tostring(size) .. tostring(flags) .. tostring(floor(wrapW))
	local cached = region._wmLayout
	if cached and cached.key == key then
		return cached
	end
	local chars, links = parse(text, size)
	local function wOf(ch)
		return ch.w or glyphWidth(font, size, flags, ch.c)
	end
	local lines, line = {}, { width = 0 }
	local function newLine()
		lines[#lines + 1] = line
		line = { width = 0 }
	end
	local function place(ch, w)
		ch.x0 = line.width
		line.width = line.width + w
		ch.x1 = line.width
		line[#line + 1] = ch
	end
	local unlimited = wrapW <= 0
	wrapW = wrapW + 3 + wrapW * 0.01 -- glyph-sum rounding tolerance
	local spaceW = glyphWidth(font, size, flags, " ")
	local i, n = 1, #chars
	while i <= n do
		local ch = chars[i]
		if ch.c == "\n" then
			newLine()
			i = i + 1
		elseif ch.c == " " then
			if line.width > 0 then
				place(ch, spaceW)
			end
			i = i + 1
		else
			local j, wordW = i, 0
			while j <= n and chars[j].c ~= " " and chars[j].c ~= "\n" do
				wordW = wordW + wOf(chars[j])
				j = j + 1
			end
			if not unlimited and line.width > 0 and line.width + wordW > wrapW then
				while #line > 0 and line[#line].c == " " do
					line.width = line[#line].x0
					line[#line] = nil
				end
				newLine()
			end
			if not unlimited and wordW > wrapW then
				for k = i, j - 1 do
					local w = wOf(chars[k])
					if line.width > 0 and line.width + w > wrapW then
						newLine()
					end
					place(chars[k], w)
				end
			else
				for k = i, j - 1 do
					place(chars[k], wOf(chars[k]))
				end
			end
			i = j
		end
	end
	if #line > 0 or #lines == 0 then
		newLine()
	end
	cached = { key = key, lines = lines, links = links, size = size }
	region._wmLayout = cached
	return cached
end

-- returns linkData, linkText under the cursor, or nil
function Links.AtCursor(region)
	local text = region:GetText()
	if type(text) ~= "string" or #text > MAX_TEXT or not text:find("|H", 1, true) then
		return nil
	end
	local l, t = region:GetLeft(), region:GetTop()
	if not l or not t then
		return nil
	end
	local cx, cy = GetCursorPosition()
	local scale = region:GetParent():GetEffectiveScale()
	if not scale or scale <= 0 then
		scale = 1
	end
	local lay = layout(region, text)
	if not lay or #lay.lines == 0 then
		return nil
	end
	local x = cx / scale - l
	local y = t - cy / scale
	local textH = region:GetStringHeight() or 0
	local count = #lay.lines
	local lineH = textH > 0 and textH / count or lay.size
	local idx = floor(y / lineH) + 1
	if idx < 1 or idx > count then
		return nil
	end
	local line = lay.lines[idx]
	local just = region:GetJustifyH()
	local w = region:GetWidth() or 0
	if w > 0 then
		if just == "CENTER" then
			x = x - (w - line.width) / 2
		elseif just == "RIGHT" then
			x = x - (w - line.width)
		end
	end
	for k = 1, #line do
		local ch = line[k]
		if ch.link and x >= ch.x0 and x < ch.x1 then
			local lk = lay.links[ch.link]
			return lk.data, lk.text
		end
	end
	return nil
end

---------------------------------------------------------------- behaviour
-- "trade" is deliberately absent: GameTooltip:SetHyperlink opens the profession window for it
local TOOLTIP_TYPES = { item = true, spell = true, quest = true, achievement = true, enchant = true, talent = true, glyph = true, unit = true }

local function showTip(owner, data)
	if data:sub(1, 4) == "url:" then
		GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
		GameTooltip:AddLine(data:sub(5), 0.35, 0.66, 1, true)
		GameTooltip:AddLine(ns.L.url_tip, 0.8, 0.8, 0.8)
		GameTooltip:Show()
		return
	end
	local kind = data:match("^(%a+):")
	if kind and TOOLTIP_TYPES[kind] then
		GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
		GameTooltip:SetHyperlink(data)
		GameTooltip:Show()
	end
end

local hoverFrame, hoverData
local driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", function()
	local fr = hoverFrame
	if not fr then
		return
	end
	local data = Links.AtCursor(fr.text)
	if data ~= hoverData then
		if hoverData then
			GameTooltip:Hide()
		end
		hoverData = data
		if data then
			showTip(fr, data)
		end
	end
end)

local function stopHover(fr)
	if hoverFrame == fr then
		if hoverData then
			GameTooltip:Hide()
		end
		hoverFrame, hoverData = nil, nil
		driver:Hide()
	end
end

-- colours of the link kinds that have no item quality
local LINK_COLOR = {
	quest = "ffffff00", spell = "ff71d5ff", achievement = "ffffff00", talent = "ff4e96f7",
	enchant = "ffffd000", trade = "ffffd000", glyph = "ff66bbff",
}
function Links.FullLink(data, text)
	if type(data) ~= "string" or not text then return nil end
	local kind = data:match("^(%a+):")
	if kind == "item" and GetItemInfo then
		local _, link = GetItemInfo(data)
		if link then return link end
	end
	local color = LINK_COLOR[kind] or "ffffffff"
	return "|c" .. color .. "|H" .. data .. "|h" .. text .. "|h|r"
end

-- Click on a link: player links open our conversation, everything else goes to the default handler.
function Links.Activate(data, text, button)
	if data:sub(1, 4) == "url:" then
		if ns.FEATURE_COPY and ns.Prompt and ns.Prompt.ShowCopy then
			ns.Prompt.ShowCopy(data:sub(5))
		end
		return
	end
	local kind, name = data:match("^(%a+):([^:]+)")
	if kind == "player" and name then
		if ns.OpenConversation then
			ns.OpenConversation(name)
		end
		return
	end
	-- the default handlers (Ctrl-click preview, Shift-click into the chat box, tooltips) expect the
	-- whole coloured hyperlink, not just the "[name]" label
	local full = Links.FullLink(data, text)
	if IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink and full then
		-- shift-click: put the link into the composer if it has focus
		if ns.Composer and ns.Composer.InsertLink and ns.Composer.InsertLink(full) then
			return
		end
	end
	if SetItemRef then
		SetItemRef(data, full or text or "", button or "LeftButton")
	end
end

-- right-click on a player: standard player menu
local menuName, menuAt
local function baseName(n)
	return (tostring(n or ""):match("^[^%-]+") or ""):lower()
end

-- "Whisper" from a menu opened on our bubble goes to the messenger, not the default chat
if ChatFrame_SendTell then
	local orig = ChatFrame_SendTell
	ChatFrame_SendTell = function(name, ...)
		-- "Whisper" from any game menu (unit frame, chat name, friends list) or from our own bubble menu
		-- opens the conversation in the messenger instead of the default chat input
		local fromBubble = menuName and GetTime and (GetTime() - menuAt) < 60 and baseName(name) == menuName
		if (fromBubble or (ns.ready and ns.db and ns.db.menuWhisper ~= false))
			and type(name) == "string" and name ~= "" and ns.Window and ns.Window.frame and ns.OpenConversation then
			menuName = nil
			ns.OpenConversation(name, true)
			return
		end
		return orig(name, ...)
	end
end

function Links.PlayerMenu(name)
	if not name or name == "" then
		return
	end
	menuName, menuAt = baseName(name), GetTime and GetTime() or 0
	if FriendsFrame_ShowDropdown then
		if pcall(FriendsFrame_ShowDropdown, name, 1) then
			return
		end
	end
	if SetItemRef then
		pcall(SetItemRef, "player:" .. name, "|Hplayer:" .. name .. "|h[" .. name .. "]|h", "RightButton")
	end
end

-- frame: bubble frame, frame.text: the FontString, who: sender name (right-click -> player menu)
function Links.Attach(frame, who)
	local fs = frame.text
	local text = fs:GetText() or ""
	local has = text:find("|H", 1, true) ~= nil
	frame.who = who
	-- always mouse-enabled: the bubble also reports hovering (copy / reply buttons)
	frame:EnableMouse(true)
	frame:SetScript("OnEnter", function(self)
		if has then
			hoverFrame, hoverData = self, nil
			driver:Show()
		end
		if self.onHover then
			self.onHover(self, true)
		end
	end)
	frame:SetScript("OnLeave", function(self)
		if has then
			stopHover(self)
		end
		if self.onHover then
			self.onHover(self, false)
		end
	end)
	frame:SetScript("OnMouseUp", function(self, button)
		local data, t
		if has then
			data, t = Links.AtCursor(self.text)
		end
		if data then
			if button == "RightButton" and self.who and data:match("^player:") then
				Links.PlayerMenu(self.who)
			else
				Links.Activate(data, t, button)
			end
		elseif button == "RightButton" and self.who then
			Links.PlayerMenu(self.who)
		end
	end)
end
