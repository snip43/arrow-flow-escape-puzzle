extends "res://tests/stage_1e_3b_2.gd"

const FaultStore := preload("res://tests/stage_1e_2a.gd").FaultStore

func stage_id() -> String: return "1e_3b_2_fix2"

func pointer(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = at
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	root.push_input(e,true)

func swipe(at: Vector2, change: Vector2) -> void:
	pointer(at,true)
	for step in range(1,9):
		var e := InputEventMouseMotion.new()
		e.position = at + change * step / 8.0
		e.relative = change / 8.0
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(e,true)
	pointer(at+change,false)

func center(control: Control) -> Vector2:
	return control.get_global_rect().get_center()

func contact(at: Vector2, index: int, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = root.get_final_transform()*at
	event.index = index
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func lists() -> void:
	Input.emulate_touch_from_mouse = true
	app.open_selector()
	await settle()
	var scroll: ScrollContainer = app.scroll
	var first: Button = app.cards[1]
	var locked: Button = app.cards[2]
	var at := center(first.get_node("Content/Number"))
	swipe(at,Vector2(12,-160))
	check(scroll.scroll_vertical > 0 and app.screen == app.Screen.LEVELS,"Classic scroll from label of an unlocked card")
	scroll.scroll_vertical = 0
	await settle()
	swipe(center(locked),Vector2(32,-190))
	check(scroll.scroll_vertical > 0 and app.screen == app.Screen.LEVELS,"Classic diagonal from locked card")
	scroll.scroll_vertical = 0
	await settle()
	var gap := Vector2((first.get_global_rect().end.x+locked.get_global_rect().position.x)/2,center(first).y)
	swipe(gap,Vector2(0,-125))
	check(scroll.scroll_vertical > 0,"Classic swipe between cards")
	scroll.scroll_vertical = 0
	await settle()
	pointer(center(first),true)
	pointer(center(first),false)
	check(app.screen==app.Screen.GAME and app.game.level_id==1,"short tap after canceled drags")
	app.button_back()
	app.button_back()
	app.open_rush()
	app.open_rush_levels()
	var list: ScrollContainer = app.rush_hub.get_node("Scroll")
	var card: Button = list.get_node("Cards/Board1")
	await settle()
	check(list.scene_file_path==scroll.scene_file_path and list.get_v_scroll_bar().max_value>list.size.y,"same component, Rush catalog overflows")
	var origin := center(card)
	contact(origin,0,true)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = root.get_final_transform()*(origin+Vector2(30,38))
	drag.relative = drag.position - root.get_final_transform()*origin
	Input.parse_input_event(drag)
	Input.flush_buffered_events()
	contact(origin+Vector2(30,38),0,false)
	check(app.screen==app.Screen.RUSH_LEVELS and list.scroll_vertical==0,"drag ending inside one short-list card does not activate")
	contact(origin,0,true)
	contact(origin+Vector2(20,12),1,true)
	contact(origin+Vector2(20,12),1,false)
	contact(origin,0,false)
	check(app.screen==app.Screen.RUSH_LEVELS and list.scroll_vertical==0,"Rush two contacts do not select or scroll")
	# Isolated short viewport exposes all real cards without changing the Rush catalog.
	list.anchor_bottom = 0
	list.offset_bottom = list.offset_top + 230
	await settle()
	swipe(center(card),Vector2(6,-125))
	check(list.scroll_vertical>0 and app.screen==app.Screen.RUSH_LEVELS,"overflow Rush scroll from first button")
	var mid := list.get_global_rect().get_center()
	swipe(mid,Vector2(0,-220))
	check(list.scroll_vertical>0 and app.screen==app.Screen.RUSH_LEVELS,"overflow swipe on locked row")
	swipe(mid,Vector2(0,5000))
	check(list.scroll_vertical==0 and app.screen==app.Screen.RUSH_LEVELS,"upper bound and reverse swipe")
	pointer(center(card),true)
	pointer(center(card),false)
	check(app.screen==app.Screen.RUSH and app.rush.attempt.index==0,"single Rush tap after swipe")
	Input.emulate_touch_from_mouse = false

func navigation_cases() -> void:
	mount()
	app.request_back()
	check(app.confirmation.visible and not app.open_level(1),"root confirmation blocks background input")
	app.request_back()
	check(not app.confirmation.visible and app.screen==app.Screen.MENU,"Back cancels exit")
	app.play()
	app.game.purchase_pending=true
	app.request_back()
	check(app.screen==app.Screen.GAME and not app.confirmation.visible,"pending purchase ignores Back")
	app.game.purchase_pending=false
	app.open_settings()
	app.request_back()
	check(not app.settings.visible and app.screen==app.Screen.GAME,"Classic Settings closes first")
	for id in app.catalog.get_level(1).solution:
		app.game.move(id)
		app.game.animation.custom_step(5)
	app.button_back()
	check(app.screen==app.Screen.LEVELS,"Classic victory Back opens Levels")
	app.button_back()
	app.play()
	for i in 3:
		for id in app.game.model.ids():
			if not app.game.model.can_exit(id):
				app.game.move(id)
				break
	check(app.game.state==app.game.Attempt.FAILED,"Classic loss fixture")
	app.request_back()
	check(app.screen==app.Screen.LEVELS,"Classic loss Back opens Levels")
	app.button_back()
	app.open_rush()
	app.rush_hub.play()
	var r = app.rush
	r.set_process(false)
	app.open_settings()
	app.request_back()
	check(not app.settings.visible and not r.attempt.paused,"Rush Settings closes first")
	for i in 3: r.on_tap("B")
	app.request_back()
	check(app.screen==app.Screen.RUSH_LEVELS,"Rush loss Back opens Levels")
	app.rush_hub.select(0)
	r=app.rush
	r.set_process(false)
	settle_board(r)
	app.request_back()
	check(app.screen==app.Screen.RUSH_LEVELS,"Rush victory Back opens Levels")
	app.button_back()
	app.button_back()
	app.play()
	var game = app.game
	app.buy_hint(game.generation,game)
	var paid: Dictionary = store.last_snapshot.duplicate(true)
	var saved := bytes_in(store.directory)
	var balance: int = app.session.coins
	game.move(paid.checkpoint.hint)
	app.request_back()
	check(app.confirmation.visible and game.state==game.Attempt.EXITING and not game.animation.is_running(),"Back pauses paid move before tail exits")
	check(saved==bytes_in(store.directory) and store.last_snapshot==paid,"opening paid confirmation leaves both slots intact")
	app.request_back()
	check(not app.confirmation.visible and game.animation.is_running(),"cancel resumes the exact paid move")
	game.animation.custom_step(5)
	var settled: Dictionary = store.last_snapshot.duplicate(true)
	check(settled.checkpoint.removed.has(paid.checkpoint.hint) and app.session.coins==balance,"confirmed move publishes once without another debit")
	store.fault="before"
	app.button_back()
	app.confirm_back()
	check(app.game==game and game.visible and settled==store.last_snapshot and app.session.coins==balance,"failed leave write keeps paid attempt")
	store.fault=""
	app.button_back()
	app.confirm_back()
	check(app.screen==app.Screen.MENU and not store.last_snapshot.has("checkpoint") and app.session.coins==balance,"retry confirmed leave clears once")

func patrol_measurements() -> void:
	var old := [1.25,1.50,1.65]
	var lengths := [2.0,2.5,3.0]
	for index in 3:
		var a := Attempt.new()
		a.reset(index)
		check(a.patrol.body_length==lengths[index],"full patrol body length")
		var samples := 96
		var totals := [0,0]
		for id in a.model.ids():
			check(a.model.can_exit(id),"legal turn in difficulty comparison")
			var motion := Attempt.Motion.new(a.model.path_for(id),a.model.size)
			var duration := (motion.travel+0.75)/a.EXIT_SPEED
			var hits := [0,0]
			for version in 2:
				a.patrol.body_length = old[index] if version==0 else lengths[index]
				for phase in samples:
					var launch: float = Attempt.Boards.BOARDS[index].lap * phase / samples
					if a.patrol.swept(motion,0,launch,duration,a.EXIT_SPEED): hits[version]+=1
				totals[version]+=hits[version]
			check(hits[1]>=hits[0],"longer geometry includes previous hits")
			print("PHASES board=",index+1," arrow=",id," old=",hits[0]," new=",hits[1]," samples=",samples," cells_per_s=",a.patrol.speed)
			a.model.remove(id)
		check(totals[1]>totals[0],"more dangerous phases on board")

func collision_clip() -> void:
	app.open_rush()
	app.rush_hub.play()
	var r = app.rush
	var a: Attempt = r.attempt
	r.set_process(false)
	var original := a.model.path_for("A").duplicate()
	var hit_at := roundi(((3.0-a.patrol.initial)/a.patrol.speed-1.0/a.EXIT_SPEED)*30)
	for frame in 105:
		if frame==hit_at: tap_arrow("A")
		r._process(1.0/30)
		await process_frame
	check(a.lives==2 and a.state==a.State.ACTIVE and a.model.path_for("A")==original,"recorded collision and returned complete arrow")

func run() -> void:
	store=FaultStore.new(Fixture.unique_name())
	root.size=Vector2i(540,960)
	mount()
	await settle()
	if "--collision-clip" in OS.get_cmdline_user_args():
		await collision_clip()
		app.free()
		for owner in [store,rush_files,preference_files]: check(Fixture.clean(owner),"clip fixture cleanup")
		print("FIX2 collision recording: ",checks," checks, ",failures," failures")
		quit(1 if failures else 0)
		return
	await lists()
	navigation_cases()
	patrol_measurements()
	# Original frame captures use the game route and the normal unlock operation.
	capture = "--capture" in OS.get_cmdline_user_args()
	if capture:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(capture_directory()))
		mount()
		app.open_rush()
		app.open_rush_levels()
		for index in 3:
			app.rush_hub.select(index)
			var r=app.rush
			r.set_process(false)
			r._process(0.19)
			await shot("rush-board-%d" % (index+1))
			settle_board(r)
			app.request_back()
	app.free()
	for owner in [store,rush_files,preference_files]: check(Fixture.clean(owner),"fixture cleanup")
	print("STAGE 1E.3B.2 FIX2: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
