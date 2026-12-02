extends SceneTree

# ADB chooses a wide collision window from the same swept-body function used
# by the game. Android still has to commit, render and restore its own result.
const A:=preload("res://game/rush_attempt.gd")
func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1:
		quit(2)
		return
	var a:=A.new()
	a.reset(54)
	var id: String=a.model.ids()[0]
	var motion:=a.Motion.new(a.model.path_for(id),a.model.size)
	var duration:float=(motion.travel+.75)/a.EXIT_SPEED
	var period:=roundi(a.patrol.perimeter/a.patrol.speed*a.HZ)
	var hits:=[]
	for tick in period:
		if a.patrol.swept(motion,0,float(tick)/a.HZ,duration,a.EXIT_SPEED):hits.append(tick)
	var file:=FileAccess.open(args[0],FileAccess.WRITE)
	if file==null:
		quit(2)
		return
	file.store_string(JSON.stringify({"board":a.Boards.IDS[54],"target":id,"period":period,"hit_ticks":hits}))
	file.close()
	print("Contact map ",hits.size(),"/",period)
	quit(0 if hits.size()>120 else 1)
