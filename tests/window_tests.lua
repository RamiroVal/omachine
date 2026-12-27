local groups = {
  [1] = "0::/app.slice/app-Hyprland-omalauncher\\x2drun-1a2b.scope\n",
  [2] = "0::/app.slice/app-Hyprland-steam-e9daac70.scope\n",
  [3] = "0::/app.slice/app-Hyprland-omalauncher\\x2dtool\\x2dzen-3c4d.scope\n",
  [4] = "0::/app.slice/app-Hyprland-discord-5e6f.scope\n",
  [5] = "0::/app.slice/app-steam@autostart.service\n",
}
local real_open = io.open
io.open = function(path, mode)
  local pid = path:match("^/proc/(%d+)/cgroup$")
  if not pid then return real_open(path, mode) end
  local text = groups[tonumber(pid)]
  return text and { read = function() return text end, close = function() end }
end

local special, moved, handlers, desktop = nil, nil, {}, {}
local function dispatchers()
  return setmetatable({}, { __index = function(self, key)
    local child = setmetatable({}, { __index = dispatchers(), __call = function(_, argument) return { key, argument } end })
    rawset(self, key, child)
    return child
  end })
end
hl = {
  dsp = dispatchers(),
  dispatch = function(action)
    if action[1] == "move" then
      moved = action[2].workspace
      if action[2].window.workspace then action[2].window.workspace = { name = moved, id = moved } end
    elseif action[1] == "close" then
      for i, window in ipairs(desktop) do
        if window == action[2].window then table.remove(desktop, i) break end
      end
    elseif action[1] == "toggle_special" then
      special = not special and { name = "special:scratchpad" } or nil
    end
  end,
  get_windows = function() return desktop end,
  get_current_submap = function() return "" end,
  on = function(name, handler) handlers[name] = handler; return {} end,
  define_submap = function() end,
  get_active_special_workspace = function() return special end,
  get_active_workspace = function() return { name = "omalauncher", id = -1337 } end,
  get_active_window = function() return {} end,
}
omalauncher = nil
dofile(arg[1]).enter()

local failed = false
local function check(name, tools, window, expected)
  special, moved = tools and { name = "special:scratchpad" } or nil, nil
  window.address = window.address or "0x1"
  handlers["window.open_early"](window)
  if moved ~= expected then
    print(("FAIL %s: moved to %s, expected %s"):format(name, moved, expected))
    failed = true
  end
end

local HOME, TOOLS = "name:omalauncher", "special:scratchpad"
check("Heroic game with tools open", true, { class = "game.exe", pid = 1 }, HOME)
check("native Steam game with tools open", true, { class = "norland", pid = 2 }, HOME)
check("Steam started with the session", true, { class = "norland", pid = 5 }, HOME)
check("Proton game with an unknown process", true, { class = "steam_app_292030", pid = -1 }, HOME)
check("Steam's own window", true, { class = "steam", pid = 2 }, nil)
check("tool with tools open", true, { class = "zen", pid = 3 }, nil)
check("window of an app brought to the tools", true, { class = "discord", pid = 4 }, nil)
check("game with tools closed", false, { class = "norland", pid = 2 }, nil)
check("slow tool with tools closed", false, { class = "zen", pid = 3 }, TOOLS)

omalauncher.expect("discord")
check("slow app that left its group", false, { class = "discord", pid = 4, address = "0xd" }, TOOLS)
check("only its first window is claimed", false, { class = "other", pid = 4, address = "0xe" }, nil)

local function place(address)
  return ("\n" .. omalauncher.windows() .. "\n"):match("\n" .. address .. "\t([^\n]*)\n")
end
local function expect(name, got, wanted)
  if got ~= wanted then print(("FAIL %s: %s, expected %s"):format(name, got, wanted)); failed = true end
end
local discord = { address = "0xd", class = "discord", pid = 4, focus_history_id = 1, workspace = { name = "2", id = 2 } }
local cliamp = { address = "0xc", class = "foot", pid = 3, focus_history_id = 0, workspace = { name = TOOLS, id = -99 } }
desktop = { discord, cliamp }
special = { name = TOOLS }
expect("app by claim", place("0xd"), "elsewhere\tdiscord\tdiscord")
expect("terminal app by group", place("0xc"), "open\tfoot\tzen")
omalauncher.bring({ "0xd" })
expect("brought", place("0xd"), "open\tdiscord\tdiscord")
omalauncher.minimize({ "0xd", "0xc" })
expect("minimized", place("0xd"), "minimized\tdiscord\tdiscord")
omalauncher.bring({ "0xd" })
omalauncher.minimize({ "0xd" })
omalauncher.leave()
expect("back to its workspace", discord.workspace.name, 2)
expect("minimized tool stays reachable", cliamp.workspace.name, TOOLS)
check("outside console mode", true, { class = "norland", pid = 2 }, nil)

desktop = { { address = "0xf", class = "a\tb\n'})evil()--\topen\tfoot\tfoot\r", pid = 4, focus_history_id = 0 } }
expect("a class can't forge other windows", omalauncher.windows(), "0xf\telsewhere\ta b '})evil()-- open foot foot \t")

desktop = { discord, cliamp }
omalauncher.close({ "0xc" })
expect("only the chosen window closes", #desktop == 1 and desktop[1].address, "0xd")

if not failed then print("all good") end
os.exit(failed and 1 or 0)
