-- Another Control4 light, read through its proxy's variables and driven with its proxy's commands.
-- It owns its level, presets and ramps, whatever its brand. A driver that follows one with its own
-- Light library passes proxy commands through `route`. One that carries a light elsewhere uses `watch`
-- and `command`, with a level in percent.
require("lib.utils")
local Range = require("lib.light.range")
local Settle = require("extend.settle")
local Color = require("lib.light.color")
local Settings = require("lib.light.settings")
local Lighting = require("extend.lighting")
local Observed = {}

Observed.POWER, Observed.LEVEL, Observed.COLOR, Observed.CAPS = 1000, 1001, 1200, 6661
-- Default On, the level that a press on the light's own button turns it on to.
Observed.ON_LEVEL = 1006
Observed.variables = { Observed.POWER, Observed.LEVEL, Observed.COLOR, Observed.CAPS }
local POWER_COMMANDS = { ON = "ON", DYNAMIC_ON = "ON", OFF = "OFF", DYNAMIC_OFF = "OFF", TOGGLE = "TOGGLE" }
local LEVEL_COMMANDS = { SET_LEVEL = true, RAMP_TO_LEVEL = true, SET_BRIGHTNESS_TARGET = true }
local STOP_COMMANDS = { SET_BRIGHTNESS_STOP = "brightnessStop", SET_COLOR_STOP = "colorStop" }
-- The proxy's fixed device brightness presets: Default On and Off.
local DEFAULT_ON_PRESET_ID, OFF_PRESET_ID = 1, 2

local function atOnce()
  return { kind = "own", own = { onMs = 0, offMs = 0, changeMs = 0 } }
end

local function number(value, low, high)
  value = tonumber(value)
  return value and value >= low and value <= high and value or nil
end

function Observed.boolean(value)
  if type(value) == "string" then
    value = value:lower()
  end
  if value == true or value == 1 or value == "true" or value == "1" then
    return true
  elseif value == false or value == 0 or value == "false" or value == "0" then
    return false
  end
end
local boolean = Observed.boolean

-- What the CAPS variable says the light can do. Read it again when that variable changes.
function Observed.capabilities(xml, device)
  local caps = {}
  if type(xml) == "string" and #xml <= 65536 and xml:find("<DynamicCapabilities", 1, true) then
    local ok, parsed = pcall(ParseXml, xml)
    if ok and type(parsed) == "table" and type(parsed.DynamicCapabilities) == "table" then
      caps = parsed.DynamicCapabilities
    end
  end
  if boolean(caps.dimmer) == true and caps.ramp_level == nil then
    -- Director's dynamic capabilities variable omits this deprecated field.
    -- Its native setup response still reports whether the target supports ramps.
    local ok, setup = pcall(function()
      local response = SendUIRequest(device, "GET_SETUP", {})
      if type(response) == "string" and #response <= 65536 then
        return Select(ParseXml(response), "setup")
      end
    end)
    if ok and type(setup) == "table" then
      caps.ramp_level = boolean(setup.ramp_level)
      caps.brightness_rate_max = number(setup.brightness_rate_max, 1, 999999) or caps.brightness_rate_max
    end
  end
  return caps
end

-- Read the COLOR variable, "x,y,mode", as a color this light can show.
function Observed.color(raw, color, cct)
  if type(raw) ~= "string" or #raw > 128 then
    return nil
  end
  local x, y, mode = raw:match("^%s*([^,]+),([^,]+),([^,]+)%s*$")
  x, y, mode = number(x, 0, 1), number(y, 0.000001, 1), number(mode, 0, 1)
  if not x or not y or x + y > 1.000001 then
    return nil
  end
  if color and mode == 0 then
    return { x = x, y = y, mode = Color.FULL }
  elseif cct and mode == 1 then
    return { x = x, y = y, mode = Color.CCT }
  end
end

-- The same text for a color, to send to another driver.
function Observed.text(color)
  return ("%.4f,%.4f,%d"):format(color.x, color.y, Color.toProxyMode(color.mode))
end

-- What the light can show besides on and off, for its catalog entry or the Light library. Its color
-- counts even before it has reported one.
function Observed.shows(caps)
  local min, max =
    number(caps.color_correlated_temperature_min, 1, 99999), number(caps.color_correlated_temperature_max, 1, 99999)
  local cct = boolean(caps.supports_color_correlated_temperature) and min and max and min <= max
  return {
    color = boolean(caps.supports_color) == true,
    cct = cct and { minK = min, maxK = max } or nil,
    fade = boolean(caps.dimmer) ~= false and boolean(caps.ramp_level) == true and {
      kind = "device",
      maxMs = number(caps.brightness_rate_max, 1, 999999) or 65535,
    } or atOnce(),
  }
end

-- `values` holds the variables by ID. After a controller restart Director shows a wireless light as
-- off until it reports, so its state is unknown until extend.settle says it is ready.
-- `device` and `report` are for the Light library.
function Observed.state(values, caps, ready)
  local on, level = nil, number(values[Observed.LEVEL], 0, 100)
  if ready then
    on = boolean(values[Observed.POWER])
  end
  local dims = boolean(caps.dimmer)
  if dims == nil then
    dims = level ~= nil
  end
  ready = on ~= nil and (not on or not dims or (level ~= nil and level > 0))
  local shows = Observed.shows(caps)
  local shown = Observed.color(values[Observed.COLOR], shows.color, shows.cct)
  return {
    ready = ready,
    reachable = on ~= nil,
    controls = {
      ramp = dims and shows.fade.kind == "device",
      brightnessStop = dims and boolean(caps.supports_brightness_stop) == true,
      colorStop = shown ~= nil and boolean(caps.supports_color_stop) == true,
      colorRateMax = number(caps.color_rate_max, 0, 999999) or 0,
      colorRateMin = number(caps.color_rate_min, 0, 999999) or 0,
    },
    device = {
      dims = dims,
      color = shows.color and shown ~= nil,
      cct = shown and shows.cct or nil,
      levelSteps = 100,
      fade = shows.fade,
      feedback = { shows = "position", refresh = false },
    },
    report = ready and { kind = "push", on = on, level = dims and (on and level / 100 or 0) or nil, color = shown }
      or nil,
  }
end

local function colorIntent(state, params)
  local x, y = number(params.LIGHT_COLOR_TARGET_X, 0, 1), number(params.LIGHT_COLOR_TARGET_Y, 0.000001, 1)
  local kelvin = number(params.LIGHT_COLOR_TARGET_COLOR_CORRELATED_TEMPERATURE, 1, 99999)
  local mode = kelvin and 1 or number(params.LIGHT_COLOR_TARGET_MODE or 0, 0, 1)
  local rate = params.LIGHT_COLOR_TARGET_RATE or params.LIGHT_COLOR_TARGET_COLOR_RATE or params.RATE
  local data = {}
  if kelvin then
    local range = state.device.cct
    if not range or not number(kelvin, range.minK, range.maxK) then
      return nil
    end
    data.LIGHT_COLOR_TARGET_COLOR_CORRELATED_TEMPERATURE = kelvin
  elseif (mode == 0 and state.device.color or mode == 1 and state.device.cct) and x and y and x + y <= 1.000001 then
    data.LIGHT_COLOR_TARGET_X, data.LIGHT_COLOR_TARGET_Y = x, y
  else
    return nil
  end
  if rate ~= nil then
    -- A rate outside the target's range is fitted to it rather than dropping the command.
    rate = number(rate, 0, math.huge)
    if not rate then
      return nil
    end
    rate = math.max(state.controls.colorRateMin, math.min(rate, state.controls.colorRateMax))
    data.LIGHT_COLOR_TARGET_RATE, data.LIGHT_COLOR_TARGET_COLOR_RATE, data.RATE = rate, rate, rate
  end
  data.LIGHT_COLOR_TARGET_MODE = mode
  return data
end

function Observed.handles(command)
  return POWER_COMMANDS[command] ~= nil
    or LEVEL_COMMANDS[command] == true
    or STOP_COMMANDS[command] ~= nil
    or command == "SET_COLOR_TARGET"
end

-- The brightness and time a command asks for, for a log line.
function Observed.details(command, params)
  if not LEVEL_COMMANDS[command] then
    return ""
  end
  local level = number(params.LEVEL or params.LIGHT_BRIGHTNESS_TARGET, 0, 100)
  local rate = number(params.TIME or params.RATE, 0, 999999)
  return (level and (" %g%%"):format(level) or "") .. (rate and (" over %g ms"):format(rate) or "")
end

-- Turn a light proxy command into one this light takes. Returns the operation's name, the command
-- and its parameters, then the On preset it used. When there is none, returns nil and why:
-- unreachable, level, rate, onOff, ramp, color, stop or command.
function Observed.route(state, command, params, onPreset)
  if not state or not state.reachable then
    return nil, "unreachable"
  end
  local power = POWER_COMMANDS[command]
  if power then
    return power:lower(), power
  elseif LEVEL_COMMANDS[command] then
    local level = number(params.LEVEL or params.LIGHT_BRIGHTNESS_TARGET, 0, 100)
    if level == nil then
      return nil, "level"
    end
    local preset, origin =
      tonumber(params.LIGHT_BRIGHTNESS_TARGET_PRESET_ID), tonumber(params.LIGHT_BRIGHTNESS_TARGET_PRESET_ORIGIN)
    local nativePreset = command == "SET_BRIGHTNESS_TARGET"
      and (origin == nil or origin == Settings.PRESET_ORIGIN_DEVICE)
    if nativePreset and level == 0 and preset == OFF_PRESET_ID then
      -- Director can translate Navigator Off into a preset with the source's ramp rate.
      -- The linked light owns its Off transition, just as it owns the On preset.
      return "off", "OFF"
    end
    local requestedRate = params.TIME or params.RATE
    local rate = requestedRate ~= nil and number(requestedRate, 0, state.device.fade.maxMs or 65535) or nil
    if requestedRate ~= nil and rate == nil then
      return nil, "rate"
    end
    if
      nativePreset
      and level > 0
      and (preset == (onPreset or DEFAULT_ON_PRESET_ID) or preset == Settings.PREVIOUS_ON_PRESET_ID)
    then
      return "on", "ON", nil, preset
    end
    return Lighting.route(state.device.dims, state.controls.ramp, level, rate)
  elseif command == "SET_COLOR_TARGET" then
    local data = colorIntent(state, params)
    if data then
      return "color", command, data
    end
    return nil, "color"
  elseif STOP_COMMANDS[command] then
    if state.controls[STOP_COMMANDS[command]] then
      return "stop", command
    end
    return nil, "stop"
  end
  return nil, "command"
end

-- What `shows` returned, as text for a catalog and back. Returns nil for any other text.
function Observed.describe(shows)
  local cct, fade = shows.cct or { minK = 0, maxK = 0 }, shows.fade
  return ("%d %d %d %d"):format(shows.color and 1 or 0, cct.minK, cct.maxK, fade.kind == "device" and fade.maxMs or 0)
end

function Observed.parse(text)
  local color, minK, maxK, fade = tostring(text):match("^([01]) (%d+) (%d+) (%d+)$")
  minK, maxK, fade = tonumber(minK), tonumber(maxK), tonumber(fade)
  if not color or maxK < minK then
    return nil
  end
  return {
    color = color == "1",
    cct = minK > 0 and { minK = minK, maxK = maxK } or nil,
    fade = fade > 0 and { kind = "device", maxMs = fade } or atOnce(),
  }
end

-- Each light's capabilities by proxy, as read when their variable last changed.
local known = {}

-- What `watch` and `command` need to know of a light, or nil for one that reports nothing. A driver that
-- knows its lights by name supplies its own:
--   dims   whether it has a level           stop    "native" or "position", for one without a stop command
--   shows  from Observed.shows, for color   caps    from Observed.capabilities, for color
--   ramps  false for a light that dims but doesn't fade
function Observed.light(proxy)
  local xml = C4:GetVariable(proxy, Observed.CAPS)
  local saved = known[proxy]
  local caps = saved and saved.xml == xml and saved.caps or Observed.capabilities(xml, proxy)
  -- Reading them takes about 35 ms on a controller. Read again after an answer that didn't come.
  known[proxy] = { xml = xml, caps = (caps.ramp_level ~= nil or not boolean(caps.dimmer)) and caps or nil }
  local shows, dims = Observed.shows(caps), boolean(caps.dimmer)
  if dims == nil then
    dims = number(C4:GetVariable(proxy, Observed.LEVEL), 0, 100) ~= nil
  end
  if not dims and boolean(C4:GetVariable(proxy, Observed.POWER)) == nil then
    return nil
  end
  local ramps
  if dims and caps.ramp_level ~= nil then
    ramps = boolean(caps.ramp_level) == true
  end
  return {
    dims = dims,
    stop = dims and (boolean(caps.supports_brightness_stop) and "native" or "position") or nil,
    shows = dims and (shows.color or shows.cct) and shows or nil,
    caps = caps,
    ramps = ramps,
  }
end

-- A level in whole percent, or 0 and 100 for a light that only turns on and off.
function Observed.percent(value, dims)
  if dims then
    -- Brightness Percent can be fractional during a native ramp.
    local level = number(value, 0, 100)
    return level and (level == 0 and 0 or Range.percent(level / 100))
  end
  local on = boolean(value)
  if on ~= nil then
    return on and 100 or 0
  end
end

-- emit("state", percent, color) gets each new state. Returns the function that stops, and the one that
-- reads the level and color now, or nil while they aren't known. `owner` has the wireless address.
function Observed.watch(owner, proxy, light, emit)
  local variable, shows = light.dims and Observed.LEVEL or Observed.POWER, light.shows
  local function read()
    return Observed.percent(C4:GetVariable(proxy, variable), light.dims)
  end
  local function color()
    return shows and Observed.color(C4:GetVariable(proxy, Observed.COLOR), shows.color, shows.cct) or nil
  end
  local function again()
    local level = Settle.ready(proxy) and read()
    if level then
      emit("state", level, color())
    end
  end
  local initial = read()
  RegisterVariableListener(proxy, variable, function(device, id, value)
    local level = Observed.percent(value, light.dims)
    -- Director repeats the current value to a new listener, so only a change is a report.
    if device == proxy and id == variable and level and (Settle.ready(proxy) or level ~= initial) then
      Settle.reported(proxy)
      emit("state", level, color())
    end
  end)
  if shows then
    RegisterVariableListener(proxy, Observed.COLOR, again)
  end
  Settle.wait(owner, proxy, again)
  return function()
    Settle.cancel(proxy)
    UnregisterVariableListener(proxy, variable)
    if shows then
      UnregisterVariableListener(proxy, Observed.COLOR)
    end
  end, function()
    if Settle.ready(proxy) then
      return read(), color()
    end
    return nil
  end
end

local function setColor(proxy, light, change)
  local values = {}
  for _, id in ipairs(Observed.variables) do
    values[id] = C4:GetVariable(proxy, id)
  end
  local operation, command, params = Observed.route(Observed.state(values, light.caps, true), "SET_COLOR_TARGET", {
    LIGHT_COLOR_TARGET_X = change.x,
    LIGHT_COLOR_TARGET_Y = change.y,
    LIGHT_COLOR_TARGET_MODE = Color.toProxyMode(change.mode),
    RATE = change.ms,
  })
  if operation then
    C4:SendToDevice(proxy, command, params)
  end
  return operation ~= nil
end

-- command(current, change, value) for a light that `watch` reads, where current is its level:
--   (percent, ms)   go to a level       ("preset", percent)  set its Default On level
--   ("stop")        hold where it is    ("color", { x, y, mode, ms })
-- Returns whether it was sent. The caller names no command or device.
function Observed.command(proxy, light)
  local colored = light.shows ~= nil
  return function(current, change, value)
    if change == "color" then
      return colored and setColor(proxy, light, value)
    elseif change == "preset" then
      if not light.dims or value < 1 or value > 100 then
        return false
      end
      C4:SendToDevice(proxy, "SET_PRESET_LEVEL", { LEVEL = value })
      return true
    elseif change == "stop" then
      if colored and boolean(light.caps.supports_color_stop) then
        C4:SendToDevice(proxy, "SET_COLOR_STOP", {})
      end
      if not light.dims or not light.stop then
        return false
      elseif light.stop ~= "position" then
        C4:SendToDevice(proxy, "SET_BRIGHTNESS_STOP", {})
        return true
      end
      -- A light without a stop command holds at the level that was read for this request.
      change, value = current, 0
    end
    if change > 100 or value > 65535 or (not light.dims and change ~= 0 and change ~= 100) then
      return false
    end
    local ramps = light.ramps ~= false and (not colored or light.shows.fade.kind == "device")
    local operation, command, params = Lighting.route(light.dims, true, change, ramps and value or 0)
    if operation then
      C4:SendToDevice(proxy, command, params or {})
    end
    return operation ~= nil
  end
end

return Observed
