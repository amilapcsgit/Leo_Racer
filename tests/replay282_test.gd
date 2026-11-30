extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func press(root_node: Node, prefix: String) -> bool:
	for node in root_node.find_children("*","Button",true,false):
		if node.visible and node.text.begins_with(prefix):
			node.pressed.emit()
			return true
	return false

func completed(game: Node3D, previous: String) -> bool:
	var deadline := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if game.state in ["countdown","race"] and game.session_id != previous and not game.race_start_pending:
			return game.race_view_ready() and game.input_router.gameplay_enabled
	return false

func run() -> void:
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.diagnostics_mode = true
	root.add_child(game)
	await game.initialization_finished
	create_timer(120.0,true,false,true).timeout.connect(func():quit(2))
	var passed := true
	for players in [1,2]:
		game.return_menu()
		game.human_count = players
		if players == 2:game.input_router.assign(1,"keyboard",-1,false);game.input_router.configure_keyboards(2)
		await game.start_race()
		for kart in game.karts:
			kart.finished = true
			kart.finish_time = 20.0
		game.finish_race()
		var before: String = game.session_id
		var pressed := press(game.hud.menu_root,"Race Again")
		var ready := await completed(game,before) if pressed else false
		passed = passed and ready
		print("BETA_REPLAY ",players," Race Again ",ready)
		if not ready:break
		game.state="race"
		game.toggle_pause()
		before = game.session_id
		pressed = press(game.hud.modal_root,"Restart") and press(game.hud.modal_root,"Yes, Restart")
		ready = await completed(game,before) if pressed else false
		passed = passed and ready
		print("BETA_REPLAY ",players," Restart ",ready)
		if not ready:break
	print(JSON.stringify({"status":"PASS" if passed else "FAIL"}))
	await game.quit_game(0 if passed else 1)
