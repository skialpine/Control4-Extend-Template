-- One device's whole state between two drivers, such as a blind or a fan. Each message replaces the last, so a
-- lost or repeated one leaves nothing behind. The transport delivers frames in order and names the stream.
--   state <stream> <json>   the device's state, or - while it isn't known
--   answer <stream> <json>  the same, in answer to a read
--   do <stream> <json>      a request for the device
--   read <stream>           asks for the state again
require("lib.utils")
local json = require("JSON")
local Stream = {}

local function decode(payload)
  local ok, value = pcall(json.decode, json, payload)
  return ok and type(value) == "table" and value or nil
end

-- The side with the device. `channel` has watch(emit), which returns the functions that stop and read,
-- and command(request) if the other side may control it.
function Stream.source(channel, stream, write)
  local stop, read
  local function send(kind, state)
    write(kind .. " " .. stream .. " " .. (state and json:encode(state) or "-") .. "\n")
  end
  local source = {}
  function source.offer()
    stop, read = channel.watch(function(state)
      send("state", state)
    end)
    send("answer", read())
  end
  function source.receive(frame)
    if not stop then
      return false
    end
    if frame == "read " .. stream .. "\n" then
      send("answer", read())
      return true
    end
    local tag, payload = frame:match("^do (%S+) (.+)\n$")
    local request = tag == stream and decode(payload)
    -- Nothing is sent to a device whose state isn't known.
    return request and channel.command ~= nil and read() ~= nil and channel.command(request) == true or false
  end
  function source.close()
    if stop then
      stop()
    end
    stop, read = nil, nil
  end
  return source
end

-- The side with the copy. take(state, answer) gets each state, or nil while it isn't known.
function Stream.copy(stream, write, take)
  local copy = {}
  function copy.receive(frame)
    local kind, tag, payload = frame:match("^(%a+) (%S+) (.+)\n$")
    if tag ~= stream or (kind ~= "state" and kind ~= "answer") then
      return false
    end
    local state = payload ~= "-" and decode(payload) or nil
    if payload ~= "-" and not state then
      return false
    end
    take(state, kind == "answer")
    return true
  end
  function copy.request(change)
    write("do " .. stream .. " " .. json:encode(change) .. "\n")
  end
  function copy.read()
    write("read " .. stream .. "\n")
  end
  return copy
end

return Stream
