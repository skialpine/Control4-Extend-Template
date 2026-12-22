-- Split a stream back into its messages. Director can hand over several messages as one chunk
-- when a peer sends them close together, even where the connection names a delimiter.
local Frames = {}

-- One reader per connection. Call the result with each chunk. Every complete message goes to
-- `deliver` with its newline. A message that never ends is dropped once it passes `limit` bytes.
function Frames.reader(deliver, limit)
  local rest = ""
  return function(chunk)
    local data = rest .. chunk
    rest = data:match("[^\n]*$")
    if #rest > (limit or 65536) then
      rest = ""
    end
    for frame in data:gmatch("[^\n]*\n") do
      deliver(frame)
    end
  end
end

return Frames
