-- The Control4 blind proxy for one blind, whatever reports it. The Finite Labs blind library follows each
-- travel and tells the proxy. This gives it what the driver confirms and passes on what it asks for.
--
-- `side` is the driver's side, as extend.state_stream or the project's own adapter supplies it:
--   side:request({ op, level }, refused)  op is "open", "close", "stop", or "go" with a level from 0 closed
--                                         to 100 open. Call refused later if the blind won't move for it.
--   side:refuse(message) and side:unready() record why a button sent nothing, for Blind:bind
--   side:read()                           asks for the state again. Publish it as an answer.
-- The state, or nil while it isn't known:
--   level, target                         where it is and where it is going, or nil
--   moving                                "opening" or "closing", or nil when it doesn't say so
--   partWay                               true when it reports no level and is at neither end
--   position, go, stop, ends              whether it reports a level, and takes one, a stop, and open and close
--   aspect                                "tilt" for slats. Otherwise leave it out.
--   type, movement                        the proxy's own numbers, to show the same picture as another blind
require("lib.utils")
local persist = require("lib.persist")
local Library = require("lib.blind")
local nextStep = require("extend.blind_step")
local Blind = {}
Blind.__index = Blind
-- The type and movement last taken from the other blind. One chosen here in Composer stays.
local LOOK = "Extend.BlindLook"

function Blind.new(proxy, side)
  local self = setmetatable({ proxy = proxy, side = side }, Blind)
  self.library = Library.new(proxy, {
    send = function(command)
      side:request({ op = command.op, level = command.level }, function()
        self.library:refused(command.id)
      end)
    end,
    refresh = function()
      side:read()
    end,
  })
  return self
end

function Blind:start()
  self.library:load()
end

local function look(self, state)
  local wanted = (state.type or "") .. "/" .. (state.movement or "")
  if wanted == "/" or persist:get(LOOK) == wanted then
    return
  end
  persist:set(LOOK, wanted)
  if state.type then
    C4:SendToProxy(self.proxy, "SET_TYPE", { TYPE = state.type }, "NOTIFY")
  end
  if state.movement then
    C4:SendToProxy(self.proxy, "SET_MOVEMENT", { MOVEMENT = state.movement }, "NOTIFY")
  end
end

-- `source` names the blind that reports, so another one starts afresh. `answer` marks a state that was
-- read for side:read(). self.direction is the last way it moved, for a button that steps.
function Blind:publish(state, _, source, answer)
  local library = self.library
  self.state = state
  if not state then
    self.direction = nil
    return library:offline()
  end
  if self.source ~= source then
    self.source, self.direction, self.moves = source, nil, false
    library:bound()
    if state.stop then
      -- The library tells only a blind without a stop, and an earlier driver can have left the proxy
      -- without one.
      C4:SendToProxy(self.proxy, "SET_CAN_STOP", { CAN_STOP = true }, "NOTIFY")
    end
  end
  if state.moving then
    self.direction, self.moves = state.moving, true
  end
  library:declare({
    aspect = state.aspect or "lift",
    position = state.position,
    go = state.go,
    stop = state.stop,
    ends = state.ends,
    motion = self.moves,
  })
  look(self, state)
  -- A blind that never says opening or closing gives no sign of a travel other than ours, so its reports
  -- count as answers too: each shows the blind at rest there.
  library:report({
    level = state.level,
    target = state.target,
    partWay = state.partWay,
    moving = state.moving or self.moves and "stopped" or nil,
    answer = answer or not self.moves,
  })
end

function Blind:go(level)
  self.library:go(level)
end

function Blind:stop()
  self.library:stop()
end

-- One button for a whole blind.
function Blind:step()
  local state = self.state
  if not state then
    return self.side:unready()
  end
  local action = nextStep(state.level, state.moving, self.direction)
  if not action then
    return self.side:refuse(
      "The blind stopped partway, so the button can't tell which way to move it. Use Open or Close."
    )
  elseif action == "stop" then
    return self:stop()
  end
  return self:go(action == "open" and 100 or 0)
end

-- The ID in blind-step-connection.xml. The proxy has its own links for open, close, toggle and stop.
Blind.STEP = 203

-- `install(table, key, handler)` puts the handler in the driver's own dispatch.
function Blind:bind(install)
  install(RFP, self.proxy, function(_, command, params)
    return self.library:command(command, params or {})
  end)
  install(RFP, Blind.STEP, function(_, command)
    return command == "DO_CLICK" and self:step()
  end)
end

return Blind
