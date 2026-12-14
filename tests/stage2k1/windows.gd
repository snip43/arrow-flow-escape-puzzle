extends SceneTree

# Measure unboosted flight clearance independently of the launch scheduler.
const Rush := preload("res://game/rush_attempt.gd")
const N := 240
const REFINEMENTS := 6

func safe(patrol, motion, time:float) -> bool:
	return not patrol.swept(motion,0.0,time,(motion.travel+.75)/Rush.EXIT_SPEED,Rush.EXIT_SPEED)

func measure(b:Dictionary, path:Array) -> Dictionary:
	var patrol := Rush.Patrol.new(b)
	var motion := Rush.Motion.new(path,b.size)
	var step:float = b.lap/N
	var mask := ""
	for i in N:
		mask += "1" if safe(patrol,motion,i*step) else "0"
	var boundaries := []
	for i in N:
		if mask[i] == mask[i-1]: continue
		var opens := mask[i]=="1"
		var hi := step*(i if i>0 else N)
		var lo := hi-step
		for k in REFINEMENTS:
			var mid := (lo+hi)*.5
			if safe(patrol,motion,mid)==opens: hi=mid
			else: lo=mid
		var center := (lo+hi)*.5
		var sides := [safe(patrol,motion,center-1.0/Rush.HZ),safe(patrol,motion,center+1.0/Rush.HZ)]
		if sides != [not opens,opens]: return {}
		boundaries.append([opens,hi if opens else lo])
	var best := 0.0
	for i in boundaries.size():
		if not boundaries[i][0]: continue
		var end:float = boundaries[(i+1)%boundaries.size()][1]
		best=maxf(best,fposmod(end-boundaries[i][1],b.lap))
	if best<=0: return {}
	return {"mask":mask,"transitions":boundaries,"best":best}

func _initialize() -> void:
	var pilot := OS.get_cmdline_user_args().has("pilot")
	var dest := OS.get_environment("PILOT_OUT")
	var result := {}
	for id in [20,55,100]:
		var b:Dictionary = Rush.Boards.BOARDS[id-1]
		if pilot:
			b=load("res://tests/stage2k1/boards.gd").get_board("Rush",id,true)
		var windows := {}
		for key in b.paths:
			var sample := measure(b,b.paths[key])
			if sample.is_empty():
				printerr("Unresolved window ",id," ",key)
				quit(1)
				return
			windows[key]=sample
		result[str(id)]=windows
		print("Window checks ",id," arrows ",windows.size())
	var file:=FileAccess.open(dest.path_join("pilot-windows.json" if pilot else "original-windows.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(result))
	file.close()
	print("WINDOWS OK")
	quit()
