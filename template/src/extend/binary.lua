-- One ordered source stream per relay or contact binding.
local Endpoint = require("extend.endpoint")
local Relay = require("extend.relay")
local Binary = {}
Binary.__index = Binary

-- Subscribe once per selected channel and connection. The adapter returns a
-- stop function and a synchronous state reader. An unbound channel returns nil.
-- A device can change, verify or lose its state without an event. The adapter
-- then calls the second callback, which sends the state if it differs from the
-- last one sent. Call it after any event for the same change.
function Binary.stream(subscribe, send)
  local sequence, started, last = 0, false, nil
  local stop, read
  stop, read = subscribe(function(closed)
    sequence, last = sequence + 1, closed
    send("transition", sequence, closed)
  end, function()
    if started and read() ~= last then
      last = read()
      send("snapshot", sequence, last)
    end
  end)
  if stop then
    started, last = true, read()
    send("snapshot", sequence, last)
  end
  return stop
end

-- Set `changed` to learn of each transition, which a snapshot is not. Call `invert(true)` for a target that
-- shows and switches the reverse of its original. `changed` gets what the target shows.
function Binary.new(binding)
  return setmetatable({ binding = binding, endpoint = Endpoint.new() }, Binary)
end

local reverse = { open = "close", close = "open" }

-- What this target shows: closed, open, or nil until the original has reported.
function Binary:showing()
  local closed = self.endpoint.observation
  if closed == nil then
    return nil
  end
  return closed ~= (self.inverted or false)
end

-- What to ask of the original so that this target does `action`: "open", "close" or "toggle".
function Binary:asks(action)
  return self.inverted and reverse[action] or action
end

-- Turn the inversion on or off. What is connected learns the new state without an event.
function Binary:invert(inverted)
  self.inverted = inverted == true
  Relay.notify(self.binding, self:showing(), false)
end

-- A snapshot supplies the stream baseline. It never fires a transition.
function Binary:snapshot(session, sequence, closed)
  if sequence == nil or (closed ~= nil and type(closed) ~= "boolean") then
    return false
  end
  if not self.endpoint:observe(session, closed, sequence) then
    return false
  end
  -- An unknown value establishes ordering only. Leave feedback unverified.
  Relay.notify(self.binding, self:showing(), false)
  return true
end

function Binary:transition(session, sequence, closed)
  if type(closed) ~= "boolean" or not self.endpoint:acceptOccurrence(session, sequence) then
    return false
  end
  self.endpoint:observe(session, closed)
  Relay.notify(self.binding, self:showing(), true)
  if self.changed then
    self.changed(self:showing())
  end
  return true
end

return Binary
