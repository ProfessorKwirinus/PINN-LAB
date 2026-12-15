extends SceneTree

func _initialize()->void:
	call_deferred("run")

func run()->void:
	var app:Control=load("res://Main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.research.open_center(2)
	await process_frame
	assert(app.research.plate_field.data.resolution==25)
	assert(app.research.plate_field.data.relative_l2<.02)
	app.research.plate_seek.value=.5
	assert(app.research.plate_field.phase==.5)
	app.research.hide()
	for model in app.specs:
		app.choose(model)
		app.research.open_center(1)
		await process_frame
		app.research.show_inverse_demo()
		assert(app.research.inverse_data.model==model)
		assert(app.research.inverse_data.holdout_count==8)
		assert(app.research.inv_plot.series.size()==2)
		app.research.hide()
		assert(app.parameter_sliders.size()==app.field_controls.size())
		var key:String=app.field_controls.keys()[0]
		app.parameter_sliders[key].value=app.specs[model].limits[key][0]
		assert(is_equal_approx(app.field_controls[key].value,app.specs[model].limits[key][0]))
		app.set_camera(4)
		assert(app.world.pitch>1.5)
		app.step_frame(1)
		assert(app.current_sample>0)
	print("RESEARCH_SMOKE_OK: 59 checks")
	quit()
