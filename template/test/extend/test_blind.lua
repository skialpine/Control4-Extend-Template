require("c4_shim")
local T = require("testlib")
local clock = require("c4_fixtures").virtualClock()
local Blind = require("extend.blind")

local notes, sent, reads, refuse = {}, {}, 0, nil
function C4:SendToProxy(binding, command, params)
  notes[#notes + 1] = { binding, command, params }
end
local function noted(command, field)
  local found = {}
  for _, note in ipairs(notes) do
    if note[2] == command then
      found[#found + 1] = note[3][field]
    end
  end
  return found
end
local said
local blind = Blind.new(5001, {
  refuse = function(_, message)
    said = message
  end,
  unready = function()
    said = "unready"
  end,
  request = function(_, change, refused)
    sent[#sent + 1] = change.op .. (change.level and " " .. change.level or "")
    refuse = refused
  end,
  read = function()
    reads = reads + 1
  end,
})
blind:start()
blind:bind(function(handlers, key, handler)
  handlers[key] = handler
end)
local function app(command, params)
  return RFP[5001](5001, command, params)
end
local function report(fields, source, answer)
  local state = { position = true, go = true, stop = true, ends = true }
  for key, value in pairs(fields) do
    state[key] = value
  end
  blind:publish(state, nil, source or "bedroom", answer)
end

T.section("Nothing is sent before the blind's state is known")
app("UP")
T.eq("a command waits", #sent, 0)

T.section("The proxy shows what the blind reports and asks for what it takes")
report({ level = 0, type = 4, movement = 4 })
T.eq("where it is", noted("STOPPED", "LEVEL"), { 0 })
T.eq("that it stops", noted("SET_CAN_STOP", "CAN_STOP"), { true })
T.eq("and its type and movement", { noted("SET_TYPE", "TYPE"), noted("SET_MOVEMENT", "MOVEMENT") }, { { 4 }, { 4 } })
report({ level = 0, type = 4, movement = 4 })
T.eq("the type is set once, so one chosen in Composer stays", #noted("SET_TYPE", "TYPE"), 1)
app("SET_LEVEL_TARGET", { LEVEL_TARGET = "60" })
app("UP")
app("DOWN")
app("STOP")
T.eq("levels, ends and a stop", sent, { "go 60", "open", "close", "stop" })

T.section("Movement is followed")
report({ level = 0 }, nil, true)
notes = {}
report({ level = 10, target = 80, moving = "opening" })
T.eq("a blind moved elsewhere shows its travel", noted("MOVING", "LEVEL_TARGET"), { 80 })
T.eq("and its direction is kept", blind.direction, "opening")
report({ level = 80 })
T.eq("it stops where it arrives", noted("STOPPED", "LEVEL"), { 80 })

T.section("A refused request leaves the blind where it is")
notes = {}
app("SET_LEVEL_TARGET", { LEVEL_TARGET = "20" })
refuse()
clock.run(1000)
report({ level = 80 }, nil, true)
T.eq("it is shown stopped there", noted("STOPPED", "LEVEL")[1], 80)

T.section("Another blind starts afresh, and a lost one takes nothing")
notes = {}
report({ level = 30, stop = false }, "kitchen")
T.eq("the new blind has no stop", noted("SET_CAN_STOP", "CAN_STOP"), { false })
T.eq("and no direction yet", blind.direction, nil)
blind:publish(nil)
local count = #sent
app("UP")
T.eq("a lost blind is sent nothing", #sent, count)

T.section("One button steps the blind")
local function press()
  sent = {}
  RFP[203](203, "DO_CLICK", {})
  return sent[1]
end
press()
T.eq("nothing goes to a lost blind", { #sent, said }, { 0, "unready" })
report({ level = 40 }, "office", true)
press()
T.eq("partway, it can't tell which way", { #sent, said:match("partway") }, { 0, "partway" })
report({ level = 0 }, "office", true)
T.eq("closed, it opens", press(), "open")
report({ level = 20, target = 100, moving = "opening" }, "office")
T.eq("moving, it stops", press(), "stop")
report({ level = 30 }, "office", true)
T.eq("then it goes back", press(), "close")

T.finish()
