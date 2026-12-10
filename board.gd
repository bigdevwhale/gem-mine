extends RefCounted

const W = 7
const H = 8
const N = W * H
const MINE = 1
const VEIN = 2
const OPEN = 4
const FLAG = 8
# Guardian obstructions: rubble or ice on a closed tile, moss over an open clue.
# Each one is cleared by a pick strike, so no information is lost for good.
const BLOCK = 16
const MOSS = 32
# Solid rock that is not part of the cave: never dug, never counted.
const VOID = 64
# Gold nugget hidden under a safe tile; pays when the tile opens.
const NUGGET = 128
# Cave outlines as void cells. 0 is the full rectangle.
const SHAPES = [
	[],
	[16,23,32,39],
	[0,7,14,21,28,35,42,49],
	[0,1,7,55,54,48],
	[3,10,28,27,52],
	[49,50,51,52,53,54,55],
]

var cells := PackedByteArray()
# Deeper stations ask the player to compare two clues, so the solver may too.
var pairs := false
var near: Array[PackedInt32Array] = []
var sides: Array[PackedInt32Array] = []

func _init() -> void:
	cells.resize(N)
	for i in N:
		var around := PackedInt32Array()
		var cross := PackedInt32Array()
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var x: int = i % W + dx
				var y: int = floori(float(i) / W) + dy
				if (dx == 0 and dy == 0) or x < 0 or y < 0 or x >= W or y >= H:
					continue
				around.append(y * W + x)
				if dx == 0 or dy == 0:
					cross.append(y * W + x)
		near.append(around)
		sides.append(cross)

func template(mirror_x := false, mirror_y := false) -> void:
	cells.fill(0)
	for pair in [[MINE, [5, 9, 50, 42, 38, 47, 19, 49, 18, 32]], [VEIN, [3, 17, 30, 40, 52]], [OPEN, [0, 1, 2, 7, 8, 14, 15]]]:
		for i: int in pair[1]:
			var x := i % W
			var y := floori(float(i) / W)
			cells[(H - 1 - y if mirror_y else y) * W + (W - 1 - x if mirror_x else x)] |= int(pair[0])

func count(i: int) -> int:
	var total := 0
	for j in near[i]:
		if cells[j] & MINE:
			total += 1
	return total

func reachable(i: int) -> bool:
	for j in sides[i]:
		if cells[j] & OPEN and not cells[j] & MINE:
			return true
	return false

func gems() -> int:
	var total := 0
	for tile in cells:
		if tile & VEIN and tile & OPEN:
			total += 1
	return total

func flag(i: int) -> bool:
	if cells[i] & (OPEN | BLOCK | VOID):
		return false
	cells[i] ^= FLAG
	return true

func uncover(i: int) -> void:
	var stack := PackedInt32Array([i])
	while not stack.is_empty():
		var j := stack[stack.size()-1]
		stack.resize(stack.size()-1)
		if cells[j] & (OPEN | FLAG | VEIN | MINE | BLOCK | VOID):
			continue
		cells[j] |= OPEN
		if count(j) == 0:
			stack.append_array(near[j])

# Returns the visible outcome of one action. A chord can cost only one heart.
func dig(i: int) -> String:
	if cells[i] & (FLAG | VOID):
		return ""
	if cells[i] & (BLOCK | MOSS):
		cells[i] &= ~(BLOCK | MOSS)
		return "clear"
	if cells[i] & OPEN:
		if cells[i] & MINE:
			return ""
		var known := 0
		var targets: Array[int] = []
		for j in near[i]:
			if cells[j] & FLAG or (cells[j] & OPEN and cells[j] & MINE):
				known += 1
			elif not cells[j] & (OPEN | VEIN | BLOCK | VOID):
				targets.append(j)
		if known != count(i) or targets.is_empty():
			return ""
		var hit := false
		for j in targets:
			if cells[j] & MINE:
				cells[j] |= OPEN
				hit = true
			else:
				uncover(j)
		return "hit" if hit else "stone"
	if cells[i] & VEIN:
		if not reachable(i):
			return "locked"
		cells[i] |= OPEN
		return "gem"
	if cells[i] & MINE:
		cells[i] |= OPEN
		return "hit"
	uncover(i)
	return "stone"

# Read only exposed clues, guaranteed-safe veins and solver-proven flags.
# A move onto an obstructed tile is a plain strike that clears it first.
func deduction() -> Dictionary:
	for i in N:
		if cells[i] & VEIN and not cells[i] & (OPEN | FLAG) and reachable(i):
			return {"tile":i, "flag":false}
	for i in N:
		if not cells[i] & OPEN or cells[i] & (MINE | MOSS):
			continue
		var known := 0
		var unknown: Array[int] = []
		for j in near[i]:
			if cells[j] & FLAG or (cells[j] & OPEN and cells[j] & MINE):
				known += 1
			elif not cells[j] & (OPEN | VEIN | VOID):
				unknown.append(j)
		var left := count(i) - known
		if not unknown.is_empty() and (left == 0 or left == unknown.size()):
			for j in unknown:
				if not cells[j] & BLOCK:
					return {"tile":j, "flag":left > 0}
			return {"tile":unknown[0], "flag":false}
	if pairs:
		var move := pair_deduction()
		if not move.is_empty():
			return move
	for i in N:
		if cells[i] & (BLOCK | MOSS):
			return {"tile":i, "flag":false}
	return {}

# Unknown neighbours of an exposed clue and the dangers still hidden among them.
func clue_state(i: int) -> Dictionary:
	var known := 0
	var unknown: Array[int] = []
	for j in near[i]:
		if cells[j] & FLAG or (cells[j] & OPEN and cells[j] & MINE):
			known += 1
		elif not cells[j] & (OPEN | VEIN | VOID):
			unknown.append(j)
	return {"left":count(i)-known, "unknown":unknown}

# Two clues read together: when one needs exactly as many more dangers as it has
# tiles of its own, those tiles are dangers and the other clue's own tiles are safe.
func pair_deduction() -> Dictionary:
	var clues: Array[int] = []
	var states := {}
	for i in N:
		if cells[i] & OPEN and not cells[i] & (MINE | MOSS):
			var state := clue_state(i)
			if not state.unknown.is_empty():
				clues.append(i)
				states[i] = state
	for a in clues:
		for b in clues:
			if a == b or absi(a % W - b % W) > 2 or absi(floori(float(a) / W) - floori(float(b) / W)) > 2:
				continue
			var only_a: Array[int] = []
			var only_b: Array[int] = []
			var shared := 0
			for j: int in states[a].unknown:
				if j in states[b].unknown:
					shared += 1
				else:
					only_a.append(j)
			if shared == 0:
				continue
			for j: int in states[b].unknown:
				if not j in states[a].unknown:
					only_b.append(j)
			if int(states[a].left) - int(states[b].left) != only_a.size():
				continue
			for j in only_a:
				if not cells[j] & BLOCK:
					return {"tile":j, "flag":true, "pair":true}
			for j in only_b:
				return {"tile":j, "flag":false, "pair":true}
	return {}

# True when the objective cannot be reached by reading clues one at a time.
func needs_pairs(goal: int) -> bool:
	var saved := pairs
	pairs = false
	var plain := solution_length(goal,goal)
	pairs = saved
	return plain < 0

func can_solve(goal := 3) -> bool:
	return solution_length(goal,goal)>=0

# Validate the full objective and measure the logical work up to opening the hoist.
func solution_length(goal: int, hoist_goal: int) -> int:
	var original := cells.duplicate()
	var steps := 0
	var at_hoist := 0
	while gems()<goal:
		var move := deduction()
		if move.is_empty():
			break
		if move.flag:
			flag(move.tile)
		elif dig(move.tile)=="hit":
			break
		steps+=1
		if at_hoist==0 and gems()>=hoist_goal:
			at_hoist=steps
	var solved := gems()>=goal
	cells=original
	return at_hoist if solved else -1

# Rows whose every safe tile the solver opens, with at least three still closed.
func rail_rows() -> Array[int]:
	var original := cells.duplicate()
	var closed := PackedInt32Array()
	closed.resize(H)
	for i in N:
		if not cells[i] & (MINE | VOID | OPEN):
			closed[floori(float(i) / W)] += 1
	for step in N*3:
		var move := deduction()
		if move.is_empty():
			break
		if move.flag:
			flag(move.tile)
		else:
			dig(move.tile)
	var result: Array[int] = []
	for y in H:
		if closed[y] < 3:
			continue
		var done := true
		for x in W:
			if not cells[y*W+x] & (MINE | VOID | OPEN):
				done = false
		if done:
			result.append(y)
	cells = original
	return result

# Pick strikes the solver spends reaching the goal; flags are free.
func solution_digs(goal: int) -> int:
	var original := cells.duplicate()
	var digs := 0
	for step in N*3:
		if gems() >= goal:
			break
		var move := deduction()
		if move.is_empty():
			break
		if move.flag:
			flag(move.tile)
		else:
			dig(move.tile)
			digs += 1
	cells = original
	return digs

func exposed_clues() -> Array[int]:
	var result: Array[int] = []
	for i in N:
		if cells[i] & OPEN and not cells[i] & MINE and count(i)>0:
			result.append(i)
	return result

# Return clue terminals whose neighboring dangers the public-information solver
# can account for. Restore the board before exposing the objective to the player.
func certified_contacts() -> Array[int]:
	var original := cells.duplicate()
	for step in N*2:
		var move := deduction()
		if move.is_empty():
			break
		if move.flag:
			flag(move.tile)
		else:
			dig(move.tile)
	var result: Array[int] = []
	for i in exposed_clues():
		if cells[i]&VEIN:
			continue
		var pins := 0
		for j in near[i]:
			if cells[j]&FLAG:
				pins+=1
		if pins==count(i):
			result.append(i)
	cells=original
	return result

func generate(run_seed: int, depth: int, goal := 3, needs_chimes := false, needs_contacts := false, difficulty := -1, shape := 0, needs_rail := false) -> void:
	if depth == 1:
		template()
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, depth])
	var minimum_steps := 0 if difficulty<0 else mini(22,12+floori(difficulty/2.0))
	var best_steps := -1
	var best_layout := PackedByteArray()
	for attempt in (24 if difficulty<0 else 56):
		cells.fill(0)
		for i: int in SHAPES[shape]:
			cells[i] = VOID
		var start := rng.randi_range(1, W-2) + W * rng.randi_range(1, H-2)
		while cells[start] & VOID:
			start = rng.randi_range(1, W-2) + W * rng.randi_range(1, H-2)
		var positions: Array[int] = []
		for i in N:
			if i != start and not i in near[start] and not cells[i] & VOID:
				positions.append(i)
		for a in range(positions.size()-1, 0, -1):
			var b := rng.randi_range(0, a)
			var temp := positions[a]
			positions[a] = positions[b]
			positions[b] = temp
		var rank := depth if difficulty<0 else difficulty
		var mines := roundi(mini(14,7+floori(rank/2.5))*(N-SHAPES[shape].size())/float(N))
		for a in mines:
			cells[positions.pop_back()] = MINE
		# Three distributions: scatter, compact seam, two separated pockets.
		var anchor: int = positions[0]
		var far_anchor := N-1-anchor
		if depth % 3 != 0:
			positions.sort_custom(func(a: int,b: int):
				return vein_distance(a,anchor,far_anchor,depth) < vein_distance(b,anchor,far_anchor,depth))
		for a in 5:
			cells[positions[a]] = VEIN
		uncover(start)
		if gems_available()>=3 or (needs_chimes and exposed_clues().size()<3):
			continue
		var steps := solution_length(goal,mini(goal,3))
		if steps<0 or (needs_contacts and certified_contacts().size()<2) or (needs_rail and rail_rows().is_empty()):
			continue
		# Past the pairs lesson a layout that needs a two-clue read always wins.
		var paired := pairs and needs_pairs(goal)
		var rating := steps+(100 if paired else 0)
		if rating<=best_steps:
			continue
		if steps>=minimum_steps and (paired or not pairs):
			return
		best_steps=rating
		best_layout=cells.duplicate()
	if not best_layout.is_empty():
		cells=best_layout
		return
	template(rng.randf() < 0.5, rng.randf() < 0.5)

# Scatter treasure or ice over closed, safe, ordinary tiles.
# Ice may cover mines too, so that a frozen tile says nothing about danger.
func sprinkle(bit: int, count: int, salt: int, over_mines := false) -> PackedInt32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	var pool: Array[int] = []
	for i in N:
		if cells[i]==0 or (over_mines and cells[i]==MINE):
			pool.append(i)
	var placed := PackedInt32Array()
	for k in mini(count,pool.size()):
		var i: int = pool.pop_at(rng.randi_range(0,pool.size()-1))
		cells[i] |= bit
		placed.append(i)
	return placed

# Veins a careful player can reach from here without guessing.
func logical_veins() -> PackedInt32Array:
	var original := cells.duplicate()
	var found := PackedInt32Array()
	for step in N*3:
		var move := deduction()
		if move.is_empty():
			break
		if move.flag:
			flag(move.tile)
		elif dig(move.tile)=="gem":
			found.append(move.tile)
	cells = original
	for i in N:
		if cells[i]&VEIN and cells[i]&OPEN:
			found.append(i)
	return found

func nuggets_found() -> int:
	var total := 0
	for tile in cells:
		if tile & NUGGET and tile & OPEN:
			total += 1
	return total

func vein_distance(i: int, anchor: int, other: int, depth: int) -> int:
	var p := Vector2i(i % W, floori(float(i)/W))
	var d := p.distance_squared_to(Vector2i(anchor % W, floori(float(anchor)/W)))
	if depth % 3 == 2:
		d = mini(d, p.distance_squared_to(Vector2i(other % W, floori(float(other)/W))))
	return d

func gems_available() -> int:
	var n := 0
	for i in N:
		if cells[i] & VEIN and reachable(i):
			n += 1
	return n
