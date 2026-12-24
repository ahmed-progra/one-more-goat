extends SceneTree
## Plays the real scene with real touches. Exit code 0 only if everything passed:
## --headless --fixed-fps 60 --script res://tests/play.gd   (without the fixed rate it takes as long as playing)
## Every test returns true as its last line: GDScript skips the rest of a function that crashes.

const Errors: GDScript = preload("res://tests/errors.gd")

var _errors: Errors = Errors.new()
var _file: String = "user://test_%d.json" % OS.get_process_id()
var _failed: int = 0
var _passed: int = 0
var _game: Game
var _testing: bool = false
var _whole: River ## A journey all the way to Basra. Every test that needs a boat under way takes a part of it.


## What there was to see while a move was played back.
class Film:
	var words: Dictionary[Game.Thing, String] = {}
	var nearest: float = INF ## pixels between two words, one above the other
	var score: int = 0 ## the most in the purse
	var least: float = INF ## on the clock
	var most: float = 0.0
	var dust: float = -INF ## how far the storm came
	var still: bool = true ## nobody aboard moved
	var wrecked: bool = false


func _initialize() -> void:
	OS.add_logger(_errors)
	_run.call_deferred()


func _run() -> void:
	_testing = true
	for method: Dictionary in get_method_list():
		if (method.name as String).begins_with("test_"):
			var errors: int = _errors.seen
			_new_phone()
			root.size = Vector2i(720, 1280)
			await _launch()
			var finished: bool = await call(method.name) == true
			await _close()
			if not finished or _errors.seen > errors:
				_failed += 1
				print("DID NOT FINISH  ", method.name)
	_new_phone()
	var until: int = Time.get_ticks_msec() + 300 # the last sounds let go of their files in real time, or Godot calls them lost
	while Time.get_ticks_msec() < until:
		await process_frame
	print("%d passed, %d failed" % [_passed, _failed])
	_testing = false
	quit(1 if _failed > 0 or _passed == 0 else 0)


## The game can leave by itself, and Godot calls that a success.
func _finalize() -> void:
	if _testing:
		print("DID NOT FINISH  the game left in the middle of the tests")
		quit(1)


func _new_phone() -> void:
	DirAccess.remove_absolute(_file)
	DirAccess.remove_absolute(_file + ".old")


func check(ok: bool, what: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("FAILED  ", what)


func _launch() -> void:
	_game = (load("res://main.tscn") as PackedScene).instantiate()
	_game.save_path = _file
	root.add_child(_game)
	await process_frame


func _close() -> void:
	await _quiet()
	_game.free()


## Like a phone that kills the app: no goodbye, only what is in the file comes back.
func _relaunch() -> void:
	await _close()
	await _launch()


func _quiet() -> void:
	while _game.busy:
		await process_frame


## What has just come up ignores touches for its first moment.
func _panel_ready() -> void:
	while _game.clock - _game.page_at < 0.5:
		await process_frame


func _finger(at: Vector2, down: bool, index: int = 0, canceled: bool = false) -> void:
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.index = index
	touch.position = at + _game.position
	touch.pressed = down
	touch.canceled = canceled
	root.push_input(touch, true)


func _slide(at: Vector2, index: int = 0) -> void:
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.index = index
	drag.position = at + _game.position
	root.push_input(drag, true)


func _tap(at: Vector2) -> void:
	_finger(at, true)
	_finger(at, false)
	await _quiet()


func _drag(from: Vector2, to: Vector2) -> void:
	_finger(from, true)
	_slide(from.lerp(to, 0.5))
	_slide(to)
	_finger(to, false)
	await _quiet()


func _slot(place: int) -> Vector2:
	return Vector2(_game.slot_x(place), _game.dock() + 30)


func _seat(seat: int) -> Vector2:
	return Vector2(_game.seat_x(seat), _game.rim() + 40) # below the boat, as a thumb would be


func _button(button: String) -> Vector2:
	return _game.buttons()[button].get_center()


## Puts the scene in the middle of this journey.
func _go_to(river: River) -> void:
	_game.river = river
	_game.save.river = river
	_game.save.write()
	_game.things.clear()
	_game.call("_settle")


## A journey that a fair player, tests/bots.gd, brought to this stop.
func _reach(stop: int) -> River:
	var run_seed: int = 104 # this one arrives; if new rules change that, the search goes on from here
	while _whole == null or _whole.end != River.End.ARRIVED:
		_whole = River.new(run_seed)
		var bot: SceneTree = (load("res://tests/bots.gd") as GDScript).new()
		(bot.get("_rng") as RandomNumberGenerator).seed = run_seed
		while not _whole.is_over():
			_whole.play(bot.call("choose", _whole, "slips"))
		bot.free()
		run_seed += 1
	return River.replay(_whole.run_seed, 0, _whole.moves.slice(0, stop))


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


## Between two towns, with the storm this many seconds behind.
func _chase(seconds: float, stop: int = 14) -> void:
	_game.save.chases = maxi(_game.save.chases, 1)
	_go_to(_reach(stop))
	await _panel_ready()
	_game.save.seconds = seconds


## Looks on from the next move that begins until it is over.
func _watch() -> Film:
	var film: Film = Film.new()
	var aboard: Array[int] = _game.seen_kinds.duplicate()
	while not _game.busy:
		await process_frame
	while _game.busy:
		film.score = maxi(film.score, _game.seen_score)
		film.least = minf(film.least, _game.seen_seconds)
		film.most = maxf(film.most, _game.seen_seconds)
		film.dust = maxf(film.dust, _game.dust)
		film.still = film.still and _game.seen_kinds == aboard
		film.wrecked = film.wrecked or _game.wrecked
		for thing: Game.Thing in _game.things:
			if thing.what == "word":
				film.words[thing] = thing.text
		film.nearest = minf(film.nearest, _nearest())
		await process_frame
	film.nearest = minf(film.nearest, _nearest()) # what a hurried player is left with
	return film


## Pixels between two words over the boat, one above the other.
func _nearest() -> float:
	var heights: Array[float] = []
	for thing: Game.Thing in _game.things:
		if thing.what == "word" and thing.at.x == Game.CENTRE:
			heights.append(thing.at.y)
	heights.sort()
	var nearest: float = INF
	for i: int in range(1, heights.size()):
		nearest = minf(nearest, heights[i] - heights[i - 1])
	return nearest


## Where a finger lets go to play this move.
func _goal(move: Vector2i) -> Vector2:
	return _seat(move.y) if move.y != River.AWAY else _game.sign_box().get_center()


func test_first_launch_and_a_drag() -> bool:
	check(_game.dust < -50.0, "a clear sky")
	check(_game.page == Game.Page.RIVER and _game.river.moves.is_empty() and _game.river.run_seed == Game.FIRST_SEED, "straight into the first journey")
	check(_game.speech == Words.say("drag", _game.save.arabic), "the ferryman says what to do")
	_finger(_slot(0), true)
	check(_game.held == 0 and not _game.dragging, "a touch picks up")
	_slide(_seat(4))
	check(_game.dragging and _game.over == 4 and _game.forecast != null, "over a seat it is clear what would happen")
	_slide(_seat(4) + Vector2(12, 0))
	check(_game.over == 4, "near the line between two seats nobody jumps")
	_slide(_seat(5))
	check(_game.over == 5, "but a real move changes the seat")
	_finger(_seat(5), false)
	check(_game.river.stops == 1 and _game.busy, "letting go plays")
	await _quiet()
	check(_game.seen_kinds == _game.river.kinds and _game.held == Game.NONE, "and the boat shows it")
	return true


func test_changing_your_mind_is_free() -> bool:
	await _drag(_slot(1), Vector2(90, 60))
	check(_game.river.moves.is_empty() and _game.held == Game.NONE, "dropped in the sky: back on the dock")
	await _tap(_slot(1))
	check(_game.held == 1, "a tap chooses")
	await _tap(_slot(1))
	check(_game.held == Game.NONE, "a second tap puts back")
	_finger(_slot(1), true)
	_slide(_seat(3))
	_finger(_seat(3), false, 0, true)
	check(_game.river.moves.is_empty() and _game.held == Game.NONE and _game.over == Game.NOWHERE, "a touch the phone takes away plays nothing")
	_finger(_slot(1), true)
	_slide(_seat(3))
	_game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_finger(_seat(3), false)
	check(_game.river.moves.is_empty(), "a phone call in the middle of a drag plays nothing")
	await _tap(_seat(3))
	check(_game.river.moves.is_empty() and _game.speech == Words.say("first", _game.save.arabic), "a seat without a passenger says what is missing")
	return true


func test_two_taps() -> bool:
	await _tap(_slot(2))
	await _tap(_seat(2))
	check(_game.river.moves == [Vector2i(2, 2)], "passenger, then seat")
	await _tap(_seat(2))
	check(_game.river.moves.size() == 1 and _game.speech == Words.say(Game.NAMES[_game.river.kinds[2]], _game.save.arabic), "touching somebody aboard tells who they are")
	return true


func test_a_quick_tap_cannot_do_harm_without_a_warning() -> bool:
	var river: River = River.new(1)
	river.waiting = [Vector2i(River.Kind.BUFFALO, 4), Vector2i(River.Kind.GOAT, 3), Vector2i(River.Kind.HEN, 3)]
	_go_to(river)
	await _tap(_slot(0))
	await _tap(_seat(6))
	check(river.moves.is_empty() and _game.alarm and _game.over == 6, "the first tap only shows that we would tip")
	await _tap(_seat(5) + Vector2(9, 0))
	check(river.moves.is_empty() and _game.over == 5, "a tap on the edge of the next seat means the next seat")
	await _tap(_slot(1))
	check(_game.held == 1 and _game.over == Game.NOWHERE, "choosing somebody else forgets it")
	await _tap(_slot(0))
	await _tap(_seat(6))
	await _tap(_seat(6))
	check(river.is_lost(), "the second tap does it")
	return true


func test_a_slip_cannot_end_the_journey() -> bool:
	var river: River = River.new(1)
	river.kinds[6] = River.Kind.WOLF
	river.tickets[6] = 5
	river.kinds[3] = River.Kind.MELON
	river.tickets[3] = 5
	river.waiting = [Vector2i(River.Kind.BUFFALO, 4), Vector2i(River.Kind.HEN, 4), Vector2i(River.Kind.HEN, 3)]
	_go_to(river)
	check(not _game.waits_for_yes(), "nothing asked yet")
	await _drag(_slot(0), _seat(5))
	check(river.moves.is_empty() and _game.over == 5 and _game.waits_for_yes(), "a drop that would tip the boat stays in the air")
	await _drag(_slot(0), Vector2(90, 60))
	check(_game.held == Game.NONE, "and can still go back to the dock")
	var away: Vector2 = _game.sign_box().get_center()
	_finger(_slot(1), true)
	_slide(away)
	check(_game.alarm and _game.speech == Words.say("rolls", _game.save.arabic), "sending somebody away can tip the boat too, and says so")
	_finger(away, false)
	check(river.moves.is_empty(), "and asks")
	await _drag(_slot(1), away)
	check(river.end == River.End.TIPPED_ROLLING, "carried there a second time, it happens")
	return true


func test_nobody_changes_seats() -> bool:
	await _drag(_slot(0), _seat(3))
	_finger(_seat(3), true)
	_slide(_seat(1))
	check(_game.speech == Words.say("stays", _game.save.arabic), "pulling at somebody aboard explains why nothing moves")
	_finger(_seat(1), false)
	check(_game.river.moves.size() == 1, "and plays nothing")
	return true


func test_other_fingers() -> bool:
	_finger(Vector2(178, _game.rim() + 20), true, 0)
	_finger(_slot(0), true, 1)
	_slide(_seat(3), 1)
	_finger(_slot(2), true, 2)
	check(_game.held == 0 and _game.over == 3, "a palm on the edge and a third finger change nothing")
	_finger(_seat(3), false, 1)
	check(_game.river.moves == [Vector2i(0, 3)], "the drag still lands")
	_finger(_slot(2), false, 2)
	_finger(Vector2(178, 200), false, 0)
	return true


func test_two_thumbs() -> bool:
	_finger(_slot(1), true, 0)
	_finger(_seat(4), true, 1)
	check(_game.held == 1 and _game.over == 4, "the left thumb still rests on the passenger, the right one is on the seat")
	_finger(_seat(4), false, 1)
	check(_game.river.moves == [Vector2i(1, 4)], "and places")
	_finger(_slot(1), false, 0)
	await _quiet()
	check(_game.river.moves.size() == 1, "lifting the left one plays nothing more")
	return true


func test_sending_away_is_never_an_accident() -> bool:
	var away: Vector2 = _game.sign_box().get_center()
	await _tap(away)
	check(_game.river.moves.is_empty(), "nobody chosen")
	await _tap(_slot(0))
	await _tap(away)
	check(_game.river.beads == 3, "the first tap only asks")
	await _tap(_slot(1))
	await _tap(away)
	check(_game.river.beads == 3, "choosing somebody else asks again")
	await _tap(away)
	check(_game.river.beads == 2 and _game.river.moves == [Vector2i(1, River.AWAY)], "the second tap does it")
	await _drag(_slot(0), away)
	await _drag(_slot(0), away)
	check(_game.river.beads == 0 and _game.seen_beads == 0, "carrying them to the sign is clear enough")
	await _drag(_slot(0), away)
	check(_game.river.moves.size() == 3 and not _game.river.is_over(), "without beads nothing happens")
	return true


func test_a_fast_player_loses_no_touch() -> bool:
	_finger(_slot(0), true)
	_slide(_seat(3))
	_finger(_seat(3), false)
	check(_game.busy, "the first is still being played back")
	_finger(_slot(0), true)
	_slide(_seat(2))
	_finger(_seat(2), false)
	await _quiet()
	check(_game.river.moves == [Vector2i(0, 3), Vector2i(0, 2)], "both moves count")
	_game.save.storm = false
	_go_to(_reach(River.LEG - 1))
	var began: float = _game.clock
	_game.play(_whole.moves[_game.river.stops])
	_finger(_slot(0), true)
	await _quiet()
	check(_game.river.stops == River.LEG and _game.clock - began < 0.5, "and nobody has to wait for a feast, %.1f seconds" % (_game.clock - began))
	_go_to(_reach(River.LEG))
	_game.play(_whole.moves[_game.river.stops])
	_finger(_slot(0), true)
	_game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await _quiet()
	check(_game.held == Game.NONE, "but a finger that a phone call took away holds nobody")
	return true


func test_killed_and_opened_again() -> bool:
	for seat: int in [3, 2, 4]:
		_finger(_slot(0), true)
		_slide(_seat(seat))
		_finger(_seat(seat), false)
		var saved: Save = Save.new(_file)
		check(saved.river != null and saved.river.moves == _game.river.moves, "in the file before it is on the screen")
		await _quiet()
	var before: River = _game.river
	await _relaunch()
	check([_game.river.moves, _game.river.kinds, _game.river.tickets, _game.river.waiting, _game.river.score] == [before.moves, before.kinds, before.tickets, before.waiting, before.score], "the same journey goes on")
	check(_game.page == Game.Page.RIVER and _game.seen_kinds == before.kinds, "and it is what you see")
	return true


func test_menu_and_back() -> bool:
	await _drag(_slot(0), _seat(3))
	_game.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_game.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(_game.page == Game.Page.MENU, "back opens the menu, and a doubled gesture does not leave")
	var arabic: bool = _game.save.arabic
	await _panel_ready()
	for button: String in ["sound", "buzz", "calm", "storm", "language"]:
		await _tap(_button(button))
	await _tap(_button("restart"))
	check(_game.page == Game.Page.SURE, "a journey under way is not thrown away by one tap")
	await _panel_ready()
	await _tap(_button("no"))
	check(_game.page == Game.Page.RIVER and _game.river.moves.size() == 1, "no means no")
	await _relaunch()
	check([_game.save.sound, _game.save.buzz, _game.save.calm, _game.save.storm, _game.save.arabic] == [false, false, true, false, not arabic], "settings stay")
	await _tap(_button("menu"))
	await _tap(_button("restart"))
	await _panel_ready()
	await _tap(_button("yes"))
	check(_game.page == Game.Page.RIVER and _game.river.moves.is_empty(), "yes starts again")
	_finger(_button("menu"), true)
	_finger(Vector2(90, 200), false)
	check(_game.page == Game.Page.RIVER, "a finger that slides off a button does not press it")
	await _tap(_button("menu"))
	_game.set("_back_at", -1000)
	_game.back()
	check(_game.page == Game.Page.RIVER, "back closes a menu that the button opened")
	return true


func test_a_double_tap_answers_no_question() -> bool:
	await _drag(_slot(0), _seat(3))
	await _tap(_button("menu"))
	var at: Vector2 = _button("restart")
	await _tap(at)
	await _tap(at)
	check(_game.page == Game.Page.SURE and _game.river.moves.size() == 1, "a double tap on NEW JOURNEY only asks")
	await _panel_ready()
	await _tap(at)
	check(_game.page == Game.Page.RIVER and _game.river.moves.size() == 1, "and a slow one finds NO under the finger")
	_game.set("_back_at", -1000)
	_game.back()
	await _panel_ready()
	await _tap(_button("sound"))
	_game.set("_back_at", -1000)
	_game.back()
	check(_game.page == Game.Page.RIVER, "back does not leave the game once the menu has been used")
	return true


func test_a_hurried_tap_does_not_sail_on() -> bool:
	var river: River = River.new(1)
	for seat: int in range(1, River.SEATS):
		river.kinds[seat] = River.Kind.HEN
		river.tickets[seat] = 5
	_go_to(river)
	var below: Vector2 = Vector2(90, _game.dock() - 26)
	_finger(_slot(0), true)
	_slide(_seat(0))
	_finger(_seat(0), false)
	_finger(below, true)
	_finger(below, false)
	await _quiet()
	check(river.is_full() and river.stops == 1, "SAIL ON was not there when this finger came down")
	await _panel_ready()
	await _tap(_button("sail"))
	check(river.stops == 2, "now it is")
	return true


## Everybody to the right until it tips. The last one has to be meant.
func _capsize() -> void:
	while not _game.river.is_over():
		var seat: int = 6
		while not _game.river.can(Vector2i(0, seat)):
			seat -= 1
		await _drag(_slot(0), _seat(seat))


func test_losing_undoing_and_one_more() -> bool:
	await _capsize()
	check(_game.page == Game.Page.END and _game.wrecked and _game.river.is_lost(), "over the side")
	check(_game.save.far[0] == _game.river.stops and _game.save.best[0] == _game.river.score, "what was reached is kept")
	await _tap(_button("again"))
	check(_game.page == Game.Page.END, "a finger still tapping from the river does not skip the panel")
	await _panel_ready()
	var stops: int = _game.river.stops
	await _tap(_button("undo"))
	check(_game.page == Game.Page.RIVER and not _game.river.is_over() and not _game.wrecked and _game.river.stops <= stops, "undone")
	await _relaunch()
	check(_game.save.undone and not _game.river.is_over(), "closing the game does not bring the undo back")
	await _capsize()
	check(not _game.buttons().has("undo"), "only one")
	await _relaunch()
	check(_game.page == Game.Page.END, "opened again at the end")
	await _panel_ready()
	await _tap(_button("again"))
	check(_game.page == Game.Page.RIVER and _game.river.moves.is_empty() and not _game.save.undone, "one more goat")
	return true


## The four ways an ad can go wrong, with a stand-in for the ad library.
func test_an_ad_for_the_undo() -> bool:
	var calls: Array[Callable] = []
	_go_to(_lost())
	await _panel_ready()
	_game.film = func(done: Callable) -> void: calls.append(done)
	await _tap(_button("undo"))
	check(_game.river.is_over() and calls.size() == 1, "nothing is given before the ad has ended")
	calls[0].call(false)
	check(_game.river.is_over() and _game.can_undo, "closed early: no undo, and it may be tried again")
	await _tap(_button("undo"))
	calls[1].call(true)
	var river: River = _game.river
	check(not river.is_over() and _game.save.undone, "watched: undone")
	calls[1].call(true)
	calls[0].call(true)
	check(_game.river == river, "an ad that reports twice gives one undo")
	_go_to(_lost())
	_game.start(3)
	calls[1].call(true)
	check(_game.river.moves.is_empty(), "an ad that reports after a new journey began changes nothing")
	_go_to(_lost())
	await _panel_ready()
	await _tap(_button("undo"))
	_go_to(_lost())
	calls[2].call(true)
	check(_game.river.is_over() and _game.can_undo, "nor when that one is lost as well")
	_game.film = Callable()
	_go_to(_lost())
	await _panel_ready()
	await _tap(_button("undo"))
	check(not _game.river.is_over(), "no ad to show, or no internet: the undo is free")
	return true


## Everybody to the right until it tips.
func _lost(run_seed: int = 1) -> River:
	var river: River = River.new(run_seed)
	while not river.is_over():
		var seat: int = 6
		while not river.can(Vector2i(0, seat)):
			seat -= 1
		river.play(Vector2i(0, seat))
	_game.save.undone = false
	return river


func test_a_full_boat() -> bool:
	var river: River = River.new(1)
	for seat: int in River.SEATS:
		river.kinds[seat] = River.Kind.HEN
		river.tickets[seat] = 2
	_go_to(river)
	await _drag(_slot(0), _seat(3))
	check(river.stops == 0, "nobody else fits")
	await _panel_ready()
	await _tap(_button("sail"))
	check(river.stops == 1 and river.beads == 3, "sailing on is free")
	return true


func test_arriving_opens_the_next_water() -> bool:
	_go_to(_reach(River.JOURNEY - 1))
	_game.save.leads = [1, 1, 1, 1, 1]
	var last: Vector2i = _whole.moves.back()
	if last == River.SAIL_ON:
		await _panel_ready()
		await _tap(_button("sail"))
	else:
		await _drag(_slot(last.x), _goal(last))
	check(_game.page == Game.Page.END and _game.river.end == River.End.ARRIVED and not _game.wrecked, "Basra")
	check(Save.new(_file).leads.size() == 6, "six towns, six leads")
	check(_game.save.marks[River.JOURNEY / River.LEG - 1] == 0, "Basra writes nothing into the towns of the next water")
	check(_game.risen and _game.save.open_waters() == 2 and _game.save.water == 1 and not _game.can_undo, "the river rises")
	await _panel_ready()
	check(_game.is_cheering(), "and the ferryman is glad")
	await _tap(_button("again"))
	check(_game.river.water == 1 and _game.buttons().has("water"), "the next journey is on high water")
	await _tap(_button("water"))
	check(_game.river.water == 0 and _game.river.moves.is_empty(), "and the player may choose")
	return true


func test_where_there_is_no_storm() -> bool:
	await _drag(_slot(0), _seat(3))
	check(not _game.has_storm(), "a newcomer learns in peace")
	await _wait(1.0)
	check(_game.seen_seconds == INF and _game.dust < -50.0, "and sees neither a clock nor dust")
	await _tap(_button("menu"))
	check(not _game.is_hidden(), "the menu has nothing to hide")
	await _tap(_button("close"))
	var river: River = _reach(14)
	var ends_it: Callable = func(move: Vector2i) -> bool: return river.peek(move).end != River.End.NONE
	while not river.every_move().any(ends_it):
		river.play(_whole.moves[river.stops])
	_go_to(river)
	check(not _game.has_storm(), "wolves are enough for the first journey past Tikrit")
	_game.play(river.every_move().filter(ends_it)[0])
	await _quiet()
	_game.undo()
	check(_game.river.stops > River.LEG and not _game.save.is_newcomer() and not _game.has_storm(), "the way back brings no storm into it")
	_game.start(3)
	_game.play(Vector2i(0, 3))
	await _quiet()
	check(_game.has_storm(), "who has seen Tikrit is followed from Mosul on, among hens and goats")
	_go_to(_reach(River.LEG))
	await _wait(1.0)
	check(not _game.has_storm() and _game.dust < -50.0, "a town is shelter, the storm stays outside")
	_go_to(_reach(River.LEG + 1))
	check(_game.has_storm(), "the river behind it is not")
	check(_game.seen_seconds == _game.save.seconds, "and the clock is in sight at once, also for somebody whose next touch is already waiting")
	_game.save.seconds = 120.0
	await _wait(2.0)
	check(_game.dust > 0.0, "and so is the edge of the storm, however far away it is")
	root.size = Vector2i(1280, 720)
	await _wait(2.0)
	check(_game.position.x > 50.0 and _game.dust + _game.position.x > 0.0 and _game.dust < 0.0, "but no nearer than that on a wide screen, %.0f from its side" % (_game.dust + _game.position.x))
	root.size = Vector2i(720, 1280)
	await _wait(0.1)
	_game.save.storm = false
	check(not _game.has_storm(), "whoever wants to think in peace switches it off")
	return true


func test_the_storm_moves_only_while_the_player_thinks() -> bool:
	await _chase(60.0)
	await _wait(2.0)
	var left: float = _game.save.seconds
	check(left > 57.0 and left < 59.0, "two seconds of thinking are two seconds, %.1f left of 60" % left)
	check(absf(_game.seen_seconds - left) < 0.3 and absf(Game.CENTRE - _game.dust - left) < 3.0, "and two pixels, %.1f of %.1f" % [Game.CENTRE - _game.dust, left])
	for i: int in 5:
		_game.call("_process", 0.2)
	check(absf(_game.save.seconds - left + 1.0) < 0.1, "a slow phone gives no slower storm, %.1f seconds in one" % (left - _game.save.seconds))
	left = _game.save.seconds
	_game.call("_process", 9.0)
	check(_game.save.seconds > left - 0.5, "but one that hangs for a while costs next to nothing")
	await _tap(_button("menu"))
	left = _game.save.seconds
	check(_game.is_hidden(), "the menu hides the boat")
	await _tap(_button("restart"))
	check(_game.page == Game.Page.SURE and _game.is_hidden(), "and so does the question behind it")
	await _wait(1.0)
	check(_game.save.seconds == left, "behind both it stands still")
	await _tap(_button("no"))
	await _wait(0.5)
	check(_game.save.seconds < left, "and then comes on")
	left = _game.save.seconds
	for i: int in 5:
		await _wait(0.4)
		await _tap(_button("menu"))
		await _tap(_button("close"))
	check(_game.save.seconds < left - 1.0, "a look between two visits to the menu is not free, %.1f of 2 seconds counted" % (left - _game.save.seconds))
	_go_to(_reach(River.LEG))
	_game.save.seconds = 50.0
	await _wait(1.0)
	check(_game.save.seconds == 50.0, "nobody is hurried in a town")
	return true


func test_landing_together_pushes_the_storm_back() -> bool:
	_game.save.chases = 1
	for storm: bool in [false, true]:
		var river: River = River.new(1)
		river.stops = River.LEG + 2
		for seat: int in [2, 3, 4]:
			river.kinds[seat] = River.Kind.HEN
			river.tickets[seat] = 1
		river.waiting[0] = Vector2i(River.Kind.HEN, 5)
		_game.save.storm = storm
		_game.save.seconds = 40.0
		_go_to(river)
		_game.play(Vector2i(0, 5))
		check(_game.save.seconds == 55.0, "three together win fifteen seconds")
		var film: Film = await _watch()
		check(_game.save.seconds > 54.5, "and none is lost while it is shown")
		check(((Words.say("time", _game.save.arabic) % 15) in film.words.values()) == storm, "it is to be read in the air, if there is a storm")
		check(film.most == (55.0 if storm else INF), "and on the clock")
		check(_game.is_cheering(), "three at once make the ferryman throw his arms up")
	await _wait(2.0)
	check(not _game.is_cheering(), "for a moment")
	await _chase(3.0, 2 * River.LEG - 1)
	_game.play(_whole.moves[_game.river.stops])
	await _quiet()
	check(_game.river.stops == 2 * River.LEG and _game.save.seconds == 105.0, "a town leaves the storm behind, and the next leg has its own time")
	var tips: River = River.new(1)
	tips.stops = River.LEG + 2
	tips.kinds = [River.Kind.GOAT, River.Kind.GOAT, River.Kind.GOAT, -1, -1, River.Kind.BUFFALO, -1]
	tips.tickets = [1, 1, 1, 0, 0, 5, 0]
	tips.waiting[0] = Vector2i(River.Kind.HEN, 5)
	_go_to(tips)
	_game.save.seconds = 40.0
	_game.play(Vector2i(0, 3))
	await _quiet()
	check(tips.end == River.End.TIPPED_LEAVING and tips.last.pushed == 15 and _game.save.seconds == 40.0, "a landing that sinks the boat wins nothing, or the way back would let it win twice")
	return true


## Without this the storm brings only hurry: what the next stop wins is the same whoever boards.
func test_the_clock_shows_what_a_passenger_would_win() -> bool:
	var river: River = River.new(1)
	river.stops = River.LEG + 2
	river.kinds = [-1, 1, -1, 1, -1, 1, -1]
	river.tickets = [0, 4, 0, 4, 0, 6, 0]
	river.waiting = [Vector2i(River.Kind.HEN, 4), Vector2i(River.Kind.HEN, 6), Vector2i(River.Kind.HEN, 5)]
	_game.save.chases = 1
	_game.save.seconds = 60.0
	_go_to(river)
	check(_game.time_to_win() == 0, "nobody is chosen")
	for wins: Array in [[0, 15], [1, 5], [2, 0]]:
		await _tap(_slot(wins[0]))
		check(_game.time_to_win() == wins[1], "passenger %d would win %d seconds" % wins)
	await _tap(_slot(0))
	_finger(_slot(0), true)
	_slide(_game.sign_box().get_center())
	check(_game.over == River.AWAY and _game.time_to_win() == 0, "not if sent away")
	_finger(_slot(0), false, 0, true)
	river.stops = 2 * River.LEG - 4
	await _tap(_slot(0))
	check(_game.held == 0 and _game.time_to_win() == 0, "and in a town nobody wins time")
	river.stops = River.LEG + 2
	river.waiting[0].x = River.Kind.WOLF
	await _tap(_seat(0))
	check(_game.held == 0 and _game.alarm and _game.time_to_win() == 0, "nor for a seat where somebody would be eaten")
	return true


## A reason to be quick for everybody, also for those whom the storm never reaches.
## A whole journey is a long way to the next record. Every town has its own.
func test_every_town_remembers_the_fullest_purse() -> bool:
	_game.save.storm = false
	var said: Array[String] = []
	var coins: int = 0
	for before: int in [0, 1, 9_000]:
		await _chase(60.0, 2 * River.LEG - 1)
		_game.save.best[0] = 9_999
		_game.save.marks[1] = before
		_game.play(_whole.moves[_game.river.stops])
		var film: Film = await _watch()
		coins = _game.save.coins()
		check(film.nearest > 12.0, "no words lie over others, %.0f pixels between them" % film.nearest)
		check(_game.save.marks[1] == maxi(before, coins) and Save.new(_file).marks == _game.save.marks, "kept, in the file too, and never made smaller")
		said.append(" ".join(film.words.values()))
	check(not said[0].contains(_game.words("here_new") % coins) and not said[0].contains(_game.words("here") % 0), "a first visit is no record")
	check(said[1].contains(_game.words("here_new") % coins), "more than ever before in this town")
	check(said[2].contains(_game.words("here") % 9_000), "or what there is to beat")
	check(_game.save.marks[0] == 0 and _game.save.marks[2] == 0, "the other towns have their own")
	await _chase(60.0, 2 * River.LEG - 1)
	_game.save.best[0] = 1 + _game.save.coins()
	_game.save.marks[1] = 1
	_game.play(_whole.moves[_game.river.stops])
	var both: String = " ".join((await _watch()).words.values())
	check(both.contains(_game.words("beaten")) and not both.contains(_game.words("here_new") % coins), "the great record is enough news for one moment")
	return true


func test_the_lead_over_the_storm_is_paid_in_town() -> bool:
	await _chase(47.0, 2 * River.LEG - 1)
	await process_frame
	var before: int = _game.seen_score
	var move: Vector2i = _whole.moves[_game.river.stops]
	_game.save.best[0] = before + _game.river.peek(move).fare + 1
	Engine.time_scale = 4.0 # like a phone that manages fifteen pictures a second
	_game.play(move)
	var film: Film = await _watch()
	Engine.time_scale = 1.0
	check(film.dust < 48.0 and _game.dust < 0.0, "the storm turns away from the town and does not follow the seconds that are counted, it came to %.0f" % film.dust)
	check(film.nearest > 12.0, "no words lie over others, %.0f pixels between them" % film.nearest)
	check(_game.river.stops == 2 * River.LEG and _game.seen_score == before + _game.river.last.fare + 4, "a coin for every ten seconds")
	check(film.score == _game.seen_score and film.least < 10.0, "they run off the clock and into the purse, no more and no less")
	check(film.words.values().count(Words.say("lead", _game.save.arabic) % 4) == 1, "and the ferryman says what for")
	check(film.words.values().count(Words.say("beaten", _game.save.arabic)) == 1, "the record is beaten once, not with every coin")
	check(_game.save.coins() == _game.seen_score and Save.new(_file).coins() == _game.seen_score, "and it is in the file")
	await _chase(49.3, 2 * River.LEG - 1)
	_game.play(_whole.moves[_game.river.stops])
	check(_game.save.leads.back() == 5, "the clock said 50, so five coins")
	create_timer(0.4).timeout.connect(_finger.bind(_slot(0), true))
	film = await _watch()
	check(film.nearest > 12.0, "nor do words lie over others when a touch cuts it short, %.0f pixels between them" % film.nearest)
	_finger(_slot(0), false)
	_game.save.storm = false
	await _chase(47.0, 3 * River.LEG - 1)
	before = _game.seen_score
	_game.play(_whole.moves[_game.river.stops])
	await _quiet()
	check(_game.seen_score == before + _game.river.last.fare, "without a storm there is no lead")
	_game.save.storm = true
	_go_to(_lost())
	_game.save.leads = [5, 7]
	_game.save.best[0] = 0
	_game.undo()
	check(_game.save.leads.is_empty(), "the way back to before a town is also the way back to before its coins")
	_go_to(_reach(14))
	_game.save.leads = [5]
	var coins: int = _game.river.score + 5
	_game.start(3)
	check(_game.save.best[0] == coins and _game.save.coins() == 0, "the record counts them, the next journey starts without")
	return true


func test_the_way_back_from_a_town_brings_no_fresh_clock() -> bool:
	var river: River = _reach(2 * River.LEG - 1)
	river.beads = 0
	river.kinds = [River.Kind.GOAT, River.Kind.CABBAGE, -1, -1, -1, -1, -1]
	river.tickets = [1, 1, 0, 0, 0, 0, 0]
	_go_to(river)
	_game.save.seconds = 40
	_game.play(Vector2i(0, 3))
	await _quiet()
	check(_game.river.end == River.End.NO_BEADS and _game.river.stops == 2 * River.LEG - 1, "eaten at the last pier before Samarra")
	_game.undo()
	check(_game.river.stops < 2 * River.LEG and absf(_game.save.seconds - 40.0) < 1.0, "the storm is where it was")
	return true


## Otherwise somebody thinks in peace and still gets the coins for being quick.
func test_the_switch_is_no_way_to_win_time() -> bool:
	await _chase(90.0, 2 * River.LEG - 1)
	await _tap(_button("menu"))
	await _tap(_button("storm"))
	await _tap(_button("storm"))
	check(_game.save.storm and _game.save.seconds == 20.0, "switched on again, it is as near as the way that is left")
	_game.save.seconds = 7.0
	await _tap(_button("storm"))
	await _tap(_button("storm"))
	check(_game.save.seconds == 7.0, "and never further away than it was")
	return true


func test_the_last_seconds_are_heard() -> bool:
	var tick: AudioStreamPlayer = _game.get("_players").tap
	await _tap(_button("menu"))
	var button: float = tick.volume_db
	await _tap(_button("close"))
	await _chase(20.0)
	tick.pitch_scale = 0.5
	await _wait(2.0)
	check(tick.pitch_scale == 0.5, "with twenty left nothing ticks")
	_game.save.seconds = 6.0
	await _wait(2.0)
	check(tick.pitch_scale > 1.1 and tick.volume_db > button, "the last ten do, and louder than a button")
	return true


func test_the_storm_catches_who_waits() -> bool:
	await _chase(0.3)
	_game.save.leads = [5]
	_game.save.best[0] = _game.river.score + 3
	_game.river.kinds.fill(River.Kind.HEN)
	_game.seen_kinds.fill(River.Kind.HEN)
	var film: Film = await _watch()
	check(_game.page == Game.Page.END and _game.river.end == River.End.CAUGHT and not film.wrecked and film.still, "caught, and still afloat")
	check(_game.new_best and _game.save.thoughts == 0, "the coins for the lead count for the record, being caught is not a move")
	check(_game.save.far[0] == 14 and Save.new(_file).river.end == River.End.CAUGHT, "it is in the file like every other end")
	await _relaunch()
	check(_game.page == Game.Page.END and _game.dust > Game.WIDTH, "opened again, the boat is still in the dust")
	await _panel_ready()
	await _tap(_button("undo"))
	check(_game.river.stops == 14 and absf(_game.save.seconds - 120.0 * 10 / 12) < 1.0, "the way back brings the time for the stops that are left")
	_game.save.undone = false
	await _chase(0.3, 2 * River.LEG - 1)
	await _wait(1.0)
	await _quiet()
	_game.undo()
	check(_game.save.seconds == 20.0, "never less than twenty seconds")
	_go_to(_lost())
	_game.save.seconds = 101.0
	_game.undo()
	check(_game.save.seconds >= 101.0, "and what was left is not taken away")
	var run_seed: int = 1
	while _lost(run_seed).rescue().stops == _lost(run_seed).stops:
		run_seed += 1
	_go_to(_lost(run_seed))
	_game.save.seconds = 0.0
	var lost_at: int = _game.river.stops
	_game.undo()
	check(_game.river.stops < lost_at and absf(_game.save.seconds - 120.0 * _game.river.to_town() / River.LEG) < 0.1, "counted from where the way on begins, not from where it ended")
	return true


func test_a_passenger_in_the_air_may_still_land() -> bool:
	await _chase(0.3, 2 * River.LEG - 1)
	var move: Vector2i = _whole.moves[_game.river.stops]
	_finger(_slot(move.x), true)
	_slide(_goal(move))
	await _wait(1.2)
	check(not _game.river.is_over() and _game.save.seconds < 0.0, "the storm is here, but the hand was already moving")
	_finger(_goal(move), false)
	await _quiet()
	check(_game.river.stops == 2 * River.LEG and not _game.river.is_over(), "into the town at the last moment")
	await _chase(0.3, 2 * River.LEG - 1)
	await _tap(_slot(move.x))
	await _wait(1.2)
	await _tap(_goal(move))
	check(_game.river.stops == 2 * River.LEG and not _game.river.is_over(), "whoever taps has the same time as whoever drags")
	await _chase(0.3)
	move = _whole.moves[14]
	_finger(_slot(move.x), true)
	_slide(_goal(move))
	await _wait(1.2)
	_finger(_goal(move), false)
	await _quiet()
	check(_game.river.stops == 15 and _game.save.seconds > 2.9, "and out on the river the next turn begins with time to look, %.1f seconds" % _game.save.seconds)
	await _chase(0.3)
	_finger(_slot(0), true)
	_slide(_seat(3))
	await _wait(3.5)
	await _quiet()
	check(_game.river.end == River.End.CAUGHT, "it does not wait for ever")
	var full: River = _reach(14)
	full.kinds.fill(River.Kind.HEN)
	full.tickets.fill(5)
	_game.save.seconds = 60.0
	_go_to(full)
	await _panel_ready()
	var sail: Vector2 = _button("sail")
	_game.save.seconds = 0.2
	_finger(sail, true)
	await _wait(0.5)
	_finger(sail, false)
	await _quiet()
	check(full.stops == 15 and not full.is_over(), "a finger on SAIL ON has the same time")
	return true


## Otherwise the way to win is to look, leave, think, and come back.
func test_leaving_hides_the_boat_from_the_storm_and_from_the_player() -> bool:
	_game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(_game.page == Game.Page.RIVER, "without a storm there is nothing to hide")
	_go_to(_game.river)
	await _chase(47.0)
	check(_game.page == Game.Page.RIVER, "nor while the player is there")
	_game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var left: float = Save.new(_file).seconds
	check(_game.page == Game.Page.MENU and left > 45.0 and left <= 47.0, "the menu comes up and the time is written down")
	await _relaunch()
	check(_game.page == Game.Page.MENU and _game.save.seconds == left, "opened again, it is still the menu")
	check(_game.get("_leaving") == true, "and the back gesture leaves from there")
	await _panel_ready()
	await _tap(_button("close"))
	_game.play(_whole.moves[_game.river.stops])
	_game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _quiet()
	check(_game.page == Game.Page.MENU and _game.river.stops == 15, "left during a turn, it comes up after it")
	await _panel_ready()
	var row: Vector2 = _button("storm")
	await _tap(_button("close"))
	check(_game.page == Game.Page.RIVER, "once")
	_game.play(_whole.moves[_game.river.stops])
	_game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _tap(row)
	check(_game.page == Game.Page.MENU and _game.save.storm, "a touch that was meant for the boat changes no setting")
	await _tap(row)
	check(_game.save.storm, "nor does one that comes just as the menu has opened by itself")
	await _panel_ready()
	await _tap(row)
	check(not _game.save.storm, "after that it is a menu like any other")
	return true


func test_the_ferryman_explains_the_storm() -> bool:
	_game.save.far[0] = 30
	_game.save.chases = 2
	for stop: int in [1, 3]:
		_go_to(_reach(stop))
		check(_game.speech == Words.say({1: "storm_comes", 3: "storm_push"}[stop], _game.save.arabic), "in the first two journeys with a storm, at stop %d" % stop)
	_go_to(_reach(River.LEG + 1))
	check(_game.speech == "", "not again on every leg")
	_game.save.chases = 3
	_go_to(_reach(1))
	check(_game.speech == "", "and after that everybody knows")
	_game.save.chases = 1
	_game.save.storm = false
	_go_to(_reach(1))
	check(_game.speech == "", "who has switched it off need not know")
	_game.save.storm = true
	await _chase(0.1)
	await _wait(0.5)
	await _quiet()
	_game.start(3)
	check(_game.speech == Words.say("storm_off", _game.save.arabic), "whoever was caught hears where to switch it off")
	_game.play(Vector2i(0, 3))
	await _quiet()
	check(_game.speech != Words.say("storm_off", _game.save.arabic), "at the dock, not all the way")
	_game.start(4)
	check(_game.speech == "", "once")
	_go_to(_lost())
	_game.start(5)
	check(_game.speech == "", "and nobody else")
	return true


func test_thinking_is_measured() -> bool:
	_go_to(_game.river)
	await _wait(2.0)
	await _drag(_slot(0), _seat(3))
	check(_game.save.thoughts == 1 and _game.save.thought > 1.5 and _game.save.thought < 3.0, "two seconds for the first move, %.1f measured" % _game.save.thought)
	await _wait(1.0)
	await _drag(_slot(0), _seat(2))
	check(_game.save.thoughts == 2 and _game.save.thought > 2.5 and _game.save.thought < 4.5, "one for the second, %.1f together" % _game.save.thought)
	_game.set("_thinking", 900.0)
	_game.play(Vector2i(0, 4))
	check(_game.save.thoughts == 3 and _game.save.thought < 65.0, "a quarter of an hour is not a thought")
	return true


func test_every_town_shows_itself() -> bool:
	for leg: int in [1, 3, 5]:
		_go_to(_reach(leg * River.LEG))
		check(_game.speech == Words.say("leg%d" % leg, _game.save.arabic) and _game.page == Game.Page.RIVER, "leg %d is introduced" % leg)
	_go_to(_reach(River.LEG - 1))
	_game.play(_whole.moves[_game.river.stops])
	while _game.banner == "":
		await process_frame
	await _wait(1.1) # longer than the joy about three at once
	check(_game.banner != "" and _game.is_cheering(), "the ferryman is glad about every town")
	return true


## Whole pixels, no black bars and room for everything, on the screens people have.
func test_screens() -> bool:
	for size: Vector2i in [Vector2i(720, 1280), Vector2i(720, 1600), Vector2i(1080, 1920), Vector2i(1080, 2340), Vector2i(1080, 2400), Vector2i(1220, 2712), Vector2i(1440, 3120), Vector2i(1200, 1920), Vector2i(1768, 2208), Vector2i(540, 960)]:
		root.size = size
		_game.call("_fit")
		await process_frame
		var zoom: int = size.y / _game.height()
		check(_game.height() >= Game.HEIGHT and size.x / zoom >= Game.WIDTH and size.x - size.x / zoom * zoom < zoom, "%s at x%d shows %d rows" % [size, zoom, _game.height()])
		check(_game.rim() - 98 >= _game.insets.x + 28, "%s has room for the level above the boat" % size)
		for button: String in _game.buttons():
			var box: Rect2 = _game.buttons()[button]
			check(box.size.y * 0.38 >= 8.0 and box.size.x * 0.38 >= 8.0, "%s is big enough for a thumb" % button)
	return true


## Camera holes, gesture bars, and half a screen beside another app.
func test_the_safe_part_of_the_screen() -> bool:
	for screen: Array in [ # window, safe area as Android reports it, zoom, rows lost above and below
		[Vector2i(1080, 2400), Rect2i(0, 100, 1080, 2250), 6, Vector2i(17, 9)],
		[Vector2i(1080, 1200), Rect2i(0, 100, 1080, 2250), 3, Vector2i(34, 0)],
		[Vector2i(1080, 1200), Rect2i(0, 1200, 1080, 1200), 3, Vector2i.ZERO],
	]:
		root.size = screen[0]
		_game.call("_fit_into", screen[1])
		await process_frame
		check(screen[0].y / _game.height() == screen[2] and _game.insets == screen[3], "%s in %s: x%d %s" % [screen[1], screen[0], screen[0].y / _game.height(), _game.insets])
		check(_game.rim() - 98 >= _game.insets.x + 28, "and room for everything")
	return true
