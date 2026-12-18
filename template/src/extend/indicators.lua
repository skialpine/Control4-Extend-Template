-- Prepare one explicit change. Only source feedback updates the caller's state.
local Indicators = {}

function Indicators.change(current, field, value)
  if field == "attached" then
    if type(value) ~= "boolean" then
      return nil, "Expected a boolean"
    end
  elseif field == "top_on" or field == "top_off" or field == "bottom_on" or field == "bottom_off" then
    if type(value) ~= "string" or not value:match("^%x%x%x%x%x%x$") then
      return nil, "Expected six hexadecimal digits"
    end
    value = value:upper()
  else
    return nil, "Unsupported indicator field"
  end
  if current[field] == value then
    return nil, "unchanged"
  end
  return { field = field, value = value }
end

return Indicators
