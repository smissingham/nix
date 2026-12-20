hl.on("hyprland.start", function()
	hl.exec_cmd("noctalia --daemon")
end)

hl.bind(hyperMod .. " + M", hl.dsp.exec_cmd(browser .. " --app=https://mail.proton.me"))
hl.bind(hyperMod .. " + P", hl.dsp.exec_cmd(browser .. " --app=https://pass.proton.me"))
hl.bind(hyperMod .. " + A", hl.dsp.exec_cmd(browser .. " --app=https://chatgpt.com"))
hl.bind(hyperMod .. " + S", hl.dsp.exec_cmd(termPop .. " -e wiremix"))
hl.bind(hyperMod .. " + B", hl.dsp.exec_cmd(termPop .. " -e bluetui"))
hl.bind(hyperMod .. " + R", hl.dsp.exec_cmd(termPop .. " -e btop"))
hl.bind(hyperMod .. " + O", hl.dsp.exec_cmd(termPop .. " -e opencode"))
hl.bind(hyperMod .. " + C", hl.dsp.exec_cmd(termPop .. " -e podman-tui"))
hl.bind(hyperMod .. " + Y", hl.dsp.exec_cmd(termPop .. " -e sm-yazi"))
hl.bind(hyperMod .. " + N", hl.dsp.exec_cmd(termPop .. " -e sesh connect Notes"))
hl.bind(hyperMod .. " + T", hl.dsp.exec_cmd(terminal))
hl.bind(hyperMod .. " + W", hl.dsp.exec_cmd(browser))
hl.bind(hyperMod .. " + L", hl.dsp.exec_cmd("hyprlock"))
hl.bind("code:192", hl.dsp.exec_cmd("hex dictation start"), { ignore_mods = true })
hl.bind("code:192", hl.dsp.exec_cmd("hex dictation stop"), { release = true, ignore_mods = true })
hl.bind(mod .. " + Space", hl.dsp.exec_cmd("noctalia msg panel-toggle launcher"))
hl.bind(altMod .. " + Space", hl.dsp.exec_cmd("noctalia msg panel-toggle launcher"))
hl.bind(altMod .. " + Backspace", hl.dsp.exec_cmd("noctalia msg settings-toggle"))
hl.bind(mod .. " + C", hl.dsp.exec_cmd("wtype -M ctrl -k c"))
hl.bind(mod .. " + V", hl.dsp.exec_cmd("wtype -M ctrl -M shift -k v"))
hl.bind(mod .. " + SHIFT + V", hl.dsp.exec_cmd("noctalia msg panel-open clipboard"))

hl.bind(mod .. " + Q", hl.dsp.window.close())
hl.bind(mod .. " + SHIFT + Q", hl.dsp.exit())
hl.bind(mod .. " + SHIFT + slash", hl.dsp.window.float({ toggle = true }))
hl.config({ dwindle = { preserve_split = true } })
hl.bind(mod .. " + grave", hl.dsp.layout("togglesplit"))
hl.bind(mod .. " + G", hl.dsp.group.toggle())
hl.bind(mod .. " + SHIFT + M", hl.dsp.window.fullscreen({ mode = 0 }))

hl.bind(mod .. " + H", hl.dsp.focus({ direction = "left" }))
hl.bind(mod .. " + J", hl.dsp.focus({ direction = "down" }))
hl.bind(mod .. " + K", hl.dsp.focus({ direction = "up" }))
hl.bind(mod .. " + L", hl.dsp.focus({ direction = "right" }))

hl.bind(mod .. " + SHIFT + H", hl.dsp.window.move({ direction = "left" }))
hl.bind(mod .. " + SHIFT + J", hl.dsp.window.move({ direction = "down" }))
hl.bind(mod .. " + SHIFT + K", hl.dsp.window.move({ direction = "up" }))
hl.bind(mod .. " + SHIFT + L", hl.dsp.window.move({ direction = "right" }))

local function active_tile()
	local window = hl.get_active_window()
	if
		window
		and not window.floating
		and window.layout
		and window.layout.name == "dwindle"
		and not window.workspace.has_fullscreen
	then
		return window
	end
end

local function join_with(direction, axis, forward)
	return function()
		local window = active_tile()
		if not window then
			return
		end

		-- At a workspace edge, a normal move could send the window to another monitor.
		for _, other in ipairs(window.workspace:get_windows()) do
			local beyond = forward and other.at[axis] >= window.at[axis] + window.size[axis]
				or not forward and other.at[axis] + other.size[axis] <= window.at[axis]
			if not other.floating and beyond then
				-- Dwindle moves past the neighbor. Rotate the new split and restore AeroSpace's order.
				hl.dispatch(hl.dsp.layout("preselect " .. direction))
				hl.dispatch(hl.dsp.window.move({ direction = direction }))
				hl.dispatch(hl.dsp.layout("togglesplit"))
				hl.dispatch(hl.dsp.layout("swapsplit"))
				return
			end
		end
	end
end

hl.bind(mod .. " + SHIFT + CTRL + H", join_with("left", "x", false))
hl.bind(mod .. " + SHIFT + CTRL + J", join_with("down", "y", true))
hl.bind(mod .. " + SHIFT + CTRL + K", join_with("up", "y", false))
hl.bind(mod .. " + SHIFT + CTRL + L", join_with("right", "x", true))

local function resize_focused(delta)
	return function()
		local window = active_tile()
		if not window then
			return
		end
		local tiled = 0
		for _, other in ipairs(window.workspace:get_windows()) do
			if not other.floating then
				tiled = tiled + 1
			end
		end
		if tiled < 2 then
			return
		end

		-- Dwindle doesn't expose the parent split. Read the opposite slot, then restore it before rendering.
		local at, size = window.at, window.size
		hl.dispatch(hl.dsp.layout("swapsplit"))
		local opposite, other_size = window.at, window.size
		hl.dispatch(hl.dsp.layout("swapsplit"))

		local axis = at.x == opposite.x and "y" or "x"
		if at[axis] == opposite[axis] then
			return
		end

		-- Dwindle's ratio is twice the first slot's share of the parent.
		local gaps = hl.get_config("general.gaps_in")
		local gap = axis == "x" and gaps.left + gaps.right or gaps.top + gaps.bottom
		local span = size[axis] + other_size[axis] + 2 * (gap + 2 * hl.get_config("general.border_size"))
		local change = at[axis] < opposite[axis] and delta or -delta
		hl.dispatch(hl.dsp.layout("splitratio " .. (2 * change / span)))
	end
end

hl.bind(mod .. " + SHIFT + equal", resize_focused(240))
hl.bind(mod .. " + SHIFT + minus", resize_focused(-240))
hl.bind(mod .. " + SHIFT + Return", hl.dsp.layout("orientationcycle"))

hl.bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))

for i = 1, 10 do
	local key = tostring(i % 10)
	local workspace = tostring(i)
	hl.bind(mod .. " + " .. key, hl.dsp.focus({ workspace = workspace }))
	hl.bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = workspace }))
end

hl.bind(mod .. " + mouse:272", hl.dsp.window.drag())
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize())

hl.bind(
	"XF86AudioRaiseVolume",
	hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+"),
	{ repeating = true, locked = true }
)
hl.bind(
	"XF86AudioLowerVolume",
	hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),
	{ repeating = true, locked = true }
)
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })
