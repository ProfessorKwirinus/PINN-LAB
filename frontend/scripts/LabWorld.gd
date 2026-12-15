extends Node3D

const REF := Color("#33ddc6")
const PINN := Color("#ffb45c")
const STEEL := Color("#315475")
var objects: Node3D
var studio_environment: WorldEnvironment
var camera: Camera3D
var target := Vector3(0, 1.4, 0)
var extent := 8.0
var yaw := 0.22
var pitch := 0.32
var zoom := 1.0
var pan := Vector3.ZERO
var mode := ""
var data: Dictionary = {}
var ref_body: Node3D
var pinn_body: Node3D
var ref_link: MeshInstance3D
var pinn_link: MeshInstance3D
var ref_force: MeshInstance3D
var pinn_force: MeshInstance3D
var velocity_arrow: MeshInstance3D
var ref_tension: MeshInstance3D
var pinn_tension: MeshInstance3D
var ref_trail: Node3D
var pinn_trail: Node3D
var tiles_ref: Array[MeshInstance3D] = []
var tiles_pinn: Array[MeshInstance3D] = []
var wave_lines: Array[MeshInstance3D]=[]
var drop_range:=1.0
var bars: Array[MeshInstance3D]=[]
var readouts: Array[Label3D]=[]
var show_ref := true
var show_pinn := true
var show_vectors := true
var show_trails := true
var focus_object := false
var follow_reference := false
var vector_labels: Array[Label3D]=[]
var sample_index:=0
var inspection_camera: bool=false
var overview_width: float=8.0
var overview_height: float=4.5
var tracking_height: float=3.0
var comparison_layers: bool=false

var presentation_mode: int=-1
var contact_names:Dictionary={"backboard":Locale.t("щит","backboard"),"rim_front":Locale.t("передній обід","front rim"),"rim_back":Locale.t("задній обід","rear rim"),"rim_mount":Locale.t("кріплення обода","rim mount"),"support":Locale.t("стійка","support"),"base":Locale.t("основа","base"),"arm":Locale.t("консоль","arm"),"floor":Locale.t("підлога","floor")}

func _ready() -> void:
	var env := WorldEnvironment.new()
	studio_environment=env
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#161c23")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#dce6f2")
	env.environment.ambient_light_energy = 0.46
	var sky:=Sky.new()
	var sky_mat:=ProceduralSkyMaterial.new()
	sky_mat.sky_top_color=Color("#8fadc7")
	sky_mat.sky_horizon_color=Color("#d8e3ee")
	sky_mat.ground_bottom_color=Color("#343a42")
	sky_mat.ground_horizon_color=Color("#a6afbb")
	sky.sky_material=sky_mat
	env.environment.sky=sky
	env.environment.reflected_light_source=2
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_energy = 0.92
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30, 135, 0)
	fill.light_color = Color("#c4def5")
	fill.light_energy = 0.36
	add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees=Vector3(-10,-145,0)
	rim.light_color=Color("#ffd4a0")
	rim.light_energy=.37
	add_child(rim)
	camera = Camera3D.new()
	camera.fov = 43
	camera.current = true
	add_child(camera)
	objects = Node3D.new()
	add_child(objects)
	update_camera()

func release_render_resources() -> void:
	if is_instance_valid(studio_environment) and studio_environment.environment!=null:
		studio_environment.environment.sky=null
		studio_environment.environment=null

func _exit_tree() -> void:
	release_render_resources()

func material(color: Color, metallic: float = 0.15, glow: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = 0.35
	if glow:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.6
	return mat

func mesh(parent: Node3D, shape: Mesh, color: Color, position: Vector3, glow: bool = false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = shape
	m.material_override = material(color, 0.15, glow)
	m.position = position
	parent.add_child(m)
	return m

func box(parent: Node3D, xyz: Vector3, position: Vector3, color: Color) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = xyz
	return mesh(parent,b,color,position)

func asset(parent: Node3D, name: String, position: Vector3, size: float=1.0) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	root.position=position
	root.set_meta("asset_name",name)
	root.scale=Vector3.ONE*size
	var path: String="res://assets/"+name+".glb"
	if ResourceLoader.exists(path):
		var scene:=load(path) as PackedScene
		if scene: root.add_child(scene.instantiate())
	if root.get_child_count()==0:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(path,state)==OK:
			root.add_child(doc.generate_scene(state))
	if root.get_child_count()==0:
		push_warning("Could not load 3D asset: "+path)
	return root

func nameplate(value: String, pos: Vector3, color: Color) -> Label3D:
	var l:=Label3D.new()
	l.text=value
	l.position=pos
	l.font_size=42
	l.pixel_size=.005
	l.modulate=color
	l.outline_size=8
	l.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	objects.add_child(l)
	return l

func sphere(parent: Node3D, r: float, position: Vector3, color: Color) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = 2*r
	return mesh(parent,s,color,position,true)

func rod(parent: Node3D, a: Vector3, b: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	var item := mesh(parent,cyl,color,Vector3.ZERO)
	place_rod(item,a,b)
	return item

func place_rod(item: MeshInstance3D,a: Vector3,b: Vector3) -> void:
	var d := b-a
	item.position = (a+b)*.5
	item.scale = Vector3(1,maxf(d.length(),0.0001)/2,1)
	item.quaternion = Quaternion(Vector3.UP,d.normalized()) if d.length()>0.0001 else Quaternion.IDENTITY

func make_arrow(color: Color) -> MeshInstance3D:
	var item := rod(objects,Vector3.ZERO,Vector3.UP,.035,color)
	var cone := CylinderMesh.new()
	cone.top_radius=0
	cone.bottom_radius=.10
	cone.height=.22
	mesh(item,cone,color,Vector3(0,1,0),true)
	return item

func place_arrow(item: MeshInstance3D,a: Vector3,b: Vector3) -> void:
	place_rod(item,a,b)
	var head := item.get_child(0) as MeshInstance3D
	head.scale.y=2.0/maxf((b-a).length(),.001)
	item.visible=item.visible and (b-a).length()>.025

func line(parent: Node3D, pts: Array, color: Color) -> MeshInstance3D:
	var m := ImmediateMesh.new()
	m.surface_begin(Mesh.PRIMITIVE_LINE_STRIP,material(color,0,true))
	for p in pts:
		m.surface_add_vertex(p)
	m.surface_end()
	var node := MeshInstance3D.new()
	node.mesh = m
	parent.add_child(node)
	return node

func mark_render_group(node: Node, mask: int) -> void:
	if node is VisualInstance3D: node.layers=mask
	for child in node.get_children(): mark_render_group(child,mask)

func mark_rig_since(first: int, mask: int) -> void:
	for j in range(first,objects.get_child_count()):
		var rig_part: Node=objects.get_child(j)
		rig_part.set_meta("rig_group",mask)
		mark_render_group(rig_part,mask)

func text3d(parent: Node3D, value: String, pos: Vector3, color: Color = Color("#b2c8e4"), pixel: float = .006) -> void:
	var l := Label3D.new()
	l.text = value
	l.position = pos
	l.font_size = 38
	l.pixel_size = pixel
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = color
	l.outline_size = 5
	l.hide()
	parent.add_child(l)

func floor_grid(span: float, center: float) -> void:
	var surface:=box(objects,Vector3(span*2,.16,span*.95),Vector3(center,-.15,0),Color("#141b22"))
	surface.material_override.roughness=.91
	surface.material_override.metallic=0.
	var n := int(ceil(span))
	var increment := maxf(1,ceil(span/10))
	for i in range(-n,n+1):
		if abs(i)*increment > span:
			continue
		var at := float(i)*increment
		line(objects,[Vector3(center+at,-.065,-span*.47),Vector3(center+at,-.065,span*.47)],Color("#39434b"))
		if abs(at)<span*.47:
			line(objects,[Vector3(center-span,-.065,at),Vector3(center+span,-.065,at)],Color("#39434b"))

func make_spring_rig(z: float, x_offset: float=0.0) -> void:
	var base=box(objects,Vector3(2.7,.16,1.55),Vector3(x_offset,.08,z),Color("#465c70")); base.material_override.metallic=.65
	for x in [-1.12,1.12]:
		var post=box(objects,Vector3(.13,2.85,.16),Vector3(x+x_offset,1.51,z-.32),Color("#a6b6c4")); post.material_override.metallic=.8
	var beam=box(objects,Vector3(2.48,.18,.35),Vector3(x_offset,2.85,z-.18),Color("#acbdcb")); beam.material_override.metallic=.8
	rod(objects,Vector3(x_offset,2.76,z-.32),Vector3(x_offset,2.76,z),.045,Color("#aabcca"))

func make_spring_mass(parent: Node3D,color: Color) -> Node3D:
	var root=Node3D.new(); parent.add_child(root)
	var cyl=CylinderMesh.new(); cyl.top_radius=.26; cyl.bottom_radius=.26; cyl.height=.60
	var weight=mesh(root,cyl,Color("#8598aa"),Vector3(0,.12,0)); weight.material_override.metallic=.82
	box(root,Vector3(.92,.07,.82),Vector3(0,-.21,0),Color("#c1c8cc"))
	rod(root,Vector3(0,.42,0),Vector3(0,.56,0),.035,color)
	return root

func make_body(parent: Node3D, color: Color, cart: bool = false) -> Node3D:
	if data.get("laboratory_spring",false): return make_spring_mass(parent,color)
	var root := Node3D.new()
	parent.add_child(root)
	var path := "res://assets/research_wheel.glb" if cart else "res://assets/research_basketball.glb"
	if mode=="drag": path="res://assets/research_parachute.glb"
	if mode=="orbit": path="res://assets/research_iss.glb"
	if mode=="pendulum": path="res://assets/studio_bob.glb"
	if ResourceLoader.exists(path):
		var resource := load(path) as PackedScene
		if resource:
			var model := resource.instantiate() as Node3D
			root.add_child(model)
	if root.get_child_count()==0:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(path,state)==OK:
			root.add_child(doc.generate_scene(state))
	if root.get_child_count()==0:
		if cart:
			box(root,Vector3(.6,.45,.5),Vector3.ZERO,color)
		else:
			sphere(root,.22,Vector3.ZERO,color)
	if mode=="projectile":
		root.scale=Vector3.ONE*(.12/.231)
	if mode=="orbit": root.scale=Vector3.ONE*.22
	if mode=="drag": root.scale=Vector3.ONE*.72
	return root

func construct(model: String, result: Dictionary) -> void:
	presentation_mode=-1
	mode = model
	data = result
	comparison_layers=mode in ["oscillator","pendulum","heat"] or bool(result.get("inverse_view",false)) or bool(result.get("direct_view",false))
	if not data.get("inverse_view",false) and not data.get("laboratory_rig",false):
		inspection_camera=mode in ["oscillator","pendulum","heat"]
		if inspection_camera:
			yaw=.10; zoom=1.0; overview_width=12.0 if mode=="pendulum" else 9.4; overview_height=5.0 if mode=="pendulum" else 4.4; tracking_height=3.8
	for node in objects.get_children():
		objects.remove_child(node)
		node.queue_free()
	tiles_ref.clear()
	tiles_pinn.clear()
	wave_lines.clear()
	bars.clear()
	readouts.clear()
	vector_labels.clear()
	var p: Dictionary = data.get("params",{})
	var ref: Array = data.get("reference",[])
	target = Vector3(0,1.3,0)
	pan=Vector3.ZERO
	extent = 7.2
	pitch=.32
	if mode == "projectile":
		var xmax := 9.0
		var xmin := -2.0
		var ymax := 3.0
		for series in [ref,data.pinn]:
			for state in series:
				xmax = maxf(xmax,float(state[0]))
				xmin = minf(xmin,float(state[0]))
				ymax = maxf(ymax,float(state[1]))
		target = Vector3((xmax+xmin)*.5,ymax*.46,0)
		extent = maxf((xmax-xmin)*.83,ymax*1.6)+2.6
		var court_length:=xmax-xmin+4
		if (data.get("inverse_view",false) or data.get("direct_view",false)) and not data.has("contacts"):
			var board_x: float=xmax+.65
			asset(objects,"research_hoop",Vector3(board_x,0,1.65 if data.get("direct_view",false) else 0))
			court_length+=2.0
			target=Vector3((xmin+board_x+1.55)*.5,maxf(ymax,3.82)*.49,0)
			if ymax>0: extent=maxf((board_x+1.55-xmin)*.8,ymax*1.7)+2.0
		var court_center:float=(xmax+xmin)*.5+(1.0 if (data.get("inverse_view",false) or data.get("direct_view",false)) and not data.has("contacts") else 0.0)
		var surface_y:float=-.06 if data.has("contacts") else -.105
		box(objects,Vector3(court_length,.12,7.2),Vector3(court_center,surface_y,0),Color("#b68148"))
		for j in range(12):
			box(objects,Vector3(court_length,.004,.012),Vector3(court_center,surface_y+.062,-3.3+j*.6),Color("#624933"))
		for z in [-3.4,0.,3.4]:
			box(objects,Vector3(court_length,.004,.035),Vector3(court_center,surface_y+.062,z),Color("#fff3d6"))
		if data.has("contacts"):
			var hoop_x:=float(data.contacts.hoop_x)
			for z in [-1.65,1.65]:
				var first: int=objects.get_child_count()
				asset(objects,"research_hoop",Vector3(hoop_x,0,z))
				text3d(objects,Locale.t("ЕТАЛОН","REFERENCE") if z<0 else "PINN",Vector3(hoop_x,4.12,z),REF if z<0 else PINN)
				var circle:Array=[]
				for j in range(65):
					var a:=TAU*j/64.0
					circle.append(Vector3(hoop_x-3+1.2*cos(a),.005,z+1.2*sin(a)))
				line(objects,circle,Color("#fff3d6"))
				if data.get("direct_view",false): mark_rig_since(first,2 if z<0 else 4)
		text3d(objects,Locale.t("СТАРТ","RELEASE"),Vector3(0,float(p.get("height",.5))+.55,0),REF)
		for j in range(0,int(xmax)+1,maxi(2,ceili(xmax/12))):
			text3d(objects,"%d m"%j,Vector3(j,.025,1.6),Color("#8198b1"),.004)
	elif mode == "oscillator":
		floor_grid(6,0)
		target=Vector3(0,1.48,0)
		extent=9.0
		for k in range(2):
			var first: int=objects.get_child_count()
			var side: float=-1.0 if k==0 else 1.0
			var z: float=0.0
			var x: float=side*2.0
			if data.get("laboratory_spring",false): make_spring_rig(z,x)
			else:
				asset(objects,"research_chassis",Vector3(x,2.65,z),.85)
				box(objects,Vector3(2.6,.12,1.75),Vector3(x,.06,z),STEEL)
				for post_x in [-1.04,1.04]:
					rod(objects,Vector3(x+post_x,.12,z-.48),Vector3(x+post_x,2.65,z-.48),.043,Color("#aabcca"))
				box(objects,Vector3(.75,.03,.18),Vector3(x,.13,z+.68),REF if k==0 else PINN)
			mark_rig_since(first,2 if k==0 else 4)
		text3d(objects,Locale.t("ПРУЖИННИЙ СТЕНД","SPRING TEST RIG") if data.get("laboratory_spring",false) else Locale.t("СТЕНД ПІДВІСКИ / 1 СТУПІНЬ СВОБОДИ","SUSPENSION TEST RIG / 1 DOF"),Vector3(0,3.45,0))
	elif mode == "pendulum":
		floor_grid(7,0)
		var length := float(p.get("length",2.3))
		target = Vector3(0,(length+.65)*.55,0)
		extent = length*1.5+3
		for z in [-1.6,1.6]:
			var rig_length: float=float(data.get("reference_params",p).get("length",length)) if z<0 else length
			var first: int=objects.get_child_count()
			var cx: float= -2.8 if z<0 else 2.8
			if data.get("laboratory_rig",false) or data.get("inverse_view",false):
				var top: float=rig_length+.65
				var base=box(objects,Vector3(4.8,.18,1.4),Vector3(cx,.06,0),Color("#415466")); base.material_override.metallic=.55
				for x in [-2.25,2.25]:
					var post=box(objects,Vector3(.13,top,.14),Vector3(cx+x,top*.5,-.38),Color("#a6b6c4")); post.material_override.metallic=.8
				var beam=box(objects,Vector3(4.65,.16,.22),Vector3(cx,top,-.38),Color("#a6b6c4")); beam.material_override.metallic=.8
				rod(objects,Vector3(cx,top,-.38),Vector3(cx,top,0),.06,Color("#aabcca"))
				var housing=CylinderMesh.new(); housing.top_radius=.14; housing.bottom_radius=.14; housing.height=.18
				var encoder=mesh(objects,housing,Color("#8193a5"),Vector3(cx,top,-.15)); encoder.rotation.x=PI/2
				rod(objects,Vector3(cx,top,-.07),Vector3(cx,top,.03),.045,Color("#c2ccd7"))
				extent=12.8
			else:
				asset(objects,"research_clock",Vector3(cx,0,-1.0*(rig_length+.65)/2.83),(rig_length+.65)/2.83)
				rod(objects,Vector3(cx,rig_length+.65,-1.0*(rig_length+.65)/2.83),Vector3(cx,rig_length+.65,0),.055,Color("#aabcca"))
				asset(objects,"studio_pivot",Vector3(cx,rig_length+.65,0))
			mark_rig_since(first,2 if z<0 else 4)
		text3d(objects,Locale.t("НЕРУХОМА ВІСЬ","FIXED PIVOT"),Vector3(0,length+1.05,0))
	elif mode=="heat":
		floor_grid(7,0)
		target = Vector3(0,.9,0)
		extent = 7.5
		for z in [-1.0,1.0]:
			var first: int=objects.get_child_count()
			asset(objects,"studio_thermal",Vector3(0,0,z))
			for j in range(65):
				var cyl:=CylinderMesh.new()
				cyl.top_radius=.22
				cyl.bottom_radius=.22
				cyl.height=6.1/65+.006
				var tile:=mesh(objects,cyl,Color("#2d7ad0"),Vector3(-3+j*6./64,.69,z))
				tile.rotation.z=PI/2
				if z<0:
					tiles_ref.append(tile)
				else:
					tiles_pinn.append(tile)
			mark_rig_since(first,2 if z<0 else 4)
		var label_start: int=objects.get_child_count()
		text3d(objects,Locale.t("КЛАСИЧНА ОЦІНКА","CLASSICAL ESTIMATE") if data.get("inverse_view",false) else Locale.t("ЧИСЕЛЬНИЙ КОНТРОЛЬ","NUMERICAL CHECK"),Vector3(0,1.1,-1),REF)
		mark_rig_since(label_start,2)
		text3d(objects,Locale.t("PINN • ОЦІНЕНЕ ПОЛЕ","PINN • ESTIMATED FIELD") if data.get("inverse_view",false) else Locale.t("PINN • ПРОГНОЗ ПОЛЯ","PINN • LEARNED FIELD"),Vector3(0,1.1,1),PINN)
		text3d(objects,"x = 0",Vector3(-2.85,.4,1.8))
		text3d(objects,Locale.t("x = 30 мм","x = 30 mm"),Vector3(2.85,.4,1.8))
	elif mode=="drag":
		drop_range=maxf(maxf(float(ref[-1][0]),float(data.pinn[-1][0])),1.)
		target=Vector3(0,2.9,0)
		extent=9.2
		box(objects,Vector3(14,.1,10),Vector3(0,-.1,0),Color("#466448"))
		for j in range(5):
			var cloud:=SphereMesh.new()
			cloud.radius=.8
			cloud.height=1.6
			var ob:=mesh(objects,cloud,Color("#c4d4e0"),Vector3(-3.5+j*1.5,5.4,-4.4))
			ob.scale=Vector3(1.8,.33,.85)
		text3d(objects,Locale.t("РОЗКРИТИЙ КУПОЛ / СТАЛИЙ ОПІР","OPEN CANOPY / CONSTANT DRAG"),Vector3(0,7.0,0))
		for i in range(5):
			text3d(objects,"%.1f m"%(drop_range*i/4),Vector3(-1.45,5.55-i*1.3,-.25))
	elif mode=="circuit":
		floor_grid(6,0)
		target=Vector3(0,.85,0)
		extent=7.1
		for k in range(2):
			var z:float=[-1.05,1.05][k]
			var first: int=objects.get_child_count()
			asset(objects,"studio_circuit",Vector3(0,.28,z),1.15)
			if not data.get("inverse_view",false): asset(objects,"research_multimeter",Vector3(2.6,.75,z+.6),.9)
			box(objects,Vector3(6.1,.12,1.8),Vector3(0,.09,z),STEEL)
			var c:=REF if k==0 else PINN
			var bar:=box(objects,Vector3(3.7,.08,.12),Vector3(-1.85,1.2,z+.55),c)
			bars.append(bar)
			var l:=nameplate("0 V",Vector3(0,1.6,z),c)
			readouts.append(l)
			text3d(objects,"R",Vector3(-1,.9,z))
			text3d(objects,"C",Vector3(.65,1.12,z))
			if comparison_layers: mark_rig_since(first,2 if k==0 else 4)
	elif mode=="wave":
		floor_grid(6,0)
		target=Vector3(0,.65,0)
		extent=8.4
		for k in range(2):
			var z:float=[-1.,1.][k]
			var first: int=objects.get_child_count()
			var col:=REF if k==0 else PINN
			asset(objects,"research_guitar",Vector3(0,0,z))
			var points:Array=[]
			for j in range(65):
				var pos:=Vector3(-3.25+j*6.05/64,.60,z)
				var bead:=sphere(objects,.018,pos,col)
				if k==0: tiles_ref.append(bead)
				else: tiles_pinn.append(bead)
				points.append(pos)
			wave_lines.append(line(objects,points,col))
			text3d(objects,"x/L = 0",Vector3(-3,.7,z))
			text3d(objects,"x/L = 1",Vector3(3,.7,z))
			if comparison_layers: mark_rig_since(first,2 if k==0 else 4)
	elif mode=="orbit":
		target=Vector3(0,0,0)
		extent=10.5
		pitch=.85
		asset(objects,"studio_planet",Vector3.ZERO,.65)
		for r0 in [1.,2.,3.,4.]:
			var pts:Array=[]
			for i in range(129):
				pts.append(Vector3(cos(i*TAU/128)*r0,-.12,sin(i*TAU/128)*r0))
			line(objects,pts,Color("#253d57"))
		text3d(objects,Locale.t("ЦЕНТРАЛЬНА МАСА","CENTRAL MASS"),Vector3(0,.87,0))
		var rng:=RandomNumberGenerator.new()
		rng.seed=76
		var stars:=MultiMeshInstance3D.new()
		var mult:=MultiMesh.new()
		mult.transform_format=MultiMesh.TRANSFORM_3D
		var star_mesh:=SphereMesh.new()
		star_mesh.radius=.025
		star_mesh.height=.05
		star_mesh.material=material(Color("#82a0cc"),0,true)
		mult.mesh=star_mesh
		mult.instance_count=130
		for j in range(130):
			mult.set_instance_transform(j,Transform3D(Basis.IDENTITY,Vector3(rng.randf_range(-10,10),-1.8,rng.randf_range(-10,10))))
		stars.multimesh=mult
		objects.add_child(stars)
	ref_body = make_body(objects,REF,mode=="oscillator")
	pinn_body = make_body(objects,PINN,mode=="oscillator")
	ref_link = rod(objects,Vector3.ZERO,Vector3.UP,.04,REF)
	pinn_link = rod(objects,Vector3.ZERO,Vector3.UP,.04,PINN)
	ref_force = make_arrow(Color("#fb7185"))
	pinn_force = make_arrow(Color("#fb7185"))
	velocity_arrow = make_arrow(Color("#9fffa0"))
	ref_tension = make_arrow(Color("#78aaff"))
	pinn_tension = make_arrow(Color("#78aaff"))
	for k in range(3):
		var l:=nameplate("",Vector3.ZERO,[Color("#fb7185"),Color("#78aaff"),Color("#9fffa0")][k])
		l.pixel_size=.006
		l.no_depth_test=true
		vector_labels.append(l)
	ref_trail = Node3D.new()
	objects.add_child(ref_trail)
	pinn_trail = Node3D.new()
	objects.add_child(pinn_trail)
	if comparison_layers:
		for node in [ref_body,ref_link,ref_force,ref_tension,ref_trail]: mark_render_group(node,2)
		for node in [pinn_body,pinn_link,pinn_force,pinn_tension,pinn_trail,velocity_arrow]: mark_render_group(node,4)
	if mode in ["projectile","drag","orbit"] and not ref.is_empty():
		var series: Array = [data["reference"],data["pinn"]]
		for k in range(2):
			var pts: Array = []
			var z := -.42 if k==0 else .42
			var parent := ref_trail if k==0 else pinn_trail
			var color := REF if k==0 else PINN
			for j in range(series[k].size()):
				var state: Array = series[k][j]
				var pos := Vector3(float(state[0]),float(state[1]),-1.65 if k==0 else 1.65)
				if mode=="drag": pos=Vector3(0,5.55-clampf(float(state[0])/drop_range,0,1)*4.65,z*2.8)
				if mode=="orbit": pos=Vector3(float(state[0]),z,float(state[1]))
				pts.append(pos)
				if j%12==0:
					sphere(parent,.047,pos,color)
			line(parent,pts,color)
			if mode=="projectile" and data.has("contacts"):
				var events:Array=data.contacts.reference if k==0 else data.contacts.pinn
				for ev in events:
					var pt:=Vector3(float(ev.position[0]),float(ev.position[1]),-1.65 if k==0 else 1.65)
					sphere(parent,.035,pt,Color("#ff7185"))
	update_camera()
	show_sample(0)

func heat_color(q: float) -> Color:
	var v := clampf(q,0,1)
	if v<.33:
		return Color("#143b85").lerp(Color("#19b9d5"),v/.33)
	if v<.66:
		return Color("#19b9d5").lerp(Color("#ffcc60"),(v-.33)/.33)
	return Color("#ffcc60").lerp(Color("#f44445"),(v-.66)/.34)

func coil(item: MeshInstance3D, a: Vector3, b: Vector3, color: Color) -> void:
	if not item.has_meta("spring"):
		var m:=SurfaceTool.new()
		m.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in range(132):
			for j in range(8):
				for coord in [Vector2(k,j),Vector2(k+1,j),Vector2(k+1,j+1),Vector2(k,j),Vector2(k+1,j+1),Vector2(k,j+1)]:
					var q:float=coord.x/132.0
					var ang:=q*TAU*11
					var w:float=coord.y/8.0*TAU
					var radial:=Vector3(0,cos(ang),sin(ang))
					var normal:=Vector3(cos(w),0,0)+radial*sin(w)
					m.set_normal(normal)
					m.add_vertex(Vector3(q,0,0)+radial*.15+normal*.018)
		item.mesh=m.commit()
		item.material_override=material(Color("#bfc8d1"),.75)
		item.set_meta("spring",true)
	item.position=a
	item.scale=Vector3(maxf(.01,(b-a).length()),1,1)
	item.quaternion=Quaternion(Vector3.RIGHT,(b-a).normalized()) if (b-a).length()>.001 else Quaternion.IDENTITY

func show_sample(i: int) -> void:
	if data.is_empty() or not data.has("reference"):
		return
	var p: Dictionary = data.params
	var r: Array = data.reference[i]
	var n: Array = data.pinn[i]
	sample_index=i
	ref_body.visible = show_ref and mode not in ["heat","wave","circuit"]
	pinn_body.visible = show_pinn and mode not in ["heat","wave","circuit"]
	ref_link.visible = show_ref and mode in ["oscillator","pendulum"]
	pinn_link.visible = show_pinn and mode in ["oscillator","pendulum"]
	ref_force.visible = show_vectors and show_ref and mode not in ["heat","wave","circuit"]
	pinn_force.visible = show_vectors and show_pinn and mode not in ["heat","wave","circuit"]
	velocity_arrow.visible = show_vectors and show_pinn and mode in ["projectile","orbit","drag"]
	ref_tension.visible = show_vectors and show_ref and mode in ["pendulum","drag","oscillator"]
	pinn_tension.visible = show_vectors and show_pinn and mode in ["pendulum","drag","oscillator"]
	ref_trail.visible = show_trails and show_ref
	pinn_trail.visible = show_trails and show_pinn
	for l in vector_labels: l.hide()
	if mode=="heat":
		for j in range(65):
			tiles_ref[j].visible = show_ref
			tiles_pinn[j].visible = show_pinn
			tiles_ref[j].material_override.albedo_color=heat_color((float(r[j])-float(p.ambient))/float(p.amplitude))
			tiles_pinn[j].material_override.albedo_color=heat_color((float(n[j])-float(p.ambient))/float(p.amplitude))
		pinn_force.visible=show_vectors and show_pinn
		var grad:float=(float(n[17])-float(n[15]))/(.03/32.)
		place_arrow(pinn_force,Vector3(-1.5,1.08,1),Vector3(-1.5-clampf(grad/5000.,-1.5,1.5),1.08,1))
		vector_label(0,pinn_force,"−∇T")
		return
	if mode=="wave":
		for k in range(2):
			var items:=tiles_ref if k==0 else tiles_pinn
			var series:=r if k==0 else n
			var active:=show_ref if k==0 else show_pinn
			var im:=wave_lines[k].mesh as ImmediateMesh
			im.clear_surfaces()
			im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP,material(REF if k==0 else PINN,0,true))
			for j in range(65):
				items[j].position.y=.60+float(series[j])*.065
				items[j].visible=active
				im.surface_add_vertex(items[j].position)
			im.surface_end()
			wave_lines[k].visible=active
		pinn_force.visible=show_vectors and show_pinn
		place_arrow(pinn_force,tiles_pinn[32].position,tiles_pinn[32].position+Vector3(0,clampf(-PI*PI*pow(float(p.wave_speed),2)*float(n[32])*.15,-1.4,1.4),0))
		vector_label(0,pinn_force,"a")
		return
	if mode=="circuit":
		for k in range(2):
			var voltage:=float(r[0] if k==0 else n[0])
			var frac:=clampf(voltage/float(p.voltage),0,1)
			bars[k].scale.x=maxf(frac,.001)
			bars[k].position.x=-1.85+frac*1.85
			bars[k].visible=show_ref if k==0 else show_pinn
			readouts[k].text="%.2f V   |   %.0f%%"%[voltage,frac*100]
			readouts[k].hide()
		pinn_force.visible=show_vectors and show_pinn
		place_arrow(pinn_force,Vector3(-1.5,.90,1.4),Vector3(-1.5+clampf((float(p.voltage)-float(n[0]))/float(p.resistance)*.08,0,1.8),.90,1.4))
		vector_label(0,pinn_force,"I")
		return
	for k in range(2):
		var s: Array = r if k==0 else n
		var b := ref_body if k==0 else pinn_body
		var link := ref_link if k==0 else pinn_link
		var force := ref_force if k==0 else pinn_force
		var z := -.8 if k==0 else .8
		var c := REF if k==0 else PINN
		if mode=="projectile":
			z = 0.0 if data.get("inverse_view",false) and presentation_mode!=2 and not data.has("contacts") else (-1.65 if k==0 else 1.65)
			b.position=Vector3(float(s[0]),float(s[1]),z)
			b.rotation.z=0.
			place_arrow(force,b.position,b.position+Vector3(0,-float(p.gravity)*.09,0))
			if data.has("contacts"):
				var contact_arrow:=ref_tension if k==0 else pinn_tension
				var active:=show_vectors and (show_ref if k==0 else show_pinn)
				var grounded:=absf(float(s[1])-.12)<.0001 and absf(float(s[3]))<.001
				contact_arrow.visible=active and grounded
				if grounded: place_arrow(contact_arrow,b.position,b.position+Vector3(0,float(p.gravity)*.09,0))
				var events:Array=data.contacts.reference if k==0 else data.contacts.pinn
				for ev in events:
					if absf(float(data.t[i])-float(ev.time))<.07:
						var impulse:=Vector3(float(ev.outgoing_velocity[0])-float(ev.incoming_velocity[0]),float(ev.outgoing_velocity[1])-float(ev.incoming_velocity[1]),0)
						contact_arrow.visible=active
						place_arrow(contact_arrow,b.position,b.position+impulse.limit_length(12.)*.08)
						break
			if k==1:
				place_arrow(velocity_arrow,b.position,b.position+Vector3(float(s[2]),float(s[3]),0)*.085)
		elif mode=="oscillator":
			z*=1.31
			var x: float=-2.0 if k==0 else 2.0
			z=0.0
			b.position=Vector3(x,1.23+float(s[0])*(1.0 if data.get("laboratory_spring",false) else .20),z)
			coil(link,Vector3(x,2.76,z),b.position+Vector3(0,.56,0),c)
			var f := -float(p.stiffness)*float(s[0])
			place_arrow(force,b.position+Vector3(.62,0,0),b.position+Vector3(.62,clampf(f*.10,-1.0,1.0),0))
			var damping:=ref_tension if k==0 else pinn_tension
			place_arrow(damping,b.position+Vector3(-.62,0,0),b.position+Vector3(-.62,clampf(-float(p.damping)*float(s[1])*.2,-1.,1.),0))
		elif mode=="pendulum":
			z*=2.
			var l := float(data.get("reference_params",p).get("length",p.length)) if k==0 else float(p.length)
			var th := float(s[0])
			var pivot := Vector3(-2.8 if k==0 else 2.8,l+.65,0.0)
			b.position=pivot+Vector3(l*sin(th),-l*cos(th),0)
			place_rod(link,pivot,b.position)
			place_arrow(force,b.position,b.position+Vector3(0,-float(p.gravity)*.09,0))
			var tension := float(p.gravity)*cos(th)+l*float(s[1])*float(s[1])
			var tension_arrow := ref_tension if k==0 else pinn_tension
			place_arrow(tension_arrow,b.position,b.position+(pivot-b.position).normalized()*minf(tension*.065,1.2))
		elif mode=="drag":
			b.position=Vector3(0,5.55-clampf(float(s[0])/drop_range,0,1)*4.65,z*1.47)
			place_arrow(force,b.position,b.position+Vector3(0,-minf(1.3,float(p.mass)*float(p.gravity)*.065),0))
			var drag_arrow:=ref_tension if k==0 else pinn_tension
			place_arrow(drag_arrow,b.position,b.position+Vector3(0,clampf(float(p.drag)*float(s[1])*absf(float(s[1]))*.065,-1.3,1.3),0))
			if k==1:
				place_arrow(velocity_arrow,b.position+Vector3(.32,0,0),b.position+Vector3(.32,-minf(1.3,float(s[1])*.035),0))
		elif mode=="orbit":
			b.position=Vector3(float(s[0]),z*.525,float(s[1]))
			b.rotation.y=atan2(float(s[2]),float(s[3]))
			var radial:=Vector3(-b.position.x,0,-b.position.z)
			place_arrow(force,b.position,b.position+radial.normalized()*minf(1.0,float(p.mu)/maxf(.1,radial.length_squared())))
			if k==1:
				place_arrow(velocity_arrow,b.position,b.position+Vector3(float(s[2]),0,float(s[3]))*.75)
	vector_label(0,pinn_force,{"projectile":"g","oscillator":"Fₛ","pendulum":"g","drag":"mg","orbit":"μ/r²"}.get(mode,"F"))
	vector_label(1,pinn_tension,{"oscillator":Locale.t("Fд","F_d"),"pendulum":"T/m","drag":Locale.t("Fоп","F_drag")}.get(mode,""))
	if mode=="projectile" and data.has("contacts"):
		var label_text:="N/m"
		for ev in data.contacts.pinn:
			if absf(float(data.t[i])-float(ev.time))<.07: label_text="J/m"; break
		vector_label(1,pinn_tension,label_text)
	vector_label(2,velocity_arrow,"v")
	if focus_object: update_camera()

func vector_label(i: int, item: MeshInstance3D, caption: String) -> void:
	vector_labels[i].visible=item.visible and not caption.is_empty()
	vector_labels[i].text=caption
	vector_labels[i].position=item.position+Vector3(0,.19,.13)

func force_description(n: Array) -> String:
	var p: Dictionary=data.params
	match mode:
		"projectile":
			var txt:=Locale.t("Тяжіння g  ↓  %.4f м/с²\nШвидкість  %.4f м/с","Gravity g  ↓  %.4f m/s²\nSpeed  %.4f m/s")%[float(p.gravity),Vector2(float(n[2]),float(n[3])).length()]
			if data.has("contacts"):
				var count:=0
				var last:Dictionary={}
				for event in data.contacts.pinn:
					if float(event.time)<=float(data.t[sample_index]):
						count+=1
						last=event
				txt+=Locale.t("\nКонтактів PINN: %d / %d","\nPINN contacts: %d / %d")%[count,data.contacts.pinn.size()]
				if not last.is_empty():
					txt+=Locale.t("\nОстанній: %s, %.3f с\nІмпульс / маса: %.3f м/с\nНормаль: (%.2f; %.2f)","\nLast: %s, %.3f s\nImpulse / mass: %.3f m/s\nNormal: (%.2f; %.2f)")%[contact_names.get(last.object,last.object),float(last.time),float(last.specific_impulse),float(last.normal[0]),float(last.normal[1])]
				if absf(float(n[1])-.12)<.0001 and absf(float(n[3]))<.001:
					txt+=Locale.t("\nОпорна реакція / m = g.","\nSupport reaction / m = g.")
				txt+=Locale.t("\n\nУдар — дискретний закон контакту; між ударами прогноз PINN.","\n\nImpact uses a discrete contact law; PINN predicts between impacts.")
			else: txt+=Locale.t("\n\nВільний політ матеріальної точки. Перешкоди вимкнено.","\n\nFree flight of a point mass. Obstacles disabled.")
			return txt
		"oscillator":
			var fs:float=-float(p.stiffness)*float(n[0])
			var fd:float=-float(p.damping)*float(n[1])
			return Locale.t("Сила пружності  %.4f Н\nСила демпфування  %.4f Н\nРезультуюча  %.4f Н\n\nFₛ = −kx; Fд = −cv. x — вертикальне зміщення від рівноваги.","Spring force  %.4f N\nDamping force  %.4f N\nResultant  %.4f N\n\nFₛ = −kx; F_d = −cv. x is vertical displacement from equilibrium.")%[fs,fd,fs+fd]
		"pendulum":
			return Locale.t("Тяжіння / m  %.4f Н/кг\nНатяг / m  %.4f Н/кг\nКут  %.3f°\n\nT/m = g cos θ + Lω².","Gravity / m  %.4f N/kg\nTension / m  %.4f N/kg\nAngle  %.3f°\n\nT/m = g cos θ + Lω².")%[float(p.gravity),float(p.gravity)*cos(float(n[0]))+float(p.length)*pow(float(n[1]),2),rad_to_deg(float(n[0]))]
		"drag":
			var weight:float=float(p.mass)*float(p.gravity)
			var drag:float=-float(p.drag)*float(n[1])*absf(float(n[1]))
			return Locale.t("Вага  %.4f Н\nОпір  %.4f Н (вгору)\nРезультуюча  %.4f Н\n\nДодатний напрям — вниз.","Weight  %.4f N\nDrag  %.4f N (upward)\nResultant  %.4f N\n\nPositive direction is downward.")%[weight,drag,weight+drag]
		"heat":
			var g:float=(float(n[17])-float(n[15]))/(.03/32.)
			return Locale.t("Не механічна сила.\nГрадієнт (x = 7.5 мм)\n%.4f °C/м\n\n−α∇T = %.5f °C·м/с\nПотік температурної дифузії, не тепловий потік у Вт.","Not a mechanical force.\nGradient (x = 7.5 mm)\n%.4f °C/m\n\n−α∇T = %.5f °C·m/s\nTemperature diffusion flux, not heat flux in W.")%[g,-float(p.diffusivity)*.0001*g]
		"wave":
			return Locale.t("Поперечне прискорення\n%.4f м/с²  (x = 0.5 м)\n\na = −π²c²u (L = 1 м).\nНатяг залежить від лінійної густини, якої не задано.","Transverse acceleration\n%.4f m/s²  (x = 0.5 m)\n\na = −π²c²u (L = 1 m).\nTension depends on linear density, which is unspecified.")%[-PI*PI*pow(float(p.wave_speed),2)*float(n[32])]
		"circuit":
			return Locale.t("Струм  %.4f мА\nЗаряд  %.4f мКл\nПадіння на R  %.4f В\n\nI = (Vₛ − V)/R.","Current  %.4f mA\nCharge  %.4f mC\nVoltage drop on R  %.4f V\n\nI = (Vₛ − V)/R.")%[(float(p.voltage)-float(n[0]))/float(p.resistance),float(p.capacitance)*float(n[0]),float(p.voltage)-float(n[0])]
		"orbit":
			var r:float=Vector2(float(n[0]),float(n[1])).length()
			return Locale.t("Центральне прискорення\n%.5f DU/TU²\nШвидкість %.5f DU/TU\n\nСпрямоване до центральної маси.","Central acceleration\n%.5f DU/TU²\nSpeed %.5f DU/TU\n\nDirected toward the central mass.")%[float(p.mu)/(r*r),Vector2(float(n[2]),float(n[3])).length()]
	return ""

func update_camera() -> void:
	if not is_instance_valid(camera): return
	var point: Vector3=target
	var dist: float=extent*zoom
	var tracking: bool=focus_object and not data.is_empty() and presentation_mode!=2
	var single: bool=comparison_layers and presentation_mode in [0,1]
	camera.cull_mask=(5 if presentation_mode==0 else 3) if single else ((3 if follow_reference else 5) if tracking and comparison_layers else 1048575)
	if presentation_mode==2: camera.cull_mask=1048575
	if single:
		var side: float=1.0 if presentation_mode==0 else -1.0
		if mode=="projectile" and data.get("inverse_view",false): point.z=0.0
		elif mode=="projectile" and data.get("direct_view",false): point.z=side*1.65
		elif mode=="oscillator": point.x=side*2.0
		elif mode=="pendulum": point.x=side*2.8
		elif mode in ["heat","wave","circuit"]: point.z=side
	if tracking and is_instance_valid(pinn_body) and mode in ["projectile","orbit","oscillator","pendulum","drag"]:
		point=(ref_body.position if follow_reference and is_instance_valid(ref_body) else pinn_body.position)
		if inspection_camera and mode in ["oscillator","pendulum"]:
			point.y=lerpf(point.y,target.y,.45)
		dist=2.6*zoom
	elif tracking:
		if mode=="heat" and tiles_pinn.size()>32 and tiles_ref.size()>32:
			point=(tiles_ref[32].position if follow_reference else tiles_pinn[32].position)
		dist*=.55
	if inspection_camera:
		var viewport_size: Vector2=get_viewport().get_visible_rect().size
		var aspect: float=maxf(.2,viewport_size.x/maxf(1.0,viewport_size.y))
		var width_needed: float=overview_width
		if single and mode in ["oscillator","pendulum"]: width_needed=5.5 if mode=="pendulum" else 4.3
		var height_needed: float=maxf(overview_height,width_needed/aspect)
		if tracking and presentation_mode!=2:
			var h: float=maxf(tracking_height,3.8) if mode in ["oscillator","pendulum"] else tracking_height
			height_needed=maxf(h,h*1.25/aspect)
		camera.projection=Camera3D.PROJECTION_ORTHOGONAL
		camera.keep_aspect=Camera3D.KEEP_HEIGHT
		camera.size=height_needed*zoom
		dist=maxf(20.0,extent*2.0)
	else:
		camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	point+=pan
	camera.position=point+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*dist
	camera.look_at(point)

func inspect_follow(enabled: bool, reference_method: bool=false) -> void:
	focus_object=enabled
	follow_reference=(presentation_mode==1) if presentation_mode in [0,1] else reference_method
	pan=Vector3.ZERO
	zoom=1.0
	if inspection_camera:
		yaw=.10 if mode in ["oscillator","pendulum"] else .10
		pitch=.12 if mode in ["oscillator","pendulum"] else .55
	update_camera()

func set_presentation(which: int) -> void:
	presentation_mode=clampi(which,0,2)
	if comparison_layers:
		show_ref=presentation_mode!=0
		show_pinn=presentation_mode!=1
		for child in objects.get_children():
			if child.has_meta("rig_group") and child is Node3D:
				child.visible=(presentation_mode==2 or int(child.get_meta("rig_group"))==(4 if presentation_mode==0 else 2))
		if not data.is_empty() and data.has("reference"): show_sample(clampi(sample_index,0,data.reference.size()-1))
	focus_object=false
	follow_reference=presentation_mode==1
	pan=Vector3.ZERO
	zoom=1.0
	update_camera()
