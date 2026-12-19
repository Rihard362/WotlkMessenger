local ADDON, ns = ...

-- Runtime behaviour driven by settings: auto-open, chat notices, taskbar flash,
-- hiding in combat, clearing history on logout.
local Data, L = ns.Data, ns.L

local function windowShown()
	return ns.Window and ns.Window.frame and ns.Window.frame:IsShown()
end

local function inCombat()
	return InCombatLockdown and InCombatLockdown()
end

ns.On("MESSAGE", function(key, entry, c)
	if not ns.ready or not c then
		return
	end
	-- channel tabs (group / guild) are silent: no sound, taskbar flash, chat notice or auto-open
	if Data.IsChannel(key) then
		return
	end
	if entry.d == "in" then
		if ns.db.chatNotice and ns.db.hideFromChat and not windowShown() then
			ns.Print(string.format(L.notice_new, c.name, c.preview or ""))
		end
		if ns.db.flashTaskbar and FlashClientIcon then
			FlashClientIcon()
		end
		if ns.db.autoOpenIncoming and not windowShown() and not (ns.db.hideInCombat and inCombat()) then
			ns.OpenConversation(c.name, false)
		end
	elseif entry.d == "out" then
		if ns.db.autoOpenOutgoing and not windowShown() and not (ns.db.hideInCombat and inCombat()) then
			ns.OpenConversation(c.name, false)
		end
	end
end)

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_REGEN_DISABLED")
f:RegisterEvent("PLAYER_LOGOUT")
f:SetScript("OnEvent", function(_, event)
	if not ns.ready then
		return
	end
	if event == "PLAYER_REGEN_DISABLED" then
		if ns.db.hideInCombat and windowShown() then
			ns.Window.Hide()
		end
	elseif event == "PLAYER_LOGOUT" then
		if ns.db.clearOnLogout then
			for k in pairs(ns.cdb.contacts) do
				ns.cdb.contacts[k] = nil
			end
			for k in pairs(ns.cdb.history) do
				ns.cdb.history[k] = nil
			end
			ns.cdb.selected = nil
		end
	end
end)

---------------------------------------------------------------- big history notice
-- The whole history is stored, so the saved file can grow. Past a size the addon only *tells* the player;
-- it never deletes anything, cleaning up is entirely up to them.
local WARN_BYTES = 3 * 1024 * 1024
local checked = false

local function checkSize(again)
	if again == true then
		checked = false
	end
	if checked or not ns.ready then
		return
	end
	checked = true
	local total, messages = 0, 0
	for key, h in pairs(ns.cdb.history) do
		messages = messages + #h
		for i = 1, #h do
			total = total + #(h[i].m or "") + 40
		end
	end
	if total < math.max(WARN_BYTES, ns.cdb.sizeWarnAt or 0) then
		return
	end
	-- say it once, then again only after the history has grown by another half
	ns.cdb.sizeWarnAt = math.floor(total * 1.5)
	ns.Print(string.format(L.size_warn, string.format("%.1f", total / 1048576), messages))
end

ns.On("WINDOW_SHOWN", function() checkSize() end)
ns.checkHistorySize = checkSize
