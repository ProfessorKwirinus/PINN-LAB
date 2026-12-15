extends Node

func wait_idle(lab: Control) -> void:
	var start: int=Time.get_ticks_msec()
	while not lab.pending.is_empty() and Time.get_ticks_msec()-start<120000:
		await get_tree().process_frame
	assert(lab.pending.is_empty())

func _ready() -> void:
	var app=load("res://Main.tscn").instantiate()
	add_child(app)
	await get_tree().process_frame
	await get_tree().process_frame
	var lab=app.scientific_lab
	app.direct_experiment.persist_enabled=false
	app.direct_experiment.records={}
	assert(app.workspace_buttons.direct.get_index()<app.workspace_buttons.archive.get_index())
	lab.open_lab()
	await wait_idle(lab)
	assert(lab.schemas.size()==9)
	for i in range(lab.MODELS.size()):
		lab.selector.select(i); lab.switch_model(i)
		lab.graph_mode.select(3); lab.select_graph(3)
		assert(lab.training_plot.curves.size()==1)
		assert(lab.training_plot.curves[0].x.size()>1)
		assert(lab.training_plot.logarithmic)
	lab.selector.select(0); lab.switch_model(0)
	lab.source_choice.select(1); lab.load_source()
	await wait_idle(lab)
	assert(lab.rows().size()==24)
	assert(not lab.controls.damping.check.button_pressed)
	lab.uncertainty.select(1); lab.uncertainty_value.value=.1; lab.update_uncertainty(); lab.invalidate()
	assert(not lab.coverage_factor.get_parent().visible)
	assert(is_equal_approx(float(lab.graph.curves[0].error[0]),.1))
	lab.uncertainty.select(2); lab.uncertainty_value.value=5; lab.update_uncertainty(); lab.invalidate()
	assert(is_equal_approx(float(lab.graph.curves[0].error[0]),absf(float(lab.rows()[0].back()))*.05))
	lab.uncertainty.select(4); lab.uncertainty_value.value=.02; lab.coverage_factor.value=2; lab.update_uncertainty(); lab.invalidate()
	assert(lab.coverage_factor.get_parent().visible)
	assert(is_equal_approx(float(lab.graph.curves[0].error[0]),.04))
	var original: String=lab.text.text
	lab.selector.select(1); lab.switch_model(1)
	lab.selector.select(0); lab.switch_model(0)
	assert(lab.text.text==original)
	lab.execute()
	await wait_idle(lab)
	assert(not lab.last.is_empty())
	var split: Array=lab.last.holdout.duplicate()
	lab.to_forward()
	assert(lab.mode.selected==1)
	assert(lab.imported_split==split)
	lab.execute()
	await wait_idle(lab)
	assert(lab.last.holdout==split)
	assert(lab.last.mode=="forward")
	lab.mode.select(0); lab.set_mode()
	assert(not lab.controls.damping.check.button_pressed)
	print("PINN_SCIENTIFIC_WORKSPACE_OK")
	get_tree().quit()
