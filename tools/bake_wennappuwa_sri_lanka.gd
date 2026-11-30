extends SceneTree
## Repack only visual geometry. Preserve all exported route and collision data.
const Baker := preload("res://sdk/track-kit/resource_baker.gd")
const ROOT := "res://leo_racer_sri_lanka/"
const DECOR_DISTANCE := 125.0

var catalog: Dictionary
var terrain_bins := {}
var fixed_foliage: Node3D
var dome_texture: Texture2D
var tower_bounds := AABB()
var landu_variants: Array[Node3D] = []
var landmark_bounds: Array[AABB] = []
var road: ShaderMaterial
var ground: ShaderMaterial
var paving: ShaderMaterial
var library := {}
var water_variants := {}
var points := PackedVector3Array()
var nearest_cache := {}
var far_boxes := {}
var wall_cache := {}
var shared_meshes := {}
var silhouette_mesh: BoxMesh
var silhouette_material: StandardMaterial3D
var stats := {"palms":0,"shrubs":0,"grass":0,"far_parts_removed":0,"silhouettes":0,"hidden_groups":0,"surfaces":{}}
var baker: RefCounted

func _initialize() -> void:
	run.call_deferred()

func json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func write_json(path: String, data: Dictionary) -> void:
	FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(data,"  ")+"\n")

func run() -> void:
	var baseline := ""
	var output := ""
	var panorama_source := ""
	var kandy_source := ""
	var landmarks: Array[String] = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--baseline="):baseline=arg.trim_prefix("--baseline=")
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
		if arg.begins_with("--panorama="):panorama_source=arg.trim_prefix("--panorama=")
		if arg.begins_with("--kandy="):kandy_source=arg.trim_prefix("--kandy=")
		if arg.begins_with("--landmark="):landmarks.append(arg.trim_prefix("--landmark="))
	if baseline.is_empty() or output.is_empty() or baseline==output:
		push_error("Pass distinct --baseline and --output folders")
		quit(2)
		return
	var manifest := json(baseline.path_join("manifest.json"))
	if manifest.id!="wennappuwa" or not ProjectSettings.load_resource_pack(baseline.path_join("scenery.pck")):
		push_error("Could not mount baseline scenery")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output)
	catalog=json(ROOT+"asset_catalog.json")
	for row in json(baseline.path_join("route.json")).points:
		points.append(Vector3(row[0],row[1],row[2]))
	baker=Baker.new(output.get_base_dir().path_join(".wenn285-bake"),"res://mods/tracks/wennappuwa/sri_lanka_beta5/")
	baker.retained_prefixes.append(String(manifest.scene).get_base_dir()+"/")
	if not bake_sky(manifest, panorama_source, output):
		quit(2)
		return
	load_landu(kandy_source)
	setup_materials()
	silhouette_mesh=BoxMesh.new()
	silhouette_mesh.size=Vector3.ONE
	silhouette_material=StandardMaterial3D.new()
	silhouette_material.albedo_color=Color("9b9b8a")
	silhouette_material.roughness=0.95
	var resident := (load(manifest.scene) as PackedScene).instantiate()
	var before_collision:=collision_signature(resident)
	fixed_foliage=Node3D.new()
	fixed_foliage.name="GroundedRoadsideFoliage"
	resident.add_child(fixed_foliage)
	add_panorama_dome(resident)
	var cell_index := json(baseline.path_join("cells.json"))
	index_terrain(resident, Transform3D.IDENTITY)
	for cell in cell_index.cells:
		var tile := (load(cell.scene) as PackedScene).instantiate()
		index_terrain(tile, Transform3D.IDENTITY)
		tile.free()
	for index in landmarks.size():
		if not place_landmark(resident, landmarks[index], index):
			push_error("Could not place " + landmarks[index])
			quit(2)
			return
	rewrite(resident,Transform3D.IDENTITY,false)
	if collision_signature(resident)!=before_collision:
		push_error("Visual pass altered resident collision")
		quit(2)
		return
	stats["resident_colliders"]=before_collision.size()

	for cell in cell_index.cells:
		var node := (load(cell.scene) as PackedScene).instantiate()
		far_boxes.clear()
		rewrite(node,Transform3D.IDENTITY,true)
		cell.scene=baker.pack(node,String(cell.id))
		node.free()
	manifest.scene=baker.pack(resident,"resident")
	resident.free()
	if not baker.flush(output.path_join("sri-lanka-visuals.pck")):
		push_error("Could not write pilot visuals")
		quit(2)
		return
	manifest.packs.append({"file":"sri-lanka-visuals.pck","sha256":FileAccess.get_sha256(output.path_join("sri-lanka-visuals.pck"))})
	write_json(output.path_join("manifest.json"),manifest)
	write_json(output.path_join("cells.json"),cell_index)
	write_json(output.path_join("sri-lanka-pilot.json"),stats)
	print("WENNAPPUWA_PILOT ",JSON.stringify(stats))
	for template in landu_variants:template.free()
	quit()

func collision_signature(root_node: Node) -> Array:
	var rows := []
	for node: CollisionShape3D in root_node.find_children("*","CollisionShape3D",true,false):
		rows.append([String(root_node.get_path_to(node)),node.transform,node.get_parent().transform,node.shape.resource_path if node.shape else ""])
	return rows

func material_for(id: String) -> Material:
	if not library.has(id):
		var entry: Dictionary=catalog.water[id.trim_prefix("water_")] if id.begins_with("water_") else catalog.materials[id]
		library[id]=load(entry.path)
	return library[id]

func bind_maps(material: ShaderMaterial, id: String, bindings: Dictionary) -> void:
	var maps: Dictionary=catalog.materials[id].maps
	for key in bindings:
		if maps.has(key):material.set_shader_parameter(bindings[key],load(maps[key]))

func setup_materials() -> void:
	road=ShaderMaterial.new()
	var shader := Shader.new()
	shader.code=load("res://shaders/road_premium.gdshader").code.replace("varying vec3 wp;", "varying vec3 wp;\nuniform sampler2D ao_map : filter_linear_mipmap, repeat_enable;\nuniform sampler2D height_map : filter_linear_mipmap, repeat_enable;").replace("METALLIC=0.0;","AO=mix(1.0,texture(ao_map,uv).r,0.35);\nROUGHNESS=clamp(ROUGHNESS+(texture(height_map,uv).r-0.5)*0.05*(1.0-smoothstep(0.02,0.18,footprint)),0.0,1.0);\nMETALLIC=0.0;")
	road.shader=shader
	road.set_shader_parameter("base_albedo_gain",0.78)
	road.set_shader_parameter("base_roughness",0.68)
	bind_maps(road,"road_asphalt",{"albedo":"color_map","normal":"normal_map","roughness":"rough_map","ao":"ao_map","height":"height_map"})
	ground=ShaderMaterial.new()
	ground.shader=preload("res://shaders/ground_premium.gdshader")
	ground.set_shader_parameter("grass_repeat_m",32.0)
	ground.set_shader_parameter("grass_min_height",3.5)
	ground.set_shader_parameter("grass_displacement",true)
	for binding in {"grass_albedo":"basecolor.jpg","grass_normal":"normal.jpg","grass_roughness":"roughness.jpg","grass_ao":"ambientOcclusion.jpg","grass_height":"height.png"}:
		var files := {"grass_albedo":"basecolor.jpg","grass_normal":"normal.jpg","grass_roughness":"roughness.jpg","grass_ao":"ambientOcclusion.jpg","grass_height":"height.png"}
		ground.set_shader_parameter(binding,load("res://assets/materials/stylized_grass/"+files[binding]))
	ground.set_shader_parameter("ground_albedo",preload("res://assets/materials/Concrete034_2K-JPG_Color.jpg"))
	ground.set_shader_parameter("ground_normal",preload("res://assets/materials/Concrete034_2K-JPG_NormalGL.jpg"))
	paving=ShaderMaterial.new()
	paving.shader=load("res://shaders/ground_premium.gdshader")
	paving.set_shader_parameter("landscaped",false)
	bind_maps(paving,"concrete_weathered",{"albedo":"ground_albedo","normal":"ground_normal"})
	bind_maps(paving,"concrete_weathered",{"albedo":"grass_albedo","normal":"grass_normal","roughness":"grass_roughness","ao":"grass_ao","height":"grass_height"})

func set_surface(node: GeometryInstance3D, material: Material, role: String) -> void:
	node.material_override=material
	node.set_meta("sri_lanka_material",true)
	stats.surfaces[role]=int(stats.surfaces.get(role,0))+1

func rewrite(node: Node, parent_pose: Transform3D, streamed: bool) -> void:
	var pose := parent_pose
	if node is Node3D:pose=parent_pose*node.transform
	for child in node.get_children():
		rewrite(child,pose,streamed)
	if node is MeshInstance3D and node.mesh:
		var role := String(node.get_meta("surface_role",""))
		var original := node.get_active_material(0) as ShaderMaterial
		var code := original.shader.code if original and original.shader else ""
		if role == "race_road":
			node.set_meta("road_surface279",true)
			node.set_meta("street_receiver",true)
			set_surface(node,road,"asphalt")
		elif role.begins_with("terrain_"):
			set_surface(node,ground,"ground")
			if role == "terrain_verge":
				node.mesh = refine_verge(node.mesh)
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif role=="water" or code.contains("uniform bool ocean"):
			node.set_meta("surface_role","water")
			var ocean: bool=original and original.get_shader_parameter("ocean")==true
			set_surface(node,shore_water(original,ocean),"water")
		elif code.contains("rough_map") and code.contains("color_map") and not code.contains("lake_radius"):
			node.set_meta("surface_role","paving")
			set_surface(node,paving,"paving")
		return
	if not node is MultiMeshInstance3D or not node.multimesh or not streamed or not node.multimesh.mesh:
		return
	var asset := String(node.get_meta("shared_asset","")).get_file()
	if asset.begins_with("palm_"):
		if not asset.contains("_lod"):
			var family := ["palm_coconut_small","palm_coconut_tall","palm_coconut_leaning"]
			var index := int(asset.get_basename().get_slice("_",1))
			var poses := transforms(node)
			stats.palms+=poses.size()
			replace_foliage(node,family[clampi(index,0,2)],poses)
		node.free()
	elif asset.begins_with("bush_common"):
		var poses := transforms(node)
		stats.shrubs+=poses.size()
		var understory: Array[Transform3D]=[]
		var shrubs: Array[Transform3D]=[]
		var clumps: Array[Transform3D]=[]
		for location in poses:
			var fingerprint := absi(hash(location.origin))
			if fingerprint % 7 == 0:understory.append(location.scaled_local(Vector3.ONE*0.62))
			else:shrubs.append(location)
			if fingerprint % 4 == 0:clumps.append(location.scaled_local(Vector3.ONE*0.62))
		replace_foliage(node,"shrub_tropical",shrubs)
		replace_foliage(node,"tree_broadleaf_small",understory)
		replace_foliage(node,"grass_tuft_02",clumps)
		stats.grass+=clumps.size()
		node.free()
	elif node.multimesh.mesh.resource_name.begins_with("module_"):
		reduce_buildings(node,pose)

func transforms(node: MultiMeshInstance3D) -> Array[Transform3D]:
	var results: Array[Transform3D]=[]
	var buffer: PackedFloat32Array=node.get_meta("instance_buffer",PackedFloat32Array())
	var stride := 12+(4 if node.multimesh.use_colors else 0)+(4 if node.multimesh.use_custom_data else 0)
	for offset in range(0,buffer.size(),stride):
		if buffer.size()-offset<stride:break
		var x:=Vector3(buffer[offset],buffer[offset+4],buffer[offset+8])
		var y:=Vector3(buffer[offset+1],buffer[offset+5],buffer[offset+9])
		var z:=Vector3(buffer[offset+2],buffer[offset+6],buffer[offset+10])
		var origin:=Vector3(buffer[offset+3],buffer[offset+7],buffer[offset+11])
		results.append(Transform3D(Basis(x,y,z),origin))
	return results

func replace_foliage(node: MultiMeshInstance3D, id: String, poses: Array[Transform3D]) -> void:
	var is_grass := id.begins_with("grass_")
	var buckets := {}
	var world_pose := node.transform
	var parent := node.get_parent() as Node3D
	while parent:
		world_pose = parent.transform * world_pose
		parent = parent.get_parent() as Node3D
	var inverse := world_pose.affine_inverse()
	for instance in poses:
		var point := world_pose * instance.origin
		var elevation := terrain_height(point)
		if not is_finite(elevation) or in_landmark(point) or (id.begins_with("grass_") and elevation < 3.5):
			continue
		point.y = elevation
		var route_point := points[nearest(point)]
		var clearance := Vector2(point.x-route_point.x,point.z-route_point.z).length()
		if not is_grass and clearance > 72.0:
			continue
		instance.origin = inverse * point
		if id.begins_with("palm_") and not landu_variants.is_empty():
			var line := points[nearest(point)]
			var offset := Vector2(point.x-line.x,point.z-line.z).length()
			var variation := absi(hash(Vector2i(roundi(point.x),roundi(point.z))))
			if offset >= 23.0 and offset <= 45.0 and variation % 5 == 0:
				var model := landu_variants[variation % landu_variants.size()].duplicate() as Node3D
				fixed_foliage.add_child(model,true)
				model.position = point
				for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
					part.visibility_range_begin = 0.0
					part.visibility_range_end = 0.0
					part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					part.set_meta("sri_lanka_material",true)
				stats["landu"] = int(stats.get("landu",0))+1
				continue
		var key:=Vector2i(floori(instance.origin.x/28.),floori(instance.origin.z/28.))
		if not buckets.has(key):buckets[key]=[]
		buckets[key].append(instance)
	var lods: Array=catalog.models[id].lods
	lods = lods.slice(1,2) if lods.size() > 1 else lods
	for bucket in buckets.values():
		var group: Array[Transform3D]=[]
		group.assign(bucket)
		for index in lods.size():
			var lod: Dictionary=lods[index]
			if not shared_meshes.has(lod.mesh):shared_meshes[lod.mesh]=load(lod.mesh)
			var mesh: Mesh=shared_meshes[lod.mesh]
			var adjusted: Array[Transform3D] = []
			for instance in group:
				instance.origin -= instance.basis.y * mesh.get_aabb().position.y
				adjusted.append(instance)
			var batch:=new_batch(node.get_parent() if is_grass else fixed_foliage,id,mesh,adjusted)
			batch.transform=node.transform if is_grass else world_pose
			batch.visibility_range_begin=0.0 if index==0 else float(lod.range_begin_m)
			batch.visibility_range_end = 42.0 if is_grass else 0.0
			if not is_grass:stats["fixed_foliage"] = int(stats.get("fixed_foliage",0))+adjusted.size()
			batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			batch.set_meta("sri_lanka_material",true)
			if is_grass:batch.set_meta("pilot_grass",true)
			else:batch.set_meta("pilot_foliage",true)

func new_batch(parent: Node, title: String, mesh: Mesh, poses: Array[Transform3D]) -> MultiMeshInstance3D:
	var node:=MultiMeshInstance3D.new()
	node.name=title
	var instances:=MultiMesh.new()
	instances.transform_format=MultiMesh.TRANSFORM_3D
	instances.mesh=mesh
	instances.instance_count=poses.size()
	node.multimesh=instances
	LeoSceneInstances.store(node,poses)
	parent.add_child(node,true)
	return node

func nearest(point: Vector3) -> int:
	var key := Vector2i(floori(point.x/4.),floori(point.z/4.))
	if nearest_cache.has(key):return nearest_cache[key]
	var index := 0
	var best := INF
	for i in points.size():
		var dx := point.x-points[i].x
		var dz := point.z-points[i].z
		var distance := dx*dx+dz*dz
		if distance<best:
			best=distance
			index=i
	nearest_cache[key]=index
	return index

func reduce_buildings(node: MultiMeshInstance3D, pose: Transform3D) -> void:
	var poses:=transforms(node)
	if poses.is_empty():return
	var nearby: Array[Transform3D]=[]
	var mesh: Mesh=node.multimesh.mesh
	for instance in poses:
		var bound := (pose*instance)*mesh.get_aabb()
		var point := bound.get_center()
		if in_landmark(point):continue
		var route_point := points[nearest(point)]
		if Vector2(point.x-route_point.x,point.z-route_point.z).length()<=DECOR_DISTANCE:
			nearby.append(instance)
			continue
		var key:=Vector2i(floori(point.x/13.),floori(point.z/13.))
		far_boxes[key]=bound if not far_boxes.has(key) else (far_boxes[key] as AABB).merge(bound)
		stats.far_parts_removed+=1
	if nearby.is_empty():
		node.free()
		return
	if nearby.size()!=poses.size():
		var reduced:=new_batch(node.get_parent(),"RoadsideFacade",mesh,nearby)
		reduced.transform=node.transform
		reduced.cast_shadow=node.cast_shadow
		reduced.material_override=node.material_override
		node.free()
		node=reduced
	apply_facade_detail(node,mesh)

func apply_facade_detail(node: MultiMeshInstance3D, mesh: Mesh) -> void:
	var original: Material=node.material_override if node.material_override else mesh.surface_get_material(0)
	if not original is StandardMaterial3D or not original.albedo_texture:return
	var key:=original.resource_path if not original.resource_path.is_empty() else str(original.get_instance_id())
	if not wall_cache.has(key):
		var facade:=original.duplicate() as StandardMaterial3D
		var detail:=material_for("wall_concrete") as StandardMaterial3D
		facade.normal_enabled=true
		facade.normal_texture=detail.normal_texture
		facade.normal_scale=0.26
		facade.roughness=0.84
		wall_cache[key]=facade
	set_surface(node,wall_cache[key],"facade")

func add_silhouettes(parent: Node3D) -> void:
	if far_boxes.is_empty():return
	var silhouettes: Array[Transform3D]=[]
	var boxes:=far_boxes.values()
	for box: AABB in boxes:
		if box.size.y<1.8 or box.size.x<2.0 or box.size.z<2.0:continue
		var point:=box.get_center()
		var top:=Vector3(point.x,box.end.y-0.2,point.z)
		var index:=nearest(point)
		var seen:=false
		for step in [-10,0,10]:
			var eye:=points[posmod(index+step,points.size())]+Vector3.UP*3.4
			var blocked:=false
			for obstruction: AABB in boxes:
				if obstruction==box:continue
				if obstruction.intersects_segment(eye,top)!=null:
					blocked=true
					break
			if not blocked:seen=true;break
		if not seen:
			stats.hidden_groups+=1
			continue
		var size:=box.size
		size.x=minf(size.x,20.)
		size.z=minf(size.z,20.)
		silhouettes.append(Transform3D(Basis.from_scale(size),point))
	if silhouettes.is_empty():return
	var batch:=new_batch(parent,"DistantBuildingSilhouettes",silhouette_mesh,silhouettes)
	batch.material_override=silhouette_material
	batch.visibility_range_end=440.
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stats.silhouettes+=silhouettes.size()

func refine_verge(mesh: Mesh) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		write_verge_triangle(surface, faces[i], faces[i+1], faces[i+2], 1)
	return surface.commit()

func write_verge_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, levels: int) -> void:
	if levels == 0:
		for p in [a, b, c]:
			surface.set_normal(Vector3.UP)
			surface.add_vertex(p)
		return
	var ab := (a+b)*0.5
	var bc := (b+c)*0.5
	var ca := (c+a)*0.5
	write_verge_triangle(surface, a, ab, ca, levels-1)
	write_verge_triangle(surface, ab, b, bc, levels-1)
	write_verge_triangle(surface, ca, bc, c, levels-1)
	write_verge_triangle(surface, ab, bc, ca, levels-1)

func shore_water(original: ShaderMaterial, ocean: bool) -> ShaderMaterial:
	if water_variants.has(original):
		return water_variants[original]
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/environment_water.gdshader")
	material.set_shader_parameter("ocean",ocean)
	material.set_shader_parameter("shore_mode",1 if ocean else 2)
	if original and original.get_shader_parameter("shore_distance") is Texture2D:
		material.set_shader_parameter("shore_mode",3)
		for key in ["shore_distance", "shore_origin", "shore_extent"]:
			material.set_shader_parameter(key, original.get_shader_parameter(key))
	elif original:
		for key in ["coast_x","lake_center"]:
			var value: Variant = original.get_shader_parameter(key)
			if value != null:material.set_shader_parameter(key,value)
	water_variants[original] = material
	return material

func bake_sky(manifest: Dictionary, source: String, output: String, display_width: int = 4096) -> bool:
	var image := Image.load_from_file(source)
	if image == null or image.is_empty():
		push_error("Pass the generated panorama with --panorama")
		return false
	image.convert(Image.FORMAT_RGB8)
	image.resize(4096,2048,Image.INTERPOLATE_LANCZOS)
	var level := Image.create_empty(4096,2048,false,Image.FORMAT_RGB8)
	level.blit_rect(image,Rect2i(0,157,4096,1891),Vector2i.ZERO)
	var nadir := image.get_region(Rect2i(0,2000,4096,48))
	nadir.resize(4096,157)
	level.blit_rect(nadir,Rect2i(0,0,4096,157),Vector2i(0,1891))
	image=level
	var brightest := 0.0
	var sun := Vector2i(2600,900)
	for y in range(720,995,4):
		for x in range(2048,3800,4):
			var c := image.get_pixel(x,y)
			var score := c.get_luminance() + (c.r-c.b)*.18
			if score > brightest:
				brightest=score
				sun=Vector2i(x,y)
	var approach := (points[5]-points[points.size()-5]).normalized()
	var shift := roundi((atan2(approach.x,approach.z)/TAU-.13)*4096.0)
	var panorama := Image.create_empty(4096,2048,false,Image.FORMAT_RGB8)
	var offset := posmod(-shift,4096)
	panorama.blit_rect(image,Rect2i(offset,0,4096-offset,2048),Vector2i.ZERO)
	panorama.blit_rect(image,Rect2i(0,0,offset,2048),Vector2i(4096-offset,0))
	sun.x=posmod(sun.x+shift,4096)
	var visual := panorama.duplicate() as Image
	if display_width != 4096:
		visual.resize(display_width,display_width/2,Image.INTERPOLATE_LANCZOS)
	if visual.save_png(output.path_join("Wennappuwa-panorama-%dk.png" % (display_width/1024))) != OK:
		return false
	if display_width > 4096:
		visual.generate_mipmaps()
		if visual.compress(Image.COMPRESS_S3TC) != OK:
			push_error("Could not compress the high-resolution panorama")
			return false
	dome_texture=baker.resource(ImageTexture.create_from_image(visual))
	var small := panorama.duplicate() as Image
	small.resize(2048,1024,Image.INTERPOLATE_LANCZOS)
	var radiance := Image.create_empty(2048,1024,false,Image.FORMAT_RGBH)
	for y in range(1024):
		for x in range(2048):
			var dx := absf(float(x)-float(sun.x)*.5)
			dx=minf(dx,2048.0-dx)
			var delta := Vector2(dx*.5,float(y)-float(sun.y)*.5).length()
			var c := small.get_pixel(x,y).srgb_to_linear()
			var solar := 28.0*exp(-delta*delta*.32)
			radiance.set_pixel(x,y,c+Color(1.0,.80,.56)*solar)
	radiance.save_exr(output.path_join("Wennappuwa-radiance-2k.exr"))
	var lighting: Texture2D = baker.resource(ImageTexture.create_from_image(radiance))
	manifest.lighting.sky_visual_path = dome_texture.resource_path
	manifest.lighting.sky_lighting_path = lighting.resource_path
	manifest.lighting.sun_angles = -(Vector3(90.0-float(sun.y)*180.0/2048.0,180.0-float(sun.x)*360.0/4096.0,0.0))
	manifest.lighting.sun_angles = [manifest.lighting.sun_angles.x,manifest.lighting.sun_angles.y,0.0]
	manifest.lighting.sun_color = "ffe8bf"
	manifest.lighting.sun_energy = 1.40
	manifest.lighting.ambient_energy = .42
	manifest.lighting.sky_horizon_offset = 0.0
	return true

func add_panorama_dome(resident: Node3D) -> void:
	var sky := MeshInstance3D.new()
	sky.name="WennappuwaParallaxPanorama"
	var sphere := SphereMesh.new()
	sphere.radius=3600.0
	sphere.height=7200.0
	sphere.radial_segments=64
	sphere.rings=32
	sky.mesh=sphere
	sky.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader=preload("res://shaders/wennappuwa_panorama.gdshader")
	material.set_shader_parameter("panorama",dome_texture)
	sky.material_override=material
	sky.set_meta("sri_lanka_material",true)
	resident.add_child(sky)

func index_terrain(node: Node, pose: Transform3D) -> void:
	if node is Node3D:
		pose *= node.transform
	var mesh: Mesh
	if node is MeshInstance3D:
		mesh = node.mesh
	elif node is MultiMeshInstance3D and node.multimesh:
		mesh = node.multimesh.mesh
	if mesh and mesh.resource_name.begins_with("tower_") and not mesh.resource_name.begins_with("tower_lod"):
		if node is MultiMeshInstance3D:
			for transform in transforms(node):
				collect_tower_bounds(pose * transform * mesh.get_aabb())
		else:
			collect_tower_bounds(pose * mesh.get_aabb())
	if node is MeshInstance3D and node.mesh and String(node.get_meta("surface_role","")).begins_with("terrain_"):
		var faces: PackedVector3Array = node.mesh.get_faces()
		for i in range(0,faces.size(),3):
			var a := pose*faces[i]
			var b := pose*faces[i+1]
			var c := pose*faces[i+2]
			var lo := Vector2i(floori(minf(a.x,minf(b.x,c.x))/32.0),floori(minf(a.z,minf(b.z,c.z))/32.0))
			var hi := Vector2i(floori(maxf(a.x,maxf(b.x,c.x))/32.0),floori(maxf(a.z,maxf(b.z,c.z))/32.0))
			for z in range(lo.y,hi.y+1):
				for x in range(lo.x,hi.x+1):
					var key := Vector2i(x,z)
					if not terrain_bins.has(key):terrain_bins[key]=PackedVector3Array()
					terrain_bins[key].append_array(PackedVector3Array([a,b,c]))
	for child in node.get_children():
		index_terrain(child,pose)

func terrain_height(point: Vector3) -> float:
	var faces: PackedVector3Array = terrain_bins.get(Vector2i(floori(point.x/32.0),floori(point.z/32.0)),PackedVector3Array())
	var highest := -INF
	for i in range(0,faces.size(),3):
		var hit: Variant = Geometry3D.segment_intersects_triangle(Vector3(point.x,500.0,point.z),Vector3(point.x,-500.0,point.z),faces[i],faces[i+1],faces[i+2])
		if hit is Vector3:highest=maxf(highest,hit.y)
	return highest

func in_landmark(point: Vector3) -> bool:
	for bounds in landmark_bounds:
		if point.x >= bounds.position.x and point.x <= bounds.end.x and point.z >= bounds.position.z and point.z <= bounds.end.z:
			return true
	return false

func place_landmark(resident: Node3D, path: String, index: int) -> bool:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path,state)!=OK:
		return false
	var model := document.generate_scene(state) as Node3D
	if not model:return false
	var bounds := AABB()
	var base := true
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		var mesh_pose := mesh.transform
		var parent := mesh.get_parent() as Node3D
		while parent and parent != model:
			mesh_pose = parent.transform * mesh_pose
			parent = parent.get_parent() as Node3D
		var size := mesh_pose * mesh.get_aabb()
		bounds = size if base else bounds.merge(size)
		base = false
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if base or bounds.size.y <= 0.0:
		model.free()
		return false
	var station := points.size()- (32 if index == 0 else 62)
	var direction := (points[(station+1)%points.size()]-points[station-1]).normalized()
	var right := Vector3(-direction.z,0,direction.x).normalized()
	if tower_bounds.size.y < 10.0:
		push_error("Could not measure the telephone tower")
		model.free()
		return false
	var scale_factor := tower_bounds.size.y*0.51/bounds.size.y
	var depth := maxf(bounds.size.x,bounds.size.z)*scale_factor*.5
	var target := points[station] + right*maxf(34.0 if index == 0 else 150.0, depth+24.0)
	var ground_y := terrain_height(target)
	if not is_finite(ground_y):
		model.free()
		return false
	target.y = ground_y
	var wrapper := Node3D.new()
	wrapper.name = "WennappuwaChurch" if index == 0 else "WennappuwaSchool"
	resident.add_child(wrapper)
	wrapper.position = target
	wrapper.rotation.y = atan2(-right.x,-right.z)
	wrapper.add_child(model)
	model.scale = Vector3.ONE*scale_factor
	model.position = -Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)*scale_factor
	var scaled := wrapper.transform * model.transform * bounds
	var clearance := scaled.grow(12.0)
	for point in points:
		if point.x >= clearance.position.x and point.x <= clearance.end.x and point.z >= clearance.position.z and point.z <= clearance.end.z:
			push_error("Landmark footprint enters the race corridor: "+String(wrapper.name))
			wrapper.free()
			return false
	landmark_bounds.append(scaled.grow(2.0))
	print("WENN_LANDMARK ",wrapper.name," ",target," ",scaled.size," tower_height=",tower_bounds.size.y)
	return true

func load_landu(kandy_source: String) -> void:
	if kandy_source.is_empty():return
	for pack in ["scenery.pck","lighting.pck","ceylon-scenery.pck"]:
		if not ProjectSettings.load_resource_pack(kandy_source.path_join(pack)):return
	var path := "res://mods/tracks/kandy_lake/ceylon/cell_-1_-2.scn"
	var resource := load(path) as PackedScene
	if not resource:return
	var cell := resource.instantiate()
	for group in cell.find_children("Landu_Kelae*","Node3D",true,false).slice(0,3):
		if group.get_child_count() <= 0:continue
		var plant := group.get_child(0).duplicate() as Node3D
		plant.name = "LanduRoadsideTree"
		landu_variants.append(plant)
	cell.free()

func collect_tower_bounds(part: AABB) -> void:
	tower_bounds = part if tower_bounds.size == Vector3.ZERO else tower_bounds.merge(part)
