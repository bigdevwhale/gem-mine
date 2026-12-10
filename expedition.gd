extends RefCounted

const Board = preload("res://board.gd")
const Route = preload("res://campaign.gd")
const Comics = preload("res://comics.gd")
var comic_id := -1
var comic_panel := 0
var comic_replay := false
var intro_read := false
var board = Board.new()
var legacy_floor := false
var carried_mode := ""
var contacts := 0
var checkpoint := {"depth":1,"bank":0,"lamps":0,"cutter":0}
# Cargo already sent on each field of the current checkpoint, including previous attempts.
var dispatches := {}
var station_tool := ""
var elapsed_seconds := 0
var recap_seen := false
var clock_ms := 75000.0
var clock_started := false
var marks := PackedInt32Array()
var notes := 0
var trophies := 0
var run_seed := 1
var depth := 1
var hearts := 3
var bank := 0
var lamps := 0
var lamp_mark := -1
var cutter := 0
enum Encounter { UNSEEN, RETREAT, COMPLETE }
var trackwalker := Encounter.UNSEEN
var guardian_pending := false
var reward_due := false
var wounded := false
var best := 0
var deepest := 1
var badge := false
var flags_mode := false
var tutorial := 0
# Rescued brigade members: one permanent perk each, picked after a guardian falls.
const CREW = ["blaster","geologist","storekeeper","driver","medic","signalman"]
var crew := 0
var helmets := 0
# The blaster absorbs the first blast of every job.
var guarded := false
# Pick strikes since the guardian's last attack, and the tiles it just covered.
var fury := 0
var strike_tiles := PackedInt32Array()
# Guardian attacks landed on this field, and whether the last one wounded Lada.
var raids := 0
var mauled := false
# Collapse trial: pick strikes left before the roof starts to fall.
var budget := 0
const BUDGET_SLACK := 6
const COLLAPSE_STEP := 6
# Moss cleared on ordinary root-post fields before the next spore wave.
var spores_cleared := 0
const SPORE_VALUE := 10
# Totals of the current job for the reward screen.
var job_log := {"gems":0,"bonus":0,"hurt":false}
# A new station shows its title card before the first move.
var arrival := false
# Veins that cannot be reached by logic alone pay a risk bonus.
var risky := PackedInt32Array()
var risky_key := 0
var risky_mined := 0
# One take-back after a blast on every field. last_hit is not saved.
var undo_left := 1
var last_hit := {}
var music := true
# Daily board records: date, best score and streak of days.
var daily := {"date":"","best":0,"streak":0}
# This run is the throwaway daily board, never written to disk.
var daily_run := false
const PRICES = {"lamp":300,"helmet":1100,"patch":600}
# Items bought at this station's card: one of each.
var bought: Array[String] = []
const RISK_BONUS := 60
const NUGGET_VALUE := 15
var language := "ru"
var sound := true
var rumble := true
var motion := true

func restart(new_seed: int) -> void:
	run_seed = new_seed
	trackwalker = Encounter.UNSEEN
	elapsed_seconds = 0
	recap_seen=false
	depth = 1
	hearts = 3
	bank = 0
	lamps = 0
	cutter = 0
	crew = 0
	helmets = 0
	guarded = false
	arrival = false
	reward_due = false
	flags_mode = false
	comic_id = -1 if intro_read else 0
	comic_panel = 0
	comic_replay = false
	begin_floor()

func begin_floor(new_checkpoint := true) -> void:
	if Route.local_field(depth)==1:
		station_tool=""
	lamp_mark = -1
	fury = 0
	raids = 0
	mauled = false
	budget = 0
	spores_cleared = 0
	strike_tiles.clear()
	wounded = false
	legacy_floor = false
	carried_mode = ""
	contacts = 0
	clock_ms = float(maxi(45,75-5*floori((depth-1)/float(Route.LENGTH)))+(20 if has_crew("driver") else 0))*1000.0
	clock_started = false
	notes = 0
	marks.clear()
	var kind := mode()
	guardian_pending = Route.is_boss(kind)
	var goal := 5 if kind in ["queen","order","express"] else (4 if kind in ["crab","freight"] else 3)
	var difficulty := 2+Route.index(depth)+floori(Route.local_field(depth)/4.0)
	board.pairs = pair_logic()
	board.generate(run_seed,depth,goal,kind=="wyrm",kind=="fuse",difficulty,cave_shape(),kind=="rail")
	if kind=="rail" and board.rail_rows().is_empty():
		carried_mode = "crab"
		kind = "crab"
	if kind=="collapse":
		budget = board.solution_digs(goal)+BUDGET_SLACK+(2 if has_crew("signalman") else 0)
	var act := Route.act(depth)
	if not Route.is_boss(kind) and Route.index(depth)>=1:
		if act==0:
			board.sprinkle(Board.NUGGET,4,hash([run_seed,depth,"gold"]))
		elif act==2:
			board.sprinkle(Board.BLOCK,4,hash([run_seed,depth,"ice"]),true)
	if kind=="rail":
		var rows: Array[int] = board.rail_rows()
		var pick := RandomNumberGenerator.new()
		pick.seed = hash([run_seed,depth,"rail"])
		marks.append(rows[pick.randi_range(0,rows.size()-1)]*Board.W)
	if kind in ["order","express","queen","wyrm","fuse"]:
		var pool: Array[int] = []
		if kind=="wyrm":
			pool = board.exposed_clues()
		elif kind=="fuse":
			pool = board.certified_contacts()
		else:
			for i in Board.N:
				if board.cells[i]&Board.VEIN:
					pool.append(i)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([run_seed,depth,"signals"])
		var n := 3 if kind=="wyrm" else (2 if kind in ["queen","fuse"] else 1)
		for j in n:
			marks.append(pool.pop_at(rng.randi_range(0,pool.size()-1)))
	if has_crew("geologist") and depth>1:
		lamp_mark = safe_glimpse()
	risky_mined = 0
	undo_left = 1
	last_hit = {}
	risky = PackedInt32Array()
	var logical := board.logical_veins()
	for i in Board.N:
		if board.cells[i]&Board.VEIN and not i in logical:
			risky.append(i)
	risky_key = vein_key()
	deepest = maxi(deepest, depth)
	if Route.job_start(depth)==depth:
		guarded = false
		job_log = {"gems":0,"bonus":0,"hurt":false}
	if new_checkpoint and depth>1 and Route.local_field(depth)==1:
		arrival = true
		bought.clear()
	if new_checkpoint and Route.job_start(depth)==depth:
		dispatches.clear()
		checkpoint = {"depth":depth,"bank":bank,"lamps":lamps,"cutter":cutter,"helmets":helmets}

func retry_job() -> bool:
	if hearts>0:
		return false
	depth = checkpoint.depth
	bank = retry_balance()
	lamps = checkpoint.lamps
	cutter = checkpoint.cutter
	helmets = int(checkpoint.get("helmets",helmets))
	hearts = 3
	flags_mode = false
	reward_due = false
	begin_floor(false)
	return true

# From the sixth station on, some deductions need two clues read together.
func pair_logic() -> bool:
	return depth>5*Route.FIELDS_PER_STATION and not legacy_floor

func mode() -> String:
	return carried_mode if carried_mode!="" else ("dig" if legacy_floor else Route.mode_at(depth))

func clock_running() -> bool:
	return comic_id<0 and mode() in ["rush","express"] and clock_started and clock_ms>0 and board.gems()<3 and hearts>0 and not reward_due

func tick_clock(delta: float) -> void:
	if clock_running():
		clock_ms = maxf(0,clock_ms-maxf(0,delta)*1000.0)

func mined_marks() -> int:
	var total := 0
	for i in marks:
		if board.cells[i] & Board.OPEN:
			total += 1
	return total

func armour_left() -> int:
	match mode():
		"crab": return maxi(0,4-board.gems())
		"queen": return 2-mined_marks()
		"wyrm": return 3-notes
		"fuse": return 2-int(contacts&1!=0)-int(contacts&2!=0)
		"rail": return rail_left()
	return 0

# Safe tiles of the marked row still closed.
func rail_left() -> int:
	if marks.is_empty():
		return 0
	var left := 0
	for x in Board.W:
		var c: int = board.cells[marks[0]+x]
		if not c & (Board.MINE|Board.VOID|Board.OPEN):
			left += 1
	return left

func rail_length() -> int:
	if marks.is_empty():
		return 0
	var total := 0
	for x in Board.W:
		if not board.cells[marks[0]+x] & (Board.MINE|Board.VOID):
			total += 1
	return total

func premium() -> int:
	match mode():
		"rush": return 90 if clock_ms>0 and board.gems()>=3 else 0
		"order": return 80 if mined_marks()==1 else 0
		"express": return (90 if board.gems()>=3 and clock_ms>0 else 0)+(80 if mined_marks()==1 else 0)
		"clean": return 100 if board.gems()>=3 and not wounded else 0
		"freight": return 60 if board.gems()>=4 else 0
		"crab","queen","wyrm","fuse","rail","collapse": return guardian_bounty() if armour_left()==0 else 0
	return 0

# A quick win pays best: every attack the guardian lands trims the bounty.
func guardian_bounty() -> int:
	return maxi(75,200-25*raids)

func training_tile() -> int:
	if depth!=1 or tutorial>=3:
		return -1
	return [9,3,8][tutorial]

func ore_value() -> int:
	var n: int = board.gems()
	return 40*mini(n,3)+(120 if cutter>0 else 60)*int(n>=4)+90*int(n>=5)+(10*n if has_crew("storekeeper") else 0)

func show_final_report() -> bool:
	return depth==Route.LENGTH and reward_due and not recap_seen

# Plain rectangles until the second station, then varied cave outlines.
func cave_shape() -> int:
	if Route.index(depth)<1 or depth<=1:
		return 0
	return [0,0,1,2,3,4,5][posmod(hash([run_seed,depth,"shape"]),7)]

func vein_key() -> int:
	var veins := PackedInt32Array()
	for i in Board.N:
		if board.cells[i]&Board.VEIN:
			veins.append(i)
	return hash(veins)

func is_risky(i: int) -> bool:
	return i in risky and risky_key==vein_key()

# Spores drift over clues on ordinary fields of the root post.
func spores_active() -> bool:
	return Route.act(depth)==1 and not Route.is_boss(mode()) and not legacy_floor and hearts>0 and not reward_due and not arrival and fare()==0

func can_undo() -> bool:
	return undo_left>0 and not last_hit.is_empty() and not reward_due

func undo_move() -> bool:
	if not can_undo():
		return false
	var state: Dictionary = last_hit
	board.cells = state.cells
	hearts = state.hearts
	wounded = state.wounded
	guarded = state.guarded
	helmets = state.helmets
	fury = state.fury
	raids = state.raids
	budget = state.budget
	spores_cleared = state.spores_cleared
	mauled = false
	lamp_mark = state.lamp_mark
	tutorial = state.tutorial
	undo_left -= 1
	last_hit = {}
	strike_tiles.clear()
	return true

func extras() -> int:
	return RISK_BONUS*risky_mined+NUGGET_VALUE*board.nuggets_found()+SPORE_VALUE*spores_cleared

func price(item: String) -> int:
	return int(PRICES.get(item,0))

func can_buy(item: String) -> bool:
	return arrival and bank>=price(item) and not item in bought and (item!="patch" or hearts<3)

func buy(item: String) -> bool:
	if not can_buy(item):
		return false
	bank -= price(item)
	bought.append(item)
	match item:
		"lamp": lamps += 1
		"helmet": helmets += 1
		"patch": hearts = mini(hearts+1,3)
	return true

func has_crew(id: String) -> bool:
	return (crew & (1<<CREW.find(id)))!=0

# A guardian attacks every few pick strikes while any of its seals hold.
func strike_rate() -> int:
	if not Route.is_boss(mode()):
		return 8+(2 if has_crew("signalman") else 0)
	return (5 if Route.act(depth)==2 else 6)+(2 if has_crew("signalman") else 0)

# The roof holds while the strike budget lasts; then it drops every few strikes.
func collapse_active() -> bool:
	return mode()=="collapse" and not legacy_floor and hearts>0 and not reward_due and not guardian_pending and fare()==0

func guardian_active() -> bool:
	return Route.is_boss(mode()) and not legacy_floor and armour_left()>0 and hearts>0 and not reward_due and not guardian_pending

func fury_left() -> int:
	return strike_rate()-fury

func play(i: int, as_flag: bool) -> String:
	strike_tiles.clear()
	mauled = false
	var before := {}
	if not as_flag:
		before = {"cells":board.cells.duplicate(),"hearts":hearts,"wounded":wounded,"guarded":guarded,"helmets":helmets,"fury":fury,"raids":raids,"budget":budget,"spores_cleared":spores_cleared,"lamp_mark":lamp_mark,"tutorial":tutorial}
	var moss_before := bool(board.cells[i]&Board.MOSS) if i>=0 and i<Board.N else false
	var result := _move(i,as_flag)
	if result=="clear" and moss_before and spores_active():
		spores_cleared += 1
	if result in ["stone","gem","hit","shielded","clear"] and collapse_active():
		budget -= 1
		if budget<=-COLLAPSE_STEP:
			budget = 0
			raids += 1
			mauled = true
			take_blow()
	if result in ["hit","shielded"]:
		last_hit = before
	elif result!="":
		last_hit = {}
	if result=="gem" and is_risky(i):
		risky_mined += 1
	if hearts>0 and result in ["stone","gem","hit","shielded","clear","contact","note"] and (guardian_active() or spores_active()):
		fury += 1
		if fury>=strike_rate():
			fury = 0
			guardian_strike()
	return result

# Rubble, moss or ice a guardian has left on the field.
func obstructions() -> int:
	var total := 0
	for tile in board.cells:
		if tile & (Board.BLOCK|Board.MOSS):
			total += 1
	return total

# True when the blow was absorbed by a hard hat or the blaster.
func take_blow() -> bool:
	wounded = true
	if helmets>0:
		helmets -= 1
		return true
	if has_crew("blaster") and not guarded:
		guarded = true
		return true
	hearts -= 1
	return false

# Copper guardians drop rubble on the frontier, spore guardians overgrow clues,
# ice guardians do one of each. Every obstruction yields to one pick strike,
# and one left standing when the next attack lands costs a heart.
func guardian_strike() -> void:
	if Route.is_boss(mode()):
		raids += 1
		if obstructions()>0:
			mauled = true
			take_blow()
			if hearts<=0:
				return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed,depth,board.cells])
	var rubble: Array[int] = []
	var clues: Array[int] = []
	for i in Board.N:
		if i in marks:
			continue
		var c: int = board.cells[i]
		if not c & (Board.OPEN|Board.FLAG|Board.BLOCK|Board.VOID):
			for j in board.near[i]:
				if board.cells[j]&Board.OPEN and not board.cells[j]&Board.MINE:
					rubble.append(i)
					break
		elif c&Board.OPEN and not c&(Board.MINE|Board.MOSS|Board.VEIN) and board.count(i)>0:
			clues.append(i)
	var act := Route.act(depth)
	var plan: Array = [true,true] if act==0 else ([false,false] if act==1 else [true,false])
	if not Route.is_boss(mode()):
		# Moss left from the last wave spreads to a second clue.
		plan = [false,false] if obstructions()>0 else [false]
	for on_closed: bool in plan:
		var pool: Array[int] = rubble if on_closed else clues
		if pool.is_empty():
			continue
		var i: int = pool.pop_at(rng.randi_range(0,pool.size()-1))
		board.cells[i] |= Board.BLOCK if on_closed else Board.MOSS
		strike_tiles.append(i)

func _move(i: int, as_flag: bool) -> String:
	if arrival or guardian_pending or comic_id>=0 or hearts <= 0 or reward_due or i < 0 or i >= Board.N:
		return ""
	if training_tile()>=0 and (i!=training_tile() or as_flag!=(tutorial==0)):
		return "guide"
	if mode() in ["rush","express"]:
		clock_started = true
	if not as_flag and mode()=="wyrm" and notes<marks.size() and i in marks:
		if i==marks[notes]:
			notes += 1
			return "note"
		return "off_note"
	if as_flag:
		if board.flag(i):
			if depth == 1 and tutorial == 0 and i == 9:
				tutorial = 2 if board.cells[3]&Board.OPEN else 1
				flags_mode = false
			return "flag"
		return ""
	var terminal := mode()=="fuse" and i in marks and bool(board.cells[i]&Board.OPEN)
	var result: String = board.dig(i)
	if terminal and result!="hit":
		var bit := 1<<marks.find(i)
		if (contacts&bit)==0:
			var verified := true
			for j in board.near[i]:
				if board.cells[j]&Board.MINE and not board.cells[j]&(Board.OPEN|Board.FLAG):
					verified=false
				if board.cells[j]&Board.FLAG and not board.cells[j]&Board.MINE:
					verified=false
			if verified:
				contacts |= bit
				result="contact"
			elif result=="":
				result="off_contact"
	if depth==1 and tutorial==2 and i==8 and result=="stone":
		tutorial=3
	if result == "hit":
		if take_blow():
			result = "shielded"
		if depth == 1 and tutorial == 0 and board.cells[9] & Board.OPEN:
			tutorial = 1
	if result == "gem":
		tutorial = maxi(2, tutorial)
	if lamp_mark >= 0 and board.cells[lamp_mark] & Board.OPEN:
		lamp_mark = -1
	return result

func fare() -> int:
	var n: int = board.gems()
	if n < (4 if mode()=="freight" else 3) or armour_left()>0:
		return 0
	return ore_value()+premium()+extras()

func retry_balance() -> int:
	var total: int = checkpoint.bank
	for coins in dispatches.values():
		total += int(coins)
	return total

func lift_payment() -> int:
	return maxi(0,fare()-int(dispatches.get(depth,0)))

func dispatch_cargo() -> bool:
	if station_tool!="winch" or dispatches.has(depth) or reward_due or guardian_pending or comic_id>=0 or hearts<=0 or fare()==0:
		return false
	var coins := ore_value()
	dispatches[depth]=coins
	bank+=coins
	best=maxi(best,bank)
	return true

func lost_gems() -> int:
	var sent: int=dispatches.get(depth,0)
	var count := 5 if sent>=270 else (4 if sent>=180 else (3 if sent>0 else 0))
	return maxi(0,board.gems()-count)

func descend() -> bool:
	if arrival or guardian_pending or comic_id>=0 or hearts == 0 or reward_due or fare() == 0:
		return false
	job_log.gems = int(job_log.gems)+board.gems()
	job_log.bonus = int(job_log.bonus)+premium()+extras()
	job_log.hurt = bool(job_log.hurt) or wounded
	bank += lift_payment()
	if station_tool=="dynamo" and not wounded:
		lamps+=1
	best = maxi(best, bank)
	badge = badge or (board.gems() == 5 and not wounded)
	cutter = maxi(0, cutter-1)
	tutorial = 3
	if Route.chapter_end(depth) and Route.is_boss(mode()):
		trophies |= 1 << Route.act(depth)
		if depth<=Route.LENGTH:
			comic_id = 1+Route.act(depth)
			comic_panel = 0
			comic_replay = false
	if Route.reward_at(depth):
		reward_due = true
		guardian_pending = Route.is_boss(mode())
	else:
		depth += 1
		begin_floor()
	return true

func at_trackwalker() -> bool:
	return depth==3 and reward_due and hearts>0 and trackwalker!=Encounter.COMPLETE

func mine_encounter_vein() -> bool:
	if not at_trackwalker() or trackwalker!=Encounter.UNSEEN:
		return false
	trackwalker=Encounter.RETREAT
	return true

func leave_encounter() -> bool:
	if not at_trackwalker() or trackwalker!=Encounter.RETREAT:
		return false
	trackwalker=Encounter.COMPLETE
	return true

func offers_station_tool() -> bool:
	return station_tool=="" and Route.local_field(depth) in [3,6,9,12,15,18]

func rewards() -> Array:
	if offers_station_tool():
		return ["dynamo","winch"]
	if Route.local_field(depth)==20:
		var free := crew_candidates()
		if free.size()>=2:
			return free.slice(0,2)
		if free.size()==1:
			return [free[0],"patch" if hearts<3 else "helmet"]
	if hearts < 3:
		return ["patch", "lamp" if depth % 2 == 1 else "cutter"]
	return [["lamp","cutter"],["cutter","helmet"],["helmet","lamp"]][depth%3]

# Brigade members not yet found, rotated so each station meets different faces.
func crew_candidates() -> Array:
	var free: Array = []
	var offset := Route.index(depth)
	for k in CREW.size():
		var id: String = CREW[(k+offset)%CREW.size()]
		if not has_crew(id):
			free.append(id)
	return free

# A safe closed tile next to the opening. A lamp first looks for the way to a
# vein that logic alone cannot reach.
func safe_glimpse(for_lamp := false) -> int:
	if for_lamp:
		for vein in risky:
			if not is_risky(vein) or board.cells[vein]&(Board.OPEN|Board.FLAG) or board.reachable(vein):
				continue
			for i in board.sides[vein]:
				if board.cells[i]&~Board.NUGGET==0:
					return i
	for i in Board.N:
		if board.cells[i] == 0 and board.reachable(i):
			return i
	return -1

func choose(item: String) -> bool:
	if at_trackwalker() or guardian_pending or comic_id>=0 or show_final_report() or not reward_due or item not in rewards():
		return false
	match item:
		"dynamo","winch": station_tool=item
		"patch": hearts = mini(hearts+1, 3)
		"lamp": lamps += 1
		"cutter": cutter = 3
		"helmet": helmets += 1
		_: crew |= 1<<CREW.find(item)
	if has_crew("medic"):
		hearts = mini(hearts+1,3)
	reward_due = false
	depth += 1
	begin_floor()
	return true

func light() -> bool:
	if arrival or guardian_pending or comic_id>=0 or lamps == 0 or lamp_mark >= 0 or reward_due or hearts <= 0:
		return false
	var i := safe_glimpse(true)
	if i<0:
		return false
	lamp_mark = i
	lamps -= 1
	return true

func can_read(scene: int) -> bool:
	return scene==0 or (scene>0 and scene<Comics.TITLES.size() and (trophies & (1<<(scene-1)))!=0)

func replay(scene: int) -> bool:
	if guardian_pending or comic_id>=0 or not can_read(scene):
		return false
	comic_id = scene
	comic_panel = 0
	comic_replay = true
	return true

func turn_panel(direction: int) -> void:
	if guardian_pending or comic_id<0:
		return
	if direction>0 and comic_panel==Comics.PANELS-1:
		close_comic()
	else:
		comic_panel = clampi(comic_panel+signi(direction),0,Comics.PANELS-1)

func close_comic() -> void:
	if guardian_pending:
		return
	if comic_id==0:
		intro_read = true
	comic_id = -1
	comic_panel = 0
	comic_replay = false

const FIELDS = ["run_seed","depth","hearts","bank","lamps","lamp_mark","cutter","reward_due","wounded","best","deepest","badge","flags_mode","tutorial","sound","rumble","motion"]
func snapshot() -> Dictionary:
	var data := {"version":6,"station_tool":station_tool,"dispatches":dispatches.duplicate(),"language":language,"trackwalker":trackwalker,"guardian_pending":guardian_pending,"contacts":contacts,"checkpoint":checkpoint.duplicate(),
		"recap_seen":recap_seen,"carried_mode":carried_mode,"elapsed":elapsed_seconds,"comic":comic_id,"panel":comic_panel,"replay":comic_replay,"intro_read":intro_read,"cells":board.cells.duplicate(),"legacy":legacy_floor,"clock":clock_ms,
		"started":clock_started,"marks":marks.duplicate(),"notes":notes,"trophies":trophies,
		"crew":crew,"helmets":helmets,"guarded":guarded,"fury":fury,"raids":raids,"budget":budget,"spores_cleared":spores_cleared,"job_log":job_log.duplicate(),"arrival":arrival,
		"risky":risky.duplicate(),"risky_key":risky_key,"risky_mined":risky_mined,"undo_left":undo_left,"bought":bought.duplicate(),"music":music,"daily":daily.duplicate()}
	for key in FIELDS:
		data[key] = get(key)
	return data

func restore(data: Dictionary) -> bool:
	if data.get("version") not in [1,2,3,4,5,6] or not data.get("cells") is PackedByteArray or data.cells.size() != Board.N:
		return false
	for key in FIELDS:
		if not data.has(key) or typeof(data[key]) != typeof(get(key)):
			return false
	if data.depth < 1 or data.hearts < 0 or data.hearts > 3 or data.lamp_mark < -1 or data.lamp_mark >= Board.N:
		return false
	var legacy: bool = data.get("legacy",data.version==1)
	var marked = data.get("marks",PackedInt32Array())
	if not marked is PackedInt32Array:
		return false
	var old_route: bool = data.version<4
	var migration_mode: String = data.get("carried_mode","")
	if old_route:
		migration_mode = "dig" if legacy else Route.OLD_MODES[posmod(data.depth-1,12)]
	elif data.version<6 and migration_mode=="" and not legacy and Route.local_field(data.depth)>18:
		# A fight saved before 0.7.0 finishes with the trial it started.
		migration_mode = Route.OLD_PHASES[Route.index(data.depth)][Route.local_field(data.depth)-19]
	var kind: String = migration_mode if migration_mode!="" else ("dig" if legacy else Route.mode_at(data.depth))
	var route_depth: int = Route.old_position(data.depth,data.reward_due,Route.is_boss(kind)) if old_route else data.depth
	var expected: int = {"order":1,"express":1,"queen":2,"wyrm":3,"fuse":2,"rail":1}.get(kind,0)
	if marked.size()!=expected:
		return false
	var seen := {}
	for i in marked:
		if i<0 or i>=Board.N or seen.has(i):
			return false
		if kind=="fuse" and data.cells[i]&(Board.VEIN|Board.MINE):
			return false
		if kind=="wyrm" and not data.cells[i]&Board.OPEN:
			return false
		if kind=="rail" and i%Board.W!=0:
			return false
		if kind not in ["wyrm","fuse","rail"] and not data.cells[i]&Board.VEIN:
			return false
		seen[i]=true
	var progress = data.get("notes",0)
	if not progress is int or progress<0 or progress>(3 if kind=="wyrm" else 0):
		return false
	var scene := -1
	var panel := 0
	var reviewing := false
	var read_intro := false
	if data.version>=3:
		if typeof(data.get("comic"))!=TYPE_INT or typeof(data.get("panel"))!=TYPE_INT or typeof(data.get("replay"))!=TYPE_BOOL or typeof(data.get("intro_read"))!=TYPE_BOOL:
			return false
		scene = data.comic
		panel = data.panel
		reviewing = data.replay
		read_intro = data.intro_read
		if scene < -1 or scene>=Comics.TITLES.size() or panel<0 or panel>=Comics.PANELS:
			return false
		if scene==-1 and (reviewing or panel!=0):
			return false
		if scene>0 and ((int(data.get("trophies",0)) & (1<<(scene-1)))==0 or (not reviewing and (not data.reward_due or route_depth!=scene*80))):
			return false
	elif data.depth==1 and data.hearts>0 and not data.reward_due:
		scene = 0
	elif data.reward_due and Route.is_boss(kind) and route_depth<=Route.LENGTH:
		scene = 1+Route.act(route_depth)
	var cp = data.get("checkpoint",{"depth":route_depth,"bank":data.bank,"lamps":data.lamps,"cutter":data.cutter})
	if not cp is Dictionary:
		return false
	for key in ["depth","bank","lamps","cutter"]:
		if typeof(cp.get(key))!=TYPE_INT or cp[key]<0:
			return false
	if cp.depth<1 or cp.depth>route_depth:
		return false
	var encounter = data.get("trackwalker",Encounter.UNSEEN)
	if typeof(encounter)!=TYPE_INT or encounter not in Encounter.values():
		return false
	var tool = data.get("station_tool","")
	var shipments = data.get("dispatches",{})
	if tool not in ["","dynamo","winch"] or not shipments is Dictionary:
		return false
	var secured: int=cp.bank
	for floor_number in shipments:
		# A retry can leave deposits on a later field in the same job.
		if tool!="winch" or typeof(floor_number)!=TYPE_INT or floor_number<cp.depth or Route.job_start(floor_number)!=Route.job_start(cp.depth):
			return false
		if typeof(shipments[floor_number])!=TYPE_INT or shipments[floor_number]<120 or shipments[floor_number]>380:
			return false
		secured+=int(shipments[floor_number])
	if not shipments.is_empty() and secured>data.bank:
		return false
	station_tool=tool
	dispatches=shipments.duplicate()
	trackwalker=encounter
	language = "en" if data.get("language")=="en" else "ru"
	guardian_pending = Route.is_boss(kind) and data.hearts>0 and data.get("guardian_pending",not data.reward_due) and not reviewing
	checkpoint=cp.duplicate()
	contacts=int(data.get("contacts",0))&3
	carried_mode=migration_mode
	elapsed_seconds=maxi(0,int(data.get("elapsed",0)))
	recap_seen=data.get("recap_seen",false)
	comic_id = scene
	comic_panel = panel
	comic_replay = reviewing
	intro_read = read_intro
	legacy_floor = legacy
	marks = marked.duplicate()
	notes = progress
	clock_ms = clampf(data.get("clock",75000.0),0,95000)
	crew = int(data.get("crew",0)) & ((1<<CREW.size())-1)
	helmets = clampi(int(data.get("helmets",0)),0,99)
	guarded = data.get("guarded",false)==true
	fury = clampi(int(data.get("fury",0)),0,9)
	raids = clampi(int(data.get("raids",0)),0,99)
	budget = clampi(int(data.get("budget",0)),-COLLAPSE_STEP,99)
	spores_cleared = clampi(int(data.get("spores_cleared",0)),0,Board.N)
	mauled = false
	var stored_log = data.get("job_log",{})
	job_log = {"gems":0,"bonus":0,"hurt":false}
	if stored_log is Dictionary:
		job_log = {"gems":maxi(0,int(stored_log.get("gems",0))),"bonus":maxi(0,int(stored_log.get("bonus",0))),"hurt":stored_log.get("hurt",false)==true}
	arrival = data.get("arrival",false)==true
	var stored_risky = data.get("risky",PackedInt32Array())
	risky = stored_risky.duplicate() if stored_risky is PackedInt32Array else PackedInt32Array()
	risky_key = int(data.get("risky_key",0))
	risky_mined = clampi(int(data.get("risky_mined",0)),0,5)
	undo_left = clampi(int(data.get("undo_left",1)),0,1)
	bought.clear()
	var stored_bought = data.get("bought",[])
	if stored_bought is Array:
		for item in stored_bought:
			if str(item) in PRICES and not str(item) in bought:
				bought.append(str(item))
	last_hit = {}
	music = data.get("music",true)!=false
	var stored_daily = data.get("daily",{})
	daily = {"date":"","best":0,"streak":0}
	if stored_daily is Dictionary:
		daily = {"date":str(stored_daily.get("date","")),"best":maxi(0,int(stored_daily.get("best",0))),"streak":maxi(0,int(stored_daily.get("streak",0)))}
	strike_tiles.clear()
	clock_started = data.get("started",false)
	trophies = int(data.get("trophies",0)) & 7
	for key in FIELDS:
		set(key,data[key])
	depth=route_depth
	if old_route:
		deepest=maxi(depth,Route.old_position(deepest,false,Route.is_boss(Route.OLD_MODES[posmod(deepest-1,12)])))
	board.cells = data.cells.duplicate()
	board.pairs = pair_logic()
	if old_route and depth==1 and tutorial<3:
		if board.cells[16]&Board.OPEN:
			tutorial=3
		elif board.cells[3]&Board.OPEN and board.cells[9]&(Board.OPEN|Board.FLAG):
			tutorial=2
		elif board.cells[9]&(Board.OPEN|Board.FLAG):
			tutorial=1
		else:
			tutorial=0
	return true
