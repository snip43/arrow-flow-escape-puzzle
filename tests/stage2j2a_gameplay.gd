extends "res://tests/stage_1e_4b_1.gd"

const LANES := {
	"A":[Vector2i(0,4),Vector2i(0,3)],
	"B":[Vector2i(2,4),Vector2i(2,3)],
	"C":[Vector2i(4,4),Vector2i(4,3)]}
const CROSS := {
	"A":[Vector2i(2,4),Vector2i(2,3)],
	"B":[Vector2i(0,1),Vector2i(1,1)],
	"C":[Vector2i(0,4),Vector2i(1,4)],
	"D":[Vector2i(4,2),Vector2i(4,3)]}

func touch(board,index:int,position:Vector2,down:bool) -> void:
	var e:=InputEventScreenTouch.new()
	e.index=index
	e.position=position
	e.pressed=down
	board.handle_pointer(e)

func tap_at(board,id:String) -> void:
	var pos:Vector2=board.center(board.model.path_for(id)[0])
	touch(board,0,pos,true)
	touch(board,0,pos,false)

func gestures(board) -> void:
	var p:Vector2=board.center(board.model.path_for("A")[0])
	var q:Vector2=board.center(board.model.path_for("B")[0])
	touch(board,0,p,true)
	touch(board,1,q,true)
	var drag:=InputEventScreenDrag.new()
	drag.index=1
	drag.position=q+(q-p)*.25
	board.handle_pointer(drag)
	touch(board,1,drag.position,false)
	touch(board,0,p,false)
	check(board.zoom_factor>1,"pinch zoom")
	var old:Vector2=board.pan
	touch(board,0,p,true)
	drag.index=0
	drag.position=p+Vector2(55,0)
	board.handle_pointer(drag)
	touch(board,0,drag.position,false)
	check(old!=board.pan,"pan after zoom")
	board.reset_view()

func style(strip) -> Array:
	var result:=[]
	for slot in strip.slots:
		result.append([slot.get_global_rect(),slot.disabled,slot.modulate,slot.get_node("Art").modulate,
			slot.get_node("Stock").text,slot.get_theme_stylebox("normal"),slot.theme_type_variation])
	return result

func busy(scene,controller) -> void:
	var board=scene.board
	var strip=scene.strip
	var initial:=style(strip)
	var before:=store.last_snapshot.duplicate(true)
	gestures(board)
	check(controller.flights.is_empty(),"gestures launch nothing")
	for id in ["A","A","B","C"]: tap_at(board,id)
	check(controller.flights.size()==3,"three launches, duplicate ignored")
	check(initial==style(strip),"stable strip during flight")
	for button in strip.slots: button.pressed.emit()
	check(strip.wait_label.visible and not strip.wait_timer.is_stopped(),"single inline wait notice")
	check(before==store.last_snapshot and not app.boosters.visible,"no busy debit")
	if scene!=app.game: check(not scene.panel.visible,"busy special window stays closed")

func stop_classic(game) -> void:
	for f in game.board.flights.values():
		f.tween.pause()
		f.tween.custom_step(2.0)

func classic() -> void:
	store=Fixture.make_store()
	check(Fixture.seed_profile(store,1,250),"Classic fixture")
	mount()
	app.open_level(2)
	var g=app.game
	var b=g.board
	for theme in ["dark","light"]:
		app.open_settings()
		app.change_display("appearance",theme)
		app.close_settings()
		check(app.display.values.appearance==theme,"theme applied "+theme)
		g.restart()
		b.model.load_level(Vector2i(5,5),LANES)
		await settle()
		busy(g,b)
		app.open_settings()
		for f in b.flights.values(): check(not f.tween.is_running(),"all paused")
		app.close_settings()
		for f in b.flights.values(): check(f.tween.is_running(),"all resumed")
		g.restart()
		check(b.flights.is_empty(),"restart clears Classic")
	b.model.load_level(Vector2i(5,5),CROSS)
	tap_at(b,"C")
	check(g.lives==2 and b.flights.is_empty(),"stationary obstacle costs one")
	tap_at(b,"A")
	for id in ["B","C"]: tap_at(b,id)
	check(g.lives==2 and b.flights.size()==1 and g.strip.wait_label.visible,"cross and dependency rejected")
	stop_classic(g)
	check(g.removed_ids==["A"] and b.flights.is_empty(),"no queued move")
	tap_at(b,"C")
	check(b.flights.has("C"),"fresh tap after clearance")
	g.restart()
	b.model.load_level(Vector2i(5,5),CROSS)
	tap_at(b,"B")
	tap_at(b,"D")
	for i in 3: tap_at(b,"C")
	check(g.lives==0 and b.flights.is_empty() and g.state==g.Attempt.FAILED,"one failure cancels all")
	g.restart()
	var balance:int=app.session.coins
	var wins:=[]
	g.completed.connect(func(id): wins.append(id))
	g.model.load_level(Vector2i(5,5),LANES)
	for id in LANES: tap_at(b,id)
	stop_classic(g)
	var after:=store.last_snapshot.duplicate(true)
	check(wins==[2] and b.flights.is_empty() and app.session.coins>balance and app.session.completed_count()==2,"one win and reward")
	app.level_completed(2,g)
	check(after==store.last_snapshot,"repeat win callback inert")
	g.restart()
	var blocked:String=g.model.ids().filter(func(id):return not g.model.can_exit(id))[0]
	app.buy_hint(g.generation,g)
	var legacy_hint:String=b.hinted
	tap_at(b,legacy_hint)
	g.move(blocked)
	check(g.board.flights.has(legacy_hint) or g.lives==2,"legacy checkpoint stays usable during first exit")
	stop_classic(g)
	check(store.last_snapshot.checkpoint.removed.has(legacy_hint),"legacy hint exit commits")
	g.restart()
	g.strip.slots[0].pressed.emit()
	check(store.last_snapshot.inventory.stock.hint==0 and g.board.hinted!="","Classic hint spent once")
	var receipt=store.last_snapshot.inventory.receipt
	var target:String=g.board.hinted
	tap_at(g.board,target)
	app.request_back()
	check(app.confirmation.visible and not g.animation.is_running(),"paid Back pauses exit")
	app.cancel_back()
	check(g.animation.is_running(),"cancel resumes exit")
	stop_classic(g)
	mount()
	check(app.game.removed_ids.has(target) and receipt==store.last_snapshot.inventory.receipt,"restore paid Classic")
	app.game.strip.slots[0].pressed.emit()
	check(app.boosters.purchase=="hint","zero stock quote")
	app.booster_back()
	app.booster_back()
	var coins:int=app.session.coins
	app.open_boosters()
	app.select_booster("hint")
	app.confirm_booster_purchase()
	app.confirm_booster_purchase()
	check(app.session.coins==coins-30 and store.last_snapshot.inventory.stock.hint==1,"cancel and one purchase")
	clean_board()

func rush_case() -> void:
	open_board(0,250)
	var r=app.rush
	var a=r.attempt
	for theme in ["light","dark"]:
		app.open_settings()
		app.change_display("appearance",theme)
		app.close_settings()
		check(app.display.values.appearance==theme,"theme applied "+theme)
		r.start(0)
		a.model.load_level(Vector2i(5,5),LANES)
		await settle()
		busy(r,a)
		r.freeze(true)
		a.advance(.1)
		check(a.tick==0,"Rush pause")
		r.freeze(false)
		a.advance(.1)
		check(a.tick==12 and a.flights.size()==3 and a.flights.B.distance>0,"one shared clock")
		r.start(0)
		check(a.flights.is_empty(),"Rush restart")
	a.model.load_level(Vector2i(5,5),CROSS)
	tap_at(r.board,"C")
	check(a.lives==2 and a.state==a.State.ACTIVE,"Rush obstacle")
	tap_at(r.board,"A")
	tap_at(r.board,"B")
	tap_at(r.board,"C")
	check(a.flights.size()==1 and a.lives==2,"Rush crossing and dependency")
	var results:=[]
	r.outcome.connect(func(won): results.append(won))
	r.start(0)
	a.model.load_level(Vector2i(5,5),LANES)
	a.lives=1
	for id in LANES: tap_at(r.board,id)
	a.advance(2)
	check(results==[false] and a.lives==0 and a.flights.is_empty(),"patrol hit ends group once")
	r.start(0)
	a.model.load_level(Vector2i(5,5),LANES)
	for id in LANES: tap_at(r.board,id)
	a.advance(2)
	var hits:=[]
	for id in LANES:
		var solo:=Attempt.new()
		solo.reset(0)
		solo.model.load_level(Vector2i(5,5),LANES)
		solo.launch(id,solo.generation)
		solo.advance(2)
		if solo.lives==2: hits.append(id)
	print("Patrol returns: ",hits," group: ",a.model.ids()," lives: ",a.lives)
	check(hits.size()>0 and hits.size()<3 and a.model.ids()==hits and a.lives==3-hits.size() and a.tick==240,"each real patrol contact costs one; independent exits match solo")
	r.start(0)
	a.model.load_level(Vector2i(5,5),LANES)
	tap_at(r.board,hits.front())
	tap_at(r.board,"C")
	a.advance(2)
	check(a.lives==2 and a.model.ids().has(hits.front()) and not a.model.ids().has("C"),"one hit while peer exits")
	r.start(0)
	a.model.load_level(Vector2i(5,5),LANES)
	a.advance(3)
	for id in LANES: tap_at(r.board,id)
	a.advance(2)
	check(a.state==a.State.WON and results==[false,true] and r.progress.count==1,"Rush victory published once")
	r.start(0)
	r.strip.slots[3].pressed.emit()
	check(a.paused and r.panel.visible,"special panel pause")
	r.select_item("freeze")
	r.panel_back()
	r.panel_back()
	check(not a.paused and store.last_snapshot.coins==250,"cancel Rush purchase")
	buy(r,"freeze")
	use(r,"freeze")
	var paid_before:=store.last_snapshot.duplicate(true)
	r.on_tap("A")
	var first:=store.rush_board()
	r.on_tap("C")
	var projected:=store.rush_board()
	check(projected!=first and a.flights.size()==2 and "C" not in projected.remaining,"paid group checkpoint")
	mount()
	r=app.rush
	r.set_process(false)
	check(r.paid and app.base_snapshot==store.last_snapshot and Paid.snapshot(r.attempt)==projected and store.last_snapshot.inventory.stock==paid_before.inventory.stock and store.last_snapshot.coins==200,"paid restore with same inventory and clock")
	r.on_tap("B")
	check(not r.attempt.flights.is_empty(),"launch after recovery")
	r.leave()
	check(r.attempt.flights.is_empty(),"Rush exit clear")
	clean_board()

func run() -> void:
	await classic()
	await rush_case()
	print("2J.2A: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
