extends "res://tests/play.gd"
## Pictures for the store page, drawn by the game itself: the wide one, and photos of tests/shots.gd (taken at
## 360x640) enlarged to 1080x1920. Needs a window.
## --script res://tests/store.gd -- <folder with the photos> <folder to write to> <en|ar>

const PHOTOS: Array[String] = ["07_three_get_off", "63_storm", "10_a_meal", "23_town", "19_on_the_way", "40_over_we_go", "43_basra"]


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for i: int in PHOTOS.size():
		var photo: Image = Image.load_from_file("%s/%s.png" % [args[0], PHOTOS[i]])
		photo.convert(Image.FORMAT_RGB8) # Google wants no transparency
		photo.resize(1080, 1920, Image.INTERPOLATE_NEAREST)
		photo.save_png("%s/%s_%d.png" % [args[1], args[2], i + 1])
	root.size = Vector2i(1024, 500)
	await _launch()
	root.size_changed.disconnect(Callable(_game, "_fit"))
	root.content_scale_size = Vector2i(256, 125)
	var river: River = River.new(1)
	river.kinds = [River.Kind.HEN, River.Kind.WOLF, -1, River.Kind.GOAT, -1, River.Kind.CABBAGE, River.Kind.BUFFALO]
	river.tickets = [3, 4, 0, 2, 0, 5, 2]
	_go_to(river)
	_game.busy = true # nothing but the river and the boat: no buttons, no level, no words
	_game.speech = ""
	_game.position = Vector2(84, 0)
	_game.insets = Vector2i(-70, -127) # the bar above and the dock below fall outside the picture
	_game.set("_scroll_to", 2330.0)
	_game.scroll = 2330.0
	var logo: Sprite2D = Sprite2D.new()
	logo.texture = load("res://assets/logo_%s.png" % args[2])
	logo.position = Vector2(76, 32)
	root.add_child(logo)
	for i: int in 90:
		await process_frame
	await RenderingServer.frame_post_draw
	var wide: Image = root.get_texture().get_image()
	wide.convert(Image.FORMAT_RGB8)
	wide.resize(1024, 500, Image.INTERPOLATE_NEAREST)
	wide.save_png("%s/%s_wide.png" % [args[1], args[2]])
	_game.busy = false
	await _close()
	_new_phone()
	quit()
