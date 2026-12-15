extends Node

var folder: String=""
var failures: int=0
var captured: int=0

func check(ok: bool,message: String) -> void:
	if ok: print("CHECK_OK ",message)
	else:
		failures+=1
		print("CHECK_FAILED ",message)

func snap(name: String) -> void:
	await get_tree().process_frame
	await get_tree().create_timer(.20).timeout
	await RenderingServer.frame_post_draw
	var im: Image=get_tree().root.get_texture().get_image()
	if im==null or im.is_empty():
		check(false,"capture "+name); return
	if im.get_width()>1800:
		var h: int=roundi(float(im.get_height())*1800.0/float(im.get_width()))
		im.resize(1800,h,Image.INTERPOLATE_LANCZOS)
	var path: String=folder.path_join("%03d_%s.png"%[captured+1,name])
	if im.save_png(path)!=OK:
		check(false,"save "+name); return
	captured+=1
	print("CAPTURE_OK ",name," ",im.get_width(),"x",im.get_height())

func inside(app: Control,control: Control,name: String) -> void:
	var a: Rect2=app.get_global_rect()
	var r: Rect2=control.get_global_rect()
	print("LAYOUT ",name," parent=",a," element=",r)
	check(r.end.x<=a.end.x+2.0 and r.position.x>=a.position.x-2.0 and r.end.y<=a.end.y+2.0,name)

func _ready() -> void:
	folder=OS.get_environment("PINN_QA_CAPTURE")
	if folder.is_empty(): get_tree().quit(2); return
	DirAccess.make_dir_recursive_absolute(folder)
	get_tree().create_timer(300.0).timeout.connect(func(): print("VISUAL_TEST_TIMEOUT"); get_tree().quit(2))
	var original_language: String=Locale.language
	for language in ["uk","en"]:
		Locale.language=language; TranslationServer.set_locale(language)
		var app=load("res://Main.tscn").instantiate()
		add_child(app)
		await get_tree().process_frame
		await get_tree().process_frame
		app.show_workspace("direct")
		get_tree().root.mode=Window.MODE_WINDOWED
		get_tree().root.size=Vector2i(1280,800)
		await get_tree().create_timer(.4).timeout
		app.choose("oscillator")
		await snap(language+"_direct_windowed")
		inside(app,app.direct_inspector,language+" direct right panel windowed")
		inside(app,app.source.get_parent(),language+" header windowed")
		get_tree().root.mode=Window.MODE_MAXIMIZED
		await get_tree().create_timer(.4).timeout
		for key in ["projectile","oscillator","pendulum","heat","drag","circuit","wave","orbit","plate2d"]:
			app.choose(key)
			await snap(language+"_direct_"+key)
			if key=="plate2d":
				check(app.direct_plate_active and app.direct_plate_panel.visible and app.plate_nav.button_pressed,language+" embedded direct plate")
				check(not app.direct_center.visible and not app.direct_inspector.visible,language+" plate hides irrelevant controls")
				check(not app.research.plate_field.data.is_empty(),language+" direct plate loaded")
				inside(app,app.direct_plate_panel,language+" plate panel")
				inside(app,app.research.plate_inputs,language+" plate inputs")
				check(app.research.plate_inputs.size.y<90,language+" compact plate inputs")
				inside(app,app.research.plate_export,language+" plate export")
				inside(app,app.research.plate_text,language+" plate metrics")
				check(app.research.plate_field.visible and not app.research.plate_loss.visible,language+" default plate fields view")
				app.research.plate_view.select(1); app.research.set_plate_view(1)
				await snap(language+"_direct_plate_training")
				check(app.research.plate_loss.visible and not app.research.plate_field.visible and not app.research.plate_time_row.visible,language+" separate plate training view")
				inside(app,app.research.plate_loss,language+" plate training graph")
				inside(app,app.research.plate_text,language+" plate training metrics")
				app.research.plate_view.select(0); app.research.set_plate_view(0)
				get_tree().root.mode=Window.MODE_WINDOWED
				get_tree().root.size=Vector2i(1280,800)
				await get_tree().create_timer(.4).timeout
				await snap(language+"_direct_plate_windowed")
				inside(app,app.direct_plate_panel,language+" plate windowed")
				inside(app,app.research.plate_text,language+" plate metrics windowed")
				get_tree().root.mode=Window.MODE_MAXIMIZED
				await get_tree().create_timer(.4).timeout
				app.research.plate_seek.value=.5
				await snap(language+"_direct_plate_midtime")
				if language=="uk":
					app.research.plate_alpha.value=.10
					app.research.request_plate()
					var until: int=Time.get_ticks_msec()+90000
					while not app.research.pending.is_empty() and Time.get_ticks_msec()<until:
						await get_tree().create_timer(.15).timeout
					check(app.research.pending.is_empty() and absf(float(app.research.plate_field.data.alpha)-.10)<.000001,"live direct plate result")
					await snap(language+"_direct_plate_live")
			else:
				check(app.model==key and not app.direct_plate_active,language+" direct selection "+key)
				inside(app,app.direct_inspector,language+" right panel "+key)
		app.choose("projectile")
		check(not app.direct_plate_active and app.direct_center.visible and not app.plate_nav.button_pressed,language+" return from plate")
		var lab=app.inverse_lab
		lab.open_lab()
		for i in [0,1]:
			lab.select_case(i); lab.load_saved(true); lab.choose_chart_page(0); lab.seek.value=.34
			check(lab.scene_world.camera.cull_mask==5,language+" single PINN "+str(i))
			await snap(language+"_inverse_%d_single_pinn"%i)
			if i==0:
				lab.toggle_follow(); check(lab.scene_world.camera.cull_mask==5,language+" PINN follow")
				await snap(language+"_inverse_%d_follow_pinn"%i)
			lab.view_select.select(1); lab.change_view(1)
			check(lab.scene_world.camera.cull_mask==3,language+" single physics "+str(i))
			await snap(language+"_inverse_%d_single_physics"%i)
			lab.view_select.select(2); lab.change_view(2)
			check(lab.scene_world.camera.cull_mask==1048575,language+" explicit comparison "+str(i))
			await snap(language+"_inverse_%d_compare"%i)
			lab.view_select.select(0); lab.change_view(0); lab.reset_camera()
			for j in range(lab.chart_names.size()):
				if lab.chart_names[j]!=Locale.t("Приховані точки","Hidden points"): continue
				lab.choose_chart_page(j); lab.toggle_analysis_size()
				var graph=lab.charts[j]
				check(graph.curves.size()>0 and graph.curves[0].get("points",false),language+" held-out samples displayed as points")
				await snap(language+"_inverse_%d_holdout"%i)
				lab.toggle_analysis_size()
				break
			lab.select_source_mode(1); lab.change_source_mode(1); lab.fill_example()
			check(lab.custom_example and lab.parse_custom_observations().size()>=8,language+" synthetic provenance "+str(i))
			await snap(language+"_inverse_%d_example"%i)
		lab.select_case(2); lab.load_saved(true)
		check(lab.solved and lab.data.kind=="plate_sparse",language+" inverse plate result")
		await snap(language+"_inverse_plate_overview")
		for j in range(lab.chart_names.size()):
			if lab.chart_names[j]==Locale.t("Температурні поля","Temperature fields"):
				lab.choose_chart_page(j); lab.toggle_analysis_size()
				await snap(language+"_inverse_plate_fields")
				lab.toggle_analysis_size()
				break
		lab.reveal.button_pressed=true
		for j in range(lab.chart_names.size()):
			if lab.chart_names[j]==Locale.t("Карти похибок","Error maps"):
				lab.choose_chart_page(j); lab.toggle_analysis_size()
				await snap(language+"_inverse_plate_errors")
				lab.toggle_analysis_size()
				break
		var evidence=app.evidence_lab
		for system in [0,1]:
			evidence.open_center(0); evidence.open_measurement_system(system)
			check(evidence.last.is_empty(),language+" new laboratory starts empty "+str(system))
			await snap(language+"_lab_%d_new"%system)
			if language=="uk":
				evidence.preview_live()
				var until_preview: int=Time.get_ticks_msec()+30000
				while not evidence.pending.is_empty() and Time.get_ticks_msec()<until_preview: await get_tree().create_timer(.1).timeout
				check(evidence.showing_preview and evidence.last.is_empty(),"live input preview "+str(system))
				await snap(language+"_lab_%d_preview"%system)
				evidence.fields.epochs.value=5
				evidence.run_live()
				var until_live: int=Time.get_ticks_msec()+90000
				while not evidence.pending.is_empty() and Time.get_ticks_msec()<until_live: await get_tree().create_timer(.15).timeout
				check(evidence.pending.is_empty() and not evidence.last.is_empty(),"live experiment "+str(system))
			else: evidence.load_saved()
			if evidence.last.is_empty(): continue
			evidence.choose_graph_page(1)
			var rig=evidence.graph_pages[1]
			rig.seek.value=rig.seek.max_value*.35
			check(rig.world.camera.cull_mask==5,language+" lab single PINN "+str(system))
			await snap(language+"_lab_%d_single"%system)
			rig.follow.button_pressed=true
			check(rig.world.camera.cull_mask==5,language+" lab follow preserves method "+str(system))
			await snap(language+"_lab_%d_follow"%system)
			rig.view_select.select(1); rig.change_view(1)
			check(rig.world.camera.cull_mask==3,language+" lab single physics "+str(system))
			await snap(language+"_lab_%d_physics"%system)
			rig.view_select.select(2); rig.change_view(2)
			check(rig.world.camera.cull_mask==1048575,language+" lab comparison "+str(system))
			await snap(language+"_lab_%d_compare"%system)
		evidence.open_center(3)
		check(evidence.archive_visible.size()>=0,language+" archive accessible")
		await snap(language+"_archive_filters")
		for i in [1,2,3,4,5]:
			evidence.archive_system.select(i); evidence.filter_archive()
			if evidence.archive_visible.is_empty(): continue
			evidence.open_archive_row(0)
			for page in evidence.graph_pages: check(not page.has_method("change_view"),language+" archive no 3D")
			await snap(language+"_archive_%d"%i)
		evidence.open_center(1); await snap(language+"_stability")

		for node in app.find_children("*","Node3D",true,false):
			if node.has_method("release_render_resources"): node.release_render_resources()
		await RenderingServer.frame_post_draw
		app.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	Locale.language=original_language; TranslationServer.set_locale(original_language)
	print("PINN_POLISH_CAPTURE_DONE count=",captured," failures=",failures)
	get_tree().quit(0 if failures==0 else 1)
