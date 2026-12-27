require("c4_shim")
local T = require("testlib")
local Fan = require("extend.fan")
local persist = require("lib.persist")

local notes = {}
function C4:SendToProxy(binding, command, params)
  notes[#notes + 1] = { binding, command, params.SPEED or params.DIRECTION or params.STATE }
end
local links = Fan.links

-- A fan that records its requests. Its state changes only when the test says so.
local current, sent, said
local function rig(speeds, own, reverses, startsAtPreset)
  current, sent, said, notes = nil, {}, nil, {}
  ShimSetCapabilities({ discrete_levels = tostring(speeds), can_reverse = reverses and "True" or "False" })
  persist:delete("Test.Preset")
  local side = {}
  function side.state()
    return current
  end
  function side.request(_, change)
    sent[#sent + 1] = change.power and change.power .. (change.press and " press" or "")
      or change.speed
      or change.reverse ~= nil and (change.reverse and "reverse" or "forward")
      or "preset " .. change.presetSpeed
    return true
  end
  function side.refuse(_, message)
    said = message
    return false
  end
  function side.unready()
    said = "unready"
    return false
  end
  local proxy = Fan.new(5001, side, { preset = not own and "Test.Preset" or nil, startsAtPreset = startsAtPreset })
  proxy:bind(function(handlers, key, handler)
    handlers[key] = handler
  end)
  return proxy
end
local function app(command, params)
  return RFP[5001](5001, command, params)
end
local function press(action)
  return RFP[links[action]](links[action], "DO_CLICK", {})
end
local function report(proxy, state)
  local previous = current
  current = state
  proxy:publish(state, previous)
end

T.section("Nothing is sent before the fan's state is known")
local proxy = rig(3)
T.falsy("a speed waits", app("SET_SPEED", { SPEED = "2" }))
T.falsy("a step waits", press("up"))
T.falsy("the cycle button waits", press("cycle"))
said = nil
T.falsy("On waits", app("ON"))
T.falsy("the Off button waits", press("off"))
T.eq("and each says why", { #sent, said }, { 0, "unready" })
T.eq("the state request has no answer", app("GET_STATE"), nil)

T.section("Control4 shows confirmed speeds and asks for the ones it offers")
report(proxy, { on = false, speed = 0 })
T.eq(
  "the first report puts the fan online and off",
  notes,
  { { 5001, "ONLINE_CHANGED", true }, { 5001, "CURRENT_SPEED", 0 } }
)
app("SET_SPEED", { SPEED = "2" })
app("SET_SPEED", { SPEED = "0" })
T.eq("speeds are requested, and 0 turns the fan off", sent, { 2, "off" })
T.eq("a request alone changes nothing shown", #notes, 2)
for _, speed in ipairs({ "4", "-1", "1.5", "fast" }) do
  T.falsy("speed " .. speed .. " is refused", app("SET_SPEED", { SPEED = speed }))
end
T.eq("and names the choices", said, "Choose a fan speed from 0 to 3.")
report(proxy, { on = true, speed = 2 })
report(proxy, { on = true, speed = 2 })
T.eq("a repeated report is not sent again", { #notes, notes[3][3] }, { 3, 2 })
T.eq("the state answer matches", app("GET_STATE"), "<fan_state><current_speed>2</current_speed></fan_state>")
app("GET_CURRENT_STATE")
T.eq("the proxy can ask for everything", { notes[4][2], notes[5][3] }, { "ONLINE_CHANGED", 2 })

T.section("A fan that is on without a speed is not shown off")
report(proxy, { on = true })
T.eq("it keeps its last speed", { proxy:showing(current), #notes }, { 2, 5 })
proxy = rig(3)
report(proxy, { on = true })
T.eq("or starts at the preset", notes[2][3], 3)
report(proxy, nil)
T.eq(
  "a lost fan goes offline and keeps its speed",
  { #notes, notes[3][2], notes[3][3] },
  { 3, "ONLINE_CHANGED", false }
)

T.section("A fan can start at its preset speed")
local atPreset = true
proxy = rig(4, false, false, function()
  return atPreset
end)
app("DESIGNATE_PRESET", { PRESET = "2" })
report(proxy, { on = false, speed = 0 })
app("ON")
app("TOGGLE")
press("on")
press("cycle")
T.eq("On, Toggle and the buttons ask for it", sent, { 2, 2, 2, 2 })
report(proxy, { on = true, speed = 4 })
app("TOGGLE")
app("OFF")
T.eq("a fan that is on still turns off", { sent[5], sent[6] }, { "off", "off" })
report(proxy, { on = false, speed = 0, onOff = true })
app("ON")
T.eq("one without speeds just turns on", sent[7], "on")
atPreset = false
report(proxy, { on = false, speed = 0 })
app("ON")
T.eq("and the setting is read each time", sent[8], "on")

T.section("Buttons step through the speeds")
proxy = rig(3)
report(proxy, { on = false, speed = 0 })
T.falsy("there is nothing below off", press("down"))
press("cycle")
report(proxy, { on = true, speed = 2 })
press("up")
press("down")
press("cycle")
report(proxy, { on = true, speed = 3 })
T.falsy("there is nothing above the top speed", press("up"))
app("CYCLE_SPEED_DOWN")
press("cycle")
for _, action in ipairs({ "on", "off", "toggle" }) do
  press(action)
end
T.eq("each asks for one change", sent, { "on", 3, 1, 3, 2, "off", "on press", "off press", "toggle press" })
RFP[200](200, "BUTTON_ACTION", { ACTION = "1" })
RFP[200](200, "BUTTON_ACTION", { ACTION = "2" })
T.eq("only a click counts as a press", #sent, 10)

T.section("A fan without speeds only turns on and off")
proxy = rig(3)
report(proxy, { on = false, speed = 0, onOff = true })
app("SET_SPEED", { SPEED = "2" })
report(proxy, { on = true, speed = 1, onOff = true })
press("cycle")
T.eq("any speed turns it on, and the cycle button turns it off", sent, { "on", "off" })

T.section("The preset speed is kept here, or on the fan when it has its own")
proxy = rig(3)
T.truthy(
  "setup names the highest speed first",
  app("GET_SETUP"):find("<speeds_count>3</speeds_count>.*<preset_speed>3<")
)
T.truthy("a preset is accepted", app("DESIGNATE_PRESET", { PRESET = "2" }))
T.eq("and shown", notes[1], { 5001, "PRESET_SPEED", 2 })
T.eq("and kept", Fan.new(5001, { state = function() end }, { preset = "Test.Preset" }):preset(), 2)
T.falsy("speed 4 is no preset", app("DESIGNATE_PRESET", { PRESET = "4" }))
T.eq("and names the choices", said, "Choose a preset speed from 1 to 3.")
proxy = rig(3, true)
report(proxy, { on = false, speed = 0, presetSpeed = 1 })
app("DESIGNATE_PRESET", { PRESET = "2" })
T.eq("the fan is asked and nothing is shown yet", { sent, #notes, persist:get("Test.Preset") }, { { "preset 2" }, 3 })
T.eq("the first report showed the fan's own", notes[3], { 5001, "PRESET_SPEED", 1 })
report(proxy, { on = false, speed = 0, presetSpeed = 2 })
T.eq("then its answer is shown", notes[4], { 5001, "PRESET_SPEED", 2 })

T.section("A fan that can turn in reverse")
proxy = rig(3, false, true)
T.falsy("waits until its state is known", app("TOGGLE_DIRECTION"))
report(proxy, { on = true, speed = 2, reversed = false })
T.eq("the first report shows its direction", notes[#notes], { 5001, "DIRECTION", "FORWARD" })
T.truthy("setup says so", app("GET_SETUP"):find("<can_reverse>true<", 1, true))
app("SET_DIRECTION", { DIRECTION = "REVERSE" })
app("TOGGLE_DIRECTION")
T.eq("both commands ask for reverse", sent, { "reverse", "reverse" })
local count = #notes
report(proxy, { on = true, speed = 3, reversed = false })
T.eq("another change says nothing of it", { #notes, notes[#notes][2] }, { count + 1, "CURRENT_SPEED" })
report(proxy, { on = true, speed = 3, reversed = true })
T.eq("its answer is shown", notes[#notes], { 5001, "DIRECTION", "REVERSE" })
app("TOGGLE_DIRECTION")
T.eq("the next one turns it forward", sent[3], "forward")
T.falsy("no other direction is sent", app("SET_DIRECTION", { DIRECTION = "UP" }))
proxy = rig(3)
report(proxy, { on = true, speed = 2 })
T.falsy("a fan that can't is refused", app("TOGGLE_DIRECTION"))
T.eq("with a reason", { said, #sent }, { "This fan can't change direction.", 0 })

T.finish()
