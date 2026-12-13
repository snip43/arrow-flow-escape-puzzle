extends "res://tests/stage2j_ui.gd"

func layout_pass() -> void:
	for i in 4: await process_frame

func look(locale:String,tone:String) -> void:
	app.display.write_option("language",locale)
	app.Language.install(locale)
	app.display.write_option("appearance",tone)
	app.update_appearance()
	app.show_menu()
	theme_name=tone

func run() -> void:
	view.size_2d_override_stretch=true
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	size_view(Vector2i(405,720))
	store=Fixture.make_store()
	check(Fixture.seed_profile(store,1,95),"fixture")
	store.restore()
	check(store.ensure_inventory(),"fixture inventory")
	mount()
	look("ru","light")
	app.open_shop()
	await layout_pass()
	var shop=app.shop
	print("P01 card=",shop.cards.slow.size," cols=",shop.sections.shop_rush[1].columns," view=",view.size)
	var suite:=OS.get_cmdline_user_args()
	var insets:=preload("res://ui/safe_layout.gd").mobile_margins(Vector2(1080,2400),Rect2(0,0,360,800),Rect2(0,47,360,720))
	check(insets==Vector4(48,163,48,111),"P12 cutout")
	check(app.settings.get_node("Layout/Version").text.ends_with("0.1.1"),"P12 version")
	app.request_back()
	if suite.has("all") or suite.has("shop"): await test_shop()
	if suite.has("all") or suite.has("medals"): await test_medals()
	if suite.has("all") or suite.has("rush"): await test_rush()
	if suite.has("all") or suite.has("classic"): await test_classic()
	var disk=Store.new(store.directory.get_file())
	disk.restore()
	check(disk.last_snapshot==store.last_snapshot,"profile reopened")
	app.free()
	for owner in [store,rush_files,preference_files]: check(Fixture.clean(owner),"clean isolated profile")
	print("STAGE 2J.3: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func test_shop() -> void:
	var shop=app.shop
	for pair in [["ru","light"],["en","dark"],["zh_CN","light"]]:
		look(pair[0],pair[1])
		app.open_shop()
		await layout_pass()
		for id in shop.cards:
			var card:Button=shop.cards[id]
			var title:Label=shop.titles[id]
			var count:Label=shop.counts[id]
			if id=="slow": print(pair, title.get_rect(),count.get_rect(),card.get_node("Buy").get_rect())
			check(card.size.y==308 and card.size.x>=290 and shop.sections.shop_rush[1].columns==3,"P01 card "+id)
			check(title.get_combined_minimum_size().x<=card.size.x and title.get_rect().end.y<=count.position.y and count.get_rect().end.y<=card.get_node("Buy").position.y,"P01 spacing "+id+pair[0])
		if pair[0]=="ru": await shot("shop")
		for tab in ["Classic","Rush","All"]:
			shop.set_filter(tab)
			check(shop.cards.values().filter(func(c):return c.is_visible_in_tree()).size()=={"All":9,"Classic":3,"Rush":6}[tab],"P01 filter "+tab)
			check(shop.sections.shop_rush[0].visible==(tab=="All") and shop.sections.shop_common[0].visible==(tab=="All"),"section headers")
		app.request_back()
	look("ru","light")
	app.open_shop()
	var before:=store.last_snapshot.duplicate(true)
	shop.cards.shield.pressed.emit()
	check(shop.confirm.disabled and "5" in shop.question.text,"P02 shortfall")
	shop.confirm.pressed.emit()
	app.request_back()
	check(before==store.last_snapshot,"no debit")
	shop.cards.hint.pressed.emit()
	shop.confirm.pressed.emit()
	shop.confirm.pressed.emit()
	check(store.last_snapshot.coins==65 and store.last_snapshot.inventory.stock.hint==2,"P02 one purchase")
	app.request_back()
	print("P01 P02 shop done")

func medal_layout() -> void:
	var group=app.collection
	var earned:Array=app.album.earned(app.album.values)
	check(group.grid.columns==2 and group.grid.get_child_count()==21,"P03 all medals")
	for cell in group.grid.get_children():
		var badge=cell.get_node("Art")
		var labels:=Array(cell.find_children("*","Label",false,false))
		check(badge.texture!=null and badge.earned==(String(cell.name) in earned) and cell.has_node("Check")==badge.earned and cell.has_node("Replay")==badge.earned,"P03 status "+cell.name)
		if cell.name=="first_1": print("MEDAL ",cell.size,labels.map(func(l):return l.get_rect()))
		check(labels.size()==3 and labels.all(func(l):return l.text!="" and l.get_rect().end.y<=cell.size.y+1) and labels[0].get_rect().end.y<=labels[1].position.y+1 and labels[1].get_rect().end.y<=labels[2].position.y+1,"P03 text "+cell.name)
		check(badge.profile.size()==3 and badge.get_rect().end.y<=labels[0].position.y+1,"P04 "+cell.name)
	group.scroll.scroll_vertical=100000
	await layout_pass()
	check(group.grid.get_child(-1).get_global_rect().end.y<=group.scroll.get_global_rect().end.y+1,"last row")
	group.scroll.scroll_vertical=0
	await layout_pass()

func animate_pair(one:String,two:String,id:String) -> void:
	var group=app.collection
	var a=group.grid.get_node(one)
	var b=group.grid.get_node(two)
	group.scroll.scroll_vertical=maxi(0,int(a.position.y)-20)
	await layout_pass()
	for cell in [a,b]:
		cell.get_node("Replay").pressed.emit()
		check(cell.get_node("Art").motion!=null,"P04 animation "+cell.name)
	await shot(id)

func test_medals() -> void:
	var group=app.collection
	look("ru","light")
	app.open_collection()
	await layout_pass()
	await medal_layout()
	await shot("locked")
	var closed=group.grid.get_node("classic_100/Art")
	closed.play()
	check(closed.motion==null,"locked medal ignored")
	app.request_back()
	var seq:int=app.album.begin("classic",false)
	app.album.finish("classic",seq,true,1,true,10,9,false)
	check(group.toast.visible and group.waiting.size() in [1,2] and group.toast.mouse_filter==Control.MOUSE_FILTER_IGNORE and group.toast.position.y>=44,"P05 real award queue")
	var first=group.award.texture
	await create_timer(1.24).timeout
	check(group.toast.visible and group.award.texture!=first,"sequential notices")
	group.cancel_effects()
	check(app.album.transact(func(row):
		for key in app.album.THRESHOLDS: row[key]=app.album.THRESHOLDS[key].back()),"isolated full album")
	check(group.waiting.size()<=3 and group.overflow>0,"bounded batch")
	group.cancel_effects()
	var profile:=store.last_snapshot.duplicate(true)
	var original:Dictionary=app.album.values.duplicate(true)
	var slots:=[FileAccess.get_sha256(app.album.slot(0)),FileAccess.get_sha256(app.album.slot(1))]
	for pair in [["ru","light"],["ru","dark"],["en","light"],["zh_CN","dark"]]:
		look(pair[0],pair[1])
		if pair[1]=="dark": size_view(Vector2i(414,920))
		else: size_view(Vector2i(405,720))
		app.open_collection()
		await layout_pass()
		await medal_layout()
		if pair[0]=="ru":
			if pair[1]=="light":
				await animate_pair("first_1","classic_10","cup-medal")
				await animate_pair("classic_100","rush_10","crown-bolt")
			else:
				await animate_pair("rush_50","rush_100","rocket-prism")
				await animate_pair("clean_1","best_3","shield-stars")
			group.scroll.scroll_vertical=0
			await layout_pass()
			var cell=group.grid.get_child(0)
			var badge=cell.get_node("Art")
			var bounds:Rect2=cell.get_rect()
			for i in 12: cell.get_node("Replay").pressed.emit()
			check(group.active.size()==1 and badge.motion!=null and bounds==cell.get_rect(),"P05 repeat bounded")
			for i in [1,2]: group.grid.get_child(i).get_node("Replay").pressed.emit()
			check(group.active.size()==2 and badge.motion==null,"P06 concurrency")
			group.scroll.scroll_vertical=900
			check(group.active.is_empty(),"P06 stop on scroll")
			group.scroll.scroll_vertical=0
			group.replay(badge)
			group._notification(NOTIFICATION_APPLICATION_PAUSED)
			check(badge.motion==null,"P06 pause")
			group.replay(badge)
			app.update_appearance()
			check(badge.motion==null,"P06 theme")
			group.replay(badge)
			await create_timer(.95).timeout
			check(badge.motion==null and badge.phase==0,"effect ends")
			group.replay(badge)
		app.request_back()
		check(group.active.is_empty() and not group.visible,"P06 closed")
		check(group.grid.get_child_count()==21 and group.toast.get_child_count()==1,"P06 bounded node count")
	check(original==app.album.values and slots==[FileAccess.get_sha256(app.album.slot(0)),FileAccess.get_sha256(app.album.slot(1))] and profile==store.last_snapshot,"P05 no rewrites")
	print("P03 P04 P05 P06 medals done")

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

func stop_classic(game) -> void:
	for f in game.board.flights.values():
		f.tween.pause()
		f.tween.custom_step(2.0)


func test_rush() -> void:
	size_view(Vector2i(405,720))
	look("ru","light")
	app.open_rush()
	app.rush_hub.play()
	var r=app.rush
	r.set_process(false)
	var a=r.attempt
	var p=r.panel
	await layout_pass()
	a.model.load_level(Vector2i(5,5),LANES)
	gestures(r.board)
	a.model.load_level(Vector2i(5,5),CROSS)
	for id in ["A","B","C"]: tap_at(r.board,id)
	check(a.flights.size()==1 and a.lives==3,"P11 Rush conflicts")
	r.start(0)
	r._process(0)
	r._process(3)
	r.open_panel()
	await layout_pass()
	check(p.grid.columns==3 and p.buttons.values().filter(func(b):return b.visible).size()==6 and a.paused,"P09 layout")
	for b in p.buttons.values():
		if not b.visible: continue
		var action=b.get_node("Action")
		check(action.get_node("Row/Caption").get_rect().end.x<=action.size.x and b.get_node("Title").size.x<=b.size.x,"P09 action fits "+b.name)
		check(not b.get_node("Stock").visible and action.get_node("Row/Coin").visible and action.get_node("Row/Caption").text.contains(str(p.Inventory.ITEMS[b.name][0])),"zero stock and price "+b.name)
	r.select_item("pulse")
	var money:int=store.last_snapshot.coins
	check(p.confirm.disabled and p.message.text.contains(str(200-money)),"shortfall")
	p.confirm.pressed.emit()
	check(money==store.last_snapshot.coins,"disabled purchase")
	app.request_back()
	app.request_back()
	check(not p.visible and not a.paused,"P09 Back")
	buy(r,"freeze")
	r.open_panel()
	check(p.buttons.freeze.get_node("Stock").visible and p.buttons.freeze.get_node("Action/Row/Caption").text==tr("Apply"),"P09 owned")
	await shot("rush-items")
	p.buttons.freeze.pressed.emit()
	r._process(0)
	check(r.paid and store.last_snapshot.inventory.stock.freeze==0 and store.last_snapshot.coins==money-50,"P09 use")
	var strip_style:=style(r.strip)
	var paid:=store.last_snapshot.duplicate(true)
	r.on_tap("A")
	r.on_tap("A")
	r.on_tap("C")
	check(a.flights.size()==2 and strip_style==style(r.strip),"P11 simultaneous paid flights and stable strip")
	var tick:int=a.tick
	var journal:=store.rush_board().duplicate(true)
	r.get_node("Layout/Footer/Restart").pressed.emit()
	check(app.confirmation.visible and r.visible and a.paused and r.board.is_visible_in_tree(),"P07 Rush overlay")
	r._process(.2)
	r.on_tap("B")
	await shot("rush-reset")
	check(tick==a.tick and a.flights.size()==2 and journal==store.rush_board(),"P08 paused receipt")
	app.system_back()
	check(not a.paused and r.paid and a.flights.size()==2 and store.last_snapshot==paid,"P08 cancel")
	r._process(0)
	r._process(2)
	check(a.flights.is_empty() and store.rush_clock.pending.is_empty() and not r.recovery_failed and "A" not in a.model.ids() and "C" not in a.model.ids(),"P08 group finished")
	var bag:Dictionary=store.last_snapshot.inventory
	check(bag.rush_use.receipt==paid.inventory.rush_use.receipt and bag.receipt==paid.inventory.receipt and bag.stock==paid.inventory.stock and store.last_snapshot.coins==paid.coins,"P08 receipt and balances")
	check(bag.rush_use.board==journal and app.base_snapshot==store.last_snapshot and store.last_snapshot.revision==paid.revision+1,"P08 projected board and single revision")
	var gen:int=a.generation
	app.request_restart()
	app.confirm_back()
	app.confirm_back()
	check(not r.paid and a.generation==gen+1 and store.rush_board().is_empty() and store.last_snapshot.inventory.stock.freeze==0 and store.last_snapshot.coins==paid.coins,"P07 P08 reset once")
	app.request_back()
	app.request_back()
	print("P07 P08 P09 P11 Rush done")

func test_classic() -> void:
	size_view(Vector2i(414,920))
	look("ru","dark")
	app.open_level(2)
	var g=app.game
	var b=g.board
	await layout_pass()
	b.model.load_level(Vector2i(5,5),CROSS)
	for id in ["A","B","C"]: tap_at(b,id)
	check(b.flights.size()==1 and g.lives==3,"P11 Classic conflict")
	g.restart()
	b.model.load_level(Vector2i(5,5),LANES)
	gestures(b)
	for id in ["A","A","B"]: tap_at(b,id)
	var gen:int=g.generation
	var profile:=store.last_snapshot.duplicate(true)
	g.get_node("Layout/Restart").pressed.emit()
	await shot("classic-reset")
	check(app.confirmation.visible and b.is_visible_in_tree() and not b.can_process() and b.flights.size()==2 and b.flights.values().all(func(f):return not f.tween.is_running()),"P07 Classic frozen")
	app.confirmation.get_node("Choices/Stay").pressed.emit()
	check(g.generation==gen and b.flights.size()==2 and b.flights.values().all(func(f):return f.tween.is_running()) and store.last_snapshot==profile,"P07 Classic cancel")
	app.request_restart()
	app.confirm_back()
	app.confirm_back()
	check(g.generation==gen+1 and b.flights.is_empty(),"P07 Classic reset once")
	b.model.load_level(Vector2i(5,5),LANES)
	for id in LANES: tap_at(b,id)
	stop_classic(g)
	var result=g.result_view
	var balance:int=store.last_snapshot.coins
	check(result.visible and balance>profile.coins and result.coin.visible,"P10 victory reward")
	var saved:=store.last_snapshot.duplicate(true)
	await create_timer(1.18).timeout
	check(result.stars.all(func(star):return star.visible and star.modulate.a==1 and star.scale.is_equal_approx(Vector2.ONE)) and store.last_snapshot==saved,"P10 stars inert")
	check(result.pill.size.x<result.size.x*.9 and result.pill.global_position.y>=result.detail.get_global_rect().end.y and result.coin.get_global_rect().end.x<result.reward.global_position.x,"P10 compact")
	app.collection.cancel_effects()
	await shot("win")
	result.present(true,2,"+1000000000 coins",true,false,false,"")
	await layout_pass()
	check(result.pill.size.x<=result.size.x*.94,"P10 large number")
	result.buttons.home.pressed.emit()
	look("ru","light")
	app.open_level(1)
	g=app.game
	for id in g.catalog.get_level(1).solution:
		g.move(id)
		g.animation.pause()
		g.animation.custom_step(5)
	await create_timer(1.12).timeout
	check(not g.result_view.coin.visible and g.result_view.reward.text==tr("Reward already collected") and store.last_snapshot.coins==balance,"P10 replay")
	await shot("replay")
	print("P07 P10 P11 Classic done")
