extends SceneTree
func _initialize()->void:
	call_deferred("run")
func run()->void:
	var app:Control=load("res://Main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	var inverse=app.inverse_lab
	for i in range(3):
		inverse.case_select.selected=i
		inverse.load_saved()
		assert(not inverse.data.is_empty())
		assert(inverse.plots.get_child_count()>=5)
	var evidence=app.evidence_lab
	evidence.open_center(0)
	assert(evidence.saved_runs.size()>=18)
	assert(evidence.plots.get_child_count()==10)
	evidence.open_center(1)
	assert(evidence.plots.get_child_count()==4)
	for i in range(3):
		evidence.selector.selected=i
		evidence.render_replication(evidence.dataset)
		assert(evidence.plots.get_child_count()==4)
	evidence.open_center(2)
	for i in range(9):
		evidence.selector.selected=i
		evidence.rebuild_numeric()
		assert(evidence.last.model==["projectile","oscillator","pendulum","heat","drag","circuit","wave","orbit","plate2d"][i])
		assert(evidence.plots.get_child_count()==5)
	print("NATIVE_SMOKE_OK: inverse, empirical, replication, numeric")
	quit()
