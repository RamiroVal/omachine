
local M = omachine or {}
M.moved = M.moved or {}
M.owners = M.owners or {}
omachine = M

local TOOLS = "special:scratchpad"
local MINIMIZED = "special:omachine-tools"
local HOME = "name:omachine"
local MAP = "omachine"

local function tools_open()
  local workspace = hl.get_active_special_workspace()
  return workspace ~= nil and workspace.name == TOOLS
end

local function without_shell(name)
  local kind, action = name:match("^omarchy:(%a+)%.(.+)$")
  if kind == "audio" then
    return "omarchy-audio-output-volume " .. action
  elseif kind == "brightness" then
    return "omarchy-brightness-display " .. (action == "raise" and "+5%" or "5%-")
  elseif kind == "ipc" and action:match("^media%.") then
    return "'" .. M.bin .. "/omachine-media' " .. action:match("^media%.(.+)$")
  end
  return "true"
end

-- Reloads Omarchy's and the user's bindings, letting only the locked ones
-- through: volume, brightness, media and the laptop lid.
local function keep_hardware_keys()
  local bind, unbind, on, timer, global = hl.bind, hl.unbind, hl.on, hl.timer, hl.dsp.global
  local exec = hl.dsp.exec_cmd
  local kept = 0
  hl.bind = function(keys, dispatcher, options)
    if options and options.locked then
      kept = kept + 1
      return bind(keys, dispatcher, options)
    end
  end
  hl.unbind = function() end
  hl.on = function() end
  hl.timer = function() end
  hl.dsp.exec_cmd = function(command, ...)
    return exec("export PATH='" .. M.bin .. "/console':\"$PATH\"; " .. command, ...)
  end
  hl.dsp.global = function(name) return hl.dsp.exec_cmd(without_shell(name)) end
  for _, name in ipairs({ "default.hypr.bindings.media", "default.hypr.bindings.utilities", "hypr.bindings" }) do
    local path = package.searchpath(name, package.path)
    if path then pcall(dofile, path) end
  end
  hl.bind, hl.unbind, hl.on, hl.timer, hl.dsp.global = bind, unbind, on, timer, global
  hl.dsp.exec_cmd = exec

  if kept == 0 then
    local held = { locked = true, repeating = true }
    hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), held)
    hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), held)
    hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
  end
end

local function in_tools(dispatcher)
  return function()
    if tools_open() then hl.dispatch(dispatcher) end
  end
end

local function define_keys()
  if M.defined then return end
  hl.define_submap(MAP, function()
    keep_hardware_keys()
    hl.bind("SUPER + S", function() M.tools() end, { description = "Tools" })
    hl.bind("PRINT", hl.dsp.exec_cmd("'" .. M.bin .. "/omachine-screenshot'"), { description = "Screenshot" })
    hl.bind("SUPER + ESCAPE", hl.dsp.exec_cmd("'" .. M.bin .. "/omachine-console' exit"), { description = "Back to desktop" })
    hl.bind("SUPER + W", in_tools(hl.dsp.window.close()))
    hl.bind("SUPER + Q", in_tools(hl.dsp.window.close()))
    hl.bind("SUPER + F", in_tools(hl.dsp.window.fullscreen({ mode = "maximized" })))
    hl.bind("ALT + TAB", function()
      if not tools_open() then return end
      hl.dispatch(hl.dsp.window.cycle_next())
      -- With a single app there is nothing to cycle, but the panel may have the keyboard.
      local window = hl.get_active_window()
      if window and window.workspace and window.workspace.name == TOOLS then hl.dispatch(hl.dsp.focus({ window = window })) end
    end)
    for key, direction in pairs({ LEFT = "l", RIGHT = "r", UP = "u", DOWN = "d" }) do
      hl.bind("SUPER + " .. key, in_tools(hl.dsp.focus({ direction = direction })))
      hl.bind("SUPER + SHIFT + " .. key, in_tools(hl.dsp.window.swap({ direction = direction })))
    end
    hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
    hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })
  end)
  M.defined = true
end

local function process_group(pid)
  local file = pid and pid > 0 and io.open("/proc/" .. pid .. "/cgroup", "r")
  if not file then return "" end
  local group = file:read("*a") or ""
  file:close()
  return group
end

local function tool_id(window)
  return process_group(window.pid):match("omachine\\x2dtool\\x2d([%w_.]+)%-")
end

-- An app may hand its window to a process that was already running, or leave its
-- group, as Discord does. The first window after opening it is taken as its own.
local function claim(window)
  local id = tool_id(window)
  local expected = M.expected
  if expected and os.time() > expected.deadline then expected, M.expected = nil, nil end
  if expected and (not id or id == expected.id) and window.class ~= "steam" then
    id, M.expected = expected.id, nil
  end
  if id then M.owners[window.address] = id end
  return id ~= nil
end

local function is_game(window)
  local class = window.class or ""
  if class == "steam" then return false end
  if class:match("^steam_app_%d") then return true end
  local group = process_group(window.pid)
  return group:find("omachine\\x2drun-", 1, true) ~= nil or group:find("[/-]steam[-@]") ~= nil
end

-- Heroic's games run in the group of their omachine-run, and Steam's in Steam's own.
local function game_key(window)
  if not is_game(window) then return nil end
  local group = process_group(window.pid):match("([^/\n]*omachine\\x2drun%-[^/\n]*)")
  if group then return "group:" .. group end
  local id = (window.class or ""):match("^steam_app_(%d+)$")
  if not id then
    local file = window.pid and window.pid > 0 and io.open("/proc/" .. window.pid .. "/environ", "r")
    if file then
      id = ("\0" .. (file:read("*a") or "")):match("\0SteamAppId=(%d+)")
      file:close()
    end
  end
  return id and "steam:" .. id
end

-- New windows open in the visible workspace, tools included. Once shown it is
-- too late: they would already have taken the game out of fullscreen.
local function watch_windows()
  if M.watching then return end
  local playing
  M.watching = hl.on("window.open_early", function(window)
    if not M.active or not window then return end
    if is_game(window) then
      if tools_open() then
        hl.dispatch(hl.dsp.window.move({ workspace = HOME, follow = false, window = window }))
      end
    elseif claim(window) and not tools_open() then
      playing = hl.get_active_window()
      hl.dispatch(hl.dsp.window.move({ workspace = TOOLS, follow = false, window = window }))
    end
  end)
  hl.on("window.open", function()
    if playing then hl.dispatch(hl.dsp.focus({ window = playing })) end
    playing = nil
  end)
end

local function move(window, workspace)
  hl.dispatch(hl.dsp.window.move({ workspace = workspace, follow = false, window = window }))
end

function M.enter()
  define_keys()
  watch_windows()
  if not M.active then
    local workspace = hl.get_active_workspace()
    M.origin = workspace and workspace.name ~= "omachine" and workspace.id or nil
  end
  M.active = true
  hl.dispatch(hl.dsp.submap(MAP))
  local workspace = hl.get_active_workspace()
  if not workspace or workspace.name ~= "omachine" then
    hl.dispatch(hl.dsp.focus({ workspace = HOME }))
  end
end

-- Hyprland shows one fullscreen window per workspace, so each game waits in its own.
local function set_aside(window, key)
  if window.workspace and window.workspace.name == "omachine" then
    move(window, "name:omachine-" .. key:gsub("[^%w]", "-"))
  end
end

function M.set_aside()
  for _, window in ipairs(hl.get_windows()) do
    local key = game_key(window)
    if key then set_aside(window, key) end
  end
end

function M.show_game(wanted)
  local own = {}
  for _, window in ipairs(hl.get_windows()) do
    local key = game_key(window)
    if key == wanted then own[#own + 1] = window elseif key then set_aside(window, key) end
  end
  table.sort(own, function(a, b) return a.focus_history_id > b.focus_history_id end)
  for _, window in ipairs(own) do
    if window.workspace and window.workspace.name ~= "omachine" then move(window, HOME) end
  end
  if #own > 0 then hl.dispatch(hl.dsp.focus({ window = own[#own] })) end
  return #own
end

function M.close_game(wanted)
  local own = {}
  for _, window in ipairs(hl.get_windows()) do
    if game_key(window) == wanted then own[#own + 1] = window end
  end
  for _, window in ipairs(own) do hl.dispatch(hl.dsp.window.close({ window = window })) end
  return #own
end

local function toggle_tools()
  hl.dispatch(hl.dsp.workspace.toggle_special("scratchpad"))
end

function M.leave()
  -- A reload keeps the submap but forgets everything else, and would leave the keyboard dead.
  local stuck = hl.get_current_submap() == MAP
  if stuck then hl.dispatch(hl.dsp.submap("reset")) end
  if not M.active and not stuck then return end
  M.active = false
  local origin = M.origin or 1
  if tools_open() then toggle_tools() end
  for _, window in ipairs(hl.get_windows()) do
    local from = M.moved[window.address]
    local at = window.workspace and window.workspace.name
    if from and (at == TOOLS or at == MINIMIZED) then
      move(window, from)
    elseif at == MINIMIZED then
      move(window, TOOLS)
    elseif at and at:match("^omachine") and is_game(window) then
      move(window, origin)
    end
  end
  M.moved, M.owners, M.expected = {}, {}, nil
  hl.dispatch(hl.dsp.focus({ workspace = origin }))
  M.origin = nil
end

function M.tools()
  if not M.active then M.enter() end
  local opening = not tools_open()
  toggle_tools()
  if opening then hl.exec_cmd("'" .. M.bin .. "/omachine-tools' bar") end
end

function M.expect(id)
  M.expected = { id = id, deadline = os.time() + 30 }
end

local function each(addresses, action)
  local wanted = {}
  for _, address in ipairs(addresses) do wanted[address] = true end
  for _, window in ipairs(hl.get_windows()) do
    if wanted[window.address] and window.workspace then action(window, window.workspace) end
  end
end

function M.bring(addresses)
  each(addresses, function(window, workspace)
    if workspace.name ~= TOOLS then
      if workspace.name ~= MINIMIZED then M.moved[window.address] = workspace.id end
      move(window, TOOLS)
    end
    hl.dispatch(hl.dsp.focus({ window = window }))
  end)
end

function M.minimize(addresses)
  each(addresses, function(window) move(window, MINIMIZED) end)
  if not tools_open() then hl.dispatch(hl.dsp.workspace.toggle_special("scratchpad")) end
end

function M.close(addresses)
  each(addresses, function(window) hl.dispatch(hl.dsp.window.close({ window = window })) end)
end

-- One line per window, latest used first: address, place, class and app.
function M.windows()
  local places = { [TOOLS] = "open", [MINIMIZED] = "minimized" }
  local windows = hl.get_windows()
  table.sort(windows, function(a, b) return a.focus_history_id < b.focus_history_id end)
  local lines = {}
  for _, window in ipairs(windows) do
    local place = window.workspace and places[window.workspace.name] or "elsewhere"
    local id = M.owners[window.address] or tool_id(window) or ""
    -- Apps choose their class, which must not be able to add fields or lines.
    local class = (window.class or ""):gsub("%c", " ")
    lines[#lines + 1] = table.concat({ window.address, place, class, id }, "\t")
  end
  return table.concat(lines, "\n")
end

return M
