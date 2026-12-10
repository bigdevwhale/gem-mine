extends SceneTree

const Scene = preload("res://mine.tscn")
var failed := 0

func expect(ok: bool, msg: String) -> void:
	if not ok:
		failed += 1
		printerr("FAIL: ",msg)

func _initialize() -> void:
	call_deferred("exercise")

func exercise() -> void:
	# This suite writes real saves. Require a disposable user-data directory.
	if not OS.get_user_data_dir().replace("\\","/").contains("gemmine-test-profile"):
		printerr("Run with a temporary APPDATA or XDG_DATA_HOME under gemmine-test-profile")
		quit(2)
		return
	var game = Scene.instantiate()
	root.add_child(game)
	await process_frame
	game.run = game.Run.new()
	game.run.restart(123)
	game.activate("pick")
	expect(game.run.comic_id==0,"scene ignores game controls")
	game.queue_redraw()
	await process_frame
	await process_frame
	var language_button: Vector2 = game.origin+game.buttons["lang_en"].get_center()*game.units
	var before_language: Dictionary = game.run.snapshot()
	game.press(0,language_button)
	game.release(0,language_button)
	before_language.language="en"
	expect(game.run.snapshot()==before_language and game.tr("Передышка")=="Rest stop","switch during prologue without moving the run")
	expect(game.reader.tr(game.run.Comics.LINES[0][1]).begins_with("Lada,") and game.tr("Б")=="B","localize comic dialogue and rune labels")
	var start: Vector2 = game.origin+Vector2(280,284)*game.units
	var left: Vector2 = game.origin+Vector2(105,287)*game.units
	game.press(0,start)
	game.drag(0,left)
	game.release(0,left)
	expect(game.run.comic_panel==1,"swipe forward on comic art")
	await process_frame
	await process_frame
	game.press(0,left)
	game.release(0,start)
	expect(game.run.comic_panel==0,"swipe back on comic art")
	game.queue_redraw()
	await process_frame
	await process_frame
	game.press(0,start)
	game.drag(0,start+Vector2(0,85))
	game.release(0,start)
	expect(game.run.comic_panel==0,"vertical drag does not turn a page")
	game.press(0,start)
	game.release(0,start)
	expect(game.run.comic_panel==1,"tap picture advances one frame")
	game._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	game.free()
	game = Scene.instantiate()
	root.add_child(game)
	await process_frame
	expect(game.run.comic_id==0 and game.run.comic_panel==1,"disk restore to current frame")
	expect(game.run.language=="en" and TranslationServer.get_locale()=="en","language persists after reopening app")
	game.back()
	expect(game.run.comic_panel==0 and not game.paused_menu,"Android Back in comic")
	game.activate("comic_skip")
	expect(game.run.intro_read and game.run.comic_id==-1,"skip returns to untouched board")
	for viewport_size in [Vector2(360,640),Vector2(360,800),Vector2(412,915)]:
		game.size = viewport_size
		game.layout_game()
		var end: Vector2 = game.origin + game.CANVAS*game.units
		expect(game.origin.x>=-0.01 and game.origin.y>=-0.01 and end.x<=game.size.x+0.01 and end.y<=game.size.y+0.01,"controls fit "+str(viewport_size))
	var p: Vector2 = game.origin+(game.tile_pos(9)+Vector2(23,23))*game.units
	game.press(0,p)
	game._process(0.36)
	game.release(0,p)
	expect(game.run.board.cells[9]==9 and game.run.hearts==3,"long hold only flags")
	var gem: Vector2 = game.origin+(game.tile_pos(3)+Vector2(23,23))*game.units
	game.press(0,gem)
	game.drag(0,p)
	game.drag(0,gem)
	game.release(0,gem)
	expect(game.run.board.gems()==0,"drag cancellation persists")
	game.press(0,gem)
	game.press(1,p)
	game.release(1,p)
	game.release(0,gem)
	expect(game.run.board.gems()==0,"second contact cancels")
	game.press(0,gem)
	game.release(0,gem)
	expect(game.run.board.gems()==1,"single tap collects")
	var chord: Vector2 = game.origin+(game.tile_pos(8)+Vector2(23,23))*game.units
	game.press(0,chord)
	game.release(0,chord)
	expect(game.run.training_tile()==-1,"short tutorial completes via touch")
	game.back()
	expect(game.paused_menu,"back opens pause")
	await process_frame
	await process_frame
	var toggle: Vector2 = game.origin+game.buttons["sound"].get_center()*game.units
	var old_sound: bool = game.run.sound
	game.press(0,toggle)
	game.release(0,toggle)
	expect(game.run.sound!=old_sound and game.paused_menu,"sound switch responds to tap")
	var russian: Vector2 = game.origin+game.buttons["lang_ru"].get_center()*game.units
	game.press(0,russian)
	game.release(0,russian)
	expect(game.run.language=="ru" and game.tr("Передышка")=="Передышка","switch back to Russian from pause")

	game.back()
	expect(not game.paused_menu,"back resumes")
	var saved: Dictionary = game.run.snapshot()
	game._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	game.free()
	var reopened = Scene.instantiate()
	root.add_child(reopened)
	await process_frame
	expect(reopened.run.snapshot()==saved,"disk save after background restores exact state")
	reopened.run.depth=4
	reopened.run.begin_floor()
	reopened.run.clock_started=true
	var start_ms: float = reopened.run.clock_ms
	reopened._process(0.5)
	expect(reopened.run.clock_ms==start_ms-500,"clock advances during play")
	reopened.back()
	reopened._process(5)
	expect(reopened.run.clock_ms==start_ms-500,"pause freezes clock")
	reopened.back()
	reopened.activate("journal")
	reopened._process(5)
	expect(reopened.run.clock_ms==start_ms-500,"journal freezes clock")
	reopened.journal_page=0
	reopened.activate("replay")
	reopened.activate("comic_next")
	reopened._process(5)
	expect(reopened.run.comic_panel==1 and reopened.run.clock_ms==start_ms-500,"journal replay freezes clock")
	reopened.activate("comic_skip")
	expect(reopened.journal_page==0,"replay returns to its journal entry")
	reopened.activate("close_book")
	reopened._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	reopened._process(5)
	expect(reopened.run.clock_ms==start_ms-500,"background freezes clock")
	reopened._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	reopened._process(0.25)
	expect(reopened.run.clock_ms==start_ms-750,"resume runs clock")
	reopened.run.depth=1
	reopened.run.begin_floor()
	reopened.run.tutorial=3
	reopened.queue_redraw()
	await process_frame
	await process_frame
	var hp: Vector2 = reopened.origin+Vector2(252,118)*reopened.units
	reopened.press(0,hp)
	reopened.release(0,hp)
	expect(reopened.tip.left>0 and reopened.tip.title.begins_with("Здоровье"),"tap hearts")
	reopened.back()
	expect(reopened.tip.left==0 and not reopened.paused_menu,"back dismisses tip first")
	var lift: Vector2 = reopened.origin+Vector2(200,710)*reopened.units
	reopened.press(0,lift)
	reopened.release(0,lift)
	expect(reopened.tip.left>0 and reopened.run.depth==1,"locked lift explains goal")
	reopened._process(3.1)
	expect(reopened.tip.left==0,"tip dismisses automatically")
	for i in reopened.Board.N:
		if reopened.run.board.cells[i]&reopened.Board.VEIN:
			reopened.run.board.cells[i]|=reopened.Board.OPEN
	reopened.press(0,lift)
	reopened._process(0.42)
	reopened.release(0,lift)
	expect(reopened.run.depth==1 and reopened.tip.left>0,"lift long press inspects without spending")
	reopened.back()
	reopened.press(0,lift)
	reopened.release(0,lift)
	expect(reopened.run.depth==2,"lift tap still departs")
	reopened.run.depth=3
	reopened.run.begin_floor()
	reopened.run.reward_due=true
	reopened.run.hearts=2
	reopened.queue_redraw()
	await process_frame
	await process_frame
	expect(reopened.buttons.keys()==["mine_encounter"],"strike before selecting loot")
	var crystal: Vector2=reopened.origin+reopened.buttons["mine_encounter"].get_center()*reopened.units
	reopened.press(0,crystal)
	reopened.release(0,crystal)
	await process_frame
	await process_frame
	expect(reopened.buttons.keys()==["leave_encounter"],"guardian retreats after strike")
	var leave: Vector2=reopened.origin+reopened.buttons["leave_encounter"].get_center()*reopened.units
	reopened.press(0,leave)
	reopened.release(0,leave)
	await process_frame
	await process_frame
	var card: Vector2=reopened.origin+reopened.buttons["winch"].get_center()*reopened.units
	reopened.press(0,card)
	reopened.release(0,card)
	expect(reopened.run.station_tool=="winch" and reopened.run.depth==4,"whole reward card equips winch")
	reopened.run.board.template()
	for i in reopened.run.Board.N:
		if reopened.run.board.cells[i]&reopened.run.Board.VEIN:
			reopened.run.board.cells[i]|=reopened.run.Board.OPEN
	reopened.queue_redraw()
	await process_frame
	await process_frame
	var send: Vector2=reopened.origin+reopened.buttons["dispatch"].get_center()*reopened.units
	var bank: int=reopened.run.bank
	reopened.press(0,send)
	reopened.release(0,send)
	expect(reopened.run.bank==bank+270 and reopened.run.depth==4,"winch touch sends ore and stays on board")
	reopened.run.depth=19
	reopened.run.begin_floor()
	reopened.queue_redraw()
	await process_frame
	await process_frame
	expect(reopened.buttons.keys()==["guardian_continue"],"guardian intro is modal")
	var intro: Vector2 = reopened.origin+reopened.buttons["guardian_continue"].get_center()*reopened.units
	reopened.press(0,intro)
	reopened.release(0,intro)
	expect(not reopened.run.guardian_pending and reopened.run.depth==19,"enter the first boss phase")
	reopened.run.depth=21
	reopened.run.begin_floor()
	reopened.queue_redraw()
	await process_frame
	await process_frame
	var keys: Array = reopened.buttons.keys()
	keys.sort()
	expect(reopened.run.arrival and keys==["arrival_go","buy_helmet","buy_lamp","buy_patch"],"station title card is modal")
	reopened.run.bank=1500
	var shop: Vector2 = reopened.origin+reopened.buttons["buy_helmet"].get_center()*reopened.units
	var hats: int = reopened.run.helmets
	reopened.press(0,shop)
	reopened.release(0,shop)
	expect(reopened.run.helmets==hats+1 and reopened.run.bank==400 and reopened.run.arrival,"buy a hard hat at the station")
	reopened.queue_redraw()
	await process_frame
	var go: Vector2 = reopened.origin+reopened.buttons["arrival_go"].get_center()*reopened.units
	reopened.press(0,go)
	reopened.release(0,go)
	expect(not reopened.run.arrival and reopened.run.depth==21,"set off from the title card")
	reopened.run.helmets=0
	reopened.run.board.cells.fill(0)
	reopened.run.board.cells[0]=1
	reopened.use_tile(0,false)
	reopened.queue_redraw()
	await process_frame
	expect(reopened.buttons.has("undo"),"undo card after a blast")
	var undo: Vector2 = reopened.origin+reopened.buttons["undo"].get_center()*reopened.units
	var hearts: int = reopened.run.hearts
	reopened.press(0,undo)
	reopened.release(0,undo)
	expect(reopened.run.hearts==hearts+1 and not reopened.run.can_undo(),"tap undoes the blast")
	reopened.paused_menu=true
	reopened.queue_redraw()
	await process_frame
	var daily: Vector2 = reopened.origin+reopened.buttons["daily"].get_center()*reopened.units
	reopened.press(0,daily)
	reopened.release(0,daily)
	expect(reopened.run.daily_run and reopened.main_run!=null,"daily board starts from pause")
	reopened.finish_daily(123,true)
	expect(not reopened.run.daily_run and reopened.run.depth==21 and reopened.run.daily.best==123 and not reopened.daily_result.is_empty(),"daily result returns to the expedition")
	reopened.back()
	expect(reopened.daily_result.is_empty(),"close daily result")
	print("Touch, compact/tall layouts, pause and disk restore. Failures: ",failed)
	quit(1 if failed>0 else 0)
