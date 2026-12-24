-- Turns the text grids in art_src/sprites.txt into .aseprite masters and sheets in assets/ (frames side by side).
-- Aseprite -b --script-param root=<repo> [--script-param force=1] --script tools/build_art.lua
-- A master that already exists is only exported again. force=1 draws every master anew and loses hand edits.
--
-- The text format, rows and columns count from 0:
--   # name [flag]   a sprite; the rows below are frame 1. mirror: each row is repeated to the right, x8: the sheet is 8 times larger
--   = breath n      next frame: frame 1 without row n, everything above it one row lower
--   = grid          next frame: its own rows. Shorter frames stand on the bottom row
--   = patch x y     next frame: frame 1 with these rows laid over it at x, y. "." keeps a pixel, "_" clears it
--   + x y           another piece of the same patch
local root, force = app.params.root .. "/", app.params.force == "1"
local colors, swatches = {}, {}
for line in io.lines(root .. "art_src/palette.txt") do
  local key, r, g, b = line:match("^(%S) (%x%x)(%x%x)(%x%x)")
  if key then
    colors[key] = app.pixelColor.rgba(tonumber(r, 16), tonumber(g, 16), tonumber(b, 16), 255)
    swatches[#swatches + 1] = Color(colors[key])
  end
end
colors["#"] = app.pixelColor.rgba(255, 255, 255, 255) -- white is not in the palette: only for icon_mono, which Android tints itself
local palette = Palette(#swatches + 1)
palette:setColor(0, Color { r = 0, g = 0, b = 0, a = 0 })
for i, swatch in ipairs(swatches) do palette:setColor(i, swatch) end

local sprites, sprite, rows = {}, nil, nil
for line in io.lines(root .. "art_src/sprites.txt") do
  line = line:gsub("%s+$", "")
  local name, flag = line:match("^# (%S+) ?(%S*)$")
  local kind, x, y = line:match("^([=+] ?%a*) ?(%d*) ?(%d*)$")
  if name then
    rows = {}
    sprite = { name = name, flag = flag, frames = { rows } }
    sprites[#sprites + 1] = sprite
  elseif kind then
    x, y = tonumber(x), tonumber(y)
    local first = sprite.frames[1]
    if kind == "= breath" then
      rows = { ("."):rep(#first[1]), table.unpack(first) }
      table.remove(rows, x + 2)
    elseif kind == "= grid" then
      rows = {}
    elseif kind == "= patch" then
      rows = { table.unpack(first) }
    end
    if kind ~= "+ " then sprite.frames[#sprite.frames + 1] = rows end
    sprite.patch = (kind == "= patch" or kind == "+ ") and { x = x, y = y } or nil
  elseif #line > 0 and sprite.patch then
    local at = sprite.patch
    local under = rows[at.y + 1]
    if not under or at.x + #line > #under then error(sprite.name .. ": a patch leaves the sprite at row " .. at.y) end
    local laid = line:gsub("()(.)", function(i, c)
      if c == "." then return under:sub(at.x + i, at.x + i) end
      return c == "_" and "." or c
    end)
    rows[at.y + 1] = under:sub(1, at.x) .. laid .. under:sub(at.x + #line + 1)
    at.y = at.y + 1
  elseif #line > 0 then
    rows[#rows + 1] = sprite.flag == "mirror" and line .. line:reverse():sub(2) or line
  end
end

for _, s in ipairs(sprites) do
  local w, h = #s.frames[1][1], 0
  for _, frame in ipairs(s.frames) do h = math.max(h, #frame) end
  local file = root .. "art_src/" .. s.name .. ".aseprite"
  local master
  if app.fs.isFile(file) and not force then
    master = app.open(file)
  else
    master = Sprite(w, h, ColorMode.RGB)
    master:setPalette(palette)
    for n, frame in ipairs(s.frames) do
      if n > 1 then master:newEmptyFrame(n) end
      local image = Image(w, h, ColorMode.RGB)
      for y, row in ipairs(frame) do
        local where = s.name .. " frame " .. n .. " row " .. y - 1
        if #row ~= w then error(where .. ": " .. #row .. " wide, not " .. w) end
        for x = 1, w do
          local c = row:sub(x, x)
          if c ~= "." then
            if not colors[c] then error(where .. ": unknown colour " .. c) end
            image:drawPixel(x - 1, h - #frame + y - 1, colors[c])
          end
        end
      end
      master:newCel(master.layers[1], n, image, Point(0, 0))
      master.frames[n].duration = 0.5
    end
    master:saveAs(file)
  end
  print(s.name .. " " .. master.width .. "x" .. master.height .. " frames " .. #master.frames)
  if s.flag == "x8" then master:resize(master.width * 8, master.height * 8) end
  app.command.ExportSpriteSheet { ui = false, type = SpriteSheetType.HORIZONTAL,
    textureFilename = root .. "assets/" .. s.name .. ".png" }
  master:close()
end
