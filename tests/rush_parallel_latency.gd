extends "res://tests/stage2j2a_gameplay.gd"

func release_at(board,id:String) -> int:
	var pos:Vector2=board.center(board.model.path_for(id)[0])
	touch(board,0,pos,true)
	var start:=Time.get_ticks_usec()
	touch(board,0,pos,false)
	return start

func run() -> void:
	root.size=Vector2i(405,720)
	open_board(0,2000)
	var r=app.rush
	var a:Attempt=r.attempt
	var samples:=[]
	for i in 22:
		r.set_process(false)
		if i: r.start(0)
		buy(r,"freeze")
		use(r,"freeze")
		# Let the panel close and a real quarter-second of idle paid play
		# (including persistent clock writes) elapse before both releases.
		r.set_process(true)
		await create_timer(.25).timeout
		await RenderingServer.frame_post_draw
		await process_frame
		var first:=release_at(r.board,"A")
		var accepted_a:=Time.get_ticks_usec()-first
		var second:=release_at(r.board,"C")
		var accepted_c:=Time.get_ticks_usec()-second
		check(a.flights.size()==2 and store.rush_clock.frames==2,"two durable releases")
		for frame in 8:
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			if a.flights.size()==2 and a.flights.A.distance>0 and a.flights.C.distance>0:
				if i>=2: samples.append([accepted_a,accepted_c,now-first,now-second])
				break
		r.set_process(false)
		check(store.rush_board().remaining==["B"],"both exits persisted")
		while a.state==a.State.MOVING: a.advance(1.0/a.HZ)
	check(samples.size()==20,"20 paired samples")
	clean_board()
	print(JSON.stringify({"columns_us":["decision_A","decision_C","draw_A","draw_C"],"samples":samples,"checks":checks,"failures":failures}))
	quit(1 if failures else 0)
