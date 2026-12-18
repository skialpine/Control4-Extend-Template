-- Exercise actual marketplace parsing with both assigned and opaque button IDs.
require("c4_shim")
local codec = require("ha.codec")
local contract = require("ha.gesture-contract")
local Paddles = require("extend.paddles")
local Publisher = require("extend.publisher")
local Endpoint = require("extend.endpoint")
local fired = {}
function C4:FireEventByID(id)
  fired[#fired + 1] = ShimEvents()[id].name
end

local function exercise(assigned)
  local endpoint = Endpoint.new()
  local session = endpoint:select("sample control")
  local publisher, definitions, ready
  local attrs = {
    bridge_session_id = "sample-session",
    bridge_sources = {},
    bridge_buttons = {},
  }
  for i, side in ipairs({ "Top", "Bottom" }) do
    local id = assigned and side:lower() or ("button_sample_" .. i)
    local button = { id = id, label = side .. " Button", gestures = {} }
    for count, name in ipairs({ "Single", "Double", "Triple" }) do
      button.gestures[count] = {
        id = "press_" .. count,
        kind = "press",
        press_count = count,
        label = name .. " tap",
      }
    end
    if not assigned then
      table.insert(button.gestures, { id = "hold_start", kind = "hold_start", label = "Hold" })
      table.insert(button.gestures, { id = "release", kind = "release", label = "Release" })
    end
    attrs.bridge_buttons[i] = button
    attrs.bridge_sources[i] = { id = "source_" .. i, button_id = id, ready = true, availability = "available" }
  end

  local function refresh()
    definitions, ready = contract.capabilities(codec.decode(codec.encode(attrs)))
    assert(definitions and ready)
    publisher = assigned and Paddles.new(endpoint) or Publisher.new(endpoint, "Sample buttons")
    if not assigned then
      for key, definition in pairs(definitions) do
        assert(not definition.role, "a display label cannot assign a native paddle")
        publisher:declare(key, definition.name)
      end
    end
  end
  refresh()
  local time = "2026-01-01T00:00:00.000Z"
  local frame = { state = time, attributes = attrs }
  local function deliver()
    local sequence, key = contract.history(frame, definitions, true)
    if not sequence then
      return false
    end
    local occurrence = assert(definitions[key])
    assert(ready[occurrence.button_id] and contract.programmable(occurrence))
    if occurrence.role then
      key = assert(Paddles.tap(occurrence.role, occurrence.press_count))
    end
    return publisher:publish(session, sequence, key)
  end

  attrs.gesture_session_id = attrs.bridge_session_id
  attrs.gesture_occurred_at = time
  local start = #fired
  for i, button in ipairs(attrs.bridge_buttons) do
    local side = i == 1 and "Top" or "Bottom"
    for index, gesture in ipairs(button.gestures) do
      attrs.button_id, attrs.gesture_id = button.id, gesture.id
      attrs.event_type, attrs.press_count = gesture.kind, gesture.press_count
      attrs.gesture_sequence = #fired - start + 1
      attrs.gesture_event_id = attrs.gesture_session_id .. ":" .. attrs.gesture_sequence
      if #fired == start then
        assert(not deliver())
        assert(endpoint:observe(session, nil, 0))
      end
      assert(deliver() and not deliver())
      local label = assigned and ({ "Single Tap", "Double Tap", "Triple Tap" })[index]
        or ({ "1 tap", "2 taps", "3 taps", "Hold", "Release" })[index]
      assert(fired[#fired] == side .. (assigned and " " or " - ") .. label)
    end
  end
  session = endpoint:reconnect()
  assert(endpoint:observe(session, nil, contract.history(frame, definitions, false)))
  local total = assigned and 6 or 10
  assert(not deliver() and #fired - start == total)

  -- Drop one capability, reorder the buttons and bring it back.
  local saved = publisher.ids
  local bottom = attrs.bridge_buttons[2]
  local double = table.remove(bottom.gestures, 2)
  attrs.bridge_buttons[1], attrs.bridge_buttons[2] = bottom, attrs.bridge_buttons[1]
  attrs.button_id, attrs.gesture_id = bottom.id, double.id
  attrs.event_type, attrs.press_count = double.kind, double.press_count
  attrs.gesture_sequence = total + 1
  attrs.gesture_event_id = attrs.gesture_session_id .. ":" .. attrs.gesture_sequence
  refresh()
  assert(not deliver() and #fired - start == total)
  table.insert(bottom.gestures, 1, double)
  refresh()
  attrs.gesture_sequence = total + 2
  attrs.gesture_event_id = attrs.gesture_session_id .. ":" .. attrs.gesture_sequence
  for key, id in pairs(saved) do
    assert(publisher.ids[key] == id, key)
  end
  assert(deliver() and not deliver() and #fired - start == total + 1)
  assert(fired[#fired] == (assigned and "Bottom Double Tap" or "Bottom - 2 taps"))
end

exercise(true)
exercise(false)
print("HA contract verified assigned taps, named gestures and capability restoration without replay")
