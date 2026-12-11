extends SceneTree

const TRACK_PATH := "res://mods/tracks/galle_fort/"
const HALF_WIDTH := 7.0
const ROAD_Y := 0.0

func _initialize() -> void:
	run.call_deferred()

func point(value: Array) -> Vector3:
	return Vector3(value[0], ROAD_Y, value[1])

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		quit(2)
		return
	var course: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var output := args[2].path_join("galle_fort")
	DirAccess.make_dir_recursive_absolute(output)
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(args[1], state) != OK:
		quit(2)
		return
	var world := Node3D.new()
	world.name = "GalleFort"
	var model := document.generate_scene(state) as Node3D
	world.add_child(model)
	var lighthouse := Vector3(-3.6284, 0, 2.949)
	var clock := Vector3(3.8984, 0, -1.5895)
	var anchor := point(course.anchors["Galle Fort Lighthouse"])
	var mapped := point(course.anchors["Galle Clock Tower"]) - anchor
	var source := clock - lighthouse
	var scale_factor := mapped.length() / source.length()
	var rotation_angle := Vector2(mapped.x, mapped.z).angle_to(Vector2(source.x, source.z))
	var alignment := Basis(Vector3.UP, rotation_angle).scaled(Vector3.ONE * scale_factor)
	model.transform = Transform3D(alignment, anchor - alignment * lighthouse - Vector3.UP * (.36 * scale_factor + .12))
	print("Mosque alignment offset (m): ", (alignment * Vector3(-3.349, 0., 1.897) + model.position).slide(Vector3.UP).distance_to(point(course.anchors["Meeran Jumma Masjid"])))
	apply_rock(model, args[0].get_base_dir())
	var samples := perimeter(model)
	add_ground(world, samples)
	add_palms(world, samples)
	add_road(world, samples)
	add_ocean(world)
	var route_points := []
	var length := 0.0
	for i in samples.size():
		var p: Vector3 = samples[i]
		route_points.append([p.x, p.y, p.z])
		length += p.distance_to(samples[(i + 1) % samples.size()])
	var recoveries := []
	for i in 8:
		recoveries.append({"distance": length * i / 8. + 2.})
	write_json(output.path_join("route.json"), {"length": length, "width": HALF_WIDTH * 2., "points": route_points,
		"features": {"grid": {"start": -8., "lanes": [-3.2, 3.2]}, "recoveries": recoveries}})
	write_json(output.path_join("cells.json"), {"format": 1, "cells": []})
	var baker = load("res://sdk/track-kit/resource_baker.gd").new(args[2].path_join("galle-baking"), TRACK_PATH)
	var scene: String = baker.pack(world, "resident")
	var package := output.path_join("scenery.pck")
	if not baker.flush(package):
		world.free()
		quit(2)
		return
	write_json(output.path_join("manifest.json"), {"format": 1, "asset_api": 2, "id": "galle_fort",
		"name": "Galle Fort Circuit", "version": "1.2.0", "core": {"min": "2.3.1", "max_major": 2},
		"course_revision": 3, "world_kind": "external", "route": "route.json", "scene": scene,
		"dependencies": [], "packs": [{"file": "scenery.pck", "sha256": FileAccess.get_sha256(package)}]})
	FileAccess.open(output.path_join("LICENSE.txt"), FileAccess.WRITE).store_string(
		"Street geometry Â© OpenStreetMap contributors, ODbL. https://www.openstreetmap.org/copyright\nFort geometry and original materials supplied in galle_port.glb.\n")
	world.free()
	print("GALLE_BAKE ", length)
	quit()

func racing_line(raw: Array) -> PackedVector3Array:
	var curve := Curve3D.new()
	curve.bake_interval = 1.5
	for i in raw.size():
		var p := point(raw[i])
		var prev := point(raw[posmod(i - 1, raw.size())])
		var next := point(raw[(i + 1) % raw.size()])
		var tangent := (next - prev).normalized() * minf(7.0, minf(p.distance_to(prev), p.distance_to(next)) * .27)
		curve.add_point(p, -tangent, tangent)
	curve.add_point(curve.get_point_position(0), curve.get_point_in(0), curve.get_point_out(0))
	var result := PackedVector3Array()
	var count := ceili(curve.get_baked_length() / 2.0)
	for i in count:
		result.append(curve.sample_baked(curve.get_baked_length() * i / count, true))
	return result

func add_road(world: Node3D, samples: PackedVector3Array) -> void:
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for i in samples.size():
		var direction := samples[(i + 1) % samples.size()] - samples[posmod(i - 1, samples.size())]
		var across := direction.normalized().cross(Vector3.UP) * HALF_WIDTH
		left.append(samples[i] - across)
		right.append(samples[i] + across)
	for i in samples.size():
		var j := (i + 1) % samples.size()
		for vertex in [left[i], right[j], right[i], left[i], left[j], right[j]]:
			strip.set_normal(Vector3.UP)
			strip.set_uv(Vector2(vertex.x, vertex.z) * .2)
			strip.add_vertex(vertex)
	var road := MeshInstance3D.new()
	road.name = "RaceRoad"
	road.set_meta("surface_role", "race_road")
	road.mesh = strip.commit()
	var finish := StandardMaterial3D.new()
	finish.albedo_color = Color("3e4143")
	finish.roughness = .88
	finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	road.material_override = landscape_material("road_asphalt_clean", .18)
	world.add_child(road)
	road.create_trimesh_collision()
	var paint := SurfaceTool.new()
	paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in samples.size():
		var j := (i+1)%samples.size()
		for offset in [-6.4,0.,6.4]:
			if offset == 0. and i%8>2: continue
			var a := samples[i].lerp(right[i],offset/HALF_WIDTH)+Vector3.UP*.035
			var b := samples[j].lerp(right[j],offset/HALF_WIDTH)+Vector3.UP*.035
			var width := (b-a).normalized().cross(Vector3.UP)*.09
			for vertex in [a-width,b+width,a+width,a-width,b-width,b+width]:
				paint.set_normal(Vector3.UP)
				paint.add_vertex(vertex)
	var markings := MeshInstance3D.new()
	markings.mesh = paint.commit()
	var white := StandardMaterial3D.new()
	white.albedo_color = Color("e2dfcd")
	white.cull_mode = BaseMaterial3D.CULL_DISABLED
	markings.material_override = white
	world.add_child(markings)

func add_ocean(world: Node3D) -> void:
	var sea := MeshInstance3D.new()
	sea.name = "IndianOcean"
	sea.position.y = -4.4
	sea.set_meta("surface_role", "water")
	sea.set_meta("sri_lanka_material", true)
	var surface := PlaneMesh.new()
	surface.size = Vector2.ONE * 2600.
	surface.subdivide_width = 160
	surface.subdivide_depth = 160
	sea.mesh = surface
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/environment_water.gdshader")
	material.set_shader_parameter("ocean", true)
	sea.material_override = material
	world.add_child(sea)

func write_json(path: String, value: Dictionary) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(value, "  ") + "\n")

func apply_rock(model: Node3D, directory: String) -> void:
	var finishes := {}
	for variant in ["dry", "wet"]:
		var material := StandardMaterial3D.new()
		var prefix := directory.path_join("rock-" + variant)
		material.albedo_texture = ImageTexture.create_from_image(Image.load_from_file(prefix + ".jpg"))
		material.normal_enabled = true
		material.normal_scale = .6
		material.normal_texture = ImageTexture.create_from_image(Image.load_from_file(prefix + "-normal.png"))
		material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		material.roughness_texture = ImageTexture.create_from_image(Image.load_from_file(prefix + "-roughness.png"))
		material.uv1_triplanar = true
		material.uv1_world_triplanar = true
		material.uv1_scale = Vector3.ONE * .38
		var rock := ShaderMaterial.new()
		rock.shader = load("res://sdk/galle-fort/coastal_surface.gdshader")
		rock.set_shader_parameter("frequency",.22)
		rock.set_shader_parameter("rock",true)
		for pair in [["albedo_tex",".jpg"],["normal_tex","-normal.png"],["rough_tex","-roughness.png"]]:
			var img := Image.load_from_file(prefix+pair[1])
			img.generate_mipmaps()
			rock.set_shader_parameter(pair[0],ImageTexture.create_from_image(img))
		finishes[variant] = rock
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var name_text := String(mesh.name)
		if "Line69" in name_text or "Line70" in name_text:
			mesh.material_override = finishes.wet
		elif "GalleFortBack" in name_text:
			mesh.material_override = finishes.dry

# Trace the projected fort geometry on a two-metre grid, preserving coastal recesses.
func perimeter(model: Node3D) -> PackedVector3Array:
	var raster := BitMap.new()
	var origin := Vector2(-1024, -1024)
	raster.create(Vector2i(1024, 1024))
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var faces := mesh.mesh.get_faces()
		var pose := model.transform * mesh.transform
		for i in range(0, faces.size(), 3):
			var triangle := PackedVector2Array()
			for k in 3:
				var v := pose * faces[i+k]
				triangle.append((Vector2(v.x,v.z)-origin)/2.)
			var box := Rect2(triangle[0],Vector2.ZERO).expand(triangle[1]).expand(triangle[2])
			for y in range(maxi(0, floori(box.position.y)), mini(1024, ceili(box.end.y)+1)):
				for x in range(maxi(0, floori(box.position.x)), mini(1024, ceili(box.end.x)+1)):
					if Geometry2D.is_point_in_polygon(Vector2(x+.5,y+.5),triangle):
						raster.set_bit(x,y,true)
	raster.grow_mask(4, Rect2i(0,0,1024,1024))
	var polygons := raster.opaque_to_polygons(Rect2i(0,0,1024,1024),3.)
	var coast := PackedVector2Array()
	var largest := 0.
	for poly in polygons:
		var area := 0.
		for i in poly.size():
			area += poly[i].cross(poly[(i+1)%poly.size()])
		if absf(area)>largest:
			largest=absf(area)
			coast=poly
	for i in coast.size(): coast[i]=coast[i]*2.+origin
	var outline := Geometry2D.offset_polygon(coast,18.,Geometry2D.JOIN_ROUND)[0]
	var first := 0
	var longest := 0.
	for i in outline.size():
		var length := outline[i].distance_to(outline[(i + 1) % outline.size()])
		if length > longest:
			longest = length
			first = i
	var raw := []
	var midpoint := outline[first].lerp(outline[(first + 1) % outline.size()], .5)
	raw.append([midpoint.x, midpoint.y])
	for step in outline.size():
		var p := outline[(first + 1 + step) % outline.size()]
		raw.append([p.x, p.y])
	return racing_line(raw)

func add_ground(world: Node3D, samples: PackedVector3Array) -> void:
	var polygon := PackedVector2Array()
	for p in samples:
		polygon.append(Vector2(p.x, p.z))
	var beach := Geometry2D.offset_polygon(polygon, 23., Geometry2D.JOIN_ROUND)[0]
	var indices := Geometry2D.triangulate_polygon(beach)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in indices:
		var p := beach[index]
		surface.set_normal(Vector3.UP)
		surface.add_vertex(Vector3(p.x, -.7, p.y))
	var ground := MeshInstance3D.new()
	ground.name = "CoastalSand"
	ground.mesh = surface.commit()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("b0a386")
	material.roughness = .98
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	ground.material_override = landscape_material("coastal_sand", .23)
	world.add_child(ground)

func add_palms(world: Node3D, samples: PackedVector3Array) -> void:
	var path := "res://leo_racer_sri_lanka/source_maps/palm_coconut_tall_lod1.glb"
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(ProjectSettings.globalize_path(path), state) != OK:
		return
	var palm := document.generate_scene(state)
	var center := Vector3.ZERO
	for p in samples:
		center += p
	center /= samples.size()
	var poses: Array[Transform3D] = []
	for i in range(20, samples.size(), 25):
		var point := samples[i]
		var tangent := (samples[(i+1)%samples.size()]-samples[i-1]).normalized()
		var across := tangent.cross(Vector3.UP)
		point += across * (11.5 if i % 3 else -13.)
		point.y = -.7
		poses.append(Transform3D(Basis(Vector3.UP, i * .73), point))
	var parts := palm.find_children("*", "MeshInstance3D", true, false)
	if palm is MeshInstance3D: parts.append(palm)
	assert(not parts.is_empty())
	print("Palm placements ", poses.size(), " mesh parts ", parts.size())
	for part: MeshInstance3D in parts:
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = part.mesh
		for index in instances.mesh.get_surface_count():
			var finish := StandardMaterial3D.new()
			var family := "palm_bark" if index == 0 else "palm_fronds"
			var img := Image.load_from_file("res://leo_racer_sri_lanka/textures/"+family+"_albedo.png")
			img.generate_mipmaps()
			finish.albedo_texture = ImageTexture.create_from_image(img)
			finish.roughness = .92
			finish.cull_mode = BaseMaterial3D.CULL_DISABLED
			if index > 0: finish.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			instances.mesh.surface_set_material(index,finish)
		instances.instance_count = poses.size()
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = instances
		batch.name = "WennappuwaPalms"
		var transforms: Array[Transform3D] = []
		for pose in poses:
			var adjusted := pose * part.transform
			adjusted.origin.y -= part.mesh.get_aabb().position.y
			transforms.append(adjusted)
		load("res://sdk/track-kit/scene_instances.gd").store(batch, transforms)
		world.add_child(batch)
	palm.free()

func landscape_material(id: String, frequency: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://sdk/galle-fort/coastal_surface.gdshader")
	mat.set_shader_parameter("frequency",frequency)
	var img := Image.load_from_file("res://leo_racer_sri_lanka/textures/"+id+"_albedo.png")
	img.generate_mipmaps()
	mat.set_shader_parameter("albedo_tex",ImageTexture.create_from_image(img))
	return mat
