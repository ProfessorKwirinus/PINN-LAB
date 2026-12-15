extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func collect_bounds(root_node:Node3D) -> AABB:
	var nodes:Array[Node]=[root_node]
	var result:=AABB()
	var found:=false
	while not nodes.is_empty():
		var item:Node=nodes.pop_back()
		for ch in item.get_children(): nodes.append(ch)
		if item is MeshInstance3D:
			var m:=item as MeshInstance3D
			var bound:AABB=m.global_transform*m.get_aabb()
			result=result.merge(bound) if found else bound
			found=true
	return result

func run()->void:
	var app:Control=load("res://Main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	assert(app.data.has("contacts"))
	assert(app.data.contacts.pinn[0].object=="backboard")
	assert(app.contact_toggle.button_pressed)
	app.next_impact()
	assert(app.time>=float(app.data.contacts.pinn[0].time))
	assert(not app.playing)
	assert("щит" in app.force_readout.text)
	var checks:=6
	for model in ["projectile","oscillator","pendulum","drag","orbit"]:
		app.choose(model)
		await process_frame
		var w:Node3D=app.world
		var worst:=INF
		for i in range(0,app.data.t.size(),3):
			w.show_sample(i)
			var a:=collect_bounds(w.ref_body)
			var b:=collect_bounds(w.pinn_body)
			if model!="orbit":
				var min_y:=minf(a.position.y,b.position.y)
				worst=minf(worst,min_y)
				assert(min_y>=-.004)
			assert(not a.intersects(b))
			checks+=2
		print(model, " minimum mesh y: ",worst)
	app.choose("wave")
	await process_frame
	for i in range(0,app.data.t.size(),3):
		app.world.show_sample(i)
		for node in app.world.tiles_pinn:
			assert(node.position.y>.5)
			checks+=1
	app.choose("projectile")
	app.contact_toggle.button_pressed=false
	app.load_demo()
	assert(not app.data.has("contacts"))
	assert(not app.contact_toggle.button_pressed)
	checks+=2
	print("GEOMETRY_SMOKE_OK: ",checks," checks")
	quit()
