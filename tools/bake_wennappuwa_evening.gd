extends SceneTree
## Builds the visual-only overlay from the supplied HDRIs, Bermuda mesh and Sri Lanka maps.
const PREFIX := "res://mods/tracks/wennappuwa/evening/"
const BERMUDA := "grass_bermuda_01_"

var packer := PCKPacker.new()
var output: String

func _initialize() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() != 5:
		push_error("Pass 4K HDR, 2K HDR, Bermuda directory, Sri Lanka textures directory and output directory")
		quit(2)
		return
	output = arguments[4]
	DirAccess.make_dir_recursive_absolute(output)
	var visual := Image.load_from_file(arguments[0])
	var radiance := Image.load_from_file(arguments[1])
	if not visual or not radiance or visual.get_size() != Vector2i(4096, 2048) or radiance.get_size() != Vector2i(2048, 1024):
		push_error("Both original HDR resolutions are required")
		quit(2)
		return
	var sun := sun_uv(radiance)
	var bearing := -105.0
	var meta := {"rotation_turns": sun.x - .5 - bearing / 360.0, "sun_angles": [sun.y * 180.0 - 90.0, bearing, 0.0]}
	if packer.pck_start(output.path_join("evening-visuals.pck")) != OK:
		quit(2)
		return
	var success := save_texture("sky_visual", visual, 4096) and save_texture("sky_radiance", radiance, 2048)
	success = success and save_bermuda(arguments[2])
	for field in ["albedo", "normal", "roughness", "ao", "height"]:
		var image := Image.load_from_file(arguments[3].path_join("terrain_grass_" + field + ".png"))
		success = save_texture("grass_" + field, image, 1024, field == "albedo") and success
	for pair in [["soil_albedo", "soil_sandy_albedo"], ["sand_albedo", "coastal_sand_albedo"]]:
		var image := Image.load_from_file(arguments[3].path_join(pair[1] + ".png"))
		success = save_texture(pair[0], image, 1024, true) and success
	if not success or packer.flush() != OK:
		quit(2)
		return
	FileAccess.open(output.path_join("evening-sky.json"), FileAccess.WRITE).store_string(JSON.stringify(meta))
	print("WENN_EVENING_BAKE ", JSON.stringify(meta))
	quit()

func sun_uv(image: Image) -> Vector2:
	var best := 0.0
	var peak := Vector2.ZERO
	for y in range(image.get_height() / 8, image.get_height() / 2):
		for x in image.get_width():
			var value := image.get_pixel(x, y).get_luminance()
			if value > best:
				best = value
				peak = Vector2(x + .5, y + .5)
	return peak / Vector2(image.get_size())

func store(name: String, resource: Resource) -> bool:
	var file := output.path_join(name + ".res")
	return ResourceSaver.save(resource, file, ResourceSaver.FLAG_COMPRESS) == OK and packer.add_file(PREFIX + name + ".res", file) == OK

func save_texture(name: String, image: Image, limit: int, compress_color: bool = false) -> bool:
	if not image or image.is_empty():
		push_error("Missing texture " + name)
		return false
	var size := image.get_size()
	if size.x > limit:
		image.resize(limit, roundi(float(size.y * limit) / size.x), Image.INTERPOLATE_LANCZOS)
	image.generate_mipmaps(name.ends_with("_normal"))
	if compress_color:
		image.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_SRGB)
	return store(name, ImageTexture.create_from_image(image))

func save_bermuda(folder: String) -> bool:
	var textures := folder.path_join("textures")
	var color := Image.load_from_file(textures.path_join(BERMUDA + "diff_4k.jpg"))
	var alpha := Image.load_from_file(textures.path_join(BERMUDA + "alpha_4k.png"))
	var normal := Image.load_from_file(textures.path_join(BERMUDA + "nor_gl_4k.png"))
	var roughness := Image.load_from_file(textures.path_join(BERMUDA + "rough_4k.png"))
	if not color or not alpha or not normal or not roughness:
		return false
	color.resize(2048, 2048, Image.INTERPOLATE_LANCZOS)
	alpha.resize(2048, 2048, Image.INTERPOLATE_LANCZOS)
	color.convert(Image.FORMAT_RGBA8)
	for y in color.get_height():
		for x in color.get_width():
			var pixel := color.get_pixel(x, y)
			pixel.a = alpha.get_pixel(x, y).r
			color.set_pixel(x, y, pixel)
	normal.convert(Image.FORMAT_RGB8)
	roughness.convert(Image.FORMAT_R8)
	if not save_texture("blade_albedo", color, 2048, true) or not save_texture("blade_normal", normal, 1024) or not save_texture("blade_roughness", roughness, 1024):
		return false
	var mesh: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("clump.json")))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in mesh.positions.size():
		var pos: Array = mesh.positions[i]
		var n: Array = mesh.normals[i]
		var uv: Array = mesh.uvs[i]
		surface.set_normal(Vector3(n[0], n[1], n[2]))
		surface.set_uv(Vector2(uv[0], uv[1]))
		surface.add_vertex(Vector3(pos[0], pos[1], pos[2]))
	surface.generate_tangents()
	return store("blade_clump", surface.commit())
