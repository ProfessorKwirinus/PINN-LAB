extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app: Control=load("res://Main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	var check_count:=0
	for key in app.specs:
		app.choose(key)
		await process_frame
		assert(app.data.model==key)
		assert(app.compare_values[0].text!="—")
		assert(app.compare_values[1].text!="—")
		assert(not app.force_readout.text.is_empty())
		app.seek.value=.5
		app.refresh_sample(true)
		assert(app.current_sample>0)
		app.forces_toggle.button_pressed=true
		assert(app.world.show_vectors)
		app.focus_toggle.button_pressed=true
		assert(app.world.focus_object)
		app.forces_toggle.button_pressed=false
		app.focus_toggle.button_pressed=false
		check_count+=7
	app.choose("projectile")
	await process_frame
	var file:=FileAccess.open("user://studio_smoke_measurement.csv",FileAccess.WRITE)
	file.store_string("t,value\n0,1\n1,3\n")
	file.close()
	app.load_measurements("user://studio_smoke_measurement.csv")
	assert(app.measurement_card.visible)
	assert(app.measured.size()==2)
	assert(app.compare_values[3].text=="1.0000")
	app.channel_selector.select(0)
	app.choose("heat")
	assert(app.measured.is_empty())
	assert(not app.measurement_card.visible)
	check_count+=5
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://studio_smoke_measurement.csv"))
	print("STUDIO_SMOKE_OK: ",check_count," checks")
	quit()
