extends "res://tools/bake_wennappuwa_sri_lanka.gd"
## Replace the visible sky and its radiance while retaining the Beta 5 asset graph.

func run() -> void:
	var arguments := {}
	for argument in OS.get_cmdline_user_args():
		var parts := argument.split("=",true,1)
		if parts.size()==2:arguments[parts[0]]=parts[1]
	var baseline := String(arguments.get("--baseline",""))
	var output := String(arguments.get("--output",""))
	var source := String(arguments.get("--panorama",""))
	if baseline.is_empty() or output.is_empty() or source.is_empty() or output==baseline:
		push_error("Pass distinct --baseline and --output, plus --panorama")
		quit(2)
		return
	var manifest := json(baseline.path_join("manifest.json"))
	for pack in manifest.packs:
		if not ProjectSettings.load_resource_pack(baseline.path_join(pack.file)):
			push_error("Could not mount "+String(pack.file))
			quit(2)
			return
	for row in json(baseline.path_join("route.json")).points:
		points.append(Vector3(row[0],row[1],row[2]))
	DirAccess.make_dir_recursive_absolute(output)
	baker = Baker.new(output.get_base_dir().path_join(".sky-bake"),"res://mods/tracks/wennappuwa/sri_lanka_beta5_sky/")
	baker.retained_prefixes.append("res://mods/tracks/wennappuwa/")
	# Keep the physical sun and reflection map aligned to the same calibrated race.
	var original_lighting: Dictionary = manifest.lighting.duplicate()
	if not bake_sky(manifest,source,output,8192):
		quit(2)
		return
	var new_visual := String(manifest.lighting.sky_visual_path)
	var new_radiance := String(manifest.lighting.sky_lighting_path)
	var resident := (load(manifest.scene) as PackedScene).instantiate()
	var before := collision_signature(resident)
	var sky := resident.find_child("WennappuwaParallaxPanorama",true,false) as MeshInstance3D
	if not sky:
		push_error("Resident panorama mesh is missing")
		resident.free()
		quit(2)
		return
	var material := (sky.material_override as ShaderMaterial).duplicate() as ShaderMaterial
	material.set_shader_parameter("panorama",dome_texture)
	sky.material_override=material
	manifest.scene=baker.pack(resident,"resident")
	if before!=collision_signature(resident):
		push_error("Sky refresh altered resident collision")
		resident.free()
		quit(2)
		return
	resident.free()
	manifest.lighting=original_lighting
	manifest.lighting.sky_visual_path=new_visual
	manifest.lighting.sky_lighting_path=new_radiance
	var overlay := output.path_join("panorama-refresh.pck")
	if not baker.flush(overlay):
		push_error("Could not bake the panorama overlay")
		quit(2)
		return
	manifest.packs.append({"file":"panorama-refresh.pck","sha256":FileAccess.get_sha256(overlay)})
	write_json(output.path_join("manifest.json"),manifest)
	print("WENN_SKY_REFRESH ",JSON.stringify({"colliders":before.size(),"panorama_width":8192,"status":"PASS"}))
	quit()
