class_name River
extends RefCounted
## One journey, without nodes, text, sound or a clock. The same seed always brings the same passengers,
## so a journey is its seed plus its moves. That is also how it is saved and undone.

const VERSION: int = 1 ## Raise it when a change makes an old journey play out differently: saved ones are then dropped.
const JOURNEY: int = 72 ## Stops from Mosul to Basra: a leg for each entry of LIMIT.
const SEATS: int = 7
const MIDDLE: int = 3
const WAITING: int = 3 ## Passengers on the dock. The player may take any of them.
const BEADS: int = 3
const BEAD_BACK: int = 5 ## This many landing together win a bead back.
const SAFE: int = 3 ## An undo goes back far enough for this many more stops. With 1, a third of them led straight to the next loss.
const LEG: int = 12 ## Stops from one town to the next. No ticket goes past the next town.
const NOBODY: int = -1
const AWAY: int = -1 ## As a seat: send this passenger away for a bead.
const SAIL_ON: Vector2i = Vector2i(-1, -1) ## Only with a full boat: nobody boards and nothing is paid.
const STORM: Vector2i = Vector2i(-1, 0) ## Nobody chooses this one. The rules have no clock: main.gd keeps it and says when the storm is here.

enum Kind { CABBAGE, HEN, GOAT, WOLF, BUFFALO, MELON }
enum End { NONE, TIPPED_BOARDING, TIPPED_LEAVING, TIPPED_ROLLING, NO_BEADS, ARRIVED, CAUGHT }

const WEIGHT: Dictionary[int, int] = {
	Kind.CABBAGE: 1, Kind.HEN: 1, Kind.GOAT: 2, Kind.WOLF: 3, Kind.BUFFALO: 5, Kind.MELON: 2,
}
const EATS: Dictionary[int, Array] = {
	Kind.GOAT: [Kind.CABBAGE], Kind.WOLF: [Kind.GOAT, Kind.HEN],
}

# One entry per leg of the journey. Change these only with tests/bots.gd open.
const LIMIT: Array[int] = [9, 8, 8, 7, 7, 6] ## The boat tips when it leans more than this, less one for each level of water.
const WATERS: int = 4 ## Levels of water. Arriving in Basra opens the next.
const HEAD_START: Array[int] = [120, 120, 105, 90, 75, 60] ## Seconds between the boat and the storm when it leaves a town, and ten more for each level of water. A guess until people have played: docs/PLAYTEST.md.
const PUSH: int = 5 ## Seconds won by two who get off together. Three win three times that, and more never win over MOST_PUSH.
const MOST_PUSH: int = 30
const TICKETS: Array[Vector2i] = [
	Vector2i(2, 4), Vector2i(3, 6), Vector2i(3, 7), Vector2i(4, 8), Vector2i(4, 9), Vector2i(5, 10),
]
const BAG: Array[Array] = [ # cabbage, hen, goat, wolf, buffalo, melon
	[2, 2, 3, 0, 0, 0],
	[2, 2, 3, 2, 0, 0],
	[1, 2, 3, 2, 0, 2],
	[1, 1, 3, 2, 1, 2],
	[1, 1, 3, 3, 2, 2],
	[1, 1, 3, 3, 3, 2],
]

## What one turn did, in the order it happened, so the scene can play it back.
class Turn extends RefCounted:
	var move: Vector2i
	var who: Vector2i = Vector2i(NOBODY, 0) ## x = kind, y = stops until they get off
	var eaten: Array[Vector2i] = [] ## x = eater's seat, y = eaten seat
	var landed: Array[int] = [] ## seats that emptied at the stop
	var fare: int = 0
	var pushed: int = 0 ## seconds that a group getting off together wins from the storm
	var bead_back: bool = false
	var town: bool = false
	var rolled: Array[Vector2i] = [] ## x = from, y = to
	var lean: int = 0 ## how the boat lies when it is all over
	var end: End = End.NONE

var run_seed: int = 0
var water: int = 0
var moves: Array[Vector2i] = [] ## x = place on the dock, y = seat or AWAY
var kinds: Array[int] = [] ## per seat, NOBODY when empty
var tickets: Array[int] = [] ## stops left, per seat, 0 when empty
var waiting: Array[Vector2i] = [] ## x = kind, y = ticket
var beads: int = BEADS
var score: int = 0
var stops: int = 0
var delivered: int = 0
var end: End = End.NONE
var last: Turn ## The turn just played. It knows why a journey ended.
var _line: Array[Vector2i] = [] ## everyone who will ever come, never changed after the start
var _next: int = WAITING


func _init(with_seed: int = 0, with_water: int = 0, line: Array[Vector2i] = []) -> void:
	run_seed = with_seed
	water = with_water
	_line = _everyone(with_seed) if line.is_empty() else line
	kinds.resize(SEATS)
	kinds.fill(NOBODY)
	tickets.resize(SEATS)
	tickets.fill(0)
	for place: int in WAITING:
		waiting.append(_line[place])


## The same journey again, or null if one of the moves was never possible.
static func replay(with_seed: int, with_water: int, past: Array[Vector2i]) -> River:
	var r: River = River.new(with_seed, with_water)
	for move: Vector2i in past:
		if r.play(move) == null:
			return null
	return r


func copy() -> River:
	var r: River = River.new(run_seed, water, _line)
	r.moves = moves.duplicate()
	r.kinds = kinds.duplicate()
	r.tickets = tickets.duplicate()
	r.waiting = waiting.duplicate()
	r.beads = beads
	r.score = score
	r.stops = stops
	r.delivered = delivered
	r.end = end
	r._next = _next
	return r


func is_over() -> bool:
	return end != End.NONE


func is_lost() -> bool:
	return end != End.NONE and end != End.ARRIVED


func is_full() -> bool:
	return not kinds.has(NOBODY)


## Which part of the journey we are on, from 0.
func leg() -> int:
	return mini(stops / LEG, LIMIT.size() - 1)


func limit() -> int:
	return LIMIT[leg()] - water


func to_town() -> int:
	return LEG - stops % LEG


## Seconds until the storm would reach a boat that leaves the last town now.
func head_start() -> int:
	return HEAD_START[leg()] + 10 * water


## Seconds that this many win from the storm by getting off together.
static func push(many: int) -> int:
	return mini(PUSH * many * (many - 1) / 2, MOST_PUSH)


## Stops until this waiting passenger would get off.
func ticket_of(place: int) -> int:
	return mini(waiting[place].y, to_town())


## Below zero leans left, above zero leans right. With `after`, how it would lie that many stops
## from now if nobody else boarded.
func tilt(after: int = 0) -> int:
	var sum: int = 0
	for seat: int in SEATS:
		if tickets[seat] > after:
			sum += WEIGHT[kinds[seat]] * (seat - MIDDLE)
	return sum


func can(move: Vector2i) -> bool:
	if is_over():
		return false
	if move == STORM:
		return stops % LEG != 0 # a town is shelter
	if is_full():
		return move == SAIL_ON
	if move.x < 0 or move.x >= WAITING:
		return false
	if move.y == AWAY:
		return beads > 0
	return move.y >= 0 and move.y < SEATS and kinds[move.y] == NOBODY


## Every different move. Two equal passengers count once.
func every_move() -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	if can(SAIL_ON):
		found.append(SAIL_ON)
	for place: int in WAITING:
		if waiting.find(waiting[place]) < place:
			continue
		for seat: int in range(AWAY, SEATS):
			if can(Vector2i(place, seat)):
				found.append(Vector2i(place, seat))
	return found


## The latest moment of a lost journey from which the boat can still sail SAFE stops, for the undo.
func rescue() -> River:
	for back: int in range(1, moves.size() + 1):
		var earlier: River = River.replay(run_seed, water, moves.slice(0, -back))
		if earlier._can_go_on(SAFE):
			return earlier
	return null


## Tries the calmest moves first, so a way on is found at once where there is one.
func _can_go_on(more: int) -> bool:
	if is_lost():
		return false
	if more == 0 or is_over():
		return true
	var after: Array[River] = []
	for move: Vector2i in every_move():
		var next: River = copy()
		next.play(move)
		after.append(next)
	after.sort_custom(func(a: River, b: River) -> bool: return absi(a.tilt()) - a.beads * 3 < absi(b.tilt()) - b.beads * 3)
	return after.any(func(next: River) -> bool: return next._can_go_on(more - 1))


## What this move would do, without doing it.
func peek(move: Vector2i) -> Turn:
	return copy().play(move)


## Seat one passenger, then sail one stop. Returns null if the move is not allowed.
func play(move: Vector2i) -> Turn:
	if not can(move):
		return null
	moves.append(move)
	var turn: Turn = Turn.new()
	turn.move = move
	last = turn
	if move == STORM:
		return _finish(turn, End.CAUGHT)
	var tips_at: int = limit()
	if move != SAIL_ON:
		turn.who = Vector2i(waiting[move.x].x, ticket_of(move.x))
		waiting.remove_at(move.x)
		waiting.append(_line[_next])
		_next += 1
		if move.y == AWAY:
			beads -= 1
		else:
			kinds[move.y] = turn.who.x
			tickets[move.y] = turn.who.y
			if absi(tilt()) > tips_at:
				return _finish(turn, End.TIPPED_BOARDING)
	turn.eaten = meals()
	for meal: Vector2i in turn.eaten:
		_empty(meal.y)
	var paid: int = mini(turn.eaten.size(), beads)
	beads -= paid
	if paid < turn.eaten.size():
		return _finish(turn, End.NO_BEADS)
	stops += 1
	turn.town = stops % LEG == 0
	_land(turn)
	if absi(tilt()) > tips_at:
		return _finish(turn, End.TIPPED_LEAVING)
	turn.rolled = _roll()
	if absi(tilt()) > tips_at:
		return _finish(turn, End.TIPPED_ROLLING)
	return _finish(turn, End.ARRIVED if stops == JOURNEY else End.NONE)


## Meals that will happen at the next sailing, all at once: x = eater's seat, y = eaten seat.
func meals() -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var gone: Array[int] = []
	for eater: int in SEATS:
		if not EATS.has(kinds[eater]):
			continue
		for other: int in [eater - 1, eater + 1]:
			if other >= 0 and other < SEATS and other not in gone and kinds[other] in EATS[kinds[eater]]:
				found.append(Vector2i(eater, other))
				gone.append(other)
	return found


func _land(turn: Turn) -> void:
	var weight: int = 0
	for seat: int in SEATS:
		if kinds[seat] == NOBODY:
			continue
		tickets[seat] -= 1
		if tickets[seat] == 0:
			weight += WEIGHT[kinds[seat]]
			_empty(seat)
			turn.landed.append(seat)
	var many: int = turn.landed.size()
	delivered += many
	turn.fare = weight * many
	score += turn.fare
	if not turn.town:
		turn.pushed = push(many)
	if many >= BEAD_BACK and beads < BEADS:
		beads += 1
		turn.bead_back = true


## Every melon rolls one seat to the low side, if that seat is free. The lowest goes first.
func _roll() -> Array[Vector2i]:
	var rolled: Array[Vector2i] = []
	var side: int = signi(tilt())
	if side == 0:
		return rolled
	for step: int in range(1, SEATS):
		var seat: int = SEATS - 1 - step if side > 0 else step
		if kinds[seat] == Kind.MELON and kinds[seat + side] == NOBODY:
			kinds[seat + side] = Kind.MELON
			tickets[seat + side] = tickets[seat]
			_empty(seat)
			rolled.append(Vector2i(seat, seat + side))
	return rolled


func _empty(seat: int) -> void:
	kinds[seat] = NOBODY
	tickets[seat] = 0


func _finish(turn: Turn, how: End) -> Turn:
	end = how
	turn.end = how
	turn.lean = tilt()
	return turn


## Everyone comes from a shuffled bag, so there are no long streaks and nothing reacts to the player.
static func _everyone(with_seed: int) -> Array[Vector2i]:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = with_seed
	var line: Array[Vector2i] = []
	var bag: Array[int] = []
	while line.size() < JOURNEY + WAITING:
		var part: int = mini(line.size() / LEG, LIMIT.size() - 1)
		if bag.is_empty():
			for kind: int in Kind.size():
				for i: int in BAG[part][kind]:
					bag.append(kind)
			for i: int in range(bag.size() - 1, 0, -1):
				var j: int = rng.randi_range(0, i)
				var held: int = bag[i]
				bag[i] = bag[j]
				bag[j] = held
		line.append(Vector2i(bag.pop_back(), rng.randi_range(TICKETS[part].x, TICKETS[part].y)))
	return line
