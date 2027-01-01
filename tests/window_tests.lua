local groups = {
  [1] = "0::/app.slice/app-Hyprland-omachine\\x2drun-1a2b.scope\n",
  [2] = "0::/app.slice/app-Hyprland-steam-e9daac70.scope\n",
  [3] = "0::/app.slice/app-Hyprland-omachine\\x2dtool\\x2dzen-3c4d.scope\n",
  [4] = "0::/app.slice/app-Hyprland-discord-5e6f.scope\n",
  [5] = "0::/app.slice/app-steam@autostart.service\n",
}
local real_open = io.open
io.open = function(path, mode)
  if path == "/proc/5/environ" then
    return { read = function() return "HOME=/x\0SteamAppId=42\0" end, close = function() end }
  end
  local pid = path:match("^/proc/(%d+)/cgroup$")
  if not pid then return real_open(path, mode) end
  local text = groups[tonumber(pid)]
  return text and { read = function() return text end, close = function() end }
end

local special, submap, moved, handlers, desktop = nil, "", nil, {}, {}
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
    elseif action[1] == "submap" then
      submap = action[2] == "reset" and "" or action[2]
    elseif action[1] == "toggle_special" then
      special = not special and { name = "special:scratchpad" } or nil
    end
  end,
  get_windows = function() return desktop end,
  get_current_submap = function() return submap end,
  exec_cmd = function() end,
  on = function(name, handler) handlers[name] = handler; return {} end,
  define_submap = function() end,
  get_active_special_workspace = function() return special end,
  get_active_workspace = function() return { name = "omachine", id = -1337 } end,
  get_active_window = function() return {} end,
}
omachine = nil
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

local HOME, TOOLS = "name:omachine", "special:scratchpad"
check("Heroic game with tools open", true, { class = "game.exe", pid = 1 }, HOME)
check("native Steam game with tools open", true, { class = "norland", pid = 2 }, HOME)
check("Steam started with the session", true, { class = "norland", pid = 5 }, HOME)
check("Proton game with an unknown process", true, { class = "steam_app_292030", pid = -1 }, HOME)
check("Steam's own window", true, { class = "steam", pid = 2 }, nil)
check("tool with tools open", true, { class = "zen", pid = 3 }, nil)
check("window of an app brought to the tools", true, { class = "discord", pid = 4 }, nil)
check("game with tools closed", false, { class = "norland", pid = 2 }, nil)
check("slow tool with tools closed", false, { class = "zen", pid = 3 }, TOOLS)

omachine.expect("discord")
check("slow app that left its group", false, { class = "discord", pid = 4, address = "0xd" }, TOOLS)
check("only its first window is claimed", false, { class = "other", pid = 4, address = "0xe" }, nil)

local function place(address)
  return ("\n" .. omachine.windows() .. "\n"):match("\n" .. address .. "\t([^\n]*)\n")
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
omachine.bring({ "0xd" })
expect("brought", place("0xd"), "open\tdiscord\tdiscord")
omachine.minimize({ "0xd", "0xc" })
expect("minimized", place("0xd"), "minimized\tdiscord\tdiscord")
omachine.bring({ "0xd" })
omachine.minimize({ "0xd" })
omachine.leave()
expect("back to its workspace", discord.workspace.name, 2)
expect("minimized tool stays reachable", cliamp.workspace.name, TOOLS)
check("outside console mode", true, { class = "norland", pid = 2 }, nil)

desktop = { { address = "0xf", class = "a\tb\n'})evil()--\topen\tfoot\tfoot\r", pid = 4, focus_history_id = 0 } }
expect("a class can't forge other windows", omachine.windows(), "0xf\telsewhere\ta b '})evil()-- open foot foot \t")

desktop = { discord, cliamp }
omachine.close({ "0xc" })
expect("only the chosen window closes", #desktop == 1 and desktop[1].address, "0xd")

local GROUP = "group:app-Hyprland-omachine\\x2drun-1a2b.scope"
local function at(name) return { name = name, id = name } end
local heroic = { address = "0x11", class = "steam_app_0", pid = 1, focus_history_id = 1, workspace = at("omachine") }
local proton = { address = "0x12", class = "steam_app_7", pid = 2, focus_history_id = 0, workspace = at("omachine") }
local native = { address = "0x13", class = "norland", pid = 5, focus_history_id = 2, workspace = at("omachine") }
local browser = { address = "0x14", class = "zen", pid = 4, focus_history_id = 3, workspace = at("omachine") }
desktop = { heroic, proton, native, browser }
omachine.set_aside()
expect("each game waits in its own workspace", heroic.workspace.name ~= proton.workspace.name and proton.workspace.name, "name:omachine-steam-7")
expect("other windows stay", browser.workspace.name, "omachine")
expect("one window is shown", omachine.show_game(GROUP), 1)
expect("in the launcher's workspace", heroic.workspace.name, "name:omachine")
heroic.workspace = at("omachine")
expect("a native game is known by its variables", omachine.show_game("steam:42"), 1)
expect("and the one before is set aside", heroic.workspace.name:match("^name:omachine%-group") ~= nil, true)
expect("a game that isn't there", omachine.show_game("steam:8"), 0)
expect("closing a game", omachine.close_game("steam:7"), 1)
expect("closes only that one", #desktop, 3)

get_active_workspace, hl.get_active_workspace = hl.get_active_workspace, function() return { name = "3", id = 3 } end
omachine.active = false
omachine.enter()
heroic.workspace, native.workspace = at("omachine"), at("omachine-steam-42")
omachine.leave()
expect("open games go to the desktop", heroic.workspace.name == 3 and native.workspace.name, 3)
hl.get_active_workspace = get_active_workspace

-- Reloading Hyprland forgets everything but the submap, which is left without keys.
local function reload() omachine = nil; return dofile(arg[1]) end
special, desktop = { name = TOOLS }, {}
omachine.enter()
reload().tools()
expect("tools close after a reload", special, nil)
expect("the keys are back after a reload", omachine.active, true)
reload().leave()
expect("the desktop's keys are back after a reload", submap, "")
omachine.enter()
desktop = { heroic }
heroic.workspace = at("omachine")
reload().leave()
expect("open games go to the desktop after a reload", heroic.workspace.name, 1)
omachine.enter()
heroic.workspace = at("omachine")
reload().enter()
omachine.leave()
expect("also when Omachine was open", heroic.workspace.name, 1)

if not failed then print("all good") end
os.exit(failed and 1 or 0)
