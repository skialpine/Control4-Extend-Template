-- Keypads of any brand whose driver uses Control4's keypad proxy, with their buttons and events. The
-- older keypads with a driver of their own, such as control4_keypad_kpz-*.c4i, are not among them.
local Source = require("extend.source")
local Keypads = {}

local function color(value)
  return value and value:lower():match("^%x%x%x%x%x%x$")
end

-- The buttons from top to bottom. A button's ID is its top slot, counting from 0. A color is nil when the
-- keypad has none. An incomplete answer gives no buttons, since a missing one would look removed.
function Keypads.buttons(proxy)
  local ok, answer = pcall(SendUIRequest, proxy, "GET_PROPERTIES", {})
  local buttons = {}
  local list = tostring(ok and answer):match("<BUTTON_LIST_INFO>(.-)</BUTTON_LIST_INFO>") or ""
  for info in list:gmatch("<KEYPAD_BUTTON_INFO>(.-)</KEYPAD_BUTTON_INFO>") do
    local function field(name)
      return info:match("<" .. name .. ">([^<]*)</" .. name .. ">")
    end
    local id, slots = tonumber(field("BUTTON_ID")), tonumber(field("SLOTS"))
    if not id or not slots then
      return {}
    end
    buttons[#buttons + 1] = {
      id = id,
      name = XMLDecode(field("NAME") or ""),
      slots = slots,
      on = color(field("ON_COLOR")),
      off = color(field("OFF_COLOR")),
      current = color(field("CURRENT_COLOR")),
      behavior = field("LED_BEHAVIOR"),
    }
  end
  table.sort(buttons, function(a, b)
    return a.id < b.id
  end)
  return buttons
end

-- The proxy's events for a button, for extend.button_events.
function Keypads.events(id)
  local first = 5000 + 100 * id
  return { up = first, down = first + 1, taps = { first + 2, first + 3, first + 4 } }
end

-- visit(found) gets each keypad that has buttons and one physical driver: its buttons, its proxy and
-- owner IDs, driver file and row.
function Keypads.each(visit)
  Source.each("keypad_proxy.c4i", function(proxy, owner, file, row)
    local buttons = Keypads.buttons(proxy)
    if #buttons > 0 then
      visit({ buttons = buttons, proxy = proxy, owner = owner, file = file, row = row })
    end
  end)
end

return Keypads
