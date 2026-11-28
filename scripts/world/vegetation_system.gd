extends Node3D
## Autonomous, deterministic-at-seed vegetation simulation and procedural plant renderer.
signal population_changed(total: int, counts: Dictionary)

const MAX_POPULATION := 650
const INITIAL_POPULATION := 190
const SIMULATION_STEP_DAYS := 0.5
const SPECIES := [
 {"id":"oak","name":"Oak","kind":0,"biomes":[0,1],"moisture":0.56,"light":0.58,"growth":0.0030,"life":3600.0,"seeds":0.16,"radius":7.0,"color":Color(0.25,0.39,0.22),"height":4.8},
 {"id":"birch","name":"Birch","kind":0,"biomes":[0,1,4],"moisture":0.46,"light":0.72,"growth":0.0038,"life":2800.0,"seeds":0.20,"radius":9.0,"color":Color(0.43,0.58,0.34),"height":4.0},
 {"id":"pine","name":"Pine","kind":1,"biomes":[1,3,4],"moisture":0.40,"light":0.56,"growth":0.0026,"life":4200.0,"seeds":0.14,"radius":10.0,"color":Color(0.14,0.31,0.23),"height":5.0},
 {"id":"willow","name":"Willow","kind":0,"biomes":[2,0],"moisture":0.78,"light":0.48,"growth":0.0031,"life":2200.0,"seeds":0.22,"radius":6.0,"color":Color(0.34,0.49,0.29),"height":3.7},
 {"id":"spruce","name":"Spruce","kind":1,"biomes":[1,3],"moisture":0.48,"light":0.40,"growth":0.0024,"life":4000.0,"seeds":0.15,"radius":8.0,"color":Color(0.12,0.27,0.20),"height":4.7},
 {"id":"fern","name":"Fern","kind":2,"biomes":[0,1,2],"moisture":0.72,"light":0.34,"growth":0.0060,"life":260.0,"seeds":0.30,"radius":2.2,"color":Color(0.24,0.46,0.26),"height":0.65},
 {"id":"grass","name":"Meadow grass","kind":3,"biomes":[0,4],"moisture":0.48,"light":0.78,"growth":0.0080,"life":140.0,"seeds":0.38,"radius":3.0,"color":Color(0.46,0.59,0.29),"height":0.55},
 {"id":"reed","name":"Reed","kind":3,"biomes":[2],"moisture":0.88,"light":0.72,"growth":0.0070,"life":180.0,"seeds":0.42,"radius":5.0,"color":Color(0.42,0.54,0.30),"height":1.0},
 {"id":"flower","name":"Wildflower","kind":4,"biomes":[0,4],"moisture":0.48,"light":0.82,"growth":0.0070,"life":100.0,"seeds":0.36,"radius":4.0,"color":Color(0.76,0.61,0.40),"height":0.4},
 {"id":"moss","name":"Moss","kind":5,"biomes":[1,2,3],"moisture":0.86,"light":0.22,"growth":0.0040,"life":480.0,"seeds":0.18,"radius":1.5,"color":Color(0.27,0.44,0.24),"height":0.08},
 {"id":"heather","name":"Heather","kind":4,"biomes":[3,4],"moisture":0.30,"light":0.88,"growth":0.0050,"life":320.0,"seeds":0.28,"radius":4.5,"color":Color(0.55,0.40,0.53),"height":0.52},
 {"id":"cattail","name":"Cattail","kind":3,"biomes":[2],"moisture":0.94,"light":0.70,"growth":0.0060,"life":240.0,"seeds":0.34,"radius":4.0,"color":Color(0.37,0.48,0.26),"height":1.25}
]

var world: Node
var plants: Array[Dictionary] = []
var moisture := PackedFloat32Array()
var fertility := PackedFloat32Array()
var rng := RandomNumberGenerator.new()
var next_id := 1
var visuals: Dictionary = {}
var meshes: Dictionary = {}
var materials: Dictionary = {}
var _initialized := false
var _simulation_ticks := 0

func initialize(w: Node, seed_value: int) -> void:
 if _initialized:
  return
 world = w
 rng.seed = seed_value + 8432
 var count: int = (world.grid_resolution + 1) * (world.grid_resolution + 1)
 moisture.resize(count)
 fertility.resize(count)
 for i in range(count):
  var biome: int = world.biomes[i]
  moisture[i] = 0.72 if biome == 2 else (0.43 if biome == 4 else 0.56)
  fertility[i] = 0.58 if biome == 0 or biome == 2 else 0.46
 _build_species_meshes()
 _seed_population()
 _initialized = true
 if not SimulationClock.hour_advanced.is_connected(_on_hour_advanced):
  SimulationClock.hour_advanced.connect(_on_hour_advanced)
 _emit_population()

func _exit_tree() -> void:
 if SimulationClock.hour_advanced.is_connected(_on_hour_advanced):
  SimulationClock.hour_advanced.disconnect(_on_hour_advanced)

func _build_species_meshes() -> void:
 for species in SPECIES:
  var foliage_shader := Shader.new()
  foliage_shader.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D foliage_atlas : repeat_enable;
varying vec3 local_world_pos;
varying vec3 local_normal;
float hash31(vec3 p) {
 p = fract(p * 0.1031);
 p += dot(p,p.yxz + 33.33);
 return fract((p.x+p.y)*p.z);
}
void vertex() {
 local_world_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
 local_normal = NORMAL;
}
void fragment() {
 vec3 base = COLOR.rgb;
 float broad = sin(local_world_pos.x*0.72 + local_world_pos.z*0.58)*0.025;
 float patch = hash31(floor(local_world_pos*vec3(6.0,4.0,6.0)));
 float fine = hash31(floor(local_world_pos*vec3(19.0,12.0,19.0)));
 float leaf_mottle = (patch-0.5)*0.18 + (fine-0.5)*0.045;
 float canopy_light = smoothstep(-0.25,0.85,local_normal.y)*0.075;
 float pigment = sin(local_world_pos.y*2.4 + local_world_pos.x*0.8)*0.018;
 vec3 leaf_detail = texture(foliage_atlas,UV*2.0).rgb;
 ALBEDO = clamp(base*mix(vec3(1.0),leaf_detail,0.18)*(0.94+broad+leaf_mottle+pigment)+vec3(0.035,0.052,0.022)*canopy_light,vec3(0.0),vec3(1.0));
 ROUGHNESS = 0.91;
 SPECULAR = 0.12;
}
"""
  var material := ShaderMaterial.new()
  material.shader = foliage_shader
  material.set_shader_parameter("foliage_atlas",world._load_svg_texture("res://assets/plants/foliage_atlas.svg"))
  materials[species.id] = material
  meshes[species.id] = _create_species_mesh(String(species.id),int(species.kind),species.color)

func _create_species_mesh(species_id: String, kind: int, color: Color) -> Mesh:
 var surface := SurfaceTool.new()
 surface.begin(Mesh.PRIMITIVE_TRIANGLES)
 match species_id:
  "oak":
   _add_cylinder(surface,0.12,0.19,1.48,Color(0.30,0.21,0.13))
   for branch in range(8):
    var a := TAU*float(branch)/8.0
    _add_stem(surface,Vector3(cos(a)*0.05,1.05,sin(a)*0.05),Vector3(cos(a)*0.76,1.85+float(branch%3)*0.15,sin(a)*0.76),Color(0.34,0.24,0.15))
   _add_ellipsoid(surface,Vector3(0,1.76,0),Vector3(0.66,0.67,0.65),color.darkened(0.05))
   _add_ellipsoid(surface,Vector3(-0.42,2.02,0.10),Vector3(0.48,0.55,0.48),color.lightened(0.07))
   _add_ellipsoid(surface,Vector3(0.40,2.08,-0.16),Vector3(0.51,0.57,0.49),color.lightened(0.04))
   _add_ellipsoid(surface,Vector3(0.02,2.40,0.10),Vector3(0.43,0.47,0.42),color.lightened(0.13))
   _add_ellipsoid(surface,Vector3(-0.14,1.63,-0.43),Vector3(0.42,0.46,0.41),color.darkened(0.09))
   _add_ellipsoid(surface,Vector3(0.44,1.70,0.39),Vector3(0.40,0.47,0.39),color.lightened(0.08))
   _add_ellipsoid(surface,Vector3(-0.49,1.77,-0.34),Vector3(0.40,0.46,0.39),color.lightened(0.02))
  "birch":
   _add_cylinder(surface,0.075,0.09,2.15,Color(0.82,0.79,0.68))
   for branch in range(5):
    var a := TAU*float(branch)/5.0
    _add_stem(surface,Vector3(0,1.38,0),Vector3(cos(a)*0.53,2.02+float(branch%2)*0.18,sin(a)*0.53),Color(0.73,0.69,0.58))
   for mark in range(7):
    var y := 0.28+float(mark)*0.23
    var a := TAU*float(mark%3)/3.0
    _add_ellipsoid(surface,Vector3(cos(a)*0.083,y,sin(a)*0.083),Vector3(0.018,0.035,0.018),Color(0.29,0.28,0.24))
   _add_ellipsoid(surface,Vector3(0,2.27,0),Vector3(0.42,0.76,0.40),color)
   _add_ellipsoid(surface,Vector3(-0.19,2.63,0.05),Vector3(0.34,0.52,0.33),color.lightened(0.12))
   _add_ellipsoid(surface,Vector3(0.25,2.52,-0.08),Vector3(0.32,0.49,0.31),color.lightened(0.06))
   _add_ellipsoid(surface,Vector3(-0.34,2.08,-0.12),Vector3(0.31,0.43,0.31),color.darkened(0.04))
  "willow":
   _add_cylinder(surface,0.13,0.18,1.62,Color(0.34,0.25,0.16))
   for branch in range(10):
    var a := TAU*float(branch)/10.0
    var root := Vector3(cos(a)*0.06,1.35,sin(a)*0.06)
    var tip := Vector3(cos(a)*0.90,1.55-float(branch%3)*0.11,sin(a)*0.90)
    _add_stem(surface,root,tip,Color(0.38,0.28,0.18))
    for leaf_index in range(6):
     var t := float(leaf_index+1)/7.0
     var leaf_root := root.lerp(tip,t)
     _add_leaf(surface,leaf_root,leaf_root+Vector3(cos(a+0.7)*0.13,-0.20,sin(a+0.7)*0.13),0.045,color.lightened(0.05))
     _add_leaf(surface,leaf_root,leaf_root+Vector3(cos(a-0.7)*0.12,-0.17,sin(a-0.7)*0.12),0.04,color.darkened(0.04))
   _add_ellipsoid(surface,Vector3(0,1.83,0),Vector3(0.48,0.38,0.48),color.darkened(0.03))
  "pine","spruce":
   _add_cylinder(surface,0.09,0.15,1.55,Color(0.30,0.21,0.14))
   var layers := 6 if species_id == "spruce" else 5
   for layer in range(layers):
    var width := (0.76 if species_id == "spruce" else 0.88)-float(layer)*(0.105 if species_id == "spruce" else 0.15)
    var y := 0.86+float(layer)*0.40
    _add_cone(surface,width,1.35-float(layer)*0.08,width,color.darkened(float(layer)*0.045),14,y)
    _add_ellipsoid(surface,Vector3(0,y+0.18,0),Vector3(width*0.56,0.20,width*0.56),color.lightened(0.045))
    for branch in range(7):
     var a := TAU*float(branch)/7.0
     var start := Vector3(cos(a)*0.10,y-0.12,sin(a)*0.10)
     var finish := Vector3(cos(a)*width*0.92,y+0.06,sin(a)*width*0.92)
     _add_stem(surface,start,finish,color.darkened(0.07))
     _add_leaf(surface,finish,finish+Vector3(cos(a)*0.16,0.10,sin(a)*0.16),0.055,color.lightened(0.04))
  "fern":
   for frond in range(10):
    var a := TAU*float(frond)/10.0
    var end := Vector3(cos(a)*0.50,0.78+float(frond%3)*0.06,sin(a)*0.50)
    _add_stem(surface,Vector3(0,0.04,0),end,color.darkened(0.06))
    for leaflet in range(6):
     var t := float(leaflet+1)/7.0
     var center := Vector3(cos(a)*0.50*t,0.10+0.65*t,sin(a)*0.50*t)
     var side_angle := a+PI*0.5
     var spread := 0.20*(1.0-t*0.42)
     _add_leaf(surface,center,center+Vector3(cos(side_angle)*spread,0.035,sin(side_angle)*spread),0.072,color.lightened(float(leaflet%3)*0.035))
     _add_leaf(surface,center,center-Vector3(cos(side_angle)*spread,0.0,sin(side_angle)*spread),0.072,color.darkened(0.025))
  "grass":
   for blade in range(19):
    var a := TAU*float(blade)/19.0
    var height := 0.42+float(blade%5)*0.105
    var start := Vector3(cos(a)*0.08,0.0,sin(a)*0.08)
    var finish := Vector3(cos(a)*0.31,height,sin(a)*0.31)
    _add_leaf(surface,start,finish,0.062,color.lightened(float(blade%4)*0.035))
  "reed":
   for stalk in range(9):
    var a := TAU*float(stalk)/9.0
    var start := Vector3(cos(a)*0.08,0,sin(a)*0.08)
    var finish := Vector3(cos(a)*0.20,0.98+float(stalk%3)*0.08,sin(a)*0.20)
    _add_stem(surface,start,finish,color)
    _add_leaf(surface,finish*0.68,finish*0.68+Vector3(cos(a+0.9)*0.20,0.15,sin(a+0.9)*0.20),0.045,color.lightened(0.07))
  "cattail":
   for stalk in range(6):
    var a := TAU*float(stalk)/6.0
    var start := Vector3(cos(a)*0.08,0,sin(a)*0.08)
    var finish := Vector3(cos(a)*0.23,1.12+float(stalk%2)*0.12,sin(a)*0.23)
    _add_stem(surface,start,finish,Color(0.31,0.42,0.22))
    _add_leaf(surface,start,finish*0.72+Vector3(cos(a+0.8)*0.14,0.10,sin(a+0.8)*0.14),0.055,color)
    _add_ellipsoid(surface,finish+Vector3.UP*0.13,Vector3(0.055,0.19,0.055),Color(0.35,0.22,0.13))
  "flower":
   for stem in range(8):
    var a := TAU*float(stem)/8.0
    var start := Vector3(cos(a)*0.10,0,sin(a)*0.10)
    var bloom := Vector3(cos(a)*0.17,0.50+float(stem%2)*0.06,sin(a)*0.17)
    _add_stem(surface,start,bloom,Color(0.27,0.39,0.20))
    _add_leaf(surface,start,start+Vector3(cos(a+0.9)*0.16,0.13,sin(a+0.9)*0.16),0.055,color.darkened(0.12))
    for petal in range(6):
     var pa := TAU*float(petal)/6.0
     _add_ellipsoid(surface,bloom+Vector3(cos(pa)*0.09,0.0,sin(pa)*0.09),Vector3(0.065,0.045,0.052),color.lightened(float(petal%2)*0.08))
    _add_ellipsoid(surface,bloom+Vector3.UP*0.025,Vector3(0.052,0.052,0.052),Color(0.91,0.72,0.34))
  "heather":
   for stem in range(15):
    var a := TAU*float(stem)/15.0
    var start := Vector3(cos(a)*0.12,0,sin(a)*0.12)
    var bloom := Vector3(cos(a)*0.22,0.30+float(stem%4)*0.055,sin(a)*0.22)
    _add_stem(surface,start,bloom,Color(0.27,0.39,0.20))
    for petal in range(4):
     var pa := TAU*float(petal)/4.0
     _add_ellipsoid(surface,bloom+Vector3(cos(pa)*0.055,0.0,sin(pa)*0.055),Vector3(0.038,0.045,0.035),color.lightened(0.08))
  "moss":
   for clump in range(13):
    var a := TAU*float(clump)/13.0
    var radius := 0.10+float(clump%4)*0.035
    var center := Vector3(cos(a)*0.16,0.045+float(clump%2)*0.018,sin(a)*0.15)
    _add_ellipsoid(surface,center,Vector3(radius,0.065+float(clump%3)*0.012,radius*0.82),color.lightened(float(clump%4)*0.035))
    for sprig in range(3):
     var sa := a+float(sprig)*TAU/3.0
     var leaf_start := center+Vector3(cos(sa)*radius*0.35,0.045,sin(sa)*radius*0.35)
     _add_leaf(surface,leaf_start,leaf_start+Vector3(cos(sa)*0.10,0.035,sin(sa)*0.10),0.035,color.lightened(0.07))
  _:
   _add_ellipsoid(surface,Vector3.ZERO,Vector3(0.25,0.25,0.25),color)
 surface.generate_normals()
 return surface.commit()

func _add_cylinder(st: SurfaceTool, bottom_radius: float, top_radius: float, height: float, color: Color) -> void:
 for i in range(14):
  var a := TAU*float(i)/14.0
  var b := TAU*float(i+1)/14.0
  var p0 := Vector3(cos(a)*bottom_radius,0,sin(a)*bottom_radius)
  var p1 := Vector3(cos(b)*bottom_radius,0,sin(b)*bottom_radius)
  var p2 := Vector3(cos(a)*top_radius,height,sin(a)*top_radius)
  var p3 := Vector3(cos(b)*top_radius,height,sin(b)*top_radius)
  _triangle(st,p0,p2,p1,color)
  _triangle(st,p1,p2,p3,color)

func _add_cone(st: SurfaceTool, radius: float, height: float, width: float, color: Color, segments: int, y: float) -> void:
 for i in range(segments):
  var a := TAU * float(i) / segments
  var b := TAU * float(i+1) / segments
  _triangle(st,Vector3(cos(a)*radius,y-height*0.5,sin(a)*radius),Vector3(0,y+height*0.5,0),Vector3(cos(b)*radius,y-height*0.5,sin(b)*radius),color)

func _add_ellipsoid(st: SurfaceTool, center: Vector3, scale: Vector3, color: Color) -> void:
 var latitudes := 9
 var longitudes := 16
 for lat in range(latitudes):
  for lon in range(longitudes):
   var p0 := _ellipsoid_point(center,scale,lat,lon,latitudes,longitudes)
   var p1 := _ellipsoid_point(center,scale,lat+1,lon,latitudes,longitudes)
   var p2 := _ellipsoid_point(center,scale,lat,lon+1,latitudes,longitudes)
   var p3 := _ellipsoid_point(center,scale,lat+1,lon+1,latitudes,longitudes)
   _triangle(st,p0,p1,p2,color)
   _triangle(st,p2,p1,p3,color)

func _ellipsoid_point(center: Vector3, scale: Vector3, lat: int, lon: int, latitudes: int, longitudes: int) -> Vector3:
 var phi := PI * float(lat) / latitudes
 var theta := TAU * float(lon) / longitudes
 return center + Vector3(sin(phi)*cos(theta)*scale.x, cos(phi)*scale.y, sin(phi)*sin(theta)*scale.z)

func _add_blade(st: SurfaceTool, angle: float, height: float, color: Color) -> void:
 var side := Vector3(-sin(angle),0,cos(angle))*0.075
 var base := Vector3(cos(angle)*0.08,0,sin(angle)*0.08)
 var tip := Vector3(cos(angle)*0.30,height,sin(angle)*0.30)
 _triangle(st,base-side,tip,base+side,color)

func _add_leaf(st: SurfaceTool, start: Vector3, finish: Vector3, width: float, color: Color) -> void:
 var direction := finish-start
 var side := Vector3(-direction.z,0.0,direction.x).normalized()*width
 if side.length_squared() < 0.00001:
  side = Vector3(width,0.0,0.0)
 var middle := start.lerp(finish,0.52)+Vector3.UP*width*0.42
 _triangle(st,start,middle+side,finish,color.darkened(0.025))
 _triangle(st,start,finish,middle-side,color)
 _triangle(st,finish,middle+side,middle-side,color.lightened(0.035))
 _triangle(st,middle-side,middle+side,start,color.darkened(0.045))

func _add_stem(st: SurfaceTool, start: Vector3, finish: Vector3, color: Color) -> void:
 var direction := finish-start
 var side := Vector3(-direction.z,0.0,direction.x).normalized()*0.018
 if side.length_squared() < 0.00001:
  side = Vector3(0.018,0.0,0.0)
 _triangle(st,start-side,finish,start+side,color)
 _triangle(st,start+side,finish,start-side,color.lightened(0.06))

func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
 st.set_color(color)
 st.set_uv(Vector2(a.x*0.82+0.5,a.y*0.82+0.5))
 st.add_vertex(a)
 st.set_uv(Vector2(b.x*0.82+0.5,b.y*0.82+0.5))
 st.add_vertex(b)
 st.set_uv(Vector2(c.x*0.82+0.5,c.y*0.82+0.5))
 st.add_vertex(c)

func _cell(x: float, z: float) -> int:
 var half: float = world.world_size * 0.5
 var gx := clampi(roundi((x+half)/world.world_size*world.grid_resolution),0,world.grid_resolution)
 var gz := clampi(roundi((z+half)/world.world_size*world.grid_resolution),0,world.grid_resolution)
 return world._index(gx,gz)

func _biome(x: float, z: float) -> int:
 return int(world.biomes[_cell(x,z)])

func _species_for(x: float, z: float) -> int:
 var biome := _biome(x,z)
 var candidates: Array[int] = []
 for i in range(SPECIES.size()):
  if biome in SPECIES[i].biomes:
   candidates.append(i)
 if candidates.is_empty():
  return 6
 return candidates[rng.randi_range(0,candidates.size()-1)]

func _environment_at(x: float, z: float, species: Dictionary) -> Dictionary:
 var cell := _cell(x,z)
 var biome := _biome(x,z)
 var local_moisture := float(moisture[cell])
 if world.water[cell] > 0.02 or biome == 2:
  local_moisture = minf(1.0,local_moisture + (0.24 if world.water[cell] > 0.02 else 0.12))
 var shade := 0.28 if biome == 1 else (0.16 if biome == 2 else 0.0)
 var local_light := clampf(1.0-shade,0.08,1.0)
 var moisture_fit := clampf(1.0-absf(local_moisture-float(species.moisture))*1.35,0.0,1.0)
 var light_fit := clampf(1.0-absf(local_light-float(species.light))*1.25,0.0,1.0)
 var soil_fit := clampf(float(fertility[cell])*1.35,0.0,1.0)
 var biome_fit := 1.0 if biome in species.biomes else 0.18
 var fitness := moisture_fit * 0.38 + light_fit * 0.27 + soil_fit * 0.20 + biome_fit * 0.15
 return {"cell":cell,"biome":biome,"moisture":local_moisture,"light":local_light,"fertility":fertility[cell],"fitness":clampf(fitness,0.0,1.0)}

func _spawn(species_index: int, x: float, z: float, age_days: float = 0.0) -> int:
 if species_index < 0 or species_index >= SPECIES.size() or plants.size() >= MAX_POPULATION:
  return -1
 var species: Dictionary = SPECIES[species_index]
 var id := next_id
 next_id += 1
 var environment := _environment_at(x,z,species)
 var maturity := clampf(age_days / maxf(1.0,float(species.life)*0.30),0.0,1.0)
 var plant := {
  "id":id,"species":species_index,"x":x,"z":z,"age_days":age_days,
  "size":0.08 + maturity*0.72,"health":clampf(0.45+float(environment.fitness)*0.45,0.0,1.0),
  "energy":0.52,"stress":0.0,"stage":"Seedling","seed_cooldown":rng.randf_range(2.0,8.0),"visual_scale":rng.randf_range(0.88,1.12),"yaw":rng.randf_range(0.0,TAU)
 }
 plant.stage = _stage(plant)
 plants.append(plant)
 _create_visual(plant)
 return id

func _create_visual(plant: Dictionary) -> void:
 var species: Dictionary = SPECIES[int(plant.species)]
 var visual := MeshInstance3D.new()
 visual.name = "Plant_%s_%d" % [species.id,int(plant.id)]
 visual.mesh = meshes[species.id]
 visual.material_override = materials[species.id]
 visual.position = Vector3(float(plant.x),world._height_at_world(float(plant.x),float(plant.z)),float(plant.z))
 visual.rotation.y = float(plant.get("yaw",0.0))
 visual.scale = Vector3.ONE * _visual_scale(plant,species)
 visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
 add_child(visual)
 visuals[int(plant.id)] = visual

func _visual_scale(plant: Dictionary, species: Dictionary) -> float:
 var normalized := clampf(float(plant.size),0.06,1.0)
 return normalized * float(species.height) * 0.42 * float(plant.get("visual_scale",1.0))

func _seed_population() -> void:
 var attempts := 0
 var target_population: int = clampi(int(world.initial_plant_count),40,MAX_POPULATION)
 while plants.size() < target_population and attempts < target_population * 12:
  attempts += 1
  var x := rng.randf_range(-world.world_size*0.46,world.world_size*0.46)
  var z := rng.randf_range(-world.world_size*0.46,world.world_size*0.46)
  var species_index := _species_for(x,z)
  var environment := _environment_at(x,z,SPECIES[species_index])
  if environment.fitness < 0.28:
   continue
  if _nearest_distance(x,z) < 0.65:
   continue
  _spawn(species_index,x,z,rng.randf_range(5.0,180.0))

func _nearest_distance(x: float, z: float) -> float:
 var nearest := INF
 for plant in plants:
  nearest = minf(nearest,Vector2(float(plant.x)-x,float(plant.z)-z).length())
 return nearest

func _on_hour_advanced(_day: int, hour: int) -> void:
 if hour == 6 or hour == 18:
  simulate_step()

func simulate_step() -> void:
 if not _initialized:
  return
 _simulation_ticks += 1
 _update_soil()
 var newborns: Array[Dictionary] = []
 var deaths: Array[int] = []
 for plant in plants:
  var species: Dictionary = SPECIES[int(plant.species)]
  var environment := _environment_at(float(plant.x),float(plant.z),species)
  var fitness := float(environment.fitness)
  plant.stress = lerpf(float(plant.stress),1.0-fitness,0.12)
  var health_delta := (fitness-0.48)*0.012 - float(plant.stress)*0.006
  plant.health = clampf(float(plant.health)+health_delta,0.0,1.0)
  plant.energy = clampf(float(plant.energy)+fitness*0.018-0.006,0.0,1.0)
  plant.age_days = float(plant.age_days)+SIMULATION_STEP_DAYS
  plant.seed_cooldown = maxf(0.0,float(plant.seed_cooldown)-SIMULATION_STEP_DAYS)
  var winter_factor := 0.38 if SimulationClock.get_season() == "Winter" else 1.0
  var growth := float(species.growth)*fitness*winter_factor
  if float(plant.health) > 0.10 and float(plant.energy) > 0.04:
   plant.size = minf(1.0,float(plant.size)+growth)
   plant.energy = maxf(0.0,float(plant.energy)-growth*0.45)
  if float(plant.age_days) > float(species.life) or float(plant.health) < 0.12:
   plant.health = maxf(0.0,float(plant.health)-0.018)
  if float(plant.health) <= 0.001:
   deaths.append(int(plant.id))
   continue
  if float(plant.size) >= 0.58 and float(plant.energy) > 0.42 and float(plant.seed_cooldown) <= 0.0 and rng.randf() < float(species.seeds)*0.12:
   var angle := rng.randf_range(0.0,TAU)
   var distance := rng.randf_range(0.7,float(species.radius))
   var nx := float(plant.x)+cos(angle)*distance
   var nz := float(plant.z)+sin(angle)*distance
   if absf(nx) < world.world_size*0.47 and absf(nz) < world.world_size*0.47:
    var destination := _environment_at(nx,nz,species)
    if int(destination.biome) in species.biomes and float(destination.fitness) > 0.42 and _crowd_count(nx,nz,int(plant.species)) < 2 and _nearest_distance(nx,nz) > 0.45:
     newborns.append({"species":int(plant.species),"x":nx,"z":nz})
     plant.seed_cooldown = rng.randf_range(12.0,28.0)
     plant.energy = maxf(0.0,float(plant.energy)-0.12)
  plant.stage = _stage(plant)
  _update_visual(plant,species)
 for id in deaths:
  _remove_plant(id)
 for newborn in newborns:
  if plants.size() >= MAX_POPULATION:
   break
  _spawn(int(newborn.species),float(newborn.x),float(newborn.z),0.0)
 _emit_population()

func _update_soil() -> void:
 var next_moisture := moisture.duplicate()
 var next_fertility := fertility.duplicate()
 for z in range(1,world.grid_resolution):
  for x in range(1,world.grid_resolution):
   var index: int = world._index(x,z)
   var biome := int(world.biomes[index])
   var water_value := float(world.water[index])
   var average := (moisture[world._index(x-1,z)]+moisture[world._index(x+1,z)]+moisture[world._index(x,z-1)]+moisture[world._index(x,z+1)])*0.25
   var rainfall := 0.0009 if SimulationClock.get_season() in ["Spring","Autumn"] else 0.00025
   var evaporation := 0.0010 if SimulationClock.get_season() == "Summer" else 0.00035
   next_moisture[index] = clampf(float(moisture[index])+(average-float(moisture[index]))*0.035+rainfall-evaporation+(0.0015 if water_value > 0.02 or biome == 2 else 0.0),0.04,1.0)
   next_fertility[index] = clampf(float(fertility[index])+0.000015,0.08,1.0)
 moisture = next_moisture
 fertility = next_fertility
 for plant in plants:
  var cell := _cell(float(plant.x),float(plant.z))
  var species: Dictionary = SPECIES[int(plant.species)]
  fertility[cell] = clampf(float(fertility[cell])-float(species.growth)*0.00035+0.000004,0.08,1.0)
  moisture[cell] = clampf(float(moisture[cell])-float(species.growth)*0.0015,0.04,1.0)

func _crowd_count(x: float, z: float, species_index: int) -> int:
 var count := 0
 for plant in plants:
  if int(plant.species) == species_index and Vector2(float(plant.x)-x,float(plant.z)-z).length() < 2.0:
   count += 1
 return count

func _stage(plant: Dictionary) -> String:
 if float(plant.health) < 0.28:
  return "Declining"
 if float(plant.size) < 0.22:
  return "Seedling"
 if float(plant.size) < 0.55:
  return "Young"
 return "Mature"

func _update_visual(plant: Dictionary, species: Dictionary) -> void:
 var visual: MeshInstance3D = visuals.get(int(plant.id))
 if not is_instance_valid(visual):
  return
 visual.position.y = world._height_at_world(float(plant.x),float(plant.z))
 visual.scale = Vector3.ONE * _visual_scale(plant,species) * (0.78 if float(plant.health) < 0.28 else 1.0)

func _remove_plant(id: int) -> void:
 var visual: Node = visuals.get(id)
 if is_instance_valid(visual):
  visual.queue_free()
 visuals.erase(id)
 for index in range(plants.size()-1,-1,-1):
  if int(plants[index].id) == id:
   plants.remove_at(index)
   return

func sync_terrain_heights() -> void:
 for plant in plants:
  _update_visual(plant,SPECIES[int(plant.species)])

func _emit_population() -> void:
 var counts := {}
 for species in SPECIES:
  counts[species.name] = 0
 for plant in plants:
  var species_name: String = SPECIES[int(plant.species)].name
  counts[species_name] = int(counts[species_name])+1
 population_changed.emit(plants.size(),counts)

func summary() -> Dictionary:
 var counts := {}
 var stages := {"Seedling":0,"Young":0,"Mature":0,"Declining":0}
 var health_total := 0.0
 for species in SPECIES:
  counts[species.name] = 0
 for plant in plants:
  var species_name: String = SPECIES[int(plant.species)].name
  counts[species_name] = int(counts[species_name])+1
  stages[plant.stage] = int(stages[plant.stage])+1
  health_total += float(plant.health)
 return {"total":plants.size(),"species":counts,"stages":stages,"capacity":MAX_POPULATION,"average_health":health_total/maxf(1.0,float(plants.size())),"simulation_ticks":_simulation_ticks}

func inspect(x: float, z: float, radius: float = 3.0) -> Dictionary:
 var selected: Dictionary = {}
 var best_distance := radius
 for plant in plants:
  var distance := Vector2(float(plant.x)-x,float(plant.z)-z).length()
  if distance < best_distance:
   best_distance = distance
   selected = plant
 if selected.is_empty():
  return {}
 var species: Dictionary = SPECIES[int(selected.species)]
 return {"id":selected.id,"species":species.name,"stage":selected.stage,"age_days":selected.age_days,"health":selected.health,"energy":selected.energy,"stress":selected.stress,"position":Vector3(selected.x,world._height_at_world(float(selected.x),float(selected.z)),selected.z),"environment":_environment_at(float(selected.x),float(selected.z),species)}

func serialize() -> Dictionary:
 return {"version":2,"next_id":next_id,"simulation_ticks":_simulation_ticks,"rng_state":str(rng.state),"plants":plants.duplicate(true),"moisture":Array(moisture),"fertility":Array(fertility)}

func load_data(data: Dictionary) -> bool:
 var expected: int = (world.grid_resolution+1)*(world.grid_resolution+1)
 if not data.has("plants") or not data.has("moisture") or not data.has("fertility"):
  return false
 if typeof(data.plants) != TYPE_ARRAY or typeof(data.moisture) != TYPE_ARRAY or typeof(data.fertility) != TYPE_ARRAY:
  return false
 if data.plants.size() > MAX_POPULATION or data.moisture.size() != expected or data.fertility.size() != expected:
  return false
 var candidate_plants: Array[Dictionary] = []
 var max_id := 0
 var seen_ids := {}
 for item in data.plants:
  if typeof(item) != TYPE_DICTIONARY:
   return false
  if not item.has("age_days") and item.has("age"):
   item["age_days"] = float(item.get("age",0.0))
   item["seed_cooldown"] = 0.0
   item["stage"] = String(item.get("stage","Seedling"))
  var species_index := int(item.get("species",-1))
  if species_index < 0 or species_index >= SPECIES.size():
   return false
  for key in ["id","x","z","age_days","size","health","energy","stress","stage"]:
   if not item.has(key):
    return false
  if absf(float(item.x)) > world.world_size*0.5 or absf(float(item.z)) > world.world_size*0.5:
   return false
  if not is_finite(float(item.health)) or not is_finite(float(item.size)) or not is_finite(float(item.energy)) or not is_finite(float(item.stress)):
   return false
  if float(item.health) < 0.0 or float(item.health) > 1.0 or float(item.size) < 0.0 or float(item.size) > 1.0:
   return false
  if float(item.age_days) < 0.0 or float(item.energy) < 0.0 or float(item.energy) > 1.0 or float(item.stress) < 0.0 or float(item.stress) > 1.0:
   return false
  if not ["Seedling","Young","Mature","Declining"].has(String(item.stage)):
   return false
  if int(item.id) <= 0 or seen_ids.has(int(item.id)) or not is_finite(float(item.x)) or not is_finite(float(item.z)) or not is_finite(float(item.age_days)):
   return false
  seen_ids[int(item.id)] = true
  if not item.has("seed_cooldown"):
   item["seed_cooldown"] = 0.0
  if not item.has("visual_scale"):
   item["visual_scale"] = 1.0
  if not item.has("yaw"):
   item["yaw"] = 0.0
  candidate_plants.append(item.duplicate(true))
  max_id = maxi(max_id,int(item.id))
 for value in data.moisture:
  if not is_finite(float(value)) or float(value) < 0.0 or float(value) > 1.0:
   return false
 for value in data.fertility:
  if not is_finite(float(value)) or float(value) < 0.0 or float(value) > 1.0:
   return false
 var candidate_moisture := PackedFloat32Array(data.moisture)
 var candidate_fertility := PackedFloat32Array(data.fertility)
 for child in get_children():
  child.queue_free()
 plants.clear()
 visuals.clear()
 moisture = candidate_moisture
 fertility = candidate_fertility
 next_id = maxi(max_id+1,int(data.get("next_id",max_id+1)))
 _simulation_ticks = int(data.get("simulation_ticks",0))
 rng.state = int(data.get("rng_state",rng.state))
 for plant in candidate_plants:
  plants.append(plant)
  _create_visual(plant)
 _emit_population()
 return true

func reset() -> void:
 for child in get_children():
  child.queue_free()
 plants.clear()
 visuals.clear()
 next_id = 1
 _simulation_ticks = 0
 _seed_population()
 _emit_population()
