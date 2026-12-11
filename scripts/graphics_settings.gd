class_name LeoGraphicsSettings
extends Node
## Optional settings preserve the existing configuration and all unknown keys.
var game: Node3D
var resolution := Vector2i(1920,1080)
var aa := true
var glow := true
var motion_blur := false
var upscale := 0
var custom := false
var grass_3d := true
var hd_grass := false
var performance_mode := false
var show_fps := false
var ultra := false
var fps_label: Label
var environment_detail := 0
var draw_distance := 1
var pending := false
var previous := {}
var deadline := 0
signal display_finished

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	var overlay := CanvasLayer.new()
	overlay.layer = 110
	add_child(overlay)
	fps_label = Label.new()
	fps_label.position = Vector2(16, 12)
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_label.add_theme_constant_override("outline_size", 6)
	fps_label.hide()
	overlay.add_child(fps_label)
	get_tree().root.size_changed.connect(apply,CONNECT_DEFERRED)

func read(cfg: ConfigFile) -> void:
	var stored: Variant=cfg.get_value("graphics","resolution",Vector2i(1920,1080))
	if stored is Vector2i and stored.x>=640 and stored.y>=480:resolution=stored
	aa=bool(cfg.get_value("graphics","aa",true))
	glow=bool(cfg.get_value("graphics","glow",game.graphics_quality>0))
	motion_blur=bool(cfg.get_value("graphics","motion_blur",false))
	upscale=clampi(int(cfg.get_value("graphics","upscale",0)),0,2)
	custom=bool(cfg.get_value("graphics","custom",false))
	grass_3d=bool(cfg.get_value("graphics","grass_3d",true))
	hd_grass=bool(cfg.get_value("graphics","hd_grass",false))
	performance_mode=bool(cfg.get_value("graphics","performance_mode",false))
	show_fps=bool(cfg.get_value("graphics","show_fps",performance_mode))
	ultra=bool(cfg.get_value("graphics","ultra",false))
	environment_detail=clampi(int(cfg.get_value("graphics","environment_detail",0)),0,3)
	draw_distance=clampi(int(cfg.get_value("graphics","draw_distance",1)),0,3)
	if DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_WINDOWED:DisplayServer.window_set_size(resolution)

func write(cfg: ConfigFile) -> void:
	for key in ["resolution","aa","glow","motion_blur","upscale","custom","environment_detail","draw_distance","grass_3d","hd_grass","performance_mode","show_fps","ultra"]:
		cfg.set_value("graphics",key,previous.resolution if key=="resolution" and pending else get(key))

func set_option(key: String,value: Variant) -> void:
	if key not in ["aa","glow","motion_blur","upscale"]:return
	set(key,value);custom=true;ultra=false;game.apply_graphics();game.save_settings()

func set_environment_detail(value: int) -> void:
	environment_detail=clampi(value,0,3)
	game.apply_graphics()
	game.save_settings()

func set_draw_distance(value: int) -> void:
	draw_distance=clampi(value,0,3)
	game.save_settings()

func set_scenery_option(key: String, value: bool) -> void:
	set(key,value)
	if key=="performance_mode" and value:show_fps=true
	if key!="show_fps":custom=true;ultra=false
	game.apply_graphics()
	game.save_settings()

func preset(tier: int) -> void:
	ultra=tier==3
	if ultra:
		grass_3d=true
		hd_grass=true
		performance_mode=false
		environment_detail=3
		draw_distance=3
	aa=true;glow=tier>0;motion_blur=false;upscale=0;custom=false

func supported_upscaling() -> bool:
	return RenderingServer.get_current_rendering_method()=="forward_plus"

func apply_view(viewport: Viewport) -> void:
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	if aa and upscale == 0:
		viewport.msaa_3d = Viewport.MSAA_4X if ultra and not performance_mode else Viewport.MSAA_2X
	elif aa and not supported_upscaling():
		viewport.msaa_3d = Viewport.MSAA_2X
	if game.diagnostics_mode:
		var args := OS.get_cmdline_user_args()
		if "--sample-aa=2x" in args:
			viewport.msaa_3d = Viewport.MSAA_2X
		elif "--sample-aa=taa" in args and supported_upscaling():
			viewport.msaa_3d = Viewport.MSAA_DISABLED
			viewport.use_taa = true
	var dimensions:=Vector2(viewport.get_visible_rect().size)
	# Fullscreen stays at the monitor's native output; only 3D is scaled.
	# Split viewports each consume their share of the selected render resolution.
	var height:=maxf(1.,dimensions.y)
	var scale_3d:=minf(1.,float(resolution.y)/height)
	if supported_upscaling() and upscale>0:scale_3d*=.77 if upscale==1 else .67
	viewport.scaling_3d_scale=clampf(scale_3d,.25,1.)
	viewport.scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR2 if supported_upscaling() and upscale>0 else Viewport.SCALING_3D_MODE_BILINEAR

func apply() -> void:
	apply_view(get_tree().root)
	if game.split_view:
		for viewport in game.split_view.views:apply_view(viewport)
	if game.environment:game.environment.glow_enabled=glow

func preview_display(size: Vector2i,fullscreen: bool) -> void:
	if pending:revert_display()
	previous={"resolution":resolution,"size":DisplayServer.window_get_size(),"mode":DisplayServer.window_get_mode()}
	pending=true;deadline=Time.get_ticks_msec()+15000;resolution=size
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	if not fullscreen:DisplayServer.window_set_size(size)
	apply()

func confirm_display() -> void:
	if not pending:return
	pending=false;previous.clear();game.save_settings();display_finished.emit()

func revert_display() -> void:
	if not pending:return
	resolution=previous.resolution
	DisplayServer.window_set_mode(previous.mode);DisplayServer.window_set_size(previous.size)
	pending=false;previous.clear();apply();display_finished.emit()

func remaining() -> int:return maxi(0,ceili((deadline-Time.get_ticks_msec())/1000.))
func _process(_dt: float) -> void:
	fps_label.visible=show_fps
	if show_fps:fps_label.text="%d FPS" % Engine.get_frames_per_second()
	if pending and Time.get_ticks_msec()>=deadline:revert_display()
