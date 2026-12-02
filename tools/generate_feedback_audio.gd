extends SceneTree

# Original score and synthesis. Each note is [onset, MIDI pitch, duration, gain].
const RATE := 22050
const FOLDER := "res://audio/"

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	# These short melodic signatures are separate from the original six assets.
	var motifs := {"hint":[76,83],"portal":[59,66,78],"eraser":[72,64,57],
		"freeze":[86,81,86],"slow":[67,62],"shield":[48,55,60],
		"reverse":[74,69,74],"ghost":[79,82],"pulse":[52,64,76],
		"achievement":[67,71,74,83]}
	for key in motifs:
		var signature := []
		for i in motifs[key].size():
			signature.append([i*0.058,motifs[key][i],0.16,0.16])
		if not bake(key,0.18+0.058*(signature.size()-1),signature,false):
			quit(1)
			return
	if "--signatures-only" in OS.get_cmdline_user_args():
		print("Generated %d original effect signatures" % motifs.size())
		quit(0)
		return
	var cues := {
		"click": [0.09, [[0,74,0.075,0.17]]],
		"exit": [0.23, [[0,69,0.13,0.20],[0.075,76,0.14,0.14]]],
		"blocked": [0.19, [[0,48,0.10,0.23],[0.075,43,0.11,0.19]]],
		"victory": [0.69, [[0,62,0.23,0.20],[0.13,66,0.24,0.19],[0.28,69,0.38,0.18]]],
		"reward": [0.34, [[0,81,0.18,0.15],[0.11,86,0.21,0.13]]]
	}
	for key in cues:
		if not bake(key,cues[key][0],cues[key][1],false): quit(1); return
	var notes := []
	var chords := [[50,57,64,66],[47,54,61,62],[43,50,57,59],[45,52,59,62]]
	for bar in chords.size():
		for i in 4:
			notes.append([bar*4.0+i*0.5,chords[bar][i],2.35,0.09])
		notes.append([bar*4.0+2.6,chords[bar][2]+12,1.25,0.055])
	quit(0 if bake("music",16.0,notes,true) else 1)

func bake(key: String, seconds: float, notes: Array, looped: bool) -> bool:
	var samples := PackedFloat32Array()
	samples.resize(roundi(seconds*RATE))
	for note in notes:
		var freq := 440.0*pow(2.0,(note[1]-69)/12.0)
		var length := roundi(note[2]*RATE)
		var first := roundi(note[0]*RATE)
		for i in length:
			var t := float(i)/RATE
			var phase := TAU*freq*t
			var attack := 0.12 if looped else 0.008
			var env := minf(1.0,t/attack)*pow(1.0-float(i)/length,2.0)
			samples[first+i] += note[3]*env*(sin(phase)+0.2*sin(2.0*phase))
	var bytes := PackedByteArray()
	bytes.resize(samples.size()*2)
	for i in samples.size(): bytes.encode_s16(2*i,roundi(samples[i]*32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	if looped:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = samples.size()
	return ResourceSaver.save(wav,FOLDER+key+".res")==OK
