local change = require("extend.indicators").change
local current = { top_on = "AABBCC", attached = false }
for _, field in ipairs({ "top_on", "top_off", "bottom_on", "bottom_off" }) do
  local edit = assert(change(current, field, "ab0012"))
  assert(edit.field == field and edit.value == "AB0012" and edit.attached == nil)
end
assert(current.top_on == "AABBCC" and current.attached == false)
assert(not change(current, "top_on", "aabbcc"))
assert(change(current, "bottom_off", "000000").value == "000000")
assert(change({}, "attached", false).value == false)
assert(not change(current, "attached", "false"))
assert(not change(current, "buttons_attached", true))
assert(not change(current, "top_on", "123"))
