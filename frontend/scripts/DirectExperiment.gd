extends AcceptDialog

const CHART=preload("res://scripts/InversePlot.gd")
const MODES=["none","absolute","relative","resolution","standard"]
var app: Control
var records: Dictionary={}
var persist_enabled: bool=true
var current_key: String=""
var trace: Dictionary={}
var attached: Dictionary={}
var last: Dictionary={}
var revision: int=0
var requested_revision: int=-1
var busy: bool=false
var queued: bool=false
var updating: bool=false
var client: HTTPRequest
var choice: OptionButton
var uncertainty: OptionButton
var amount: SpinBox
var factor: SpinBox
var precision: SpinBox
var source_note: Label
var status_note: Label
var result_note: Label
var group_choice: OptionButton
var graph: Control
var table_view: TextEdit
var view_choice: OptionButton
var export_dialog: FileDialog
var import_dialog: FileDialog
var export_button: Button
var result_groups: Array=[]
var summary: String=""

func l(uk: String,en: String) -> String:
	return Locale.t(uk,en)

func build(owner_app: Control) -> void:
	app=owner_app
	title=l("Прямий експеримент · вимірювання та невизначеність","Forward experiment · observations and uncertainty")
	min_size=Vector2i(860,610)
	get_ok_button().text=l("Закрити","Close")
	var root: VBoxContainer=VBoxContainer.new()
	root.custom_minimum_size=Vector2(820,550)
	root.add_theme_constant_override("separation",8)
	add_child(root)
	var toolbar: HBoxContainer=app.hbox(root,6)
	choice=OptionButton.new(); choice.fit_to_longest_item=false; choice.clip_text=true; choice.size_flags_horizontal=Control.SIZE_EXPAND_FILL; toolbar.add_child(choice)
	choice.item_selected.connect(select_record)
	app.button(toolbar,l("Імпорт CSV","Import CSV"),func(): import_dialog.popup_centered_ratio(.65))
	app.button(toolbar,l("Параметри досліду","Experiment parameters"),apply_parameters)
	app.button(toolbar,l("Від’єднати","Detach"),detach)
	export_button=app.button(toolbar,l("Експорт JSON","Export JSON"),func(): export_dialog.popup_centered_ratio(.65)); export_button.disabled=true
	source_note=app.label(root,"",12,Color("#9bb0cb")); source_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var controls: HBoxContainer=app.hbox(root,8)
	uncertainty=OptionButton.new(); controls.add_child(uncertainty)
	for name in [l("Не задано","Unspecified"),l("Абсолютна Δ","Absolute Δ"),l("Відносна, %","Relative, %"),l("Крок округлення","Resolution"),l("Стандартна u","Standard u")]: uncertainty.add_item(name)
	amount=app.spin(controls,l("Величина","Value"),0,1000000,.01,.00000001)
	factor=app.spin(controls,"k",.1,10,2,.1)
	precision=app.spin(controls,l("Знаків","Digits"),1,8,6,1)
	uncertainty.item_selected.connect(func(_i): settings_changed())
	amount.value_changed.connect(func(_v): settings_changed())
	factor.value_changed.connect(func(_v): settings_changed())
	precision.value_changed.connect(func(_v): graph.display_digits=int(precision.value); render())
	var navigation: HBoxContainer=app.hbox(root,6)
	group_choice=OptionButton.new(); group_choice.fit_to_longest_item=false; group_choice.clip_text=true; group_choice.size_flags_horizontal=Control.SIZE_EXPAND_FILL; navigation.add_child(group_choice)
	group_choice.item_selected.connect(func(_i): render())
	view_choice=OptionButton.new(); navigation.add_child(view_choice)
	for name in [l("Прогноз і виміри","Prediction and observations"),l("Залишки","Residuals"),l("Таблиця","Table")]: view_choice.add_item(name)
	view_choice.item_selected.connect(func(_i): render())
	app.button(navigation,"+",func(): graph.zoom_at(graph.plot_area.get_center(),.7))
	app.button(navigation,"−",func(): graph.zoom_at(graph.plot_area.get_center(),1.4))
	app.button(navigation,l("Скинути масштаб","Reset zoom"),func(): graph.reset_view())
	graph=CHART.new(); graph.size_flags_vertical=Control.SIZE_EXPAND_FILL; graph.custom_minimum_size.y=300; root.add_child(graph)
	table_view=TextEdit.new(); table_view.editable=false; table_view.size_flags_vertical=Control.SIZE_EXPAND_FILL; root.add_child(table_view); table_view.hide()
	result_note=app.label(root,"",13,Color("#dce6f2")); result_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status_note=app.label(root,"",12,Color("#ffbd6c")); status_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	client=HTTPRequest.new(); client.timeout=60; add_child(client); client.request_completed.connect(receive)
	import_dialog=FileDialog.new(); import_dialog.access=FileDialog.ACCESS_FILESYSTEM; import_dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE; import_dialog.filters=PackedStringArray(["*.csv ; CSV"]); add_child(import_dialog); import_dialog.file_selected.connect(import_csv)
	export_dialog=FileDialog.new(); export_dialog.access=FileDialog.ACCESS_FILESYSTEM; export_dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE; export_dialog.current_file="forward_experiment.json"; export_dialog.filters=PackedStringArray(["*.json ; JSON"]); add_child(export_dialog); export_dialog.file_selected.connect(save_json)
	if FileAccess.file_exists("user://forward_experiments_v2.json"):
		var raw: Variant=JSON.parse_string(FileAccess.get_file_as_string("user://forward_experiments_v2.json"))
		if raw is Dictionary: records=raw

func persist() -> void:
	if not persist_enabled: return
	var f=FileAccess.open("user://forward_experiments_v2.json",FileAccess.WRITE)
	if f!=null: f.store_string(JSON.stringify(records))

func remember(v: Dictionary, origin: String) -> void:
	if not v.has("coords") or v.get("observed",[]).is_empty(): return
	var key: String=str(v.model)
	var row: Dictionary={"model":key,"coords":v.coords.duplicate(true),"observed":v.observed.duplicate(true),"holdout":v.get("holdout",[]).duplicate(true),"params":v.get("params",{}).duplicate(true),"uncertainty":v.get("uncertainty",{"mode":"none"}).duplicate(true),"origin":origin,"date":Time.get_datetime_string_from_system()}
	if row.holdout.size()!=row.observed.size(): row.holdout=[]; row.holdout.resize(row.observed.size()); row.holdout.fill(false)
	var history: Array=records.get(key,[])
	for i in range(history.size()-1,-1,-1):
		if history[i].coords==row.coords and history[i].observed==row.observed and history[i].params==row.params and history[i].uncertainty==row.uncertainty: history.remove_at(i)
	history.push_front(row)
	if history.size()>15: history.resize(15)
	records[key]=history; persist()

func use_latest(key: String) -> void:
	if records.get(key,[]).is_empty(): return
	if current_key!=key: set_trace(key,{})
	attached=records[key][0].duplicate(true); rebuild_choices(); load_settings(); refresh()

func set_trace(key: String,value: Dictionary) -> void:
	if current_key==key and trace==value: return
	if current_key!=key:
		current_key=key; attached={}; last={}; trace={}; result_groups=[]; group_choice.clear(); rebuild_choices()
	trace=value
	refresh()

func invalidate_trace() -> void:
	trace={}; refresh()

func apply_parameters() -> void:
	if attached.is_empty() or attached.params.is_empty():
		status_note.text=l("Цей запис не містить оцінених параметрів.","This record contains no identified parameters."); return
	app.open_forward_params(current_key,attached.params)

func rebuild_choices() -> void:
	updating=true; choice.clear(); choice.add_item(l("Без підключеного експерименту","No attached experiment"))
	var items: Array=records.get(current_key,[])
	for item in items: choice.add_item(str(item.date)+" · "+str(item.origin)+" · n="+str(item.observed.size()))
	choice.select(0)
	if not attached.is_empty():
		for i in range(items.size()):
			if items[i].date==attached.date and items[i].coords==attached.coords: choice.select(i+1); break
	updating=false

func select_record(i: int) -> void:
	if updating: return
	if i==0: detach(); return
	attached=records[current_key][i-1].duplicate(true); load_settings(); refresh()

func detach() -> void:
	attached={}; rebuild_choices(); refresh()

func load_settings() -> void:
	updating=true
	var u: Dictionary=attached.get("uncertainty",{})
	uncertainty.select(maxi(0,MODES.find(str(u.get("mode","none")))))
	amount.value=float(u.get("value",.01)); factor.value=float(u.get("k",2))
	updating=false

func settings_changed() -> void:
	if updating: return
	amount.editable=uncertainty.selected!=0; factor.editable=uncertainty.selected==4
	amount.get_parent().visible=uncertainty.selected!=0; factor.get_parent().visible=uncertainty.selected==4
	refresh()

func current_uncertainty() -> Dictionary:
	return {"mode":MODES[uncertainty.selected],"value":amount.value,"k":factor.value}

func refresh() -> void:
	revision+=1; last={}; summary=""; export_button.disabled=true
	amount.editable=uncertainty.selected!=0; factor.editable=uncertainty.selected==4
	amount.get_parent().visible=uncertainty.selected!=0; factor.get_parent().visible=uncertainty.selected==4
	if attached.is_empty():
		source_note.text=l("Підключіть завершену обернену задачу або власний CSV.","Attach a completed inverse experiment or your own CSV."); status_note.text=""; result_note.text=""; render(); app.replay_updated(); return
	source_note.text=str(attached.origin)+" · n="+str(attached.observed.size())+" · "+l("Параметри ідентифікації: ","Identified parameters: ")+str(attached.params)
	if trace.is_empty(): status_note.text=l("Спочатку виконайте прямий прогноз.","Run the forward prediction first."); render(); app.replay_updated(); return
	if busy: queued=true; render(); app.replay_updated(); return
	requested_revision=revision; busy=true; queued=false
	status_note.text=l("Перевірка поточного прогнозу…","Checking current prediction…")
	render()
	var payload: Dictionary={"model":current_key,"trace":{"t":trace.t,"pinn":trace.pinn},"experiment":attached,"uncertainty":current_uncertainty()}
	var err: int=client.request(app.API+"/scientific/replay",PackedStringArray(["Content-Type: application/json"]),HTTPClient.METHOD_POST,JSON.stringify(payload))
	if err!=OK: busy=false; status_note.text=l("Не вдалося підключити ядро.","Could not contact solver.")
	app.replay_updated()

func receive(_result: int,code: int,_headers: PackedStringArray,body: PackedByteArray) -> void:
	busy=false
	if requested_revision!=revision:
		if queued: refresh()
		return
	var parsed: Variant=JSON.parse_string(body.get_string_from_utf8())
	if code!=200 or not parsed is Dictionary:
		status_note.text=str(parsed.get("detail","HTTP "+str(code))) if parsed is Dictionary else "HTTP "+str(code); render(); app.replay_updated(); return
	last=parsed; last["experiment"]=attached.duplicate(true); last["simulation_params"]=app.current_forward_parameters(); last["contacts"]=trace.has("contacts")
	result_groups=last.groups.keys(); group_choice.clear()
	for key in result_groups: group_choice.add_item(group_label(str(key)))
	group_choice.select(0)
	status_note.text=l("Інтерполяція за часом без екстраполяції. Початковий поділ вибірки збережено; Δ — допуск вимірювання.","Time interpolation without extrapolation. Original partition preserved; Δ is the measurement limit.")
	if current_key=="plate": status_note.text+=l(" Простір: білінійна інтерполяція."," Space: bilinear interpolation.")
	if trace.has("contacts"): status_note.text+=l(" Біля удару інтерполяція швидкості може бути неточною."," Velocity interpolation near impact may be inaccurate.")
	export_button.disabled=false; render(); app.replay_updated()

func group_label(key: String) -> String:
	if current_key=="plate": return "(x/L, y/L) = "+key
	if current_key in ["heat","wave"]: return "x/L = %.4f"%(float(key)/64.0)
	var labels: Array=trace.get("labels",[])
	return Locale.channel(str(labels[int(key)])) if int(key)<labels.size() else l("Канал ","Channel ")+key

func fmt(v: Variant) -> String:
	if v==null: return "—"
	return ("%."+str(int(precision.value))+"f")%float(v)

func render() -> void:
	graph.display_digits=int(precision.value)
	graph.visible=view_choice.selected!=2; table_view.visible=view_choice.selected==2
	if last.is_empty() or result_groups.is_empty():
		var curves: Array=[]
		var axis: String=""
		if not trace.is_empty():
			var ys: Array=[]
			if current_key=="plate":
				for frame in trace.pinn:
					var mid: int=int(frame.size()/2.0); ys.append(frame[mid][mid])
				axis="T (°C) · x/L=y/L≈0.5"
			else:
				var ch: int=app.direct_channel_index()
				for frame in trace.pinn: ys.append(frame[ch])
				axis=group_label(str(ch))
			curves.append({"name":"PINN","x":trace.t,"y":ys,"color":8})
		graph.configure(l("Прогноз PINN","PINN prediction"),"t",axis,curves); table_view.text=""; result_note.text=""; return
	var key: String=str(result_groups[maxi(0,group_choice.selected)])
	var group: Dictionary=last.groups[key]
	var lines: Array=[]; var residual_lines: Array=[]
	var name: String=group_label(key)
	lines.append({"name":"PINN","x":last.t,"y":group.trace,"color":8})
	var table: PackedStringArray=["t | measurement | PINN | Δ | residual | partition"]
	for held in [false,true]:
		var xs: Array=[]; var ys: Array=[]; var errors: Array=[]; var inside: Array=[]; var residuals: Array=[]; var predicted_x: Array=[]; var predicted_y: Array=[]
		for i in group.indices:
			if bool(last.holdout[i])!=held: continue
			xs.append(last.coords[i][0]); ys.append(last.observed[i]); errors.append(null if last.interval==null else last.interval[i]); inside.append(last.inside[i]); residuals.append(last.residual[i])
			if last.predicted[i]!=null: predicted_x.append(last.coords[i][0]); predicted_y.append(last.predicted[i])
			table.append(fmt(last.coords[i][0])+" | "+fmt(last.observed[i])+" | "+fmt(last.predicted[i])+" | "+fmt(errors.back())+" | "+fmt(last.residual[i])+" | "+("holdout" if held else "fit"))
		if xs.is_empty(): continue
		var legend: String=l("Контрольні виміри","Held-out measurements") if held else l("Виміри","Observations")
		lines.append({"name":legend,"x":xs,"y":ys,"error":errors,"inside":inside,"points":true,"color":5 if held else 6})
		residual_lines.append({"name":legend,"x":xs,"y":residuals,"inside":inside,"points":true,"color":5 if held else 6})
		if last.interval!=null:
			var lower: Array=[]
			for e in errors: lower.append(-float(e))
			residual_lines.append({"name":"+Δ","x":xs,"y":errors,"points":true,"color":4}); residual_lines.append({"name":"−Δ","x":xs,"y":lower,"points":true,"color":4})
	if view_choice.selected==1:
		residual_lines.append({"name":"0","x":[last.t[0],last.t[-1]],"y":[0,0],"color":4}); graph.configure(l("Залишки PINN − вимір","Residuals PINN − observation"),"t",name,residual_lines)
	else: graph.configure(l("Прямий прогноз · спостереження ± Δ","Forward prediction · observations ± Δ"),"t",name,lines)
	table_view.text="\n".join(table)
	var m: Dictionary=group.metrics.all; var h: Dictionary=group.metrics.holdout
	summary=l("RMSE ","RMSE ")+fmt(m.rmse)+" · MAE "+fmt(m.mae)+" · bias "+fmt(m.bias)+" · "+l("У межах: ","Within: ")+("—" if m.coverage==null else "%.1f%%"%(100*float(m.coverage)))+" · "+l("Поза часом: ","Outside time: ")+str(group.excluded)
	result_note.text=summary+"\n"+l("Контрольна вибірка: n=","Held-out: n=")+str(int(h.n))+" · RMSE "+fmt(h.rmse)+" · "+l("У межах: ","Within: ")+("—" if h.coverage==null else "%.1f%%"%(100*float(h.coverage)))
	if last.groups.size()>1 and uncertainty.selected in [1,3,4]: result_note.text+="\n"+l("Одна абсолютна величина Δ застосовується в одиницях кожного каналу; за різних приладів перевіряйте канали окремо.","One absolute Δ applies in each channel’s units; validate channels separately for different instruments.")
	if m.outside!=null and int(m.outside)>0: result_note.text+="\n"+l("Вихід за допуск: перевірте модель, параметри, одиниці та невизначеність приладу.","Outside interval: examine model, parameters, units and instrument uncertainty.")

func open_for_model() -> void:
	app.sync_forward_experiment(); rebuild_choices(); render(); popup_centered_ratio(.9)

func import_csv(path: String) -> void:
	var f=FileAccess.open(path,FileAccess.READ)
	if f==null or f.get_length()>10000000: status_note.text=l("CSV недоступний або завеликий.","CSV unavailable or too large."); return
	var header: PackedStringArray=f.get_csv_line()
	var n: int=4 if current_key=="plate" else 2
	if current_key!="plate" and header.size()==3: n=3
	if header.size()!=n: status_note.text=l("Формат: t,value або t,channel,value; пластина t,x,y,T.","Format: t,value or t,channel,value; plate t,x,y,T."); return
	var coords: Array=[]; var ys: Array=[]
	while not f.eof_reached():
		var row: PackedStringArray=f.get_csv_line()
		if row.size()==1 and row[0].strip_edges().is_empty(): continue
		if row.size()!=n: status_note.text=l("Некоректний рядок CSV.","Invalid CSV row."); return
		var a: Array=[]
		for token in row:
			if not token.strip_edges().is_valid_float() or not is_finite(float(token)): status_note.text=l("Потрібні скінченні числа.","Finite numbers required."); return
			a.append(float(token))
		ys.append(a.pop_back())
		if n==2: a.append(app.direct_channel_index())
		coords.append(a)
		if ys.size()>100000: status_note.text=l("Ліміт 100 000 точок.","100,000-point limit."); return
	if ys.is_empty(): status_note.text=l("Немає вимірювань.","No observations."); return
	remember({"model":current_key,"coords":coords,"observed":ys,"params":{},"uncertainty":current_uncertainty()},path.get_file()); use_latest(current_key)

func save_json(path: String) -> void:
	if last.is_empty(): return
	var f=FileAccess.open(path,FileAccess.WRITE)
	if f!=null: f.store_string(JSON.stringify(last,"\t")); status_note.text=l("Збережено: ","Saved: ")+path
