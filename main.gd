class_name Game
extends Node2D
## The journey as the player meets it: touches come in, the rules decide, and the answer is played back.
## This file keeps what is shown and where it stands. view.gd draws it.

enum Page { RIVER, MENU, SURE, END }

const WIDTH: int = 180 ## The least a screen shows, in world pixels.
const HEIGHT: int = 320
const CENTRE: int = 90
const PITCH: int = 21 ## Pixels between seats: a little over 48dp.
const STOP: float = 70.0 ## Pixels of river per stop.
const NONE: int = -1
const NOWHERE: int = -9 ## Nowhere to put a passenger down. River.AWAY is a place.
const FRESH: float = 0.5 ## What has just come up ignores touches for this long: the finger meant something else.
const SLOP: float = 5.0 ## A finger that moved less than this has tapped.
const LEAD: int = 10 ## Seconds ahead of the storm on entering a town that are worth a coin.
const GRACE: float = 2.0 ## Somebody already chosen when the storm is here may still be seated for this long. So may a finger on SAIL ON.
const LEAST: float = 3.0 ## Every turn begins with this many seconds at least: time to look and to move, not to think.
const EDGE: float = 6.0 ## Pixels of storm that stay in sight, however far away it is.
const FIRST_SEED: int = 14141 ## The first journey on every phone: a goat for 4 stops, a hen for 3, a cabbage for 2. See docs/DESIGN.md.
const NAMES: Dictionary[int, String] = {
	River.Kind.CABBAGE: "cabbage", River.Kind.HEN: "hen", River.Kind.GOAT: "goat",
	River.Kind.WOLF: "wolf", River.Kind.BUFFALO: "buffalo", River.Kind.MELON: "melon",
}
const TOWNS: Array[String] = ["mosul", "tikrit", "samarra", "baghdad", "kut", "amara", "basra"]
const VOICES: Array[String] = ["hen", "goat", "wolf", "buffalo"]
const EFFECTS: Array[String] = ["seat", "coin", "munch", "sail", "splash", "roll", "town", "win", "tap", "refuse", "wind"]
const LESSONS: Dictionary[int, String] = {0: "drag", 1: "count", 2: "level", 3: "same", 4: "same", 6: "goal", 8: "town", 9: "town"} ## By stop, until the first town.
const STORM_LESSONS: Dictionary[int, String] = {1: "storm_comes", 3: "storm_push"} ## By stop, in the first two journeys with a storm.

## Something in the air: a passenger, a coin, a drop or a word.
class Thing extends RefCounted:
	var what: String
	var at: Vector2
	var go: Vector2
	var life: float
	var text: String
	var colour: Color
	var floats: float = INF ## The height at which the water holds it up.
	var wet: bool = false
	var age: float = 0.0

var save_path: String = "user://save.json"
var save: Save
var river: River
var page: Page = Page.RIVER
var page_at: float = 0.0 ## When this page, or the banner of a town, came up.
var busy: bool = false ## A turn is being played back.
var insets: Vector2i = Vector2i.ZERO ## Rows lost to the camera hole above and the gesture bar below.
# what the finger is doing
var held: int = NONE ## The place on the dock whose passenger is chosen.
var over: int = NOWHERE ## The seat they would get, or River.AWAY.
var dragging: bool = false
var finger_at: Vector2
var asked_for: Vector2i ## The passenger and place that were let go of once and would cost too much. The second time counts.
var pressed: String = "" ## The button under the finger.
var forecast: River.Turn ## What letting go would do.
# what is shown while a turn plays back
var seen_kinds: Array[int] = []
var seen_tickets: Array[int] = []
var seen_beads: int = 0
var seen_score: int = 0
var seen_seconds: float = INF ## How far behind the storm is, INF where there is none.
var dust: float = -1000.0 ## Where its front stands in the picture: a pixel is a second.
var speech: String = ""
var alarm: bool = false ## The speech is a warning.
var banner: String = "" ## The town just reached.
var things: Array[Thing] = []
var shift: Array[Vector2] = [] ## How far each passenger aboard still is from the seat.
var slide: Array[float] = [] ## The same for the three on the dock.
var lean: float = 0.0
var scroll: float = 0.0
var clock: float = 0.0
var wrecked: bool = false
var new_best: bool = false
var risen: bool = false ## This arrival opened a new level of water.
var can_undo: bool = false
var film: Callable ## Shows an ad and calls back with whether it was watched to the end. Empty in this version, so the undo is free.
var _cheer: float = 0.0 ## The clock at which the ferryman takes his arms down again.
var _lean_speed: float = 0.0
var _scroll_to: float = 0.0
var _finger: int = NONE
var _from: Vector2
var _from_dock: bool = false
var _put_back: bool = false ## The chosen passenger was tapped again.
var _who: int = NONE ## The seat of a passenger the player wants to know about.
var _note: String = ""
var _early: Array[InputEvent] = [] ## Touches that came during a playback. They end it and then count.
var _hurry: bool = false
var _leaving: bool = false ## The menu was opened by the back gesture, so the next one leaves.
var _back_at: int = -1000
var _left_app: bool = false
var _was_caught: bool = false ## The journey before this one ended in the storm.
var _thinking: float = 0.0 ## Seconds since the player could make this move.
var _players: Dictionary[String, AudioStreamPlayer] = {}


func _ready() -> void:
	for sound: String in VOICES + EFFECTS:
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.stream = load("res://assets/%s.wav" % sound)
		player.max_polyphony = 3
		add_child(player)
		_players[sound] = player
	shift.resize(River.SEATS)
	slide.resize(River.WAITING)
	get_window().size_changed.connect(_fit)
	_fit()
	save = Save.new(save_path)
	save.opened_on(Time.get_date_string_from_system())
	if save.river == null:
		start(FIRST_SEED if save.far.max() == 0 else randi())
		return
	river = save.river
	save.write()
	_scroll_to = river.stops * STOP
	scroll = _scroll_to
	_left_app = true
	_settle()
	dust = _front()


func _fit() -> void:
	_fit_into(DisplayServer.get_display_safe_area() if OS.has_feature("mobile") else Rect2i(Vector2i.ZERO, get_window().size))


## The largest whole-number zoom that shows at least 180x320, then as much more river as the screen has room for.
## Godot's own integer mode would leave black bars on a 1220-wide phone.
func _fit_into(area: Rect2i) -> void:
	var window: Window = get_window()
	var safe: Rect2i = area.intersection(Rect2i(Vector2i.ZERO, window.size))
	if safe.size.y < window.size.y / 2: # beside another app the two may not be measured from the same corner
		safe = Rect2i(Vector2i.ZERO, window.size)
	var zoom: int = maxi(1, mini(window.size.x / WIDTH, safe.size.y / HEIGHT))
	window.content_scale_size = window.size / zoom
	position.x = (window.size.x / zoom - WIDTH) / 2
	insets = Vector2i(clampi(ceili(safe.position.y / float(zoom)), 0, 40), clampi(ceili((window.size.y - safe.end.y) / float(zoom)), 0, 40))


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			back()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_let_go()
			_early.clear()
			_left_app = true
			if not busy:
				_hide()
			save.write()
			_think()


# --- the storm: it comes closer while the player thinks. The rules say how much time there is, the clock is here ---

## None in a town, and none on the first leg of somebody who is still learning.
func has_storm() -> bool:
	return save.storm and save.chases > 0 and river.can(River.STORM)


## Behind a menu the boat and the dock are not to be seen, or the menu would be the place to think.
func is_hidden() -> bool:
	return page in [Page.MENU, Page.SURE] and has_storm()


## The ferryman throws his arms up in every town, in Basra, and for a moment when three get off at once.
func is_cheering() -> bool:
	return clock < _cheer or banner != "" or river.end == River.End.ARRIVED and not busy


## Seconds that whoever is chosen would win by getting off together with those who have the same number. This is what
## makes the storm a choice and not only hurry: what the next stop wins is the same whoever boards.
func time_to_win() -> int:
	if held == NONE or over == River.AWAY or alarm or river.ticket_of(held) == river.to_town():
		return 0
	return River.push(river.tickets.count(river.ticket_of(held)) + 1)


func seconds_left() -> float:
	return save.seconds if has_storm() else INF


## A fair time for the rest of this leg.
func _share() -> float:
	return maxf(20.0, river.head_start() * river.to_town() / float(River.LEG))


## The only place where it moves: the river is in sight.
func _pass_time(delta: float) -> void:
	_thinking += delta
	if not has_storm():
		return
	var before: int = ceili(save.seconds)
	save.seconds -= delta
	if ceili(save.seconds) < before:
		_tick(ceili(save.seconds))
	if save.seconds <= 0.0 and (held == NONE and pressed != "sail" or save.seconds < -GRACE):
		play(River.STORM)


## Once a second: gusts from far away first, then every second is heard and the last ones are felt.
func _tick(left: int) -> void:
	if left % 3 == 0 and left > 0 and left <= 45:
		_sound("wind", 1.0, remap(left, 45, 0, -20.0, 0.0))
	if left > 0 and left <= 10:
		_sound("tap", 1.5 - left * 0.05, 4.0)
	if left in [10, 5, 3, 2, 1]:
		_buzz(25)


## Where the front belongs now. When it has caught the boat it goes on to the other side.
func _front() -> float:
	if river.end == River.End.CAUGHT:
		return WIDTH + position.x + 100.0
	if seen_seconds == INF or river.stops % River.LEG == 0:
		return -position.x - 60.0
	return maxf(CENTRE - seen_seconds, EDGE - position.x)


## Whoever leaves the app in the middle of a leg finds the menu in front of the boat. Leaving would otherwise be the
## way to think without a storm.
func _hide() -> void:
	if _left_app and page == Page.RIVER and has_storm():
		_open(Page.MENU)
		_leaving = true
	_left_app = false


# --- a journey ---

func start(run_seed: int) -> void:
	_was_caught = river != null and river.end == River.End.CAUGHT
	if river != null:
		save.record()
	river = River.new(run_seed, save.water)
	save.river = river
	save.undone = false
	save.leads.clear()
	save.seconds = river.head_start()
	save.journeys += 1
	if not save.is_newcomer(): # wolves are enough for the first journey past Tikrit
		save.chases += 1
	save.write()
	things.clear()
	_scroll_to = 0.0
	if save.calm:
		scroll = 0.0
	_settle()


## Back to the last moment from which there was a way on. Once per journey, however often an ad calls back.
func undo() -> void:
	if not can_undo:
		return
	river = river.rescue()
	save.river = river
	save.undone = true
	save.leads.resize(river.stops / River.LEG)
	save.seconds = maxf(save.seconds, _share())
	save.write()
	things.clear()
	_scroll_to = river.stops * STOP
	_settle()


## Shows the river exactly as the rules have it, then lets the touches in that came too early.
func _settle() -> void:
	busy = false
	_thinking = 0.0
	_let_go()
	seen_kinds = river.kinds.duplicate()
	seen_tickets = river.tickets.duplicate()
	seen_beads = river.beads
	seen_score = save.coins()
	seen_seconds = seconds_left()
	shift.fill(Vector2.ZERO)
	wrecked = river.end in [River.End.TIPPED_BOARDING, River.End.TIPPED_LEAVING, River.End.TIPPED_ROLLING]
	can_undo = river.is_lost() and not save.undone and river.rescue() != null
	_open(Page.END if river.is_over() else Page.RIVER)
	_hide()
	while not busy and not _early.is_empty():
		_touch(_early.pop_front())


## Plays one move. The file is written before anything is shown, so a phone that dies loses nothing.
func play(move: Vector2i) -> void:
	if busy or page != Page.RIVER or not river.can(move):
		return
	var best: int = save.best[river.water]
	var chased: bool = has_storm()
	var turn: River.Turn = river.play(move)
	if turn.town:
		save.leads.append(maxi(ceili(save.seconds), 0) / LEAD if chased else 0)
		save.seconds = river.head_start()
	elif not river.is_lost(): # or the way back would let the same group win twice
		save.seconds = maxf(save.seconds, LEAST) + turn.pushed
	var mark: int = save.mark_town() if turn.town and not river.is_over() else 0
	if move != River.STORM:
		save.thought += minf(_thinking, 60.0) # a coffee is not a thought
		save.thoughts += 1
	if river.is_over():
		new_best = save.coins() > best and best > 0
		var open: int = save.open_waters()
		save.record()
		risen = save.open_waters() > open
		if risen:
			save.water = open
	save.write()
	_let_go()
	busy = true
	_hurry = false
	speech = ""
	await _play_back(turn, best, mark)
	if river.is_over():
		await _finish(turn.end)
	_settle()


# --- one turn, played back in the order the rules did it ---

func _play_back(turn: River.Turn, best: int, mark: int) -> void:
	var purse: int = seen_score
	if turn.end == River.End.CAUGHT:
		return
	if turn.move != River.SAIL_ON:
		for place: int in range(turn.move.x, River.WAITING):
			slide[place] = 42.0
		if turn.move.y == River.AWAY:
			_lose_bead(sign_box().get_center())
		else:
			await _board(turn)
	if turn.end == River.End.TIPPED_BOARDING:
		return
	for meal: Vector2i in turn.eaten:
		await _eat(meal)
	if turn.end == River.End.NO_BEADS:
		return
	_scroll_to = river.stops * STOP
	_sound("sail")
	for seat: int in River.SEATS:
		seen_tickets[seat] = maxi(seen_tickets[seat] - 1, 0)
	await _pause(0.24)
	if river.stops == save.far[river.water] + 1 and river.stops > 1:
		_say_in_air(words("further"), Vector2(CENTRE, rim() - 120), View.REED_LIGHT)
	if not turn.landed.is_empty():
		await _land(turn, best)
	if not turn.rolled.is_empty():
		await _roll(turn)
	if turn.town:
		banner = TOWNS[river.stops / River.LEG]
		page_at = clock
		_sound("town")
		await _pause(0.3)
		await _count_the_lead(save.leads.back(), best)
		var beaten: bool = purse <= best and seen_score > best
		if mark > 0 and not beaten: # one record at a time is news enough
			var richer: bool = seen_score > mark
			_say_in_air(words("here_new") % seen_score if richer else words("here") % mark, Vector2(CENTRE, rim() - 108), View.REED_LIGHT if richer else View.PAPER)
		await _pause(1.0)
		banner = ""


func _board(turn: River.Turn) -> void:
	var seat: int = turn.move.y
	seen_kinds[seat] = turn.who.x
	seen_tickets[seat] = turn.who.y
	shift[seat] = Vector2(0, -14)
	await _pause(0.1)
	_sound("seat")
	_buzz(15)
	_splash(seat_x(seat), 3)
	await _pause(0.08)


func _eat(meal: Vector2i) -> void:
	var at: Vector2 = Vector2(seat_x(meal.y), rim() - 6)
	_sound("munch")
	_say_in_air(words("gulp"), at - Vector2(0, 30), View.CLAY)
	for i: int in 8:
		_throw("dot", at, View.LEAF if seen_kinds[meal.y] == River.Kind.CABBAGE else View.PAPER)
	_empty(meal.y)
	if seen_beads > 0:
		_lose_bead(at)
	await _pause(0.4)


func _land(turn: River.Turn, best: int) -> void:
	var many: int = turn.landed.size()
	for i: int in many:
		var seat: int = turn.landed[i]
		var from: Vector2 = Vector2(seat_x(seat), rim())
		_fly(NAMES[seen_kinds[seat]], from, Vector2(-55, -120), 0.7)
		for coin: int in mini(ceili(turn.fare / float(many)), 5):
			_throw("coin", from - Vector2(0, 12), Color.WHITE)
		_empty(seat)
		_sound("coin", 1.0 + i * 0.12)
		if many > 1:
			await _pause(0.07)
	_earn(turn.fare, best)
	_say_in_air("+%d" % turn.fare if many == 1 else words("pop_together") % [many, turn.fare], Vector2(CENTRE, rim() - 62), View.PAPER)
	if many >= 3:
		_buzz(30)
		_cheer = clock + 1.0
	if turn.pushed > 0 and seen_seconds < INF:
		seen_seconds += turn.pushed
		_say_in_air(words("time") % turn.pushed, Vector2(48, insets.x + 46), View.FOAM)
	if turn.bead_back:
		seen_beads += 1
		_say_in_air(words("bead_back"), Vector2(CENTRE, rim() - 48), View.FOAM)
	await _pause(0.2)


func _earn(coins: int, best: int) -> void:
	if best > 0 and seen_score <= best and seen_score + coins > best:
		_say_in_air(words("beaten"), Vector2(CENTRE, rim() - 108), View.REED_LIGHT)
	seen_score += coins


## The seconds that are left run off the clock and into the purse.
func _count_the_lead(lead: int, best: int) -> void:
	if lead > 0:
		await _pause(0.6) # until the words about the passengers are gone
		if not _hurry:
			_say_in_air(words("lead") % lead, Vector2(CENTRE, rim() - 62), View.PAPER)
	for i: int in lead:
		seen_seconds -= LEAD
		_earn(1, best)
		_sound("coin", 1.0 + i * 0.05)
		if not save.calm:
			_fly("coin", Vector2(20, insets.x + 46), Vector2(257, -80), 0.35) # to the purse
		await _pause(0.07)
	seen_seconds = INF


func _roll(turn: River.Turn) -> void:
	for roll: Vector2i in turn.rolled:
		seen_kinds[roll.y] = seen_kinds[roll.x]
		seen_tickets[roll.y] = seen_tickets[roll.x]
		shift[roll.y] = Vector2((roll.x - roll.y) * PITCH, 0)
		_empty(roll.x)
	_sound("roll")
	await _pause(0.28)


func _finish(how: River.End) -> void:
	if how == River.End.ARRIVED:
		_sound("win")
		for i: int in 40:
			_throw("coin", Vector2(randi_range(20, 160), rim() - 10), Color.WHITE)
		await _hold(1.6)
	elif how == River.End.NO_BEADS:
		_sound("refuse")
		_buzz(80)
		await _hold(1.0)
	elif how == River.End.CAUGHT:
		_sound("wind", 0.8, 4.0)
		_buzz(120)
		await _hold(1.3)
	else:
		await _hold(0.35)
		_sound("splash", 1.0, 4.0)
		_buzz(120)
		wrecked = true
		for seat: int in River.SEATS:
			if seen_kinds[seat] != River.NOBODY:
				_fly(NAMES[seen_kinds[seat]], Vector2(seat_x(seat), rim()), Vector2((seat - River.MIDDLE) * 14, -110 - (seat * 37) % 50), INF).floats = water() + 26 + (seat * 11) % 26
		_fly("ferryman", Vector2(CENTRE, rim()), Vector2(signf(river.tilt()) * -30, -130), INF).floats = water() + 40
		for i: int in 5:
			_splash(30 + i * 30, 6)
		await _hold(1.2)
	_early.clear()


func _empty(seat: int) -> void:
	seen_kinds[seat] = River.NOBODY
	seen_tickets[seat] = 0


## A wait that a touch cuts short. It keeps step with what flies, however slow the phone is.
func _pause(seconds: float) -> void:
	var until: float = clock + seconds
	while clock < until and not _hurry:
		await get_tree().process_frame


## A wait that no touch cuts short: how it ended has to be seen.
func _hold(seconds: float) -> Signal:
	return get_tree().create_timer(seconds).timeout


# --- small effects ---

func words(key: String) -> String:
	return Words.say(key, save.arabic)


## Louder is in decibels. As it stands an ordinary stretch of river measures -18 LUFS, which is what suits a phone.
func _sound(sound: String, pitch: float = 1.0, louder: float = 0.0) -> void:
	if save.sound:
		_players[sound].pitch_scale = pitch * randf_range(0.97, 1.03)
		_players[sound].volume_db = (-10.0 if sound in VOICES else -4.0) + louder
		_players[sound].play()


func _buzz(milliseconds: int) -> void:
	if save.buzz:
		Input.vibrate_handheld(milliseconds)


func _fly(what: String, at: Vector2, go: Vector2, life: float) -> Thing:
	var thing: Thing = Thing.new()
	thing.what = what
	thing.at = at
	thing.go = go
	thing.life = life
	things.append(thing)
	return thing


func _say_in_air(text: String, at: Vector2, colour: Color) -> void:
	var thing: Thing = _fly("word", at, Vector2(0, -10), 1.1)
	thing.text = text
	thing.colour = colour


func _throw(what: String, from: Vector2, colour: Color) -> void:
	if not save.calm or what == "bead":
		_fly(what, from, Vector2(randf_range(-45, 45), randf_range(-110, -50)), 0.6).colour = colour


func _splash(x: int, drops: int) -> void:
	for i: int in drops:
		_throw("dot", Vector2(x + randi_range(-8, 8), water() + 12), View.FOAM)


func _lose_bead(at: Vector2) -> void:
	seen_beads -= 1
	_sound("refuse")
	_buzz(40)
	_throw("bead", at, Color.WHITE)


# --- touch: drag a passenger to a seat, or tap the passenger and then the seat ---

func _unhandled_input(raw: InputEvent) -> void:
	if raw.is_action_pressed("ui_cancel"):
		back()
	if not (raw is InputEventScreenTouch or raw is InputEventScreenDrag):
		return
	var event: InputEvent = make_input_local(raw)
	if busy:
		_early.append(event)
		_hurry = _hurry or (event is InputEventScreenTouch and event.is_pressed())
		return
	_touch(event)


func _touch(event: InputEvent) -> void:
	if event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == _finger:
			_move(drag.position)
		return
	var touch: InputEventScreenTouch = event
	if touch.pressed:
		_press(touch.index, touch.position)
	elif touch.index == _finger:
		if not touch.canceled:
			_move(touch.position)
		_release(touch.canceled)


func _press(index: int, at: Vector2) -> void:
	if _finger != NONE and dragging:
		return # a second finger does not disturb a drag
	var button: String = _button_at(at)
	if button == "" and (page != Page.RIVER or river.is_full()):
		return
	if clock - page_at < FRESH and (page in [Page.SURE, Page.END] or _leaving or button == "sail"):
		return
	var place: int = _place_at(at)
	var seat: int = _seat_at(at) if absf(at.x - CENTRE) < 82.0 else NOWHERE
	if button == "" and place == NONE and seat == NOWHERE and not sign_box().has_point(at):
		return # a palm on the edge of the glass holds nothing
	_finger = index
	_from = at
	finger_at = at
	pressed = button
	_from_dock = place != NONE and button == ""
	_put_back = false
	_note = ""
	_who = NONE
	if button != "":
		_sound("tap")
	elif _from_dock:
		over = NOWHERE
		_put_back = held == place
		if not _put_back:
			held = place
			_greet(river.waiting[place].x)
	elif held != NONE:
		over = NOWHERE # a new touch counts for itself, not for where the last one was
		_aim(at)
	elif seat != NOWHERE and river.kinds[seat] != River.NOBODY:
		_who = seat
		_greet(river.kinds[seat])
	else:
		_note = "first"
		_sound("refuse")
	_think()


func _move(at: Vector2) -> void:
	finger_at = at
	if pressed != "":
		return
	if held == NONE:
		if _who != NONE and at.distance_to(_from) > SLOP:
			_note = "stays" # everybody tries to move somebody who is already aboard
			_think()
		return
	if _from_dock and not dragging and at.distance_to(_from) > SLOP:
		dragging = true
	if dragging or not _from_dock:
		_aim(at)


func _release(canceled: bool) -> void:
	var button: String = pressed
	if canceled:
		_let_go()
	elif button != "":
		_let_go()
		if _button_at(finger_at) == button:
			_do(button)
			return
	elif held != NONE and over != NOWHERE and (Vector2i(held, over) == asked_for or not _asks_first()):
		play(Vector2i(held, over))
		return
	else:
		asked_for = Vector2i(held, over)
		if over == NOWHERE and (dragging or _put_back):
			held = NONE
		dragging = false
		_finger = NONE
	_think()


## Whether letting go here only shows what would happen, and the second time does it. A slip may not end the
## journey, so that always asks. A quick tap has seen no warning yet, so it asks wherever something is lost.
func _asks_first() -> bool:
	return forecast.end not in [River.End.NONE, River.End.ARRIVED] or not dragging and (alarm or over == River.AWAY)


## The player let go once where it hurts, and nothing happens until they do it again.
func waits_for_yes() -> bool:
	return held != NONE and alarm and not dragging and asked_for == Vector2i(held, over)


## Finds the seat for the chosen passenger. A finger near the line between two seats does not make them jump.
func _aim(at: Vector2) -> void:
	var was: int = over
	var note: String = _note
	var seat: int = _seat_at(at)
	over = NOWHERE
	_note = ""
	if sign_box().grow(4).has_point(at):
		if river.beads > 0:
			over = River.AWAY
		else:
			_note = "no_beads"
	elif was >= 0 and seat != NOWHERE and absf(at.x - seat_x(was)) < PITCH * 0.65:
		over = was
	elif seat != NOWHERE and river.can(Vector2i(held, seat)):
		over = seat
	if over != was and over >= 0:
		_buzz(8)
	if over != was or _note != note:
		_think()


func _let_go() -> void:
	held = NONE
	over = NOWHERE
	dragging = false
	pressed = ""
	forecast = null
	_finger = NONE
	_put_back = false
	asked_for = Vector2i(NONE, NOWHERE)
	_who = NONE
	_note = ""


func _greet(kind: int) -> void:
	if NAMES[kind] in VOICES:
		_sound(NAMES[kind])
	else:
		_sound("seat", 1.4)


# --- buttons and pages ---

func _do(button: String) -> void:
	_leaving = false
	match button:
		"menu":
			_open(Page.MENU)
		"close":
			_open(Page.END if river.is_over() else Page.RIVER)
		"sound":
			save.sound = not save.sound
		"buzz":
			save.buzz = not save.buzz
			_buzz(30)
		"calm":
			save.calm = not save.calm
		"storm":
			save.storm = not save.storm
			if save.storm: # or somebody thinks in peace and is still paid for being quick
				save.seconds = minf(save.seconds, _share())
		"language":
			save.arabic = not save.arabic
		"restart":
			if river.is_over() or river.moves.is_empty():
				start(randi())
			else:
				_open(Page.SURE)
		"no":
			_open(Page.RIVER)
		"yes", "again":
			start(randi())
		"undo":
			if film.is_valid():
				var lost: River = river # an ad may report long after the player went on to another journey
				film.call(func(watched: bool) -> void:
					if watched and river == lost:
						undo())
			else:
				undo()
		"sail":
			play(River.SAIL_ON)
			return
		"water":
			save.water = (save.water + 1) % save.open_waters()
			start(river.run_seed)
	save.write()
	_think()


## Android's back gesture, or Escape. It closes a menu that a button opened. Otherwise the first one opens
## the menu, so that a swipe by accident does not leave, and the second one leaves. The journey is saved all along.
## Godot 4.8 may report one gesture twice (godotengine/godot#123454), so the second is dropped.
func back() -> void:
	if busy or Time.get_ticks_msec() - _back_at < 350:
		return
	_back_at = Time.get_ticks_msec()
	_let_go()
	if page == Page.MENU and _leaving:
		get_tree().quit()
	elif page in [Page.MENU, Page.SURE]:
		_do("close")
	else:
		_open(Page.MENU)
		_leaving = true


func _open(which: Page) -> void:
	page = which
	page_at = clock
	_leaving = false
	_think()


# --- what the ferryman says: the most urgent thing wins ---

func _think() -> void:
	forecast = null
	speech = ""
	alarm = false
	if busy or page != Page.RIVER:
		return
	if held != NONE and over != NOWHERE:
		forecast = river.peek(Vector2i(held, over))
		_judge(forecast)
	elif _note != "":
		speech = words(_note)
	elif held != NONE:
		speech = words("seat" if river.moves.is_empty() and save.is_newcomer() else NAMES[river.waiting[held].x])
	elif _who != NONE:
		speech = words(NAMES[river.kinds[_who]])
	elif river.is_full():
		forecast = river.peek(River.SAIL_ON)
		_judge(forecast)
	elif absi(river.tilt(1)) > river.limit():
		speech = words("next")
		alarm = true
	elif river.stops > 0 and river.stops % River.LEG == 0:
		speech = words("leg%d" % river.leg())
	elif save.is_newcomer() and LESSONS.has(river.stops):
		speech = words(LESSONS[river.stops])
	elif river.moves.is_empty() and _was_caught:
		speech = words("storm_off")
	elif has_storm() and save.chases <= 2 and STORM_LESSONS.has(river.stops):
		speech = words(STORM_LESSONS[river.stops])


func _judge(turn: River.Turn) -> void:
	alarm = true
	if turn.end == River.End.TIPPED_BOARDING:
		speech = words("left" if turn.lean < 0 else "right")
	elif turn.end == River.End.TIPPED_LEAVING:
		speech = words("next" if turn.landed.is_empty() else "leaves")
	elif turn.end == River.End.TIPPED_ROLLING:
		speech = words("rolls")
	elif not turn.eaten.is_empty():
		var meal: Vector2i = turn.eaten[0]
		var names: Array = [meal.x, meal.y].map(func(seat: int) -> String:
			return NAMES[river.waiting[held].x if seat == over else river.kinds[seat]])
		speech = words("%s_%s" % names)
	else:
		alarm = false
		if turn.move == River.SAIL_ON:
			speech = words("full")
			return
		if turn.move.y == River.AWAY:
			speech = words("let_go" if dragging else "tap_again")
			return
		var sharing: int = river.tickets.count(river.ticket_of(held)) + 1
		if turn.landed.size() > 1:
			speech = words("together") % [turn.landed.size(), turn.fare]
		elif sharing > 1:
			speech = words("sharing") % sharing


# --- where things stand ---

func height() -> int:
	return int(get_viewport_rect().size.y)


func dock() -> int:
	return height() - insets.y - 66


func water() -> int:
	return dock() - 90


func rim() -> int:
	return water() - 6


func seat_x(seat: int) -> int:
	return CENTRE + (seat - River.MIDDLE) * PITCH


func slot_x(place: int) -> int:
	return 64 + place * 42


func sign_box() -> Rect2:
	return Rect2(4, dock() + 8, 36, 46)


## Every button on this page. Touch and drawing both ask here, so they cannot disagree.
func buttons() -> Dictionary[String, Rect2]:
	var found: Dictionary[String, Rect2] = {}
	match page:
		Page.RIVER:
			if river.is_full() and not busy:
				found["sail"] = Rect2(26, dock() - 42, 128, 32)
			if river.moves.is_empty() and save.open_waters() > 1:
				found["water"] = Rect2(30, dock() - 34, 120, 24)
		Page.MENU:
			var rows: Array[String] = ["sound", "buzz", "calm", "storm", "language", "restart", "close"]
			for i: int in rows.size():
				found[rows[i]] = Rect2(20, height() / 2 - 97 + i * 29, 140, 24)
		Page.SURE:
			found["yes"] = Rect2(20, height() / 2 - 10, 140, 24)
			found["no"] = Rect2(20, height() / 2 + 44, 140, 32) # where NEW JOURNEY was: a double tap does no harm
		Page.END:
			found["again"] = Rect2(14, dock() + 31, 152, 30)
			if can_undo:
				found["undo"] = Rect2(14, dock() + 4, 152, 22)
	if page in [Page.RIVER, Page.END]:
		found["menu"] = Rect2(WIDTH - 26, insets.x, 26, 28)
	return found


func _button_at(at: Vector2) -> String:
	var all: Dictionary[String, Rect2] = buttons()
	for button: String in all:
		if all[button].has_point(at):
			return button
	return ""


func _place_at(at: Vector2) -> int:
	for place: int in River.WAITING:
		if absf(at.x - slot_x(place)) <= 21.0 and at.y >= dock() - 4:
			return place
	return NONE


## The seat over or under the finger, taken or not. The finger may stay below the boat and not hide it.
func _seat_at(at: Vector2) -> int:
	if at.y < rim() - 60 or at.y > dock() - 6:
		return NOWHERE
	return clampi(roundi((at.x - CENTRE) / PITCH) + River.MIDDLE, 0, River.SEATS - 1)


func _process(raw_delta: float) -> void:
	var delta: float = minf(raw_delta, 0.05) # after a phone call the clock must not jump
	clock += delta
	if not busy:
		if page == Page.RIVER:
			_pass_time(minf(raw_delta, 0.25)) # nor may the storm
		seen_seconds = seconds_left()
	dust = move_toward(dust, _front(), 190.0 * delta) if river.end == River.End.CAUGHT else lerpf(dust, _front(), 1.0 - exp(-4.0 * delta))
	scroll = lerpf(scroll, _scroll_to, 1.0 - exp(-7.0 * delta))
	var goal: float = 0.0
	for seat: int in River.SEATS:
		if seen_kinds[seat] != River.NOBODY:
			goal += River.WEIGHT[seen_kinds[seat]] * (seat - River.MIDDLE)
		shift[seat] = shift[seat].move_toward(Vector2.ZERO, 120.0 * delta)
	if held != NONE and over >= 0:
		goal += River.WEIGHT[river.waiting[held].x] * (over - River.MIDDLE)
	_lean_speed += ((goal - lean) * 90.0 - _lean_speed * (19.0 if save.calm else 11.0)) * delta
	lean += _lean_speed * delta
	for place: int in River.WAITING:
		slide[place] = move_toward(slide[place], 0.0, 260.0 * delta)
	for thing: Thing in things:
		thing.age += delta
		thing.at += thing.go * delta
		if thing.at.y >= thing.floats and thing.go.y > 0.0:
			thing.go = Vector2.ZERO
			thing.at.y = thing.floats
			thing.wet = true
		elif thing.what != "word" and not thing.wet:
			thing.go.y += 320.0 * delta
	things = things.filter(func(thing: Thing) -> bool: return thing.age < thing.life)
	# nothing moves fast while the player thinks, and the battery lasts longer
	Engine.max_fps = 60 if busy or _finger != NONE or not things.is_empty() or absf(_scroll_to - scroll) > 1.0 or absf(_lean_speed) > 0.5 else 30
