extends SceneTree

const Fixture := preload("res://tests/save_fixture.gd")
const Progress := preload("res://game/rush_progress.gd")
class Probe extends Progress:
	var boundary: String
	var marker: String
	func hold() -> void:
		var file := FileAccess.open(marker+".part",FileAccess.WRITE)
		file.store_string(str(OS.get_process_id()))
		file.close()
		if DirAccess.rename_absolute(marker+".part",marker)!=OK: return
		while true: OS.delay_msec(50)
	func publish(tmp: String,path: String) -> bool:
		if boundary=="before": hold()
		var result := super.publish(tmp,path)
		if result and boundary=="after": hold()
		return result

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=4 or not Fixture.valid(args[1]): quit(2); return
	var fixture := Fixture.Store.new(args[1])
	var p := Progress.new(fixture.directory)
	match args[0]:
		"writer":
			if not p.complete(0): quit(3); return
			var probe := Probe.new(fixture.directory)
			probe.boundary=args[2]
			probe.marker=args[3]
			probe.complete(1)
			quit(4)
		"read":
			p.restore()
			var expected := 1 if args[2]=="before" else 2
			if p.count!=expected or p.revision!=expected: quit(5); return
			print("Recovered prefix ",p.count," PID ",OS.get_process_id())
			quit(0)
		"cleanup": quit(0 if Fixture.clean(fixture) else 6)
		_: quit(2)
