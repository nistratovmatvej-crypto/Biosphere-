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
varying vec3 local_world_pos;
void vertex() {
 local_world_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
float hash31(vec3 p) {
 p = fract(p * 0.1031);
 p += dot(p,p.yxz + 33.33);
 return fract((p.x+p.y)*p.z);
}
void fragment() {
 vec3 base = COLOR.rgb;
 float broad = sin(local_world_pos.x*0.8 + local_world_pos.z*0.6)*0.025;
 float leaf_mottle = hash31(floor(local_world_pos*vec3(8.0,5.0,8.0)))*0.10;
 float light_patch = smoothstep(0.35,0.95,leaf_mottle);
 ALBEDO = clamp(base*(0.91+broad+leaf_mottle*0.48)+vec3(0.045,0.055,0.025)*light_patch,vec3(0.0),vec3(1.0));
 ROUGHNESS = 0.88;
 SPECULAR = 0.16;
}
"""
  var material := ShaderMaterial.new()
  material.shader = foliage_shader
  materials[species.id] = material
  meshes[species.id] = _create_species_mesh(String(species.id),int(species.kind), species.color)

func _create_species_mesh(species_id: String, kind: int, color: Color) -> Mesh:
 var surface := SurfaceTool.new()
 surface.begin(Mesh.PRIMITIVE_TRIANGLES)
 match kind:
  0:
   if species_id == "birch":
    _add_cylinder(surface,0.075,0.09,2.1,Color(0.82,0.79,0.68))
    for branch in range(4):
     var branch_angle := TAU*float(branch)/4.0
     _add_stem(surface,Vector3(0,1.35,0),Vector3(cos(branch_angle)*0.52,2.02+float(branch%2)*0.20,sin(branch_angle)*0.52),Color(0.72,0.68,0.56))
    _add_ellipsoid(surface,Vector3(0,2.25,0),Vector3(0.42,0.78,0.40),color)
    _add_ellipsoid(surface,Vector3(-0.16,2.62,0.04),Vector3(0.34,0.52,0.32),color.lightened(0.12))
    _add_ellipsoid(surface,Vector3(0.24,2.50,-0.08),Vector3(0.31,0.48,0.30),color.lightened(0.06))
   elif species_id == "willow":
    _add_cylinder(surface,0.12,0.17,1.55,Color(0.32,0.23,0.15))
    _add_ellipsoid(surface,Vector3(0,1.92,0),Vector3(0.94,0.48,0.86),color)
    for branch in range(7):
     var angle := TAU * float(branch) / 7.0
     _add_blade(surface,angle,1.15,color.darkened(0.04))
   else:
    _add_cylinder(surface,0.10,0.16,1.35,Color(0.31,0.22,0.14))
    for branch in range(5):
     var branch_angle := TAU*float(branch)/5.0
     var branch_start := Vector3(cos(branch_angle)*0.05,1.02,sin(branch_angle)*0.05)
     var branch_end := Vector3(cos(branch_angle)*0.62,1.82+float(branch%2)*0.18,sin(branch_angle)*0.62)
     _add_stem(surface,branch_start,branch_end,Color(0.34,0.25,0.16))
    _add_ellipsoid(surface,Vector3(0,1.72,0),Vector3(0.72,0.78,0.69),color.darkened(0.04))
    _add_ellipsoid(surface,Vector3(-0.38,2.03,0.12),Vector3(0.48,0.56,0.48),color.lightened(0.10))
    _add_ellipsoid(surface,Vector3(0.34,2.08,-0.16),Vector3(0.52,0.57,0.50),color.lightened(0.04))
    _add_ellipsoid(surface,Vector3(0.02,2.36,0.10),Vector3(0.40,0.46,0.42),color.lightened(0.13))
    _add_ellipsoid(surface,Vector3(-0.10,1.60,-0.40),Vector3(0.43,0.48,0.43),color.darkened(0.09))
  1:
   _add_cylinder(surface,0.09,0.15,1.25,Color(0.30,0.21,0.14))
   var layers := 5 if species_id == "spruce" else 4
   for layer in range(layers):
    var layer_width := (0.72 if species_id == "spruce" else 0.88) - layer * (0.13 if species_id == "spruce" else 0.16)
    var layer_y := 0.88+layer*0.40
    _add_cone(surface,layer_width,1.28-layer*0.10,layer_width,color.darkened(layer*0.045),12,layer_y)
    _add_ellipsoid(surface,Vector3(0,layer_y+0.22,0),Vector3(layer_width*0.58,0.24,layer_width*0.58),color.lightened(0.055))
  2:
   for blade in range(9):
    var angle := TAU * float(blade) / 9.0
    _add_blade(surface, angle, 0.82 + float(blade % 3) * 0.09, color.lightened(float(blade % 3) * 0.035))
  3:
   if species_id == "cattail":
    for stalk in range(5):
     var angle := TAU * float(stalk) / 5.0
     var end := Vector3(cos(angle)*0.22,1.05+float(stalk%2)*0.12,sin(angle)*0.22)
     _add_stem(surface,Vector3(cos(angle)*0.08,0,sin(angle)*0.08),end,Color(0.31,0.42,0.22))
     _add_ellipsoid(surface,end+Vector3.UP*0.12,Vector3(0.055,0.19,0.055),Color(0.35,0.22,0.13))
   elif species_id == "reed":
    for stalk in range(8):
     var angle := TAU * float(stalk) / 8.0
     _add_stem(surface,Vector3(cos(angle)*0.08,0,sin(angle)*0.08),Vector3(cos(angle)*0.15,0.92,sin(angle)*0.15),color)
   else:
    for blade in range(11):
     var angle := TAU * float(blade) / 11.0
     _add_blade(surface,angle,0.50+float(blade%4)*0.11,color.lightened(float(blade%3)*0.04))
  4:
   var flower_count := 10 if species_id == "heather" else 5
   for stem in range(flower_count):
    var angle := TAU * float(stem) / float(flower_count)
    var center := Vector3(cos(angle)*0.12,0,sin(angle)*0.12)
    var flower_height := 0.32 if species_id == "heather" else 0.46
    _add_stem(surface,center,Vector3(cos(angle)*0.16,flower_height,sin(angle)*0.16),Color(0.27,0.39,0.20))
    var flower_size := 0.065 if species_id == "heather" else 0.11
    _add_ellipsoid(surface,Vector3(cos(angle)*0.16,flower_height+0.01,sin(angle)*0.16),Vector3(flower_size,flower_size,flower_size),color)
  5:
   for clump in range(7):
    var angle := TAU * float(clump) / 7.0
    _add_ellipsoid(surface, Vector3(cos(angle)*0.13,0.035,sin(angle)*0.13), Vector3(0.22,0.055,0.19), color.lightened(float(clump%3)*0.04))
 surface.generate_normals()
 return surface.commit()

func _add_cylinder(st: SurfaceTool, bottom_radius: float, top_radius: float, height: float, color: Color) -> void:
 for i in range(9):
  var a := TAU * float(i) / 9.0
  var b := TAU * float(i+1) / 9.0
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
 var latitudes := 6
 var longitudes := 10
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

func _add_stem(st: SurfaceTool, start: Vector3, finish: Vector3, color: Color) -> void:
 var side := Vector3(0.025,0,0)
 _triangle(st,start-side,finish,start+side,color)

func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
 st.set_color(color)
 st.add_vertex(a)
 st.add_vertex(b)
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
