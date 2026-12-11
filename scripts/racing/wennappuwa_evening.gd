extends RefCounted

const ROOT := "res://mods/tracks/wennappuwa/evening/"
const SKY := preload("res://shaders/wennappuwa_evening_sky.gdshader")
const GROUND := preload("res://shaders/wennappuwa_ground.gdshader")

static func uses_evening(track: LeoTrackDefinition) -> bool:
	return track.id == &"wennappuwa" and track.metadata.get("lighting", {}).get("sky_visual_path") == ROOT + "sky_visual.res"

static func make_sky(track: LeoTrackDefinition, profile: LeoArtProfile) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SKY
	material.set_shader_parameter("rotation_turns", float(track.metadata.lighting.get("sky_rotation_turns", 0.0)))
	material.set_shader_parameter("visual_panorama", LeoAssets.texture(profile.sky_visual_path))
	material.set_shader_parameter("lighting_panorama", LeoAssets.texture(profile.sky_lighting_path))
	return material

static func make_ground() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GROUND
	for map in ["grass_albedo", "grass_normal", "grass_roughness", "grass_ao", "grass_height", "soil_albedo", "sand_albedo"]:
		material.set_shader_parameter(map, LeoAssets.texture(ROOT + map + ".res"))
	return material

static func make_paving(source: ShaderMaterial) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * .42
	material.albedo_texture = source.get_shader_parameter("ground_albedo")
	material.albedo_color = Color("dad4c6")
	material.normal_enabled = true
	material.normal_texture = source.get_shader_parameter("ground_normal")
	material.normal_scale = .42
	material.roughness_texture = source.get_shader_parameter("grass_roughness")
	material.ao_enabled = true
	material.ao_texture = source.get_shader_parameter("grass_ao")
	return material

static func set_blades(field: GrassField) -> void:
	field.mapped_near_mesh = load(ROOT + "blade_clump.res") as Mesh
	field.blade_albedo = LeoAssets.texture(ROOT + "blade_albedo.res")
	field.blade_normal = LeoAssets.texture(ROOT + "blade_normal.res")
	field.blade_roughness = LeoAssets.texture(ROOT + "blade_roughness.res")
	field.profile.height = .23
	field.profile.density = .82
	field.profile.split_density = .48
	field.profile.root_color = Color("434725")
	field.profile.tip_color = Color("85813e")

static func restore_roadside_trees(world: Node3D) -> void:
	var mesh := load("res://assets/models/colombo/shade_tree_0.res") as Mesh
	if not mesh:
		return
	var bounds := mesh.get_aabb()
	var scale_factor := 7.0 / maxf(bounds.size.y, .01)
	for partial: Node3D in world.find_children("LanduRoadsideTree*", "Node3D", true, false):
		var tree := MeshInstance3D.new()
		tree.set_meta("restored_roadside_tree", true)
		tree.mesh = mesh
		tree.scale = Vector3.ONE * scale_factor
		tree.position = partial.position - Vector3.UP * bounds.position.y * scale_factor
		partial.get_parent().add_child(tree)
		partial.hide()

static func finish_barriers(world: Node3D) -> void:
	var concrete: StandardMaterial3D
	for node: MultiMeshInstance3D in world.find_children("*", "MultiMeshInstance3D", true, false):
		var batch := node.multimesh
		var box := batch.mesh as BoxMesh if batch else null
		if not box or batch.instance_count < 3000 or not is_equal_approx(box.size.x, .35) or not is_equal_approx(box.size.y, .8):
			continue
		if not concrete:
			var paving: ShaderMaterial
			for surface: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
				if surface.get_meta("surface_role", "") == "paving":
					paving = surface.get_active_material(0) as ShaderMaterial
					if paving:
						break
			if not paving:
				return
			concrete = make_paving(paving)
			concrete.albedo_color = Color("c6c2b9")
			concrete.roughness = .88
			concrete.metallic_specular = .19
			concrete.uv1_scale = Vector3.ONE * .65
		node.material_override = concrete
