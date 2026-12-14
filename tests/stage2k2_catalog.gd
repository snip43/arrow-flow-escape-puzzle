extends "res://tests/stage2k_audit.gd"

# Coarse masks retain the 2K sampling grid. Bisect detected edges and measure
# the inner span, including intervals that cross the start of the lap.
func window(b:Dictionary,key:String,mask:String) -> float:
	var patrol:=Rush.Patrol.new(b)
	var motion:=Rush.Motion.new(b.paths[key],b.size)
	var duration:float=(motion.travel+.75)/Rush.EXIT_SPEED
	var edges:=[]
	for i in PHASES:
		if mask[i]==mask[i-1]: continue
		var opens:=mask[i]=="1"
		var hi:float=(PHASES if i==0 else i)*b.lap/PHASES
		var lo:float=hi-b.lap/PHASES
		for j in 8:
			var mid:float=(hi+lo)*.5
			if patrol.swept(motion,0,mid,duration,Rush.EXIT_SPEED)==opens: lo=mid
			else: hi=mid
		edges.append([opens,hi if opens else lo])
	var width:=0.0
	for i in edges.size():
		if edges[i][0]: width=maxf(width,fposmod(edges[(i+1)%edges.size()][1]-edges[i][1],b.lap))
	return width

func _initialize() -> void:
	var c:=Catalog.new(2)
	var old:=Catalog.new(1)
	var signatures:={}
	var rows:=[]
	var root_dir:=OS.get_environment("K2")
	if c.entries().size()!=100 or Rush.Boards.current.size()!=100:
		printerr("Invalid v2 catalog ",c.entries().size()," ",Rush.Boards.current.size()," hashes ",FileAccess.get_sha256(Catalog.V2_FILE)," ",FileAccess.get_sha256(Rush.Boards.V2_FILE))
		quit(1)
		return
	for mode in ["Classic","Rush"]:
		for id in range(1,101):
			var b:Dictionary=c.get_level(id) if mode=="Classic" else Rush.Boards.at(id-1,2)
			if not b.has("paths"):
				printerr(mode,id," ",b)
				quit(1)
				return
			var graph:=Solver.solve(b.size,b.paths)
			var sig:=Metrics.signature(b.size,b.paths)
			var other:Dictionary=old.get_level(id) if mode=="Classic" else Rush.Boards.at(id-1,1)
			if not graph.solvable or not Solver.replay(b.size,b.paths,graph.solution) or signatures.has(sig) or b.size!=other.size or b.paths.size()!=other.paths.size():
				printerr("Geometry failure ",mode,id)
				quit(1)
				return
			signatures[sig]=true
			var row:={"id":id,"mode":mode,"signature":sig,"graph":graph,"w":b.size.x,"h":b.size.y,
				"paths":{},"changed":b.paths!=other.paths or b.get("lap")!=other.get("lap")}
			for k in b.paths:
				if not other.paths.has(k) or b.paths[k].size()!=other.paths[k].size():
					printerr("Shape budget ",mode,id)
					quit(1)
					return
				row.paths[k]=b.paths[k].map(func(p):return [p.x,p.y])
			if mode=="Classic":
				row.tier=b.tier
			else:
				for k in ["lap","length","radius","phase","second_phase"]:
					if b.has(k): row[k]=b[k]
				row.masks=patrol_samples(b)
				row.windows={}
				var index:=0
				for key in b.paths:
					var span:=window(b,key,row.masks[index])
					if span<3.4 or (id==55 and span<3.5):
						printerr("Window ",id," ",key," ",span)
						quit(1)
						return
					row.windows[key]=span
					index+=1
				row.serial=play(id-1,graph.solution,false)
				row.parallel=play(id-1,graph.solution,true)
				if row.serial.is_empty() or row.parallel.is_empty() or (id==55 and row.parallel.idle>1.5):
					printerr("Rush failed ",id)
					quit(1)
					return
			rows.append(row)
			if id%10==0:
				var file:=FileAccess.open(root_dir.path_join("measured.json"),FileAccess.WRITE)
				file.store_string(JSON.stringify(rows))
				file.close()
				print(mode," ",id," verified")
	print("200 v2 boards, 200 Rush wins, no lives lost")
	quit()
