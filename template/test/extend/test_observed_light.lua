require("c4_shim")
local T = require("testlib")
local Observed = require("extend.observed_light")
local POWER, LEVEL, COLOR = Observed.POWER, Observed.LEVEL, Observed.COLOR

local function caps(fields)
  local parts = {}
  for name, value in pairs(fields) do
    parts[#parts + 1] = "<" .. name .. ">" .. value .. "</" .. name .. ">"
  end
  return Observed.capabilities("<DynamicCapabilities>" .. table.concat(parts) .. "</DynamicCapabilities>", 21)
end
local full = caps({
  dimmer = "True",
  ramp_level = "True",
  brightness_rate_max = "9000",
  supports_brightness_stop = "True",
  supports_color = "True",
  supports_color_stop = "True",
  supports_color_correlated_temperature = "True",
  color_correlated_temperature_min = "2000",
  color_correlated_temperature_max = "6500",
  color_rate_min = "100",
  color_rate_max = "8000",
})
local dimmer = caps({ dimmer = "True", ramp_level = "False" })
local switch = caps({ dimmer = "False" })

T.section("A light's state comes from its own variables")
local state = Observed.state({ [POWER] = "1", [LEVEL] = "40", [COLOR] = "0.3127,0.3290,1" }, full, true)
T.eq("a color light reports level and white", state.report, {
  kind = "push",
  on = true,
  level = 0.4,
  color = { x = 0.3127, y = 0.3290, mode = "cct" },
})
T.eq(
  "and what it can do",
  { state.device.dims, state.device.color, state.device.cct, state.device.fade.maxMs },
  { true, true, { minK = 2000, maxK = 6500 }, 9000 }
)
state = Observed.state({ [POWER] = "0", [LEVEL] = "0" }, full, true)
T.eq("without a color reading it offers no color", { state.device.color, state.device.cct }, { false, nil })
T.eq("though it can show one", Observed.shows(full), {
  color = true,
  cct = { minK = 2000, maxK = 6500 },
  fade = { kind = "device", maxMs = 9000 },
})
T.eq(
  "a dimmer without ramps changes at once",
  { Observed.shows(dimmer).color, Observed.shows(dimmer).fade.kind },
  { false, "own" }
)
state = Observed.state({ [POWER] = "1", [LEVEL] = "0" }, dimmer, true)
T.eq("a dimmer on at no level is not ready", { state.ready, state.reachable, state.report }, { false, true, nil })
state = Observed.state({ [POWER] = "True" }, switch, true)
T.eq("a switch needs no level", { state.report.on, state.report.level }, { true, nil })
state = Observed.state({ [POWER] = "0", [LEVEL] = "0" }, dimmer, false)
T.eq("before a wireless light reports, its state is unknown", { state.ready, state.reachable }, { false, false })
for _, raw in ipairs({ "0.9,0.9,0", "x,0.3,0", "0.3,0.3,2", "", ("1"):rep(200) }) do
  state = Observed.state({ [POWER] = "1", [LEVEL] = "40", [COLOR] = raw }, full, true)
  T.eq("the color '" .. raw:sub(1, 12) .. "' is not used", state.report.color, nil)
end
T.eq(
  "capabilities that are not XML are empty",
  { Observed.capabilities("no", 21), Observed.capabilities(nil, 21) },
  { {}, {} }
)

T.section("A deprecated ramp capability is read from the light's setup")
local request = SendUIRequest
function SendUIRequest(device, name)
  T.eq("the light itself is asked", { device, name }, { 21, "GET_SETUP" })
  return "<setup><ramp_level>True</ramp_level><brightness_rate_max>5000</brightness_rate_max></setup>"
end
local asked = caps({ dimmer = "True" })
SendUIRequest = request
state = Observed.state({ [POWER] = "1", [LEVEL] = "40" }, asked, true)
T.eq("and its answer is used", { state.controls.ramp, state.device.fade.maxMs }, { true, 5000 })

T.section("Commands become ones the light takes")
local color = Observed.state({ [POWER] = "1", [LEVEL] = "40", [COLOR] = "0.3127,0.3290,0" }, full, true)
local plain = Observed.state({ [POWER] = "1", [LEVEL] = "40" }, dimmer, true)
local onOff = Observed.state({ [POWER] = "1" }, switch, true)
local function routed(light, command, params, preset)
  return { Observed.route(light, command, params or {}, preset) }
end
T.eq("power is passed on", routed(color, "DYNAMIC_ON"), { "on", "ON" })
T.eq("a level", routed(color, "SET_LEVEL", { LEVEL = "30" }), { "level", "SET_LEVEL", { LEVEL = 30 } })
T.eq(
  "a ramp",
  routed(color, "RAMP_TO_LEVEL", { LEVEL = "30", TIME = "2000" }),
  { "ramp", "RAMP_TO_LEVEL", { LEVEL = 30, TIME = 2000 } }
)
T.eq(
  "the On preset lets the light choose its level",
  routed(color, "SET_BRIGHTNESS_TARGET", {
    LIGHT_BRIGHTNESS_TARGET = "80",
    LIGHT_BRIGHTNESS_TARGET_PRESET_ID = "1",
  }),
  { "on", "ON", nil, 1 }
)
T.eq(
  "the Off preset its fade",
  routed(color, "SET_BRIGHTNESS_TARGET", {
    LIGHT_BRIGHTNESS_TARGET = "0",
    LIGHT_BRIGHTNESS_TARGET_PRESET_ID = "2",
    RATE = "4000",
  }),
  { "off", "OFF" }
)
T.eq(
  "a color, with its time fitted to the light",
  routed(color, "SET_COLOR_TARGET", {
    LIGHT_COLOR_TARGET_X = "0.64",
    LIGHT_COLOR_TARGET_Y = "0.33",
    RATE = "20",
  })[3],
  {
    LIGHT_COLOR_TARGET_X = 0.64,
    LIGHT_COLOR_TARGET_Y = 0.33,
    LIGHT_COLOR_TARGET_MODE = 0,
    LIGHT_COLOR_TARGET_RATE = 100,
    LIGHT_COLOR_TARGET_COLOR_RATE = 100,
    RATE = 100,
  }
)
T.eq(
  "a white in the light's range",
  routed(color, "SET_COLOR_TARGET", {
    LIGHT_COLOR_TARGET_COLOR_CORRELATED_TEMPERATURE = "2700",
  })[3],
  { LIGHT_COLOR_TARGET_COLOR_CORRELATED_TEMPERATURE = 2700, LIGHT_COLOR_TARGET_MODE = 1 }
)
T.eq("a stop", routed(color, "SET_COLOR_STOP"), { "stop", "SET_COLOR_STOP" })

T.section("A command the light can't take says why")
local refused = {
  { "unreachable", nil, "ON" },
  { "unreachable", Observed.state({}, full, true), "ON" },
  { "level", color, "SET_LEVEL", { LEVEL = "120" } },
  { "rate", color, "RAMP_TO_LEVEL", { LEVEL = "30", TIME = "9001" } },
  { "ramp", plain, "RAMP_TO_LEVEL", { LEVEL = "30", TIME = "2000" } },
  { "onOff", onOff, "RAMP_TO_LEVEL", { LEVEL = "30", TIME = "0.5" } },
  { "color", plain, "SET_COLOR_TARGET", { LIGHT_COLOR_TARGET_X = "0.64", LIGHT_COLOR_TARGET_Y = "0.33" } },
  { "color", color, "SET_COLOR_TARGET", { LIGHT_COLOR_TARGET_COLOR_CORRELATED_TEMPERATURE = "9000" } },
  { "color", color, "SET_COLOR_TARGET", { LIGHT_COLOR_TARGET_X = "0.64" } },
  { "color", color, "SET_COLOR_TARGET", { LIGHT_COLOR_TARGET_X = "0.64", LIGHT_COLOR_TARGET_Y = "0.33", RATE = "x" } },
  { "stop", plain, "SET_COLOR_STOP" },
  { "command", color, "PUSH_SCENE" },
}
for _, case in ipairs(refused) do
  T.eq(case[3] .. " is refused: " .. case[1], routed(case[2], case[3], case[4]), { nil, case[1] })
end
T.eq(
  "only light commands are handled",
  { Observed.handles("TOGGLE"), Observed.handles("SET_COLOR_TARGET"), Observed.handles("PUSH_SCENE") },
  { true, true, false }
)
T.eq(
  "a log line names the level and time",
  { Observed.details("RAMP_TO_LEVEL", { LEVEL = 30, TIME = 2000 }), Observed.details("ON", {}) },
  { " 30% over 2000 ms", "" }
)

T.section("What a light can show travels as text")
for _, light in ipairs({ full, dimmer }) do
  T.eq("it reads back the same", Observed.parse(Observed.describe(Observed.shows(light))), Observed.shows(light))
end
for _, text in ipairs({ "", "2 0 0 0", "1 6500 2000 0", "1 2000 6500", "1 2000 6500 0 1" }) do
  T.eq("'" .. text .. "' is refused", Observed.parse(text), nil)
end

local white = { x = 0.3127, y = 0.329, mode = "cct" }
T.eq("and so does a color", Observed.color(Observed.text(white), true, true), white)

T.section("Another driver can follow and drive a color light")
local clock = require("c4_fixtures").virtualClock()
local Settle = require("extend.settle")
local vars, ordered, seen = {}, {}, {}
function C4:GetVariable(device, id)
  assert(device == 21)
  return vars[id]
end
function C4:SendToDevice(device, command, params)
  assert(device == 21)
  ordered[#ordered + 1] = command .. " " .. (params.LEVEL or params.LIGHT_COLOR_TARGET_X or "")
end
function C4:GetNetworkBindingsByDevice()
  return {}
end
vars[Observed.CAPS] =
  "<DynamicCapabilities><dimmer>True</dimmer><supports_color>False</supports_color></DynamicCapabilities>"
local plain = Observed.light(21)
T.eq("a light without color", { plain.dims, plain.stop, plain.shows }, { true, "position", nil })
vars[Observed.CAPS] = "<DynamicCapabilities><dimmer>True</dimmer><ramp_level>False</ramp_level></DynamicCapabilities>"
T.truthy("one that doesn't fade", Observed.command(21, Observed.light(21))(40, 60, 2000))
T.eq("is set at once", table.remove(ordered), "SET_LEVEL 60")
vars[Observed.CAPS] = "<DynamicCapabilities><dimmer>False</dimmer></DynamicCapabilities>"
T.eq("one that reports nothing is left out", Observed.light(21), nil)
vars[POWER] = "0"
T.eq("one that only turns on and off", { Observed.light(21).dims, Observed.light(21).stop }, { false })
vars[Observed.CAPS], vars[LEVEL] = nil, "40"
T.eq("an older one is known by its level", Observed.light(21).dims, true)
vars[LEVEL], vars[POWER] = nil, nil
vars[Observed.CAPS] = "<DynamicCapabilities><dimmer>True</dimmer><ramp_level>True</ramp_level>"
  .. "<supports_color>True</supports_color><supports_color_stop>True</supports_color_stop>"
  .. "<color_rate_max>8000</color_rate_max></DynamicCapabilities>"
local light = Observed.light(21)
T.truthy("its capabilities are read once", Observed.light(21).caps == light.caps)
T.eq("one with color", { light.dims, light.stop, light.shows.color }, { true, "position", true })
vars[LEVEL], vars[POWER], vars[COLOR] = "40.4", "1", "0.64,0.33,0"
Settle.start("DIT_STARTUP")
local stop, read = Observed.watch(20, 21, light, function(_, level, shown)
  seen[#seen + 1] = level .. " " .. (shown and shown.x or "")
end)
OnWatchedVariableChanged(21, LEVEL, "40.4")
T.eq("after a restart nothing is known", { #seen, (read()) }, { 0, nil })
clock.run(40000)
T.eq("until the light has been online for a while", { seen[1], (read()) }, { "40 0.64", 40 })
vars[LEVEL] = "0.2"
OnWatchedVariableChanged(21, LEVEL, "0.2")
T.eq("a lit light is never reported off", seen[2], "1 0.64")
vars[COLOR] = "0.15,0.06,0"
OnWatchedVariableChanged(21, COLOR, vars[COLOR])
T.eq("a color change is reported with the level", seen[3], "1 0.15")
stop()
local command = Observed.command(21, light)
T.truthy("a level", command(40, 60, 0))
T.truthy("a ramp", command(40, 60, 2000))
T.truthy("a color", command(40, "color", { x = 0.64, y = 0.33, mode = "xy", ms = 0 }))
T.truthy("a stop holds the level it has", command(40, "stop"))
T.truthy("the On level", command(40, "preset", 70))
T.eq("reach the light as its own commands", ordered, {
  "SET_LEVEL 60",
  "RAMP_TO_LEVEL 60",
  "SET_COLOR_TARGET 0.64",
  "SET_COLOR_STOP ",
  "SET_LEVEL 40",
  "SET_PRESET_LEVEL 70",
})
T.falsy("a level over 100 is refused", command(40, 101, 0))
T.falsy(
  "a white is refused by a light without one",
  command(40, "color", { x = 0.3127, y = 0.329, mode = "cct", ms = 0 })
)
local plugged = Observed.command(21, { dims = false })
T.falsy("a light that only turns on and off takes no level", plugged(100, 50, 0))
T.falsy(
  "nor color, a stop or an On level",
  plugged(100, "color", {}) or plugged(100, "stop") or plugged(100, "preset", 5)
)
T.eq("nothing else was sent", #ordered, 6)
T.truthy("it does turn off", plugged(100, 0, 0))

T.finish()
