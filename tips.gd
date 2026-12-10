extends RefCounted

var title := ""
var body := ""
var anchor := Rect2()
var bounds := Rect2()
var left := 0.0
var color := Color.WHITE

func show_for(id: String, r: Rect2, run) -> void:
	var load_goal := 4 if run.mode() in ["crab","freight"] else 3
	var gem_count: int = run.board.gems()
	color = Color("#ffc168")
	match id:
		"info_hearts":
			title = tr("Здоровье · %d из 3") % run.hearts
			body = tr("Откроешь мину — потеряешь сердце.")
			if run.helmets>0 or (run.has_crew("blaster") and not run.guarded):
				body += " " + tr("Каска или подрывник примут взрыв на себя.")
			color = Color("#ff9284")
		"info_gems":
			title = tr("Груз · %d из %d") % [gem_count,load_goal]
			body = tr("Открой плиту рядом с жилой и ударь киркой по жиле.")
			color = Color("#83e7c2")
		"info_station":
			title = tr("Станция %d из 12") % (run.Route.index(run.depth)+1)
			body = tr("Шесть рейсов по три поля. При неудаче можно вернуться к началу рейса или боя.")
			if run.depth<=240:
				body += " " + tr("Сейчас поле %d из 240.") % run.depth
		"info_run":
			title = tr("Бой с хранителем") if run.Route.is_boss(run.mode()) else tr("Что такое рейс?")
			if run.Route.is_boss(run.mode()):
				body = tr("У хранителя две фазы. Награду получишь после второй.")
				if run.guardian_active():
					body += " " + tr("Он бьёт каждые %d ударов киркой. Не уберёшь помеху до нового удара — потеряешь сердце.") % run.strike_rate()
			else:
				body = tr("Ромбы — шесть рейсов станции, точки — три поля рейса. После шестого рейса появится хранитель.")
		"info_job":
			title = tr("Задание")
			match run.mode():
				"rush": body = tr("Собери три самоцвета до гудка. Премия — 90 очков.")
				"express": body = tr("Успей до гудка (+90) и найди жилу со звездой (+80).")
				"order": body = tr("Найди жилу со звездой и получи ещё 80 очков.")
				"freight": body = tr("Собери четыре самоцвета, чтобы запустить лифт.")
				"clean": body = tr("Спустись без ранений и получи ещё 100 очков.")
				"crab": body = tr("Каждый добытый самоцвет сбивает пластину брони.")
				"queen": body = tr("Вскрой оба кокона и собери три самоцвета для лифта.")
				"wyrm": body = tr("Ударь киркой по буквам в указанном порядке.")
				"fuse": body = tr("Отметь опасные клетки вокруг клеммы и нажми на цифру.")
				"rail": body = tr("Открой все безопасные плиты ряда с рельсами.")
				"collapse": body = tr("Уложись в запас ударов киркой. Флаги бесплатны, аккорд — один удар.")
				_: body = tr("Собери три самоцвета и спускайся на лифте.")
		"info_bank":
			title = tr("Сейф · %d") % run.bank
			body = tr("Когда спустишься, очки за груз попадут в сейф.")
		"info_route":
			title = tr("Маршрут")
			body = tr("Поле %d из 240. При неудаче вернёшься на поле %d.") % [run.depth,run.checkpoint.depth] if run.depth<=240 else tr("Бесконечный маршрут. При неудаче вернёшься на поле %d.") % run.checkpoint.depth
		"pick":
			title = tr("Кирка")
			body = tr("Открывает плиты и добывает самоцветы из жил.")
		"flag":
			title = tr("Флаг")
			body = tr("Коснись камня, чтобы поставить или снять флаг.")
			color = Color("#ff9284")
		"lamp":
			title = tr("Фонарь · зарядов: %d") % run.lamps
			body = tr("Подсвечивает безопасную плиту. Сначала ищет путь к жиле «?».")
			if run.station_tool=="dynamo":
				body=tr("Заряд подсвечивает безопасную плиту. Каждый спуск без ранений даёт ещё один.")
		"dispatch":
			title=tr("Грузовая лебёдка")
			if run.dispatches.has(run.depth):
				body=tr("Груз уже в сейфе. Лифт увезёт оставшуюся добычу и премию.")
			else:
				body=tr("Когда лифт готов, отправь самоцветы в сейф. Одна отправка на поле.")
		"lift":
			title = tr("Подъёмник")
			if run.fare()>0:
				body = tr("Можно спускаться. В сейф пойдёт ещё %d.") % run.lift_payment()
				color = Color("#83e7c2")
			elif run.armour_left()>0:
				body = tr("Сначала пройди испытание хранителя и собери груз.")
			else:
				body = tr("Собери самоцветы для спуска. Пока %d из %d.") % [gem_count,load_goal]
		_: return
	anchor=r
	left=3.0
	bounds=Rect2()

func paint(g) -> void:
	if left<=0:
		return
	var w := clampf(maxf(g.heavy.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x,g.face.get_string_size(body,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x)+24,150,238)
	var text_size: Vector2 = g.face.get_multiline_string_size(body,HORIZONTAL_ALIGNMENT_LEFT,w-21,14)
	var h := 31.0+text_size.y
	var down := anchor.get_center().y<360
	var cx := anchor.get_center().x
	var y := anchor.end.y+8 if down else anchor.position.y-h-8
	bounds=Rect2(clampf(cx-w/2,7,393-w),y,w,h)
	g.cut_box(Rect2(bounds.position+Vector2(2,3),bounds.size),Color("#160f21"),6)
	g.cut_box(bounds,Color("#392a40"),6,2)
	var tip_x := clampf(cx,bounds.position.x+13,bounds.end.x-13)
	if down:
		g.motif(Vector2(tip_x,y+1),1,[-7,1,0,-8,7,1],Color("#392a40"))
	else:
		g.motif(Vector2(tip_x,bounds.end.y-1),1,[-7,-1,0,8,7,-1],Color("#392a40"))
	g.motif(bounds.position+Vector2(11,14),1,[0,-5,4,0,0,5,-4,0],color)
	g.draw_line(bounds.position+Vector2(8,3),bounds.position+Vector2(39,3),color,1.8,true)
	g.label(bounds.position+Vector2(20,19),title,15,color,true)
	g.draw_multiline_string(g.face,bounds.position+Vector2(10,38),body,HORIZONTAL_ALIGNMENT_LEFT,w-21,14,-1,Color("#fff2db"))
