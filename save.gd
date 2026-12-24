class_name Save
extends RefCounted
## Everything the phone remembers. Whatever comes from the disk is checked field by field, so a broken or
## edited file costs what was broken in it and never a crash.

const VERSION: int = 1
const TOWNS: int = River.JOURNEY / River.LEG - 1 ## on the way, without Basra

var best: Array[int] = [] ## most coins, for each level of water
var far: Array[int] = [] ## furthest stop, for each level of water
var marks: Array[int] = [] ## most coins on reaching each town before Basra, one level of water after the other
var water: int = 0 ## the level chosen for the next journey
var sound: bool = true
var buzz: bool = true
var calm: bool = false
var storm: bool = true
var arabic: bool = false
var journeys: int = 0 ## started, and on how many days: shown in the menu, sent nowhere. Testers may read them out.
var days: int = 0
var chases: int = 0 ## journeys with the storm behind them. The first is the one after somebody has seen Tikrit
var river: River ## the journey under way, or null
var undone: bool = false ## its one undo is used up
var seconds: float = 0.0 ## until the storm has caught the boat
var leads: Array[int] = [] ## coins for the lead over the storm, one entry for every town of this journey
var thought: float = 0.0 ## seconds spent thinking, over all moves: how the time in river.gd is to be set, once people have played
var thoughts: int = 0
var failed: bool = false ## the last write did not reach the disk
var _path: String
var _day: String = "" ## the last day it was opened


func _init(path: String) -> void:
	_path = path
	best.resize(River.WATERS)
	far.resize(River.WATERS)
	marks.resize(River.WATERS * TOWNS)
	arabic = OS.get_locale_language() == "ar"
	calm = DisplayServer.accessibility_should_reduce_animation() == 1
	var data: Dictionary = _read(path)
	if data.is_empty(): # a phone that dies at the wrong moment can leave the file in pieces
		data = _read(path + ".old")
	else:
		DirAccess.copy_absolute(path, path + ".old")
	if data.is_empty():
		return
	_fill(best, data.get("best"), 1_000_000)
	_fill(far, data.get("far"), River.JOURNEY)
	_fill(marks, data.get("marks"), 1_000_000)
	water = clampi(_whole(data.get("water"), 0), 0, open_waters() - 1)
	sound = _truth(data.get("sound"), sound)
	buzz = _truth(data.get("buzz"), buzz)
	calm = _truth(data.get("calm"), calm)
	storm = _truth(data.get("storm"), storm)
	arabic = _truth(data.get("arabic"), arabic)
	journeys = clampi(_whole(data.get("journeys"), 0), 0, 99_999)
	days = clampi(_whole(data.get("days"), 0), 0, 9_999)
	chases = clampi(_whole(data.get("chases"), 0), 0, 99_999)
	thought = clampi(_whole(data.get("thought"), 0), 0, 99_999_999)
	thoughts = clampi(_whole(data.get("thoughts"), 0), 0, 9_999_999)
	_day = data.day if data.get("day") is String else ""
	if data.get("run") is Dictionary:
		_resume(data.run)


## What a file holds, or nothing if it is missing, broken or from another version.
static func _read(path: String) -> Dictionary:
	var json: JSON = JSON.new()
	if not FileAccess.file_exists(path) or json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return {}
	return json.data if _whole(json.data.get("version"), 0) == VERSION else {}


## A level of water opens when the one below it has been sailed to Basra.
func open_waters() -> int:
	var open: int = 1
	while open < River.WATERS and far[open - 1] == River.JOURNEY:
		open += 1
	return open


func is_newcomer() -> bool:
	return far[0] < River.LEG


func opened_on(day: String) -> void:
	if day != _day:
		_day = day
		days += 1


## What the journey under way is worth so far. The rules pay the fares; they have no clock, so the lead is counted here.
func coins() -> int:
	return leads.reduce(func(sum: int, lead: int) -> int: return sum + lead, river.score)


## Keeps what this journey achieved. Doing it twice changes nothing.
func record() -> void:
	best[river.water] = maxi(best[river.water], coins())
	far[river.water] = maxi(far[river.water], river.stops)


## Notes the purse on reaching a town and gives back the fullest one before it, 0 on a first visit.
func mark_town() -> int:
	var i: int = river.water * TOWNS + river.stops / River.LEG - 1
	var before: int = marks[i]
	marks[i] = maxi(before, coins())
	return before


## Writes beside the old file and swaps them, so a phone that dies in the middle keeps the old one.
func write() -> void:
	var data: Dictionary = {
		"version": VERSION, "best": best, "far": far, "marks": marks, "water": water,
		"sound": sound, "buzz": buzz, "calm": calm, "storm": storm, "arabic": arabic,
		"journeys": journeys, "days": days, "day": _day, "chases": chases, "thought": int(thought), "thoughts": thoughts,
	}
	if river != null:
		var moves: Array = river.moves.map(func(move: Vector2i) -> int: return (move.x + 1) * 8 + move.y + 1)
		data.run = {"rules": River.VERSION, "seed": river.run_seed, "water": river.water, "moves": moves, "undone": undone, "seconds": ceili(seconds), "leads": leads}
	var text: String = JSON.stringify(data)
	var file: FileAccess = FileAccess.open(_path + ".new", FileAccess.WRITE)
	failed = file == null
	if not failed:
		file.store_string(text)
		file.close()
		# a full phone may cut the file short without a word, and that one must not replace the good one
		failed = FileAccess.get_file_as_string(_path + ".new") != text or DirAccess.rename_absolute(_path + ".new", _path) != OK
	if failed:
		push_warning("The journey could not be saved")


## The moves are played again, so a file can only bring back a journey that could have happened.
func _resume(run: Dictionary) -> void:
	if _whole(run.get("rules"), 0) != River.VERSION or not run.get("moves") is Array or not run.get("seed") is float:
		return
	var moves: Array[Vector2i] = []
	for code: Variant in run.moves:
		var move: int = _whole(code, -99)
		moves.append(Vector2i(move / 8 - 1, move % 8 - 1))
	river = River.replay(_whole(run.seed, 0), clampi(_whole(run.get("water"), 0), 0, open_waters() - 1), moves)
	undone = _truth(run.get("undone"), false)
	if river != null:
		seconds = clampi(_whole(run.get("seconds"), river.head_start()), 1, 999)
		leads.resize(river.stops / River.LEG)
		_fill(leads, run.get("leads"), 99)


static func _fill(into: Array[int], from: Variant, most: int) -> void:
	if from is Array:
		for i: int in mini(into.size(), (from as Array).size()):
			into[i] = clampi(_whole(from[i], 0), 0, most)


## JSON knows only floats.
static func _whole(value: Variant, otherwise: int) -> int:
	return int(value) if value is float and is_finite(value) and absf(value) < 1e15 else otherwise


static func _truth(value: Variant, otherwise: bool) -> bool:
	return value if value is bool else otherwise
