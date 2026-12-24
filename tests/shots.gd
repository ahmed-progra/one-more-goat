extends "res://tests/play.gd"
## Photographs the real scene wherever there is something to look at. Needs a window.
## --script res://tests/shots.gd -- <folder> <en|ar> <width> <height> [first warnings towns storm endings menus]

var _out: String
var _arabic: bool


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_out = args[0]
	_arabic = args[1] == "ar"
	root.size = Vector2i(int(args[2]), int(args[3]))
	root.unfocusable = true # a window that loses the focus shows the menu, and that would be in every photo
	await _launch()
	_game.save.arabic = _arabic
	var parts: Dictionary[String, Callable] = {"first": _first_minute, "warnings": _warnings, "towns": _towns, "storm": _storm, "endings": _endings, "menus": _menus}
	for part: String in parts:
		if args.size() == 4 or part in args.slice(4):
			await parts[part].call()
	print("picture ", root.get_visible_rect().size, "  draw calls ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	await _close()
	_new_phone()
	quit()


func _shot(shot: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_out, shot])


func _show(river: River) -> void:
	_go_to(river)
	for i: int in 12:
		await process_frame


func _first_minute() -> void:
	_game.call("_think")
	_game.clock = 24.8 # the hand is halfway
	await _shot("01_start")
	await _tap(_slot(0))
	await _shot("02_chosen")
	await _tap(_slot(0))
	_finger(_slot(0), true)
	_slide(_slot(0) - Vector2(-10, 24))
	await _shot("03_lifted")
	_slide(_seat(3))
	for i: int in 8:
		await process_frame
	await _shot("04_over_a_seat")
	_finger(_seat(3), false)
	await _quiet()
	await _shot("05_first_stop")
	var hen: int = _game.river.waiting.find(Vector2i(River.Kind.HEN, 3))
	_finger(_slot(hen), true)
	_slide(_seat(1))
	await _shot("06_same_number")
	_finger(_seat(1), false)
	await _quiet()
	await _drag(_slot(_game.river.waiting.find(Vector2i(River.Kind.CABBAGE, 2))), _seat(5))
	_finger(_slot(0), true)
	_slide(_seat(2))
	await _shot("07_three_get_off")
	_finger(_seat(2), false)
	while _game.seen_score == 0:
		await process_frame
	for i: int in 8:
		await process_frame
	await _shot("08_together")
	await _quiet()


func _warnings() -> void:
	var river: River = River.new(1)
	river.kinds = [-1, -1, 0, -1, -1, 1, -1]
	river.tickets = [0, 0, 3, 0, 0, 1, 0]
	river.waiting = [Vector2i(River.Kind.GOAT, 3), Vector2i(River.Kind.BUFFALO, 4), Vector2i(River.Kind.MELON, 2)]
	await _show(river)
	_finger(_slot(0), true)
	_slide(_seat(3))
	await _shot("10_a_meal")
	_finger(_seat(3), false, 0, true)
	_finger(_slot(1), true)
	_slide(_seat(6))
	for i: int in 10:
		await process_frame
	await _shot("11_too_heavy")
	_finger(_seat(6), false)
	_game.clock = 22.5
	await _shot("09_asks_first")
	_finger(_slot(1), true)
	_slide(_game.sign_box().get_center())
	await _shot("12_away")
	_finger(_seat(3), false, 0, true)
	river.kinds = [3, 2, -1, -1, -1, 3, 1]
	river.tickets = [4, 4, 0, 0, 0, 1, 1]
	await _show(river)
	await _shot("13_next_stop_we_tip")
	river.kinds = [1, 1, 2, 5, 2, 1, 1]
	river.tickets = [4, 4, 5, 3, 2, 4, 5]
	await _show(river)
	await _shot("14_full")


func _towns() -> void:
	_game.save.chases = 3
	for leg: int in range(1, 6):
		await _town(leg)


func _town(leg: int) -> void:
	var river: River = _reach(leg * River.LEG - 1)
	await _show(river)
	_game.scroll = river.stops * Game.STOP
	await _shot("1%d_on_the_way" % (leg + 4))
	_game.save.marks[leg - 1] = 1 if leg % 2 == 1 else 9_000
	_game.play(_whole.moves[river.stops])
	while _game.banner == "":
		await process_frame
	for i: int in 8:
		await process_frame
	await _shot("2%d_town" % leg)
	while not _game.things.any(func(thing: Game.Thing) -> bool: return thing.text in [_game.words("here") % 9_000, _game.words("here_new") % _game.seen_score]):
		await process_frame
	for i: int in 20:
		await process_frame
	await _shot("2%d_town_record" % leg)
	await _quiet()
	await _shot("3%d_leg" % leg)


func _storm() -> void:
	_game.save.far[0] = maxi(_game.save.far[0], River.LEG)
	_game.save.chases = 1
	for at: Array in [[1, 118], [3, 62], [17, 34], [20, 9], [30, 40], [43, 25], [54, 30]]:
		_go_to(_reach(at[0]))
		_game.scroll = at[0] * Game.STOP
		_game.set("_scroll_to", _game.scroll)
		_game.save.seconds = at[1]
		_game.seen_seconds = at[1]
		_game.dust = _game.call("_front")
		for i: int in 4:
			await process_frame
		await _shot("6%d_storm" % [1, 3, 17, 20, 30, 43, 54].find(at[0]))
	var river: River = River.new(1)
	river.stops = 17
	river.kinds = [-1, 1, 1, -1, 1, 2, -1]
	river.tickets = [0, 5, 3, 0, 3, 3, 0]
	river.waiting = [Vector2i(River.Kind.HEN, 3), Vector2i(River.Kind.WOLF, 5), Vector2i(River.Kind.GOAT, 4)]
	_go_to(river)
	_game.save.seconds = 21
	_game.dust = Game.CENTRE - 21
	_finger(_slot(0), true)
	_slide(_seat(3))
	await _shot("69_what_a_group_wins")
	_finger(_seat(3), false, 0, true)
	river.tickets = [0, 1, 1, 0, 1, 1, 0]
	_go_to(river)
	_game.save.seconds = 21
	_game.play(Vector2i(0, 3))
	while _game.seen_seconds < 45.0:
		await process_frame
	for i: int in 10:
		await process_frame
	await _shot("6a_pushed_back")
	await _quiet()
	_go_to(_reach(20))
	_game.set("_scroll_to", 20 * Game.STOP)
	await _panel_ready()
	_game.save.seconds = 0.05
	while not _game.river.is_over():
		await process_frame
	for i: int in 14:
		await process_frame
	await _shot("67_over_the_boat")
	await _quiet()
	await _panel_ready()
	await _shot("68_caught")
	_game.save.seconds = 83
	_go_to(_reach(2 * River.LEG - 1))
	_game.scroll = _game.river.stops * Game.STOP
	_game.dust = Game.CENTRE - 83
	_game.play(_whole.moves[_game.river.stops])
	while _game.seen_seconds > 45.0:
		await process_frame
	await _shot("6b_the_lead_is_paid")
	await _quiet()


func _endings() -> void:
	var river: River = _reach(30)
	river.kinds = [2, -1, 1, 3, 1, 5, -1]
	river.tickets = [4, 0, 5, 3, 2, 4, 0]
	river.waiting[0] = Vector2i(River.Kind.BUFFALO, 4)
	_go_to(river)
	_game.play(Vector2i(0, 6))
	while not _game.wrecked:
		await process_frame
	for i: int in 9:
		await process_frame
	await _shot("40_over_we_go")
	await _quiet()
	await _panel_ready()
	await _shot("41_end")
	river = _reach(20)
	river.kinds = [-1, 0, 2, -1, 1, -1, -1]
	river.tickets = [0, 5, 5, 0, 3, 0, 0]
	river.beads = 0
	_go_to(river)
	_game.play(Vector2i(0, 5))
	await _quiet()
	await _panel_ready()
	await _shot("42_end_no_beads")
	_go_to(_reach(River.JOURNEY - 1))
	_game.play(_whole.moves.back())
	while _game.busy and _game.banner == "":
		await process_frame
	while _game.banner != "":
		await process_frame
	for i: int in 8:
		await process_frame
	await _shot("43_basra")
	await _quiet()
	await _panel_ready()
	await _shot("44_end_arrived")
	await _tap(_button("again"))
	for i: int in 90:
		await process_frame
	await _shot("45_high_water")


func _menus() -> void:
	_game.save.best[0] = 20
	_game.save.far[0] = 5
	_game.start(Game.FIRST_SEED)
	await _shot("46_second_start")
	_game.save.far[0] = 30
	_game.start(Game.FIRST_SEED)
	await _shot("47_start_with_best")
	await _tap(_button("menu"))
	await _shot("50_menu")
	_game.save.chases = 3
	_go_to(_reach(15))
	await _tap(_button("menu"))
	_game.save.thought = 92.0
	_game.save.thoughts = 11
	await _shot("52_menu_in_the_storm")
	await _tap(_button("restart"))
	await _shot("51_sure")
