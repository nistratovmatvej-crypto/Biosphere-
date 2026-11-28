extends Node3D
## BIOSPHERE world runtime: terrain, editor, environment, vegetation and responsive controls.

@export_range(32.0, 128.0, 8.0) var world_size: float = 56.0
@export_range(32, 128, 8) var grid_resolution: int = 72
@export_range(40, 320, 1) var initial_plant_count: int = 190
@export_range(0, 200, 1) var rock_count: int = 44
@export var world_seed: int = 4122026

const BIOME_NAMES := ["Meadow", "Forest", "Wetland", "Rock", "Dry"]
const BIOME_COLORS := [
	Color(0.43,0.58,0.35), Color(0.28,0.43,0.29), Color(0.39,0.53,0.43),
	Color(0.54,0.54,0.48), Color(0.61,0.52,0.35)
]
const SAVE_PATH := "user://biosphere_world.json"

var heights: PackedFloat32Array
var biomes: PackedInt32Array
var water: PackedFloat32Array
var _terrain_noise: FastNoiseLite
var _biome_noise: FastNoiseLite
var _terrain_mesh_instance: MeshInstance3D
var _terrain_body: StaticBody3D
var _water_root: Node3D
var _water_material: Material
var _texture_cache: Dictionary = {}
var _edit_mode := true
var _tool := "Raise"
var _active_biome := 0
var _brush_radius := 3.0
var _brush_strength := 0.65
var _camera_pivot := Vector3.ZERO
var _camera_yaw := deg_to_rad(38.0)
var _camera_pitch := deg_to_rad(48.0)
var _camera_distance := 39.0
var _camera: Camera3D
var _dragging_mouse := false
var _last_mouse := Vector2.ZERO
var _touches: Dictionary = {}
var _touch_starts: Dictionary = {}
var _touch_dragged: Dictionary = {}
var _pinch_distance := 0.0
var _touch_midpoint := Vector2.ZERO
var _clock_label: Label
var _status_label: Label
var _population_label: Label
var _multitouch_active := false
var _editor_label: Label
var _brush_slider: HSlider
var _strength_slider: HSlider
var _undo_stack: Array[Dictionary] = []
var _redo_stack: Array[Dictionary] = []
const HISTORY_LIMIT := 20

func _ready() -> void:
	_init_data()
	_create_environment()
	_create_lighting()
	_create_terrain_nodes()
	_rebuild_terrain()
	_create_water()
	_create_vegetation_system()
	get_node("Vegetation").population_changed.connect(_on_population_changed)
	_on_population_changed(get_node("Vegetation").plants.size(),get_node("Vegetation").summary().species)
	_create_rocks()
	_create_deadwood()
	_create_camera()
	_create_hud()
	_create_editor()
	SimulationClock.clock_changed.connect(_on_clock_changed)
	_on_clock_changed(SimulationClock.day, SimulationClock.hour, SimulationClock.get_season())

func _init_data() -> void:
	var count := (grid_resolution + 1) * (grid_resolution + 1)
	heights = PackedFloat32Array()
	heights.resize(count)
	biomes = PackedInt32Array()
	biomes.resize(count)
	water = PackedFloat32Array()
	water.resize(count)
	_terrain_noise = FastNoiseLite.new()
	_terrain_noise.seed = world_seed
	_terrain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_terrain_noise.frequency = 0.042
	_terrain_noise.fractal_octaves = 3
	_terrain_noise.fractal_gain = 0.48
	_biome_noise = FastNoiseLite.new()
	_biome_noise.seed = world_seed + 1729
	_biome_noise.frequency = 0.055
	var half := world_size * 0.5
	for z in range(grid_resolution + 1):
		for x in range(grid_resolution + 1):
			var wx := -half + float(x) * world_size / grid_resolution
			var wz := -half + float(z) * world_size / grid_resolution
			var idx := _index(x,z)
			heights[idx] = _generated_height(wx,wz)
			var zone := _biome_noise.get_noise_2d(wx,wz)
			biomes[idx] = 3 if heights[idx] > 3.8 else (4 if zone < -0.36 else (2 if zone < -0.08 else (1 if zone < 0.32 else 0)))
			var lake_shape := pow(wx / 8.5, 2.0) + pow((wz + 5.0) / 5.8, 2.0)
			if lake_shape < 1.0 and heights[idx] < 3.4:
				water[idx] = 0.16 + (1.0-lake_shape)*0.08

func _index(x: int, z: int) -> int:
	return z * (grid_resolution + 1) + x

func _generated_height(x: float, z: float) -> float:
	var broad := sin(x * 0.105 + 0.7) * 1.1 + cos(z * 0.12 - 0.4) * 0.9
	var detail := sin((x + z) * 0.24) * 0.3 + cos((x - z) * 0.19) * 0.22
	var ridge := maxf(0.0, sin(x * 0.075 + z * 0.045)) * 1.0
	return 1.55 + broad + detail + ridge + _terrain_noise.get_noise_2d(x,z) * 1.35

func _exit_tree() -> void:
	var empty_texture := PlaceholderTexture2D.new()
	if is_instance_valid(_terrain_mesh_instance) and _terrain_mesh_instance.material_override is ShaderMaterial:
		(_terrain_mesh_instance.material_override as ShaderMaterial).set_shader_parameter("ground_atlas",empty_texture)
	if _water_material is ShaderMaterial:
		(_water_material as ShaderMaterial).set_shader_parameter("water_atlas",empty_texture)
	var vegetation := get_node_or_null("Vegetation")
	if vegetation:
		for foliage_material in vegetation.materials.values():
			if foliage_material is ShaderMaterial:
				foliage_material.set_shader_parameter("foliage_atlas",empty_texture)
	for stone in get_tree().get_nodes_in_group("biosphere_stone"):
		if is_instance_valid(stone) and stone.material_override is ShaderMaterial:
			(stone.material_override as ShaderMaterial).set_shader_parameter("stone_atlas",empty_texture)
	for deadwood in get_tree().get_nodes_in_group("biosphere_deadwood"):
		if is_instance_valid(deadwood) and deadwood.material_override is StandardMaterial3D:
			(deadwood.material_override as StandardMaterial3D).albedo_texture = null
	_texture_cache.clear()

func _load_svg_texture(path: String) -> Texture2D:
	if _texture_cache.has(path):
		return _texture_cache[path] as Texture2D
	if not FileAccess.file_exists(path):
		push_error("BIOSPHERE texture file is missing: " + path)
		return null
	var svg_source := FileAccess.get_file_as_string(path)
	var image := Image.new()
	var error_code := image.load_svg_from_string(svg_source,1.0)
	if error_code != OK:
		push_error("BIOSPHERE could not rasterize SVG texture: " + path)
		return null
	var texture := ImageTexture.create_from_image(image)
	_texture_cache[path] = texture
	return texture

func _create_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.30,0.48,0.48)
	sky_material.sky_horizon_color = Color(0.77,0.82,0.69)
	sky_material.ground_bottom_color = Color(0.24,0.32,0.25)
	sky_material.ground_horizon_color = Color(0.66,0.73,0.61)
	sky_material.sun_angle_max = 18.0
	sky_material.sun_curve = 0.18
	sky.sky_material = sky_material
	env.sky = sky
	env.background_color = Color(0.63,0.74,0.70)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.77,0.83,0.72)
	env.ambient_light_energy = 0.86
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	env.glow_enabled = true
	env.glow_intensity = 0.22
	env.glow_strength = 0.55
	env.glow_bloom = 0.06
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.69,0.78,0.68)
	env.fog_density = 0.0045
	env.fog_sun_scatter = 0.12
	we.environment = env
	add_child(we)

func _create_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48,-32,0)
	sun.light_color = Color(1.0,0.88,0.70)
	sun.light_energy = 1.38
	sun.light_indirect_energy = 0.72
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)

func _create_terrain_nodes() -> void:
	_terrain_mesh_instance = MeshInstance3D.new()
	_terrain_mesh_instance.name = "SculptedTerrain"
	var terrain_shader := Shader.new()
	terrain_shader.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D ground_atlas : repeat_enable;
varying vec3 world_position;
void vertex() { world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash21(vec2 p) {
 p = fract(p * vec2(123.34, 456.21));
 p += dot(p, p + 45.32);
 return fract(p.x * p.y);
}
float noise2(vec2 p) {
 vec2 i = floor(p), f = fract(p);
 f = f*f*(3.0-2.0*f);
 return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),
            mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x),f.y);
}
float fbm(vec2 p) {
 float n = 0.0;
 float a = 0.52;
 for (int i=0;i<4;i++) {
  n += noise2(p)*a;
  p *= 2.03;
  a *= 0.48;
 }
 return n;
}
void fragment() {
 vec3 base = COLOR.rgb;
 vec2 p = world_position.xz;
 float macro = fbm(p*0.16);
 float soil = noise2(p*1.45);
 float grain = noise2(p*7.2);
 float mineral = noise2(p*23.0);
 float fleck = smoothstep(0.80,0.96,mineral);
 float mottling = (macro-0.48)*0.23 + (soil-0.5)*0.11 + (grain-0.5)*0.075;
 float soft_strata = sin(p.x*0.28 + sin(p.y*0.19)*2.2)*0.022;
 float micro_shade = (noise2(p*13.0)-0.5)*0.045;
 vec3 atlas = texture(ground_atlas,p*0.025).rgb;
 vec3 earth = base * (1.0 + mottling + soft_strata + micro_shade) * mix(vec3(1.0),atlas,0.24);
 earth = mix(earth,base*vec3(1.12,1.02,0.82),smoothstep(0.66,0.94,soil)*0.10);
 earth = mix(earth,base*vec3(0.82,1.04,0.78),smoothstep(0.65,0.94,grain)*0.08);
 earth += vec3(0.10,0.105,0.075)*fleck*0.20;
 ALBEDO = clamp(earth,vec3(0.0),vec3(1.0));
 ROUGHNESS = 0.99;
 SPECULAR = 0.08;
}
"""
	var terrain_material := ShaderMaterial.new()
	terrain_material.shader = terrain_shader
	terrain_material.set_shader_parameter("ground_atlas",_load_svg_texture("res://assets/terrain/ground_atlas.svg"))
	_terrain_mesh_instance.material_override = terrain_material
	add_child(_terrain_mesh_instance)
	_terrain_body = StaticBody3D.new()
	_terrain_body.name = "TerrainCollision"
	add_child(_terrain_body)
	_water_root = Node3D.new()
	_water_root.name = "WaterBodies"
	add_child(_water_root)

func _rebuild_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := world_size * 0.5
	for z in range(grid_resolution):
		for x in range(grid_resolution):
			var a := _vertex(x,z)
			var b := _vertex(x+1,z)
			var c := _vertex(x,z+1)
			var d := _vertex(x+1,z+1)
			_add_vertex(st,a,x,z)
			_add_vertex(st,c,x,z+1)
			_add_vertex(st,b,x+1,z)
			_add_vertex(st,b,x+1,z)
			_add_vertex(st,c,x,z+1)
			_add_vertex(st,d,x+1,z+1)
	st.generate_normals()
	var mesh := st.commit()
	_terrain_mesh_instance.mesh = mesh
	for child in _terrain_body.get_children():
		child.queue_free()
	var collision_faces := PackedVector3Array()
	for z in range(grid_resolution):
		for x in range(grid_resolution):
			var a := _vertex(x,z)
			var b := _vertex(x+1,z)
			var d := _vertex(x+1,z+1)
			var e := _vertex(x,z+1)
			collision_faces.append(a)
			collision_faces.append(e)
			collision_faces.append(b)
			collision_faces.append(b)
			collision_faces.append(e)
			collision_faces.append(d)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(collision_faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	_terrain_body.add_child(cs)
	_sync_decoration_heights()

func _height_at_world(x: float, z: float) -> float:
	var half := world_size * 0.5
	var gx := clampf((x + half) / world_size * grid_resolution, 0.0, float(grid_resolution))
	var gz := clampf((z + half) / world_size * grid_resolution, 0.0, float(grid_resolution))
	var x0 := int(floor(gx))
	var z0 := int(floor(gz))
	var x1 := mini(x0 + 1, grid_resolution)
	var z1 := mini(z0 + 1, grid_resolution)
	var tx := gx - float(x0)
	var tz := gz - float(z0)
	var top := lerpf(heights[_index(x0,z0)], heights[_index(x1,z0)], tx)
	var bottom := lerpf(heights[_index(x0,z1)], heights[_index(x1,z1)], tx)
	return lerpf(top,bottom,tz)

func _sync_decoration_heights() -> void:
	for node in get_children():
		if node.name == "Stone" or node.name == "Deadwood":
			node.position.y = _height_at_world(node.position.x,node.position.z) + 0.18
	var vegetation := get_node_or_null("Vegetation")
	if vegetation and vegetation.has_method("sync_terrain_heights"):
		vegetation.sync_terrain_heights()

func _vertex(x: int, z: int) -> Vector3:
	var half := world_size * 0.5
	var wx := -half + float(x) * world_size / grid_resolution
	var wz := -half + float(z) * world_size / grid_resolution
	return Vector3(wx, heights[_index(x,z)], wz)

func _add_vertex(st: SurfaceTool, v: Vector3, gx: int, gz: int) -> void:
	var col: Color = BIOME_COLORS[biomes[_index(gx,gz)]]
	var variation := 0.018 * sin(v.x * 0.8 + v.z * 0.55)
	st.set_color(col.lightened(variation))
	st.add_vertex(v)

func _create_water() -> void:
	var water_shader := Shader.new()
	water_shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D water_atlas : repeat_enable;
varying vec3 water_position;
void vertex() {
	water_position = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	VERTEX.y += sin(VERTEX.x * 0.42 + TIME * 0.7) * 0.012 + cos(VERTEX.z * 0.35 - TIME * 0.5) * 0.010;
}
void fragment() {
	vec2 p = water_position.xz;
	float long_wave = sin(p.x*0.42 + p.y*0.26 + TIME*0.32);
	float cross_wave = cos(p.y*0.62 - p.x*0.18 - TIME*0.24);
	float ripple = long_wave*0.55 + cross_wave*0.45;
	float fine_ripple = sin(p.x*3.8 + p.y*2.7 + TIME*0.7)*0.035;
	float glint = smoothstep(0.72,0.96,ripple+fine_ripple);
 float depth = clamp(COLOR.r,0.0,1.0);
 float edge = 1.0-smoothstep(0.035,0.22,depth);
 float sediment = (sin(p.x*1.4+cos(p.y*0.9))*0.5+0.5)*0.08;
 vec3 shallow = vec3(0.49,0.68,0.56);
 vec3 deep = vec3(0.105,0.30,0.32);
 vec3 water_color = mix(shallow,deep,smoothstep(0.08,0.82,depth));
 water_color = mix(water_color,vec3(0.78,0.82,0.66),edge*0.28);
 water_color += vec3(0.13,0.18,0.12)*glint;
 water_color -= vec3(sediment*0.22,sediment*0.08,0.0);
 vec3 water_detail = texture(water_atlas,p*0.035).rgb;
 water_color *= mix(vec3(1.0),water_detail,0.12);
 ALBEDO = clamp(water_color,vec3(0.0),vec3(1.0));
 ALPHA = 0.96;
	ROUGHNESS = 0.24;
	METALLIC = 0.02;
	SPECULAR = 0.48;
}
"""
	var water_shader_material := ShaderMaterial.new()
	water_shader_material.shader = water_shader
	water_shader_material.set_shader_parameter("water_atlas",_load_svg_texture("res://assets/environment/water_atlas.svg"))
	_water_material = water_shader_material
	_rebuild_water()


func _create_vegetation_system() -> void:
	var system := Node3D.new()
	system.name = "Vegetation"
	system.set_script(load("res://scripts/world/vegetation_system.gd"))
	add_child(system)
	system.initialize(self, world_seed)

func _create_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed + 1
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.7
	rock_mesh.height = 1.1
	rock_mesh.radial_segments = 14
	rock_mesh.rings = 8
	var rock_shader := Shader.new()
	rock_shader.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 rock_tint : source_color = vec4(0.58,0.57,0.48,1.0);
uniform sampler2D stone_atlas : repeat_enable;
varying vec3 rock_local;
float hash31(vec3 p) {
 p = fract(p*0.1031);
 p += dot(p,p.yzx+33.33);
 return fract((p.x+p.y)*p.z);
}
void vertex() {
 rock_local = VERTEX;
 float broad = sin(VERTEX.x*5.0+VERTEX.z*3.0)*cos(VERTEX.y*4.0)*0.018;
 float chipped = (hash31(floor(VERTEX*vec3(13.0)))-0.5)*0.035;
 VERTEX += NORMAL*(broad+chipped);
}
void fragment() {
 float mottled = hash31(floor(rock_local*vec3(15.0,11.0,15.0)));
 float strata = sin(rock_local.y*18.0+rock_local.x*4.0)*0.035;
 float lichen = smoothstep(0.73,0.93,hash31(floor(rock_local*24.0)));
 vec3 stone = rock_tint.rgb*(0.88+mottled*0.16+strata);
 vec3 stone_detail = texture(stone_atlas,UV*3.5).rgb;
 stone *= mix(vec3(1.0),stone_detail,0.22);
 stone = mix(stone,stone*vec3(0.78,1.08,0.76),lichen*0.16);
 ALBEDO = clamp(stone,vec3(0.0),vec3(1.0));
 ROUGHNESS = 0.97;
 SPECULAR = 0.10;
}
"""
	for i in range(rock_count):
		var x := rng.randf_range(-world_size*0.47,world_size*0.47)
		var z := rng.randf_range(-world_size*0.47,world_size*0.47)
		var rock := MeshInstance3D.new()
		rock.name = "Stone"
		rock.add_to_group("biosphere_stone")
		rock.mesh = rock_mesh
		var tint := Color(0.47,0.50,0.45).lerp(Color(0.72,0.67,0.55),rng.randf()*0.62)
		var mat := ShaderMaterial.new()
		mat.shader = rock_shader
		mat.set_shader_parameter("rock_tint",tint)
		mat.set_shader_parameter("stone_atlas",_load_svg_texture("res://assets/environment/stone_atlas.svg"))
		rock.material_override = mat
		rock.position = Vector3(x,_height_at_world(x,z)+0.04,z)
		rock.rotation = Vector3(rng.randf_range(-0.24,0.24),rng.randf_range(0.0,TAU),rng.randf_range(-0.24,0.24))
		rock.scale = Vector3(rng.randf_range(0.62,1.38),rng.randf_range(0.48,0.84),rng.randf_range(0.66,1.32))
		add_child(rock)
		for pebble_index in range(rng.randi_range(2,4)):
			var pebble := MeshInstance3D.new()
			pebble.name = "Pebble"
			pebble.mesh = rock_mesh
			pebble.material_override = mat
			pebble.position = Vector3(rng.randf_range(-0.95,0.95),rng.randf_range(-0.12,0.02),rng.randf_range(-0.85,0.85))
			pebble.scale = Vector3.ONE*rng.randf_range(0.12,0.25)
			rock.add_child(pebble)

func _create_deadwood() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed + 917
	var log_mesh := CylinderMesh.new()
	log_mesh.top_radius = 0.12
	log_mesh.bottom_radius = 0.18
	log_mesh.height = 2.4
	log_mesh.radial_segments = 9
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.96,0.94,0.88)
	bark.albedo_texture = _load_svg_texture("res://assets/environment/bark_atlas.svg")
	bark.roughness = 0.98
	for index in range(14):
		var x := rng.randf_range(-world_size*0.43,world_size*0.43)
		var z := rng.randf_range(-world_size*0.43,world_size*0.43)
		var log := MeshInstance3D.new()
		log.name = "Deadwood"
		log.add_to_group("biosphere_deadwood")
		log.mesh = log_mesh
		log.material_override = bark
		log.position = Vector3(x,_height_at_world(x,z)+0.13,z)
		log.rotation = Vector3(PI*0.5+rng.randf_range(-0.12,0.12),rng.randf_range(0.0,TAU),rng.randf_range(-0.08,0.08))
		log.scale = Vector3(rng.randf_range(0.75,1.35),rng.randf_range(0.55,1.15),rng.randf_range(0.75,1.0))
		add_child(log)

func _create_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "IsometricCamera"
	_camera.current = true
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = world_size * 0.55
	add_child(_camera)
	_update_camera()

func _update_camera() -> void:
	_camera.size = world_size * 0.55 * (_camera_distance / 39.0)
	var horizontal := cos(_camera_pitch) * _camera_distance
	var offset := Vector3(sin(_camera_yaw)*horizontal,sin(_camera_pitch)*_camera_distance,cos(_camera_yaw)*horizontal)
	_camera.global_position = _camera_pivot + offset
	_camera.look_at(_camera_pivot,Vector3.UP)

func _process(delta: float) -> void:
	var move := Vector2.ZERO
	if Input.is_action_pressed("camera_forward"): move.y -= 1
	if Input.is_action_pressed("camera_back"): move.y += 1
	if Input.is_action_pressed("camera_left"): move.x -= 1
	if Input.is_action_pressed("camera_right"): move.x += 1
	if move.length_squared() > 0:
		var f := Vector3(sin(_camera_yaw),0,cos(_camera_yaw))
		var r := Vector3(cos(_camera_yaw),0,-sin(_camera_yaw))
		_camera_pivot += (r*move.x+f*move.y).normalized()*delta*18.0
	_update_camera()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging_mouse = event.pressed
			_last_mouse = event.position
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_camera_distance = maxf(12.0,_camera_distance-2.5)
			_update_camera()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_camera_distance = minf(90.0,_camera_distance+2.5)
			_update_camera()
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if _edit_mode:
				_apply_tool(event.position)
			else:
				_inspect_at_screen(event.position)
	if event is InputEventMouseMotion and _dragging_mouse:
		var delta_mouse: Vector2 = event.position-_last_mouse
		_camera_yaw -= delta_mouse.x*0.006
		_camera_pitch = clampf(_camera_pitch-delta_mouse.y*0.004,deg_to_rad(24),deg_to_rad(72))
		_last_mouse = event.position
		_update_camera()
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			_touch_starts[event.index] = event.position
			_touch_dragged[event.index] = false
			if _touches.size() >= 2:
				_multitouch_active = true
				var touch_points: Array = _touches.values()
				_pinch_distance = touch_points[0].distance_to(touch_points[1])
				_touch_midpoint = (touch_points[0] + touch_points[1]) * 0.5
		else:
			var start: Vector2 = _touch_starts.get(event.index, event.position)
			var dragged: bool = _touch_dragged.get(event.index, false)
			if not _multitouch_active and _touches.size() == 1 and not dragged and start.distance_to(event.position) < 12.0:
				if _edit_mode:
					_apply_tool(event.position)
				else:
					_inspect_at_screen(event.position)
			_touches.erase(event.index)
			_touch_starts.erase(event.index)
			_touch_dragged.erase(event.index)
			_pinch_distance = 0.0
			if _touches.is_empty():
				_multitouch_active = false
	elif event is InputEventScreenDrag:
		if _touches.has(event.index):
			var old: Vector2 = _touches[event.index]
			_touches[event.index] = event.position
			if _touches.size() == 1:
				if old.distance_to(event.position) > 12.0:
					_touch_dragged[event.index] = true
				_camera_pivot += Vector3(-event.relative.x,0,-event.relative.y)*0.035
				_camera_pivot.x = clampf(_camera_pivot.x,-world_size*0.58,world_size*0.58)
				_camera_pivot.z = clampf(_camera_pivot.z,-world_size*0.58,world_size*0.58)
				_update_camera()
			elif _touches.size() >= 2:
				var pts: Array = _touches.values()
				var dist: float = pts[0].distance_to(pts[1])
				var midpoint: Vector2 = (pts[0] + pts[1]) * 0.5
				if _pinch_distance > 0:
					_camera_distance = clampf(_camera_distance-(dist-_pinch_distance)*0.035,12.0,90.0)
					var mid_delta: Vector2 = midpoint - _touch_midpoint
					_camera_yaw -= mid_delta.x * 0.004
					_camera_pitch = clampf(_camera_pitch - mid_delta.y * 0.003, deg_to_rad(24), deg_to_rad(72))
				_pinch_distance = dist
				_touch_midpoint = midpoint
				_update_camera()
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE: SimulationClock.toggle_pause()
			KEY_1: SimulationClock.set_speed(1.0)
			KEY_2: SimulationClock.set_speed(2.0)
			KEY_3: SimulationClock.set_speed(4.0)
			KEY_TAB: _edit_mode = not _edit_mode

func _apply_tool(screen_pos: Vector2) -> void:
	var origin := _camera.project_ray_origin(screen_pos)
	var direction := _camera.project_ray_normal(screen_pos)
	var query := PhysicsRayQueryParameters3D.create(origin,origin+direction*250.0)
	query.collide_with_areas = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	_apply_tool_at_world(hit.position)

func _apply_tool_at_world(point: Vector3) -> void:
	var half := world_size*0.5
	if abs(point.x)>half or abs(point.z)>half:
		return
	var gx := clampi(roundi((point.x+half)/world_size*grid_resolution),0,grid_resolution)
	var gz := clampi(roundi((point.z+half)/world_size*grid_resolution),0,grid_resolution)
	var step := world_size/grid_resolution
	var changed := false
	var before := _capture_state()
	for z in range(maxi(0,gz-int(_brush_radius/step)),mini(grid_resolution+1,gz+int(_brush_radius/step)+1)):
		for x in range(maxi(0,gx-int(_brush_radius/step)),mini(grid_resolution+1,gx+int(_brush_radius/step)+1)):
			var idx := _index(x,z)
			var dx := (x-gx)*step
			var dz := (z-gz)*step
			var dist := Vector2(dx,dz).length()
			if dist>_brush_radius:
				continue
			var falloff := 1.0-dist/_brush_radius
			match _tool:
				"Raise": heights[idx] += _brush_strength*falloff
				"Lower": heights[idx] -= _brush_strength*falloff
				"Smooth":
					var avg := _neighbor_average(x,z)
					heights[idx] = lerpf(heights[idx],avg,_brush_strength*falloff)
				"Flatten":
					heights[idx] = lerpf(heights[idx],heights[_index(gx,gz)],_brush_strength*falloff)
				"Biome": biomes[idx] = _active_biome
				"Water": water[idx] = minf(2.0,water[idx]+_brush_strength*falloff)
				"Erase Water": water[idx] = maxf(0.0,water[idx]-_brush_strength*falloff)
			changed = true
	if changed:
		_undo_stack.append(before)
		if _undo_stack.size() > HISTORY_LIMIT:
			_undo_stack.pop_front()
		_redo_stack.clear()
		if _tool=="Raise" or _tool=="Lower" or _tool=="Smooth" or _tool=="Flatten":
			_rebuild_terrain()
		if _tool=="Water" or _tool=="Erase Water":
			_rebuild_water()
		_update_editor_label()

func _neighbor_average(x:int,z:int)->float:
	var total:=0.0
	var n:=0
	for dz in range(-1,2):
		for dx in range(-1,2):
			var xx:=clampi(x+dx,0,grid_resolution)
			var zz:=clampi(z+dz,0,grid_resolution)
			total+=heights[_index(xx,zz)]
			n+=1
	return total/float(n)

func _rebuild_water() -> void:
	for c in _water_root.get_children():
		c.queue_free()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_water := false
	for z in range(grid_resolution):
		for x in range(grid_resolution):
			var ids := [_index(x,z),_index(x+1,z),_index(x,z+1),_index(x+1,z+1)]
			var level := (water[ids[0]] + water[ids[1]] + water[ids[2]] + water[ids[3]]) * 0.25
			if level <= 0.01:
				continue
			has_water = true
			var p0 := _vertex(x,z) + Vector3.UP * (0.12 + water[ids[0]])
			var p1 := _vertex(x+1,z) + Vector3.UP * (0.12 + water[ids[1]])
			var p2 := _vertex(x,z+1) + Vector3.UP * (0.12 + water[ids[2]])
			var p3 := _vertex(x+1,z+1) + Vector3.UP * (0.12 + water[ids[3]])
			_add_water_vertex(st,p0,water[ids[0]])
			_add_water_vertex(st,p2,water[ids[2]])
			_add_water_vertex(st,p1,water[ids[1]])
			_add_water_vertex(st,p1,water[ids[1]])
			_add_water_vertex(st,p2,water[ids[2]])
			_add_water_vertex(st,p3,water[ids[3]])
	if not has_water:
		return
	st.generate_normals()
	var water_mesh := st.commit()
	var instance := MeshInstance3D.new()
	instance.name = "WaterSurface"
	instance.mesh = water_mesh
	instance.material_override = _water_material
	_water_root.add_child(instance)

func _add_water_vertex(st: SurfaceTool, point: Vector3, depth: float) -> void:
	st.set_color(Color(clampf(depth,0.0,1.0),0.0,0.0,1.0))
	st.add_vertex(point)

func _create_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	var theme := Theme.new()
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.075,0.105,0.086,0.94)
	panel_style.border_color = Color(0.38,0.49,0.34,0.82)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(12)
	panel_style.content_margin_left = 12
	panel_style.content_margin_right = 12
	panel_style.content_margin_top = 10
	panel_style.content_margin_bottom = 10
	var button_style := StyleBoxFlat.new()
	button_style.bg_color = Color(0.15,0.21,0.16,1.0)
	button_style.set_corner_radius_all(7)
	button_style.content_margin_left = 8
	button_style.content_margin_right = 8
	button_style.content_margin_top = 5
	button_style.content_margin_bottom = 5
	var button_hover := button_style.duplicate()
	button_hover.bg_color = Color(0.24,0.34,0.24,1.0)
	var button_pressed := button_style.duplicate()
	button_pressed.bg_color = Color(0.35,0.48,0.30,1.0)
	theme.set_stylebox("panel","PanelContainer",panel_style)
	theme.set_stylebox("normal","Button",button_style)
	theme.set_stylebox("hover","Button",button_hover)
	theme.set_stylebox("pressed","Button",button_pressed)
	theme.set_color("font_color","Label",Color(0.88,0.91,0.82))
	theme.set_color("font_color","Button",Color(0.88,0.91,0.82))
	theme.set_color("font_hover_color","Button",Color(1.0,1.0,0.94))
	theme.set_color("font_pressed_color","Button",Color(1.0,1.0,0.94))
	var root_control := Control.new()
	root_control.name = "Root"
	root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_control.theme = theme
	layer.add_child(root_control)
	add_child(layer)
	var top:=PanelContainer.new()
	top.position=Vector2(18,18)
	top.add_theme_constant_override("panel",0)
	root_control.add_child(top)
	var v:=VBoxContainer.new()
	top.add_child(v)
	var title:=Label.new()
	title.text="BIOSPHERE"
	title.add_theme_font_size_override("font_size",22)
	title.add_theme_color_override("font_color",Color(0.78,0.88,0.68))
	v.add_child(title)
	var sub:=Label.new()
	sub.text="A LIVING WORLD · PHASES 01—03"
	sub.add_theme_font_size_override("font_size",10)
	v.add_child(sub)
	var bottom:=PanelContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	bottom.position=Vector2(18,-82)
	root_control.add_child(bottom)
	var bv:=VBoxContainer.new()
	bottom.add_child(bv)
	_clock_label=Label.new()
	bv.add_child(_clock_label)
	_population_label=Label.new()
	_population_label.text="Plants · loading"
	bv.add_child(_population_label)
	_status_label=Label.new()
	_status_label.text="Touch: drag pan · pinch zoom | Mouse: wheel zoom"
	bv.add_child(_status_label)

func _create_editor() -> void:
	var hud:=get_node("HUD")
	var panel:=PanelContainer.new()
	panel.name="WorldEditor"
	panel.theme = get_node("HUD/Root").theme
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.position=Vector2(-12,-332)
	panel.custom_minimum_size=Vector2(320,340)
	hud.add_child(panel)
	var v:=VBoxContainer.new()
	v.add_theme_constant_override("separation",7)
	panel.add_child(v)
	_editor_label=Label.new()
	_editor_label.text="Editor · Raise"
	v.add_child(_editor_label)
	var tool_grid:=GridContainer.new()
	tool_grid.columns=3
	v.add_child(tool_grid)
	for t in ["Raise","Lower","Smooth","Flatten","Biome","Water","Erase Water"]:
		var btn:=Button.new()
		btn.text=t
		btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_select_tool.bind(t))
		tool_grid.add_child(btn)
	var biome_row:=GridContainer.new()
	biome_row.columns=2
	v.add_child(biome_row)
	for i in BIOME_NAMES.size():
		var b:=Button.new()
		b.text=BIOME_NAMES[i]
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.pressed.connect(_select_biome.bind(i))
		biome_row.add_child(b)
	var radius_label:=Label.new()
	radius_label.text="Brush radius"
	v.add_child(radius_label)
	_brush_slider=HSlider.new()
	_brush_slider.min_value=1
	_brush_slider.max_value=10
	_brush_slider.step=0.5
	_brush_slider.value=_brush_radius
	_brush_slider.value_changed.connect(func(val): _brush_radius=val; _update_editor_label())
	v.add_child(_brush_slider)
	var strength_label:=Label.new()
	strength_label.text="Brush strength"
	v.add_child(strength_label)
	_strength_slider=HSlider.new()
	_strength_slider.min_value=0.1
	_strength_slider.max_value=2.0
	_strength_slider.step=0.1
	_strength_slider.value=_brush_strength
	_strength_slider.value_changed.connect(func(val): _brush_strength=val; _update_editor_label())
	v.add_child(_strength_slider)
	var actions:=HBoxContainer.new()
	v.add_child(actions)
	for pair in [["Undo","undo_edit"],["Redo","redo_edit"],["Save","save_world"],["Load","load_world"]]:
		var b:=Button.new()
		b.text=pair[0]
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.pressed.connect(Callable(self,pair[1]))
		actions.add_child(b)
	_update_editor_label()

func _on_population_changed(total: int, counts: Dictionary) -> void:
	if is_instance_valid(_population_label):
		var present_species := 0
		for amount in counts.values():
			if int(amount) > 0:
				present_species += 1
		_population_label.text = "Plants · %d  |  Species · %d" % [total,present_species]

func _inspect_at_screen(screen_pos: Vector2) -> void:
	var origin := _camera.project_ray_origin(screen_pos)
	var direction := _camera.project_ray_normal(screen_pos)
	var query := PhysicsRayQueryParameters3D.create(origin,origin+direction*250.0)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		_status_label.text = "No organism at this location"
		return
	var details: Dictionary = get_node("Vegetation").inspect(hit.position.x,hit.position.z,3.5)
	if details.is_empty():
		_status_label.text = "No plant nearby · tap another location"
	else:
		_status_label.text = "%s · %s · health %d%% · age %.0f days" % [details.species,details.stage,roundi(float(details.health)*100.0),float(details.age_days)]

func _select_tool(t:String) -> void:
	_tool=t
	_update_editor_label()

func _select_biome(idx:int) -> void:
	_active_biome=idx
	_tool="Biome"
	_update_editor_label()

func _update_editor_label() -> void:
	if _editor_label:
		_editor_label.text="%s · %s · Radius %.1f · Strength %.1f" % ["EDIT" if _edit_mode else "VIEW",_tool,_brush_radius,_brush_strength]

func save_world() -> void:
	var data := {"format_version":3,"size":world_size,"resolution":grid_resolution,"seed":world_seed,"heights":Array(heights),"biomes":Array(biomes),"water":Array(water),"vegetation":get_node("Vegetation").serialize(),"clock":SimulationClock.serialize()}
	var temporary_path := SAVE_PATH + ".tmp"
	var file := FileAccess.open(temporary_path,FileAccess.WRITE)
	if file == null:
		_editor_label.text = "Save failed · " + error_string(FileAccess.get_open_error())
		return
	file.store_string(JSON.stringify(data))
	file.flush()
	file.close()
	var directory := DirAccess.open("user://")
	if directory == null:
		_editor_label.text = "Save failed · storage unavailable"
		return
	var backup_name := SAVE_PATH.get_file() + ".bak"
	var had_previous_save := FileAccess.file_exists(SAVE_PATH)
	if had_previous_save:
		if FileAccess.file_exists("user://" + backup_name):
			directory.remove(backup_name)
		var backup_error := directory.rename(SAVE_PATH.get_file(),backup_name)
		if backup_error != OK:
			_editor_label.text = "Save failed · could not preserve previous save"
			return
	var rename_error := directory.rename(temporary_path.get_file(),SAVE_PATH.get_file())
	if rename_error != OK:
		if had_previous_save:
			directory.rename(backup_name,SAVE_PATH.get_file())
		_editor_label.text = "Save failed · " + error_string(rename_error)
		return
	if had_previous_save:
		directory.remove(backup_name)
	_editor_label.text = "World saved · " + SAVE_PATH.get_file()

func load_world() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		_editor_label.text = "No saved world found"
		return
	var file := FileAccess.open(SAVE_PATH,FileAccess.READ)
	if file == null:
		_editor_label.text = "Load failed · " + error_string(FileAccess.get_open_error())
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		_editor_label.text = "Load failed · invalid save format"
		return
	if int(parsed.get("format_version",1)) > 3 or int(parsed.get("resolution",-1)) != grid_resolution or not is_equal_approx(float(parsed.get("size",-1)),world_size):
		_editor_label.text = "Load failed · incompatible world dimensions"
		return
	if not parsed.has("heights") or not parsed.has("biomes") or not parsed.has("water"):
		_editor_label.text = "Load failed · incomplete world data"
		return
	if typeof(parsed.heights) != TYPE_ARRAY or typeof(parsed.biomes) != TYPE_ARRAY or typeof(parsed.water) != TYPE_ARRAY:
		_editor_label.text = "Load failed · invalid world arrays"
		return
	if parsed.heights.size() != heights.size() or parsed.biomes.size() != biomes.size() or parsed.water.size() != water.size():
		_editor_label.text = "Load failed · damaged world arrays"
		return
	for value in parsed.heights:
		if not is_finite(float(value)):
			_editor_label.text = "Load failed · invalid terrain values"
			return
	for value in parsed.biomes:
		if int(value) < 0 or int(value) >= BIOME_NAMES.size():
			_editor_label.text = "Load failed · invalid biome values"
			return
	for value in parsed.water:
		if not is_finite(float(value)) or float(value) < 0.0 or float(value) > 2.0:
			_editor_label.text = "Load failed · invalid water values"
			return
	if parsed.has("clock") and (typeof(parsed.clock) != TYPE_DICTIONARY or not SimulationClock.can_restore(parsed.clock)):
		_editor_label.text = "Load failed · invalid simulation clock"
		return
	if parsed.has("vegetation") and (typeof(parsed.vegetation) != TYPE_DICTIONARY or not get_node("Vegetation").load_data(parsed.vegetation)):
		_editor_label.text = "Load failed · invalid vegetation data"
		return
	heights = PackedFloat32Array(parsed.heights)
	biomes = PackedInt32Array(parsed.biomes)
	water = PackedFloat32Array(parsed.water)
	_rebuild_terrain()
	_rebuild_water()
	_undo_stack.clear()
	_redo_stack.clear()
	world_seed = int(parsed.get("seed",world_seed))
	if parsed.has("clock"):
		SimulationClock.restore(parsed.clock)
	_editor_label.text = "World loaded · all systems restored"

func _capture_state() -> Dictionary:
	return {"heights": heights.duplicate(), "biomes": biomes.duplicate(), "water": water.duplicate()}

func _restore_state(state: Dictionary) -> void:
	heights = state["heights"].duplicate()
	biomes = state["biomes"].duplicate()
	water = state["water"].duplicate()
	_rebuild_terrain()
	_rebuild_water()
	_update_editor_label()

func undo_edit() -> void:
	if _undo_stack.is_empty():
		return
	_redo_stack.append(_capture_state())
	_restore_state(_undo_stack.pop_back())

func redo_edit() -> void:
	if _redo_stack.is_empty():
		return
	_undo_stack.append(_capture_state())
	_restore_state(_redo_stack.pop_back())

func _on_clock_changed(day:int,hour:int,season:String) -> void:
	var state: String = "PAUSED" if SimulationClock.paused else "RUNNING ×%.1f" % SimulationClock.speed_multiplier
	if _clock_label:
		_clock_label.text="%s · %02d:00 · %s" % ["DAY %03d" % day,hour,season.to_upper()]
	if _status_label:
		_status_label.text="%s  ·  Space pause  ·  1/2/3 speed  ·  Touch drag/pinch" % state
