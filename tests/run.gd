extends SceneTree
## The rules, the save and the words. --headless --script res://tests/run.gd   Exit code 0 only if everything passed.
## Every test returns true as its last line: GDScript skips the rest of a function that crashes.

const K: Dictionary = River.Kind
const Errors: GDScript = preload("res://tests/errors.gd")

var _errors: Errors = Errors.new()
var _failed: int = 0
var _passed: int = 0


func _initialize() -> void:
	OS.add_logger(_errors)
	for method: Dictionary in get_method_list():
		if (method.name as String).begins_with("test_"):
			var errors: int = _errors.seen
			if call(method.name) != true or _errors.seen > errors:
				_failed += 1
				print("DID NOT FINISH  ", method.name)
	print("%d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 or _passed == 0 else 0)


func check(ok: bool, what: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("FAILED  ", what)


## A boat with these passengers aboard, each [seat, kind, ticket], and this one first on the dock.
func boat(aboard: Array, first: Vector2i, stops: int = 0) -> River:
	var r: River = River.new(1)
	for one: Array in aboard:
		r.kinds[one[0]] = one[1]
		r.tickets[one[0]] = one[2]
	r.waiting[0] = first
	r.stops = stops
	return r


func to_seat(seat: int) -> Vector2i:
	return Vector2i(0, seat)


func test_lean_at_the_limit_is_safe_and_one_more_is_not() -> bool:
	var r: River = boat([[6, K.WOLF, 5]], Vector2i(K.CABBAGE, 5))
	check(r.tilt() == 9 and r.limit() == 9, "a wolf at the edge leans exactly to the limit")
	check(r.play(to_seat(3)).end == River.End.NONE, "the limit itself holds")
	r = boat([[6, K.WOLF, 5]], Vector2i(K.CABBAGE, 5))
	check(r.play(to_seat(4)).end == River.End.TIPPED_BOARDING and r.is_lost(), "one past the limit tips")
	check(r.stops == 0, "a boat that tips at the dock never sails")
	return true


func test_the_river_gets_rougher() -> bool:
	var limits: Array[int] = []
	for leg: int in 6:
		limits.append(boat([], Vector2i(K.HEN, 5), leg * River.LEG).limit())
	check(limits == River.LIMIT and River.JOURNEY == River.LEG * River.LIMIT.size(), "one limit per leg")
	check(River.new(1, 2).limit() == River.LIMIT[0] - 2, "each level of water takes one off")
	return true


func test_leaving_can_tip_the_boat() -> bool:
	var r: River = boat([[0, K.BUFFALO, 1], [6, K.BUFFALO, 4]], Vector2i(K.HEN, 4))
	check(r.tilt() == 0 and r.tilt(1) == 15, "the lean after the next stop is known before it")
	var turn: River.Turn = r.play(to_seat(3))
	check(turn.landed == [0] and turn.end == River.End.TIPPED_LEAVING, "the counterweight got off")
	r = boat([[0, K.GOAT, 5], [6, K.WOLF, 5], [5, K.CABBAGE, 5]], Vector2i(K.WOLF, 5))
	turn = r.play(to_seat(1))
	check(turn.end == River.End.NONE and r.tilt() == 5, "a wolf eats the counterweight and the boat holds")
	r = boat([[0, K.GOAT, 5], [5, K.WOLF, 5], [6, K.GOAT, 5]], Vector2i(K.WOLF, 5), 5 * River.LEG)
	r.play(to_seat(1))
	check(r.last.eaten.size() == 2 and r.last.landed.is_empty(), "the last turn tells what happened in it")
	return true


func test_melons_roll_to_the_low_side() -> bool:
	var r: River = boat([[4, K.MELON, 5]], Vector2i(K.HEN, 5))
	check(r.play(to_seat(3)).rolled == [Vector2i(4, 5)] and r.kinds[5] == K.MELON and r.tickets[5] == 4, "rolls one seat, ticket and all")
	r = boat([[1, K.MELON, 5], [2, K.MELON, 5]], Vector2i(K.HEN, 5))
	check(r.play(to_seat(3)).rolled == [Vector2i(1, 0), Vector2i(2, 1)], "the lowest goes first and makes room")
	r = boat([[4, K.MELON, 5], [2, K.MELON, 5]], Vector2i(K.HEN, 5))
	check(r.play(to_seat(3)).rolled.is_empty(), "a level boat rolls nothing")
	r = boat([[5, K.MELON, 5], [6, K.HEN, 5]], Vector2i(K.HEN, 5))
	check(r.play(to_seat(3)).rolled.is_empty(), "a taken seat stops it")
	r = boat([[5, K.MELON, 5], [4, K.BUFFALO, 5]], Vector2i(K.HEN, 5))
	check(r.play(to_seat(3)).end == River.End.TIPPED_ROLLING, "it can tip the boat")
	return true


func test_landing_together_pays_more() -> bool:
	var r: River = boat([[2, K.GOAT, 1], [4, K.GOAT, 1]], Vector2i(K.HEN, 4))
	check(r.play(to_seat(3)).fare == 8 and r.score == 8 and r.delivered == 2, "(2+2) x 2 together")
	return true


func test_everyone_lands_at_a_town() -> bool:
	var r: River = boat([[2, K.GOAT, 2], [4, K.GOAT, 2]], Vector2i(K.HEN, 9), River.LEG - 2)
	check(r.ticket_of(0) == 2, "no ticket goes past the town")
	r.play(to_seat(3))
	r.waiting[0] = Vector2i(K.HEN, 7)
	var turn: River.Turn = r.play(to_seat(5))
	check(turn.town and turn.landed.size() == 4 and turn.fare == 6 * 4, "all four at once")
	check(r.kinds.count(River.NOBODY) == River.SEATS and r.leg() == 1, "the next leg starts with an empty boat")
	return true


func test_a_big_landing_wins_a_bead_back() -> bool:
	for beads: int in [2, 3]:
		var r: River = boat([[1, K.HEN, 1], [2, K.HEN, 1], [4, K.HEN, 1], [5, K.HEN, 1]], Vector2i(K.HEN, 1))
		r.beads = beads
		var turn: River.Turn = r.play(to_seat(3))
		check(turn.landed.size() == River.BEAD_BACK and r.beads == 3 and turn.bead_back == (beads == 2), "five together, from %d beads" % beads)
	return true


func test_meals() -> bool:
	var r: River = boat([[2, K.GOAT, 1]], Vector2i(K.CABBAGE, 1))
	var turn: River.Turn = r.play(to_seat(3))
	check(turn.eaten == [Vector2i(2, 3)] and r.beads == 2, "the goat eats the cabbage and a bead is lost")
	check(turn.landed == [2], "an eaten passenger does not land")
	r = boat([[1, K.GOAT, 5]], Vector2i(K.CABBAGE, 5))
	check(r.play(to_seat(3)).eaten.is_empty(), "one empty seat between them is enough")
	r = boat([[2, K.GOAT, 5], [4, K.GOAT, 5]], Vector2i(K.CABBAGE, 5))
	check(r.play(to_seat(3)).eaten.size() == 1, "nobody is eaten twice")
	return true


func test_beads() -> bool:
	var r: River = River.new(3)
	for i: int in 3:
		r.play(to_seat(River.AWAY))
	check(r.beads == 0 and r.stops == 3 and not r.is_over(), "three can be sent away")
	check(r.play(to_seat(River.AWAY)) == null and not r.is_over(), "without a bead nobody is sent away, and trying costs nothing")
	r.kinds[2] = K.GOAT
	r.tickets[2] = 4
	r.waiting[0] = Vector2i(K.CABBAGE, 4)
	check(r.play(to_seat(3)).end == River.End.NO_BEADS and r.is_lost(), "a meal without a bead ends the journey")
	check(r.stops == 3, "at the pier: it never got to the next stop, not to a town and not to Basra")
	check(r.play(to_seat(0)) == null and r.every_move().is_empty(), "nothing moves after the end")
	for beads: int in [0, 1, 2]:
		r = boat([[2, K.GOAT, 5], [1, K.CABBAGE, 5]], Vector2i(K.CABBAGE, 5))
		r.beads = beads
		check((r.play(to_seat(3)).end == River.End.NO_BEADS) == (beads < 2) and r.beads == 0 and r.kinds.count(K.CABBAGE) == 0, "two meals at once with %d beads: both are gone" % beads)
	return true


func test_a_full_boat_sails_on() -> bool:
	var aboard: Array = []
	for seat: int in River.SEATS:
		aboard.append([seat, K.HEN, 3])
	var r: River = boat(aboard, Vector2i(K.HEN, 3))
	var dock: Array[Vector2i] = r.waiting.duplicate()
	check(r.every_move() == [River.SAIL_ON], "the only move there is")
	r.play(River.SAIL_ON)
	check(r.stops == 1 and r.beads == 3 and r.waiting == dock and r.tickets == [2, 2, 2, 2, 2, 2, 2], "free, and nobody boards")
	check(River.new(1).play(River.SAIL_ON) == null, "refused while a seat is free")
	return true


## That the time is up comes in as a move, so it is saved, replayed and undone like every other.
func test_the_storm_ends_a_journey_between_two_towns() -> bool:
	var r: River = River.new(1)
	check(r.play(River.STORM) == null and r.moves.is_empty(), "a town is shelter")
	r.play(to_seat(3))
	r.play(to_seat(2))
	check(River.STORM not in r.every_move(), "nobody can choose it")
	var before: River = r.copy()
	var turn: River.Turn = r.play(River.STORM)
	check(turn != null and turn == r.last and turn.end == River.End.CAUGHT and r.is_lost(), "it ends the journey")
	check([r.stops, r.score, r.beads, r.kinds, r.waiting] == [2, before.score, before.beads, before.kinds, before.waiting], "and nothing else happens")
	check(r.play(to_seat(4)) == null, "nothing moves after it")
	var again: River = River.replay(1, 0, r.moves)
	check(again != null and again.end == River.End.CAUGHT, "the saved moves bring it back")
	var earlier: River = r.rescue()
	check(earlier != null and earlier.moves == before.moves, "the way back leads to the same place on the river")
	r = boat([], Vector2i(K.HEN, 3), 5)
	r.kinds.fill(K.HEN)
	r.tickets.fill(3)
	check(r.play(River.STORM) != null and r.end == River.End.CAUGHT, "a full boat is caught as well")
	return true


## Too little time is a wall and too much is no storm at all, so a change of these numbers has to be meant.
func test_how_much_time_there_is() -> bool:
	var seconds: Array[int] = []
	for leg: int in 6:
		seconds.append(boat([], Vector2i(K.HEN, 5), leg * River.LEG).head_start())
	check(seconds == [120, 120, 105, 90, 75, 60], "the storm starts closer, leg by leg")
	check(River.new(1, 2).head_start() == 140, "rougher water needs more thought and gets more time")
	var won: Array[int] = []
	for many: int in range(1, 6):
		var aboard: Array = []
		for seat: int in many:
			aboard.append([seat + 1, K.HEN, 1])
		won.append(boat(aboard, Vector2i(K.HEN, 4)).play(to_seat(6)).pushed)
	check(won == [0, 5, 15, 30, 30], "only landing together holds the storm back")
	check(boat([[2, K.HEN, 1], [4, K.HEN, 1]], Vector2i(K.HEN, 4), River.LEG - 1).play(to_seat(3)).pushed == 0, "at a town there is nothing to win, the storm stays behind")
	return true


func test_wrong_moves_change_nothing() -> bool:
	var r: River = boat([[2, K.GOAT, 5]], Vector2i(K.HEN, 5))
	for wrong: Vector2i in [Vector2i(0, 2), Vector2i(0, 7), Vector2i(0, -2), Vector2i(3, 0), Vector2i(-1, 0)]:
		check(r.play(wrong) == null, "refused %s" % wrong)
	check(r.stops == 0 and r.moves.is_empty() and r.waiting.size() == River.WAITING, "untouched")
	return true


## The promise the game makes: who comes next never depends on how you play.
func test_the_queue_is_honest() -> bool:
	var a: River = River.new(77)
	var b: River = River.new(77, 2)
	var same: bool = a.waiting == b.waiting
	for i: int in 3:
		a.play(Vector2i(0, River.AWAY))
		b.play(Vector2i(2 - i, [3, 2, 4][i]))
		same = same and a.waiting.back() == b.waiting.back()
	check(same, "same seed, different play, same newcomers")
	check(River.new(1).waiting != River.new(2).waiting, "different seeds differ")
	return true


func test_a_look_ahead_touches_nothing() -> bool:
	var r: River = River.new(9)
	r.play(Vector2i(1, 3))
	var before: Array = [r.kinds.duplicate(), r.tickets.duplicate(), r.waiting.duplicate(), r.stops, r.score, r.moves.size()]
	var seen: River.Turn = r.peek(Vector2i(0, 2))
	check(before == [r.kinds, r.tickets, r.waiting, r.stops, r.score, r.moves.size()], "the river is as it was")
	var done: River.Turn = r.play(Vector2i(0, 2))
	check(seen.lean == done.lean and seen.fare == done.fare and seen.end == done.end, "and it told the truth")
	return true


func test_random_journeys() -> bool:
	var lawful: bool = true
	var same: bool = true
	var saved: bool = true
	var arrived: int = 0
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	for s: int in 400:
		var r: River = River.new(s)
		while not r.is_over():
			var all: Array[Vector2i] = r.every_move()
			var good: Array[Vector2i] = all.filter(func(move: Vector2i) -> bool: return r.peek(move).end in [River.End.NONE, River.End.ARRIVED])
			var from: Array[Vector2i] = good if not good.is_empty() and rng.randf() < 0.97 else all
			r.play(from[rng.randi_range(0, from.size() - 1)])
			for seat: int in River.SEATS:
				lawful = lawful and (r.is_over() or (r.kinds[seat] == River.NOBODY) == (r.tickets[seat] == 0))
			lawful = lawful and (r.is_over() or absi(r.tilt()) <= River.LIMIT[maxi(r.stops - 1, 0) / River.LEG]) and r.beads in range(0, 4)
		lawful = lawful and r.stops <= 72 and (r.end == River.End.ARRIVED) == (r.stops == 72 and not r.is_lost())
		arrived += int(r.end == River.End.ARRIVED)
		var again: River = River.replay(s, 0, r.moves)
		same = same and [again.kinds, again.score, again.stops, again.end, again.beads] == [r.kinds, r.score, r.stops, r.end, r.beads]
		if r.is_lost():
			var earlier: River = r.rescue()
			saved = saved and not earlier.is_over() and earlier._can_go_on(River.SAFE)
	check(lawful, "no rule is ever broken")
	check(same, "seed and moves bring back the same journey")
	check(saved, "an undo always leaves a way on for a few stops")
	check(arrived > 0 and arrived < 400, "some arrive and some do not (%d of 400)" % arrived)
	check(River.replay(1, 0, [Vector2i(0, 3), Vector2i(0, 3)]) == null, "an impossible history is refused")
	return true


const FILE: String = "user://test_save.json"


## What lies on the phone: the file itself and the copy from the last start.
func write_file(text: String, copy: String = "") -> void:
	for part: Array in [[FILE, text], [FILE + ".old", copy]]:
		var file: FileAccess = FileAccess.open(part[0], FileAccess.WRITE)
		file.store_string(part[1])
		file.close()


func remove_files() -> void:
	DirAccess.remove_absolute(FILE)
	DirAccess.remove_absolute(FILE + ".old")


func test_the_save_brings_everything_back() -> bool:
	write_file("")
	var a: Save = Save.new(FILE)
	check(a.river == null and a.is_newcomer() and a.chases == 0 and a.open_waters() == 1 and a.sound and not a.calm, "an empty file is a new phone")
	a.far[0] = River.JOURNEY
	a.best[0] = 412
	a.water = 1
	a.sound = false
	a.calm = true
	a.storm = false
	a.arabic = not a.arabic
	a.undone = true
	a.journeys = 7
	a.chases = 4
	a.marks[7] = 55
	a.thought = 91.25
	a.thoughts = 14
	for day: String in ["2026-12-24", "2026-12-24", "2026-12-25"]:
		a.opened_on(day)
	a.river = River.new(4_000_000_000, 1)
	for i: int in 4:
		a.river.play(Vector2i(i % 3, [3, 2, 4, River.AWAY][i]))
	a.seconds = 41.3
	a.write()
	a.write()
	var b: Save = Save.new(FILE)
	b.opened_on("2026-12-25")
	check([b.journeys, b.chases, b.days, b.thought, b.thoughts] == [7, 4, 2, 91.0, 14], "journeys, days and thinking are counted")
	check(b.marks == a.marks and b.marks.size() == 20 and b.marks[7] == 55, "the purse of every town, for each level of water")
	check(b.seconds == 42.0 and not b.storm, "the storm is where it was, to the second that had begun")
	check([b.far, b.best, b.water, b.sound, b.buzz, b.calm, b.arabic, b.undone] == [a.far, a.best, 1, false, true, true, a.arabic, true], "settings and records")
	check([b.river.run_seed, b.river.water, b.river.kinds, b.river.tickets, b.river.waiting, b.river.beads, b.river.moves] == [a.river.run_seed, 1, a.river.kinds, a.river.tickets, a.river.waiting, a.river.beads, a.river.moves], "the journey, move for move")
	check(not b.is_newcomer() and b.open_waters() == 2, "Basra opens the next level of water")
	return true


func test_a_record_only_grows() -> bool:
	write_file("")
	var s: Save = Save.new(FILE)
	s.river = River.new(5, 1)
	s.river.play(to_seat(3))
	s.best[1] = 500
	s.far[1] = 40
	s.record()
	check(s.best == [0, 500, 0, 0] and s.far == [0, 40, 0, 0], "a worse journey takes nothing away")
	s.leads = [600]
	s.record()
	check(s.best == [0, 600 + s.river.score, 0, 0], "a better one counts for the water it was sailed on, not for the next one")
	return true


func test_the_lead_is_saved_with_the_journey() -> bool:
	var a: Save = Save.new(FILE)
	a.river = River.new(5)
	while a.river.stops < River.LEG + 2:
		a.river.play(a.river.every_move().filter(func(move: Vector2i) -> bool: return not a.river.peek(move).end)[0])
	a.leads = [9]
	a.write()
	check(Save.new(FILE).leads == [9] and Save.new(FILE).coins() == a.river.score + 9, "a journey is worth its fares and its lead at every town")
	write_file(JSON.stringify({"version": 1, "far": [River.JOURNEY], "run": {"rules": 1, "seed": 5, "water": 1, "moves": []}}))
	check(Save.new(FILE).river != null and Save.new(FILE).seconds == 130.0, "a journey from before there were storms gets the whole time")
	for wrong: Array in [["[9,9]", 9], ["[1e300]", 0], ["[-4]", 0], ["[5000]", 99], ["7", 0], ["[]", 0]]:
		write_file(JSON.stringify({"version": 1, "run": {"rules": 1, "seed": 5, "moves": a.river.moves.map(func(move: Vector2i) -> int: return (move.x + 1) * 8 + move.y + 1), "leads": JSON.parse_string(wrong[0])}}))
		check(Save.new(FILE).coins() == a.river.score + wrong[1], "leads: " + wrong[0])
	return true


func test_the_save_survives_rubbish() -> bool:
	for rubbish: String in ["{", "[]", "null", "{\"version\":99,\"best\":[5]}", "{\"best\":[5]}"]:
		write_file(rubbish)
		check(Save.new(FILE).best == [0, 0, 0, 0] and Save.new(FILE).river == null, "rubbish: " + rubbish)
	write_file('{"version":1,"best":["x",-5,1e300,7,8,9],"marks":[3,"x",-1],"far":[72,999],"water":77,"sound":"no","arabic":3,"chases":-5,"run":{"rules":1,"seed":5,"water":9,"moves":[8,"a"]}}')
	var s: Save = Save.new(FILE)
	check(s.marks.slice(0, 4) == [3, 0, 0, 0] and s.best == [0, 0, 0, 7] and s.far == [72, 72, 0, 0] and s.water == 2 and s.sound and s.chases == 0 and s.river == null, "what is wrong is left out, the rest is kept")
	for run: String in ['{"rules":0,"seed":5,"moves":[]}', '{"rules":1,"moves":[]}', '{"rules":1,"seed":5}', '{"rules":1,"seed":5,"moves":[-3]}', '{"rules":1,"seed":5,"moves":[12,12]}', '[]', '7']:
		write_file('{"version":1,"run":%s}' % run)
		check(Save.new(FILE).river == null, "impossible journey: " + run)
	write_file('{"version":1,"run":{"rules":1,"seed":5,"moves":[]}}')
	check(Save.new(FILE).river != null, "and a possible one is kept")
	check(Save.new(FILE).storm and Save.new(FILE).seconds == 120.0, "a journey from before there was a storm gets the whole time")
	for wrong: Array in [["-3", 1.0], ["0", 1.0], ["1e300", 120.0], ["5000", 999.0], ["\"9\"", 120.0], ["null", 120.0]]:
		write_file('{"version":1,"storm":7,"run":{"rules":1,"seed":5,"moves":[],"seconds":%s}}' % wrong[0])
		check(Save.new(FILE).seconds == wrong[1] and Save.new(FILE).storm, "seconds: " + wrong[0])
	remove_files()
	check(Save.new(FILE).river == null, "no file at all")
	s.write()
	check(not s.failed, "written")
	var lost: Save = Save.new("user://no_such_folder/save.json")
	lost.write()
	check(lost.failed, "a save that did not reach the disk says so")
	remove_files()
	return true


## A phone that dies at the wrong moment can leave a file empty, however carefully it was written.
func test_a_broken_file_costs_no_more_than_one_sitting() -> bool:
	remove_files()
	var s: Save = Save.new(FILE)
	s.best[0] = 412
	s.write()
	s = Save.new(FILE)
	s.best[0] = 500
	s.write()
	var played: String = FileAccess.get_file_as_string(FILE)
	var copy: String = FileAccess.get_file_as_string(FILE + ".old")
	for broken: String in ["", played.left(40), "[]"]:
		write_file(broken, copy)
		check(Save.new(FILE).best[0] == 412, "what was there at the last start is still there: " + broken)
	DirAccess.remove_absolute(FILE)
	check(Save.new(FILE).best[0] == 412, "also if the file is gone")
	write_file(played, copy)
	check(Save.new(FILE).best[0] == 500, "but a whole file comes first")
	remove_files()
	return true


func test_words() -> bool:
	var text: PixelText = PixelText.new()
	for key: String in Words.ALL:
		for arabic: bool in [false, true]:
			var line: String = Words.say(key, arabic)
			if key in ["together", "pop_together"]:
				line = line % [7, 119]
			elif key == "played":
				line = line % ["10.12.3", 9999, 999]
			elif key in ["in", "short_of"]:
				line = line % [Words.say("samarra", arabic), 12]
			elif key == "next_was":
				line = line % Words.say("samarra", arabic)
			elif "%d" in line:
				line = line % 1000
			check(text.knows(line), "a letter is missing from the font: " + line)
			check(text.wide(line) <= 164, "%d wide: %s" % [text.wide(line), line])
	return true


func test_arabic_letters_join() -> bool:
	check(PixelText._units("لا 12+ب") == ["لا", " ", "12+", "ب"], "lam and alef are one, a number stays whole")
	var text: PixelText = PixelText.new()
	var joined: int = text.wide("ببب")
	check(joined < 3 * text.wide("ب") and text.wide("ب ب") > text.wide("بب"), "joined letters are shorter than lone ones")
	check(text._line("ا3").glyphs[0].x > text._line("ا3").glyphs[1].x, "the first letter stands on the right")
	for line: String in ["ببب", "3 سوا! +24", "وصلت البصرة!", "HEN"]:
		var least: int = 999
		var most: int = 0
		for glyph: Vector4i in text._line(line).glyphs:
			least = mini(least, glyph.x)
			most = maxi(most, glyph.x + glyph.y)
		check(least == 0 and most == text.wide(line), "from edge to edge: " + line)
	return true
