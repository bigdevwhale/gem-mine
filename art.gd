extends Control

const INK := Color("#201327")
const CREAM := Color("#fff2c9")
const MINT := Color("#7ff0cc")
const GOLD := Color("#ffbd48")
const MUTED := Color("#debdc7")
# Saturated ink digits for the light parchment of opened tiles.
const DIGITS = ["", "#1f5fc4", "#23813a", "#cc3b2b", "#6a35bd", "#9c4c0c", "#0f7c76", "#3b2433", "#5b5258"]
const OPEN_TILE := Color("#f0e1c3")
const EMPTY_TILE := Color("#cdb796")
# Closed rocks recede so that clues and veins lead the eye.
const ROCK_DIM := Color(0.74,0.71,0.8)
const HAZARDS := preload("res://art/hazards.png")
const CREW_SHEET := preload("res://art/crew.png")
const Route = preload("res://campaign.gd")
const Atlas = preload("res://atlas.gd")
const ROCK_SHEETS = [preload("res://art/copper_rocks.png"),preload("res://art/spore_rocks.png"),preload("res://art/ice_rocks.png")]
const ROCK_REGIONS = [Atlas.COPPER_ROCKS,Atlas.SPORE_ROCKS,Atlas.ICE_ROCKS]
const PANELS = [preload("res://art/copper_panels.png"),preload("res://art/spore_panels.png"),preload("res://art/ice_panels.png")]
const GUARDIANS := preload("res://art/station_guardians.png")
const GEAR := preload("res://art/gear.png")
var chapter := 0
const CREW := preload("res://art/geode-crew.png")
const PORTRAIT := preload("res://art/prospector.png")
const DISPLAY := preload("res://fonts/RubikMonoOne-Regular.ttf")
const SPRITES := [
	Rect2(33,54,353,309),
	Rect2(450,48,355,321),
	Rect2(868,52,354,313),
	Rect2(32,468,354,318),
	Rect2(451,473,354,310),
	Rect2(869,474,353,305),
	Rect2(33,878,353,333),
	Rect2(451,886,353,317),
	Rect2(869,898,354,292),
]
const STONE_INKS := [Color("#ac76d1"),Color("#e46058"),Color("#f8c34e"),Color("#4fc6b4"),Color("#bb69bd"),Color("#fb8d77")]
const BIOMES = ["Медная пещера","Грибной грот","Ледяная жеода"]
const SKY = ["#4d293c","#283c42","#293451"]
var face: Font = ThemeDB.fallback_font
var heavy := FontVariation.new()

func setup_art() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	heavy.base_font = face
	heavy.variation_embolden = 0.8

func label(at: Vector2, value: String, height: int, color := CREAM, bold := false, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(heavy if bold else face,at,value,align,width,height,color)

func polygon(points: Array, color: Color, outline := 0.0) -> void:
	var shape := PackedVector2Array(points)
	draw_colored_polygon(shape,color)
	if outline > 0:
		shape.append(shape[0])
		draw_polyline(shape,INK,outline,true)

func cut_box(box: Rect2, color: Color, cut := 5.0, outline := 0.0) -> void:
	var p := box.position
	var e := box.end
	polygon([p+Vector2(cut,0),Vector2(e.x-cut,p.y),Vector2(e.x,p.y+cut),e-Vector2(0,cut),e-Vector2(cut,0),Vector2(p.x+cut,e.y),Vector2(p.x,e.y-cut),p+Vector2(0,cut)],color,outline)

func motif(center: Vector2, scale_factor: float, coords: Array, color: Color, outline := 0.0) -> void:
	var p: Array = []
	for i in range(0,coords.size(),2):
		p.append(center+Vector2(coords[i],coords[i+1])*scale_factor)
	polygon(p,color,outline*scale_factor)

func sprite(id: int, box: Rect2) -> void:
	draw_texture_rect_region(CREW,box,SPRITES[id],Color.WHITE,false,true)

func gem(p: Vector2, s: float) -> void:
	var extent := Vector2(32,32)*s
	sprite(6,Rect2(p-extent*0.5,extent))

func flag_icon(p: Vector2, s: float) -> void:
	var extent := Vector2(35,34)*s
	sprite(8,Rect2(p-extent*0.5,extent))

func headline(p: Vector2, word: String, height: int, tint: Color) -> void:
	draw_string_outline(DISPLAY,p+Vector2(1,3),word,HORIZONTAL_ALIGNMENT_LEFT,-1,height,6,INK)
	draw_string_outline(DISPLAY,p,word,HORIZONTAL_ALIGNMENT_LEFT,-1,height,4,INK)
	draw_string(DISPLAY,p,word,HORIZONTAL_ALIGNMENT_LEFT,-1,height,tint)

func equipment(id: int, box: Rect2) -> void:
	var src: Rect2 = Atlas.GEAR[id]
	var extent := src.size*minf(box.size.x/src.size.x,box.size.y/src.size.y)
	draw_texture_rect_region(GEAR,Rect2(box.get_center()-extent/2,extent),src)

# Stamped enamel over a dark metal base. Return the face for aligned press feedback.
func enamel(r: Rect2, fill: Color, pressed: bool) -> Rect2:
	var cap := r
	cap.size.y -= 4
	if pressed:
		cap.position.y += 3
	var bevel := minf(8,r.size.y*0.17)
	cut_box(r,fill.darkened(0.65),bevel,2)
	cut_box(cap,fill,bevel,1.8)
	var p := cap.position
	var e := cap.end
	draw_polyline(PackedVector2Array([p+Vector2(3,bevel),p+Vector2(bevel,2),Vector2(e.x-bevel, p.y+2)]),fill.lightened(0.35),1.6,true)
	draw_line(Vector2(p.x+bevel,e.y-2),e-Vector2(bevel,2),fill.darkened(0.23),2,true)
	if r.size.x>=95 and r.size.y>=38:
		for x in [p.x+8,e.x-8]:
			draw_circle(Vector2(x,cap.get_center().y),2.1,fill.darkened(0.55),true,-1,true)
			draw_circle(Vector2(x-0.4,cap.get_center().y-0.6),0.8,fill.lightened(0.5))
	return cap

func lamplight(box: Rect2, phase: float, tint: Color) -> void:
	for j in 9:
		var cycle := fposmod(phase*0.17+j*0.317,1.0)
		var x := 0.06+fposmod(j*0.619,0.88)
		var at := box.position+Vector2(box.size.x*x+sin(cycle*TAU+j)*6,box.size.y*(0.89-cycle*0.78))
		var glow := Color(tint,sin(cycle*PI)*0.63)
		draw_circle(at,1.1+(j%3)*0.45,glow,true,-1,true)
		if j%3==0:
			draw_line(at-Vector2(0,3.8),at+Vector2(0,3.8),Color(glow,glow.a*0.6),1,true)

func tool_socket(r: Rect2, id: int, caption: String, selected: bool, pressed: bool) -> void:
	var plate := r
	plate.position.y += 2 if pressed else 0
	var p := plate.position
	var w := plate.size.x
	var brass := GOLD if selected else Color("#bc8469")
	cut_box(plate,INK,7,2)
	cut_box(plate.grow(-2),Color("#684532"),6)
	var face_rect := Rect2(p+Vector2(3,3),plate.size-Vector2(6,9))
	cut_box(face_rect,Color("#d98a47") if selected else Color("#544155"),5)
	motif(p,1,[3,6,43,2,57,9,47,38,5,39],Color("#804b40") if selected else Color("#362b40"),2)
	draw_line(p+Vector2(51,5),p+Vector2(w-9,5),brass,2,true)
	for x in [9,w-9]:
		draw_circle(p+Vector2(x,plate.size.y-6),2.3,brass)
		draw_line(p+Vector2(x-1,plate.size.y-6),p+Vector2(x+1,plate.size.y-6),INK,1)
	equipment(id,Rect2(p+Vector2(5,-3),Vector2(44,46)))
	var font_size := 13 if w<150 else 16
	var fg := INK if selected else CREAM
	draw_string(DISPLAY,p+Vector2(46,27),caption,HORIZONTAL_ALIGNMENT_CENTER,w-55,font_size,fg)
	if selected:
		motif(p+Vector2(w-13,12),0.7,[0,-5,4,0,0,5,-4,0],MINT,1)

func hoist_panel(r: Rect2, caption: String, ready: bool, pressed: bool, phase: float) -> void:
	var p := r.position+Vector2(0,2 if pressed else 0)
	cut_box(Rect2(p,r.size),INK,8,2)
	cut_box(Rect2(p+Vector2(2,2),r.size-Vector2(4,7)),Color("#375653") if ready else Color("#423444"),6)
	var rope_y := p.y+8
	draw_line(Vector2(p.x+30,rope_y),Vector2(r.end.x-16,rope_y),Color("#ac835a"),2,true)
	for x in range(64,325,15):
		draw_line(p+Vector2(x,6),p+Vector2(x+4,10),Color("#624735"),1.4)
	equipment(2,Rect2(p+Vector2(3,-3),Vector2(62,49)))
	var axle := p+Vector2(44,21)
	var knob := axle+Vector2.from_angle(phase if ready else 0.9)*8
	draw_line(axle,knob,INK,4,true)
	draw_circle(knob,2.8,GOLD)
	label(p+Vector2(66,31),caption,18,CREAM if ready else MUTED,true,r.size.x-107,HORIZONTAL_ALIGNMENT_CENTER)
	for j in 3:
		draw_circle(p+Vector2(r.size.x-21,12+j*10),4,INK)
		draw_circle(p+Vector2(r.size.x-21,12+j*10),2.6,MINT if ready else Color("#916552"))
func heart(p: Vector2, s: float, on: bool) -> void:
	motif(p,s,[-10,-2,-9,-7,-5,-9,0,-6,5,-9,9,-7,10,-2,7,3,0,10,-7,3],Color("#f38479") if on else Color("#5b4558"),1.5)
	if on:
		draw_line(p+Vector2(-7,-3)*s,p+Vector2(-5,-6)*s,Color("#ffcfaa"),2*s,true)

func scenery(biome: int, bottom: float) -> void:
	draw_rect(Rect2(-600,-500,1600,bottom+1100),Color(SKY[biome]))
	# Distant angular strata in a warm-to-cool gradient.
	for k in 6:
		var y := 36.0 + k*bottom/5.0
		var shade := Color(SKY[biome]).darkened(0.10+k*0.055)
		polygon([Vector2(-400,y-50),Vector2(5,y+5),Vector2(60,y-15),Vector2(134,y+22),Vector2(231,y-6),Vector2(325,y+12),Vector2(426,y-24),Vector2(800,y-40),Vector2(800,bottom+400),Vector2(-400,bottom+400)],shade)
	for k in 34:
		var x: int = (k*103+17)%435-16
		var y: int = (k*79+23)%int(bottom)
		draw_line(Vector2(x,y),Vector2(x+2+(k%4),y-2),Color("#8f7581",0.32),1.2,true)
	for k in 6:
		var x := -20.0 if k%2 == 0 else 411.0
		var p := Vector2(x,45+k*bottom/6)
		if biome == 1:
			draw_line(p,p+Vector2(0,-12),MUTED,3)
			motif(p,1,[-12,-10,-6,-18,1,-21,10,-17,14,-11],Color("#a484b8"))
		else:
			motif(p,1,[-12,14,-6,-18,0,-30,6,-14,9,15],Color("#98675e") if biome==0 else Color("#547a9a"),2)

func banner(frame: Rect2, depth: int, hero: bool, shake := 0.0, guardian := false) -> void:
	var index := Route.index(depth)
	var texture: Texture2D = PORTRAIT if hero else PANELS[Route.act(depth)]
	var src := Rect2(Vector2.ZERO,texture.get_size())
	if not hero:
		src.size.y /= 4
		var row := index%4 if guardian else (index+floori((Route.local_field(depth)-1)/6.0))%3
		src.position.y = src.size.y*row+2
		src.size.y -= 4
	var original := src
	var ratio := frame.size.x/frame.size.y
	if ratio>src.size.x/src.size.y:
		src.size.y = src.size.x/ratio
	else:
		src.size.x = src.size.y*ratio
	src.size *= 1.0-0.045*absf(shake)
	src.position = original.get_center()-src.size/2
	src.position.x += shake*(original.size.x-src.size.x)*0.25
	draw_texture_rect_region(texture,frame,src)
	if guardian and index%4!=3:
		var src_size := GUARDIANS.get_size()/3.0
		var cell := Rect2(Vector2(index%4,Route.act(depth))*src_size,src_size).grow(-2)
		var portrait := Rect2(frame.end.x-frame.size.y-44,frame.position.y,frame.size.y,frame.size.y)
		draw_rect(portrait.grow(2),INK)
		draw_texture_rect_region(GUARDIANS,portrait,cell)

func shaft_sign(top: float, depth: int, badge: bool, boss: bool, armour: int, total: int, pulse: float) -> void:
	banner(Rect2(0,top,400,99-top),depth,depth==1,pulse,boss)
	var y := 27.0 + top*0.25
	var tag: String = tr("САМОЦВЕТНАЯ") if depth==1 else (tr("ХРАНИТЕЛЬ") if boss else tr(Route.ACTS[Route.act(depth)]).to_upper())
	motif(Vector2(0,y),1,[-5,-18,158,-21,145,-1,0,6],Color("#52213b"),2)
	label(Vector2(10,y-3),tag,14,CREAM,true)
	var word: String = tr("ШАХТА") if depth==1 else (tr(Route.GUARDIANS[Route.index(depth)]) if boss else tr(Route.NAMES[Route.index(depth)])).to_upper()
	var fs := 35 if depth==1 else mini(22,floori(4300.0/DISPLAY.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x))
	headline(Vector2(8,y+30),word,maxi(12,fs),GOLD)
	if badge:
		gem(Vector2(183,11),0.53)
	if boss:
		for j in total:
			cut_box(Rect2(13+j*23,y+39,19,7),Color("#fa7564") if j<armour else Color("#493343"),2,1.3)
	motif(Vector2(0,98),1,[0,-3,93,0,178,-3,260,0,400,-5,400,4,0,4],INK)

# Calm faces for resting rock; startled ones only beside a blast everyone has seen.
const CALM_FACES = [[1,6,13,4,12,14,3,9],[1,6,13,14,3,9,0,12],[1,6,10,0,3,9,13,5]]
const STARTLED_FACES = [[2,10,11,15],[2,10,11,15],[2,11,15,2]]

func stone_skin(i: int, salt: int, startled := false) -> int:
	# Appearance is independent of underlying danger.
	var faces: Array = (STARTLED_FACES if startled else CALM_FACES)[Route.act(salt)]
	return faces[posmod(hash(Vector2i(i,salt)),faces.size())]

# Ink plinth under a scene picture, as wide as its frame, with the title on it.
func title_plate(y: float, slide: float, word: String, height: int, accent: Color) -> void:
	polygon([Vector2(2+slide,y-31),Vector2(398+slide,y-40),Vector2(398+slide,y+21),Vector2(2+slide,y+21)],INK)
	headline(Vector2(17+slide,y+1),word,height,CREAM)
	var w := DISPLAY.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,height).x
	motif(Vector2(17+slide,y+14),1,[0,0,w,-w*0.023,w-3,3.5-w*0.023,0,3.5],accent)

# Six jobs of a station as small studs, then the three fields of the current job.
func job_pips(at: Vector2, job: int, field_in_job: int) -> void:
	for k in 6:
		var c := at+Vector2(k*13,0)
		motif(c,1,[0,-5.5,5.5,0,0,5.5,-5.5,0],MINT if k<job else (GOLD if k==job else Color("#5b4558")))
	for k in 3:
		var c := at+Vector2(92+k*11,0)
		draw_circle(c,3.8,GOLD if k<=field_in_job else Color("#5b4558"),true,-1,true)
		if k<field_in_job:
			draw_circle(c,1.3,INK,true,-1,true)

func tile(p: Vector2, side: float, skin: int, bits: int, number: int, hint: bool, down: bool, squash: float, reveal: float) -> void:
	var a := Rect2(p+Vector2.ONE,Vector2.ONE*(side-2))
	var c := a.get_center()
	if bits & 64:
		# Solid bedrock: part of the wall, not of the dig.
		cut_box(a.grow(1),Color("#150e1b"),6)
		cut_box(a.grow(-3),Color("#2a1f31"),5)
		for k in 3:
			var y := a.position.y+10+k*13
			draw_line(Vector2(a.position.x+6,y+k%2*3),Vector2(a.end.x-6,y-2+k%2*2),Color("#3a2d42"),2,true)
		return
	if bits & 4:
		var fill := OPEN_TILE if number>0 else EMPTY_TILE
		if bits & 1:
			fill = Color("#e79c8c")
		elif bits & 2:
			fill = Color("#bfeedb")
		cut_box(a,fill.darkened(0.28),4)
		cut_box(Rect2(a.position,a.size-Vector2(0,3)),fill,4)
		draw_line(p+Vector2(6,3),p+Vector2(side-7,3),fill.lightened(0.45),1.6,true)
		if bits & 2 and not bits & 32:
			gem(a.position+Vector2(9,9),0.4)
		if bits & 128:
			nugget(a.end-Vector2(10,10),0.9)
		if bits & 32:
			hazard(1,a.grow(1),0.0)
		elif bits & 1:
			sprite(7,a.grow(-1))
		elif number>0:
			var fs := roundi(28+5*reveal)
			var pos := Vector2(a.position.x,c.y+9-2*reveal)
			var ink := Color(DIGITS[number])
			draw_string(DISPLAY,pos+Vector2(0,2),str(number),HORIZONTAL_ALIGNMENT_CENTER,a.size.x,fs,Color(ink.darkened(0.55),0.35))
			draw_string(DISPLAY,pos,str(number),HORIZONTAL_ALIGNMENT_CENTER,a.size.x,fs,ink)
		else:
			draw_line(c-Vector2(2,0),c+Vector2(1,-1),fill.darkened(0.25),1.5,true)
	else:
		var body := a
		var amount := 3.8 if down else squash*2.7
		body.position.y += amount
		body.size.y -= amount
		if bits & 8:
			cut_box(a,Color("#66394c"),6)
			sprite(8,body.grow(-3))
		elif bits & 2:
			cut_box(a.grow(1),MINT,7)
			cut_box(a.grow(-1.5),Color("#1d6b66"),6)
			draw_circle(c,side*0.36,Color(MINT,0.28),true,-1,true)
			sprite(6,body.grow(-1))
			motif(p+Vector2(side-8,8),0.8,[0,-6,2,-2,6,0,2,2,0,6,-2,2,-6,0,-2,-2],CREAM)
		else:
			body.position.x += squash*(1 if skin%2==0 else -1)
			body.position.y -= maxf(0,-squash)*2.5
			draw_texture_rect_region(ROCK_SHEETS[chapter],body,ROCK_REGIONS[chapter][skin],ROCK_DIM)
		if bits & 16:
			hazard(2 if chapter==2 else 0,a.grow(2),squash)
	if hint or down:
		var tint := GOLD if hint else CREAM
		var corner := PackedVector2Array([p+Vector2(0,13),p+Vector2(0,4),p+Vector2(4,0),p+Vector2(15,0)])
		draw_polyline(corner,INK,7,true)
		draw_polyline(corner,tint,3.8,true)
		var e := p+Vector2.ONE*side
		corner = PackedVector2Array([e-Vector2(0,13),e-Vector2(0,4),e-Vector2(4,0),e-Vector2(15,0)])
		draw_polyline(corner,INK,7,true)
		draw_polyline(corner,tint,3.8,true)

# Gold nugget: a lumpy golden pebble with a glint.
func nugget(c: Vector2, s: float) -> void:
	motif(c,s,[-7,2,-5,-4,0,-6,6,-3,7,3,2,6,-4,6],Color("#f2b23a"),1.4)
	motif(c+Vector2(1,1)*s,s,[-3,3,4,-1,5,3,1,5],Color("#c47f1e"))
	draw_circle(c+Vector2(-2,-2)*s,1.4*s,Color("#fff3b0"),true,-1,true)

# Guardian obstructions: 0 rubble, 1 spore moss, 2 ice crust. 3 is the hard hat.
func hazard(kind: int, box: Rect2, squash := 0.0) -> void:
	box.position.y += squash*2.0
	draw_texture_rect_region(HAZARDS,box,Atlas.HAZARDS[kind])

# Rescued brigade busts, three by two in the sheet.
func crew_portrait(id: int, box: Rect2) -> void:
	draw_texture_rect_region(CREW_SHEET,box,Atlas.CREW[id])

func ore_burst(p: Vector2, age: float, color: Color, fierce: bool) -> void:
	var t := minf(1,age/0.32)
	var fade := 1-t
	if fade<0.05:
		return
	for k in 8:
		var dir := Vector2.from_angle(k*TAU/8-0.64)
		var distance := (12+26*t)*(1.2 if fierce else 0.9)
		var q := p+dir*distance+Vector2(0,9*t*t)
		var ortho := dir.orthogonal()
		polygon([q-dir*4*fade,q+ortho*2.7*fade,q+dir*(6+k%3)*fade,q-ortho*2*fade],color if k%3 else CREAM)

func stone_motes(p: Vector2, biome: int, t: float) -> void:
	var color: Color = [GOLD,Color("#cceda6"),Color("#c1edff")][biome]
	for j in 3:
		var q := p+Vector2(12+j*11+sin(t*PI+j)*3,12-j*2-t*8)
		var radius := sin(t*PI)*(2.6 if j==1 else 1.8)
		if radius<0.12:
			continue
		if biome==1:
			draw_circle(q,radius,color,true,-1,true)
		else:
			motif(q,radius,[0,-1.5,0.4,-0.4,1.3,0,0.4,0.4,0,1.5,-0.4,0.4,-1.3,0,-0.4,-0.4],color)
