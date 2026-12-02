extends "res://tests/stage_1e_4b_2.gd"

var output:FileAccess
var serial:=0

func frames(r,count:int) -> void:
	for i in count:
		r._process(1.0/30)
		var a:Attempt=r.attempt
		output.store_csv_line(PackedStringArray([serial,a.tick,a.phase_time(),JSON.stringify(Paid.phases(a)),a.patrol.reversed,a.pulse_ticks,a.ghost_flight,a.moving,a.lives]))
		serial+=1
		await process_frame

func run() -> void:
	root.size=Vector2i(360,640)
	output=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
	output.store_csv_line(PackedStringArray(["frame","tick","phase_time","heads","reverse","pulse_ticks","ghost_flight","moving","lives"]))
	for item in ["reverse","ghost","pulse"]:
		open_board(54,Store.Inventory.ITEMS[item][0])
		var r=app.rush
		await frames(r,20)
		extra(r)
		r.select_item(item)
		await frames(r,16)
		r.buy_item()
		extra(r)
		r.select_item(item)
		if item=="ghost":
			await frames(r,16)
			r.on_tap(r.attempt.model.ids().filter(func(id):return r.attempt.model.can_exit(id))[0])
		await frames(r,333 if item=="pulse" else 70)
		clean_board()
	output.close()
	print("Rush expansion movie: %d frames, %d failures"%[serial,failures])
	quit(1 if failures else 0)
