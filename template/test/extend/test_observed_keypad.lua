-- A keypad on Control4's keypad proxy: its buttons, its events, and lending and returning a button's light.
require("c4_shim")
require("lib.utils")
local persist = require("lib.persist")
local Keypads = require("extend.observed_keypad")
local Lights = require("extend.keypad_lights")

local function button(id, name, slots, behavior, on, off, current)
  return ("<KEYPAD_BUTTON_INFO><BUTTON_ID>%d</BUTTON_ID><NAME>%s</NAME><ENGRAVING/><LED_BEHAVIOR>%s</LED_BEHAVIOR>"):format(
    id,
    name,
    behavior
  ) .. ("<ON_COLOR>%s</ON_COLOR>%s<CURRENT_COLOR>%s</CURRENT_COLOR><SLOTS>%d</SLOTS></KEYPAD_BUTTON_INFO>"):format(
    on,
    off and "<OFF_COLOR>" .. off .. "</OFF_COLOR>" or "<OFF_COLOR/>",
    current,
    slots
  )
end
local answers = {
  [11] = button(2, "Tom &amp; Jo", 2, "2", "0000FF", "000000", "0000ff")
    .. button(0, "Lamp", 2, "0", "00ff00", nil, ""),
  [21] = "",
}
function SendUIRequest(device, command)
  assert(command == "GET_PROPERTIES")
  if device == 31 then
    error("not available")
  end
  return "<State><BUTTON_LIST_INFO>" .. answers[device] .. "</BUTTON_LIST_INFO></State>"
end
function C4:GetDevices(filter)
  assert(filter.C4iNames == "keypad_proxy.c4i")
  local rows = {}
  for _, id in ipairs({ 11, 21, 31 }) do
    rows[tostring(id)] = { deviceName = "Pad", protocol = { [tostring(id - 1)] = { driverFileName = "pad.c4z" } } }
  end
  return rows
end

-- Only a keypad that has buttons is found. They come from top to bottom.
local found = {}
Keypads.each(function(keypad)
  found[#found + 1] = keypad
end)
assert(#found == 1 and found[1].proxy == 11 and found[1].owner == 10 and found[1].file == "pad.c4z")
local lamp, jo = unpack(found[1].buttons)
assert(lamp.id == 0 and lamp.name == "Lamp" and lamp.slots == 2 and lamp.on == "00ff00" and not lamp.off)
assert(jo.id == 2 and jo.name == "Tom & Jo" and jo.on == "0000ff" and jo.behavior == "2" and not lamp.current)

-- An answer that is cut off, or lacks a button's place or size, gives no buttons at all.
local whole = answers[11]
local request = SendUIRequest
for _, broken in ipairs({ (whole:gsub("<BUTTON_ID>2</BUTTON_ID>", "")), (whole:gsub("<SLOTS>2</SLOTS>", "", 1)) }) do
  answers[11] = broken
  assert(#Keypads.buttons(11) == 0)
end
answers[11] = whole
function SendUIRequest(...)
  return request(...):sub(1, -60)
end
assert(#Keypads.buttons(11) == 0)
SendUIRequest = request
assert(#Keypads.buttons(11) == 2)

local events = Keypads.events(2)
assert(events.up == 5200 and events.down == 5201 and table.concat(events.taps, ",") == "5202,5203,5204")

local sent = {}
function C4:SendToDevice(id, _, p)
  sent[#sent + 1] = id .. "/" .. p.BUTTON_ID .. " " .. (p.LED_BEHAVIOR or p.CURRENT_COLOR)
end
local function expect(text)
  local got = table.concat(sent, ", ")
  assert(got == text, got)
  sent = {}
end
local light = { on = "ff0000", off = "110000", lit = true }
-- It stops following what it followed, then takes only the color to show.
assert(Lights.show(11, 2, light, true))
expect("11/2 10, 11/2 ff0000")
light.lit = false
assert(Lights.show(11, 2, light, true) and Lights.show(11, 2, light, true))
expect("11/2 110000")
-- A button without an off color goes dark. A button that isn't there is left alone.
assert(Lights.show(11, 0, { lit = false }, true) and not Lights.show(11, 1, light, true))
expect("11/0 10, 11/0 000000")
-- The color comes back before the light follows anything again.
Lights.restore(11, 2)
Lights.restore(11, 0)
expect("11/2 0000ff, 11/2 2, 11/0 000000, 11/0 0")
ShimFireTimers()
assert(not next(persist:get("KeypadLights")))
