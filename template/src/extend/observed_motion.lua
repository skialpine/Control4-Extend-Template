-- Blinds and fans of any brand in this project, read through their proxies' variables and setup and driven
-- with their proxies' own commands. The original's driver, limits and Programming still apply. The states
-- and requests are those of extend.blind and extend.fan.
require("lib.utils")
local Settle = require("extend.settle")
local Source = require("extend.source")
local Motion = {}

-- One change sets several variables, one after another. Read them together.
local GATHER = 50

local function yes(value)
  value = tostring(value):lower()
  return value == "true" or value == "1"
end

local function variable(proxy, id)
  return tonumber((C4:GetVariable(proxy, id)))
end

local function setup(proxy, name)
  local ok, parsed = pcall(function()
    local answer = SendUIRequest(proxy, "GET_SETUP", {})
    return type(answer) == "string" and ParseXml(answer)
  end)
  local found = ok and type(parsed) == "table" and parsed[name]
  return type(found) == "table" and found or nil
end

-- On, speed, reversed and preset speed.
local fan = { variables = { 1000, 1001, 1002, 1003 } }

-- Its speed count and whether it can reverse.
function fan.setup(proxy)
  local found = setup(proxy, "fan_setup")
  if found then
    return tonumber(found.speeds_count), yes(found.can_reverse)
  end
end

function fan.read(proxy)
  local found, speed = setup(proxy, "fan_setup"), variable(proxy, 1001)
  if found and speed then
    local reversed
    if yes(found.can_reverse) then
      reversed = variable(proxy, 1002) == 1
    end
    return {
      on = variable(proxy, 1000) == 1,
      speed = speed,
      presetSpeed = tonumber(found.preset_speed),
      reversed = reversed,
    }
  end
end

local power = { on = "ON", off = "OFF", toggle = "TOGGLE" }
function fan.command(proxy, request)
  local speed, preset = tonumber(request.speed), tonumber(request.presetSpeed)
  if power[request.power] then
    return power[request.power], {}
  elseif type(request.reverse) == "boolean" and select(2, fan.setup(proxy)) then
    return "SET_DIRECTION", { DIRECTION = request.reverse and "REVERSE" or "FORWARD" }
  end
  local count = (speed or preset) and fan.setup(proxy)
  if count and speed and speed >= 0 and speed <= count then
    return "SET_SPEED", { SPEED = speed }
  elseif count and preset and preset >= 1 and preset <= count then
    return "DESIGNATE_PRESET", { PRESET = preset }
  end
end

-- Fully closed, stopped, fully open, level, target level, type, movement, opening and closing. A blind
-- without a stop has no variables for its movement.
local CLOSED, STOPPED, OPEN, LEVEL, TARGET, OPENING, CLOSING = 1001, 1002, 1003, 1004, 1005, 1008, 1009
local blind = { variables = { CLOSED, STOPPED, OPEN, LEVEL, TARGET, 1006, 1007, OPENING, CLOSING } }

-- Levels here are 0 closed to 100 open. A blind's driver can choose others.
local function range(found)
  local levels = type(found.levels) == "table" and found.levels._attr or {}
  local low, high = tonumber(levels.minimum) or 0, tonumber(levels.maximum) or 100
  return low, high > low and high or low + 100, tonumber(levels.unknown)
end

function blind.read(proxy)
  local found = setup(proxy, "blind_setup")
  if not found then
    return nil
  end
  local low, high, unknown = range(found)
  local function level(id)
    local value = variable(proxy, id)
    if value and value ~= unknown and value >= low and value <= high then
      return math.floor((value - low) * 100 / (high - low) + 0.5)
    end
  end
  local leveled = yes(found.has_level)
  local closed, open = variable(proxy, CLOSED) == 1, variable(proxy, OPEN) == 1
  local moving = variable(proxy, OPENING) == 1 and "opening" or variable(proxy, CLOSING) == 1 and "closing" or nil
  return {
    position = leveled,
    go = leveled and yes(found.level_discrete_control),
    stop = yes(found.can_stop),
    ends = true,
    level = leveled and level(LEVEL) or not leveled and (closed and 0 or open and 100) or nil,
    target = moving and leveled and level(TARGET) or nil,
    moving = moving,
    partWay = not leveled and not closed and not open or nil,
    type = tonumber(found.type),
    movement = tonumber(found.movement),
  }
end

local ends = { open = "UP", close = "DOWN", stop = "STOP" }
function blind.command(proxy, request)
  local target = tonumber(request.level)
  if ends[request.op] then
    return ends[request.op], {}
  elseif request.op == "go" and target and target >= 0 and target <= 100 then
    local found = setup(proxy, "blind_setup")
    if found then
      local low, high = range(found)
      return "SET_LEVEL_TARGET", { LEVEL_TARGET = math.floor(low + target * (high - low) / 100 + 0.5) }
    end
  end
end

-- emit(state) gets each new state, or nil while it isn't known, such as after a controller restart.
-- Returns the function that stops and the one that reads the state now.
local function watch(owner, proxy, device, emit)
  local timer = "Observed." .. proxy
  local function read()
    return Settle.ready(proxy) and device.read(proxy) or nil
  end
  local function changed()
    SetTimer(timer, GATHER, function()
      emit(read())
    end)
  end
  local watched = {}
  for _, id in ipairs(device.variables) do
    local initial = C4:GetVariable(proxy, id)
    if initial ~= nil then
      watched[#watched + 1] = id
      RegisterVariableListener(proxy, id, function(_, _, value)
        -- Director repeats the current value to a new listener, so only a change is a report.
        if value ~= initial then
          Settle.reported(proxy)
        end
        changed()
      end)
    end
  end
  Settle.wait(owner, proxy, changed)
  return function()
    CancelTimer(timer)
    Settle.cancel(proxy)
    for _, id in ipairs(watched) do
      UnregisterVariableListener(proxy, id)
    end
  end,
    read
end

-- visit(found) gets each blind and fan with one physical driver: its kind, "blind" or "fan", a fan's speed
-- count and whether it reverses, its proxy and owner IDs, driver file and row, watch(emit), and
-- command(request), which returns whether it was sent.
function Motion.each(visit)
  local devices = { ["blind.c4i"] = blind, ["fan.c4i"] = fan }
  Source.each("blind.c4i,fan.c4i", function(proxy, owner, file, row)
    local device = devices[row.driverFileName]
    if device then
      local speeds, reverses
      if device.setup then
        speeds, reverses = device.setup(proxy)
      end
      visit({
        kind = device == fan and "fan" or "blind",
        speeds = speeds,
        reverses = reverses,
        proxy = proxy,
        owner = owner,
        file = file,
        row = row,
        watch = function(emit)
          return watch(owner, proxy, device, emit)
        end,
        command = function(request)
          local command, params = device.command(proxy, request)
          if command then
            C4:SendToDevice(proxy, command, params)
          end
          return command ~= nil
        end,
      })
    end
  end)
end

return Motion
