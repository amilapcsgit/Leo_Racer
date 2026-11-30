extends "res://tools/bake_wennappuwa_sri_lanka.gd"
## Clear architectural footprints from the finished Beta 6 scenery without touching the route.

var removed := 0

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		push_error("Pass the source track folder and a distinct output folder")
		quit(2)
		return
	var source := args[0]
	var output := args[1]
	var manifest := json(source.path_join("manifest.json"))
	for entry in manifest.packs:
		if not ProjectSettings.load_resource_pack(source.path_join(entry.file)):
			push_error("Could not mount "+String(entry.file))
			quit(2)
			return
	DirAccess.make_dir_recursive_absolute(output)
	baker = Baker.new(output.get_base_dir().path_join(".clearance-bake"),"res://mods/tracks/wennappuwa/landmark_clearance/")
	baker.retained_prefixes.append("res://mods/tracks/wennappuwa/")
	var resident := (load(manifest.scene) as PackedScene).instantiate()
	for name in ["WennappuwaChurch","WennappuwaSchool"]:
		var landmark := resident.find_child(name,true,false) as Node3D
		if not landmark:
			push_error("Missing landmark "+name)
			resident.free()
			quit(2)
			return
		landmark_bounds.append(measure(landmark,ancestor_pose(landmark)).grow(2.0))
	var resident_collisions := collision_signature(resident)
	var prior := removed
	clear_buildings(resident,Transform3D.IDENTITY)
	if resident_collisions != collision_signature(resident):
		push_error("Resident collision changed")
		resident.free()
		quit(2)
		return
	if removed != prior:
		manifest.scene=baker.pack(resident,"resident")
	resident.free()
	var cells := json(source.path_join("cells.json"))
	var changed := 0
	for cell in cells.cells:
		var scene := (load(cell.scene) as PackedScene).instantiate()
		prior = removed
		clear_buildings(scene,Transform3D.IDENTITY)
		if removed != prior:
			changed += 1
			cell.scene=baker.pack(scene,String(cell.id))
		scene.free()
	if removed > 0:
		var overlay := output.path_join("landmark-clearance.pck")
		if not baker.flush(overlay):
			quit(2)
			return
		manifest.packs.append({"file":"landmark-clearance.pck","sha256":FileAccess.get_sha256(overlay)})
	write_json(output.path_join("manifest.json"),manifest)
	write_json(output.path_join("cells.json"),cells)
	print("WENN_LANDMARK_CLEARANCE ",JSON.stringify({"removed_building_parts":removed,"changed_cells":changed,"resident_colliders":resident_collisions.size(),"status":"PASS"}))
	quit()

func ancestor_pose(node: Node3D) -> Transform3D:
	var pose := Transform3D.IDENTITY
	var parent := node.get_parent() as Node3D
	while parent:
		pose=parent.transform*pose
		parent=parent.get_parent() as Node3D
	return pose

func measure(node: Node3D, pose: Transform3D) -> AABB:
	pose *= node.transform
	var bounds: AABB = pose * node.mesh.get_aabb() if node is MeshInstance3D and node.mesh else AABB()
	for child: Node3D in node.find_children("*","MeshInstance3D",true,false):
		var local := ancestor_pose(child)
		var part: AABB = (local * child.transform)*child.mesh.get_aabb()
		bounds=part if bounds.size==Vector3.ZERO else bounds.merge(part)
	return bounds

func architectural(mesh: Mesh) -> bool:
	if not mesh:return false
	var label := mesh.resource_name.to_lower()
	return label.begins_with("module_") or label.contains("building") or label.contains("facade")

func in_footprint(bounds: AABB) -> bool:
	for landmark in landmark_bounds:
		if bounds.position.x < landmark.end.x and bounds.end.x > landmark.position.x and bounds.position.z < landmark.end.z and bounds.end.z > landmark.position.z:
			return true
	return false

func clear_buildings(node: Node, pose: Transform3D) -> void:
	if node.name == "WennappuwaChurch" or node.name == "WennappuwaSchool":
		return
	if node is Node3D:pose*=node.transform
	for child in node.get_children():
		clear_buildings(child,pose)
	if node is MeshInstance3D and architectural(node.mesh) and in_footprint(pose*node.mesh.get_aabb()):
		removed+=1
		node.free()
	elif node is MultiMeshInstance3D and node.multimesh and architectural(node.multimesh.mesh):
		var mesh: Mesh = node.multimesh.mesh
		var old: Array[Transform3D] = transforms(node)
		var remaining: Array[Transform3D] = []
		var colors := PackedColorArray()
		var buffer: PackedFloat32Array = node.get_meta("instance_buffer",PackedFloat32Array())
		for index in old.size():
			if in_footprint(pose*old[index]*mesh.get_aabb()):
				removed+=1
				continue
			remaining.append(old[index])
			if node.multimesh.use_colors:
				var start := index*16+12
				colors.append(Color(buffer[start],buffer[start+1],buffer[start+2],buffer[start+3]))
		if remaining.size() == old.size():return
		if remaining.is_empty():
			node.free()
			return
		var multi := MultiMesh.new()
		multi.transform_format=MultiMesh.TRANSFORM_3D
		multi.use_colors=node.multimesh.use_colors
		multi.mesh=mesh
		multi.instance_count=remaining.size()
		node.multimesh=multi
		LeoSceneInstances.store(node,remaining,colors)
