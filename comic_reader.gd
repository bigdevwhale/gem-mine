extends RefCounted

const Story = preload("res://comics.gd")
const PAPER := Color("#fff1d2")
const INK := Color("#231a2a")
const HERO := Rect2(6,119,388,315)
const READING_AREA := Rect2(6,119,388,424)
var sheet: Texture2D
var sheet_id := -1

func close() -> void:
	sheet = null
	sheet_id = -1

func paint(g, scene: int, current: int, finish_label: String) -> void:
	if sheet_id != scene:
		sheet = load(Story.SHEETS[scene])
		sheet_id = scene
	var accent: Color = Story.INKS[scene]
	g.buttons.clear()
	g.draw_rect(Rect2(-600,-600,1600,2000),INK)
	# Sparse printer's dots along the outer edges of the cover.
	for row in 15:
		for col in 6:
			var dot := Vector2(398-col*9+(row%2)*4,8+row*8)
			g.draw_circle(dot,maxf(0.65,2.4-0.31*col),accent.darkened(0.74))
	g.motif(Vector2(15,18),1,[0,0,168,0,155,27,0,27],accent)
	g.label(Vector2(24,37),tr(Story.CHAPTERS[scene]).to_upper(),13,INK,true)
	if scene==0:
		var english: bool = g.run.language=="en"
		g.button("lang_ru" if english else "lang_en",Rect2(184,9,92,44),"Русский" if english else "English",Color("#574556"),PAPER,14)
	g.buttons["comic_skip"] = Rect2(283,7,111,46)
	var exit_label := tr("Закрыть") if g.run.comic_replay else tr("Пропустить")
	var exit_tint := accent if g.target=="comic_skip" and not g.cancelled else PAPER
	g.label(Vector2(286,37),exit_label,15,exit_tint,true,94,HORIZONTAL_ALIGNMENT_RIGHT)
	var title: String = tr(Story.TITLES[scene]).to_upper()
	var font_size := 33
	while g.DISPLAY.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x>367:
		font_size -= 1
	g.headline(Vector2(15,91),title,font_size,PAPER)

	g.draw_rect(HERO.grow(3),PAPER)
	draw_panel(g,scene,current,HERO,true)
	g.buttons["comic_art"] = READING_AREA
	# A caption slip overlaps the ink border, with a folded bottom corner.
	g.motif(Vector2(20,411),1,[0,6,365,0,365,106,354,119,2,122],Color("#0e101c"))
	g.motif(Vector2(17,407),1,[0,6,365,0,365,108,352,120,2,123],PAPER,2)
	g.motif(Vector2(17,407),1,[352,120,352,107,365,108],accent,1)
	var speaker: String = tr(Story.SPEAKERS[scene][current]).to_upper()
	var tag_width: float = g.heavy.get_string_size(speaker,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x+30
	g.motif(Vector2(26,398),1,[0,0,tag_width,0,tag_width-7,26,0,26],accent,2)
	g.label(Vector2(35,416),speaker,13,INK,true)
	g.draw_multiline_string(g.heavy,Vector2(32,454),tr(Story.LINES[scene][current]),HORIZONTAL_ALIGNMENT_LEFT,334,20,-1,INK)

	g.label(Vector2(16,563),tr("КАДР %d ИЗ %d") % [current+1,Story.PANELS],13,accent,true)
	g.draw_line(Vector2(117,558),Vector2(385,558),accent.darkened(0.55),1.5)
	for j in Story.PANELS:
		var thumb := Rect2(17+j*125,577,116,66)
		var pressed: bool = g.target=="comic_frame_"+str(j) and not g.cancelled
		g.draw_rect(thumb.grow(3),PAPER if pressed else (accent if j==current else Color("#675464")))
		draw_panel(g,scene,j,thumb,false)
		if j==current:
			g.motif(thumb.get_center()+Vector2(0,37),1,[-7,-1,7,-1,0,6],accent)
		g.buttons["comic_frame_"+str(j)] = thumb.grow(3)
	var back_width := 112 if current>0 else 0
	if current>0:
		g.button("comic_prev",Rect2(16,675,104,57),tr("Назад"),Color("#574556"),PAPER)
	var next: String = finish_label if current==Story.PANELS-1 else tr("Дальше")
	var next_rect := Rect2(16+back_width,675,368-back_width,57)
	g.button("comic_next",next_rect,next,accent,INK,19)
	var arrow := Vector2(next_rect.end.x-21,next_rect.get_center().y-1)
	g.draw_polyline(PackedVector2Array([arrow+Vector2(-5,-6),arrow+Vector2(1,0),arrow+Vector2(-5,6)]),INK,3,true)

func draw_panel(g, scene: int, j: int, box: Rect2, close_up: bool) -> void:
	if not sheet:
		return
	var cuts: Array = Story.CUTS[scene]
	# Cuts sit in the middle of the printed gutters; step past the gutter ink.
	var y: float = cuts[j]*sheet.get_height()+10
	var panel := Rect2(0,y,sheet.get_width(),cuts[j+1]*sheet.get_height()-10-y)
	var width := minf(panel.size.x,panel.size.y*box.size.aspect())
	var height := width/box.size.aspect()
	var focus: float = Story.FOCUS[scene][j] if close_up else 0.5
	var x := clampf(panel.size.x*focus-width/2,0,panel.size.x-width)
	var crop := Rect2(x,panel.get_center().y-height/2,width,height)
	g.draw_texture_rect_region(sheet,box,crop)
