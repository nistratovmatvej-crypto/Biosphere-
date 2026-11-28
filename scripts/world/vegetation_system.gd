extends Node3D
signal population_changed(total:int, counts:Dictionary)
const MAX_POPULATION=650
const SPECIES=[
 {"id":"oak","name":"Oak","kind":0,"biomes":[0,1],"moisture":0.5,"light":0.6,"growth":0.0008,"life":3600.0,"seeds":0.22,"radius":7.0,"color":Color(0.26,0.42,0.23),"height":4.8},
 {"id":"birch","name":"Birch","kind":0,"biomes":[0,1,4],"moisture":0.42,"light":0.7,"growth":0.0011,"life":2800.0,"seeds":0.32,"radius":9.0,"color":Color(0.48,0.62,0.36),"height":4.0},
 {"id":"pine","name":"Pine","kind":1,"biomes":[1,3,4],"moisture":0.32,"light":0.48,"growth":0.0007,"life":4200.0,"seeds":0.18,"radius":10.0,"color":Color(0.17,0.33,0.23),"height":5.0},
 {"id":"willow","name":"Willow","kind":0,"biomes":[2,0],"moisture":0.78,"light":0.48,"growth":0.001,"life":2200.0,"seeds":0.4,"radius":6.0,"color":Color(0.36,0.52,0.30),"height":3.7},
 {"id":"spruce","name":"Spruce","kind":1,"biomes":[1,3],"moisture":0.38,"light":0.36,"growth":0.0006,"life":4000.0,"seeds":0.2,"radius":8.0,"color":Color(0.15,0.30,0.21),"height":4.7},
 {"id":"fern","name":"Fern","kind":2,"biomes":[0,1,2],"moisture":0.72,"light":0.3,"growth":0.002,"life":260.0,"seeds":0.36,"radius":2.2,"color":Color(0.25,0.48,0.28),"height":0.65},
 {"id":"grass","name":"Meadow grass","kind":3,"biomes":[0,4],"moisture":0.42,"light":0.75,"growth":0.0035,"life":140.0,"seeds":0.58,"radius":3.0,"color":Color(0.47,0.60,0.30),"height":0.55},
 {"id":"reed","name":"Reed","kind":3,"biomes":[2],"moisture":0.88,"light":0.70,"growth":0.0025,"life":180.0,"seeds":0.6,"radius":5.0,"color":Color(0.40,0.55,0.32),"height":1.0},
 {"id":"flower","name":"Wildflower","kind":4,"biomes":[0,4],"moisture":0.45,"light":0.80,"growth":0.003,"life":100.0,"seeds":0.5,"radius":4.0,"color":Color(0.70,0.59,0.42),"height":0.4},
 {"id":"moss","name":"Moss","kind":5,"biomes":[1,2,3],"moisture":0.86,"light":0.2,"growth":0.0014,"life":480.0,"seeds":0.22,"radius":1.5,"color":Color(0.28,0.46,0.26),"height":0.08}
]
var world
var plants:Array[Dictionary]=[]
var moisture:PackedFloat32Array
var fertility:PackedFloat32Array
var rng=RandomNumberGenerator.new()
var next_id=1
var visuals={}
var meshes={}
var materials={}
var _last_day=0
func initialize(w,seed_value:int)->void:
 world=w;rng.seed=seed_value+8432
 var n=(w.grid_resolution+1)*(w.grid_resolution+1)
 moisture.resize(n);fertility.resize(n)
 for i in n:moisture[i]=0.55;fertility[i]=0.5
 _build_meshes()
 for i in 150:
  var x=rng.randf_range(-w.world_size*0.46,w.world_size*0.46)
  var z=rng.randf_range(-w.world_size*0.46,w.world_size*0.46)
  _spawn(_species_for(x,z),x,z,rng.randf_range(0.04,0.75))
 _last_day=SimulationClock.day
 SimulationClock.hour_advanced.connect(_hour)
 _emit()
func _build_meshes():
 for s in SPECIES:
  var m=StandardMaterial3D.new();m.albedo_color=s.color;m.roughness=0.95;m.cull_mode=BaseMaterial3D.CULL_DISABLED
  materials[s.id]=m;meshes[s.id]=_mesh(int(s.kind),s.color)
func _mesh(kind:int,color:Color)->Mesh:
 var st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
 if kind==0 or kind==1:
  _cone(st,0.16,1.25,Color(0.32,0.22,0.14))
  for k in 3:_leaf_ball(st,color,0,1.45+float(k)*0.45,0,0.75-float(k)*0.07)
 else:
  for k in 6:
   var a=float(k)*TAU/6.0;var h=0.55+float(k%2)*0.2
   var p=Vector3(cos(a)*0.12,0,sin(a)*0.12);var q=Vector3(cos(a)*0.22,h,sin(a)*0.22);var r=Vector3(cos(a+0.8)*0.2,h*0.6,sin(a+0.8)*0.2)
   st.set_color(color);st.add_vertex(p);st.add_vertex(q);st.add_vertex(r)
 st.generate_normals();return st.commit()
func _cone(st:SurfaceTool,r:float,h:float,c:Color):
 for i in 8:
  var a=i*TAU/8.0;var b=(i+1)*TAU/8.0
  st.set_color(c);st.add_vertex(Vector3(cos(a)*r,0,sin(a)*r));st.add_vertex(Vector3(0,h,0));st.add_vertex(Vector3(cos(b)*r,0,sin(b)*r))
func _leaf_ball(st:SurfaceTool,c:Color,x:float,y:float,z:float,r:float):
 for lat in 4:
  for lon in 8:
   var p=_sphere(lat,lon,r,x,y,z);var q=_sphere(lat+1,lon,r,x,y,z);var a=_sphere(lat,lon+1,r,x,y,z);var b=_sphere(lat+1,lon+1,r,x,y,z)
   st.set_color(c);st.add_vertex(p);st.add_vertex(q);st.add_vertex(a);st.add_vertex(a);st.add_vertex(q);st.add_vertex(b)
func _sphere(lat:int,lon:int,r:float,x:float,y:float,z:float)->Vector3:
 var p=lat*PI/4.0;var t=lon*TAU/8.0
 return Vector3(x+sin(p)*cos(t)*r,y+cos(p)*r,z+sin(p)*sin(t)*r)
func _cell(x:float,z:float)->int:
 var half=world.world_size*0.5
 var gx=clampi(roundi((x+half)/world.world_size*world.grid_resolution),0,world.grid_resolution)
 var gz=clampi(roundi((z+half)/world.world_size*world.grid_resolution),0,world.grid_resolution)
 return world._index(gx,gz)
func _biome(x:float,z:float)->int:return world.biomes[_cell(x,z)]
func _species_for(x:float,z:float)->int:
 var b=_biome(x,z);var choices=[]
 for i in SPECIES.size():
  if b in SPECIES[i].biomes:choices.append(i)
 return choices[rng.randi_range(0,choices.size()-1)] if not choices.is_empty() else 6
func _env(x:float,z:float,s:Dictionary)->Dictionary:
 var cell=_cell(x,z);var b=_biome(x,z)
 var m=clampf(moisture[cell]+(0.18 if world.water[cell]>0.04 or b==2 else 0.0),0,1)
 var shade=0.35 if b==1 else 0.18 if b==2 else 0.0
 var l=clampf(1.0-shade,0.12,1)
 var f=clampf(1.0-abs(m-s.moisture),0,1)*clampf(1.0-abs(l-s.light),0,1)*clampf(1.0-abs(fertility[cell]-0.48),0,1)
 return {"cell":cell,"moisture":m,"light":l,"fitness":f}
func _spawn(si:int,x:float,z:float,age:float)->int:
 var s=SPECIES[si];var id=next_id;next_id+=1;var env=_env(x,z,s)
 var p={"id":id,"species":si,"x":x,"z":z,"age":age,"size":0.12,"health":clampf(env.fitness,0.3,1),"energy":0.55,"stress":0.0,"days":0.0,"stage":"Seedling"}
 plants.append(p);_visual(p);return id
func _visual(p:Dictionary):
 var s=SPECIES[p.species];var n=MeshInstance3D.new();n.name="Plant_%s_%d" % [s.id,p.id];n.mesh=meshes[s.id];n.material_override=materials[s.id]
 n.position=Vector3(p.x,world._generated_height(p.x,p.z),p.z);n.scale=Vector3.ONE*maxf(0.1,p.size);add_child(n);visuals[p.id]=n
func _hour(day:int,hour:int):
 if hour!=6 and hour!=18:return
 _tick()
func _tick():
 var born:Array[Dictionary]=[];var dead=[]
 for p in plants:
  var s=SPECIES[p.species];var e=_env(p.x,p.z,s);var fit=e.fitness
  p.stress=lerpf(p.stress,1.0-fit,0.2);p.health=clampf(p.health+(fit-0.5)*0.02-p.stress*0.01,0,1)
  p.energy=clampf(p.energy+fit*0.02-0.012,0,1);p.age+=0.5;p.days+=0.5
  var seasonal=0.35 if SimulationClock.get_season()=="Winter" else 1.0
  if p.health>0.08 and p.energy>0.05:
   var g=s.growth*fit*seasonal;p.size=minf(1.0,p.size+g);p.energy=maxf(0,p.energy-g*0.6)
  if p.health<0.15 or p.age>s.life:p.health-=0.025
  if p.health<=0:dead.append(p.id);continue
  if p.size>0.5 and p.energy>0.35 and p.days>6 and rng.randf()<s.seeds*0.07:
   var a=rng.randf_range(0,TAU);var d=rng.randf_range(0.5,s.radius);var nx=p.x+cos(a)*d;var nz=p.z+sin(a)*d
   if abs(nx)<world.world_size*0.47 and abs(nz)<world.world_size*0.47 and _env(nx,nz,s).fitness>0.35 and _crowd(nx,nz,p.species)<3:
    born.append({"s":p.species,"x":nx,"z":nz})
   p.energy=maxf(0,p.energy-0.04)
  p.stage=_stage(p)
  var v=visuals.get(p.id)
  if is_instance_valid(v):v.scale=Vector3.ONE*maxf(0.05,p.size);v.position.y=world._generated_height(p.x,p.z);v.scale=Vector3.ONE*maxf(0.05,p.size*(0.7 if p.health<0.3 else 1.0))
  fertility[e.cell]=clampf(fertility[e.cell]+0.00015,0,1);moisture[e.cell]=clampf(moisture[e.cell]-0.00025*s.growth*100+0.0002,0,1)
 for id in dead:_remove(id)
 for b in born:
  if plants.size()<MAX_POPULATION:_spawn(b.s,b.x,b.z,0.02)
 _emit()
func _crowd(x:float,z:float,si:int)->int:
 var n=0
 for p in plants:
  if p.species==si and Vector2(p.x-x,p.z-z).length()<2.0:n+=1
 return n
func _stage(p:Dictionary)->String:
 if p.size<0.18:return "Seedling"
 if p.size<0.4:return "Young"
 if p.health<0.3:return "Declining"
 return "Mature"
func _remove(id:int):
 for i in plants.size():
  if plants[i].id==id:
   var v=visuals.get(id);if is_instance_valid(v):v.queue_free()
   visuals.erase(id);plants.remove_at(i);return
func _emit():
 var counts={}
 for s in SPECIES:counts[s.name]=0
 for p in plants:counts[SPECIES[p.species].name]+=1
 population_changed.emit(plants.size(),counts)
func summary()->Dictionary:
 var counts={}
 for s in SPECIES:counts[s.name]=0
 for p in plants:counts[SPECIES[p.species].name]+=1
 return {"total":plants.size(),"species":counts,"capacity":MAX_POPULATION}
func inspect(x:float,z:float,r:float=3.0)->Dictionary:
 var found={};var best=r
 for p in plants:
  var d=Vector2(p.x-x,p.z-z).length()
  if d<best:best=d;found=p
 if found.is_empty():return {}
 var s=SPECIES[found.species]
 return {"id":found.id,"species":s.name,"stage":found.stage,"age_days":found.age,"health":found.health,"energy":found.energy,"stress":found.stress,"position":Vector3(found.x,world._generated_height(found.x,found.z),found.z),"environment":_env(found.x,found.z,s)}
func serialize()->Dictionary:return {"next_id":next_id,"plants":plants.duplicate(true),"moisture":Array(moisture),"fertility":Array(fertility)}
func load_data(d:Dictionary)->bool:
 var expected=(world.grid_resolution+1)*(world.grid_resolution+1)
 if not d.has("plants") or not d.has("moisture") or not d.has("fertility") or d.moisture.size()!=expected or d.fertility.size()!=expected:return false
 for p in d.plants:
  if typeof(p)!=TYPE_DICTIONARY or int(p.get("species",-1))<0 or int(p.get("species",-1))>=SPECIES.size():return false
 for c in get_children():c.queue_free()
 plants.clear();visuals.clear();moisture=PackedFloat32Array(d.moisture);fertility=PackedFloat32Array(d.fertility);next_id=maxi(1,int(d.get("next_id",1)))
 for p in d.plants:plants.append(p.duplicate(true));_visual(plants.back())
 _emit();return true
func reset()->void:
 for c in get_children():c.queue_free()
 plants.clear();visuals.clear();next_id=1
 for i in 150:
  var x=rng.randf_range(-world.world_size*0.46,world.world_size*0.46);var z=rng.randf_range(-world.world_size*0.46,world.world_size*0.46)
  _spawn(_species_for(x,z),x,z,rng.randf_range(0.05,0.7))
 _emit()
