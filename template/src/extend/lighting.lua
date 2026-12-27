-- A companion owns the selection. The Finite Labs Light owns proxy state.
local Endpoint = require("extend.endpoint")
local Paddles = require("extend.paddles")
local Range = require("lib.light.range")
local Light = require("lib.light")
local Lighting = {}
Lighting.__index = Lighting

-- The base library owns refresh deadlines and command windows. A transport
-- supplies the whole-state read and command dispatch, never a polling timer.
function Lighting.proxy(transport, options)
  options.api = Light.API
  local adapter = {}
  function adapter:refresh()
    return transport:readState()
  end
  -- The library reads a result as the level or color where the light rests. A transport says only whether
  -- it sent the command, which would stop the library with an error.
  function adapter:send(command)
    transport:send(command)
  end
  function adapter:show() end
  return Light.new(adapter, options)
end

-- Control4-HA linked-light routing after preset and input validation.
-- A peer or an HA entity never supplies the command name or parameters.
function Lighting.route(dims, ramp, level, rate)
  if not dims then
    if rate and rate > 0 then
      return nil, "onOff"
    end
    return level > 0 and "on" or "off", level > 0 and "ON" or "OFF"
  elseif rate and rate > 0 then
    if not ramp then
      return nil, "ramp"
    end
    return "ramp", "RAMP_TO_LEVEL", { LEVEL = level, TIME = rate }
  end
  return "level", "SET_LEVEL", { LEVEL = level }
end

-- An on command must not round down to off, even on a coarse dimmer.
function Lighting.brightness(level, steps)
  if type(level) == "number" and level >= 0 and level <= 1 then
    return math.max(1, Range.step(level, steps))
  end
end

-- Keep a missing brightness unknown. A lit dimmer needs an actual reading.
function Lighting.report(on, dims, brightness, steps)
  local level
  if dims and type(brightness) == "number" and brightness >= 1 and brightness <= steps then
    level = brightness / steps
  end
  if on and dims and not level then
    return nil
  end
  return { kind = "push", on = on, level = level }
end

-- Construct after restoring the base event library in late initialization. Name the light proxy
-- whose own events report the buttons; a driver without one leaves it out.
function Lighting.new(light, dims, proxy)
  local endpoint = Endpoint.new()
  return setmetatable({
    endpoint = endpoint,
    publisher = Paddles.new(endpoint, proxy),
    light = light,
    dims = dims,
  }, Lighting)
end

-- `shows` is for a light with color: `color`, and `cct` with its range as { minK, maxK }. `fade` is for
-- one that differs from the Light library's default. Leave it out for a light with brightness alone.
function Lighting:connect(target, shows)
  local session = self.endpoint:select(target)
  shows = shows or {}
  self.shows = { color = shows.color == true, cct = shows.cct }
  self.light:declare({
    dims = self.dims,
    color = self.shows.color,
    cct = self.shows.cct,
    levelSteps = self.dims and 100 or 1,
    fade = shows.fade,
    -- A live level is the current position, including while a ramp runs.
    feedback = { shows = "position", refresh = true },
  })
  return session
end

-- A driver that controls other lights with its paddles sets `links`, from extend.paddle_links.
function Lighting:buttonAction(event)
  if self.links then
    self.links:event(event)
  end
end

function Lighting:disconnect()
  if self.links then
    self.links:release()
  end
  self.endpoint:disconnect()
  self.light:lost()
end

-- The base Light library owns presets, transitions and stop estimation.
-- Only translate its output intent. Leave observed state untouched.
-- The change has `percent`, `color` or both, which start together and take `ms`.
function Lighting:command(session, cmd, send)
  local color = cmd.setsColor and self.shows and (self.shows.color or self.shows.cct) and cmd.color or nil
  if session ~= self.endpoint.session or not (cmd.setsLevel or color) then
    return false
  end
  if cmd.kind == "stop" then
    return self.dims and self.endpoint:request(send, { stop = true })
  end
  local ms = self.dims and cmd.transitionMs or 0
  if not cmd.setsLevel then
    return self.endpoint:request(send, { color = color, ms = ms })
  end
  local level = cmd.on and 100 or 0
  if cmd.on and self.dims then
    level = Lighting.brightness(cmd.level, 100)
    if not level then
      return false
    end
  end
  -- A light that goes off keeps its color.
  return self.endpoint:request(send, { percent = level, color = cmd.on and color or nil, ms = ms })
end

-- A baseline can carry an unknown level. Never infer a button from state. `color` is the light's own,
-- as extend.observed_light reads it, and is reported with a known level.
function Lighting:feedback(session, sequence, percent, final, color)
  if
    percent ~= nil
    and (
      type(percent) ~= "number"
      or percent < 0
      or percent > 100
      or percent ~= math.floor(percent)
      or (not self.dims and percent ~= 0 and percent ~= 100)
    )
  then
    return false
  end
  if not self.endpoint:observe(session, percent, sequence) then
    return false
  end
  if percent ~= nil then
    local report = Lighting.report(percent > 0, self.dims, percent, 100)
    report.color = color
    if final then
      report.kind = "final"
    end
    self.light:report(report)
  end
  return true
end

return Lighting
