extends "res://tests/stage2_views.gd"

func screens() -> void:
	# A fresh campaign earns its first sticker through an actual tutorial win.
	app.free()
	var reserve=store
	store=Fixture.make_store()
	mount()
	app.display.write_option("appearance",theme_name)
	app.update_appearance()
	app.open_level(1)
	var g=app.game
	for id in g.catalog.get_level(1).solution:
		g.move(id)
		g.animation.pause()
		g.animation.custom_step(5)
	await create_timer(.22).timeout
	check(app.collection.toast.is_visible_in_tree() and not app.album.earned(app.album.values).is_empty(),"live award after winning")
	check(app.collection.toast.get_theme_color("font_color")==app.get_theme_color("paper","Flow"),"award uses current theme")
	await shot("award")
	app.free()
	check(Fixture.clean(store),"clean campaign")
	store=reserve
	mount()
