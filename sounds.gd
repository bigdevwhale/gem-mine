extends AudioStreamPlayer

var clips := {}

func _ready() -> void:
	for key in ["stone","flag","gem","hit","lift","А","Б","В","whistle","strike","nugget","undo","buy"]:
		clips[key] = synth(key)
	volume_db = -10.0

func cue(key: String) -> void:
	if clips.has(key):
		stream = clips[key]
		play()

func synth(key: String) -> AudioStreamWAV:
	var length: float = {"stone":0.07,"flag":0.06,"gem":0.28,"hit":0.18,"lift":0.3,"А":0.46,"Б":0.46,"В":0.46,"whistle":0.32,"strike":0.42,"nugget":0.22,"undo":0.24,"buy":0.2}[key]
	var rate := 22050
	var frames := int(length*rate)
	var bytes := PackedByteArray()
	bytes.resize(frames*2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 733
	var pitch: float = {"А":392.0,"Б":493.88,"В":587.33}.get(key,0.0)
	for i in frames:
		var t := float(i)/rate
		var wave := 0.0
		match key:
			"А","Б","В": wave = (sin(t*TAU*pitch)+0.3*sin(t*TAU*pitch*2.7))*exp(-8*t)*0.63
			"whistle": wave = (sin(t*TAU*370)+0.4*sin(t*TAU*493))*exp(-5*t)*minf(1,24*t)*0.46
			"stone": wave = (sin(t*TAU*150)+rng.randf_range(-0.7,0.7))*exp(-65*t)*0.46
			"flag": wave = sin(t*TAU*580)*exp(-80*t)*0.6
			"hit": wave = (sin(t*TAU*76)+rng.randf_range(-0.5,0.5))*exp(-19*t)*0.55
			"gem": wave = sin(t*TAU*880)*exp(-18*t)*0.42 + sin(maxf(0,t-0.053)*TAU*1320)*exp(-12*maxf(0,t-0.053))*0.4
			"nugget": wave = (sin(t*TAU*1320)+0.5*sin(t*TAU*1980))*exp(-14*t)*0.45
			"undo": wave = sin(t*TAU*(520-900*t))*exp(-6*t)*0.45
			"buy": wave = sin(t*TAU*(660 if t<0.07 else 990))*exp(-9*t)*0.45
			"strike": wave = (sin(t*TAU*(58-30*t))+0.6*sin(t*TAU*41)+rng.randf_range(-0.45,0.45)*exp(-9*t))*minf(1,40*t)*exp(-6*t)*0.6
			"lift": wave = sin(t*TAU*(220 if t<0.08 else 330 if t<0.16 else 440))*exp(-5*t)*0.55
		bytes.encode_s16(i*2,roundi(clampf(wave,-1,1)*30000*minf(1,(length-t)*200)))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = rate
	clip.data = bytes
	return clip
