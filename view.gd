class_name View
extends Node2D
## Draws the river, back to front, from what main.gd keeps. Everything sits on whole pixels: the boat leans
## by pushing slices of it down, never by rotating. Shapes made of columns are painted once at the start.

const INK: Color = Color("1f1822")
const BITUMEN: Color = Color("3b2f3d")
const BITUMEN_LIGHT: Color = Color("5a4a58")
const REED_DARK: Color = Color("7a4e2e")
const REED: Color = Color("b57d3e")
const REED_LIGHT: Color = Color("e8c06a")
const PAPER: Color = Color("fbf0d4")
const DEEP: Color = Color("17464f")
const WATER: Color = Color("2b7a78")
const FOAM: Color = Color("6dbf9f")
const PALM_DARK: Color = Color("21452f")
const PALM: Color = Color("4b7d3a")
const LEAF: Color = Color("86b848")
const RED: Color = Color("c8393b")
const CLAY: Color = Color("e08a4f")
const DUSK: Color = Color("6a5f86")
const NIGHT: Color = Color("2f2b4d")
const MOONLIT: Color = Color("5f8fa3")
const SKIES: Array[Color] = [PAPER, PAPER, REED_LIGHT, CLAY, DUSK, NIGHT, PAPER] ## Over each town, Mosul to Basra.

const CENTRE: int = Game.CENTRE
const HALF: int = 80 ## Half the boat's width.
const HULL: int = 37 ## Its height, with the outline.
const AFLOAT: int = 18 ## The water stands this far below the rim of a level boat.
const FRAMES: Dictionary[String, int] = { ## Every sheet holds its frames side by side.
	"hen": 3, "cabbage": 3, "goat": 3, "wolf": 3, "buffalo": 3, "melon": 4, "ferryman": 4,
	"palm": 2, "bead": 2, "coin": 2, "cloud": 2, "stork": 2, "flag": 2, "hand": 2, "moon": 1,
	"mosul": 1, "tikrit": 1, "samarra": 1, "baghdad": 1, "kut": 1, "amara": 1, "basra": 1,
	"logo_en": 1, "logo_ar": 1,
}

const BILLOW: int = 38 ## A cell of the storm's picture: three sizes across, three shades down.
const BILLOWS: Array[int] = [9, 13, 18] ## Their radius.
const DUST: Array[Color] = [Color("e8c06a"), Color("d19c50"), Color("b57d3e"), Color("93602f")] ## From the sunny side of the first billows to the dark inside.

@export var game: Game

var _text: PixelText = PixelText.new()
var _art: Dictionary[String, Texture2D] = {}
var _hull: Texture2D
var _hull_wet: Texture2D
var _inside: Texture2D
var _wreck: Texture2D
var _hills: Texture2D
var _reeds: Texture2D
var _billows: Texture2D
var _depths: Array[int] = [] ## Of the hull, per column.
var _left: int = 0 ## The picture is 180 wide; a wider screen sees more river on both sides.
var _wide: int = Game.WIDTH
var _night: float = 0.0
var _tint: Color = Color.WHITE ## Night falls on everything but the boat and the dock.


func _ready() -> void:
	for sheet: String in FRAMES:
		_art[sheet] = load("res://assets/%s.png" % sheet)
	for x: int in range(-HALF, HALF + 1):
		_depths.append(roundi(34.0 * sqrt(1.0 - pow(absf(x) / HALF, 3.0))))
	_hull = _paint(HALF * 2 + 1, HULL, _hull_at)
	_hull_wet = _paint(HALF * 2 + 1, HULL, func(x: int, y: int) -> Color:
		return DEEP if _hull_at(x, y).a > 0.0 else Color.TRANSPARENT)
	_inside = _paint(149, 8, func(x: int, y: int) -> Color: return INK if y == 0 else (REED_DARK if x / 2 % 2 else BITUMEN))
	_wreck = _paint(145, 27, _wreck_at)
	_hills = _paint(360, 20, func(x: int, y: int) -> Color:
		return PALM if y >= 7 - roundi(3.0 * sin(x * TAU / 90.0) + 2.0 * sin(x * TAU * 11.0 / 360.0)) else Color.TRANSPARENT)
	_reeds = _paint(360, 9, func(x: int, y: int) -> Color: return PALM_DARK if y >= x * 7 % 4 else Color.TRANSPARENT)
	_billows = _paint(BILLOW * 3, BILLOW * 3, _billow_at)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	_wide = int(get_viewport_rect().size.x)
	_left = -int(game.position.x)
	var journey: float = game.scroll / (Game.STOP * River.LEG)
	_night = smoothstep(3.4, 4.8, journey) * (1.0 - smoothstep(5.4, 6.0, journey))
	_tint = Color.WHITE.lerp(Color(0.5, 0.5, 0.74), _night)
	_draw_sky(journey)
	_draw_bank()
	_draw_river()
	_draw_storm()
	if game.is_hidden():
		_draw_dock()
		_draw_top()
		_draw_menu()
		return
	if game.wrecked:
		draw_texture(_wreck, Vector2(CENTRE - 72, game.water() - 4 + roundi(sin(game.clock * 2.0))))
	else:
		_draw_boat()
	for thing: Game.Thing in game.things:
		_draw_thing(thing)
	if game.river.end == River.End.CAUGHT:
		_draw_storm(true)
	_draw_level()
	_draw_bubble()
	if game.banner != "":
		_draw_banner()
	_draw_dock()
	_draw_top()
	if game.seen_seconds < INF:
		_draw_seconds()
	match game.page:
		Game.Page.RIVER:
			_draw_start()
			if game.buttons().has("sail"):
				_draw_button("sail", game.words("sail"), RED)
			_draw_held()
		Game.Page.MENU, Game.Page.SURE:
			_draw_menu()
		Game.Page.END:
			_draw_end()


# --- painted once ---

static func _paint(wide: int, tall: int, colour_at: Callable) -> Texture2D:
	var image: Image = Image.create_empty(wide, tall, false, Image.FORMAT_RGBA8)
	for y: int in tall:
		for x: int in wide:
			image.set_pixel(x, y, colour_at.call(x, y))
	return ImageTexture.create_from_image(image)


## A quffa: reeds woven round the rim, bitumen below.
func _hull_at(x: int, row: int) -> Color:
	var y: int = row - 1
	var deep: int = _depths[x]
	if deep < 3:
		return INK if y > 0 and y < 6 else Color.TRANSPARENT
	if y > deep:
		return Color.TRANSPARENT
	if y == -1 or y == 4 or y == deep:
		return INK
	if y < 4:
		return REED_DARK if y == 1 + x / 3 % 2 else (REED_LIGHT if x / 3 % 2 else REED)
	if y in [6, 7] and x < 96 and x > 8 or y == deep - 3 and x < 60 and x > 14:
		return BITUMEN_LIGHT
	return BITUMEN_LIGHT if x * 13 % 17 < 5 and deep > 29 and y >= 18 + x * 5 % 6 and y < 21 + x * 5 % 6 else BITUMEN


func _wreck_at(x: int, y: int) -> Color:
	var top: int = 25 - roundi(24.0 * sqrt(1.0 - pow((x - 72) / 72.5, 2.0)))
	if y == 26:
		return FOAM
	if y < top:
		return Color.TRANSPARENT
	if y == top:
		return INK
	return BITUMEN_LIGHT if x * 13 % 17 < 4 and y < 20 else BITUMEN


## A ball of dust with the sun on its upper right.
func _billow_at(x: int, y: int) -> Color:
	var wide: float = BILLOWS[x / BILLOW]
	var at: Vector2 = Vector2(x % BILLOW - BILLOW / 2, y % BILLOW - BILLOW / 2) / wide
	if at.length() > 1.0:
		return Color.TRANSPARENT
	var lit: int = 0 if at.distance_to(Vector2(-0.30, 0.34)) > 1.04 else (2 if at.distance_to(Vector2(0.36, -0.36)) > 1.14 else 1)
	return DUST[mini(y / BILLOW + lit, DUST.size() - 1)]


# --- far away ---

func _bank() -> int:
	return game.water() - 26


func _draw_sky(journey: float) -> void:
	var bank: int = _bank()
	var part: int = clampi(int(journey), 0, SKIES.size() - 2)
	draw_rect(Rect2(_left, 0, _wide, bank), SKIES[part].lerp(SKIES[part + 1], smoothstep(0.5, 1.0, journey - part)))
	if _night > 0.4:
		for i: int in 26:
			draw_rect(Rect2(_left + hash(i) % _wide, 32 + hash(i + 100) % maxi(bank - 60, 1), 1, 1), PAPER)
	if journey < 3.9 or journey > 5.5: # down it goes on the way to Kut, and up again before Basra
		var sun: Vector2i = Vector2i(136, bank + (int(journey * 27.0) - 94 if journey < 3.9 else 14 - int((journey - 5.5) * 56.0)))
		for y: int in range(-13, 14):
			var half: int = roundi(sqrt(13.5 * 13.5 - y * y))
			draw_rect(Rect2(sun.x - half, sun.y + y, half * 2, 1), RED if journey > 2.4 and journey < 4.0 else CLAY)
	if journey > 4.0 and journey < 5.9:
		_draw_art("moon", 140, bank - 24 - int((journey - 4.0) * 34.0))
	for i: int in 3:
		var x: int = int(fposmod(i * 97.0 + 30.0 - game.scroll * 0.08 - game.clock * 1.5, _wide + 60.0)) - 30 + _left
		_draw_art("cloud", x, bank - 74 - i * 31, i % 2, _tint)
	if _night < 0.2:
		_draw_art("stork", int(fposmod(game.clock * 20.0, 700.0)) - 60 + _left, bank - 104, int(game.clock * 5.0) % 2)


func _draw_bank() -> void:
	var foot: int = _bank()
	var gone: float = game.scroll * 0.5
	_draw_band(_hills, foot, game.scroll * 0.25)
	for i: int in Game.TOWNS.size():
		var x: int = 48 + int(i * River.LEG * Game.STOP * 0.5 - gone)
		if x > _left - 50 and x < _left + _wide + 50:
			_draw_art(Game.TOWNS[i], x, foot - 1, 0, _tint)
	var first: int = floori((gone + _left - 30) / 52.0)
	for i: int in range(first, first + _wide / 52 + 3):
		var at: float = i * 52.0 + absi(i * 29) % 17
		if absf(fposmod(at - 48.0 + 210.0, 420.0) - 210.0) > 62.0: # the towns need the room
			_draw_art("palm", int(at - gone), foot + absi(i) % 3, 0, _tint)
	_draw_band(_reeds, foot, gone)


func _draw_band(picture: Texture2D, foot: int, gone: float) -> void:
	var x: int = _left - posmod(int(gone) + _left, 360)
	while x < _left + _wide:
		draw_texture(picture, Vector2(x, foot - picture.get_height()), _tint)
		x += 360


func _draw_river() -> void:
	var bank: int = _bank()
	var end: int = game.dock()
	draw_rect(Rect2(_left, bank, _wide, end - bank), WATER * _tint)
	if _night > 0.0: # moonlight behind the boat, or a dark buffalo would vanish in the dark water
		draw_rect(Rect2(_left, bank, _wide, game.rim() - bank + 12), Color(MOONLIT, _night))
	draw_rect(Rect2(_left, bank, _wide, 2), DEEP * _tint)
	for i: int in (end - bank) / 5:
		var drift: float = 0.0 if game.save.calm else sin(game.clock + i) * 3.0
		var x: int = int(fposmod(i * i * 37.0 - game.scroll * (0.55 + i * 0.03) + drift, _wide + 30)) - 25 + _left
		draw_rect(Rect2(x, bank + 5 + i * 5, 5 + (i * 5) % 13, 1), (FOAM if i % 3 == 0 else DEEP) * _tint)


# --- the storm ---

## A wall of dust behind the boat. Its billows climb up the face, and its top leans back.
## Once it has caught the boat, the same wall passes in front as well, and the boat is a shadow in it.
func _draw_storm(caught: bool = false) -> void:
	var front: int = roundi(game.dust)
	if front < _left - 50:
		return
	var foot: int = game.dock() if caught else game.rim() + 8
	if not caught: # the air is full of it, and the water mirrors it
		draw_rect(Rect2(_left, 0, _wide, foot), Color(DUST[1] * _tint, 0.3 * clampf(1.0 - (CENTRE - front) / 70.0, 0.0, 1.0)))
		for y: int in range(foot, game.dock(), 3):
			draw_rect(Rect2(_left, y, maxi(front - 8 - _left - y + foot - hash(y) % 16, 0), 2), Color(DUST[2] * _tint, 0.6))
	var climbed: float = 0.0 if game.save.calm else game.clock * 0.45
	var rows: int = foot / 12 + 3
	for deep: int in [1, 0] if caught else [2, 1, 0]:
		var balls: Array[Vector3i] = [] # middle, and which of the three sizes
		for i: int in rows:
			var up: int = int((i + fposmod(climbed, 1.0)) * 12.0) - 8
			var one: int = hash(Vector2i(i - int(climbed), deep))
			balls.append(Vector3i(front - mini(up * up / 420, 80) - deep * 19 - 14 + one % 14, foot - up, one / 16 % 3))
			if deep > 0:
				draw_rect(Rect2(_left, foot - up - 12, maxi(balls[i].x - _left, 0), 12), Color(DUST[3] * _tint, 0.72 if caught else 1.0))
		for half: int in 2: # every other one stands in front of its neighbours
			for i: int in range(posmod(int(climbed) + half, 2), rows, 2):
				draw_texture_rect_region(_billows, Rect2(balls[i].x - BILLOW / 2, balls[i].y - BILLOW / 2, BILLOW, BILLOW),
					Rect2(balls[i].z * BILLOW, deep * BILLOW, BILLOW, BILLOW), _tint)
	for i: int in 26 if caught else 12: # what flies ahead of it, and in it
		var far: float = i * 37.0 + (0.0 if game.save.calm else game.clock * (60.0 + i % 5 * 14.0) * (3.0 if caught else 1.0))
		var x: int = _left + int(fposmod(far, _wide)) if caught else front + int(fposmod(far, 90.0))
		draw_rect(Rect2(x, 30 + hash(i * 3) % maxi(foot - 34, 1), 2 + i % 4, 1), DUST[1 + i % 2] * _tint)


## Always in the same place, so the eye finds it. A pixel of river is a second.
func _draw_seconds() -> void:
	var left: int = maxi(ceili(game.seen_seconds), 0)
	var last: bool = left <= 10 and game.banner == ""
	var wide: int = _text.wide(str(left)) + (12 if last else 8)
	var y: int = game.insets.x + (36 if last else 38)
	_box(Rect2(4, y, wide, 19 if last else 15), RED if last else INK)
	_say(str(left), 4 + wide / 2, game.insets.x + 42, PAPER)
	if game.time_to_win() > 0: # not in the colour of coins
		var wins: String = game.words("time") % game.time_to_win()
		_say_on_ink(wins, 10 + wide + _text.wide(wins) / 2, game.insets.x + 42, FOAM)


# --- the boat ---

## How far the boat is pushed down here, `x` pixels right of its middle. At the limit the rim meets the water.
func _dip(x: int) -> int:
	var sway: float = 0.0 if game.save.calm else sin(game.clock * 1.6) * 1.2
	return roundi(clampf(game.lean / game.river.limit(), -1.7, 1.7) * AFLOAT * x / HALF + sway)


func _draw_boat() -> void:
	var rim: int = game.rim()
	_draw_leaning(_inside, rim - 5)
	var worst: float = absf(game.lean) / game.river.limit()
	var mood: int = int(game.clock * 1.2) % 2
	if game.is_cheering():
		mood = 3
	elif game.alarm or worst > 0.95 or game.river.is_lost() or game.seen_seconds < 10.0:
		mood = 2
	_draw_art("ferryman", CENTRE, rim - 2 + _dip(0), mood)
	var doomed: Array[int] = []
	if game.forecast != null:
		for meal: Vector2i in game.forecast.eaten:
			doomed.append(meal.y)
	for seat: int in River.SEATS:
		var x: int = game.seat_x(seat)
		var foot: int = rim + 3 + _dip(x - CENTRE)
		var kind: int = game.seen_kinds[seat]
		if seat == game.over:
			kind = game.river.waiting[game.held].x
		if kind != River.NOBODY:
			var shake: int = int(game.clock * 24.0) % 2 if seat in doomed else 0
			var off: Vector2i = Vector2i(game.shift[seat])
			_draw_someone(kind, x + off.x + shake, foot + off.y, seat in doomed or worst > 0.95, seat, off.x)
		elif game.held != Game.NONE: # room for somebody here
			var y: int = foot - 10 + int(game.clock * 3.0 + seat * 0.3) % 2
			for i: int in 3:
				draw_rect(Rect2(x - 3 + i, y + i, 7 - i * 2, 1), INK if i == 3 else PAPER)
	_draw_leaning(_hull, rim - 1, _hull_wet)
	for seat: int in River.SEATS:
		var x: int = game.seat_x(seat)
		var y: int = mini(rim + 6 + _dip(x - CENTRE), rim + AFLOAT - 8)
		if seat == game.over:
			_draw_ticket(x, y, game.river.ticket_of(game.held), true)
		elif game.seen_kinds[seat] != River.NOBODY:
			_draw_ticket(x, y, game.seen_tickets[seat], game.held != Game.NONE and game.seen_tickets[seat] == game.river.ticket_of(game.held))
		else:
			draw_rect(Rect2(x - 2, y + 4, 5, 1), REED)


## Draws a picture in slices, each as far down as the boat leans there, with the part under water in another colour.
func _draw_leaning(picture: Texture2D, top: int, wet: Texture2D = null) -> void:
	var half: int = picture.get_width() / 2
	var tall: int = picture.get_height()
	var x: int = -half
	while x <= half:
		var dip: int = _dip(x)
		var next: int = x + 1
		while next <= half and _dip(next) == dip:
			next += 1
		var dry: int = tall
		if wet != null:
			dry = clampi(AFLOAT + 1 - dip + (0 if game.save.calm else roundi(sin(x * 0.2 + game.clock * 3.0))), 0, tall)
			draw_texture_rect_region(wet, Rect2(CENTRE + x, top + dip + dry, next - x, tall - dry), Rect2(x + half, dry, next - x, tall - dry), _tint)
		draw_texture_rect_region(picture, Rect2(CENTRE + x, top + dip, next - x, dry), Rect2(x + half, 0, next - x, dry))
		if wet != null:
			var from: int = x
			var to: int = next
			while from < to and _depths[from + half] < dry:
				from += 1
			while to > from and _depths[to - 1 + half] < dry:
				to -= 1
			draw_rect(Rect2(CENTRE + from, top + dip + dry, to - from, 1), FOAM)
		x = next


func _draw_someone(kind: int, x: int, foot: int, scared: bool = false, beat: int = 0, rolling: int = 0) -> void:
	var frame: int = 2 if scared else int(game.clock * 2.0 + beat) % 2
	if kind == River.Kind.MELON:
		frame = posmod(roundi(rolling * 4.0 / Game.PITCH), 4)
	_draw_art(Game.NAMES[kind], x, foot, frame)


func _draw_ticket(x: int, y: int, stops_left: int, same: bool = false) -> void:
	var last: bool = stops_left <= 1
	var half: int = 5 if stops_left < 10 else 7
	draw_rect(Rect2(x - half, y, half * 2 + 1, 11), INK)
	draw_rect(Rect2(x - half + 1, y + 1, half * 2 - 1, 9), RED if last else (REED_LIGHT if same else PAPER))
	_say(str(stops_left), x + 1, y + 2, PAPER if last else INK)
	if same: # not by colour alone
		draw_rect(Rect2(x - half - 1, y - 1, half * 2 + 3, 1), REED_LIGHT)
		draw_rect(Rect2(x - half - 1, y + 11, half * 2 + 3, 1), REED_LIGHT)


func _draw_thing(thing: Game.Thing) -> void:
	var at: Vector2i = Vector2i(thing.at.round())
	match thing.what:
		"dot":
			draw_rect(Rect2(at.x, at.y, 2, 2), thing.colour)
		"word":
			_say_on_ink(thing.text, at.x, at.y, thing.colour)
		"coin", "bead":
			_draw_art(thing.what, at.x, at.y)
		_:
			var frame: int = 2 if thing.life == INF and thing.what != "melon" else 0
			if not thing.wet:
				_draw_art(thing.what, at.x, at.y, frame)
				return
			var sheet: Texture2D = _art[thing.what]
			var wide: int = sheet.get_width() / FRAMES[thing.what]
			var seen: int = sheet.get_height() * 6 / 10 + roundi(sin(game.clock * 3.0 + at.x) * 1.5)
			draw_texture_rect_region(sheet, Rect2(at.x - wide / 2, at.y - seen, wide, seen), Rect2(wide * frame, 0, wide, seen))
			draw_rect(Rect2(at.x - wide / 2 - 1, at.y, wide + 2, 1), FOAM)


# --- what the player needs to know ---

## A carpenter's level. The solid mark is the boat now, the hollow one is the boat after the next stop.
func _draw_level() -> void:
	var river: River = game.river
	if game.wrecked or game.banner != "" or river.is_over() or river.moves.is_empty() and game.over < 0:
		return
	var y: int = game.rim() - 94
	draw_rect(Rect2(CENTRE - 75, y, 151, 11), INK)
	for step: int in range(-10, 11):
		var x: int = CENTRE + step * 7
		if absi(step) > river.limit():
			draw_rect(Rect2(x - 3, y + 1, 7, 9), RED)
		else:
			draw_rect(Rect2(x, y + 3, 1, 5), PAPER if step == 0 else FOAM)
	if not game.busy:
		_draw_mark(game.forecast.lean if game.forecast != null else river.tilt(1), y, true)
	_draw_mark(game.lean, y, false)


func _draw_mark(at: float, y: int, hollow: bool) -> void:
	var x: int = CENTRE + roundi(clampf(at, -10.0, 10.0) * 7.0)
	draw_rect(Rect2(x - 3, y - 2, 7, 15), INK)
	draw_rect(Rect2(x - 2, y - 1, 5, 13), REED_LIGHT if hollow else PAPER)
	if hollow:
		draw_rect(Rect2(x - 1, y, 3, 11), INK)


func _draw_bubble() -> void:
	if game.speech == "":
		return
	if not game.alarm and game.held == Game.NONE and game.things.any(func(thing: Game.Thing) -> bool: return thing.what == "word"):
		return # first the reward is seen, then the ferryman speaks
	var speech: String = game.words("do_it") if game.waits_for_yes() and int(game.clock) % 4 > 1 else game.speech
	var wide: int = _text.wide(speech) + 11
	var left: int = CENTRE - wide / 2
	var top: int = game.rim() - 64
	var fill: Color = RED if game.alarm else PAPER
	draw_rect(Rect2(left - 1, top, wide + 2, 15), INK)
	draw_rect(Rect2(left, top - 1, wide, 17), INK)
	draw_rect(Rect2(left, top, wide, 15), fill)
	for i: int in 4: # the tail, down to the ferryman
		draw_rect(Rect2(CENTRE - 5 + i, top + 15 + i, 9 - i * 2, 1), INK)
		draw_rect(Rect2(CENTRE - 4 + i, top + 15 + i, 7 - i * 2, 1), fill)
	_say(speech, CENTRE, top + 4, PAPER if game.alarm else INK)


func _draw_banner() -> void:
	var wide: int = _text.wide(game.words(game.banner)) + 30
	var y: int = game.rim() - 98
	draw_rect(Rect2(CENTRE - wide / 2, y, wide, 19), INK)
	draw_rect(Rect2(CENTRE - wide / 2 + 1, y + 1, wide - 2, 15), RED)
	_say(game.words(game.banner), CENTRE, y + 5, PAPER)
	for side: int in [-1, 1]:
		_draw_art("flag", CENTRE + side * (wide / 2 + 8), y + 18, int(game.clock * 4.0) % 2)


func _draw_top() -> void:
	var river: River = game.river
	var top: int = game.insets.x
	draw_rect(Rect2(_left, 0, _wide, top + 28), INK)
	var town: String = Game.TOWNS[mini(river.leg() + 1, Game.TOWNS.size() - 1)]
	if river.end != River.End.ARRIVED:
		town = game.words("in") % [game.words(town), river.to_town()]
	else:
		town = game.words(town)
	_say(town, 8 + _text.wide(town) / 2, top + 8, PAPER)
	_draw_art("coin", 110, top + 16)
	_say(str(game.seen_score), 118 + _text.wide(str(game.seen_score)) / 2, top + 8, REED_LIGHT)
	for i: int in 3:
		draw_rect(Rect2(162, top + 7 + i * 4, 11, 2), REED_LIGHT if game.pressed == "menu" else PAPER)
	for i: int in River.LEG: # how far to the next town
		draw_rect(Rect2(i * 15 + 1, top + 24, 14, 3), FOAM if i < river.stops % River.LEG or river.end == River.End.ARRIVED else BITUMEN)
	var far: int = game.save.far[river.water]
	if far > 0 and far / River.LEG == river.leg() and river.stops <= far and not river.is_over(): # the furthest this player ever came
		var x: int = far % River.LEG * 15
		draw_rect(Rect2(x, top + 22, 1, 13), INK)
		for i: int in 5:
			draw_rect(Rect2(x + 1, top + 28 + i, 6 - absi(i - 2) * 2, 1), RED)


func _draw_dock() -> void:
	var top: int = game.dock()
	for i: int in (game.height() - top) / 14 + 1:
		draw_rect(Rect2(_left, top + i * 14, _wide, 14), REED_DARK)
		draw_rect(Rect2(_left, top + i * 14, _wide, 12), REED)
		draw_rect(Rect2(_left, top + i * 14, _wide, 1), REED_LIGHT)
		draw_rect(Rect2(i * 73 % 150 + 12, top + i * 14, 1, 12), REED_DARK)
	draw_rect(Rect2(_left, top - 1, _wide, 1), INK)
	if game.page == Game.Page.END or game.is_hidden():
		return
	_draw_sign()
	for place: int in River.WAITING:
		var who: Vector2i = game.river.waiting[place]
		var x: int = game.slot_x(place) + int(game.slide[place])
		var up: int = 0
		if place == game.held:
			up = 4
			_box(Rect2(x - 20, top + 1, 40, 56), PAPER)
			if game.dragging:
				continue
		_draw_someone(who.x, x, top + 38 - up, false, place)
		_draw_ticket(x + 10, top + 42 - up, game.river.ticket_of(place))
		for stone: int in River.WEIGHT[who.x]: # its weight
			draw_rect(Rect2(x - 15 + stone % 3 * 5, top + 43 - up + stone / 3 * 5, 4, 4), INK)
			draw_rect(Rect2(x - 15 + stone % 3 * 5, top + 43 - up + stone / 3 * 5, 3, 3), BITUMEN_LIGHT)


## Sending somebody away costs one of the beads that hang here. A meal takes one too.
func _draw_sign() -> void:
	var box: Rect2 = game.sign_box()
	var usable: bool = game.held != Game.NONE and game.river.beads > 0
	_box(box, RED if game.over == River.AWAY else (BITUMEN if usable else REED_DARK))
	var x: int = int(box.get_center().x)
	var y: int = int(box.position.y)
	_say(game.words("away"), x, y + 9, PAPER if usable else REED_LIGHT)
	for i: int in River.BEADS:
		if i < game.seen_beads:
			_draw_art("bead", x + i * 11 - 11, y + 37)
		else:
			draw_rect(Rect2(x + i * 11 - 12, y + 32, 3, 3), INK)


## The passenger under the finger, held above it so the finger does not hide them.
func _draw_held() -> void:
	if not game.dragging or game.over >= 0 or game.held == Game.NONE:
		return
	var at: Vector2i = Vector2i(game.finger_at)
	_draw_someone(game.river.waiting[game.held].x, at.x, at.y - 10)
	_draw_ticket(at.x + 10, at.y - 14, game.river.ticket_of(game.held))


func _draw_start() -> void:
	if not game.river.moves.is_empty() or game.busy:
		return
	if game.held == Game.NONE:
		var logo: String = "logo_ar" if game.save.arabic else "logo_en"
		var tall: int = _art[logo].get_height()
		var middle: int = (game.insets.x + 28 + game.rim() - 66) / 2
		_draw_art(logo, CENTRE, middle + tall / 2)
		var best: int = game.save.best[game.save.water]
		if best > 0 and game.speech == "": # a short screen has room for one of the two
			_say_on_ink(game.words("best") % best, CENTRE, middle + tall / 2 + 8, PAPER)
		if game.save.is_newcomer():
			_draw_hand()
	if game.buttons().has("water"):
		_draw_button("water", game.words("water%d" % game.save.water), BITUMEN)


## Shows a newcomer the one thing to do: carry somebody from the dock to a seat.
func _draw_hand() -> void:
	var t: float = fposmod(game.clock, 2.4)
	if t > 1.9:
		return
	var way: float = smoothstep(0.4, 1.3, t)
	var from: Vector2 = Vector2(game.slot_x(0), game.dock() + 30)
	var at: Vector2i = Vector2i(from.lerp(Vector2(CENTRE, game.rim() + 24), way))
	if way > 0.0:
		_draw_someone(game.river.waiting[0].x, at.x, at.y - 6)
	_draw_art("hand", at.x + 2, at.y + 14, 1 if t > 0.25 and t < 1.5 else 0)


# --- pages ---

func _draw_end() -> void:
	var river: River = game.river
	var arrived: bool = river.end == River.End.ARRIVED
	# above the wreck and the swimmers, but below Basra and the cheering ferryman
	var top: int = game.dock() - 80 if arrived else maxi(game.insets.x + 33, game.rim() - 152)
	_box(Rect2(9, top - 1, 162, 108), REED)
	_box(Rect2(10, top, 160, 106), PAPER)
	var why: String = "whole"
	var title: String = "arrived" if arrived else "overboard"
	match river.end:
		River.End.CAUGHT:
			title = "caught"
			why = "storm_push" # what happened is plain to see, so here is what helps
		River.End.TIPPED_BOARDING:
			why = "why_left" if river.tilt() < 0 else "why_right"
		River.End.TIPPED_LEAVING:
			why = "why_leaves" if not river.last.landed.is_empty() else "why_eaten"
		River.End.TIPPED_ROLLING:
			why = "why_rolls"
		River.End.NO_BEADS:
			title = "no_beads"
			why = "why_beads"
	_say(game.words(title), CENTRE, top + 8, RED)
	_say(game.words(why), CENTRE, top + 21, INK)
	_draw_journey(top + 47)
	if arrived:
		_say(game.words("rises" if game.risen else "water%d" % river.water), CENTRE, top + 62, REED_DARK)
	else:
		var town: String = game.words(Game.TOWNS[river.leg() + 1])
		_say(game.words("next_was") % town if river.to_town() == 1 else game.words("short_of") % [town, river.to_town()], CENTRE, top + 62, REED_DARK)
	_say(game.words("coins") % game.save.coins(), CENTRE, top + 77, INK)
	_say(game.words("beaten") if game.new_best else game.words("best") % game.save.best[river.water], CENTRE, top + 92, RED if game.new_best else REED_DARK)
	_draw_button("again", game.words("again"), RED)
	if game.can_undo:
		_draw_button("undo", game.words("undo_ad" if game.film.is_valid() else "undo"), BITUMEN)


## The whole river as a line: towns, how far this journey came, and a flag at the furthest one.
func _draw_journey(y: int) -> void:
	var left: int = 24
	draw_rect(Rect2(left, y, 133, 3), INK)
	draw_rect(Rect2(left, y + 1, game.river.stops * 132 / River.JOURNEY + 1, 1), FOAM)
	for i: int in Game.TOWNS.size():
		var reached: bool = game.river.stops >= i * River.LEG
		_box(Rect2(left + i * 22 - 2, y - 2, 6, 7), RED if reached else PAPER)
	_draw_art("flag", left + game.save.far[game.river.water] * 132 / River.JOURNEY + 4, y - 2, int(game.clock * 3.0) % 2)
	var x: int = left + game.river.stops * 132 / River.JOURNEY
	draw_rect(Rect2(x - 5, y + 5, 12, 2), REED)
	draw_rect(Rect2(x - 4, y + 7, 10, 2), INK)


func _draw_menu() -> void:
	draw_rect(Rect2(_left, 0, _wide, game.height()), Color(INK, 0.4 if game.is_hidden() else 0.7))
	var middle: int = game.height() / 2
	if game.page == Game.Page.SURE:
		_box(Rect2(12, middle - 42, 156, 126), PAPER)
		_say(game.words("sure"), CENTRE, middle - 30, INK)
		_draw_button("yes", game.words("yes"), BITUMEN)
		_draw_button("no", game.words("no"), RED)
		return
	_box(Rect2(12, middle - 119, 156, 249), PAPER)
	_say(game.words("unsaved" if game.save.failed else "saved"), CENTRE, middle - 110, RED if game.save.failed else REED_DARK)
	_say(game.words("played") % [ProjectSettings.get_setting("application/config/version"), game.save.journeys, game.save.days], CENTRE, middle + 107, REED_DARK)
	if game.save.thoughts > 0:
		_say(game.words("pace") % roundi(game.save.thought / game.save.thoughts), CENTRE, middle + 118, REED_DARK)
	for row: String in ["sound", "buzz", "calm", "storm"]:
		_draw_switch(row, game.save.get(row))
	_draw_button("language", game.words("language"), BITUMEN)
	_draw_button("restart", game.words("restart"), BITUMEN)
	_draw_button("close", game.words("close"), RED)


func _draw_button(button: String, text: String, colour: Color) -> void:
	var box: Rect2 = game.buttons()[button]
	var down: int = 2 if game.pressed == button else 0
	draw_rect(box, INK)
	draw_rect(Rect2(box.position.x + 1, box.position.y + 1 + down, box.size.x - 2, box.size.y - 4), colour)
	_say(text, int(box.get_center().x), int(box.get_center().y) - 5 + down, PAPER)


## On and off differ in word and place, not only in colour. Reads right to left in Arabic.
func _draw_switch(row: String, on: bool) -> void:
	var box: Rect2 = game.buttons()[row]
	var state: String = game.words("on" if on else "off")
	var side: int = -1 if game.save.arabic else 1
	var middle: int = int(box.get_center().x)
	var y: int = int(box.position.y)
	_box(box, REED_LIGHT if game.pressed == row else PAPER)
	_say(game.words(row), middle - side * (62 - _text.wide(game.words(row)) / 2), y + 8, INK)
	_box(Rect2(middle + side * 44 - 20, y + 4, 40, 16), PALM if on else BITUMEN_LIGHT)
	_say(state, middle + side * 44, y + 8, PAPER)


func _box(box: Rect2, fill: Color) -> void:
	draw_rect(box, INK)
	draw_rect(box.grow(-1), fill)


## Art stands on (x, foot).
func _draw_art(sheet: String, x: int, foot: int, frame: int = 0, colour: Color = Color.WHITE) -> void:
	var picture: Texture2D = _art[sheet]
	var size: Vector2i = Vector2i(picture.get_width() / FRAMES[sheet], picture.get_height())
	draw_texture_rect_region(picture, Rect2(x - size.x / 2, foot - size.y, size.x, size.y), Rect2(size.x * frame, 0, size.x, size.y), colour)


func _say(text: String, middle: int, y: int, colour: Color) -> void:
	_text.write(self, text, middle, y, colour)


## For words in front of any sky.
func _say_on_ink(text: String, middle: int, y: int, colour: Color) -> void:
	var wide: int = _text.wide(text) + 8
	draw_rect(Rect2(middle - wide / 2, y - 4, wide, 15), INK)
	_say(text, middle, y, colour)
