local ADDON, ns = ...

local L, Util = ns.L, ns.Util

function ns.SlashHandler(msg)
	msg = Util.Trim(msg or "")
	local cmd, rest = msg:match("^(%S+)%s*(.-)$")
	local lower = cmd and cmd:lower()
	if not cmd then
		ns.Window.Toggle()
	elseif lower == "help" or lower == "?" then
		ns.Print(L.slash_help)
	elseif lower == "hide" then
		ns.Set("hideFromChat", not ns.db.hideFromChat)
		if ns.Settings then
			ns.Settings.SyncPage()
		end
		ns.Print(ns.db.hideFromChat and L.hidden_on or L.hidden_off)
	elseif lower == "chandebug" then
		ns.chanDebug = not ns.chanDebug
		ns.Print("chandebug: " .. (ns.chanDebug and "on" or "off"))
		if ns.chanDebug then
			local list = { GetChannelList() }
			for i = 1, #list, 2 do
				ns.Print(("channel %s = %s"):format(tostring(list[i]), tostring(list[i + 1])))
			end
		end
	elseif lower == "reset" then
		ns.Window.ResetPosition()
		ns.Icon.ResetPosition()
		ns.Print(L.reset_done)
	else
		ns.OpenConversation(cmd)
		if rest ~= "" then
			ns.Send(cmd, rest)
		end
	end
end

SLASH_WOTLKMESSENGER1 = "/wm"
SLASH_WOTLKMESSENGER2 = "/wotlkm"
SLASH_WOTLKMESSENGER3 = "/wotlkmessenger"
SlashCmdList["WOTLKMESSENGER"] = function(msg)
	if not ns.ready then
		return
	end
	ns.SlashHandler(msg)
end

function WotlkMessenger_Toggle()
	if ns.ready then
		ns.Window.Toggle()
	end
end
