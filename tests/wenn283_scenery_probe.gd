extends SceneTree
## Matched views and a fixed-duration drive. Never completes a lap.

func _initialize() -> void:
	run.call_deferred()

func option(name: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(name + "="):
			return argument.trim_prefix(name + "=")
	return fallback

func run() -> void:
	var output := option("--qa-output", "")
	if output.is_empty():
		quit(2)
		return
	create_timer(88., true, false, true).timeout.connect(func(): quit(2))
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	root.size = Vector2i(1920, 1080)
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.diagnostics_mode = true
	root.add_child(game)
	await game.initialization_finished
	var requested_track := option("--playtest-track", "wennappuwa")
	if game.chosen_track_id != requested_track:
		await game.quit_game(2)
		return
	var humans := int(option("--qa-humans", "1"))
	game.human_count = humans
	if humans == 2:
		game.input_router.assign(1, "keyboard", -1, false)
	game.graphics.preset(3)
	game.set_reduced_motion(true)
	var night := OS.get_cmdline_user_args().has("--wenn-night")
	if night:
		game.race_variant = "dusk_night"
	await game.start_race()
	root.content_scale_size = Vector2i.ZERO
	game.countdown = 999.
	var okay: bool = game.race_view_ready()
	var field: GrassField = game.track_environment.grass_field
	var mapped: bool = is_instance_valid(field) and field.get("mapped_near_mesh") != null if OS.get_cmdline_user_args().has("--wenn-beta") else false
	var day_material := game.environment.sky.sky_material as ShaderMaterial
	if OS.get_cmdline_user_args().has("--wenn-beta"):
		var legacy := game.world.find_child("WennappuwaParallaxPanorama", true, false) as MeshInstance3D
		okay = okay and mapped and legacy != null and not legacy.visible
		if night:
			okay = okay and game.race_environment.enabled
		else:
			var sky := day_material.get_shader_parameter("visual_panorama") as Texture2D
			var radiance := day_material.get_shader_parameter("lighting_panorama") as Texture2D
			okay = okay and sky != null and sky.get_size() == Vector2(4096, 2048)
			okay = okay and radiance != null and radiance.get_size() == Vector2(2048, 1024)
	var aa_mode := option("--sample-aa", "")
	var photo := humans == 1 and not night and aa_mode.is_empty()
	if photo:
		game.hud.hide()
		for shot: Array in [["start", .97], ["coast", .45], ["inland", .17]]:
			position_players(game, shot[1])
			await settle_cells(game)
			await capture(output.path_join(shot[0] + ".png"))
		position_players(game, .97)
		var point := nearby_grass(game, field)
		if not point.is_finite():
			position_players(game, .21)
			point = nearby_grass(game, field)
		print("WENN_GRASS_CLOSE ", point)
		okay = okay and point.is_finite()
		if point.is_finite():
			game.paused = true
			var camera: Camera3D = game.local_players[0].camera
			camera.global_position = point + Vector3(1.0, .7, 2.5)
			camera.look_at(point + Vector3(-.5, .08, -2.))
			await capture(output.path_join("grass-close.png"))
			game.graphics.grass_3d = false
			game.apply_graphics()
			await capture(output.path_join("grass-ground.png"))
			var blades_off: bool = not is_instance_valid(game.track_environment.grass_field) and game.graphics.hd_grass
			game.graphics.hd_grass = false
			game.apply_graphics()
			await capture(output.path_join("grass-ground-no-relief.png"))
			game.graphics.grass_3d = true
			game.apply_graphics()
			await process_frame
			await process_frame
			var relief_off: bool = is_instance_valid(game.track_environment.grass_field) and not game.graphics.hd_grass
			print("WENN_GRASS_SWITCHES blades_off=", blades_off, " relief_off=", relief_off)
			okay = okay and blades_off and relief_off
			game.graphics.preset(3)
			game.apply_graphics()
			game.paused = false
		game.hud.show()
	position_players(game, .45 if not aa_mode.is_empty() else .17)
	await create_timer(.8, true, false, true).timeout
	game.state = "race"
	for slot in humans:
		var kart: LeoKart = game.local_players[slot].kart
		kart.auto_drive = true
		kart.active = true
		kart.speed = 33.0
		kart.velocity = game.circuit.direction(kart.last_s) * kart.speed
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await create_timer(1.0, true, false, true).timeout
	if not aa_mode.is_empty():
		await capture(output.path_join("moving-coast.png"))
	var times := await drive_sample(5.0)
	var views: Array = []
	for slot in humans:
		var player: LeoLocalPlayer = game.local_players[slot]
		var viewport := player.camera.get_viewport()
		views.append(str(viewport.get_visible_rect().size * viewport.scaling_3d_scale))
	if not aa_mode.is_empty():
		var expected := Viewport.MSAA_2X if aa_mode == "2x" else Viewport.MSAA_4X
		okay = okay and (root.use_taa and root.msaa_3d == Viewport.MSAA_DISABLED if aa_mode == "taa" else root.msaa_3d == expected and not root.use_taa)
	var restored := 0
	if requested_track == "wennappuwa":
		for tree: MeshInstance3D in game.world.find_children("*", "MeshInstance3D", true, false):
			if tree.has_meta("restored_roadside_tree") and tree.is_visible_in_tree():
				restored += 1
		okay = okay and restored == 14
	var collision := collision_digest(game.world)
	var result := {"status": "PASS" if okay and game.race_view_ready() and times.size() >= 20 else "FAIL",
		"renderer": RenderingServer.get_current_rendering_method(), "players": humans, "night": night,
		"p95_ms": percentile(times, .95), "p99_ms": percentile(times, .99), "worst_ms": times.back(),
		"frames": times.size(), "output_size": str(root.size), "viewports": views,
		"restored_trees": restored, "msaa": root.msaa_3d, "taa": root.use_taa, "track": str(game.chosen_track_id), "water_surfaces": game.track_environment.water.size(), "mapped_grass": mapped, "collision": collision, "environment_tier": game.track_environment.tier}
	print("WENN283_SCENERY ", JSON.stringify(result))
	FileAccess.open(output.path_join("scenery.json"), FileAccess.WRITE).store_string(JSON.stringify(result, "  "))
	await game.quit_game(0 if result.status == "PASS" else 1)

func position_players(game: Node3D, fraction: float) -> void:
	for slot in game.human_count:
		var player: LeoLocalPlayer = game.local_players[slot]
		player.kart.place(game.circuit.length * fposmod(fraction + slot * .2, 1.0), -2.0 + slot * 4.0)
		player.camera_rig.reset()
		game.update_local_camera(player, 1.)

func settle_cells(game: Node3D) -> void:
	var streamer: Node = game.world.find_child("ColomboSceneryStreaming", true, false)
	if not streamer:
		return
	await create_timer(.35, true, false, true).timeout
	var deadline := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < deadline:
		var positions: Array[Vector3] = streamer.anchors()
		var missing := false
		for cell: Dictionary in streamer.cells:
			var center := Vector3(cell.center[0], 0., cell.center[1])
			if streamer.wanted(center, streamer.view_distance, positions) and not streamer.loaded.has(String(cell.id)):
				missing = true
				break
		if not missing and not streamer.busy:
			return
		await process_frame
	print("WENN_SCENERY_SETTLE_TIMEOUT")

func capture(path: String) -> void:
	await create_timer(.65, true, false, true).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func nearby_grass(game: Node3D, field: GrassField) -> Vector3:
	if not is_instance_valid(field):
		return Vector3.INF
	var atlas := (field.provider as GrassBakedProvider).atlas
	var image := atlas.samples.get_image()
	var kart: Vector3 = game.local_players[0].kart.global_position
	var center := Vector2i((Vector2(kart.x, kart.z) - atlas.origin) / atlas.spacing)
	var nearest := INF
	var point := Vector3.INF
	for y in range(maxi(0, center.y - 50), mini(image.get_height(), center.y + 51)):
		for x in range(maxi(0, center.x - 50), mini(image.get_width(), center.x + 51)):
			var sample := image.get_pixel(x, y)
			if sample.g < .5:
				continue
			var position_xz := atlas.origin + (Vector2(x, y) + Vector2.ONE * .5) * atlas.spacing
			var candidate := Vector3(position_xz.x, sample.r, position_xz.y)
			var distance := candidate.distance_squared_to(kart)
			if distance < nearest:
				nearest = distance
				point = candidate
	return point

func drive_sample(seconds: float) -> Array[float]:
	var end := Time.get_ticks_usec() + int(seconds * 1000000.)
	var previous := Time.get_ticks_usec()
	var times: Array[float] = []
	while previous < end:
		await process_frame
		var current := Time.get_ticks_usec()
		times.append((current - previous) * .001)
		previous = current
	times.sort()
	return times

func percentile(values: Array[float], fraction: float) -> float:
	return values[clampi(ceili(values.size() * fraction) - 1, 0, values.size() - 1)]

func collision_digest(world: Node3D) -> String:
	var state := HashingContext.new()
	state.start(HashingContext.HASH_SHA256)
	for collider: CollisionShape3D in world.find_children("*", "CollisionShape3D", true, false):
		var shape := collider.shape
		state.update(var_to_bytes([str(world.get_path_to(collider)), collider.global_transform, collider.disabled,
			shape.resource_path if shape else ""]))
		if shape is ConcavePolygonShape3D:
			state.update(shape.get_faces().to_byte_array())
	return state.finish().hex_encode()
