-- Borrow the button lights of an older Control4 keypad (control4_keypad_kpz-*.c4i)
-- and give them back as they were. The keypad keeps its own wiring. It takes these
-- commands directly, as Composer sends them. Buttons are numbered as in its driver,
-- from 0: a two-button keypad has 0 and 2.
require("drivers-common-public.global.handlers")
require("drivers-common-public.global.timer")
local persist = require("lib.persist")
local M = {}
local SLOT = "KeypadLights"
local shown, idle = {}, {}

local function variable(button)
  return 1000 + button
end

local function key(device, button)
  return device .. "/" .. button
end

-- The keypad's saved settings. Nothing else reports them to a driver, and the state
-- variable can disagree with the light, so go by the color it last showed.
local function read(device)
  local items = C4:GetProjectItems("PROXIES", "NO_ROOT_TAGS") or ""
  local _, at = items:find("<id>" .. device .. "</id>", 1, true)
  if not at then
    return {}
  end
  local item = items:sub(at + 1, (items:find("<item>", at, true) or 0) - 1)
  local result = {}
  for info in XMLDecode(item:match("<state>(.-)</state>") or ""):gmatch("<ButtonInfo>(.-)</ButtonInfo>") do
    local function field(name)
      return info:match("<" .. name .. ">([^<]*)</" .. name .. ">")
    end
    local button, on, off = tonumber(field("ButtonNum")), field("LedOnColor"), field("LedOffColor")
    local follow, current = field("FollowBoundColor"), field("LedCurColor")
    if button and on and off and #on == 6 and #off == 6 and follow then
      local lit = field("CurState") == "True"
      if on ~= off and (current == on or current == off) then
        lit = current == on
      end
      result[button] = { on = on, off = off, lit = lit, follow = follow == "True" }
    end
  end
  return result
end

local function follow(device, button, value)
  C4:SendToDevice(device, "SET_FOLLOW_BOUND_COLOR", { FOLLOW = value and "True" or "False", BUTTON_ID = button })
end

local function light(device, button, lit)
  C4:SetDeviceVariable(device, variable(button), lit and "1" or "0")
end

local function paint(device, button, value)
  C4:SendToDevice(device, "SET_LED_ON", { COLOR = value.on, BUTTON_ID = button })
  C4:SendToDevice(device, "SET_LED_OFF", { COLOR = value.off, BUTTON_ID = button })
  -- A new color only shows when the light next changes.
  light(device, button, not value.lit)
  light(device, button, value.lit)
end

-- Show value.on or value.off. The first call for a button saves its own settings.
-- Returns false, changing nothing, if they can't be read.
function M.show(device, button, value)
  local id = key(device, button)
  idle[id] = nil
  local saved = persist:get(SLOT, {})
  if not saved[id] then
    local own = read(device)[button]
    if not own then
      return false
    end
    own.device, own.button = device, button
    saved[id] = own
    persist:set(SLOT, saved)
  end
  local last = shown[id]
  shown[id] = { on = value.on, off = value.off, lit = value.lit }
  if not last then
    -- Otherwise what the keypad is linked to would replace the colors.
    follow(device, button, false)
    -- It can still turn the light on or off. Put it back.
    RegisterVariableListener(device, variable(button), function(_, _, state)
      local want = shown[id]
      if want and (state == "1" or state == "True") ~= want.lit then
        light(device, button, want.lit)
      end
    end)
  end
  if not last or last.on ~= value.on or last.off ~= value.off then
    paint(device, button, value)
  elseif last.lit ~= value.lit then
    light(device, button, value.lit)
  end
  return true
end

local function giveBack(own)
  local device, button = own.device, own.button
  local id = key(device, button)
  if shown[id] then
    UnregisterVariableListener(device, variable(button))
  end
  shown[id], idle[id] = nil, nil
  paint(device, button, own)
  -- Last, since this makes the keypad ask its own link for colors.
  follow(device, button, own.follow)
end

-- Give one button back.
function M.restore(device, button)
  local saved = persist:get(SLOT, {})
  local own = saved[key(device, button)]
  if own then
    giveBack(own)
    saved[key(device, button)] = nil
    persist:set(SLOT, saved)
  end
end

-- Give back every borrowed button of a device, or of all devices when nil, that is
-- not shown again within ms. The wait keeps a brief disconnection from flashing them.
function M.release(device, ms)
  for id, own in pairs(persist:get(SLOT, {})) do
    if not device or own.device == device then
      idle[id] = true
    end
  end
  SetTimer("Extend.KeypadLights." .. tostring(device), ms, function()
    M.restoreAll(device, true)
  end)
end

function M.restoreAll(device, onlyIdle)
  for id, own in pairs(persist:get(SLOT, {})) do
    if (not device or own.device == device) and (not onlyIdle or idle[id]) then
      M.restore(own.device, own.button)
    end
  end
end

-- Call from OnDriverDestroyed. It runs before a deletion, but also before an update
-- or a reboot, when a command may be lost. So the saved settings stay for the next
-- start, which calls release(nil, ms) to give back what nothing shows again.
function M.stop()
  for _, own in pairs(persist:get(SLOT, {})) do
    giveBack(own)
  end
end

return M
