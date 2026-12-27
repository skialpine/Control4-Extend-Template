-- The Control4 fan proxy and its button links, for one fan whatever reports it. The driver says what
-- the fan does and sends the requests; this decides what Control4 shows and which speed it asks for.
--
-- `side` is the driver's side, as extend.state_stream or the project's own adapter supplies it:
--   side:state()           nil until confirmed, else { on, speed, onOff, presetSpeed, reversed }. Leave speed nil for
--                          a fan that is on but reports none. onOff marks one that only turns on and off.
--                          presetSpeed is the fan's own, for a fan that keeps one. Otherwise it is kept here.
--                          reversed is for a fan that can turn in reverse.
--   side:request(change)   one of { power = "on", "off" or "toggle", press }, { speed } from 1 to the count,
--                          { presetSpeed } for a fan that keeps its own, and { reverse } as true or false
--                          for one that can. press marks a button link.
--   side:refuse(message) and side:unready() record why nothing was sent, and return false
-- Call publish(state, previous) with each new state and the one before it, and with nil once it isn't known.
require("lib.utils")
local persist = require("lib.persist")
local capabilities = require("lib.proxy-capabilities")
local Fan = {}
Fan.__index = Fan
local power = { ON = "on", OFF = "off", TOGGLE = "toggle" }

-- What a press on each button link does. Cycle turns the fan on, steps up, then turns it off. The IDs are
-- those in fan-connections.xml.
Fan.links = { on = 200, off = 201, toggle = 202, up = 203, down = 204, cycle = 205 }

-- `options.preset` names the saved preset speed, for a fan that keeps none of its own. `options.startsAtPreset()`
-- says whether turning the fan on asks for the preset speed. Otherwise the fan chooses its own.
function Fan.new(proxy, side, options)
  options = options or {}
  return setmetatable({
    proxy = proxy,
    side = side,
    key = options.preset,
    links = options.links or Fan.links,
    startsAtPreset = options.startsAtPreset,
  }, Fan)
end

-- The speed count this package's driver.xml declares. The proxy reads it only from there, so a driver
-- needs a package for each count.
function Fan:speeds()
  self.count = self.count or tonumber(capabilities.reader("discrete_levels")("discrete_levels")) or 1
  return self.count
end

-- Whether this package's driver.xml says the fan can turn in reverse, which the proxy also reads only there.
function Fan:reverses()
  return tostring(capabilities.reader("can_reverse")("can_reverse")):lower() == "true"
end

function Fan:valid(speed)
  return speed and speed == math.floor(speed) and speed >= 1 and speed <= self:speeds()
end

-- The Control4 preset speed, defaulting to the highest speed.
function Fan:preset()
  local state = self.side:state()
  local saved = state and state.presetSpeed or self.key and tonumber(persist:get(self.key))
  return self:valid(saved) and saved or self:speeds()
end

-- The speed the proxy shows. A fan that is on without a speed keeps its last one, or else shows the
-- preset speed, so Control4 does not show it off.
function Fan:showing(state)
  if state.speed ~= nil or not state.on then
    return state.speed
  end
  return self:valid(self.shown) and self.shown or self:preset()
end

function Fan:publish(state, previous)
  if not state or not previous then
    C4:SendToProxy(self.proxy, "ONLINE_CHANGED", { STATE = state ~= nil }, "NOTIFY")
  end
  local speed = state and self:showing(state)
  if speed and (not previous or speed ~= self.shown) then
    C4:SendToProxy(self.proxy, "CURRENT_SPEED", { SPEED = speed }, "NOTIFY")
    self.shown = speed
  end
  if state and state.presetSpeed ~= (previous and previous.presetSpeed) then
    self:showPreset()
  end
  if state and self:reverses() and state.reversed ~= nil and state.reversed ~= (previous and previous.reversed) then
    C4:SendToProxy(self.proxy, "DIRECTION", { DIRECTION = state.reversed and "REVERSE" or "FORWARD" }, "NOTIFY")
  end
end

function Fan:power(action, press)
  local state = self.side:state()
  if not state then
    return self.side:unready()
  end
  if action ~= "off" and not state.onOff and self.startsAtPreset and self.startsAtPreset() then
    if action == "toggle" and state.on then
      action = "off"
    else
      return self.side:request({ speed = self:preset() })
    end
  end
  return self.side:request({ power = action, press = press })
end

function Fan:set(state, speed)
  if speed ~= 0 and not self:valid(speed) then
    return self.side:refuse("Choose a fan speed from 0 to " .. self:speeds() .. ".")
  elseif speed == 0 then
    return self:power("off")
  elseif state.onOff then
    return self:power("on")
  end
  return self.side:request({ speed = speed })
end

-- Turn forward or in reverse. Without a direction, turn the other way.
function Fan:turn(direction)
  local state = self.side:state()
  if not state then
    return self.side:unready()
  elseif state.reversed == nil or not self:reverses() then
    return self.side:refuse("This fan can't change direction.")
  end
  local reverse = direction == "REVERSE"
  if direction == nil then
    reverse = not state.reversed
  end
  return self.side:request({ reverse = reverse })
end

-- Step from the speed Control4 shows, which a fan can be at without reporting it.
function Fan:step(by)
  local state = self.side:state()
  if not state then
    return self.side:unready()
  end
  local speed = self:showing(state)
  local target = speed and speed + by
  if not target or target < 0 or target > self:speeds() then
    return false
  end
  return self:set(state, target)
end

-- Each press turns the fan on, steps up a speed, then turns it off after the top speed.
function Fan:cycle()
  local state = self.side:state()
  if not state then
    return self.side:unready()
  elseif not state.on then
    return self:power("on")
  elseif not state.onOff and self:showing(state) < self:speeds() then
    return self:step(1)
  end
  return self:power("off")
end

function Fan:designate(speed)
  if not self:valid(speed) then
    return self.side:refuse("Choose a preset speed from 1 to " .. self:speeds() .. ".")
  elseif not self.key then
    if not self.side:state() then
      return self.side:unready()
    end
    -- The proxy shows the preset speed that the fan reports back.
    return self.side:request({ presetSpeed = speed })
  end
  persist:set(self.key, speed)
  self:showPreset()
  return true
end

function Fan:showPreset()
  C4:SendToProxy(self.proxy, "PRESET_SPEED", { SPEED = self:preset() }, "NOTIFY")
end

function Fan:command(command, params)
  if power[command] then
    return self:power(power[command])
  elseif command == "DESIGNATE_PRESET" then
    return self:designate(tonumber(params.PRESET))
  elseif command == "CYCLE_SPEED_UP" or command == "CYCLE_SPEED_DOWN" then
    return self:step(command == "CYCLE_SPEED_UP" and 1 or -1)
  elseif command == "TOGGLE_DIRECTION" then
    return self:turn()
  elseif command == "SET_DIRECTION" and (params.DIRECTION == "FORWARD" or params.DIRECTION == "REVERSE") then
    return self:turn(params.DIRECTION)
  elseif command == "GET_SETUP" then
    return (
      "<fan_setup><speeds_count>%d</speeds_count><can_reverse>%s</can_reverse>"
      .. "<can_set_preset>true</can_set_preset><preset_speed>%d</preset_speed></fan_setup>"
    ):format(self:speeds(), tostring(self:reverses()), self:preset())
  end
  local state = self.side:state()
  if command == "GET_CURRENT_STATE" then
    self:publish(state)
  elseif command == "GET_STATE" then
    local speed = state and self:showing(state)
    return speed and ("<fan_state><current_speed>%d</current_speed></fan_state>"):format(speed) or nil
  elseif command == "SET_SPEED" then
    if not state then
      return self.side:unready()
    end
    return self:set(state, tonumber(params.SPEED))
  end
end

-- `install(table, key, handler)` puts each handler in the driver's own dispatch.
function Fan:bind(install)
  install(RFP, self.proxy, function(_, command, params)
    return self:command(command, params or {})
  end)
  local presses = {
    up = function()
      return self:step(1)
    end,
    down = function()
      return self:step(-1)
    end,
    cycle = function()
      return self:cycle()
    end,
  }
  for action, binding in pairs(self.links) do
    install(RFP, binding, function(_, command, params)
      if command == "DO_CLICK" or (command == "BUTTON_ACTION" and tonumber(params.ACTION) == 2) then
        if presses[action] then
          return presses[action]()
        end
        return self:power(action, true)
      end
    end)
  end
end

return Fan
