extends "res://tests/stage2_views.gd"

func stage_id() -> String: return "stage2_boards"

func screens() -> void:
	app.open_level(2)
	var g=app.game
	var rect:Rect2=g.strip.get_global_rect()
	var snapshot:Dictionary=store.last_snapshot.duplicate(true)
	await shot("classic-before")
	var target:String=g.catalog.get_level(2).solution[0]
	g.move(target)
	check(g.state==g.Attempt.EXITING,"classic in flight")
	g.animation.pause()
	var crop:=await visible_strip(g.strip,rect,"classic-moving")
	g.strip.activate(0)
	check(not app.boosters.visible and snapshot==store.last_snapshot,"classic flight cannot consume inventory")
	g.animation.play()
	g.animation.custom_step(30)
	await visible_strip(g.strip,rect,"classic-after")
	check(g.state==g.Attempt.ACTIVE and not g.strip.slots[0].disabled,"classic enabled after flight")
	app.back()
	app.show_menu()
	app.open_rush()
	app.rush_hub.play()
	var r=app.rush
	r.set_process(false)
	rect=r.strip.get_global_rect()
	await shot("rush-before")
	var id:String=r.attempt.model.ids().filter(func(key): return r.attempt.model.can_exit(key))[0]
	r.on_tap(id)
	check(r.attempt.state==r.attempt.State.MOVING,"rush in flight")
	await visible_strip(r.strip,rect,"rush-moving")
	check(r.strip.slots[0].disabled,"rush inventory locked during flight")
	for tick in 600:
		if r.attempt.state!=r.attempt.State.MOVING: break
		r.attempt.advance(1.0/120)
	r.refresh()
	await visible_strip(r.strip,rect,"rush-after")
	check(not r.strip.slots[0].disabled and crop>0,"rush inventory reenabled")
	app.leave_rush_board(false)
	app.show_menu()

func visible_strip(strip:Control,rect:Rect2,id:String) -> int:
	check(strip.is_visible_in_tree() and strip.get_global_rect()==rect,"stable visible strip "+id)
	await shot(id)
	var img:=view.get_texture().get_image()
	var scale:=Vector2(view.size)/Vector2(view.size_2d_override)
	var px:=Rect2i(Rect2(rect.position*scale,rect.size*scale))
	var count:=0
	for y in range(px.position.y+3,px.end.y-3,2):
		for x in range(px.position.x+3,px.end.x-3,2):
			var c:=img.get_pixel(x,y)
			if c.s>.5 and c.v>.65: count+=1
	check(count>30,"colored item pixels actually drawn "+id)
	return count

