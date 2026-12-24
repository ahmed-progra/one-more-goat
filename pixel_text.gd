class_name PixelText
extends RefCounted
## Writes English and Arabic with the two hand-made pixel fonts. The engine joins Arabic letters only for
## real font files, so they are joined here. Numbers and English words inside Arabic stay left to right.

const SPACE: int = 3
const LATIN_CELL: Vector2i = Vector2i(6, 7)
const ARABIC_CELL: Vector2i = Vector2i(12, 13) ## Two rows above a capital for dots, four below it for tails.
const RISE: int = 2
const NEVER_JOIN_ON: String = "اأإآدذرزوؤةىء"
const LEFT_TO_RIGHT: String = "0123456789+-/ABCDEFGHIJKLMNOPQRSTUVWXYZ"

var _latin: Texture2D = preload("res://assets/font.png")
var _arabic: Texture2D = preload("res://assets/font_ar.png")
var _latin_glyphs: Dictionary = (preload("res://assets/font.json") as JSON).data
var _arabic_glyphs: Dictionary = (preload("res://assets/font_ar.json") as JSON).data.glyphs
var _lines: Dictionary[String, Line] = {}

## A line ready to draw. Each glyph is x, width, place in its sheet, and 1 for the Arabic sheet.
class Line extends RefCounted:
	var wide: int = 0
	var glyphs: Array[Vector4i] = []


func wide(text: String) -> int:
	return _line(text).wide


## Can every character of this be drawn?
func knows(text: String) -> bool:
	for c: String in text:
		if c != " " and not _latin_glyphs.has(c) and not _arabic_glyphs.has(c + "0"):
			return false
	return true


## `y` is the top of a capital letter.
func write(on: CanvasItem, text: String, middle: int, y: int, colour: Color) -> void:
	var line: Line = _line(text)
	var left: int = middle - line.wide / 2
	for glyph: Vector4i in line.glyphs:
		var arabic: bool = glyph.w == 1
		var cell: Vector2i = ARABIC_CELL if arabic else LATIN_CELL
		on.draw_texture_rect_region(_arabic if arabic else _latin,
			Rect2(left + glyph.x, y - (RISE if arabic else 0), glyph.y, cell.y), Rect2(glyph.z * cell.x, 0, glyph.y, cell.y), colour)


func _line(text: String) -> Line:
	if not _lines.has(text):
		if _lines.size() > 500:
			_lines.clear()
		_lines[text] = _lay(text)
	return _lines[text]


func _lay(text: String) -> Line:
	for c: String in text:
		if _is_arabic(c):
			return _lay_arabic(text)
	var line: Line = Line.new()
	for c: String in text:
		if _latin_glyphs.has(c):
			line.glyphs.append(Vector4i(line.wide, _latin_glyphs[c][1], _latin_glyphs[c][0], 0))
			line.wide += int(_latin_glyphs[c][1]) + 1
		else:
			line.wide += SPACE
	line.wide -= 1
	return line


## From the right edge leftwards. A letter has four shapes: alone 0, joined to the one before 1, to the one after 2, both 3.
func _lay_arabic(text: String) -> Line:
	var line: Line = Line.new()
	var units: Array[String] = _units(text)
	var x: int = 0
	for i: int in units.size():
		var unit: String = units[i]
		var before: bool = i > 0 and _joins_on(units[i - 1]) and _can_be_joined(unit)
		var after: bool = i + 1 < units.size() and _joins_on(unit) and _can_be_joined(units[i + 1])
		if _is_arabic(unit[0]):
			var glyph: Array = _arabic_glyphs.get(unit + str(int(before) + 2 * int(after)), _arabic_glyphs[unit + "0"])
			x -= int(glyph[1])
			line.glyphs.append(Vector4i(x, glyph[1], glyph[0], 1))
			x -= 0 if after else 1
		elif unit == " ":
			x -= SPACE
		else:
			var word: Line = _lay(unit)
			x -= word.wide
			for glyph: Vector4i in word.glyphs:
				line.glyphs.append(glyph + Vector4i(x, 0, 0, 0))
			x -= 1
	line.wide = -x - 1
	for i: int in line.glyphs.size():
		line.glyphs[i].x -= x + 1
	return line


## Letters, with lam and alef as one, and whole numbers or English words.
static func _units(text: String) -> Array[String]:
	var units: Array[String] = []
	var i: int = 0
	while i < text.length():
		var end: int = i + 1
		if text.substr(i, 2) in ["لا", "لأ", "لإ", "لآ"]:
			end = i + 2
		while text[i] in LEFT_TO_RIGHT and end < text.length() and text[end] in LEFT_TO_RIGHT:
			end += 1
		units.append(text.substr(i, end - i))
		i = end
	return units


static func _is_arabic(c: String) -> bool:
	return c.unicode_at(0) >= 0x600 and c.unicode_at(0) <= 0x6FF


static func _can_be_joined(unit: String) -> bool:
	return _is_arabic(unit[0]) and unit not in "ء؟،"


static func _joins_on(unit: String) -> bool:
	return _can_be_joined(unit) and unit[-1] not in NEVER_JOIN_ON
