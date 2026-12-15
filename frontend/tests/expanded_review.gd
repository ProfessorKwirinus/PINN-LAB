extends Node

func check(ok: bool, message: String) -> bool:
	if not ok:
		push_error(message)
		get_tree().quit(1)
	return ok

func _ready() -> void:
	var app=load("res://Main.tscn").instantiate()
	add_child(app)
	await get_tree().process_frame
	await get_tree().process_frame
	var lab=app.inverse_lab
	app.evidence_lab.archive_index_path="user://test_expanded_"+str(Time.get_unix_time_from_system()).replace(".","_")+".json"
	if not check(lab.nav.size()==9,"Expected nine inverse systems"): return
	for i in range(9):
		lab.select_case(i); lab.load_saved(false)
		lab.preview_input()
		var end: int=Time.get_ticks_msec()+120000
		while lab.busy and Time.get_ticks_msec()<end: await get_tree().create_timer(.08).timeout
		if not check(not lab.busy and not lab.solved and not lab.data.is_empty(),"Preview failed: "+str(i)): return
		lab.execute()
		end=Time.get_ticks_msec()+600000
		while lab.busy and Time.get_ticks_msec()<end: await get_tree().create_timer(.08).timeout
		if not check(not lab.busy and lab.solved and lab.charts.size()>=5,"Live inverse failed: "+str(i)): return
		for j in range(lab.charts.size()):
			lab.choose_chart_page(j)
			await get_tree().process_frame
			if not check(lab.chart_page==j,"Chart page failed: "+str(i)+":"+str(j)): return
		if i!=2:
			for mode in [1,2,0]:
				lab.view_select.select(mode); lab.change_view(mode)
				lab.scrub(.5)
				await get_tree().process_frame
		print("EXPANDED_CASE_OK ",i," charts=",lab.charts.size())
	app.evidence_lab.open_center(3)
	if not check(app.evidence_lab.archive_visible.size()==9,"Expected nine actual runs in session archive"): return
	app.evidence_lab.open_archive_row(0)
	if not check(not app.evidence_lab.last.is_empty(),"Cannot open new archive result"): return
	print("PINN_EXPANDED_OK")
	get_tree().quit(0)
