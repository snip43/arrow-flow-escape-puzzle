extends SceneTree

const Guard = preload("res://game/profile_write_guard.gd")

func _initialize() -> void:
	var missing := "arrow-flow: kill: 1234: No such process\n"
	var cases := [
		[1234, 1, missing, true],
		[1234, 0, "", false],
		[1234, 0, missing, false],
		[1234, 1, "arrow-flow: kill: 1234: Operation not permitted", false],
		[1234, 1, "kill: Unknown signal '(null)'", false],
		[1234, 1, "", false],
		[1234, 127, missing, false],
		[1234, -1, missing, false],
		[5678, 1, missing, false],
		[1234, 1, "unexpected\n" + missing, false],
		[0, 1, missing, false],
		[2147483648, 1, "arrow-flow: kill: 2147483648: No such process", false],
	]
	var failures := 0
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var data = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
		if not data is Dictionary:
			push_error("Missing UID probe capture")
			quit(1)
			return
		for name in ["self", "live", "occupied_old_token", "foreign", "retired", "unknown"]:
			if not data.has(name):
				push_error("Missing Huawei observation: " + name)
				quit(1)
				return
			var observation: Dictionary = data[name]
			cases.append([int(observation.pid), int(observation.status), observation.diagnostic, name == "retired"])
	for row in cases:
		if Guard.android_reports_missing(row[0], row[1], row[2]) != row[3]:
			push_error("Unexpected liveness decision for " + str(row))
			failures += 1
	print("Android PID diagnostics: %d checks, %d failures" % [cases.size(), failures])
	quit(1 if failures else 0)
