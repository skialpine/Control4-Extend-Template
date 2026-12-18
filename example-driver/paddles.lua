-- Synthetic destination exercise for a rendered Finite Labs base with buttons enabled.
require("c4_shim")
local events = require("lib.events")
local Paddles = require("extend.paddles")
local Button = require("extend.buttons")
local endpoint = require("extend.endpoint").new()
local session = endpoint:select("example light")
local sequence = 0
assert(endpoint:observe(session, false, sequence))
local fired = {}
function C4:FireEventByID(id)
  fired[#fired + 1] = assert(ShimEvents()[id]).name
end

events:restoreEvents()
local publisher = Paddles.new(endpoint)
local function paddle(side)
  local currentSession, currentId
  local button = Button.new("native", 600, function(kind, count)
    if kind == "press" then
      publisher:publish(currentSession, currentId, Paddles.tap(side:lower(), count))
    end
  end)
  return function(subscription, id, now, action, count)
    if action == "press" then
      currentSession, currentId = subscription, id
      button:advance(now)
      button:classified(count)
    elseif action == "level" then
      if publisher:publish(subscription, id, "level") then
        assert(endpoint:observe(subscription, side == "Top"))
      end
    elseif publisher:publish(subscription, id, side .. "/" .. action) then
      button:edge(now, action == "down")
    end
  end
end

local index = 0
local function expect(name)
  index = index + 1
  assert(fired[index] == name, name .. " expected at " .. index)
end

-- Observed inter-pair gaps and final release-to-classification delays in ms.
-- Group spacing, same-tick edges and level placement are synthetic.
local function replay(side, groups)
  local receive = paddle(side)
  local function input(now, action, count)
    sequence = sequence + 1
    receive(session, sequence, now, action, count)
    receive(session, sequence, now, action, count)
  end
  for count, gesture in ipairs({ "Single", "Double", "Triple" }) do
    local group = groups[count]
    local now = count * 4000
    for i = 1, count do
      if i > 1 then
        now = now + group[i - 1]
      end
      input(now, "down")
      expect(side .. " Button Pushed")
      input(now, "up")
      expect(side .. " Button Released")
    end
    if count == 1 then
      input(now, "level")
      expect("Level Changes")
    end
    assert(#fired == index, "unexpected event before native classification")
    input(now + group[count], "press", count)
    expect(side .. " " .. gesture .. " Tap")
    assert(#fired == index, "extra event after native classification")
  end
  input(14000, "down")
  expect(side .. " Button Pushed")
  input(15000, "up")
  expect(side .. " Button Released")
  assert(#fired == index, "a held paddle generated a tap")
  -- Rebuild the subscription with the last triple in the snapshot.
  local old, previous = session, receive
  endpoint:disconnect()
  session = endpoint:reconnect()
  receive = paddle(side)
  receive(session, sequence + 1, 16000, "press", 3)
  assert(endpoint:observe(session, side == "Top", sequence))
  previous(old, sequence + 1, 16000, "press", 3)
  receive(session, sequence, 16000, "press", 3)
  assert(#fired == index, "replayed a gesture on reconnect")
  input(17000, "press", 3)
  expect(side .. " Triple Tap")
  assert(#fired == index)
end

replay("Bottom", { { 1654 }, { 323, 1666 }, { 293, 390, 1669 } })
replay("Top", { { 1718 }, { 366, 1725 }, { 303, 475, 1671 } })
assert(index == 38)

-- A source loses its double tap, then restores it on a different channel.
-- Destination Programming remains bound to the semantic key.
require("lib.utils")
local subscription = require("extend.subscription")
local key = Paddles.tap("bottom", 2)
local saved = publisher.ids[key]
local function subscribe(keys)
  publisher = Paddles.new(endpoint)
  assert(publisher.ids[key] == saved)
  return subscription.subscribe(41, keys, function(event)
    sequence = sequence + 1
    assert(publisher:publish(session, sequence, event))
  end)
end
local stop = subscribe({ [1] = key })
OnDeviceEvent(41, 1)
expect("Bottom Double Tap")
stop()
stop = subscribe({ [2] = "level" })
OnDeviceEvent(41, 1)
OnDeviceEvent(41, 2)
expect("Level Changes")
stop()
stop = subscribe({ [2] = "level", [3] = key })
OnDeviceEvent(41, 3)
expect("Bottom Double Tap")
stop()
assert(#fired == index)
print("11 Programming events, " .. index .. " ordered occurrences")
