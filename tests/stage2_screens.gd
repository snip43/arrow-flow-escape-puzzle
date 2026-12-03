extends "res://tests/stage2_views.gd"

func screens() -> void:
	app.open_settings()
	check(app.settings.get_node("Layout/Version").text=="v0.1.0","actual package version")
	await shot("settings")
	app.close_settings()
	app.open_selector()
	check(app.cards.size()==100 and app.cards[100].disabled,"Classic catalog and locks")
	await shot("classic-levels")
	app.selector.get_node("CampaignTabs").get_child(1).pressed.emit()
	check(app.screen==app.Screen.RUSH_LEVELS and app.rush_hub.get_node("Scroll/Cards").get_child_count()==100,"Rush selector tab")
	await shot("rush-levels")
	app.rush_hub.get_node("CampaignTabs").get_child(0).pressed.emit()
	check(app.selector.is_visible_in_tree() and not app.rush_hub.visible,"Classic selector tab")
	app.back()
	app.open_level(1)
	var g=app.game
	for id in g.catalog.get_level(1).solution:
		g.move(id)
		g.animation.pause()
		g.animation.custom_step(5)
	await create_timer(.18).timeout
	check(g.result_view.visible and g.result_view.reward.text=="0 Coins","replay victory shows actual zero")
	await shot("classic-victory")
	g.result_view.buttons.home.pressed.emit()
	check(app.menu.is_visible_in_tree(),"victory to main")
	app.open_level(2)
	g=app.game
	var blocked:String=g.model.ids().filter(func(key):return not g.model.can_exit(key))[0]
	for i in 3: g.move(blocked)
	check(g.state==g.Attempt.FAILED and g.result_view.visible and not g.result_view.buttons["continue"].disabled,"real defeat and 75-Coin continuation available")
	await create_timer(.18).timeout
	await shot("classic-defeat")
	g.result_view.buttons.retry.pressed.emit()
	check(g.state==g.Attempt.ACTIVE,"defeat replay")
	app.back()
	app.show_menu()
	app.open_rush()
	await shot("rush-hub")
	app.enter_rush_board(0)
	var r=app.rush
	r.set_process(false)
	await settle_board(r)
	await create_timer(.18).timeout
	check(r.result_view.visible and r.result_view.reward.text=="0 Coins","Rush win")
	await shot("rush-victory")
	r.result_view.buttons.home.pressed.emit()
	check(app.menu.is_visible_in_tree(),"Rush victory to main")
	for index in range(app.rush_progress.count,54): check(app.rush_progress.complete(index),"unlock QA dense board")
	app.open_rush()
	app.enter_rush_board(54)
	r=app.rush
	r.set_process(false)
	blocked=r.attempt.model.ids().filter(func(key): return not r.attempt.model.can_exit(key))[0]
	for i in 3: r.on_tap(blocked)
	check(r.attempt.state==r.attempt.State.LOST and r.result_view.visible,"actual Rush defeat")
	await create_timer(.18).timeout
	await shot("rush-defeat")
	r.result_view.buttons.home.pressed.emit()

