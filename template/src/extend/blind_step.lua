-- What one button does next on a blind: stop it while it moves, open it when closed, close it when open, and
-- otherwise turn it back from the way it last moved. Returns "open", "close" or "stop", or nil for a blind
-- partway whose last direction isn't known. The level is 0 closed to 100 open.
return function(level, moving, direction)
  if moving then
    return "stop"
  elseif level == 0 then
    return "open"
  elseif level == 100 then
    return "close"
  end
  return direction and (direction == "opening" and "close" or "open") or nil
end
