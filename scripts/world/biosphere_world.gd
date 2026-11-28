extends Node3D
## First BIOSPHERE world prototype: procedural terrain, water, vegetation and orbit camera.

@export_range(32.0, 128.0, 8.0) var world_size: float = 56.0
@export_range(32, 128, 8) var grid_resolution: int = 72
@export_range(0, 200, 1) var tree_count: int = 78
@export_range(0, 200, 1) var rock_count: int = 44
@export var world_seed: int = 4122026

var _terrain_noise: FastNoiseLite
var _lake_center := Vector2.ZERO
var _biome_noise: FastNoiseLite
var _edit_mode := false
var _edit_label: Label
var _brush_radius := 3.0
var _active_biome := 0

var _camera_pivot := Vector3(0.0, 0.0, 0.0)
var _camera_yaw := deg_to_rad(38.0)
var _camera_pitch := deg_to_rad(48.0)
var _camera_distance := 39.0
var _dragging := false
var _last_mouse := Vector2.ZERO
var _camera: Camera3D
var _clock_label: Label
var _status_label: Label


func _ready() -> void:
	_lake_center = Vector2(-world_size * 0.14, world_size * 0.09)
	_terrain_noise = FastNoiseLite.new()
	_terrain_noise.seed = world_seed
	_terrain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_terrain_noise.frequency = 0.042
	_terrain_noise.fractal_octaves = 3
	_terrain_noise.fractal_gain = 0.48
	_biome_noise = FastNoiseLite.new()
	_biome_noise.seed = world_seed + 1729
	_biome_noise.frequency = 0.055
	_create_environment()
	_create_lighting()
	_create_terrain()
	_create_water()
	_create_vegetation()
	_create_rocks()
	_create_camera()
	_create_hud()
	_create_phase2_tools()
	SimulationClock.clock_changed.connect(_on_clock_changed)
	_on_clock_changed(SimulationClock.day, SimulationClock.hour, SimulationClock.get_season())


func _process(delta: float) -> void:
	_update_camera(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed and _edit_mode:
			_edit_ground(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and _edit_mode:
			_paint_biome(event.position)
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = event.pressed
			_last_mouse = event.position
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_camera_distance = maxf(15.0, _camera_distance - 2.5)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_camera_distance = minf(75.0, _camera_distance + 2.5)

	if event is InputEventMouseMotion and _dragging:
		var motion: Vector2 = event.position - _last_mouse
		_camera_yaw -= motion.x * 0.006
		_camera_pitch = clampf(_camera_pitch - motion.y * 0.004, deg_to_rad(24.0), deg_to_rad(72.0))
		_last_mouse = event.position

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB:
			_edit_mode = not _edit_mode
			if _edit_label: _edit_label.text = "WORLD EDIT · " + ("ON" if _edit_mode else "OFF")
		elif event.keycode == KEY_B:
			_active_biome = (_active_biome + 1) % 5
			_update_edit_label()
		elif event.keycode == KEY_BRACKETLEFT:
			_brush_radius = maxf(1.0, _brush_radius - 0.5)
			_update_edit_label()
		elif event.keycode == KEY_BRACKETRIGHT:
			_brush_radius = minf(10.0, _brush_radius + 0.5)
			_update_edit_label()
		elif event.keycode == KEY_SPACE:
			SimulationClock.toggle_pause()
		elif event.keycode == KEY_1:
			SimulationClock.set_speed(1.0)
		elif event.keycode == KEY_2:
			SimulationClock.set_speed(2.0)
		elif event.keycode == KEY_3:
			SimulationClock.set_speed(4.0)


func _create_environment() -> void:
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.30, 0.48, 0.58)
	sky_material.sky_horizon_color = Color(0.78, 0.82, 0.76)
	sky_material.ground_bottom_color = Color(0.20, 0.27, 0.24)
	sky_material.ground_horizon_color = Color(0.67, 0.72, 0.64)
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.72
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.05
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.70, 0.78, 0.75)
	environment.fog_density = 0.006
	world_environment.environment = environment
	add_child(world_environment)


func _create_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_color = Color(1.0, 0.91, 0.76)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)


func _height_at(x: float, z: float) -> float:
	var broad := sin(x * 0.105 + 0.7) * 1.1 + cos(z * 0.12 - 0.4) * 0.9
	var detail := sin((x + z) * 0.24) * 0.3 + cos((x - z) * 0.19) * 0.22
	var ridge := maxf(0.0, sin(x * 0.075 + z * 0.045)) * 1.0
	var noise_height := _terrain_noise.get_noise_2d(x, z) * 1.35
	var lake_delta := Vector2(x - _lake_center.x, z - _lake_center.y)
	var basin_radius := maxf(70.0, world_size * world_size * 0.035)
	var shore_basin := -2.4 * exp(-lake_delta.length_squared() / basin_radius)
	return 1.55 + broad + detail + ridge + noise_height + shore_basin


func _create_terrain() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := world_size * 0.5
	var step := world_size / float(grid_resolution)
	var vertices: Array[Vector3] = []

	for z_index in range(grid_resolution + 1):
		for x_index in range(grid_resolution + 1):
			var x := -half + x_index * step
			var z := -half + z_index * step
			vertices.append(Vector3(x, _height_at(x, z), z))

	for z_index in range(grid_resolution):
		for x_index in range(grid_resolution):
			var a := z_index * (grid_resolution + 1) + x_index
			var b := a + 1
			var c := a + grid_resolution + 1
			var d := c + 1
			_add_terrain_vertex(surface, vertices[a])
			_add_terrain_vertex(surface, vertices[c])
			_add_terrain_vertex(surface, vertices[b])
			_add_terrain_vertex(surface, vertices[b])
			_add_terrain_vertex(surface, vertices[c])
			_add_terrain_vertex(surface, vertices[d])

	surface.generate_normals()
	var terrain_mesh := surface.commit()
	var terrain := MeshInstance3D.new()
	terrain.name = "SculptedTerrain"
	terrain.mesh = terrain_mesh
	var terrain_material := StandardMaterial3D.new()
	terrain_material.vertex_color_use_as_albedo = true
	terrain_material.roughness = 1.0
	terrain_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	terrain.material_override = terrain_material
	add_child(terrain)

	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	var collision := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(terrain_mesh.get_faces())
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


func _add_terrain_vertex(surface: SurfaceTool, vertex: Vector3) -> void:
	var color := _biome_color(vertex)
	var variation := 0.025 * sin(vertex.x * 0.8 + vertex.z * 0.55)
	color = color.lightened(variation)
	surface.set_color(color)
	surface.add_vertex(vertex)


func _biome_color(vertex: Vector3) -> Color:
	var zone := _biome_noise.get_noise_2d(vertex.x, vertex.z)
	if vertex.y > 3.8: return Color(0.53, 0.53, 0.49)
	if vertex.y < 0.85: return Color(0.49, 0.46, 0.34)
	if zone < -0.36: return Color(0.47, 0.43, 0.30)
	if zone < -0.08: return Color(0.40, 0.49, 0.32)
	if zone < 0.32: return Color(0.31, 0.43, 0.29)
	return Color(0.35, 0.46, 0.35)

func _create_water() -> void:
	var water := MeshInstance3D.new()
	water.name = "Lake"
	var plane := PlaneMesh.new()
	plane.size = Vector2(world_size * 0.32, world_size * 0.25)
	water.mesh = plane
	water.position = Vector3(_lake_center.x, 0.92, _lake_center.y)
	water.rotation_degrees.y = -18.0
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.20, 0.48, 0.53, 0.78)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.18
	material.metallic = 0.12
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	water.material_override = material
	add_child(water)


func _create_vegetation() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.13
	trunk_mesh.bottom_radius = 0.21
	trunk_mesh.height = 1.8
	var trunk_material := StandardMaterial3D.new()
	trunk_material.albedo_color = Color(0.30, 0.20, 0.13)
	trunk_material.roughness = 1.0
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 1.0
	crown_mesh.height = 2.0
	crown_mesh.radial_segments = 10
	crown_mesh.rings = 6
	var crown_materials: Array[StandardMaterial3D] = []
	for color in [Color(0.22, 0.36, 0.23), Color(0.30, 0.43, 0.27), Color(0.39, 0.48, 0.29)]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 1.0
		crown_materials.append(mat)

	var placed := 0
	var attempts := 0
	while placed < tree_count and attempts < tree_count * 8:
		attempts += 1
		var x := rng.randf_range(-world_size * 0.46, world_size * 0.46)
		var z := rng.randf_range(-world_size * 0.46, world_size * 0.46)
		var y := _height_at(x, z)
		if y < 1.35 or Vector2(x - _lake_center.x, z - _lake_center.y).length() < world_size * 0.18:
			continue
		var tree := Node3D.new()
		tree.name = "Tree"
		tree.position = Vector3(x, y, z)
		var scale_factor := rng.randf_range(0.72, 1.28)
		tree.scale = Vector3.ONE * scale_factor
		var trunk := MeshInstance3D.new()
		trunk.mesh = trunk_mesh
		trunk.material_override = trunk_material
		trunk.position.y = 0.85
		tree.add_child(trunk)
		var crown := MeshInstance3D.new()
		crown.mesh = crown_mesh
		crown.material_override = crown_materials[rng.randi_range(0, crown_materials.size() - 1)]
		crown.position.y = 2.0
		crown.scale = Vector3(rng.randf_range(1.05, 1.35), rng.randf_range(1.15, 1.55), rng.randf_range(1.0, 1.3))
		tree.add_child(crown)
		var crown_side := MeshInstance3D.new()
		crown_side.mesh = crown_mesh
		crown_side.material_override = crown_materials[rng.randi_range(0, crown_materials.size() - 1)]
		crown_side.position = Vector3(rng.randf_range(-0.55, 0.55), 1.65, rng.randf_range(-0.45, 0.45))
		crown_side.scale = Vector3(0.78, 0.85, 0.8)
		tree.add_child(crown_side)
		add_child(tree)
		placed += 1


func _create_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed + 1
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.7
	rock_mesh.height = 1.1
	rock_mesh.radial_segments = 7
	rock_mesh.rings = 4
	var rock_material := StandardMaterial3D.new()
	rock_material.albedo_color = Color(0.43, 0.46, 0.43)
	rock_material.roughness = 1.0
	for index in range(rock_count):
		var x := rng.randf_range(-world_size * 0.47, world_size * 0.47)
		var z := rng.randf_range(-world_size * 0.47, world_size * 0.47)
		var rock := MeshInstance3D.new()
		rock.name = "Stone"
		rock.mesh = rock_mesh
		rock.material_override = rock_material
		rock.position = Vector3(x, _height_at(x, z) + 0.18, z)
		rock.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(0.0, TAU), rng.randf_range(-0.3, 0.3))
		rock.scale = Vector3(rng.randf_range(0.65, 1.5), rng.randf_range(0.55, 1.0), rng.randf_range(0.7, 1.35))
		add_child(rock)


func _create_phase2_tools() -> void:
	var layer := get_node("HUD") as CanvasLayer
	var panel := PanelContainer.new()
	panel.name = "WorldEditor"
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.position = Vector2(-20, -165)
	panel.custom_minimum_size = Vector2(290, 125)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	_edit_label = Label.new()
	box.add_child(_edit_label)
	var row := HBoxContainer.new()
	box.add_child(row)
	for item in ["Meadow","Forest","Wetland","Rock","Dry"]:
		var b := Button.new()
		b.text = item
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_choose_biome.bind(item))
		row.add_child(b)
	var help := Label.new()
	help.text = "TAB editor · Left: sculpt · Right: biome · [ ] radius"
	help.add_theme_font_size_override("font_size", 10)
	box.add_child(help)
	_update_edit_label()

func _choose_biome(name: String) -> void:
	_active_biome = ["Meadow","Forest","Wetland","Rock","Dry"].find(name)
	_update_edit_label()

func _update_edit_label() -> void:
	if _edit_label:
		_edit_label.text = "WORLD EDIT · %s · Brush %.1fm" % [["Meadow","Forest","Wetland","Rock","Dry"][_active_biome], _brush_radius]

func _ground_point(pos: Vector2) -> Vector3:
	var origin := _camera.project_ray_origin(pos)
	var direction := _camera.project_ray_normal(pos)
	if absf(direction.y) < 0.0001: return Vector3.ZERO
	return origin + direction * (-origin.y / direction.y)

func _edit_ground(pos: Vector2) -> void:
	var point := _ground_point(pos)
	if point == Vector3.ZERO: return
	_edit_label.text = "SCULPT BRUSH %.1fm · prototype tool" % _brush_radius

func _paint_biome(pos: Vector2) -> void:
	var point := _ground_point(pos)
	if point == Vector3.ZERO: return
	var palette := [Color(0.35,0.46,0.34), Color(0.27,0.40,0.27), Color(0.40,0.48,0.37), Color(0.48,0.49,0.45), Color(0.49,0.44,0.31)]
	var terrain := get_node_or_null("SculptedTerrain") as MeshInstance3D
	if terrain:
		var material := terrain.material_override as StandardMaterial3D
		if material: material.albedo_color = palette[_active_biome]
		_edit_label.text = "Biome preview · %s" % ["Meadow","Forest","Wetland","Rock","Dry"][_active_biome]

func _create_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "IsometricCamera"
	_camera.current = true
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = world_size * 0.55
	_camera.fov = 45.0
	add_child(_camera)
	_update_camera(0.0)


func _update_camera(delta: float) -> void:
	if _camera == null:
		return
	var movement := Vector2.ZERO
	if Input.is_action_pressed("camera_forward"):
		movement.y -= 1.0
	if Input.is_action_pressed("camera_back"):
		movement.y += 1.0
	if Input.is_action_pressed("camera_left"):
		movement.x -= 1.0
	if Input.is_action_pressed("camera_right"):
		movement.x += 1.0
	if movement.length() > 0.0:
		movement = movement.normalized()
		var forward := Vector3(sin(_camera_yaw), 0.0, cos(_camera_yaw))
		var right := Vector3(cos(_camera_yaw), 0.0, -sin(_camera_yaw))
		_camera_pivot += (right * movement.x + forward * movement.y) * delta * 18.0

	var horizontal := cos(_camera_pitch) * _camera_distance
	var offset := Vector3(sin(_camera_yaw) * horizontal, sin(_camera_pitch) * _camera_distance, cos(_camera_yaw) * horizontal)
	_camera.global_position = _camera_pivot + offset
	_camera.look_at(_camera_pivot, Vector3.UP)


func _create_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)

	var top_panel := PanelContainer.new()
	top_panel.position = Vector2(28.0, 24.0)
	top_panel.custom_minimum_size = Vector2(300.0, 0.0)
	layer.add_child(top_panel)
	var top_box := VBoxContainer.new()
	top_box.add_theme_constant_override("separation", 4)
	top_panel.add_child(top_box)

	var title := Label.new()
	title.text = "BIOSPHERE"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.16, 0.25, 0.21))
	top_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "THE LIVING WORLD  /  PROTOTYPE 01"
	subtitle.add_theme_font_size_override("font_size", 10)
	subtitle.add_theme_color_override("font_color", Color(0.34, 0.43, 0.37))
	top_box.add_child(subtitle)

	var bottom_panel := PanelContainer.new()
	bottom_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	bottom_panel.position = Vector2(28.0, -92.0)
	bottom_panel.custom_minimum_size = Vector2(340.0, 58.0)
	layer.add_child(bottom_panel)
	var bottom_box := VBoxContainer.new()
	bottom_panel.add_child(bottom_box)
	_clock_label = Label.new()
	_clock_label.add_theme_font_size_override("font_size", 15)
	bottom_box.add_child(_clock_label)
	_status_label = Label.new()
	_status_label.text = "SPACE  Pause  ·  1 / 2 / 3  Speed  ·  MMB  Rotate  ·  Wheel  Zoom"
	_status_label.add_theme_font_size_override("font_size", 10)
	bottom_box.add_child(_status_label)


func _on_clock_changed(day: int, hour: int, season: String) -> void:
	if _clock_label != null:
		var state := "PAUSED" if SimulationClock.paused else "RUNNING ×%.1f" % SimulationClock.speed_multiplier
		_clock_label.text = "%s  ·  %02d:00  ·  %s" % ["DAY %03d" % day, hour, season.to_upper()]
		_status_label.text = "%s     SPACE Pause  ·  1/2/3 Speed  ·  MMB Rotate  ·  Wheel Zoom" % state
