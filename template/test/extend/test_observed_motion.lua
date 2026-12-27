require("c4_shim")
local T = require("testlib")
local clock = require("c4_fixtures").virtualClock()
local Settle = require("extend.settle")
local Motion = require("extend.observed_motion")

local function row(proxy, name, owners)
  return { driverFileName = proxy, deviceName = name, roomName = "Den", protocol = owners }
end
local devices = {
  [31] = row("fan.c4i", "Fan", { [30] = { driverFileName = "some fan.c4z" } }),
  [41] = row("blind.c4i", "Shade", { [40] = { driverFileName = "shade.c4i" } }),
  [51] = row("blind.c4i", "Two owners", { [50] = {}, [52] = {} }),
  [61] = row("blind.c4i", "No owner", {}),
}
function C4:GetDevices()
  return devices
end
function C4:GetNetworkBindingsByDevice()
  return {}
end
local vars = { [31] = {}, [41] = {} }
function C4:GetVariable(device, id)
  return vars[device][id]
end
local function set(device, id, value)
  vars[device][id] = value
  OnWatchedVariableChanged(device, id, value)
end
local setup = {
  [31] = "<fan_setup><speeds_count>3</speeds_count><preset_speed>2</preset_speed></fan_setup>",
  [41] = "<blind_setup><has_level>True</has_level><level_discrete_control>True</level_discrete_control>"
    .. "<can_stop>True</can_stop><type>4</type><movement>1</movement>"
    .. '<levels minimum="0" maximum="100" unknown="101"><level name="Open"/></levels></blind_setup>',
}
function SendUIRequest(device, name)
  assert(name == "GET_SETUP")
  return setup[device]
end
local sent = {}
function C4:SendToDevice(device, command, params)
  sent[#sent + 1] = { device, command, params }
end
local found
local function find()
  found = {}
  Motion.each(function(item)
    found[item.proxy] = item
  end)
end
find()

T.section("Every blind and fan with one driver is found")
T.eq(
  "a fan with its speeds",
  { found[31].kind, found[31].speeds, found[31].owner, found[31].file },
  { "fan", 3, 30, "some fan.c4z" }
)
T.eq("a blind", { found[41].kind, found[41].speeds, found[41].row.deviceName }, { "blind", nil, "Shade" })
T.eq("others are left out", { found[51], found[61] }, {})

T.section("A fan's state and commands are its proxy's own")
Settle.start("DIT_STARTUP")
vars[31] = { [1000] = "0", [1001] = "0", [1003] = "2" }
local seen, count = nil, 0
local function take(state)
  seen, count = state, count + 1
end
local stop, read = found[31].watch(take)
OnWatchedVariableChanged(31, 1000, "0")
clock.run(100)
T.eq("after a restart its state isn't known", { seen, read() }, {})
count = 0
set(31, 1000, "1")
set(31, 1001, "2")
clock.run(100)
T.eq("one change is one report", { count, seen }, { 1, { on = true, speed = 2, presetSpeed = 2 } })
for _, request in ipairs({ { power = "toggle" }, { speed = 3 }, { presetSpeed = 1 } }) do
  T.truthy("a request is sent", found[31].command(request))
end
T.eq("to the fan", { sent[1][2], sent[2], sent[3] }, {
  "TOGGLE",
  { 31, "SET_SPEED", { SPEED = 3 } },
  { 31, "DESIGNATE_PRESET", { PRESET = 1 } },
})
T.falsy("any other is refused", found[31].command({ power = "explode" }))
T.falsy("a speed it doesn't have is refused", found[31].command({ speed = 4 }))
T.falsy("so is a preset it doesn't have", found[31].command({ presetSpeed = 4 }))
T.falsy("and a direction", found[31].reverses or found[31].command({ reverse = true }))
setup[31] = setup[31]:gsub("<preset", "<can_reverse>True</can_reverse><preset")
vars[31][1002], sent = "1", {}
T.eq("one that reverses says which way it turns", read().reversed, true)
T.truthy("and takes a direction", found[31].command({ reverse = false }) and found[31].command({ reverse = true }))
T.eq("as its own command", { sent[1], sent[2][3].DIRECTION }, {
  { 31, "SET_DIRECTION", { DIRECTION = "FORWARD" } },
  "REVERSE",
})
find()
T.eq("it is found as one", found[31].reverses, true)
stop()
set(31, 1001, "3")
clock.run(100)
T.eq("nothing is reported after it stops", count, 1)

T.section("A blind's state and commands are its proxy's own")
Settle.start("DIT_PROJECT")
vars[41] = {
  [1001] = "0",
  [1002] = "1",
  [1003] = "0",
  [1004] = "40",
  [1005] = "40",
  [1006] = "Curtain",
  [1007] = "Up-Down",
  [1008] = "0",
  [1009] = "0",
}
stop, read = found[41].watch(take)
T.eq("at rest", read(), {
  position = true,
  go = true,
  stop = true,
  ends = true,
  level = 40,
  type = 4,
  movement = 1,
})
vars[41][1002], vars[41][1005], vars[41][1008] = "0", "90", "1"
T.eq("moving", { read().moving, read().target }, { "opening", 90 })
vars[41][1004] = "101"
T.eq("at a level it doesn't know", read().level, nil)
sent = {}
for _, request in ipairs({ { op = "open" }, { op = "close" }, { op = "stop" }, { op = "go", level = 25 } }) do
  found[41].command(request)
end
T.eq(
  "its commands",
  { sent[1][2], sent[2][2], sent[3][2], sent[4] },
  { "UP", "DOWN", "STOP", { 41, "SET_LEVEL_TARGET", { LEVEL_TARGET = 25 } } }
)
T.falsy("a level past open is refused", found[41].command({ op = "go", level = 101 }))
stop()

T.section("A blind can use other levels, or none")
setup[41] = setup[41]:gsub('maximum="100" unknown="101"', 'maximum="255" unknown="999"')
vars[41][1004] = "51"
T.eq("they are shown as a percentage", read().level, 20)
sent = {}
found[41].command({ op = "go", level = 20 })
T.eq("and sent as its own", sent[1][3], { LEVEL_TARGET = 51 })
setup[41] = "<blind_setup><has_level>False</has_level><can_stop>False</can_stop></blind_setup>"
vars[41] = { [1001] = "0", [1003] = "0", [1004] = "1" }
T.eq("partway with no level", { read().position, read().level, read().partWay }, { false, nil, true })
vars[41][1003] = "1"
T.eq("fully open", { read().level, read().partWay }, { 100, nil })
setup[41] = nil
T.eq("a blind that doesn't answer isn't known", read(), nil)

T.finish()
