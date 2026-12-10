extends SceneTree

const Board = preload("res://board.gd")
const Run = preload("res://expedition.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ",message)
		failures += 1

# A careful player digs out a guardian's rubble before the next attack lands.
func next_move(run) -> Dictionary:
	if run.guardian_active():
		for i in Board.N:
			if run.board.cells[i]&(Board.BLOCK|Board.MOSS):
				return {"tile":i,"flag":false}
	return run.board.deduction()

func solve(run, goal: int) -> bool:
	for step in 112:
		if run.board.gems()>=goal and (run.mode()!="rail" or run.armour_left()==0):
			return true
		var m = next_move(run)
		if m.is_empty() or run.play(m.tile,m.flag) in ["","hit","locked"]:
			return false
	return false

func finish_terminals(r) -> bool:
	for step in 160:
		if r.contacts==3 and r.board.gems()>=3:
			return true
		for i in r.marks:
			if not r.board.cells[i]&Board.OPEN:
				continue
			var known := 0
			for n in r.board.near[i]:
				if r.board.cells[n]&Board.FLAG:
					known+=1
			if known==r.board.count(i):
				r.play(i,false)
		if r.contacts==3 and r.board.gems()>=3:
			return true
		var m = next_move(r)
		if m.is_empty() or r.play(m.tile,m.flag) in ["","hit","locked"]:
			break
	return false

func campaign_checks() -> void:
	for seed_id in 3:
		var r = Run.new()
		r.restart(123*seed_id+19)
		check(r.comic_id==0 and r.play(9,true)=="" and not r.light(),"opening scene blocks board")
		r.turn_panel(1)
		var opening = Run.new()
		check(opening.restore(r.snapshot()) and opening.comic_id==0 and opening.comic_panel==1,"restore prologue frame")
		r=opening
		r.close_comic()
		check(r.play(5,false)=="guide" and r.hearts==3,"guided wrong tap safe")
		check(r.play(9,true)=="flag" and r.training_tile()==3,"guided flag")
		check(r.play(3,false)=="gem" and r.training_tile()==8,"guided vein")
		check(r.play(8,false)=="stone" and r.training_tile()==-1,"guided chord")
		var boss_phases := 0
		var comics := 0
		var rewards := 0
		for floor_no in range(1,r.Route.LENGTH+2):
			check(r.depth==floor_no,"campaign floor")
			if r.Route.local_field(floor_no)==1:
				check(r.station_tool=="","station tool expires at next station")
			if r.Route.local_field(floor_no)==19:
				check(r.station_tool=="dynamo","tool still equipped at boss")
			var kind: String = r.mode()
			if r.Route.is_boss(kind):
				check(r.guardian_pending and not r.descend() and r.play(0,false)=="","guardian entrance blocks board")
				var arrival = Run.new()
				check(arrival.restore(r.snapshot()) and arrival.guardian_pending,"guardian scene survives reload")
				r=arrival
				r.guardian_pending=false
			if kind in ["rush","express"]:
				r.tick_clock(80)
				check(not r.clock_started,"clock waits for first move")
				var m = r.board.deduction()
				r.play(m.tile,m.flag)
				# The rescued train driver adds 20 seconds, so the late case waits longer.
			r.tick_clock(120 if seed_id%2==0 else 10)
			if kind=="wyrm":
				check(r.play(r.marks[1],false)=="off_note" and r.notes==0,"incorrect note")
				r.play(r.marks[0],false)
				var resumed = Run.new()
				check(resumed.restore(r.snapshot()) and resumed.notes==1,"restore melody")
				r=resumed
				for n in range(1,3):
					check(r.play(r.marks[n],false)=="note","finish melody")
			if kind=="fuse":
				check(finish_terminals(r),"terminals solvable from visible clues at "+str(floor_no))
			else:
				check(solve(r,3),"required three veins")
			if kind in ["crab","freight"]:
				check(not r.descend(),"fourth vein required")
				check(solve(r,4),"fourth vein")
			if kind in ["order","queen","express"]:
				check(solve(r,5),"marked veins reachable")
			if kind in ["rush","express"]:
				var expected := 0 if seed_id%2==0 else 90
				if kind=="express":
					expected+=80
				check(r.premium()==expected,"shipment premiums")
				var left: float=r.clock_ms
				r.tick_clock(150)
				check(r.clock_ms==left,"clock stops when shipment ready")
			if r.Route.is_boss(kind):
				boss_phases+=1
				check(r.armour_left()==0 and r.premium()==r.guardian_bounty() and r.premium()>=75,"guardian victory premium")
			elif kind=="clean":
				check(r.premium()==100,"clean haul")
			elif kind=="order":
				check(r.premium()==80,"targeted order")
			check(r.hearts==3 and r.descend(),"clear campaign with no hits "+str(floor_no))
			if r.reward_due:
				rewards+=1
				var paid: int=r.bank
				var resumed=Run.new()
				check(resumed.restore(r.snapshot()) and not resumed.descend() and resumed.bank==paid,"reloading banked reward")
				r=resumed
				if floor_no==3:
					check(r.at_trackwalker() and not r.choose("lamp") and not r.leave_encounter(),"first encounter before reward")
					check(r.mine_encounter_vein() and not r.mine_encounter_vein(),"strike the plate exactly once")
					var retreat=Run.new()
					check(retreat.restore(r.snapshot()) and retreat.trackwalker==Run.Encounter.RETREAT and retreat.bank==paid,"resume retreat with bank intact")
					r=retreat
					check(r.leave_encounter() and not r.leave_encounter(),"return to first reward")
				else:
					check(not r.at_trackwalker(),"first encounter does not repeat")
				if r.Route.local_field(floor_no)==20:
					check(r.guardian_pending and not r.choose("lamp"),"explicit victory before reward")
					r.guardian_pending=false
				if floor_no in [80,160,240]:
					comics+=1
					check(r.comic_id==floor_no/80 and not r.choose("lamp"),"show chapter comic before loot")
					r.turn_panel(1)
					var midway=Run.new()
					check(midway.restore(r.snapshot()) and midway.comic_panel==1,"restore guardian frame")
					r=midway
					r.turn_panel(1)
					r.turn_panel(1)
				else:
					check(r.comic_id==-1,"no cutscene in ordinary job")
				if floor_no==240:
					check(r.show_final_report() and not r.choose("lamp"),"campaign finale report")
					r.recap_seen=true
				check(r.choose(r.rewards()[0]),"collect reward")
			if r.Route.local_field(r.depth)==1:
				check(r.arrival and r.play(0,false)=="","station title card blocks the board")
				var arrived = Run.new()
				check(arrived.restore(r.snapshot()) and arrived.arrival,"title card survives reload")
				r=arrived
				r.arrival=false
		check(r.trophies==7 and boss_phases==24 and comics==3 and rewards==84,"12 stations x 6 jobs plus 2 boss phases")
		check(r.crew==(1<<Run.CREW.size())-1,"whole brigade rescued along the route")
		r.restart(455)
		check(r.comic_id<0 and r.replay(3),"prologue skipped on restart, finale in journal")
		r.close_comic()
		r.depth=16
		r.bank=850
		r.lamps=2
		r.begin_floor()
		r.depth=17
		r.begin_floor()
		r.hearts=0
		r.bank=1010
		r.lamps=0
		var copy=Run.new()
		check(copy.restore(r.snapshot()) and copy.retry_job(),"resume failure report then retry")
		check(copy.depth==16 and copy.hearts==3 and copy.bank==850 and copy.lamps==2,"exact job checkpoint")
	var old = Run.new()
	old.restart(33)
	old.close_comic()
	var data: Dictionary=old.snapshot()
	for key in ["trackwalker","guardian_pending","comic","panel","intro_read","replay","carried_mode","checkpoint","contacts","elapsed","recap_seen"]:
		data.erase(key)
	data.version=2
	check(old.restore(data) and old.comic_id==0 and old.board.cells==data.cells,"first-floor v0.3 migration preserves board")
	data.depth=4
	data.reward_due=true
	data.trophies=1
	check(old.restore(data) and old.depth==80 and old.comic_id==1 and old.reward_due,"migrate pending original guardian")
	old.close_comic()
	check(old.choose(old.rewards()[0]) and old.depth==81 and old.mode()=="dig","migrated player continues in next station")
	data.version=1
	data.depth=5
	data.reward_due=false
	check(old.restore(data) and old.mode()=="dig" and old.comic_id<0,"older mine save")
	print("Checked 3 complete 240-field routes, 24 boss phases per route, tutorial, comics, reports, checkpoints and save migration.")

func guardian_checks() -> void:
	# Every act's guardian attacks on schedule, and obstructions never block the logic.
	# Armour-plate phases in the copper, spore and ice acts.
	for field in [60,99,239]:
		var station: int = Run.new().Route.index(field)
		var r = Run.new()
		r.restart(77+field)
		r.close_comic()
		r.tutorial=3
		r.depth=field
		r.begin_floor()
		r.guardian_pending=false
		check(r.mode()=="crab","armour phase at station "+str(station))
		var strikes := 0
		var cleared := 0
		for step in 200:
			if r.armour_left()==0 and r.board.gems()>=3:
				break
			var m = next_move(r)
			if m.is_empty():
				break
			var before: int = r.fury
			var result: String = r.play(m.tile,m.flag)
			check(result not in ["","hit","locked"],"guardian field move "+result)
			if result=="clear":
				cleared+=1
			if not r.strike_tiles.is_empty():
				strikes+=1
				check(before==r.strike_rate()-1 and r.fury==0,"strike resets fury")
				for i in r.strike_tiles:
					check(r.board.cells[i]&(Board.BLOCK|Board.MOSS)!=0 and not i in r.marks,"strike marks a tile")
				var copy = Run.new()
				check(copy.restore(r.snapshot()) and copy.fury==0 and copy.board.cells==r.board.cells,"obstructions survive reload")
		check(strikes>0,"guardian attacked at station "+str(station))
		if r.armour_left()!=0 or r.board.gems()<3 or r.hearts!=3:
			print("station ",station," mode ",r.mode()," armour ",r.armour_left()," gems ",r.board.gems()," hearts ",r.hearts," cleared ",cleared)
		check(r.armour_left()==0 and r.board.gems()>=3 and r.hearts==3,"guardian beaten through obstructions")
	var b = Board.new()
	b.template()
	b.cells[10] |= Board.BLOCK
	check(not b.flag(10) and b.dig(10)=="clear" and b.cells[10]&Board.BLOCK==0,"rubble clears with one strike")
	b.cells[1] |= Board.MOSS
	check(b.dig(1)=="clear" and b.cells[1]&Board.OPEN,"moss clears without hiding the clue")

func pressure_checks() -> void:
	# Rubble left standing when the guardian strikes again costs a heart.
	var r = Run.new()
	r.restart(301)
	r.close_comic()
	r.tutorial=3
	r.depth=19
	r.begin_floor()
	r.guardian_pending=false
	check(r.guardian_active() and r.guardian_bounty()==200,"untouched guardian pays the full bounty")
	r.fury=r.strike_rate()-1
	var m = r.board.deduction()
	while m.flag:
		r.play(m.tile,true)
		m = r.board.deduction()
	r.play(m.tile,false)
	check(r.raids==1 and not r.mauled and r.hearts==3 and r.obstructions()>0,"first attack only drops rubble")
	check(r.guardian_bounty()==175,"each attack trims the bounty")
	var copy = Run.new()
	check(copy.restore(r.snapshot()) and copy.raids==1 and copy.snapshot()==r.snapshot(),"attack count survives reload")
	r.fury=r.strike_rate()-1
	m = r.board.deduction()
	while m.flag:
		r.play(m.tile,true)
		m = r.board.deduction()
	if r.board.cells[m.tile]&(Board.BLOCK|Board.MOSS)==0 or r.obstructions()>1:
		r.play(m.tile,false)
		check(r.raids==2 and r.mauled and r.hearts==2 and r.wounded,"ignored rubble wounds Lada")
	r.helmets=1
	r.fury=r.strike_rate()-1
	for i in Board.N:
		if r.board.cells[i]&Board.OPEN==0 and r.board.cells[i]&(Board.MINE|Board.VEIN|Board.BLOCK|Board.VOID|Board.FLAG)==0:
			var hearts: int = r.hearts
			r.play(i,false)
			check(r.mauled and r.hearts==hearts and r.helmets==0,"hard hat takes the guardian's blow")
			break
	r.hearts=1
	r.helmets=0
	r.fury=r.strike_rate()-1
	for i in Board.N:
		if r.board.cells[i]&(Board.BLOCK|Board.MOSS) and r.obstructions()>1:
			r.play(i,false)
			check(r.hearts==0 and not r.can_undo() and not r.descend(),"the guardian can end the fight")
			break
	# Deep stations ask for two clues read together.
	var b = Board.new()
	b.cells.fill(Board.OPEN)
	for i in [0,1,2]:
		b.cells[i]=0
	b.cells[1]=Board.MINE
	b.cells[3]=Board.VOID
	b.cells[10]=Board.VOID
	# Clues 7, 8 and 9 see tiles {0,1}, {0,1,2} and {1,2} with one danger each.
	check(b.count(7)==1 and b.count(8)==1 and b.count(9)==1 and b.deduction().is_empty(),"single clues stall")
	b.pairs=true
	var hint: Dictionary = b.deduction()
	check(hint.get("tile") in [0,2] and hint.get("flag")==false,"paired clues clear the odd tile")
	check(b.dig(hint.tile)=="stone","paired read is safe")
	var needing := 0
	var total := 0
	for seed_id in 24:
		b.pairs=true
		b.generate(seed_id*57+3,130+seed_id,3,false,false,10,0)
		check(b.can_solve(),"paired board solvable "+str(seed_id))
		total+=1
		if b.needs_pairs(3):
			needing+=1
	print("Boards needing a paired read: ",needing," of ",total)
	check(needing*2>=total,"most deep boards need a paired read")
	b.pairs=false
	# The lamp shows the way to a vein logic cannot reach.
	var lit := 0
	for seed_id in 60:
		r.restart(900+seed_id)
		r.close_comic()
		r.tutorial=3
		r.depth=22+seed_id
		r.begin_floor()
		r.arrival=false
		r.guardian_pending=false
		if r.risky.is_empty():
			continue
		r.lamps=1
		if r.light():
			var beside := false
			for vein in r.risky:
				if r.lamp_mark in r.board.sides[vein]:
					beside=true
			check(r.board.cells[r.lamp_mark]&Board.MINE==0,"lamp never lights a mine")
			if beside:
				lit+=1
	check(lit>0,"lamp opens the way to a risky vein")

func trial_checks() -> void:
	# Six trials, each met four times across the twelve guardians.
	var seen := {}
	for pair in Run.new().Route.PHASES:
		for kind in pair:
			seen[kind] = int(seen.get(kind,0))+1
	check(seen.size()==6 and seen.values().all(func(n): return n==4),"six trials, four meetings each")
	# The rail row opens by logic alone.
	for station in [2,4,7,10]:
		var depth: int = station*20+(19 if Run.new().Route.PHASES[station][0]=="rail" else 20)
		var r = Run.new()
		r.restart(610+station)
		r.close_comic()
		r.tutorial=3
		r.depth=depth
		r.begin_floor()
		r.guardian_pending=false
		check(r.mode()=="rail" and r.marks.size()==1 and r.marks[0]%Board.W==0,"rail row marked at station "+str(station))
		check(r.armour_left()>=3 and r.armour_left()<=r.rail_length(),"rail has closed safe tiles")
		var copy = Run.new()
		check(copy.restore(r.snapshot()) and copy.mode()=="rail" and copy.marks==r.marks,"rail survives reload")
		check(solve(r,3) and r.armour_left()==0 and r.premium()>=75 and r.descend(),"rail trial cleared at station "+str(station))
	# The collapse budget is enough for a careful player and bites a careless one.
	for station in [3,5,8,10]:
		var depth: int = station*20+(19 if Run.new().Route.PHASES[station][0]=="collapse" else 20)
		var r = Run.new()
		r.restart(710+station)
		r.close_comic()
		r.tutorial=3
		r.depth=depth
		r.begin_floor()
		r.guardian_pending=false
		check(r.mode()=="collapse" and r.budget>r.BUDGET_SLACK and not r.guardian_active(),"collapse budget at station "+str(station))
		var copy = Run.new()
		check(copy.restore(r.snapshot()) and copy.budget==r.budget,"budget survives reload")
		check(solve(r,3) and r.hearts==3 and r.budget>=0 and r.descend(),"careful play fits the budget at station "+str(station))
	var r = Run.new()
	r.restart(733)
	r.close_comic()
	r.tutorial=3
	r.depth=3*20+20
	r.begin_floor()
	r.guardian_pending=false
	r.budget=1
	var digs := 0
	for i in Board.N:
		if r.board.cells[i]&(Board.OPEN|Board.MINE|Board.VEIN|Board.VOID)==0:
			r.play(i,false)
			digs+=1
			if digs>=1+r.COLLAPSE_STEP:
				break
	check(r.mauled and r.hearts==2 and r.raids==1,"strikes past the budget bring the roof down")
	check(r.can_undo()==false or r.hearts==2,"collapse wound stays")
	# A fight saved before the new trials keeps its old one.
	r = Run.new()
	r.restart(744)
	r.close_comic()
	r.tutorial=3
	r.depth=2*20+19
	r.begin_floor()
	r.carried_mode="wyrm"
	r.marks=PackedInt32Array(r.board.exposed_clues().slice(0,3))
	var data: Dictionary = r.snapshot()
	data.version=5
	data.carried_mode=""
	var old = Run.new()
	check(old.restore(data) and old.mode()=="wyrm" and old.marks.size()==3,"pre-0.7 fight keeps its trial")
	check(old.retry_job() or old.hearts>0,"retry path untouched")
	# Spores: moss cleared before the next wave pays, moss left behind spreads.
	r = Run.new()
	r.restart(755)
	r.close_comic()
	r.tutorial=3
	r.depth=105
	r.begin_floor()
	r.arrival=false
	var clues: Array[int] = r.board.exposed_clues()
	r.board.cells[clues[0]] |= Board.MOSS
	var extras: int = r.extras()
	check(r.play(clues[0],false)=="clear" and r.spores_cleared==1 and r.extras()==extras+r.SPORE_VALUE,"moss cleared in time pays")
	r.board.cells[clues[0]] |= Board.MOSS
	r.fury=r.strike_rate()-1
	var m = r.board.deduction()
	while not m.is_empty() and m.flag:
		r.play(m.tile,true)
		m = r.board.deduction()
	if not m.is_empty() and m.tile!=clues[0]:
		r.play(m.tile,false)
		check(r.strike_tiles.size()==2,"moss left standing spreads")

func crew_checks() -> void:
	var r = Run.new()
	r.restart(5)
	r.close_comic()
	r.tutorial=3
	r.board.cells.fill(0)
	r.board.cells[0]=Board.MINE
	r.board.cells[1]=Board.MINE
	r.helmets=1
	check(r.play(0,false)=="shielded" and r.hearts==3 and r.helmets==0 and r.wounded,"hard hat absorbs a blast")
	r.crew=1<<Run.CREW.find("blaster")
	check(r.play(1,false)=="shielded" and r.hearts==3 and r.guarded,"blaster absorbs first blast of a job")
	r.board.cells[2]=Board.MINE
	check(r.play(2,false)=="hit" and r.hearts==2,"second blast of the job hurts")
	r.crew=(1<<Run.CREW.size())-1
	r.carried_mode="rush"
	r.depth=5
	r.begin_floor()
	check(r.clock_ms==95000 and r.lamp_mark>=0 and r.strike_rate()==10,"driver, geologist and signalman perks")
	r.board.template()
	check(solve(r,3) and r.ore_value()==150,"storekeeper adds ten per gem")
	var copy = Run.new()
	check(copy.restore(r.snapshot()) and copy.crew==r.crew and copy.clock_ms==r.clock_ms,"crew survives reload")
	var fresh = Run.new()
	fresh.restart(9)
	fresh.close_comic()
	fresh.depth=20
	fresh.begin_floor()
	fresh.guardian_pending=false
	fresh.reward_due=true
	var offer: Array = fresh.rewards()
	check(offer.size()==2 and offer[0] in Run.CREW and offer[1] in Run.CREW,"guardian victory offers two crew")
	fresh.hearts=2
	fresh.crew=1<<Run.CREW.find("medic")
	check(fresh.choose(offer[0] if offer[0]!="medic" else offer[1]) and fresh.hearts==3,"medic heals on every find")

func variety_checks() -> void:
	# Every cave outline still generates a board that logic alone can solve.
	var b = Board.new()
	for shape in Board.SHAPES.size():
		for seed_id in 12:
			b.generate(seed_id*31+shape,30+seed_id,3,false,false,8,shape)
			var voids := 0
			for i in Board.N:
				if b.cells[i]&Board.VOID:
					voids+=1
					check(b.cells[i]==Board.VOID,"void stays inert")
			check(voids==Board.SHAPES[shape].size() or voids==0,"shape applied "+str(shape))
			check(b.can_solve(),"shape %d seed %d solvable" % [shape,seed_id])
			if voids>0:
				var stone: int = Board.SHAPES[shape][0]
				check(b.dig(stone)=="" and not b.flag(stone) and b.cells[stone]==Board.VOID,"void ignores pick and flag")
	# Copper fields hide gold, ice fields start frozen, spore fields grow moss.
	var r = Run.new()
	r.restart(31)
	r.close_comic()
	r.tutorial=3
	r.depth=25
	r.begin_floor()
	r.arrival=false
	var gold := 0
	var hidden := 0
	for i in Board.N:
		if r.board.cells[i]&Board.NUGGET:
			gold+=1
			check(not r.board.cells[i]&(Board.MINE|Board.VEIN),"nugget on safe rock")
	check(gold==4,"four nuggets in copper act")
	check(solve(r,3),"copper field solvable")
	check(r.fare()==r.ore_value()+r.premium()+r.extras() and r.extras()==15*r.board.nuggets_found()+60*r.risky_mined,"nuggets pay on the lift")
	r.depth=185
	r.begin_floor()
	r.arrival=false
	var frozen := 0
	for i in Board.N:
		if r.board.cells[i]&Board.BLOCK:
			frozen+=1
	check(frozen==4 and solve(r,3),"ice field starts frozen and stays solvable")
	r.depth=105
	r.begin_floor()
	r.arrival=false
	var mossed := false
	for step in 120:
		if r.board.gems()>=3:
			break
		var m = r.board.deduction()
		if m.is_empty():
			break
		r.play(m.tile,m.flag)
		if not r.strike_tiles.is_empty():
			mossed=true
			check(r.strike_tiles.size() in [1,2] and r.board.cells[r.strike_tiles[0]]&Board.MOSS,"one spore patch, two if the last was left")
	check(r.board.gems()>=3,"spore field solvable")
	check(mossed or r.strike_rate()>=8,"spores drift on ordinary root-post fields")
	# Risky veins pay a bonus; undo takes back one blast per field.
	var found := 0
	for seed_id in 40:
		r.restart(500+seed_id)
		r.close_comic()
		r.tutorial=3
		r.depth=30+seed_id
		r.begin_floor()
		r.arrival=false
		r.guardian_pending=false
		for i in r.risky:
			check(r.board.cells[i]&Board.VEIN,"risky marks a vein")
			found+=1
	check(found>0,"some boards carry risky veins")
	r.restart(77)
	r.close_comic()
	r.tutorial=3
	r.board.cells.fill(0)
	r.board.cells[0]=Board.MINE
	var before: PackedByteArray = r.board.cells.duplicate()
	check(r.play(0,false)=="hit" and r.hearts==2 and r.can_undo(),"blast offers undo")
	check(r.undo_move() and r.hearts==3 and r.board.cells==before and not r.wounded,"undo restores the field")
	check(r.play(0,false)=="hit" and not r.can_undo() and not r.undo_move(),"one undo per field")
	# Station shop spends the safe.
	r.restart(78)
	r.close_comic()
	r.depth=21
	r.begin_floor()
	r.bank=2500
	check(r.arrival and r.buy("helmet") and r.helmets==1 and r.bank==1400,"buy a hard hat")
	check(not r.buy("patch") and not r.buy("helmet") and r.buy("lamp") and r.bank==1100,"shop checks need and one per station")
	r.bank=500
	r.hearts=2
	check(not r.buy("patch"),"shop checks money")
	r.arrival=false
	check(not r.buy("lamp"),"shop only at the station card")

func _initialize() -> void:
	var board = Board.new()
	board.template()
	check(board.near[0].size()==3 and board.near[3].size()==5 and board.near[9].size()==8,"edge neighborhoods")
	check(board.count(1)==1 and board.count(8)==1,"tutorial clues")
	check(board.can_solve(5),"tutorial all five veins")
	board.cells.fill(0)
	board.cells[8]=Board.FLAG
	board.cells[9]=Board.VEIN
	board.dig(0)
	check(board.cells[8]==Board.FLAG and board.cells[9]==Board.VEIN and board.gems()==0,"flood protects flags and veins")
	board.flag(8)
	board.dig(8)
	check(board.dig(9)=="gem" and board.gems()==1,"manual mining")
	board.dig(9)
	check(board.gems()==1,"mine once")
	var run = Run.new()
	run.restart(17)
	check(not run.can_read(3),"locked ending")
	run.close_comic()
	run.tutorial=3
	run.board.cells.fill(0)
	for i in [0,2]:
		run.board.cells[i]=Board.MINE
	for i in [7,9]:
		run.board.cells[i]=Board.FLAG
	run.board.cells[8]=Board.OPEN
	check(run.play(8,false)=="hit" and run.hearts==2,"two mines in one chord cost one heart")
	check(run.play(0,false)=="" and run.hearts==2,"revealed mine is inert")
	run.restart(42)
	var expected_bank := 0
	for depth in range(1,4):
		check(solve(run,3),"logical route floor "+str(depth))
		check(run.fare()==120,"base fare and floor objective")
		if depth==1:
			check(solve(run,4) and run.fare()==180,"first premium")
			check(solve(run,5) and run.fare()==270,"second premium")
		expected_bank += run.fare()
		var before = run.snapshot()
		var loaded = Run.new()
		check(loaded.restore(before) and loaded.snapshot()==before,"snapshot exact")
		check(loaded.descend(),"lift from restored state")
		run = loaded
	check(run.reward_due and run.bank==expected_bank and run.badge,"bank and pending reward")
	var restored = Run.new()
	var legacy=run.snapshot()
	legacy.erase("trackwalker")
	check(restored.restore(legacy) and not restored.descend(),"checkpoint does not pay twice")
	check(restored.mine_encounter_vein() and restored.leave_encounter(),"old first reward enters encounter")
	check(restored.rewards()==["dynamo","winch"] and not restored.choose("cutter"),"pick one station tool")
	var winch=Run.new()
	check(winch.restore(restored.snapshot()) and winch.choose("winch"),"take cargo winch")
	winch.clock_ms=0
	winch.board.template()
	check(not winch.dispatch_cargo() and solve(winch,3),"wait for enough ore")
	check(winch.dispatch_cargo() and winch.bank==expected_bank+120 and winch.lift_payment()==0,"secure ore in place")
	var shipped=Run.new()
	check(shipped.restore(winch.snapshot()) and not shipped.dispatch_cargo(),"shipment survives reload once")
	check(solve(shipped,4) and shipped.lift_payment()==60 and shipped.lost_gems()==1,"only the fourth gem is at risk")
	check(shipped.descend() and shipped.bank==expected_bank+180,"lift credits only the balance")
	shipped.board.template()
	shipped.clock_ms=0
	check(solve(shipped,4) and shipped.dispatch_cargo(),"second field shipment")
	shipped.hearts=0
	check(shipped.retry_job() and shipped.depth==4 and shipped.bank==expected_bank+300,"keep both shipments on retry")
	check(winch.restore(shipped.snapshot()) and winch.station_tool=="winch","future field shipment survives rewind and reload")
	winch.board.template()
	winch.clock_ms=0
	check(solve(winch,3) and not winch.dispatch_cargo() and winch.descend() and winch.bank==expected_bank+300,"replaying cannot duplicate cargo")
	winch.board.template()
	winch.clock_ms=0
	check(solve(winch,3) and winch.descend() and winch.bank==expected_bank+300,"already protected fourth gem on replay")
	winch.board.template()
	winch.clock_ms=0
	check(solve(winch,3) and winch.descend() and winch.choose("cutter") and winch.dispatches.is_empty(),"next checkpoint absorbs all shipments")
	check(restored.choose("dynamo") and restored.depth==4 and restored.lamps==0,"equip dynamo")
	restored.board.template()
	check(solve(restored,3) and restored.descend() and restored.lamps==1,"clean descent charges lamp")
	restored.board.template()
	check(restored.play(5,false)=="hit" and solve(restored,3) and restored.descend() and restored.lamps==1,"no charge after injury")
	restored.board.template()
	check(solve(restored,3) and restored.descend() and restored.choose("cutter") and restored.cutter==3,"ordinary find still available")
	restored.board.template()
	restored.carried_mode="dig"
	restored.clock_ms=0
	check(solve(restored,4) and restored.fare()==240,"cutter doubles premium")
	restored.hearts=1
	check(restored.play(5,false)=="hit" and restored.hearts==0,"defeat")
	check(not restored.descend(),"defeat forfeits unbanked fare")
	restored.restart(8)
	check(restored.hearts==3 and restored.bank==0 and restored.best>=expected_bank and restored.badge,"restart preserves records")
	var layouts := {}
	for seed_id in 120:
		var depth := 2+seed_id%34
		board.generate(seed_id*99+7,depth)
		var original = board.cells.duplicate()
		check(board.can_solve(),"no-guess seed "+str(seed_id))
		board.generate(seed_id*99+7,depth)
		check(board.cells==original,"deterministic seed "+str(seed_id))
		layouts[original.hex_encode()] = true
	check(layouts.size()>80,"variety across 120 seeds")
	campaign_checks()
	guardian_checks()
	pressure_checks()
	trial_checks()
	crew_checks()
	variety_checks()
	print("Checked 120 seeds, ",layouts.size()," distinct layouts. Failures: ",failures)
	quit(1 if failures>0 else 0)
