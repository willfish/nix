local M = {}

local function find_wayland_display()
	local runtime_dir = vim.env.XDG_RUNTIME_DIR
	if not runtime_dir or runtime_dir == "" then
		runtime_dir = "/run/user/" .. vim.uv.getuid()
	end
	local env_display = vim.env.WAYLAND_DISPLAY
	if env_display and env_display ~= "" then
		local path = env_display:sub(1, 1) == "/" and env_display or (runtime_dir .. "/" .. env_display)
		local stat = vim.uv.fs_stat(path)
		if stat and stat.type == "socket" then
			return env_display, runtime_dir
		end
	end
	local fd = vim.uv.fs_scandir(runtime_dir)
	if not fd then
		return nil, nil
	end
	local candidates = {}
	while true do
		local name = vim.uv.fs_scandir_next(fd)
		if not name then
			break
		end
		if name:match("^wayland%-%d+$") then
			local stat = vim.uv.fs_stat(runtime_dir .. "/" .. name)
			if stat and stat.type == "socket" then
				table.insert(candidates, { name = name, mtime = stat.mtime.sec })
			end
		end
	end
	table.sort(candidates, function(a, b)
		if a.mtime ~= b.mtime then
			return a.mtime > b.mtime
		end
		return a.name < b.name
	end)
	if candidates[1] then
		return candidates[1].name, runtime_dir
	end
	return nil, nil
end

function M.setup()
	local in_herdr = vim.env.HC_TERMINAL_ID ~= nil and vim.env.HC_TERMINAL_ID ~= ""
	local in_ssh = (vim.env.SSH_TTY ~= nil and vim.env.SSH_TTY ~= "")
		or (vim.env.SSH_CONNECTION ~= nil and vim.env.SSH_CONNECTION ~= "")
	local has_display = (vim.env.WAYLAND_DISPLAY ~= nil and vim.env.WAYLAND_DISPLAY ~= "")
		or (vim.env.DISPLAY ~= nil and vim.env.DISPLAY ~= "")
	if not in_herdr and not in_ssh and (vim.fn.has("mac") == 1 or has_display) then
		return
	end

	local osc52 = require("vim.ui.clipboard.osc52")
	local has_wl_copy = not in_ssh and vim.fn.executable("wl-copy") == 1
	local has_wl_paste = not in_ssh and vim.fn.executable("wl-paste") == 1
	local cache = {}

	local function make_copy(reg)
		local osc52_copy = osc52.copy(reg)
		local wl_cmd = reg == "+" and { "wl-copy", "--type", "text/plain" }
			or { "wl-copy", "--primary", "--type", "text/plain" }
		return function(lines, regtype)
			cache[reg] = { lines, regtype }
			osc52_copy(lines)
			if has_wl_copy then
				local wd, runtime_dir = find_wayland_display()
				if wd then
					pcall(function()
						vim.system(wl_cmd, {
							env = { WAYLAND_DISPLAY = wd, XDG_RUNTIME_DIR = runtime_dir },
							stdin = table.concat(lines, "\n"),
							stdout = false,
							stderr = false,
							detach = true,
						}):wait(1000)
					end)
				end
			end
		end
	end

	local function make_paste(reg)
		local wl_cmd = reg == "+" and { "wl-paste", "--no-newline" } or { "wl-paste", "--no-newline", "--primary" }
		return function()
			if has_wl_paste then
				local wd, runtime_dir = find_wayland_display()
				if wd then
					local ok, res = pcall(function()
						return vim.system(wl_cmd, {
							env = { WAYLAND_DISPLAY = wd, XDG_RUNTIME_DIR = runtime_dir },
							text = true,
						}):wait(1000)
					end)
					if ok and res and res.code == 0 and res.stdout ~= nil then
						return vim.split(res.stdout, "\n", { plain = true })
					end
				end
			end
			return cache[reg] or { {}, "v" }
		end
	end

	-- Herdr tabs restored before Hyprland starts (and remote/SSH sessions) have
	-- no WAYLAND_DISPLAY or DISPLAY, and Herdr blocks OSC 52 reads ('?').
	-- Write via OSC 52 (plus local wl-copy when a Wayland socket is reachable)
	-- and read from local wl-paste when available, falling back to the last
	-- in-session yank without blocking.
	vim.g.clipboard = {
		name = (has_wl_copy and has_wl_paste) and "OSC 52 + Wayland" or "OSC 52",
		copy = {
			["+"] = make_copy("+"),
			["*"] = make_copy("*"),
		},
		paste = {
			["+"] = make_paste("+"),
			["*"] = make_paste("*"),
		},
		cache_enabled = 0,
	}
end

return M
