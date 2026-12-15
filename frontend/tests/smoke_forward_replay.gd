extends Node

func _ready() -> void:
	var app=load("res://Main.tscn").instantiate()
	add_child(app)
	await get_tree().process_frame
	await get_tree().process_frame
	var panel=app.direct_experiment
	panel.persist_enabled=false
	panel.records={}
	app.show_workspace("direct")
	assert(not app.reference_visible)
	for key in ["projectile","oscillator","pendulum","drag","heat","wave","circuit","orbit","plate"]:
		app.choose("plate2d" if key=="plate" else key)
		await get_tree().process_frame
		app.sync_forward_experiment()
		var d: Dictionary=panel.trace
		assert(not d.is_empty())
		var ch: int=app.direct_channel_index() if key!="plate" else 0
		var i: int=int(d.t.size()/2.0)
		var j: int=int(d.pinn[i].size()/2.0)
		var coords: Array=[[d.t[0],ch],[d.t[i],ch]] if key!="plate" else [[d.t[0],.5,.5],[d.t[i],.5,.5]]
		var y: Array=[d.pinn[0][ch],d.pinn[i][ch]] if key!="plate" else [d.pinn[0][j][j],d.pinn[i][j][j]]
		panel.remember({"model":key,"coords":coords,"observed":y,"holdout":[false,true],"params":app.current_forward_parameters(),"uncertainty":{"mode":"absolute","value":.01}},"native smoke")
		panel.use_latest(key)
		var start: int=Time.get_ticks_msec()
		while panel.last.is_empty() and Time.get_ticks_msec()-start<15000:
			await get_tree().process_frame
		assert(not panel.last.is_empty())
		assert(panel.last.holdout==[false,true])
		assert(panel.last.inside==[true,true])
		assert(panel.last.excluded==0)
		panel.invalidate_trace()
		assert(panel.last.is_empty())
		panel.detach()
		print("FORWARD_REPLAY_OK "+key)
	print("PINN_FORWARD_REPLAY_OK")
	get_tree().quit()
