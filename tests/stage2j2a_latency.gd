extends SceneTree

# Run the same two touchscreen releases on the baseline and the candidate.
const PATHS := {
	"A":[Vector2i(0,4),Vector2i(0,3)],
	"B":[Vector2i(2,4),Vector2i(2,3)],
	"C":[Vector2i(4,4),Vector2i(4,3)]}
var releases := 0

func _initialize() -> void:
	run.call_deferred()

func tap(board, id:String) -> int:
	var event:=InputEventScreenTouch.new()
	event.position=board.center(board.model.path_for(id)[0])
	event.pressed=true
	board.handle_pointer(event)
	event.pressed=false
	var start:=Time.get_ticks_usec()
	board.handle_pointer(event)
	return start

func run() -> void:
	root.size=Vector2i(405,720)
	for rush in [false,true]:
		var scene=load("res://scenes/rush_preview.tscn" if rush else "res://scenes/game.tscn").instantiate()
		if rush: scene.progress=preload("res://game/rush_progress.gd").new()
		root.add_child(scene)
		var board=scene.board
		board.tapped.connect(func(_id): releases+=1)
		var controller=scene.attempt if rush else board
		var decisions:=[]
		var frames:=[]
		var second_frames:=[]
		var accepted:=0
		for sample in 22:
			if rush: scene.start(0)
			else: scene.restart()
			board.model.load_level(Vector2i(5,5),PATHS)
			await RenderingServer.frame_post_draw
			await process_frame
			releases=0
			var start:=tap(board,"A")
			var decision:=Time.get_ticks_usec()-start
			var second:=tap(board,"B")
			var candidate:bool="flights" in controller
			var concurrent:bool=candidate and controller.flights.has("B")
			if releases==2 and not concurrent: push_error("Second tap did not start")
			for i in 8:
				await RenderingServer.frame_post_draw
				var moved:bool=controller.flights.A.distance>0 if candidate else controller.distance>0
				if moved:
					if sample>=2:
						decisions.append(decision)
						frames.append(Time.get_ticks_usec()-start)
						if concurrent and controller.flights.B.distance>0:
							accepted+=1
							second_frames.append(Time.get_ticks_usec()-second)
					break
		print(JSON.stringify({"rush":rush,"first_us":frames,"decision_us":decisions,"second_us":second_frames,"accepted":accepted}))
		scene.free()
	quit()
