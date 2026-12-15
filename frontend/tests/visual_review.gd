extends Node

var folder: String
var captured: int=0
var failures: int=0

func snap(name: String) -> void:
	await get_tree().process_frame
	await get_tree().create_timer(0.18).timeout
	await RenderingServer.frame_post_draw
	var img: Image=get_tree().root.get_texture().get_image()
	if img==null or img.is_empty():
		failures+=1
		print("CAPTURE_FAILED ",name)
		return
	var path: String=folder.path_join("%03d_%s.png"%[captured+1,name])
	var err: int=img.save_png(path)
	if err!=OK:
		failures+=1
		print("CAPTURE_FAILED ",name," ",err)
		return
	captured+=1
	print("CAPTURE_OK ",name," ",img.get_width(),"x",img.get_height())

func await_inverse(lab: Control) -> void:
	var deadline: int=Time.get_ticks_msec()+120000
	while lab.busy and Time.get_ticks_msec()<deadline:
		await get_tree().create_timer(0.1).timeout
	if lab.busy or not lab.solved:
		failures+=1
		print("LIVE_INVERSE_FAILED ",lab.status.text)
	else:
		print("LIVE_INVERSE_OK ",lab.status.text)

func _ready() -> void:
	get_tree().create_timer(360.0).timeout.connect(func(): print("VISUAL_TEST_TIMEOUT"); get_tree().quit(1))
	folder=OS.get_environment("PINN_QA_CAPTURE")
	if folder.is_empty():
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(folder)
	var original_language: String=Locale.language
	for language in ["uk","en"]:
		Locale.language=language
		TranslationServer.set_locale(language)
		var app=load("res://Main.tscn").instantiate()
		add_child(app)
		await get_tree().process_frame
		await get_tree().process_frame
		var lab=app.inverse_lab
		var evidence=app.evidence_lab
		app.show_workspace("inverse")
		lab.select_case(0)
		await snap(language+"_initial_window")
		get_tree().root.mode=Window.MODE_MAXIMIZED
		await get_tree().create_timer(0.4).timeout
		for i in range(3):
			lab.select_case(i)
			await snap(language+"_inverse_%d_before"%i)
			lab.load_saved(true)
			lab.choose_chart_page(0)
			await snap(language+"_inverse_%d_result"%i)
			if i!=2:
				lab.seek.value=0.34
				lab.toggle_follow()
				await snap(language+"_inverse_%d_follow"%i)
				lab.view_select.select(1); lab.change_view(1)
				lab.scene_world.inspect_follow(true,true)
				await snap(language+"_inverse_%d_follow_physics"%i)
				lab.toggle_follow()
			lab.toggle_analysis_size()
			for j in range(lab.charts.size()):
				if language=="en" and j>2: break
				lab.choose_chart_page(j)
				await snap(language+"_inverse_%d_graph_%02d"%[i,j])
			lab.toggle_analysis_size()
			lab.select_source_mode(1); lab.change_source_mode(1)
			lab.open_measurements()
			await snap(language+"_inverse_%d_input_table"%i)
			lab.measurement_dialog.hide()
			lab.fill_example()
			await snap(language+"_inverse_%d_custom_input"%i)
		if language=="uk":
			lab.select_case(0)
			lab.execute()
			await await_inverse(lab)
			await snap("uk_inverse_live_result")
		for system in range(2):
			evidence.open_center(0)
			evidence.open_measurement_system(system)
			evidence.load_saved()
			for j in range(evidence.graph_pages.size()):
				if language=="en" and j>3: break
				evidence.choose_graph_page(j)
				await snap(language+"_laboratory_%d_page_%02d"%[system,j])
				if j==1:
					var rig=evidence.graph_pages[j]
					rig.seek.value=rig.seek.max_value*0.35
					rig.follow.button_pressed=true
					await snap(language+"_laboratory_%d_follow"%system)
					rig.follow.button_pressed=false
					rig.reset_camera()
		evidence.open_center(1)
		for j in range(evidence.graph_pages.size()):
			evidence.choose_graph_page(j)
			await snap(language+"_stability_%02d"%j)
		evidence.open_center(2)
		for i in [5,8]:
			evidence.selector.select(i); evidence.rebuild_numeric()
			for j in range(evidence.graph_pages.size()):
				if language=="en" and j>2: break
				evidence.choose_graph_page(j)
				await snap(language+"_numerical_%d_page_%02d"%[i,j])
		app.show_workspace("direct")
		for key in ["projectile","oscillator","pendulum","heat","drag","circuit","wave","orbit","plate2d"]:
			app.choose(key)
			await snap(language+"_direct_"+key)
		app.show_methods()
		await snap(language+"_methodology")
		app.report_dialog.hide()
		app.queue_free()
		await get_tree().process_frame
	Locale.language=original_language
	TranslationServer.set_locale(original_language)
	print("PINN_VISUAL_CAPTURE_DONE count=",captured," failures=",failures)
	get_tree().quit(0 if failures==0 else 1)
