extends SceneTree
## Is there skill in it, and is there time for it? Players of rising foresight sail the same rivers.
## --script res://tests/bots.gd -- <runs> <water> [player ...]   The last two are slow: run players side by side in separate processes.

const PLAYERS: Dictionary[String, String] = {
	"first": "never chooses: takes the first in line and keeps the boat level",
	"forgets": "heeds meals and a tip while boarding, never thinks about who gets off",
	"careful": "heeds every warning for this stop, otherwise picks blindly",
	"slips": "keeps the boat level, but one move in ten is 'forgets' and one in four is 'careful'",
	"thinks": "looks two moves ahead and wants to stay afloat",
	"groups": "the same, and also wants people to land together",
}

const PACES: Array[int] = [10, 8, 6, 4, 2] ## Seconds of thought for each move. One person has been timed so far, the owner: 80 seconds for two journeys, so under 3.

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var runs: int = int(args[0]) if args.size() > 0 else 20
	var water: int = int(args[1]) if args.size() > 1 else 0
	for player: String in PLAYERS.keys() if args.size() < 3 else Array(args.slice(2)):
		_measure(player, runs, water)
	quit(0)


func _measure(player: String, runs: int, water: int) -> void:
	var towns: Array[int] = []
	towns.resize(River.LIMIT.size())
	var stops: Array[int] = []
	var scores: Array[int] = []
	var ends: Array[int] = []
	ends.resize(River.End.size())
	var landed: int = 0
	var in_groups: int = 0
	var stuck: int = 0
	var looked: int = 0
	var caught: Array = PACES.map(func(_pace: int) -> Array: return [0, 0, 0, 0, 0, 0]) ## journeys that the storm ended, by pace and leg
	var spare: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0] ## seconds left on entering a town
	for s: int in runs:
		var r: River = River.new(s + 1, water)
		_rng.seed = s + 9999
		var left: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
		while not r.is_over():
			for i: int in PACES.size():
				if r.stops % River.LEG == 0:
					left[i] = r.head_start() if left[i] >= 0.0 else -INF
				elif left[i] >= 0.0:
					left[i] -= PACES[i]
					if left[i] < 0.0:
						caught[i][r.leg()] += 1
						left[i] = -INF
			if r.stops % 4 == 0:
				looked += 1
				stuck += int(_safe(r).is_empty())
			var turn: River.Turn = r.play(choose(r, player))
			for i: int in PACES.size():
				left[i] = maxf(left[i], Game.LEAST) + turn.pushed if left[i] >= 0.0 else -INF
				if turn.town and left[i] >= 0.0:
					spare[i] += left[i]
			landed += turn.landed.size()
			if turn.landed.size() >= 3:
				in_groups += turn.landed.size()
			if turn.town and not r.is_lost():
				towns[r.stops / River.LEG - 1] += 1
		stops.append(r.stops)
		scores.append(r.score)
		ends[r.end] += 1
	stops.sort()
	scores.sort()
	var reached: Array = towns.map(func(n: int) -> int: return n * 100 / runs)
	print("water %d %-8s reach towns %s%%  median stop %d  coins %d (p90 %d)  in groups of 3+ %d%%  no safe move %.1f%%  ended by board/leave/roll/beads/arriving %s" % [
		water, player, reached, stops[runs / 2], scores[runs / 2], scores[runs * 9 / 10], in_groups * 100 / maxi(landed, 1),
		stuck * 100.0 / maxi(looked, 1), ends.slice(1)])
	for i: int in PACES.size():
		var lost: Array = caught[i].map(func(n: int) -> int: return n * 100 / runs)
		var safe: int = towns.reduce(func(sum: int, n: int) -> int: return sum + n, 0)
		print("    %2d s a move: the storm ends %s%% of the journeys, by leg; towns are reached with %.0f s to spare" % [PACES[i], lost, spare[i] / maxi(safe, 1)])


func choose(r: River, player: String) -> Vector2i:
	match player:
		"first":
			return _best(r, r.every_move().filter(func(move: Vector2i) -> bool: return move.x <= 0), 1, 0.0)
		"forgets":
			var seen: Array[Vector2i] = r.every_move().filter(func(move: Vector2i) -> bool:
				var turn: River.Turn = r.peek(move)
				return not _sends_away(move) and turn.eaten.is_empty() and turn.end != River.End.TIPPED_BOARDING)
			return _any(seen) if not seen.is_empty() else choose(r, "careful")
		"careful":
			var good: Array[Vector2i] = _safe(r)
			if good.is_empty():
				good = r.every_move().filter(func(move: Vector2i) -> bool: return not _loses(r.peek(move)))
			return _any(good if not good.is_empty() else r.every_move())
		"slips":
			var luck: float = _rng.randf()
			if luck < 0.35:
				return choose(r, "forgets" if luck < 0.1 else "careful")
			return _best(r, r.every_move(), 1, 0.0)
		"thinks":
			return _best(r, r.every_move(), 2, 0.0)
	return _best(r, r.every_move(), 2, 1.0)


## Moves that cost nothing at this stop.
static func _safe(r: River) -> Array[Vector2i]:
	return r.every_move().filter(func(move: Vector2i) -> bool:
		var turn: River.Turn = r.peek(move)
		return turn.eaten.is_empty() and not _loses(turn) and not _sends_away(move))


static func _sends_away(move: Vector2i) -> bool:
	return move.y == River.AWAY and move != River.SAIL_ON


static func _loses(turn: River.Turn) -> bool:
	return turn.end != River.End.NONE and turn.end != River.End.ARRIVED


func _any(list: Array[Vector2i]) -> Vector2i:
	return list[_rng.randi_range(0, list.size() - 1)]


static func _best(r: River, list: Array[Vector2i], depth: int, greed: float) -> Vector2i:
	var best: Vector2i = list[0]
	var most: float = -INF
	for move: Vector2i in list:
		var worth: float = _worth(r, move, depth, greed)
		if worth > most:
			most = worth
			best = move
	return best


## Only uses what a person can see: the boat, the dock and the tickets.
static func _worth(r: River, move: Vector2i, depth: int, greed: float) -> float:
	var c: River = r.copy()
	c.play(move)
	if c.is_lost():
		return -100000.0 + c.score * 0.01
	if depth == 1 or c.is_over():
		return _judge(c, greed)
	var most: float = -INF
	for next: Vector2i in c.every_move():
		most = maxf(most, _worth(c, next, depth - 1, greed))
	return most


static func _judge(c: River, greed: float) -> float:
	var worth: float = c.beads * 60.0 - absi(c.tilt()) * 2.0 + c.score * greed
	for ahead: int in range(1, c.to_town()):
		worth -= 1.5 * maxi(absi(c.tilt(ahead)) - 4, 0) ** 2 / ahead
	if greed > 0.0:
		for seat: int in River.SEATS:
			if c.kinds[seat] != River.NOBODY:
				worth += 0.8 * greed * c.tickets.count(c.tickets[seat]) * River.WEIGHT[c.kinds[seat]]
	return worth
