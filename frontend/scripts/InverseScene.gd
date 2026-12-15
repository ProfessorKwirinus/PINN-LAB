extends "res://scripts/LabWorld.gd"


var plate_tiles: Array = []
var plate_sensors: Array = []
var plate_values: Dictionary = {}
var plate_lo: float = 0.0
var plate_hi: float = 1.0
var times: Array = []
var scene_case: String = ""

var overlay_labels_visible: bool = false

func set_overlay_labels_visible(flag: bool) -> void:
	overlay_labels_visible=flag
	if not is_instance_valid(objects):
		return
	for child in objects.get_children():
		if child is Label3D:
			child.visible=flag

func clear_stage() -> void:
	for n in objects.get_children():
		objects.remove_child(n)
		n.queue_free()
	plate_tiles.clear()
	plate_sensors.clear()
	plate_values.clear()
	data={}
	comparison_layers=false
	presentation_mode=-1
	tiles_ref.clear()
	tiles_pinn.clear()
	times=[]
	focus_object=false
	pan=Vector3.ZERO
	zoom=1.0
	yaw=.35
	pitch=.40

func reset_view() -> void:
	pan=Vector3.ZERO
	zoom=1.0
	inspection_camera=true

	yaw=.10
	pitch=.15 if scene_case in ["oscillator","spring"] else .56
	overview_width=8.8 if scene_case in ["oscillator","spring"] else 8.7
	overview_height=3.9 if scene_case in ["oscillator","spring"] else 4.6
	if mode=="preview":
		overview_width=5.4 if scene_case in ["oscillator","spring"] else 7.8
		if scene_case in ["oscillator","spring"]: target=Vector3(0,1.5,0)
	if scene_case=="plate":
		overview_width=6.8; overview_height=4.8; pitch=.77
	elif scene_case=="projectile":
		inspection_camera=true; yaw=.12; pitch=.16
		overview_width=maxf(8.0,extent*1.35); overview_height=maxf(4.6,target.y*2.3)
	elif scene_case in ["drag","orbit"] and mode!="preview":
		inspection_camera=false; yaw=.25; pitch=.35 if scene_case!="orbit" else .75
	elif scene_case=="pendulum":
		overview_width=12.0 if mode!="preview" else 6.2; overview_height=maxf(4.2,target.y*2.2+.4); pitch=.12
	elif scene_case in ["circuit","wave"]:
		overview_width=8.8; overview_height=4.7; yaw=.16; pitch=.68
	tracking_height=3.2 if scene_case in ["oscillator","spring"] else 3.5
	update_camera()

func preview(key: String, sensors: Array=[], known: Dictionary={}) -> void:
	clear_stage()
	scene_case=key
	mode="preview"
	floor_grid(6,0)
	if key=="oscillator":

		asset(objects,"research_chassis",Vector3(0,2.15,0),.95)
		asset(objects,"research_wheel",Vector3(0,.79,.2),1.0)
		box(objects,Vector3(3.9,.15,2.4),Vector3(0,.03,0),STEEL)
		for x in [-1.4,1.4]:
			rod(objects,Vector3(x,.15,-.7),Vector3(x,2.2,-.7),.045,Color("#aabcca"))
		var spring=rod(objects,Vector3.ZERO,Vector3.UP,.04,REF)
		coil(spring,Vector3(0,2.25,.2),Vector3(0,1.32,.2),REF)
		target=Vector3(.20,1.35,0)
		extent=7.3
		text3d(objects,Locale.t("СТЕНД • c НЕВІДОМЕ","RIG • c UNKNOWN"),Vector3(0,3.65,0),REF)
	elif key=="spring":
		make_spring_rig(0.0)
		var bob=make_spring_mass(objects,REF)
		bob.position=Vector3(0,1.23,0)
		var spring=rod(objects,Vector3.ZERO,Vector3.UP,.04,REF)
		coil(spring,Vector3(0,2.76,0),bob.position+Vector3(0,.56,0),REF)
		target=Vector3(0,1.5,0); extent=6.4
	elif key=="heat":
		asset(objects,"studio_thermal",Vector3.ZERO)
		for i in range(65):
			var cyl=CylinderMesh.new()
			cyl.top_radius=.22; cyl.bottom_radius=.22; cyl.height=6.1/65+.006
			var tile=mesh(objects,cyl,Color("#667986"),Vector3(-3+i*6.0/64,.69,0))
			tile.rotation.z=PI/2
			tile.material_override.metallic=.62
		target=Vector3(0,.85,0)
		extent=7.7
	elif key=="projectile":
		asset(objects,"research_hoop",Vector3(1.4,0,0),.8)
		asset(objects,"research_basketball",Vector3(-1.5,1.0,0),1.0)
		target=Vector3(0,1.65,0); extent=6.7
	elif key=="pendulum":

		var top: float=2.55
		box(objects,Vector3(4.8,.18,1.4),Vector3(0,.06,0),Color("#415466"))
		for x in [-2.25,2.25]:
			box(objects,Vector3(.13,top,.14),Vector3(x,top*.5,-.38),Color("#a6b6c4"))
		box(objects,Vector3(4.65,.16,.22),Vector3(0,top,-.38),Color("#a6b6c4"))
		rod(objects,Vector3(0,top,-.38),Vector3(0,top,0),.06,Color("#aabcca"))
		var theta: float=deg_to_rad(float(known.get("angle",55.0)))
		var pivot: Vector3=Vector3(0,top,0)
		var bob: Vector3=pivot+Vector3(1.8*sin(theta),-1.8*cos(theta),0)
		rod(objects,pivot,bob,.04,REF)
		asset(objects,"studio_bob",bob)
		target=Vector3(0,1.48,0); extent=6.0
	elif key=="drag":
		asset(objects,"research_parachute",Vector3(0,2.5,0),1.0)
		target=Vector3(0,2.1,0); extent=6.3
	elif key=="circuit":
		asset(objects,"studio_circuit",Vector3(0,.3,0),1.15)
		target=Vector3(0,.75,0); extent=6.5
	elif key=="wave":
		asset(objects,"research_guitar",Vector3(0,0,0))
		target=Vector3(0,.65,0); extent=7.4
	elif key=="orbit":
		asset(objects,"studio_planet",Vector3(0,1.3,0),.65)
		asset(objects,"research_iss",Vector3(2.1,1.3,0),.75)
		target=Vector3(0,1.2,0); extent=7.5
	else:
		make_plate(sensors,13)
		text3d(objects,Locale.t("ВІДОМІ ПОЗИЦІЇ ДАТЧИКІВ","KNOWN SENSOR LOCATIONS") if not sensors.is_empty() else Locale.t("СХЕМА СТЕНДА","RIG SCHEMATIC"),Vector3(0,.85,-2.6))
	reset_view()
	set_overlay_labels_visible(overlay_labels_visible)

func make_plate(sensors: Array,n: int) -> void:
	var width: float=4.5
	var step: float=width/n

	var base=box(objects,Vector3(5.0,.19,5.0),Vector3(0,.05,0),Color("#374553"))
	base.material_override.metallic=.72
	for x in [-2.35,2.35]:
		for z in [-2.35,2.35]:
			var bolt=CylinderMesh.new()
			bolt.top_radius=.10; bolt.bottom_radius=.10; bolt.height=.12; bolt.radial_segments=6
			var fastener=mesh(objects,bolt,Color("#c2cbd5"),Vector3(x,.21,z))
			fastener.material_override.metallic=.85
	for y in range(n):
		var row: Array=[]
		for x in range(n):
			var tile=box(objects,Vector3(step*.985,.11,step*.985),Vector3(-width/2+(x+.5)*step,.23,width/2-(y+.5)*step),Color("#435866"))
			row.append(tile)
		plate_tiles.append(row)
	for i in range(sensors.size()):
		var xy: Array=sensors[i]
		var pos=Vector3((float(xy[0])-.5)*(width-step),.40,(.5-float(xy[1]))*(width-step))
		box(objects,Vector3(.09,.06,.09),pos,Color("#d7b664"))
		var marker=sphere(objects,.055,pos+Vector3(0,.11,0),Color("#f4d35e"))
		plate_sensors.append(marker)
		text3d(objects,"S%d"%(i+1),pos+Vector3(0,.23,0),Color("#f4d35e"),.003)
	target=Vector3(.25,.2,0)
	extent=7.3
	pitch=.85

func series(values: Array,t: Array,heat_case: bool,p: Dictionary) -> Array:
	var out: Array=[]
	for i in range(values.size()):
		var v: float=float(values[i])
		if heat_case:
			var row: Array=[]
			for j in range(65):
				row.append(float(p.ambient)+(v-float(p.ambient))*sin(PI*j/64.0))
			out.append(row)
		else:
			var a: int=maxi(0,i-1)
			var b: int=mini(values.size()-1,i+1)
			var vel: float=(float(values[b])-float(values[a]))/maxf(1e-8,float(t[b])-float(t[a]))
			out.append([v,vel])
	return out

func show_result(d: Dictionary,comparison: int=0) -> void:
	clear_stage()
	show_vectors=false
	show_trails=false
	show_ref=true
	show_pinn=true
	if d.kind in ["plate_sparse","plate_custom"]:
		scene_case="plate"
		mode="inverse_plate"
		floor_grid(7,0)
		var n: int=d.pinn_mid.size()
		make_plate(d.sensor_xy,n)
		plate_values={"PINN":d.pinn_mid,"classical":d.classical_mid,"baseline":d.idw_mid}
		if d.has("exact_mid"): plate_values["reference"]=d.exact_mid
		plate_lo=INF; plate_hi=-INF
		for name in ["PINN","classical","baseline"]:
			var g: Array=plate_values[name]
			for row in g:
				for v in row:
					plate_lo=minf(plate_lo,float(v)); plate_hi=maxf(plate_hi,float(v))
		paint_plate("PINN")
		reset_view()
		set_overlay_labels_visible(overlay_labels_visible)
		return
	scene_case=str(d.model)
	if d.methods[0].has("states"):
		var first: Dictionary=d.methods[0]
		var other: Dictionary=d.methods[1 if comparison==0 else 2]
		var visual_params: Dictionary=first.fitted_params.duplicate()
		times=first.t_dense
		construct(scene_case,{"params":visual_params,"t":times,"reference":other.states,"pinn":first.states,"inverse_view":true,"reference_params":other.fitted_params})
		set_presentation(0); reset_view(); set_overlay_labels_visible(false)
		return
	var p: Dictionary=d.get("known_params",{}).duplicate()
	if scene_case=="oscillator":
		p.merge({"mass":1.0,"stiffness":5.4,"amplitude":1.4,"duration":6.2},false)
		p["damping"]=d.methods[0].estimated_parameter
	else:
		p.merge({"ambient":18.0,"amplitude":72.0,"duration":2.4},false)
		p["diffusivity"]=d.methods[0].estimated_parameter
	var a: Dictionary=d.methods[0]
	var b: Dictionary=d.methods[1 if comparison==0 else 2]
	var pa: Dictionary=a.get("fitted_params",p).duplicate()
	var pb: Dictionary=b.get("fitted_params",p).duplicate()
	p.merge(pa,true)
	times=a.t_dense

	construct(scene_case,{"params":p,"t":times,"reference":series(b.dense,times,scene_case=="heat",pb),"pinn":series(a.dense,times,scene_case=="heat",pa),"inverse_view":true,"laboratory_spring":d.get("origin","")=="codee laboratory"})
	set_presentation(0)
	reset_view()
	set_overlay_labels_visible(false)

func paint_plate(which: String) -> void:
	if not plate_values.has(which): return
	var g: Array=plate_values[which]
	for y in range(plate_tiles.size()):
		for x in range(plate_tiles[y].size()):
			plate_tiles[y][x].material_override.albedo_color=heat_color((float(g[y][x])-plate_lo)/maxf(1e-8,plate_hi-plate_lo))
