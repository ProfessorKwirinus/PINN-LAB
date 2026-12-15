extends Node

func _ready() -> void:
	var app=load("res://Main.tscn").instantiate()
	add_child(app)
	await get_tree().process_frame
	await get_tree().process_frame
	var lab=app.inverse_lab
	for i in range(3):
		lab.select_case(i); lab.load_saved(false)
		assert(not lab.solved and not lab.data.is_empty())
		lab.load_saved(true)
		assert(lab.solved and lab.charts.size()>=5)
		for j in range(lab.charts.size()):
			lab.choose_chart_page(j)
			assert(lab.chart_page==j and lab.charts[j].visible)
			await get_tree().process_frame
		lab.choose_chart_page(0)
		lab.toggle_analysis_size()
		assert(not lab.scene_panel.visible)
		lab.toggle_analysis_size()
		assert(lab.scene_panel.visible)
		if i<2:
			assert(lab.scene_world.presentation_mode==0 and lab.scene_world.camera.cull_mask==5)
			assert(not lab.scene_world.show_ref and lab.scene_world.show_pinn)
			lab.view_select.select(1); lab.change_view(1)
			assert(lab.scene_world.camera.cull_mask==3 and lab.scene_world.show_ref and not lab.scene_world.show_pinn)
			lab.view_select.select(2); lab.change_view(2)
			assert(lab.scene_world.camera.cull_mask==1048575 and lab.scene_world.show_ref and lab.scene_world.show_pinn)
			lab.view_select.select(0); lab.change_view(0)
			for node in lab.scene_world.objects.get_children():
				if node.has_meta("rig_group"): assert(node.visible==(int(node.get_meta("rig_group"))==4))
		if i==0:
			lab.toggle_follow(); assert(lab.scene_world.camera.cull_mask==5)
			lab.toggle_follow(); assert(lab.scene_world.camera.cull_mask==5)
		lab.select_source_mode(1)
		lab.change_source_mode(1)
		lab.fill_example()
		assert(lab.parse_custom_observations().size()>=8)
		await get_tree().process_frame
	lab.select_case(0)
	lab.select_source_mode(1); lab.change_source_mode(1)
	lab.open_measurements()
	assert(lab.measurement_dialog.cells.size()==12)
	lab.measurement_dialog.units[0].select(1)
	assert(absf(lab.measurement_dialog.converted(500,0)-.5)<1e-8)
	lab.measurement_dialog.units[1].select(2)
	assert(absf(lab.measurement_dialog.converted(10,1)-.01)<1e-8)
	lab.measurement_dialog.hide()
	lab.select_source_mode(3); lab.change_source_mode(3)
	assert(lab.data.origin=="codee laboratory" and not lab.solved)
	for i in range(3):
		lab.spring_mode.select(i); lab.load_spring(true)
		assert(lab.solved and lab.charts.size()>=5)
		assert(lab.data.settings.mode==["gap","sparse","tail"][i])
		lab.scene_world.show_sample(100)
		await get_tree().process_frame
	var evidence=app.evidence_lab
	evidence.archive_index_path="user://test_smoke_"+str(Time.get_ticks_usec())+".json"
	evidence.capture_settings()
	evidence.open_center(0)
	assert(evidence.saved_runs.size()>=18 and evidence.last.is_empty())
	assert(evidence.export_btn.disabled)
	assert(not evidence.saved_select.visible and not evidence.load_btn.visible)
	evidence.load_saved()
	for i in range(evidence.graph_pages.size()):
		evidence.choose_graph_page(i)
		assert(evidence.current_page==i and evidence.graph_pages[i].visible)
		await get_tree().process_frame
	evidence.open_measurement_system(1)
	assert(app.workspace_mode=="evidence" and evidence.laboratory_system==1)
	assert(evidence.last.is_empty())
	evidence.load_saved()
	assert(evidence.last.origin=="codee laboratory")
	for i in range(3):
		evidence.selector.select(i); evidence.load_saved()
		assert(evidence.last.settings.mode==["gap","sparse","tail"][i])
		for j in range(evidence.graph_pages.size()):
			evidence.choose_graph_page(j)
			await get_tree().process_frame
	evidence.open_measurement_system(0)
	assert(app.workspace_mode=="evidence" and evidence.last.has("report"))
	evidence.open_center(3)
	assert(evidence.archive_visible.is_empty() and evidence.last.is_empty())
	assert(evidence.export_btn.disabled)
	evidence.open_center(1)
	assert(evidence.last.kind=="local_repeats" and evidence.export_btn.disabled)
	evidence.open_center(2)
	assert(evidence.graph_pages.size()>=5)
	for i in range(evidence.MODELS.size()):
		evidence.selector.select(i); evidence.rebuild_numeric()
		assert(evidence.last.model==evidence.MODELS[i])
		for j in range(evidence.graph_pages.size()):
			evidence.choose_graph_page(j)
			await get_tree().process_frame
	app.show_workspace("direct")
	for key in ["projectile","oscillator","pendulum","heat","drag","circuit","wave","orbit"]:
		app.choose(key)
		await get_tree().process_frame
		assert(not app.data.is_empty())
	app.choose("plate2d")
	await get_tree().process_frame
	assert(app.direct_plate_active and app.direct_plate_panel.visible)
	assert(not app.direct_center.visible and not app.direct_inspector.visible)
	assert(app.plate_nav.button_pressed and not app.research.plate_field.data.is_empty())
	assert(app.research.plate_field.visible and not app.research.plate_loss.visible)
	app.research.plate_view.select(1); app.research.set_plate_view(1)
	assert(app.research.plate_loss.visible and not app.research.plate_field.visible)
	app.research.plate_view.select(0); app.research.set_plate_view(0)
	app.research.plate_seek.value=0.5
	assert(absf(app.research.plate_field.phase-0.5)<0.0001)
	app.choose("oscillator")
	assert(not app.direct_plate_active and app.direct_center.visible and app.direct_inspector.visible)
	assert(not app.plate_nav.button_pressed and app.nav.oscillator.button_pressed)
	lab.open_lab(); lab.select_case(0); lab.load_saved(true)
	lab.toggle_follow(); assert(lab.scene_world.camera.cull_mask==5)
	lab.view_select.select(1); lab.change_view(1); lab.toggle_follow()
	assert(lab.scene_world.camera.cull_mask==3)
	lab.reset_camera(); assert(lab.scene_world.camera.cull_mask==3)
	lab.view_select.select(2); lab.change_view(2); assert(lab.scene_world.camera.cull_mask==1048575)
	print("PINN_SMOKE_OK")
	get_tree().quit()
