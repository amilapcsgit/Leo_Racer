extends SceneTree
## Two fixed scenes. No laps or unattended race loop.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var output := ""
	var pilot := false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--pilot-output="):output=argument.trim_prefix("--pilot-output=")
		if argument=="--pilot-required":pilot=true
	if output.is_empty():
		quit(2)
		return
	create_timer(110.0,true,false,true).timeout.connect(func():quit(2))
	DirAccess.make_dir_recursive_absolute(output)
	var game: Node3D=load("res://scenes/main.tscn").instantiate()
	game.diagnostics_mode=true
	root.add_child(game)
	await game.initialization_finished
	if game.chosen_track_id != "wennappuwa":
		push_error("Probe loaded the wrong circuit")
		await game.quit_game(1)
		return
	game.human_count=2
	game.input_router.assign(1,"keyboard",-1,false)
	await game.start_race()
	game.countdown=999.
	var checks: bool = game.race_view_ready()
	if pilot:checks=checks and is_instance_valid(game.track_environment.grass_field)
	var scene_path := String(game.track_definition.metadata.get("scene",""))
	var beta5 := scene_path.contains("/sri_lanka_beta5")
	var beta4 := beta5 or scene_path.contains("/sri_lanka_beta4/")
	if beta4:
		checks = checks and game.world.find_child("WennappuwaChurch",true,false) != null
		checks = checks and game.world.find_child("WennappuwaSchool",true,false) != null
		game.graphics.preset(3)
		game.apply_graphics()
		checks = checks and game.graphics.draw_distance == 3 and game.graphics.hd_grass
		game.graphics.grass_3d = false
		game.apply_graphics()
		for clump in game.get_tree().get_nodes_in_group("pilot_grass"):
			checks = checks and not clump.visible
		if beta5:
			await process_frame
			await process_frame
			checks = checks and not is_instance_valid(game.track_environment.grass_field)
		game.graphics.grass_3d = true
		game.apply_graphics()
	if beta5:
		var dome := game.world.find_child("WennappuwaParallaxPanorama",true,false) as MeshInstance3D
		checks = checks and dome != null
		if dome and scene_path.contains("/sri_lanka_beta5_sky/"):
			var material := dome.material_override as ShaderMaterial
			var panorama := material.get_shader_parameter("panorama") as Texture2D
			checks = checks and panorama != null and panorama.get_width() == 8192 and panorama.get_height() == 4096
			if panorama:print("WENN_PANORAMA ",panorama.get_size())
		var fixed_foliage: Node3D = game.world.find_child("GroundedRoadsideFoliage",true,false)
		checks = checks and fixed_foliage != null and fixed_foliage.get_child_count() > 0
		if fixed_foliage:
			for tree: GeometryInstance3D in fixed_foliage.find_children("*","GeometryInstance3D",true,false):
				checks = checks and tree.visibility_range_end == 0.0
		for water in game.track_environment.water.values():
			checks = checks and water.material.shader == LeoTrackEnvironment.WATER
		var grass_material_matches := false
		for source in game.track_environment.sources.values():
			var ground: ShaderMaterial = source.node.get_active_material(0) as ShaderMaterial
			if ground and ground.get_shader_parameter("grass_repeat_m") == 32.0 and ground.get_shader_parameter("grass_height") is Texture2D:
				grass_material_matches = true
				break
		print("WENN_ASSET_CHECK material=",grass_material_matches," previous=",checks)
		checks = checks and grass_material_matches
	var results := []
	for fraction in [0.97,0.17,0.46] if beta4 else [0.012,0.17]:
		for slot in 2:
			var player: LeoLocalPlayer=game.local_players[slot]
			player.kart.place(game.circuit.length*fposmod(fraction+slot*(0.20 if beta4 else 0.0),1.0)-slot*7.0,-2.0+slot*4.0)
			player.camera_rig.reset()
			game.update_local_camera(player,1.0)
		await create_timer(2.0,true,false,true).timeout
		await RenderingServer.frame_post_draw
		var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var primitives := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var palms := 0
		for node in game.world.find_children("palm_coconut_*","MultiMeshInstance3D",true,false):palms+=node.multimesh.instance_count
		if pilot:checks=checks and palms>0
		var key := "start" if fraction<0.02 or fraction>0.95 else ("bend" if fraction<0.25 else "inland")
		root.get_texture().get_image().save_png(output.path_join(key+".png"))
		results.append({"sample":key,"draw_calls":calls,"primitives":primitives,"loaded_palm_lod_instances":palms})
	if beta4:
		game.state = "race"
		for slot in 2:
			var kart: LeoKart = game.local_players[slot].kart
			kart.auto_drive = true
			kart.active = true
			kart.speed = 36.0
			kart.velocity = game.circuit.direction(kart.last_s) * kart.speed
		await create_timer(3.0,true,false,true).timeout
		checks = checks and game.race_view_ready()
		if beta5:
			var visible_tiles := 0
			var field: GrassField = game.track_environment.grass_field
			if is_instance_valid(field):
				for tile: MultiMeshInstance3D in field.find_children("*","MultiMeshInstance3D",true,false):
					visible_tiles += int(tile.visible)
			print("WENN_GRASS_VISIBLE_TILES ",visible_tiles)
			checks = checks and visible_tiles > 0
			if visible_tiles > 0:
				var atlas := (field.provider as GrassBakedProvider).atlas
				var image := atlas.samples.get_image()
				var camera: Camera3D = game.local_players[0].camera
				var kart_position: Vector3 = game.local_players[0].kart.global_position

				var closest := INF
				var chosen := Vector3.ZERO
				for y in range(0,image.get_height(),4):
					for x in range(0,image.get_width(),4):
						var sample := image.get_pixel(x,y)
						if sample.g < .5:continue
						var uv := atlas.origin + (Vector2(x,y)+Vector2.ONE*.5)*atlas.spacing
						var point := Vector3(uv.x,sample.r,uv.y)
						var distance := point.distance_squared_to(kart_position)
						if distance < closest:
							closest=distance
							chosen=point
				print("WENN_GRASS_SAMPLE ",chosen," distance=",sqrt(closest)," previous=",checks)
				checks = checks and is_finite(closest) and chosen.y >= 3.5
				if is_finite(closest):
					game.paused=true
					camera.global_position=chosen+Vector3(0.,1.1,2.5)
					camera.look_at(chosen+Vector3(0.,.1,-2.0))
					await create_timer(.5,true,false,true).timeout
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png(output.path_join("grass-closeup.png"))
	if beta5:
		game.paused=true
		var names := ["WennappuwaChurch","WennappuwaSchool"]
		for slot in 2:
			var landmark := game.world.find_child(names[slot],true,false) as Node3D
			if not landmark:continue
			var camera: Camera3D = game.local_players[slot].camera
			var center := landmark.global_position + Vector3.UP*6.0
			camera.global_position = center + (Vector3(-37.0,32.0,27.0) if slot == 0 else Vector3(-115.0,108.0,89.0))
			camera.look_at(center)
		await create_timer(1.0,true,false,true).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join("landmark-clearance.png"))
	print("WENN282_PROBE ",JSON.stringify({"status":"PASS" if checks else "FAIL","renderer":RenderingServer.get_current_rendering_method(),"samples":results}))
	await game.quit_game(0 if checks else 1)
