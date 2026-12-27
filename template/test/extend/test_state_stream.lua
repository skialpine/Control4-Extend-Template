require("c4_shim")
local T = require("testlib")
local Stream = require("extend.state_stream")

local state, emit, asked, stopped = nil, nil, {}, 0
local channel = {
  watch = function(deliver)
    emit = deliver
    return function()
      stopped = stopped + 1
    end, function()
      return state
    end
  end,
  command = function(request)
    asked[#asked + 1] = request.op
    return request.op ~= "jump"
  end,
}
local copy, taken = nil, {}
local source = Stream.source(channel, "s1", function(frame)
  copy.receive(frame)
end)
copy = Stream.copy("s1", function(frame)
  source.receive(frame)
end, function(value, answer)
  taken[#taken + 1] = { value and value.level or "unknown", answer }
end)

T.section("The copy gets each whole state")
T.falsy("nothing is taken before the stream is offered", source.receive("read s1\n"))
source.offer()
T.eq("a device that isn't known yet says so", taken, { { "unknown", true } })
copy.request({ op = "open" })
T.eq("and is sent nothing", #asked, 0)
state = { level = 40 }
emit(state)
copy.read()
T.eq("a report and an answer are told apart", { taken[2], taken[3] }, { { 40, false }, { 40, true } })

T.section("Only the device's own requests pass")
copy.request({ op = "open" })
T.eq("a request reaches the device", asked, { "open" })
for _, frame in ipairs({ "do s2 {}\n", "do s1 [\n", "do s1 1\n", "read s2\n", "set s1 5\n" }) do
  T.falsy(frame:gsub("\n", "") .. " is refused", source.receive(frame))
end
T.falsy("so is one the device refuses", source.receive('do s1 {"op":"jump"}\n'))
for _, frame in ipairs({ "state s2 {}\n", "state s1 [\n", "other s1 {}\n" }) do
  T.falsy("the copy refuses " .. frame:gsub("\n", ""), copy.receive(frame))
end
T.eq("and keeps its state", #taken, 3)
channel.command = nil
T.falsy("a device that may only be read takes no request", source.receive('do s1 {"op":"open"}\n'))
source.close()
source.close()
T.eq("closing stops once", { stopped, source.receive("read s1\n") }, { 1, false })

T.finish()
