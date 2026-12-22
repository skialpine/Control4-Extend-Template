require("c4_shim")
local Frames = require("extend.frames")
local seen = {}
local function reader(limit)
  seen = {}
  return Frames.reader(function(frame)
    seen[#seen + 1] = frame
  end, limit)
end
local function expect(text)
  local actual = table.concat(seen, "|"):gsub("\n", "$")
  assert(actual == text, actual)
end

local read = reader()
read("open a\n")
expect("open a$")
-- A physical OS 3.3.0 controller delivered the first message alone and the rest together.
read("open b\nopen c\n")
expect("open a$|open b$|open c$")
-- A message may also arrive in parts.
read("op")
read("en d\nop")
expect("open a$|open b$|open c$|open d$")
read("en e\n")
expect("open a$|open b$|open c$|open d$|open e$")

-- An endless message can't grow without bound, and the reader recovers at the next one.
read = reader(8)
read("123456789")
read("\nnext\n")
expect("$|next$")

-- Each connection has its own reader, so nothing carries over.
reader()("half")
read = reader()
read("whole\n")
expect("whole$")
