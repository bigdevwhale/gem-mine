extends "res://art.gd"

const Run = preload("res://expedition.gd")
const Board = preload("res://board.gd")
const Sounds = preload("res://sounds.gd")
const CELL := 51.0
const GRID := Vector2(21.5,155)
const CANVAS := Vector2(400,756)
const SLOTS = ["user://mine-a.save","user://mine-b.save"]
var tip = preload("res://tips.gd").new()
var reader = preload("res://comic_reader.gd").new()
var run = Run.new()
var audio = Sounds.new()
var revision := 0
var paused_menu := false
var units := 1.0
var origin := Vector2.ZERO
var buttons := {}
var touch_start := Vector2.ZERO
var pointer := -1
var target := ""
var held_for := 0.0
var consumed := false
var cancelled := false
var flying := -1
var fly_age := 1.0
var toast := ""
var toast_time := 0.0
var ui_ready := false
var journal_page := -1
var foreground := true
var reel_phase := 0.0
var room_phase := 0.0
var retreat_time := 1.0
var boss_hit_age := 1.0
var beat_tile := -1
var beat_age := 1.0
var beat_cursor := 0
var impact_tile := -1
var impact_age := 1.0
var impact_color := GOLD
var impact_fierce := false
var revealed := PackedInt32Array()
var strike_age := 1.0
var intro_age := 9.0
var wave_age := 9.0
var wave_origin := Vector2.ZERO
var wave_amp := 1.0
const WAVE_TIME := 0.75
var music_player := AudioStreamPlayer.new()
var music_key := ""
# The expedition waits here while the daily board is played.
var main_run = null
var daily_result := {}
var guardian_seen := ""
var struck := PackedInt32Array()
const HIT_TIME := 0.32
const STRIKE_TIME := 0.6
const CREW_NAMES = ["Подрывник Гриша","Геолог Вера","Кладовщик Петрович","Машинист Тимур","Фельдшер Зоя","Связист Мирон"]
const CREW_PERKS = [
	"Первый взрыв в каждом рейсе не отнимает сердце.",
	"В начале каждого поля подсвечивает безопасную плиту.",
	"Каждый самоцвет приносит ещё 10 очков.",
	"На срочный груз даётся на 20 секунд больше.",
	"Каждая находка возвращает одно сердце.",
	"Хранители атакуют на два удара реже."
]

func _ready() -> void:
	setup_art()
	add_child(audio)
	music_player.volume_db = -15.0
	add_child(music_player)
	var candidates: Array = []
	for path in SLOTS:
		if FileAccess.file_exists(path):
			var file := FileAccess.open(path,FileAccess.READ)
			if file:
				var entry = file.get_var(false)
				if entry is Dictionary and entry.get("data") is Dictionary and entry.get("revision") is int:
					candidates.append(entry)
	candidates.sort_custom(func(a,b): return a.revision > b.revision)
	var restored := false
	for candidate in candidates:
		if run.restore(candidate.data):
			revision = candidate.revision
			restored = true
			break
	if not restored:
		run.restart(randi())
	TranslationServer.set_locale(run.language)
	var idle := Timer.new()
	idle.wait_time = 3.2
	idle.timeout.connect(wake_stone)
	add_child(idle)
	idle.start()
	ui_ready = true
	save_run()
	get_viewport().size_changed.connect(queue_redraw)
	set_process(run.clock_running())
	var motor := Timer.new()
	motor.wait_time = 0.1
	motor.timeout.connect(turn_reel)
	add_child(motor)
	motor.start()
	var watch := Timer.new()
	watch.wait_time = 1
	watch.timeout.connect(count_playtime)
	add_child(watch)
	watch.start()

func count_playtime() -> void:
	if foreground and not run.guardian_pending and not run.arrival and run.comic_id<0 and journal_page<0 and not paused_menu and not run.reward_due and run.hearts>0:
		run.elapsed_seconds+=1
		if run.elapsed_seconds%30==0:
			save_run()

func turn_reel() -> void:
	if foreground and run.motion and (run.comic_id<0 or run.guardian_pending) and journal_page<0 and (paused_menu or run.reward_due or run.hearts==0 or run.guardian_pending or run.arrival or run.at_trackwalker()):
		room_phase=fmod(room_phase+0.1,1000)
		queue_redraw()
		return
	if run.comic_id>=0 or not foreground or journal_page>=0 or paused_menu or run.reward_due or run.hearts==0:
		return
	if run.motion and run.fare()>0:
		reel_phase = fmod(reel_phase+0.36,TAU)
		queue_redraw()

func wake_stone() -> void:
	if run.guardian_pending or run.arrival or run.comic_id>=0 or not run.motion or not foreground or journal_page>=0 or paused_menu or run.reward_due or run.hearts==0 or pointer>=0:
		return
	# Only one closed rock moves at a time; clue numbers always stay still.
	for step in Board.N:
		beat_cursor = (beat_cursor+17)%Board.N
		if run.board.cells[beat_cursor] & (Board.OPEN|Board.FLAG|Board.VEIN|Board.BLOCK) == 0:
			beat_tile = beat_cursor
			beat_age = 0
			set_process(true)
			return

func save_run() -> void:
	if not ui_ready:
		return
	var next := revision+1
	var f := FileAccess.open(SLOTS[next%2],FileAccess.WRITE)
	if f:
		f.store_var({"revision":next,"data":(main_run if main_run!=null else run).snapshot()})
		f.flush()
		if f.get_error() == OK:
			revision = next

func _notification(what: int) -> void:
	if not ui_ready:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		foreground = false
		tip.left=0
		clear_touch()
		save_run()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		foreground = true
		set_process(true)
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		back()

func back() -> void:
	clear_touch()
	if not daily_result.is_empty():
		activate("daily_close")
		return
	if run.at_trackwalker():
		activate("leave_encounter")
		return
	if run.guardian_pending:
		activate("guardian_continue")
		return
	if run.arrival and run.comic_id<0:
		activate("arrival_go")
		return
	if tip.left>0:
		tip.left=0
		return
	if run.comic_id>=0:
		comic_action("comic_prev" if run.comic_panel>0 else "comic_skip")
		return
	if journal_page>=0:
		journal_page = -1
	elif run.hearts > 0 and not run.reward_due:
		paused_menu = not paused_menu
	set_process(true)
	queue_redraw()

func layout_game() -> void:
	var safe := Rect2(Vector2.ZERO,size)
	if OS.get_name() == "Android":
		var screen_rect := DisplayServer.get_display_safe_area()
		var window_size := Vector2(DisplayServer.window_get_size())
		if screen_rect.has_area() and window_size.x > 0 and window_size.y > 0:
			var ratio := size/window_size
			var local := Rect2((Vector2(screen_rect.position)-Vector2(DisplayServer.window_get_position()))*ratio,Vector2(screen_rect.size)*ratio)
			var clipped := safe.intersection(local)
			if clipped.has_area():
				safe = clipped
	units = minf(safe.size.x/CANVAS.x,safe.size.y/CANVAS.y)
	origin = safe.get_center()-CANVAS*units*0.5

func button(id: String, r: Rect2, title: String, fill: Color, fg: Color, fs := 16) -> void:
	buttons[id] = r
	var cap := enamel(r,fill,target==id and not cancelled)
	label(Vector2(cap.position.x,cap.get_center().y+fs*0.35),title,fs,fg,true,cap.size.x,HORIZONTAL_ALIGNMENT_CENTER)

func _draw() -> void:
	if not ui_ready:
		return
	layout_game()
	draw_set_transform(origin,0,Vector2.ONE*units)
	update_music()
	if not daily_result.is_empty():
		daily_scene()
		return
	if run.at_trackwalker():
		trackwalker_scene()
		return
	if run.guardian_pending:
		guardian_scene()
		return
	if run.arrival and run.comic_id<0:
		station_scene()
		return
	if run.comic_id>=0:
		var finish := tr("В дневник") if run.comic_replay else (tr("Итоги экспедиции") if run.show_final_report() else (tr("К находкам") if run.reward_due else (tr("Начать обучение") if run.training_tile()>=0 else tr("В шахту"))))
		reader.paint(self,run.comic_id,run.comic_panel,finish)
		return
	var biome := Route.act(run.depth)
	chapter = biome
	var mode: String = run.mode()
	var boss := Route.is_boss(mode)
	scenery(biome,CANVAS.y)
	buttons.clear()
	var screen_top := maxf(-36,-origin.y/units)
	var pulse := sin(boss_hit_age*32)*(1-boss_hit_age/0.4) if run.motion and boss_hit_age<0.4 else 0.0
	var plates: int = {"crab":4,"wyrm":3,"collapse":0}.get(mode,2)
	if mode=="rail":
		plates = run.rail_length()
	shaft_sign(screen_top,run.depth,run.badge,boss,run.armour_left(),plates,pulse)
	if not run.daily_run:
		button("journal",Rect2(8,62,107,33),tr("Дневник  ›"),Color("#62414a"),CREAM,12)
		buttons["journal"]=Rect2(5,52,115,45)
	button("pause",Rect2(346,screen_top+7,46,46),"Ⅱ",Color("#483145"),CREAM,18)
	# Riveted iron crossbeam with a brass depth counter.
	cut_box(Rect2(7,98,386,45),Color("#2e2434"),5,2)
	motif(Vector2(8,99),1,[0,3,55,0,50,41,0,40],Color("#a84a3e"),2)
	label(Vector2(16,113),tr("СТАН."),10,CREAM,true)
	headline(Vector2(15,134),"%02d" % (Route.index(run.depth)+1),16,GOLD)
	var field := Route.local_field(run.depth)
	# One line of progress: studs for the station's jobs, words only when something presses.
	var progress := "" if field<=18 else tr("Хранитель · фаза %d/2") % (field-18)
	var progress_color := MUTED
	if run.guardian_active():
		progress = tr("Фаза %d/2 · удар через %d") % [field-18,run.fury_left()]
		if run.fury_left()<=2 or run.obstructions()>0:
			progress_color = Color("#ff8a7a")
	if run.spores_active():
		progress = tr("Споры через %d") % run.fury_left()
		if run.fury_left()<=2:
			progress_color = Color("#d7e87a")
	if run.daily_run:
		progress = tr("Поле дня · %s") % Time.get_date_string_from_system()
		progress_color = MINT
	if progress=="":
		job_pips(Vector2(76,108),floori((field-1)/3.0),(field-1)%3)
	else:
		label(Vector2(71,112),progress,11,progress_color,true)
	var sign_text: String = tr(Route.JOB_NAMES.get(mode,BIOMES[biome]))
	if mode in ["rush","express"]:
		sign_text = tr("До гудка  %d:%02d") % [floori(ceili(run.clock_ms/1000.0)/60.0),ceili(run.clock_ms/1000.0)%60]
		if run.board.gems()>=3 and run.clock_ms>0:
			sign_text = tr("В срок   +90")
	elif mode=="order":
		sign_text = tr("Заказ   +80")
	elif mode=="collapse":
		sign_text = tr("Запас ударов   %d") % maxi(0,run.budget) if run.budget>0 else tr("Свод трещит!")
	elif boss:
		sign_text = tr("Печати   %d") % run.armour_left()
	label(Vector2(71,133),sign_text,15,Color("#ff8a7a") if mode=="collapse" and run.budget<=0 else (GOLD if boss or mode=="rush" else CREAM),true)
	for k in 3:
		heart(Vector2(229+19*k,120),0.84,k<run.hearts)
	var shields: int = run.helmets+int(run.has_crew("blaster") and not run.guarded)
	if shields>0:
		hazard(3,Rect2(277,108,22,22))
		if shields>1:
			label(Vector2(290,137),"×%d" % shields,10,CREAM,true)
	gem(Vector2(319,119),0.83)
	var target_load := 4 if mode in ["freight","crab"] else 3
	label(Vector2(339,126),"%d/%d" % [run.board.gems(),target_load if run.board.gems()<=target_load else 5],17,MINT,true)
	buttons["info_station"]=Rect2(7,98,57,45)
	buttons["info_run"]=Rect2(64,98,152,21)
	buttons["info_job"]=Rect2(64,119,152,24)
	buttons["info_hearts"]=Rect2(216,98,81,45)
	buttons["info_gems"]=Rect2(297,98,96,45)
	var bed := Rect2(GRID-Vector2(8,8),Vector2(Board.W,Board.H)*CELL+Vector2(16,16))
	cut_box(bed,Color(["#92584e","#537673","#576b91"][biome]),8,2.5)
	cut_box(bed.grow(-4),Color("#251d2b"),5,1.8)
	for x: float in [bed.position.x+5,bed.end.x-5]:
		for y: float in [bed.position.y+5,bed.end.y-5,bed.get_center().y]:
			draw_circle(Vector2(x,y),2.5,INK)
			draw_circle(Vector2(x-0.4,y-0.6),1.25,GOLD)
	var hint: int = run.training_tile()
	for i in Board.N:
		var squash := 0.0
		if run.motion and i==beat_tile and beat_age<0.52:
			var rhythm := 1+i%3
			squash = sin(beat_age/0.52*PI*rhythm)*(1-beat_age/0.52)
		if run.motion and impact_tile>=0 and impact_age<HIT_TIME and i in run.board.near[impact_tile]:
			squash += sin(impact_age/HIT_TIME*TAU)*(1-impact_age/HIT_TIME)
		if run.motion and wave_age<WAVE_TIME:
			var reach := (tile_pos(i)+Vector2.ONE*CELL/2-wave_origin).length()/CELL
			var local := wave_age-reach*0.05
			if local>0 and local<0.32:
				squash += sin(local/0.32*TAU)*(1-local/0.32)*wave_amp
		var pop := (1-impact_age/HIT_TIME) if run.motion and impact_age<HIT_TIME and i in revealed else 0.0
		var startled := false
		for j in run.board.near[i]:
			if run.board.cells[j]&Board.OPEN and run.board.cells[j]&Board.MINE:
				startled = true
		tile(tile_pos(i),CELL,stone_skin(i,run.depth,startled),run.board.cells[i],run.board.count(i),hint==i or i==run.lamp_mark,target=="t"+str(i) and not cancelled,squash,pop)
		if run.motion and i==beat_tile and beat_age<0.52 and run.board.cells[i] & (Board.OPEN|Board.FLAG|Board.VEIN) == 0:
			stone_motes(tile_pos(i),biome,beat_age/0.52)
		if mode=="rail" and not run.marks.is_empty() and floori(float(i)/Board.W)==floori(float(run.marks[0])/Board.W):
			rail_tie(i)
		elif i in run.marks:
			draw_mark(i,mode)
		if run.is_risky(i) and not run.board.cells[i]&(Board.OPEN|Board.FLAG):
			var badge := Rect2(tile_pos(i)+Vector2(3,3),Vector2(17,17))
			cut_box(badge,Color("#ff8a5a"),3,1.5)
			label(badge.position+Vector2(0,14),"?",13,INK,true,17,HORIZONTAL_ALIGNMENT_CENTER)
		if run.motion and strike_age<STRIKE_TIME and i in struck:
			var fade := 1-strike_age/STRIKE_TIME
			draw_rect(Rect2(tile_pos(i),Vector2.ONE*CELL).grow(-1+fade*3),Color("#ff6a5a",fade),false,3)

	if run.motion and impact_tile>=0 and impact_age<HIT_TIME:
		ore_burst(tile_pos(impact_tile)+Vector2.ONE*CELL/2,impact_age,impact_color,impact_fierce)
	var hint_text := tr("Ищи бирюзовые жилы")
	var sub := tr("Открой соседнюю плиту, затем коснись жилы.")
	if hint>=0:
		hint_text = [tr("1/3 · Отметь опасность"),tr("2/3 · Добудь самоцвет"),tr("3/3 · Открой соседние клетки")][run.tutorial]
		sub = [
			tr("Рядом с цифрой 1 одна мина. Зажми камень в рамке."),
			tr("Выбери кирку и коснись бирюзовой жилы."),
			tr("Мина отмечена. Коснись цифры 1 в рамке.")
		][run.tutorial]
	elif run.fare()>0:
		hint_text = tr("Лифт готов к спуску")
		var bonus := 120 if run.cutter>0 else 60
		sub = (tr("За следующий самоцвет ещё %d очков") % bonus) if run.board.gems()==3 else (tr("За следующий самоцвет ещё 90 очков") if run.board.gems()==4 else tr("Весь груз на месте. Можно спускаться."))
	elif run.flags_mode:
		hint_text = tr("Поставь флаг на опасный камень")
		sub = tr("Ещё одно касание снимет флаг.")
	if mode=="rush":
		hint_text = tr("Успей до гудка")
		sub = tr("Собери три самоцвета вовремя и получи 90 очков.")
		if run.clock_ms<=0:
			hint_text = tr("Поезд ушёл")
			sub = tr("Груз всё ещё можно увезти на лифте.")
		elif run.premium()>0:
			hint_text = tr("Успели к поезду!")
			sub = tr("При спуске получишь ещё 90 очков.")
	elif mode=="order":
		hint_text = tr("Заказ диспетчера")
		sub = tr("Найди жилу со звездой. За неё дадут ещё 80 очков.")
		if run.premium()>0:
			hint_text = tr("Заказ выполнен!")
			sub = tr("При спуске получишь ещё 80 очков.")
	elif mode=="clean":
		hint_text = tr("Береги сердца") if not run.wounded else tr("Груз готов к спуску") if run.fare()>0 else tr("Продолжай разведку")
		sub = tr("За спуск без ранений получишь ещё 100 очков.") if not run.wounded else tr("Груз можно увезти за обычную цену.")
	elif mode=="freight":
		hint_text = tr("Тяжёлый состав")
		sub = tr("Собери четыре самоцвета. Премия за груз — 60 очков.")
	elif mode=="express":
		hint_text = tr("Спецпочта · два заказа")
		sub = tr("За доставку в срок +90, за жилу со звездой +80.")
	elif boss:
		match mode:
			"crab":
				hint_text = tr("Пластины брони · осталось %d/4") % run.armour_left()
				sub = tr("Каждый самоцвет сбивает одну пластину.")
			"queen":
				hint_text = tr("Янтарные коконы · осталось %d/2") % run.armour_left()
				sub = tr("Вскрой оба кокона и собери три самоцвета.")
			"fuse":
				hint_text = tr("Две клеммы · осталось %d/2") % run.armour_left()
				sub = tr("Поставь флаги у клеммы и нажми на её цифру.")
			"rail":
				hint_text = tr("Пути · осталось плит %d") % run.armour_left()
				sub = tr("Открой все безопасные плиты ряда с рельсами.")
			"collapse":
				hint_text = tr("Запас ударов · %d") % maxi(0,run.budget) if run.budget>0 else tr("Свод трещит!")
				sub = tr("Флаги бесплатны. Аккорд по цифре — один удар.") if run.budget>0 else tr("Каждые %d ударов — минус сердце. Добудь жилы!") % run.COLLAPSE_STEP
			"wyrm":
				var melody := PackedStringArray()
				for rune in run.marks:
					melody.append(tr(rune_name(rune)))
				hint_text = tr("Мелодия:  %s   ·   %d/3") % [" → ".join(melody),run.notes]
				sub = tr("Ударь по буквам по порядку. Для лифта нужны три самоцвета.")
		if run.guardian_active() and run.obstructions()>0:
			hint_text = tr("Убери помеху до удара!")
			sub = tr("Коснись её киркой, иначе новый удар отнимет сердце.")
		elif run.guardian_active() and run.fury_left()<=2:
			sub = tr("Хранитель готовит удар. Чем меньше ударов, тем выше премия.")
		if run.armour_left()==0 and mode=="collapse" and run.fare()>0:
			hint_text = tr("Свод выдержал!")
			sub = tr("Спустись на лифте ко второй фазе.") if field==19 else tr("Спускайся за наградой хранителя.")
		elif run.armour_left()==0 and mode!="collapse":
			hint_text = tr("Путь свободен!")
			sub = tr("Для спуска нужно три самоцвета.")
			if run.fare()>0:
				sub = tr("Спустись на лифте ко второй фазе.") if field==19 else tr("Спускайся за наградой хранителя.")
	elif Route.index(run.depth)==5 and run.depth<=Route.LENGTH and field<=3 and run.fare()==0 and not run.flags_mode:
		hint_text = tr("Парные подсказки")
		sub = tr("Одна цифра молчит? Сравни её с соседней.")
	elif field==1 and run.depth>1 and run.fare()==0 and not run.flags_mode:
		hint_text = tr("По следам пропавшей смены")
		sub = tr("Лада оставила запись в дневнике.")
	if run.fare()>0 and hint<0 and not boss:
		for i in run.risky:
			if run.is_risky(i) and not run.board.cells[i]&Board.OPEN:
				sub = tr("Жила с «?» — риск: до неё не дойти одной логикой. +%d очков.") % run.RISK_BONUS
				break
	if toast_time>0:
		hint_text = toast
	var undo_ready: bool = run.can_undo() and hint<0
	if undo_ready:
		hint_text = tr("Отменить взрыв?")
		sub = tr("Коснись карточки. Одна отмена на поле.")
		buttons["undo"] = Rect2(14,576,372,48)
	var paper := Color("#ffeabe") if not undo_ready else Color("#ffd2c4")
	cut_box(Rect2(14,576,372,48),paper,6,2)
	var chip := Rect2(18,580,35,39)
	cut_box(chip,Color("#694753"),5)
	if hint>=0:
		label(Vector2(19,603),"%d/3" % (run.tutorial+1),14,GOLD,true,32,HORIZONTAL_ALIGNMENT_CENTER)
		for j in 3:
			draw_circle(Vector2(25+j*10,612),2.6,MINT if j<run.tutorial else (GOLD if j==run.tutorial else MUTED))
		hint_text=hint_text.trim_prefix("%d/3 · " % (run.tutorial+1))
	elif undo_ready:
		label(chip.position+Vector2(0,30),"↶",26,GOLD,true,chip.size.x,HORIZONTAL_ALIGNMENT_CENTER)
	elif run.flags_mode:
		equipment(1,chip.grow(-3))
	elif run.fare()>0:
		equipment(2,chip.grow(-2))
	else:
		gem(chip.get_center(),0.86)
	var font_size := 16 if heavy.get_string_size(hint_text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x<=321 else 14
	label(Vector2(60,596),hint_text,font_size,INK,true)
	var sub_size := mini(12,floori(321*12.0/maxf(1,face.get_string_size(sub,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x)))
	label(Vector2(60,614),sub,maxi(10,sub_size),Color("#543746"))
	if hint>=0:
		button("skip",Rect2(303,62,89,33),tr("Пропустить"),Color("#523f50"),CREAM,11)
		buttons["skip"]=Rect2(300,53,95,44)
	var lamp_width := 76 if run.lamps>0 or run.station_tool=="dynamo" else 0
	var half := (354.0-lamp_width)/2
	for n in 2:
		var id := "pick" if n==0 else "flag"
		var r := Rect2(20+n*(half+6),634,half,46)
		buttons[id] = r
		tool_socket(r,n,tr("КИРКА") if n==0 else tr("ФЛАГ"),run.flags_mode==(n==1),target==id and not cancelled)
	if lamp_width>0:
		var lamp_box := Rect2(308,634,72,46)
		buttons["lamp"] = lamp_box
		var cap := enamel(lamp_box,Color("#715544"),target=="lamp" and not cancelled)
		equipment(3,Rect2(cap.position+Vector2(2,-2),Vector2(37,45)))
		label(cap.position+Vector2(39,28),"×%d" % run.lamps,15,GOLD,true)
	var fare: int = run.fare()
	var wording := tr("Спуститься · +%d") % fare if fare>0 else tr("Лифт · %d из %d") % [mini(run.board.gems(),target_load),target_load]
	if boss and fare>0:
		wording = tr("Ко второй фазе · +%d") % fare if field==19 else tr("Завершить бой · +%d") % fare
	if boss and run.armour_left()>0:
		wording = tr("Печати · осталось %d") % run.armour_left()
	var lift_box := Rect2(20,690,360,47)
	if run.station_tool=="winch":
		var sent: bool=run.dispatches.has(run.depth)
		var ready := fare>0 and not sent
		var dispatch_text := tr("Груз в сейфе") if sent else (tr("В сейф · %d") % run.ore_value() if ready else tr("Лебёдка"))
		button("dispatch",Rect2(20,690,152,47),dispatch_text,MINT if ready else Color("#4c394b"),INK if ready else CREAM,16)
		lift_box=Rect2(178,690,202,47)
		if fare>0:
			var due: int=run.lift_payment()
			wording=tr("Спуститься · +%d") % due if due>0 else tr("Спуститься")
		button("lift",lift_box,wording,Color("#375653") if fare>0 else Color("#423444"),CREAM if fare>0 else MUTED,15)
	else:
		hoist_panel(lift_box,wording,fare>0,target=="lift" and not cancelled,reel_phase)
	buttons["lift"] = lift_box
	gem(Vector2(28,747),0.42)
	label(Vector2(40,752),tr("В сейфе  %d") % run.bank,13,CREAM,true)
	buttons["info_bank"]=Rect2(14,737,165,19)
	if run.depth>Route.LENGTH:
		label(Vector2(180,752),tr("Глубина %d") % run.depth,13,MUTED,true,200,HORIZONTAL_ALIGNMENT_RIGHT)
		buttons["info_route"]=Rect2(184,737,202,19)
	if run.motion and flying>=0 and fly_age<0.44:
		var t := minf(1,fly_age/0.44)
		var start := tile_pos(flying)+Vector2.ONE*CELL/2
		var p := start.lerp(Vector2(319,118),t*t)
		p.y -= sin(t*PI)*46
		gem(p,1.0-t*0.45)
		for j in 5:
			var dir := Vector2.from_angle(j*TAU/5-0.7)
			draw_circle(start+dir*(5+t*31),maxf(0.1,3*(1-t)),GOLD)
	if journal_page>=0:
		journal()
	elif paused_menu or run.reward_due or run.hearts==0:
		overlay()
	else:
		tip.paint(self)

func rune_name(i: int) -> String:
	var sorted: PackedInt32Array = run.marks.duplicate()
	sorted.sort()
	return ["А","Б","В"][sorted.find(i)]

# Brass rails along the marked row; they turn mint once the row is open.
func rail_tie(i: int) -> void:
	var p := tile_pos(i)
	var done: bool = run.armour_left()==0
	var c: int = run.board.cells[i]
	var tint := MINT if done or c&Board.OPEN else GOLD
	if not c&Board.OPEN:
		draw_rect(Rect2(p+Vector2(2,2),Vector2.ONE*(CELL-4)),Color(tint,0.16))
	for y in [3.0,CELL-4.0]:
		draw_line(p+Vector2(0,y),p+Vector2(CELL,y),INK,4.5)
		draw_line(p+Vector2(0,y),p+Vector2(CELL,y),tint,2.2)
	if i%Board.W==0:
		cut_box(Rect2(p+Vector2(-9,CELL/2-9),Vector2(18,18)),tint,3,1.5)
		motif(p+Vector2(0,CELL/2),1,[-4,-5,4,0,-4,5],INK)

func draw_mark(i: int, mode: String) -> void:
	var p := tile_pos(i)+Vector2(11,10)
	var done := bool(run.board.cells[i]&Board.OPEN)
	var letter := "★"
	if mode=="queen" and not done:
		var c := tile_pos(i)+Vector2.ONE*CELL/2
		draw_arc(c,20,0,TAU,12,GOLD,2.4,true)
		draw_arc(c+Vector2(0,1),16,0,PI,8,Color("#da8f45"),1.4,true)
		letter = "◆"
	if mode=="fuse":
		letter = tr("К")
		done = (run.contacts & (1<<run.marks.find(i)))!=0
	if mode=="wyrm":
		letter = tr(rune_name(i))
		done = run.marks.find(i)<run.notes
	cut_box(Rect2(p-Vector2(9,8),Vector2(18,16)),MINT if done else GOLD,3,1.5)
	label(p+Vector2(-9,5),letter,12,INK,true,18,HORIZONTAL_ALIGNMENT_CENTER)

func journal() -> void:
	buttons.clear()
	draw_rect(Rect2(-600,-600,1600,2000),Color("#211728"))
	var paper := Color("#f8e3b8")
	var chapter_index := floori(journal_page/4.0)
	var ribbon: Color = [GOLD,MINT,Color("#9aceff")][chapter_index]
	cut_box(Rect2(8,28,384,701),Color("#70494c"),10,3)
	cut_box(Rect2(15,35,371,680),Color("#bc947a"),6,2)
	cut_box(Rect2(14,32,368,676),paper,6,2)
	draw_line(Vector2(32,43),Vector2(32,695),Color("#ccac8f"),1.5)
	for y in range(63,680,72):
		draw_rect(Rect2(17,y,10,7),Color("#724f52"))
		draw_line(Vector2(7,y+2),Vector2(22,y+2),Color("#d4a871"),3,true)
	label(Vector2(44,69),tr("ДНЕВНИК ЛАДЫ"),15,Color("#70444c"),true)
	label(Vector2(278,69),tr("ЛИСТ %02d") % (journal_page+1),12,Color("#70444c"),true,84,HORIZONTAL_ALIGNMENT_RIGHT)
	var photo := Rect2(44,89,317,157)
	draw_rect(Rect2(photo.position+Vector2(3,4),photo.size),Color("#a47969"))
	draw_rect(photo.grow(3),INK)
	banner(photo,journal_page*20+1,false)
	for x in [57,324]:
		motif(Vector2(x,89),1,[0,-6,26,-4,25,5,0,3],Color("#edd5a1"))
	motif(Vector2(42,249),1,[0,0,206,-6,200,23,1,25],ribbon,1.8)
	label(Vector2(51,265),tr(Route.ACTS[chapter_index]).to_upper(),13,INK,true)
	label(Vector2(44,309),tr(Route.NAMES[journal_page]),24,INK,true)
	for y in range(343,525,26):
		draw_line(Vector2(43,y),Vector2(360,y),Color("#dfc59e"),1)
	var entry: String = tr(Route.STORY[journal_page])
	var has_ending: bool = journal_page%4==3 and run.trophies & (1<<chapter_index)
	var entry_size := 16 if has_ending else 17
	draw_multiline_string(face,Vector2(44,341),entry,HORIZONTAL_ALIGNMENT_LEFT,313,entry_size,-1,INK)
	if has_ending:
		var ending_y := 354+face.get_multiline_string_size(entry,HORIZONTAL_ALIGNMENT_LEFT,313,entry_size).y
		draw_multiline_string(heavy,Vector2(44,ending_y),tr(Route.ENDINGS[chapter_index]),HORIZONTAL_ALIGNMENT_LEFT,313,15,-1,Color("#6b3b40"))
	var scene: int = run.Comics.JOURNAL_PAGES.find(journal_page)
	if run.can_read(scene):
		button("replay",Rect2(44,554,316,50),tr("Открыть комикс"),Color("#795150"),CREAM)
	if journal_page>0:
		button("previous",Rect2(43,630,49,53),"‹",Color("#99715e"),CREAM,24)
	if journal_page<mini(11,floori((run.deepest-1)/20.0)):
		button("next",Rect2(313,630,49,53),"›",Color("#99715e"),CREAM,24)
	button("close_book",Rect2(99,630,207,53),tr("В шахту"),GOLD,INK,17)

# Restart the staggered entrance whenever a different scene appears.
func intro(key: String) -> void:
	if key!=guardian_seen:
		guardian_seen = key
		intro_age = 0.0 if run.motion else 9.0
		set_process(true)

# Comic speech bubble whose bottom edge sits at bottom_y; the tail points up-right.
func speech(bottom_y: float, line: String, pop: float, x := 14.0, bubble_w := 178.0) -> void:
	if pop<=0:
		return
	var text_h := heavy.get_multiline_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,bubble_w-24,16).y
	var bubble := Rect2(Vector2(x,bottom_y-text_h-22),Vector2(bubble_w,text_h+22))
	draw_set_transform(origin+bubble.get_center()*units,0,Vector2.ONE*units*lerpf(0.6,1.0,pop))
	var local := Rect2(-bubble.size/2,bubble.size)
	cut_box(Rect2(local.position+Vector2(3,4),local.size),Color(INK,0.6),8)
	cut_box(local,CREAM,8,2.5)
	polygon([Vector2(local.end.x-30,local.position.y+3),Vector2(local.end.x+16,local.position.y-22),Vector2(local.end.x-10,local.position.y+3)],CREAM)
	draw_polyline(PackedVector2Array([Vector2(local.end.x-30,local.position.y+1),Vector2(local.end.x+16,local.position.y-22),Vector2(local.end.x-10,local.position.y+1)]),INK,2.5,true)
	draw_multiline_string(heavy,local.position+Vector2(12,25),line,HORIZONTAL_ALIGNMENT_LEFT,bubble_w-24,16,-1,INK)
	draw_set_transform(origin,0,Vector2.ONE*units)

# Two trial pills of a station guardian; done ones mint, the current one gold.
func phase_track(station: int, y: float, victory: bool, first: bool, preview := false) -> void:
	var phases: Array = Route.PHASES[station]
	for k in 2:
		var pill := Rect2(15+k*192,y,178,44)
		var done: bool = not preview and (victory or (k==0 and not first))
		var now: bool = not preview and not victory and ((k==0)==first)
		var fill := MINT if done else (GOLD if now else Color("#2c2133"))
		cut_box(pill,fill,8,2)
		if not done and not now:
			cut_box(pill.grow(-3),Color("#2c2133"),6)
		trial_icon(phases[k],pill.position+Vector2(26,22),0.62)
		var ink := INK if done or now else MUTED
		label(pill.position+Vector2(50,19),tr("Фаза %d") % (k+1),11,ink,true)
		label(pill.position+Vector2(50,37),tr(PHASE_NAMES[phases[k]]),16,ink,true)
		if done:
			draw_polyline(PackedVector2Array([pill.position+Vector2(150,22),pill.position+Vector2(157,30),pill.position+Vector2(168,14)]),INK,3.2,true)
	motif(Vector2(200,y+22),1,[-5,-7,3,0,-5,7],MINT if victory else GOLD)

# Twelve stations on a rail; visited ones mint, the current one gold.
func route_strip(y: float, x0: float, x1: float, station: int, all_done: bool, bg: Color) -> void:
	draw_line(Vector2(x0,y),Vector2(x1,y),Color("#9a7770"),2,true)
	for j in Route.STATIONS:
		var point := Vector2(x0+j*((x1-x0)/11.0),y)
		var visited := all_done or j<station
		var big := j==station and not all_done
		draw_circle(point,5.5 if big else 3.8,INK,true,-1,true)
		draw_circle(point,3.6 if big else 2.2,Color("#448679") if visited else (GOLD if big else bg),true,-1,true)
		if j%4==3:
			draw_circle(point,7.5,Color(INK,0.9),false,1.4,true)

# Six jobs of the station and its guardian at the end of the line.
func job_track(y: float, station: int, done_jobs: int) -> void:
	var x0 := 30.0
	var step := 52.0
	draw_line(Vector2(x0,y),Vector2(x0+step*6,y),Color("#6d5868"),3,true)
	for k in 6:
		var c := Vector2(x0+k*step,y)
		var done := k<done_jobs
		var now := k==done_jobs-1
		var fill := MINT if done else Color("#3a2a40")
		motif(c,1.0 if not now else 1.25,[0,-11,10,-5,10,5,0,11,-10,5,-10,-5],fill,2)
		label(c+Vector2(-10,5),str(k+1),13,INK if done else MUTED,true,20,HORIZONTAL_ALIGNMENT_CENTER)
	var boss := Rect2(Vector2(x0+step*6-4,y-20),Vector2(40,40))
	draw_rect(boss.grow(2),INK)
	guardian_thumb(station,boss)
	if done_jobs<6:
		draw_rect(boss,Color(INK,0.45))

func guardian_thumb(station: int, box: Rect2) -> void:
	var act := floori(station/4.0)
	if station%4!=3:
		var cell := GUARDIANS.get_size()/3.0
		draw_texture_rect_region(GUARDIANS,box,Rect2(Vector2(station%4,act)*cell,cell).grow(-2))
	else:
		var sheet: Texture2D = PANELS[act]
		var h := sheet.get_height()/4.0
		draw_texture_rect_region(sheet,box,Rect2(sheet.get_width()*0.65-h*0.5,h*3+2,h-4,h-4))

# Miniature of the board as it stood, blasts in red.
func minimap(at: Vector2, cell: float) -> void:
	cut_box(Rect2(at-Vector2(5,5),Vector2(Board.W,Board.H)*cell+Vector2(10,10)),Color("#251d2b"),5,1.6)
	for i in Board.N:
		var bits: int = run.board.cells[i]
		var r := Rect2(at+Vector2(i%Board.W,floori(float(i)/Board.W))*cell,Vector2.ONE*(cell-1.5))
		var fill := Color("#4a3a50")
		if bits&Board.OPEN and bits&Board.MINE:
			fill = Color("#ff5a4d")
		elif bits&Board.OPEN and bits&Board.VEIN:
			fill = MINT
		elif bits&Board.OPEN:
			fill = OPEN_TILE if run.board.count(i)>0 else EMPTY_TILE
		elif bits&Board.VEIN:
			fill = Color("#2e7f78")
		elif bits&Board.FLAG:
			fill = Color("#a0485e")
		draw_rect(r,fill)
		if bits&Board.OPEN and bits&Board.MINE:
			draw_circle(r.get_center(),cell*0.22,INK,true,-1,true)

func trackwalker_scene() -> void:
	buttons.clear()
	var retreat: bool = run.trackwalker==Run.Encounter.RETREAT
	intro("trackwalker-%s" % retreat)
	var t := retreat_time if retreat else 0.0
	draw_rect(Rect2(-600,-600,1600,2000),INK)
	var scene_box := Rect2(7,40,386,262)
	draw_rect(scene_box.grow(3),GOLD.darkened(0.35))
	banner(scene_box,run.depth,false,(1.0-appear(0.0))*0.8)
	if run.motion:
		lamplight(scene_box,room_phase,GOLD)
	var recession := smoothstep(0.44,1.0,t)
	var size_px := lerpf(250,86,recession)
	var center := Vector2(250,171).lerp(Vector2(330,150),recession)
	var portrait := Rect2(center-Vector2.ONE*size_px/2,Vector2.ONE*size_px)
	draw_rect(portrait.grow(2),Color(INK,1-recession))
	draw_texture_rect_region(GUARDIANS,portrait,Rect2(Vector2.ZERO,GUARDIANS.get_size()/3.0).grow(-2),Color(Color.WHITE.darkened(recession*0.43),1-recession))
	draw_rect(Rect2(scene_box.position,Vector2(scene_box.size.x,20)),Color(INK,0.55))
	motif(Vector2(7,45),1,[0,0,245,0,232,28,0,28],GOLD,2)
	label(Vector2(19,65),tr("Первый рейс окончен").to_upper(),14,INK,true)
	speech(258,tr("Ой-ой! Ну, ещё увидимся!") if retreat else tr("Стоять! Дальше только по пропуску!"),appear(0.25),14,170)
	var slide := (1.0-appear(0.05))*-320
	var name_text := tr(Route.GUARDIANS[0]).to_upper()
	title_plate(300,slide,name_text,30,Color("#c8454a"))
	label(Vector2(18,340),tr("Станция 1  ·  %s") % tr(Route.NAMES[0]),15,GOLD,true)
	var cards := appear(0.4)
	var lift := (1.0-cards)*24
	if not retreat:
		if cards>0:
			rule_card(Rect2(15,358+lift,370,94),GOLD,tr("Путь перекрыт"),tr("Пластина едва держится"),tr("Ударь киркой по жиле, и медная пластина слетит."))
			motif(Vector2(54,405+lift),1.2,[-22,-13,15,-18,24,1,10,19,-18,13],Color("#c8854f"),3)
		var rock := Rect2(140,476,120,120)
		var glow := 0.5+0.5*sin(room_phase*6.0) if run.motion else 1.0
		draw_circle(rock.get_center(),74,Color(MINT,0.10+0.12*glow),true,-1,true)
		cut_box(rock.grow(4),MINT,12)
		cut_box(rock,Color("#1d6b66"),10,3)
		gem(rock.get_center(),3.0)
		for corner: Vector2 in [rock.position,Vector2(rock.end.x,rock.position.y),rock.end,Vector2(rock.position.x,rock.end.y)]:
			var d: Vector2 = (rock.get_center()-corner).normalized()
			draw_circle(corner-d*(4+6*glow),4,GOLD,true,-1,true)
		buttons["mine_encounter"]=rock
		label(Vector2(25,630),tr("Коснись жилы"),18,MINT,true,350,HORIZONTAL_ALIGNMENT_CENTER)
	else:
		if cards>0:
			rule_card(Rect2(15,358+lift,370,94),MINT,tr("Пластина слетела!"),tr("Обходчик отступил"),tr("Он вернётся на 19-м поле. Бой пройдёт в две фазы."))
			trial_icon("crab",Vector2(54,405+lift),1.15)
			label(Vector2(18,478+lift),tr("Впереди на 19-м поле").to_upper(),11,MUTED,true)
			phase_track(0,488+lift,false,true,true)
		if t<0.31:
			gem(Vector2(200,560).lerp(Vector2(250,200),t/0.31),2.6-t*3)
		elif t<0.60:
			ore_burst(Vector2(250,200),t-0.31,GOLD,true)
		button("leave_encounter",Rect2(19,645,362,59),tr("К находкам"),MINT,INK,18)
	var flight := clampf((t-0.31)/0.67,0,1)
	if retreat and flight<1:
		var plate_pos := Vector2(250,200).lerp(Vector2(200,560),flight)
		plate_pos.y-=sin(flight*PI)*80
		draw_set_transform(origin+plate_pos*units,flight*4.2,Vector2.ONE*units*lerpf(1,1.8,flight))
		motif(Vector2.ZERO,1,[-22,-13,15,-18,24,1,10,19,-18,13],Color("#c8854f"),3)
		for rivet in [Vector2(-15,-6),Vector2(13,-8),Vector2(7,11)]:
			draw_circle(rivet,2.7,GOLD)
		draw_set_transform(origin,0,Vector2.ONE*units)

const TAUNTS = [
	"Путевой лист предъявим? Нет? Тогда назад!",
	"Красный! Красный! Всем стоять!",
	"Кто не толкает, того толкают.",
	"Щёлк-щёлк. Молоток теперь мой.",
	"Адресат выбыл. Посылки не принимаем!",
	"Переправа платная. Плати самоцветами.",
	"Бе-е-е! Это мой гриб!",
	"Тише. Мои детки спят.",
	"Снег сам себя не разнесёт.",
	"Ты сбиваешь мне ритм!",
	"Лёд режу. И тебя разрежу.",
	"Кто меня разбудит, услышит последний звон."
]
const PHASE_NAMES = {"crab":"Броня","queen":"Коконы","wyrm":"Мелодия","fuse":"Клеммы","rail":"Пути","collapse":"Свод"}

# Small trial emblem for a guardian phase.
func trial_icon(mode: String, c: Vector2, s: float) -> void:
	match mode:
		"crab":
			gem(c+Vector2(-4,3)*s,1.05*s)
			motif(c+Vector2(9,-8)*s,s*0.55,[-22,-13,15,-18,24,1,10,19,-18,13],Color("#c8854f"),2)
		"queen":
			gem(c,1.0*s)
			draw_arc(c,19*s,0,TAU,20,GOLD,2.6*s,true)
		"rail":
			for y in [-8,8]:
				draw_line(c+Vector2(-20,y)*s,c+Vector2(20,y)*s,INK,5*s)
				draw_line(c+Vector2(-20,y)*s,c+Vector2(20,y)*s,GOLD,2.6*s)
			for x in [-14,0,14]:
				draw_line(c+Vector2(x,-12)*s,c+Vector2(x,12)*s,Color("#a0674a"),3.2*s)
		"collapse":
			motif(c,s,[-20,-6,-10,-14,0,-9,10,-15,20,-6,20,-1,-20,-1],Color("#a0674a"),2)
			for k in 3:
				motif(c+Vector2(-12+k*12,6+k%2*5)*s,s*0.5,[-7,-6,6,-7,8,5,-6,7],Color("#c8854f"),2)
		"wyrm":
			for k in 3:
				var box := Rect2(c+Vector2(-21+k*14,-9+(k%2)*6)*s,Vector2(14,16)*s)
				cut_box(box,GOLD,3,1.2)
				label(box.position+Vector2(0,12*s),tr(["А","Б","В"][k]),roundi(11*s),INK,true,box.size.x,HORIZONTAL_ALIGNMENT_CENTER)
		_:
			cut_box(Rect2(c-Vector2(14,14)*s,Vector2(28,28)*s),GOLD,5,1.6)
			label(c+Vector2(-14,7)*s,tr("К"),roundi(19*s),INK,true,28*s,HORIZONTAL_ALIGNMENT_CENTER)

# Staggered entrance of the encounter screen; 0 before the delay, 1 when settled.
func appear(delay: float) -> float:
	return ease(clampf((intro_age-delay)/0.35,0,1),0.35)

func rule_card(box: Rect2, accent: Color, caption: String, heading: String, body: String) -> void:
	cut_box(Rect2(box.position+Vector2(3,4),box.size),Color("#120b17"),7)
	cut_box(box,Color("#3a2a40"),7,2)
	draw_line(box.position+Vector2(4,4),Vector2(box.end.x-4,box.position.y+4),Color(accent,0.55),1.5,true)
	cut_box(Rect2(box.position+Vector2(8,8),Vector2(62,box.size.y-16)),Color("#251a2b"),6)
	label(box.position+Vector2(82,22),caption.to_upper(),11,accent,true)
	label(box.position+Vector2(82,45),heading,18,CREAM,true)
	draw_multiline_string(face,box.position+Vector2(82,66),body,HORIZONTAL_ALIGNMENT_LEFT,box.size.x-92,14,2,MUTED)

func guardian_scene() -> void:
	buttons.clear()
	var station := Route.index(run.depth)
	var victory: bool = run.reward_due
	var first := Route.local_field(run.depth)==19
	var accent := MINT if victory else GOLD
	intro("%d-%s" % [run.depth,victory])
	draw_rect(Rect2(-600,-600,1600,2000),INK)
	var scene_box := Rect2(7,40,386,262)
	var punch := 1.0-appear(0.0)
	draw_rect(scene_box.grow(3),accent.darkened(0.35))
	banner(scene_box,run.depth,false,punch*0.8,true)
	if run.motion:
		lamplight(scene_box,room_phase,accent)
	# Black vignette bars frame the encounter like a comic splash panel.
	draw_rect(Rect2(scene_box.position,Vector2(scene_box.size.x,20)),Color(INK,0.55))
	var tag := tr("Хранитель побеждён") if victory else (tr("Встреча с хранителем") if first else tr("Первая фаза пройдена"))
	motif(Vector2(7,45),1,[0,0,245,0,232,28,0,28],accent,2)
	label(Vector2(19,65),tag.to_upper(),14,INK,true)

	# Speech bubble: the guardian taunts, retreats or concedes.
	var line := tr(TAUNTS[station])
	if victory:
		line = tr("Ладно-ладно… Проходи.")
	elif not first:
		line = tr("Ах так? Ну держись!")
	speech(258,line,appear(0.25))

	var slide := (1.0-appear(0.05))*-320
	var name_text := tr(Route.GUARDIANS[station]).to_upper()
	var fs := mini(32,floori(355.0*24 / DISPLAY.get_string_size(name_text,HORIZONTAL_ALIGNMENT_LEFT,-1,24).x))
	title_plate(300,slide,name_text,fs,Color("#c8454a"))
	label(Vector2(18,340),tr("Станция %d  ·  %s") % [station+1,tr(Route.NAMES[station])],15,accent,true)

	phase_track(station,354,victory,first)

	var mode: String = run.mode()
	var cards := appear(0.4)
	var lift := (1.0-cards)*24
	if cards>0:
		var top := 410.0+lift
		if victory:
			rule_card(Rect2(15,top,370,94),MINT,tr("Добыча"),tr("+%d за победу") % run.premium(),tr("Чем меньше ударов пропущено, тем выше премия."))
			gem(Vector2(54,top+47),1.3)
			var offer: Array = run.rewards()
			if offer[0] in Run.CREW:
				rule_card(Rect2(15,top+104,370,94),MINT,tr("Впереди"),tr("Пропавшая смена"),tr("За хранителем прячутся двое из бригады."))
				crew_portrait(Run.CREW.find(offer[0]),Rect2(23,top+113,62,64))
			else:
				rule_card(Rect2(15,top+104,370,94),MINT,tr("Впереди"),tr("Находка"),tr("Выбери награду перед следующей станцией."))
				equipment(3,Rect2(25,top+121,58,60))
		else:
			var goal: Array = {
				"crab":[tr("Сбей 4 пластины"),tr("Каждый самоцвет сбивает одну. Лифту нужно 4 жилы.")],
				"queen":[tr("Вскрой 2 кокона"),tr("Коконы — жилы в золотом кольце. Лифту нужно 3 жилы.")],
				"wyrm":[tr("Сыграй мелодию"),tr("Коснись букв в порядке мелодии и добудь 3 жилы.")],
				"fuse":[tr("Обезвредь 2 клеммы"),tr("Отметь мины вокруг клеммы флагами и нажми на её цифру.")],
				"rail":[tr("Проложи путь"),tr("Открой все безопасные плиты ряда с рельсами и добудь 3 жилы.")],
				"collapse":[tr("Успей до обвала"),tr("Добудь 3 жилы, уложившись в запас ударов. Флаги бесплатны.")]
			}[mode]
			rule_card(Rect2(15,top,370,94),GOLD,tr("Цель"),goal[0],goal[1])
			trial_icon(mode,Vector2(54,top+47),1.15)
			var act := Route.act(run.depth)
			var how: String = [tr("Завал на две плиты. Не уберёшь до нового удара — минус сердце."),tr("Мох на две цифры. Не уберёшь до нового удара — минус сердце."),tr("Лёд на плиту и цифру. Не уберёшь до нового удара — минус сердце.")][act]
			if mode=="collapse":
				rule_card(Rect2(15,top+104,370,94),Color("#ff8a7a"),tr("Свод"),tr("Запас: %d ударов") % run.budget,tr("Сверх запаса каждые %d ударов — минус сердце.") % run.COLLAPSE_STEP)
			else:
				rule_card(Rect2(15,top+104,370,94),Color("#ff8a7a"),tr("Натиск"),tr("Удар каждые %d") % run.strike_rate(),how)
			hazard([0,1,2][act],Rect2(25,top+121,58,60))
	var next := ""
	if victory:
		next = tr("В дневнике появилась новая глава.") if run.comic_id>=0 else ""
	elif first and run.depth==19 and run.trackwalker==Run.Encounter.COMPLETE:
		next = tr("У подъёмника знакомая фуражка. Обходчик вернулся.")
	if next!="":
		draw_multiline_string(face,Vector2(25,612),next,HORIZONTAL_ALIGNMENT_CENTER,350,15,-1,CREAM)
	var action := tr("Начать бой") if first else tr("Продолжить бой")
	if victory:
		action = tr("Читать дальше") if run.comic_id>=0 else tr("К находкам")
	button("guardian_continue",Rect2(19,645,362,59),action,accent,INK,18)

const ROMAN = ["I","II","III"]

# Title card at the first field of every station after the first.
func station_scene() -> void:
	buttons.clear()
	var station := Route.index(run.depth)
	var act := Route.act(run.depth)
	intro("arrival-%d" % run.depth)
	draw_rect(Rect2(-600,-600,1600,2000),INK)
	var scene_box := Rect2(7,40,386,236)
	draw_rect(scene_box.grow(3),GOLD.darkened(0.35))
	banner(scene_box,run.depth,false,(1.0-appear(0.0))*0.6)
	if run.motion:
		lamplight(scene_box,room_phase,GOLD)
	draw_rect(Rect2(scene_box.position,Vector2(scene_box.size.x,20)),Color(INK,0.55))
	motif(Vector2(7,45),1,[0,0,205,0,192,28,0,28],GOLD,2)
	label(Vector2(19,65),(tr("Станция %d из %d") % [station+1,Route.STATIONS]).to_upper(),14,INK,true)
	var slide := (1.0-appear(0.05))*-320
	var name_text := tr(Route.NAMES[station]).to_upper()
	var fs := mini(30,floori(355.0*24/DISPLAY.get_string_size(name_text,HORIZONTAL_ALIGNMENT_LEFT,-1,24).x))
	title_plate(274,slide,name_text,fs,GOLD)
	label(Vector2(18,316),tr("Акт %s  ·  %s") % [ROMAN[act],tr(Route.ACTS[act])],15,GOLD,true)
	route_strip(338,24,376,station,false,Color("#6d5868"))
	if run.crew!=0:
		var k := 0
		for who in Run.CREW.size():
			if run.crew&(1<<who):
				var slot := Rect2(352-k*28,298,26,26)
				cut_box(slot,Color("#342737"),4,1.2)
				crew_portrait(who,slot.grow(-1))
				k+=1
	var cards := appear(0.3)
	var lift := (1.0-cards)*24
	if cards>0:
		var paper := Rect2(15,354+lift,370,106)
		cut_box(Rect2(paper.position+Vector2(3,4),paper.size),Color("#120b17"),7)
		cut_box(paper,Color("#f8e3b8"),7,2)
		label(paper.position+Vector2(16,22),tr("ДНЕВНИК ЛАДЫ"),12,Color("#70444c"),true)
		draw_multiline_string(face,paper.position+Vector2(16,44),tr(Route.STORY[station]),HORIZONTAL_ALIGNMENT_LEFT,338,14,4,INK)
	var info := appear(0.45)
	if info>0:
		var y := 468.0+(1.0-info)*24
		var feature: Array = [
			[tr("Самородки"),tr("Под камнями спрятано золото: +%d за каждый открытый самородок.") % run.NUGGET_VALUE],
			[tr("Споры"),tr("Каждые 8 ударов мох затягивает цифру. Сними до новой волны: +%d, иначе мох разрастётся.") % run.SPORE_VALUE],
			[tr("Вечная мерзлота"),tr("Часть плит вмёрзла: первый удар колет лёд, второй открывает плиту.")]
		][act]
		var lesson: bool = station==5 and run.depth<=Route.LENGTH
		if lesson:
			rule_card(Rect2(15,y,370,100),MINT,tr("Новое в шахте"),tr("Парные подсказки"),tr("Одной цифры бывает мало: сравнивай две соседние."))
			for k in 2:
				var chip := Rect2(27+k*20,y+26+k*18,32,32)
				cut_box(chip,OPEN_TILE,4,1.5)
				draw_string(DISPLAY,chip.position+Vector2(0,24),str(k+1),HORIZONTAL_ALIGNMENT_CENTER,32,20,Color(DIGITS[k+1]))
		else:
			rule_card(Rect2(15,y,370,100),[GOLD,Color("#d7e87a"),Color("#9fdcff")][act],tr("Особенность акта"),feature[0],feature[1])
		if lesson:
			pass
		elif act==0:
			nugget(Vector2(54,y+50),3.0)
		else:
			hazard(act,Rect2(25,y+20,58,60))
	var shop := appear(0.55)
	if true:
		var y := 582.0+(1.0-shop)*24
		label(Vector2(18,y+6),tr("ЛАВКА СНАБЖЕНЦА"),12,GOLD,true)
		label(Vector2(180,y+6),tr("в сейфе %d") % run.bank,12,MUTED,true,202,HORIZONTAL_ALIGNMENT_RIGHT)
		var items := ["lamp","helmet","patch"]
		for k in 3:
			var item: String = items[k]
			var r := Rect2(15+k*125,y+14,120,54)
			var ok: bool = run.can_buy(item)
			var sold: bool = item in run.bought
			buttons["buy_"+item]=r
			var cap := enamel(r,Color("#604352") if ok else Color("#3a2a40"),target=="buy_"+item and not cancelled)
			var icon := Rect2(cap.position+Vector2(6,6),Vector2(36,38))
			match item:
				"lamp": equipment(3,icon)
				"helmet": hazard(3,icon)
				_: heart(icon.get_center(),1.2,true)
			var title: String = {"lamp":tr("Фонарь"),"helmet":tr("Каска"),"patch":tr("Аптечка")}[item]
			label(cap.position+Vector2(46,20),title,12,CREAM if ok else MUTED,true)
			if not sold:
				gem(cap.position+Vector2(54,36),0.45)
			label(cap.position+Vector2(62,41),tr("куплено") if sold else str(run.price(item)),12 if sold else 14,MINT if sold else (GOLD if ok else MUTED),true)
	button("arrival_go",Rect2(19,664,362,54),tr("В путь"),GOLD,INK,18)

func reward_scene() -> void:
	var station := Route.index(run.depth)
	var field := Route.local_field(run.depth)
	var tools: bool = run.offers_station_tool()
	var meeting: bool = run.rewards()[0] in Run.CREW
	intro("reward-%d" % run.depth)
	draw_rect(Rect2(-600,-600,1600,2000),Color("#201826"))
	var room := preload("res://art/station_rooms.png")
	var frame := Rect2(9,24,382,170)
	var h := room.get_height()*0.5
	var w := (h-6)*frame.size.aspect()
	draw_rect(frame.grow(3),Color("#98706a"))
	draw_texture_rect_region(room,frame,Rect2((room.get_width()-w)/2,h+3+(h-6-w/frame.size.aspect())*0.5,w,w/frame.size.aspect()))
	if run.motion:
		lamplight(frame,room_phase,MINT)
	var title := tr("Снаряжение") if tools else (tr("Бригада") if meeting else tr("Находки"))
	motif(Vector2(8,190),1,[0,-26,264,-33,246,13,0,18],INK)
	headline(Vector2(19,190),title.to_upper(),27,CREAM)
	label(Vector2(278,186),tr("Станция %d") % (station+1),13,MUTED,true,100,HORIZONTAL_ALIGNMENT_RIGHT)
	var y := 222.0
	if field<=18:
		label(Vector2(18,y+4),tr("Рейс %d из 6 · %s") % [ceili(field/3.0),tr(Route.JOB_NAMES.get(run.mode(),""))],13,MINT,true)
		job_track(y+30,station,ceili(field/3.0))
		# Haul ticket for the finished job.
		var ticket := Rect2(15,y+58,370,58)
		cut_box(ticket,Color("#ffeac4"),7,2)
		var log: Dictionary = run.job_log
		var cells := [[tr("Самоцветы"),str(int(log.gems))],[tr("Премии"),"+%d" % int(log.bonus)],[tr("Ранения"),tr("нет") if not log.hurt else tr("были")]]
		for k in 3:
			var x := ticket.position.x+14+k*123
			label(Vector2(x,ticket.position.y+21),cells[k][0],11,Color("#74464e"),true)
			label(Vector2(x,ticket.position.y+46),cells[k][1],21,INK if k<2 else (Color("#2f8a63") if not log.hurt else Color("#c8453a")),true)
			if k>0:
				draw_line(Vector2(x-12,ticket.position.y+10),Vector2(x-12,ticket.end.y-10),Color("#d7b896"),1.2)
		var quip := tr("Ни царапины! Так держать.") if not log.hurt else tr("Ох… Надо смотреть под ноги.")
		if int(log.bonus)>=150 and not log.hurt:
			quip = tr("Диспетчер будет доволен!")
		if field==3:
			quip = tr("Рейс — три поля с одним заданием. После шестого ждёт хранитель.")
		elif field==18:
			quip = tr("Все шесть рейсов пройдены. Дальше — хранитель.")
		if tools:
			quip = tr("Выбери инструмент до конца станции. Он пригодится и в бою.")
		label(Vector2(18,y+138),tr("Лада:"),13,GOLD,true)
		draw_multiline_string(face,Vector2(68,y+138),quip,HORIZONTAL_ALIGNMENT_LEFT,315,14,2,MUTED)
		y += 170
	else:
		var note := tr("Хранитель отступил. Выбери награду.")
		if Route.chapter_end(run.depth):
			note = tr(Route.ENDINGS[chapter])
		elif meeting:
			note = tr("За хранителем прятались двое из пропавшей смены. В вагонетке одно место. Кто пойдёт с Ладой?")
		phase_track(station,y,true,false)
		draw_multiline_string(face,Vector2(18,y+70),note,HORIZONTAL_ALIGNMENT_LEFT,364,15,4,MUTED)
		y += 150
	var cards := appear(0.25)
	var lift := (1.0-cards)*24
	var card_h := 112.0 if tools else 100.0
	for item in run.rewards():
		var r := Rect2(18,y+lift,364,card_h)
		buttons[item]=r
		var cap := enamel(r,Color("#604352"),target==item and not cancelled)
		var pos := cap.position
		cut_box(Rect2(pos+Vector2(13,14),Vector2(62,66)),Color("#342737"),7,2)
		var item_name: String
		var desc: String
		match item:
			"dynamo":
				item_name=tr("Динамо-фонарь")
				desc=tr("Спустись без ранений, чтобы получить заряд фонаря.")
				equipment(3,Rect2(pos+Vector2(16,16),Vector2(57,62)))
			"winch":
				item_name=tr("Грузовая лебёдка")
				desc=tr("Отправь груз в сейф и продолжай копать. Очки останутся даже при поражении.")
				equipment(2,Rect2(pos+Vector2(16,16),Vector2(57,62)))
			"lamp":
				item_name=tr("Фонарь")
				desc=tr("Подсветит безопасную плиту, сначала у жилы «?».")
				equipment(3,Rect2(pos+Vector2(16,16),Vector2(57,62)))
			"patch":
				item_name=tr("Аптечка")
				desc=tr("Вернёт одно сердце.")
				heart(pos+Vector2(44,47),2.1,true)
			"helmet":
				item_name=tr("Каска")
				desc=tr("Выдержит один взрыв без потери сердца.")
				hazard(3,Rect2(pos+Vector2(14,15),Vector2(60,64)))
			"blaster","geologist","storekeeper","driver","medic","signalman":
				var who: int = Run.CREW.find(item)
				item_name=tr(CREW_NAMES[who])
				desc=tr(CREW_PERKS[who])
				crew_portrait(who,Rect2(pos+Vector2(13,14),Vector2(62,66)))
			_:
				item_name=tr("Резец")
				desc=tr("Три этажа подряд четвёртая жила даст 120 очков.")
				equipment(0,Rect2(pos+Vector2(17,17),Vector2(55,59)))
		label(pos+Vector2(88,34),item_name,21 if heavy.get_string_size(item_name,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x<=245 else 17,MINT,true)
		draw_multiline_string(face,pos+Vector2(88,58),desc,HORIZONTAL_ALIGNMENT_LEFT,248,15,-1,CREAM)
		motif(pos+Vector2(342,card_h*0.45),1,[-4,-7,4,0,-4,7],MINT)
		y += card_h+12

func expedition_report(victory: bool) -> void:
	if victory:
		finale_scene()
		return
	intro("report-%d" % run.depth)
	var paper := Color("#ffeac4")
	var plum := Color("#322232")
	draw_rect(Rect2(-600,-600,1600,2000),INK)
	var scene_box := Rect2(4,8,392,190)
	draw_rect(scene_box.grow(2),Color("#8d6670"))
	var camp = preload("res://art/debrief.png")
	var w := camp.get_height()*scene_box.size.aspect()
	draw_texture_rect_region(camp,scene_box,Rect2(camp.get_width()-w,0,w,camp.get_height()))
	if run.motion:
		lamplight(scene_box,room_phase,GOLD)
	var station := Route.index(run.depth)
	motif(Vector2(4,17),1,[0,0,119,0,109,26,0,26],GOLD,2)
	label(Vector2(16,35),tr("ДЕПО"),13,INK,true)
	var slide := (1.0-appear(0.05))*-320
	motif(Vector2(3+slide,196),1,[0,-26,337,-38,324,9,0,18],INK)
	headline(Vector2(16+slide,197),tr("РЕЙС ОКОНЧЕН"),25,paper)
	var outcome := tr("Сердца закончились. Лада вернулась в депо.")
	if Route.is_boss(run.mode()):
		outcome = tr("Хранитель устоял. Бой можно начать заново.")
	label(Vector2(18,232),outcome,15,CREAM)
	var lift := (1.0-appear(0.25))*24
	var ticket := Rect2(12,248+lift,374,300)
	cut_box(Rect2(ticket.position+Vector2(3,5),ticket.size),Color("#774d52"),8)
	cut_box(ticket,paper,8,2)
	var top := ticket.position.y
	label(Vector2(26,top+24),tr("СТАНЦИЯ %d ИЗ %d") % [station+1,Route.STATIONS],12,Color("#74464e"),true)
	label(Vector2(26,top+51),tr(Route.NAMES[station]),22,INK,true)
	label(Vector2(216,top+48),tr("Поле %d") % run.depth,16,Color("#61424a"),true,151,HORIZONTAL_ALIGNMENT_RIGHT)
	route_strip(top+72,31,367,station,false,paper)
	draw_dashed_line(Vector2(24,top+92),Vector2(373,top+92),Color("#aa8474"),1.4,5,true,true)
	for x in [12,386]:
		draw_circle(Vector2(x,top+92),6,INK,true,-1,true)
	label(Vector2(26,top+117),tr("Здесь всё и случилось"),12,Color("#74464e"),true)
	minimap(Vector2(30,top+131),17.5)
	var goal := 4 if run.mode() in ["freight","crab"] else 3
	var missing := maxi(0,goal-run.board.gems())
	var right := 178.0
	label(Vector2(right,top+122),tr("До лифта"),13,Color("#61424a"),true)
	gem(Vector2(right+14,top+152),0.95)
	label(Vector2(right+34,top+162),(tr("не хватило %d") % missing) if missing>0 else tr("груз был готов"),18,INK,true)
	draw_line(Vector2(right,top+180),Vector2(370,top+180),Color("#d7b896"),1.2)
	label(Vector2(right,top+202),tr("Очки в сейфе"),13,Color("#61424a"),true)
	label(Vector2(right,top+230),str(run.bank),24,INK,true)
	draw_line(Vector2(right,top+244),Vector2(370,top+244),Color("#d7b896"),1.2)
	var elapsed: int = run.elapsed_seconds
	var duration := tr("%d ч %02d мин") % [floori(elapsed/3600.0),floori(elapsed/60.0)%60] if elapsed>=3600 else tr("%d мин %02d с") % [floori(elapsed/60.0),elapsed%60]
	label(Vector2(right,top+266),tr("Время в шахте"),13,Color("#61424a"),true)
	label(Vector2(right,top+288),duration,16,INK,true)
	var note := tr("У Лады снова будет три сердца.")
	if run.bank!=run.retry_balance():
		note = tr("После возврата в сейфе будет %d.") % run.retry_balance()
	draw_multiline_string(face,Vector2(22,580),note,HORIZONTAL_ALIGNMENT_CENTER,356,15,-1,CREAM)
	if run.can_undo():
		button("undo",Rect2(17,598,366,57),tr("↶  Отменить взрыв"),MINT,INK,19)
		if run.daily_run:
			button("daily_quit",Rect2(86,668,228,45),tr("Завершить поле дня"),plum,CREAM,15)
		else:
			button("retry",Rect2(17,668,180,45),tr("С поля %d") % run.checkpoint.depth,GOLD,INK,15)
			button("restart",Rect2(203,668,180,45),tr("Новая экспедиция"),plum,CREAM,14)
	elif run.daily_run:
		button("daily_quit",Rect2(17,598,366,57),tr("Завершить поле дня"),GOLD,INK,19)
	else:
		button("retry",Rect2(17,598,366,57),tr("Продолжить с поля %d") % run.checkpoint.depth,GOLD,INK,19)
		motif(Vector2(359,623),1,[-5,-6,0,-6,6,0,0,6,-5,6,1,0],INK)
		button("restart",Rect2(86,668,228,45),tr("Новая экспедиция"),plum,CREAM,15)

func finale_scene() -> void:
	intro("finale")
	var paper := Color("#ffeac4")
	draw_rect(Rect2(-600,-600,1600,2000),INK)
	var scene_box := Rect2(4,8,392,214)
	draw_rect(scene_box.grow(2),MINT.darkened(0.3))
	var finale = preload("res://art/comics/bell.png")
	var h := finale.get_height()*0.33
	var w := h*scene_box.size.aspect()
	draw_texture_rect_region(finale,scene_box,Rect2((finale.get_width()-w)*0.43,finale.get_height()-h,w,h))
	if run.motion:
		lamplight(scene_box,room_phase,MINT)
	motif(Vector2(4,17),1,[0,0,150,0,140,26,0,26],MINT,2)
	label(Vector2(16,35),tr("ПОВЕРХНОСТЬ"),13,INK,true)
	var slide := (1.0-appear(0.05))*-320
	motif(Vector2(3+slide,222),1,[0,-26,337,-38,324,9,0,18],INK)
	headline(Vector2(16+slide,223),tr("СМЕНА ДОМА!"),25,paper)
	label(Vector2(18,256),tr("Вся бригада вернулась на поверхность."),15,CREAM)
	var a := appear(0.2)
	if a>0:
		var y := 270.0+(1.0-a)*24
		cut_box(Rect2(12,y,376,102),Color("#3a2a40"),7,2)
		label(Vector2(26,y+22),tr("БРИГАДА"),12,MINT,true)
		for who in Run.CREW.size():
			var slot := Rect2(24+who*59,y+32,54,58)
			cut_box(slot,Color("#251a2b"),6,1.5)
			if run.crew&(1<<who):
				crew_portrait(who,slot.grow(-2))
			else:
				label(slot.position+Vector2(0,38),"?",22,Color("#6d5868"),true,54,HORIZONTAL_ALIGNMENT_CENTER)
	var b := appear(0.35)
	if b>0:
		var y := 382.0+(1.0-b)*24
		cut_box(Rect2(12,y,376,124),Color("#3a2a40"),7,2)
		label(Vector2(26,y+22),tr("ХРАНИТЕЛИ ПОБЕЖДЕНЫ"),12,MINT,true)
		for k in Route.STATIONS:
			var thumb := Rect2(24+(k%6)*59,y+32+floori(k/6.0)*45,54,41)
			draw_rect(thumb.grow(1.5),INK)
			var square := Rect2(thumb.position+Vector2(6,0),Vector2(41,41))
			guardian_thumb(k,square)
			draw_polyline(PackedVector2Array([thumb.end-Vector2(14,12),thumb.end-Vector2(9,6),thumb.end-Vector2(1,18)]),MINT,3,true)
	var c := appear(0.5)
	if c>0:
		var y := 516.0+(1.0-c)*24
		var ticket := Rect2(12,y,376,70)
		cut_box(ticket,paper,8,2)
		var elapsed: int = run.elapsed_seconds
		var duration := tr("%d ч %02d мин") % [floori(elapsed/3600.0),floori(elapsed/60.0)%60] if elapsed>=3600 else tr("%d мин %02d с") % [floori(elapsed/60.0),elapsed%60]
		var cells := [[tr("Очки в сейфе"),str(run.bank)],[tr("Личный рекорд"),str(run.best)],[tr("Время в шахте"),duration]]
		for k in 3:
			var x := 26+k*124
			label(Vector2(x,y+24),cells[k][0],11,Color("#74464e"),true)
			label(Vector2(x,y+52),cells[k][1],19 if k<2 else 15,INK,true)
			if k>0:
				draw_line(Vector2(x-12,y+12),Vector2(x-12,y+60),Color("#d7b896"),1.2)
	draw_multiline_string(face,Vector2(22,612),tr("За старой станцией рельсы уходят глубже."),HORIZONTAL_ALIGNMENT_CENTER,356,15,-1,CREAM)
	button("claim_final",Rect2(17,630,366,57),tr("Забрать находку"),MINT,INK,19)

func overlay() -> void:
	buttons.clear()
	if run.hearts==0 or run.show_final_report():
		expedition_report(run.show_final_report())
		return
	if run.reward_due:
		reward_scene()
		return
	draw_rect(Rect2(-600,-600,1600,2000),Color("#201826"))
	var room := preload("res://art/station_rooms.png")
	var frame := Rect2(9,24,382,172)
	var h := room.get_height()*0.5
	var w := (h-6)*frame.size.aspect()
	var src_h := w/frame.size.aspect()
	draw_rect(frame.grow(3),Color("#98706a"))
	draw_texture_rect_region(room,frame,Rect2((room.get_width()-w)/2,3+(h-6-src_h)*0.5,w,src_h))
	if run.motion:
		lamplight(frame,room_phase,GOLD)
	var accent := GOLD
	motif(Vector2(8,192),1,[0,-26,264,-33,246,13,0,18],INK)
	headline(Vector2(19,192),tr("Передышка").to_upper(),27,CREAM)
	var station := Route.index(run.depth)
	label(Vector2(21,226),tr("Станция %d  ·  %s") % [station+1,tr(Route.NAMES[station])],16,CREAM,true)
	var y := 240
	for pair in [["sound",tr("Звук"),run.sound],["music",tr("Музыка"),run.music],["rumble",tr("Вибрация"),run.rumble],["motion",tr("Анимации"),run.motion]]:
		var r := Rect2(18,y,364,46)
		buttons[pair[0]]=r
		var cap := enamel(r,Color("#4c394b"),target==pair[0] and not cancelled)
		var p := cap.position
		var on: bool = pair[2]
		label(p+Vector2(21,28),pair[1],17,CREAM,true)
		label(p+Vector2(206,27),tr("Вкл") if on else tr("Выкл"),13,accent if on else MUTED,true,55,HORIZONTAL_ALIGNMENT_RIGHT)
		var track := Rect2(p+Vector2(277,8),Vector2(60,26))
		cut_box(track,Color("#c88e4e") if on else Color("#675565"),8,2)
		var knob := Vector2(track.end.x-14 if on else track.position.x+14,track.get_center().y)
		draw_circle(knob,9,CREAM if on else MUTED,true,-1,true)
		draw_line(knob-Vector2(0,4),knob+Vector2(0,4),Color("#7e5a56"),2,true)
		y+=50
	label(Vector2(21,472),tr("Бригада"),15,CREAM,true)
	for k in Run.CREW.size():
		var slot := Rect2(124+k*43,448,39,39)
		cut_box(slot,Color("#342737"),5,1.5)
		var crew_bits: int = (main_run if main_run!=null else run).crew
		if crew_bits & (1<<k):
			crew_portrait(k,slot.grow(-1))
			buttons["crew_%d" % k]=slot
		else:
			label(slot.position+Vector2(0,27),"?",16,Color("#6d5868"),true,40,HORIZONTAL_ALIGNMENT_CENTER)
	label(Vector2(21,528),tr("Язык"),17,CREAM,true)
	button("lang_ru",Rect2(131,498,123,46),"Русский",accent if run.language=="ru" else Color("#4c394b"),INK if run.language=="ru" else CREAM)
	button("lang_en",Rect2(259,498,123,46),"English",accent if run.language=="en" else Color("#4c394b"),INK if run.language=="en" else CREAM)
	var records: Dictionary = (main_run if main_run!=null else run).daily
	var today := Time.get_date_string_from_system()
	var daily_text := tr("Поле дня")
	if run.daily_run:
		daily_text = tr("Покинуть поле дня")
	elif records.date==today:
		daily_text = tr("Поле дня · рекорд %d") % int(records.best)
	button("daily",Rect2(18,556,364,50),daily_text,MINT if not run.daily_run else Color("#4c394b"),INK if not run.daily_run else CREAM,16)
	if int(records.streak)>1 and not run.daily_run:
		label(Vector2(18,624),tr("Серия: %d дн. подряд") % int(records.streak),12,MINT,true,364,HORIZONTAL_ALIGNMENT_CENTER)
	button("resume",Rect2(18,636,364,58),tr("Вернуться в шахту"),accent,INK,19)

const DAILY_DEPTHS = [26,107,188]

func update_music() -> void:
	var key := ""
	if run.music and foreground and ResourceLoader.exists("res://audio/music_copper.wav"):
		key = ["copper","spore","ice"][Route.act(run.depth)]
		if run.guardian_pending or Route.is_boss(run.mode()):
			key = "boss"
	if key==music_key:
		return
	music_key = key
	if key=="":
		music_player.stop()
		return
	music_player.stream = load("res://audio/music_%s.wav" % key)
	music_player.play()

# One shared board per calendar day, played outside the expedition.
func start_daily() -> void:
	main_run = run
	var d = Run.new()
	var today := Time.get_date_string_from_system()
	d.restart(hash("daily-"+today))
	d.close_comic()
	d.intro_read = true
	d.tutorial = 3
	for key in ["language","sound","music","rumble","motion"]:
		d.set(key,main_run.get(key))
	d.daily_run = true
	d.depth = DAILY_DEPTHS[posmod(hash(today),3)]
	d.begin_floor()
	d.arrival = false
	d.guardian_pending = false
	run = d
	paused_menu = false
	message(tr("Поле дня: один заход, лучший груз в зачёт."))

func finish_daily(score: int, delivered: bool) -> void:
	if main_run==null:
		return
	var records: Dictionary = main_run.daily
	var today := Time.get_date_string_from_system()
	var yesterday := Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system())-86400)
	if records.date!=today:
		records.streak = int(records.streak)+1 if records.date==yesterday else 1
		records.date = today
		records.best = 0
	records.best = maxi(int(records.best),score)
	daily_result = {"score":score,"delivered":delivered,"best":records.best,"streak":records.streak,"date":today}
	run = main_run
	main_run = null
	paused_menu = false
	save_run()

func daily_scene() -> void:
	buttons.clear()
	intro("daily-result")
	draw_rect(Rect2(-600,-600,1600,2000),INK)
	var scene_box := Rect2(7,40,386,290)
	draw_rect(scene_box.grow(3),MINT.darkened(0.35))
	banner(scene_box,1,true)
	if run.motion:
		lamplight(scene_box,room_phase,MINT)
	motif(Vector2(7,45),1,[0,0,175,0,162,28,0,28],MINT,2)
	label(Vector2(19,65),str(daily_result.date),14,INK,true)
	var slide := (1.0-appear(0.05))*-320
	title_plate(328,slide,tr("ПОЛЕ ДНЯ"),28,MINT)
	var delivered: bool = daily_result.delivered
	label(Vector2(18,374),tr("Груз доставлен!") if delivered else tr("Лада подорвалась. Завтра будет новое поле."),16,MINT if delivered else Color("#ff8a7a"),true)
	var lift := (1.0-appear(0.25))*24
	var ticket := Rect2(12,396+lift,376,120)
	cut_box(Rect2(ticket.position+Vector2(3,5),ticket.size),Color("#774d52"),8)
	cut_box(ticket,Color("#ffeac4"),8,2)
	var cells := [[tr("Груз"),str(daily_result.score)],[tr("Рекорд дня"),str(daily_result.best)],[tr("Серия"),tr("%d дн.") % int(daily_result.streak)]]
	for k in 3:
		var x := 28+k*124
		label(Vector2(x,ticket.position.y+34),cells[k][0],12,Color("#74464e"),true)
		label(Vector2(x,ticket.position.y+76),cells[k][1],26,INK,true)
		if k>0:
			draw_line(Vector2(x-14,ticket.position.y+16),Vector2(x-14,ticket.end.y-16),Color("#d7b896"),1.2)
	draw_multiline_string(face,Vector2(22,560),tr("Каждый день — одно новое поле, общее для всех. Заходи завтра, чтобы продлить серию."),HORIZONTAL_ALIGNMENT_CENTER,356,15,-1,MUTED)
	button("daily_close",Rect2(19,645,362,59),tr("Вернуться в шахту"),MINT,INK,18)

func tile_pos(i: int) -> Vector2:
	return GRID+Vector2(i%Board.W,floori(float(i)/Board.W))*CELL

func hit_at(pos: Vector2) -> String:
	var p := (pos-origin)/units
	for key in buttons:
		if buttons[key].has_point(p):
			return key
	if not run.guardian_pending and not run.arrival and run.comic_id<0 and journal_page<0 and not paused_menu and not run.reward_due and run.hearts>0 and Rect2(GRID,Vector2(Board.W,Board.H)*CELL).has_point(p):
		var grid := (p-GRID)/CELL
		return "t"+str(floori(grid.y)*Board.W+floori(grid.x))
	return ""

func clear_touch() -> void:
	pointer = -1
	target = ""
	cancelled = false
	consumed = false
	queue_redraw()

func press(id: int, pos: Vector2) -> void:
	if pointer >= 0:
		cancelled = true
		queue_redraw()
		return
	pointer = id
	touch_start = pos
	target = hit_at(pos)
	if tip.left>0:
		if tip.bounds.has_point((pos-origin)/units):
			target=""
		tip.left=0
	held_for = 0
	consumed = false
	cancelled = false
	set_process(true)
	queue_redraw()

func drag(id: int, pos: Vector2) -> void:
	if pointer==id and target=="comic_art":
		if absf(pos.y-touch_start.y)>32*units:
			cancelled=true
		return
	if pointer==id and hit_at(pos)!=target:
		cancelled = true
		queue_redraw()

func release(id: int, pos: Vector2) -> void:
	if pointer!=id:
		return
	if target=="comic_art":
		var delta := (pos-touch_start)/units
		var can_turn := not cancelled and not consumed and absf(delta.y)<=32
		clear_touch()
		if can_turn:
			if delta.x>44 and run.comic_panel>0:
				comic_action("comic_prev")
			elif (delta.x < -44 or (delta.length()<12 and hit_at(pos)=="comic_art")) and run.comic_panel<run.Comics.PANELS-1:
				comic_action("comic_next")
		return
	var chosen := target
	var ok := not cancelled and not consumed and hit_at(pos)==target
	clear_touch()
	if ok:
		activate(chosen)

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.canceled:
			if e.index==pointer:
				clear_touch()
		elif e.pressed:
			press(e.index,e.position)
		else:
			release(e.index,e.position)
	elif e is InputEventScreenDrag:
		drag(e.index,e.position)
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		if e.pressed:
			press(100,e.position)
		else:
			release(100,e.position)
	elif e is InputEventMouseMotion:
		drag(100,e.position)
	elif e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_ESCAPE and OS.get_name()!="Android":
		back()

func _process(delta: float) -> void:
	var had_tip: bool = tip.left>0
	tip.left=maxf(0,tip.left-delta)
	var tool_hold: bool = target in ["pick","flag","lamp","lift","dispatch"] and not run.reward_due and journal_page<0 and not paused_menu and run.comic_id<0
	if pointer>=0 and not cancelled and not consumed and (target.begins_with("t") or tool_hold):
		held_for += delta
		if held_for>=0.35:
			consumed = true
			if tool_hold:
				inspect_control(target)
			else:
				use_tile(target.substr(1).to_int(),true)
	var clock_changed := false
	if foreground and journal_page<0 and not paused_menu and run.clock_running():
		var second_before := ceili(run.clock_ms/1000)
		var before_bucket := floori(run.clock_ms/5000)
		run.tick_clock(delta)
		clock_changed = second_before!=ceili(run.clock_ms/1000)
		if run.clock_ms<=0:
			feedback("whistle")
		if floori(run.clock_ms/5000)!=before_bucket or run.clock_ms<=0:
			save_run()
	var animating := wave_age<WAVE_TIME or intro_age<1.0 or strike_age<STRIKE_TIME or retreat_time<1 or pointer>=0 or impact_age<HIT_TIME or beat_age<0.52 or fly_age<0.44 or boss_hit_age<0.4 or toast_time>0
	retreat_time = minf(1,retreat_time+delta)
	boss_hit_age += delta
	strike_age += delta
	intro_age += delta
	wave_age += delta
	impact_age += delta
	beat_age += delta
	fly_age += delta
	toast_time = maxf(0,toast_time-delta)
	if animating or clock_changed or (had_tip and tip.left==0):
		queue_redraw()
	if wave_age>=WAVE_TIME and intro_age>=1.0 and strike_age>=STRIKE_TIME and retreat_time>=1 and pointer<0 and fly_age>=0.44 and impact_age>=HIT_TIME and beat_age>=0.52 and boss_hit_age>=0.4 and toast_time==0 and tip.left==0 and not (run.clock_running() and foreground and journal_page<0 and not paused_menu):
		set_process(false)

func inspect_control(id: String) -> void:
	if buttons.has(id):
		tip.show_for(id,buttons[id],run)
		set_process(true)
		queue_redraw()

func message(value: String) -> void:
	toast = value
	toast_time = 1.75
	set_process(true)

func feedback(key: String) -> void:
	if run.sound:
		audio.cue(key)
	if run.rumble and OS.get_name()=="Android" and key in ["gem","hit","flag","strike"]:
		Input.vibrate_handheld(50 if key in ["hit","strike"] else 18)

func use_tile(i: int, as_flag: bool) -> void:
	var before: PackedByteArray
	if run.motion and not as_flag:
		before = run.board.cells.duplicate()
	var training_before: int = run.training_tile()
	var armour: int = run.armour_left()
	var gold_before: int = run.board.nuggets_found()
	var fare_before: int = run.fare()
	var hearts_before: int = run.hearts
	var spores_before: int = run.spores_cleared
	var result: String = run.play(i,as_flag)
	if run.clock_running():
		set_process(true)
	if run.motion and armour>run.armour_left():
		boss_hit_age = 0
		set_process(true)
	if result=="":
		return
	if result=="guide":
		message(tr("Посмотри на клетку в золотой рамке"))
	elif result=="off_contact":
		message(tr("Проверь метки вокруг этой клеммы"))
	elif result=="off_note":
		message(tr("Проверь порядок букв"))
	elif result=="locked":
		message(tr("Сначала открой плиту рядом с жилой"))
	else:
		save_run()
		feedback(rune_name(i) if result=="note" else ("gem" if result=="contact" else ("hit" if result=="shielded" else ("stone" if result=="clear" else result))))
		if run.motion and result in ["hit","shielded","stone","gem","clear"]:
			impact_tile = i
			impact_age = 0.0
			impact_fierce = result in ["hit","shielded"]
			impact_color = Color("#ff6669") if impact_fierce else (MINT if result=="gem" else STONE_INKS[stone_skin(i,run.depth)%STONE_INKS.size()])
			revealed.clear()
			for j in Board.N:
				if not before[j]&Board.OPEN and run.board.cells[j]&Board.OPEN:
					revealed.append(j)
			set_process(true)
		if training_before==8 and run.training_tile()<0:
			message(tr("Готово! Осталось добыть два самоцвета"))
		if result=="gem" and run.motion:
			flying = i
			fly_age = 0
			set_process(true)
		elif result=="hit":
			message(tr("Мина! На одно сердце меньше"))
		elif result=="shielded":
			message(tr("Каска выдержала взрыв!"))
	if result in ["hit","shielded"]:
		start_wave(tile_pos(i)+Vector2.ONE*CELL/2,1.3)
	elif fare_before==0 and run.fare()>0:
		start_wave(tile_pos(i)+Vector2.ONE*CELL/2,0.7)
	if result=="clear" and run.spores_cleared>spores_before:
		feedback("nugget")
		message(tr("Мох снят вовремя! +%d") % run.SPORE_VALUE)
	var gold: int = run.board.nuggets_found()-gold_before
	if gold>0:
		feedback("nugget")
		message(tr("Самородок! +%d") % (gold*run.NUGGET_VALUE))
	if not run.strike_tiles.is_empty():
		struck = run.strike_tiles.duplicate()
		strike_age = 0
		boss_hit_age = 0
		feedback("strike")
		message([tr("Хранитель обрушил завал!"),tr("Споры затянули цифры!"),tr("Лёд сковал шахту!")][Route.act(run.depth)] if Route.is_boss(run.mode()) else tr("Споры затянули цифру!"))
		start_wave(GRID+Vector2(Board.W,Board.H)*CELL/2,0.9)
		set_process(true)
	if run.mauled:
		boss_hit_age = 0
		feedback("hit")
		if run.mode()=="collapse":
			message(tr("Свод обвалился — Лада ранена!") if run.hearts<hearts_before else tr("Каска выдержала обвал!"))
		else:
			message(tr("Помеха не убрана — хранитель ранил Ладу!") if run.hearts<hearts_before else tr("Каска выдержала удар хранителя!"))
		start_wave(GRID+Vector2(Board.W,Board.H)*CELL/2,1.3)
		set_process(true)
	queue_redraw()

func start_wave(from: Vector2, amp: float) -> void:
	if not run.motion:
		return
	wave_origin = from
	wave_amp = amp
	wave_age = 0
	set_process(true)

func comic_action(id: String) -> void:
	var return_page: int = run.Comics.JOURNAL_PAGES[run.comic_id] if run.comic_replay else -1
	match id:
		"comic_next": run.turn_panel(1)
		"comic_prev": run.turn_panel(-1)
		"comic_skip": run.close_comic()
		"comic_frame_0","comic_frame_1","comic_frame_2": run.comic_panel = id.right(1).to_int()
		_: return
	if run.comic_id<0:
		reader.close()
		journal_page = return_page
	buttons.clear()
	save_run()
	set_process(true)
	queue_redraw()

func activate(id: String) -> void:
	if run.at_trackwalker():
		if id=="mine_encounter" and run.mine_encounter_vein():
			retreat_time=0 if run.motion else 1
			feedback("gem")
			set_process(true)
		elif id!="leave_encounter" or not run.leave_encounter():
			return
		buttons.clear()
		save_run()
		queue_redraw()
		return
	if not daily_result.is_empty():
		if id=="daily_close":
			daily_result = {}
			buttons.clear()
			queue_redraw()
		return
	if run.arrival and run.comic_id<0:
		if id.begins_with("buy_"):
			if run.buy(id.substr(4)):
				feedback("buy")
				save_run()
			queue_redraw()
			return
		if id=="arrival_go":
			run.arrival=false
			buttons.clear()
			save_run()
			queue_redraw()
		return
	if run.guardian_pending:
		if id=="guardian_continue":
			run.guardian_pending=false
			buttons.clear()
			save_run()
			queue_redraw()
		return
	if id in ["lang_en","lang_ru"] and (paused_menu or run.comic_id>=0):
		run.language = "en" if id=="lang_en" else "ru"
		TranslationServer.set_locale(run.language)
		toast_time=0
		tip.left=0
		save_run()
		queue_redraw()
		return
	if run.comic_id>=0:
		comic_action(id)
		return
	if id.begins_with("info_"):
		inspect_control(id)
		return
	if id.begins_with("crew_"):
		var who := id.substr(5).to_int()
		message(tr(CREW_NAMES[who])+" · "+tr(CREW_PERKS[who]))
		set_process(true)
		queue_redraw()
		return
	if id.begins_with("t"):
		use_tile(id.substr(1).to_int(),run.flags_mode)
		return
	match id:
		"pause","resume": back()
		"undo":
			if run.undo_move():
				feedback("undo")
				toast_time = 0
				message(tr("Ход отменён. Мина осталась на месте."))
		"daily":
			if run.daily_run:
				finish_daily(0,false)
				daily_result = {}
			else:
				start_daily()
		"daily_quit": finish_daily(0,false)
		"music": run.music = not run.music
		"journal":
			if not run.daily_run:
				journal_page = Route.index(run.depth)
		"replay":
			if journal_page>=0 and run.replay(run.Comics.JOURNAL_PAGES.find(journal_page)):
				buttons.clear()
		"previous": journal_page = maxi(0,journal_page-1)
		"next": journal_page = mini(mini(11,floori((run.deepest-1)/20.0)),journal_page+1)
		"close_book": journal_page = -1
		"pick","flag":
			run.flags_mode = id=="flag"
			inspect_control(id)
		"skip": run.tutorial = 3
		"sound": run.sound = not run.sound
		"rumble": run.rumble = not run.rumble
		"motion": run.motion = not run.motion
		"lamp":
			if run.reward_due:
				run.choose(id)
			elif run.light():
				message(tr("Фонарь подсветил безопасную плиту"))
			else:
				inspect_control("lamp")
		"patch","cutter","dynamo","winch","helmet","blaster","geologist","storekeeper","driver","medic","signalman": run.choose(id)
		"dispatch":
			if run.dispatch_cargo():
				feedback("lift")
				message(tr("Груз в сейфе. Можно копать дальше!"))
			else:
				inspect_control("dispatch")
		"lift":
			if run.daily_run:
				if run.fare()>0:
					feedback("lift")
					finish_daily(run.fare(),true)
				else:
					inspect_control("lift")
				queue_redraw()
				return
			var charged: bool=run.station_tool=="dynamo" and not run.wounded
			if run.descend():
				feedback("lift")
				flying = -1
				impact_tile = -1
				beat_tile = -1
				toast_time = 0
				if charged:
					message(tr("Без ранений! Фонарь получил заряд."))
			else:
				inspect_control("lift")
		"retry":
			if run.retry_job():
				toast_time=0
				flying=-1
		"claim_final":
			if run.show_final_report():
				run.recap_seen=true
		"restart": run.restart(randi())
		_: return
	save_run()
	set_process(true)
	queue_redraw()
