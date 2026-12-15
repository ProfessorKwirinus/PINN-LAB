extends Control

const API="http://127.0.0.1:8771/scientific/"
const CHART=preload("res://scripts/InversePlot.gd")
const MODELS=["oscillator","heat","plate","projectile","pendulum","drag","circuit","wave","orbit"]
var app: Control
var schemas: Dictionary={}
var selector: OptionButton
var channel: OptionButton
var mode: OptionButton
var uncertainty: OptionButton
var uncertainty_value: SpinBox
var coverage_factor: SpinBox
var precision: SpinBox
var holdout_fraction: SpinBox
var starts: SpinBox
var max_eval: SpinBox
var seed_value: SpinBox
var noise: SpinBox
var sample_count: SpinBox
var settings: VBoxContainer
var parameter_rows: VBoxContainer
var controls: Dictionary={}
var text: TextEdit
var format_note: Label
var status: Label
var result_label: Label
var equation: Label
var graph: Control
var residual: Control
var table_text: TextEdit
var run_button: Button
var example_button: Button
var transfer_button: Button
var forward_button: Button
var export_button: Button
var client: HTTPRequest
var pending: String=""
var last: Dictionary={}
var source_name: String="user supplied"
var reference_params: Dictionary={}
var ignore_changes: bool=false
var graph_mode: OptionButton
var export_dialog: FileDialog
var import_dialog: FileDialog
var source_note: Label
var uncertainty_caption: Label
var parameter_note: Label
var training_plot: Control
var graph_channel: OptionButton
var graph_channels: Array=[]
var pending_state: Dictionary={}
var revision: int=0
var request_revision: int=0
var form_scroll: ScrollContainer
var imported_split: Array=[]
var imported_text: String=""
var source_choice: OptionButton
var source_help: Label
var training_info: Label
var model_drafts: Dictionary={}
var active_model: int=0
var inverse_known: Dictionary={}
var amount_label: Label
var training_button: Button
var unknown_button: Button
var optimization_box: VBoxContainer
var generator_box: VBoxContainer
var result_scroll: ScrollContainer
var source_records: Array=[]
var preview_error: String=""

func l(uk: String,en: String) -> String:
	return Locale.t(uk,en)

func build(owner_app: Control) -> void:
	app=owner_app
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	var layout=app.hbox(self,12)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var left=app.panel(layout,360)
	var scroll=ScrollContainer.new(); scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED; left.add_child(scroll); form_scroll=scroll
	var form=app.vbox(scroll,9); form.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	app.section(form,l("ФІЗИЧНА МОДЕЛЬ","PHYSICAL MODEL"))
	selector=OptionButton.new(); form.add_child(selector)
	for key in MODELS: selector.add_item(Locale.model_name("plate2d" if key=="plate" else key))
	selector.item_selected.connect(switch_model)
	mode=OptionButton.new(); form.add_child(mode)
	mode.add_item(l("Обернена · відновити параметри","Inverse · identify parameters")); mode.add_item(l("Пряма · задані параметри","Forward · specified parameters"))
	mode.item_selected.connect(func(_i): set_mode())
	equation=app.label(form,"",14,Color("#45d8c7")); equation.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parameter_note=app.label(form,"",12,Color("#9bb0cb")); parameter_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parameter_rows=app.vbox(form,4)
	unknown_button=app.button(form,l("Усі параметри невідомі · час із даних","All parameters unknown · time from data"),mark_unknown)
	app.section(form,l("ВИМІРЮВАНА ВЕЛИЧИНА","OBSERVABLE"))
	channel=OptionButton.new(); channel.fit_to_longest_item=false; channel.clip_text=true; form.add_child(channel)
	channel.item_selected.connect(func(_i): update_format(); invalidate())
	app.split_line(form)
	app.section(form,l("НЕВИЗНАЧЕНІСТЬ ВИМІРЮВАННЯ","MEASUREMENT UNCERTAINTY"))
	uncertainty=OptionButton.new(); form.add_child(uncertainty)
	for title in [l("Не задана","Not specified"),l("Абсолютна межа ±Δ","Absolute limit ±Δ"),l("Відносна межа ±%","Relative limit ±%"),l("Ціна поділки / крок округлення","Resolution / rounding step"),l("Стандартна невизначеність u","Standard uncertainty u")]: uncertainty.add_item(title)
	uncertainty.item_selected.connect(func(_i): update_uncertainty(); invalidate())
	uncertainty_value=app.spin(form,l("Величина","Magnitude"),0,1000000,.01,.00000001)
	amount_label=uncertainty_value.get_parent().get_child(0)
	coverage_factor=app.spin(form,l("Коефіцієнт охоплення k","Coverage factor k"),.1,5,2,.1)
	uncertainty_caption=app.label(form,"",12,Color("#9bb0cb")); uncertainty_caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	precision=app.spin(form,l("Цифр після коми (відображення)","Display decimal places"),1,8,6,1)
	app.button(form,l("Округлити введені значення явно","Explicitly round entered values"),round_values)
	precision.value_changed.connect(func(_v):
		for plot in [graph,residual,training_plot]:
			plot.display_digits=int(precision.value); plot.queue_redraw()
		if not ignore_changes and not last.is_empty(): render(last)
		elif not ignore_changes and not schemas.is_empty(): invalidate()
	)
	for f in [uncertainty_value,coverage_factor]: f.value_changed.connect(func(_v): invalidate())
	app.split_line(form)
	optimization_box=app.vbox(form,6)
	app.section(optimization_box,l("НАЛАШТУВАННЯ ОПТИМІЗАЦІЇ","OPTIMIZATION SETTINGS"))
	holdout_fraction=app.spin(optimization_box,l("Контрольні часові точки, %","Held-out time points, %"),5,50,25,5)
	starts=app.spin(optimization_box,l("Початкових наближень","Initial guesses"),1,8,3,1)
	max_eval=app.spin(optimization_box,l("Ліміт ітерацій на старт","Evaluations per start"),10,200,70,10)
	seed_value=app.spin(form,l("Початкове число ГВЧ","Random seed"),0,2147483647,2026,1)
	holdout_fraction.value_changed.connect(func(_v):
		if not ignore_changes: imported_split=[]; imported_text=""
	)
	app.button(optimization_box,l("Створити новий поділ","Create new partition"),func(): imported_split=[]; imported_text=""; invalidate())
	for f in [holdout_fraction,starts,max_eval,seed_value]: f.value_changed.connect(func(_v): invalidate())
	app.split_line(form)
	generator_box=app.vbox(form,6)
	app.section(generator_box,l("СИНТЕТИЧНИЙ КОНТРОЛЬ","SYNTHETIC CONTROL"))
	sample_count=app.spin(generator_box,l("Кількість часових точок","Time samples"),8,128,24,1)
	noise=app.spin(generator_box,l("Шум генератора, %","Generator noise, %"),0,20,1,.1)
	example_button=app.button(generator_box,l("Сформувати контрольні дані","Generate control data"),generate)
	var center=app.vbox(layout,8); center.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var toolbar=app.hbox(center,6)
	app.label(toolbar,l("Вимірювання → PINN → пряма перевірка","Measurements → PINN → forward verification"),21).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	app.button(toolbar,l("Імпорт CSV","Import CSV"),func(): import_dialog.popup_centered_ratio(.65))
	export_button=app.button(toolbar,l("Експорт JSON","Export JSON"),func(): export_dialog.popup_centered_ratio(.65)); export_button.disabled=true
	var source_row=app.hbox(center,6)
	source_choice=OptionButton.new(); source_choice.size_flags_horizontal=Control.SIZE_EXPAND_FILL; source_choice.fit_to_longest_item=false; source_choice.clip_text=true; source_row.add_child(source_choice)
	source_choice.item_selected.connect(func(_i): update_source_help())
	app.button(source_row,l("Завантажити","Load"),load_source)
	app.button(source_row,l("Таблиця","Table"),open_table)
	app.button(source_row,l("Обернений 3D","Inverse 3D"),open_rig).tooltip_text=l("Окрема 3D-постановка. Дані поточного експерименту залишаються в цій формі. Після розрахунку використайте «Прямий 3D · цей дослід».","Separate 3D setup. Current experiment data stay here. After solving, use Forward 3D · this experiment.")
	source_help=app.label(center,"",12,Color("#9bb0cb")); source_help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	format_note=app.label(center,"",12,Color("#9bb0cb")); format_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	text=TextEdit.new(); text.custom_minimum_size.y=115; text.placeholder_text="0.00,1.50\n0.25,1.31\n0.50,0.80"; center.add_child(text)
	text.text_changed.connect(func():
		if not ignore_changes:
			imported_split=[]; imported_text=""
			source_name="synthetic control | edited" if source_name.begins_with("synthetic control") else "user supplied"; reference_params={}; invalidate()
	)
	source_note=app.label(center,l("Джерело: власні дані","Source: user-supplied data"),12,Color("#9bb0cb"))
	var actions=app.hbox(center,6)
	run_button=app.button(actions,l("Обчислити PINN","Run PINN"),execute,true)
	forward_button=app.button(actions,l("Пряма форма","Forward form"),to_forward); forward_button.disabled=true
	transfer_button=app.button(actions,l("Прямий 3D · цей дослід","Forward 3D · this experiment"),transfer); transfer_button.disabled=true
	status=app.label(center,"",13,Color("#ffbd6c")); status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	graph_mode=OptionButton.new(); center.add_child(graph_mode)
	graph_mode.add_item(l("Пряма перевірка · вимірювання ± похибка","Forward verification · measurements ± error")); graph_mode.add_item(l("Залишки прогнозу","Prediction residuals")); graph_mode.add_item(l("Таблиця результатів","Result table")); graph_mode.add_item(l("Навчена модель · історія збіжності","Trained model · convergence history"))
	graph_mode.item_selected.connect(select_graph)
	graph_channel=OptionButton.new(); center.add_child(graph_channel); graph_channel.hide()
	graph_channel.item_selected.connect(func(_i):
		if not last.is_empty(): render(last)
	)
	var chart_tools=app.hbox(center,6)
	app.button(chart_tools,"+",func(): zoom_graph(.7))
	app.button(chart_tools,"−",func(): zoom_graph(1.4))
	app.button(chart_tools,l("Скинути масштаб","Reset zoom"),func(): reset_graph())
	app.label(chart_tools,l("Колесо · масштаб; перетягування · панорама","Wheel · zoom; drag · pan"),12,Color("#9bb0cb"))
	training_button=app.button(chart_tools,l("Навчання / верифікація","Training / verification"),open_training); training_button.hide()
	training_info=app.label(center,"",12,Color("#9bb0cb")); training_info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; training_info.hide()
	graph=CHART.new(); graph.custom_minimum_size.y=225; graph.size_flags_vertical=Control.SIZE_EXPAND_FILL; center.add_child(graph)
	residual=CHART.new(); residual.custom_minimum_size.y=225; residual.size_flags_vertical=Control.SIZE_EXPAND_FILL; center.add_child(residual); residual.hide()
	table_text=TextEdit.new(); table_text.editable=false; table_text.size_flags_vertical=Control.SIZE_EXPAND_FILL; center.add_child(table_text); table_text.hide()
	training_plot=CHART.new(); training_plot.custom_minimum_size.y=225; training_plot.size_flags_vertical=Control.SIZE_EXPAND_FILL; center.add_child(training_plot); training_plot.hide()
	result_scroll=ScrollContainer.new(); result_scroll.custom_minimum_size.y=110; result_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED; center.add_child(result_scroll); result_scroll.hide()
	result_label=app.label(result_scroll,"",13,Color("#edf4fc")); result_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL; result_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	client=HTTPRequest.new(); client.timeout=600; add_child(client); client.request_completed.connect(receive)
	import_dialog=FileDialog.new(); import_dialog.access=FileDialog.ACCESS_FILESYSTEM; import_dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE; import_dialog.filters=PackedStringArray(["*.csv ; CSV","*.txt ; TXT"]); add_child(import_dialog)
	import_dialog.file_selected.connect(import_csv)
	export_dialog=FileDialog.new(); export_dialog.access=FileDialog.ACCESS_FILESYSTEM; export_dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE; export_dialog.filters=PackedStringArray(["*.json ; JSON"]); export_dialog.current_file="pinn_experiment.json"; add_child(export_dialog)
	export_dialog.file_selected.connect(save_json)
	update_uncertainty()

func open_lab() -> void:
	app.show_workspace("scientific")
	if schemas.is_empty() and pending.is_empty(): submit("models",{})
	elif not schemas.is_empty() and pending.is_empty():
		pending_state=capture_state(); submit("models",{})

func key() -> String:
	return MODELS[selector.selected]

func rebuild() -> void:
	if schemas.is_empty(): return
	ignore_changes=true
	active_model=selector.selected
	inverse_known={}
	for child in parameter_rows.get_children(): parameter_rows.remove_child(child); child.queue_free()
	controls.clear()
	var spec: Dictionary=schemas[key()]
	equation.text=str(spec.equation)
	for param in spec.defaults:
		var item=app.vbox(parameter_rows,1)
		var check=CheckBox.new(); check.text=parameter_caption(str(param)); check.button_pressed=param=="duration" or param!=str(default_unknown()); item.add_child(check)
		var limits: Array=spec.limits[param]
		var field=app.spin(item,str(limits[0])+" — "+str(limits[1]),limits[0],limits[1],spec.defaults[param],.00000001)
		field.editable=check.button_pressed
		controls[param]={"check":check,"field":field}
		check.toggled.connect(func(v): field.editable=v; invalidate())
		field.value_changed.connect(func(_v): invalidate())
	channel.clear()
	for name in spec.channels: channel.add_item(Locale.channel(str(name)))
	channel.select(int(spec.default_channel))
	text.text=""; source_name="user supplied"; reference_params={}; imported_split=[]; imported_text=""
	ignore_changes=false
	set_mode(); update_format(); refresh_sources(); invalidate()

func default_unknown() -> String:
	return ["damping","diffusivity","alpha","gravity","length","drag","resistance","wave_speed","mu"][selector.selected]

func set_mode() -> void:
	if schemas.is_empty(): return
	unknown_button.visible=mode.selected==0; optimization_box.visible=mode.selected==0
	for param in controls:
		var item: Dictionary=controls[param]
		item.check.disabled=mode.selected==1
		if mode.selected==1 and not ignore_changes: inverse_known[param]=item.check.button_pressed
		if mode.selected==0 and inverse_known.has(param): item.check.set_pressed_no_signal(bool(inverse_known[param]))
		if mode.selected==1: item.check.set_pressed_no_signal(true)
		item.field.editable=item.check.button_pressed
	parameter_note.text=l("Позначені — відомі. Непозначені — оцінюються; тривалість визначає горизонт.","Checked = known; unchecked = estimated. Duration is the time horizon.") if mode.selected==0 else l("Всі параметри задаються явно.","All parameters are specified explicitly.")
	invalidate()

func mark_unknown() -> void:
	if mode.selected!=0: return
	for param in controls:
		controls[param].check.button_pressed=false
	invalidate()

func update_format() -> void:
	format_note.text=l("t, x/L, y/L, T · нормовані координати [0;1], температура °C","t, x/L, y/L, T · normalized coordinates [0,1], temperature °C") if key()=="plate" else l("CSV: t, значення або t, індекс каналу (0…N), значення. Час від початку моделі; одиниці вибраного каналу.","CSV: t,value or t,channel index (0…N),value. Time from model start; units of selected channel.")
	if key()!="plate": format_note.text+="\n"+l("Вибраний канал: ","Selected channel: ")+channel.get_item_text(channel.selected)+l(" · для 3-колонкового CSV канал визначає сам рядок."," · for 3-column CSV the row selects its own channel.")

func update_uncertainty() -> void:
	uncertainty_value.editable=uncertainty.selected!=0
	coverage_factor.editable=uncertainty.selected==4
	coverage_factor.get_parent().visible=uncertainty.selected==4
	uncertainty_value.get_parent().visible=uncertainty.selected!=0
	amount_label.text=[l("Не задана","Not specified"),l("Межа Δ (од. виміру)","Limit Δ (measurement units)"),l("Відносна межа, %","Relative limit, %"),l("Ціна поділки (од. виміру)","Resolution (measurement units)"),l("Стандартна u (од. виміру)","Standard u (measurement units)")][uncertainty.selected]
	uncertainty_caption.text=[l("Без заданої межі не оцінюємо потрапляння.","No interval coverage without uncertainty."),l("Межа в одиницях вимірювання.","Limit in measurement units."),l("Відсоток від модуля кожного вимірювання.","Percent of each absolute observation."),l("Межа = половина кроку округлення.","Limit = half the rounding step."),l("Межа = k·u. Для нормального розподілу k≈2 відповідає ≈95%.","Limit = k·u; for normal errors k≈2 corresponds to ≈95%.")][uncertainty.selected]

func invalidate() -> void:
	if ignore_changes: return
	update_uncertainty()
	revision+=1
	last={}; export_button.disabled=true; forward_button.disabled=true; transfer_button.disabled=true
	source_note.text=l("Джерело: ","Source: ")+source_name
	if not imported_split.is_empty() and text.text==imported_text: source_note.text+=l(" · початковий поділ збережено"," · original partition preserved")
	status.text=l("Готово до обчислення · прогноз ще не оновлено","Ready to calculate · prediction not updated")
	result_label.text=""; table_text.text=""; result_scroll.hide()
	var xs: Array=[]; var ys: Array=[]; var halves: Array=[]
	if not schemas.is_empty():
		for row in rows():
			if (key()=="plate" and row.size()==4) or (key()!="plate" and (row.size()==2 or (row.size()==3 and int(row[1])==channel.selected))):
				xs.append(xs.size()+1 if key()=="plate" else row[0]); ys.append(row.back()); halves.append(preview_half(float(row.back())))
	var preview: Dictionary=curve(l("Виміри","Observations"),xs,ys,6,true)
	preview["error"]=halves
	graph.configure(l("Вхідні спостереження ± невизначеність","Input observations ± uncertainty"),l("Номер вимірювання","Observation index") if not schemas.is_empty() and key()=="plate" else "t",Locale.channel(str(schemas[key()].channels[channel.selected])) if not schemas.is_empty() and channel.selected>=0 else "y",[preview] if not xs.is_empty() else [])
	residual.configure(l("Залишки","Residuals"),"t","Δ",[])
	render_training()
	graph_channel.hide()
	if not ys.is_empty() and uncertainty.selected!=0:
		uncertainty_caption.text+="\n"+l("Для першої точки: ±","For first point: ±")+fmt(halves[0])+" · "+l("інтервали оновлено на графіку.","intervals updated on chart.")
	if not preview_error.is_empty(): status.text=preview_error

func params(all_values: bool=false) -> Dictionary:
	var p: Dictionary={}
	for param in controls:
		var item: Dictionary=controls[param]
		if all_values or item.check.button_pressed: p[param]=item.field.value
	return p

func rows() -> Array:
	var out: Array=[]
	preview_error=""
	for line in text.text.split("\n",false):
		var clean: String=line.strip_edges()
		if clean.is_empty(): continue
		var parts: PackedStringArray=clean.split(";") if ";" in clean else clean.split(",")
		if parts.size()==1: parts=clean.replace("\t"," ").split(" ",false)
		var row: Array=[]
		for v in parts:
			var token: String=v.strip_edges()
			if ";" in clean: token=token.replace(",",".")
			if not token.is_valid_float():
				if out.is_empty() and (clean.to_lower().begins_with("time") or clean.to_lower().begins_with("t,") or clean.to_lower().begins_with("t;") or clean.to_lower().begins_with("час")): break
				preview_error=l("Некоректний рядок: ","Invalid row: ")+clean; status.text=preview_error; return []
			row.append(float(token))
		if row.size()==parts.size():
			if (key()=="plate" and row.size()!=4) or (key()!="plate" and row.size() not in [2,3]):
				preview_error=l("Некоректна кількість стовпців: ","Invalid column count: ")+clean; return []
			if key()!="plate" and row.size()==3 and (row[1]!=floorf(row[1]) or row[1]<0 or row[1]>=channel.item_count):
				preview_error=l("Некоректний індекс каналу: ","Invalid channel index: ")+clean; return []
			out.append(row)
	return out

func execute() -> void:
	if schemas.is_empty() or not pending.is_empty(): return
	var data_rows: Array=rows()
	if not preview_error.is_empty(): status.text=preview_error; return
	if mode.selected==0 and params().size()==controls.size():
		status.text=l("Позначте хоча б один фізичний параметр невідомим або оберіть пряму задачу.","Uncheck at least one physical parameter or select forward mode."); return
	if data_rows.is_empty() and (mode.selected==0 or not text.text.strip_edges().is_empty()):
		status.text=l("Введіть коректні спостереження.","Enter valid observations."); return
	if key()!="plate":
		for i in range(data_rows.size()):
			if data_rows[i].size()==2: data_rows[i]=[data_rows[i][0],channel.selected,data_rows[i][1]]
	var u={"mode":["none","absolute","relative","resolution","standard"][uncertainty.selected],"value":uncertainty_value.value,"k":coverage_factor.value}
	var payload={"model":key(),"params":params(),"observations":data_rows,"uncertainty":u,"inverse":mode.selected==0,"channel":channel.selected,"holdout_fraction":holdout_fraction.value/100,"seed":int(seed_value.value),"starts":int(starts.value),"max_nfev":int(max_eval.value)}
	if imported_text==text.text and imported_split.size()==data_rows.size() and not imported_split.is_empty(): payload["holdout"]=imported_split
	submit("run",payload)

func generate(prepared: bool=false) -> void:
	if schemas.is_empty() or not pending.is_empty(): return
	var p: Dictionary=params(true)
	if prepared and p.has(default_unknown()):
		var limits: Array=schemas[key()].limits[default_unknown()]
		p[default_unknown()]=float(limits[0])+.67*(float(limits[1])-float(limits[0]))
	submit("example",{"model":key(),"params":p,"channel":channel.selected,"count":int(sample_count.value),"noise":noise.value/100,"seed":int(seed_value.value)})

func submit(action: String,payload: Dictionary) -> void:
	pending=action; request_revision=revision; run_button.disabled=true; example_button.disabled=true; selector.disabled=true; mode.disabled=true
	status.text=l("Обчислення…","Computing…")
	var err: int=client.request(API+action,PackedStringArray(["Content-Type: application/json"]),HTTPClient.METHOD_GET if action=="models" else HTTPClient.METHOD_POST,"" if action=="models" else JSON.stringify(payload))
	if err!=OK: finish(l("Помилка запиту","Request failed"))

func finish(message: String) -> void:
	pending=""; run_button.disabled=false; example_button.disabled=false; selector.disabled=false; mode.disabled=false; status.text=message

func receive(_result: int,code: int,_headers: PackedStringArray,body: PackedByteArray) -> void:
	var action: String=pending
	if action!="models" and request_revision!=revision:
		finish(l("Вхідні дані змінено під час обчислення. Повторіть запуск.","Inputs changed during computation. Run again.")); return
	var value: Variant=JSON.parse_string(body.get_string_from_utf8())
	if code!=200 or not value is Dictionary:
		finish(str(value.get("detail",l("Ядро недоступне","Solver unavailable"))) if value is Dictionary else l("Ядро недоступне","Solver unavailable")); return
	if action=="models":
		if not schemas.is_empty() and request_revision!=revision and not pending_state.is_empty(): pending_state=capture_state()
		schemas=value; rebuild(); finish(l("Оберіть модель та введіть дані","Choose a model and enter data"))
		if not pending_state.is_empty():
			var state: Dictionary=pending_state.duplicate(true); pending_state={}; restore_state(state)
		return
	if action=="example":
		ignore_changes=true
		var lines: PackedStringArray=[]
		for row in value.observations:
			var vals: PackedStringArray=[]
			for v in row: vals.append(str(v))
			lines.append(",".join(vals))
		imported_split=[]; imported_text=""; text.text="\n".join(lines); source_name="synthetic control"; reference_params=value.reference_parameters
		if float(value.sigma)>0: uncertainty.select(4); uncertainty_value.value=value.sigma; coverage_factor.value=2
		else: uncertainty.select(0)
		graph_mode.select(0); select_graph(0); source_choice.select(2); update_source_help()
		update_uncertainty(); ignore_changes=false; invalidate(); finish(l("Синтетичний контроль · не лабораторні дані","Synthetic control · not laboratory measurements")); return
	value["measurement_source"]=source_name
	if source_name.begins_with("synthetic control") and not reference_params.is_empty(): value["synthetic_reference_parameters"]=reference_params
	last=value; setup_graph_channels(last); render(last)
	if graph_mode.selected!=3: graph_mode.select(0); select_graph(0)
	if value.mode=="inverse" and is_instance_valid(app.direct_experiment): app.direct_experiment.remember(last,source_name)
	refresh_sources()
	finish(l("Обчислено. Інтервали — межі вимірів, не довірчі інтервали прогнозу.","Complete. Bars represent measurement limits, not prediction confidence intervals."))

func fmt(v: Variant) -> String:
	if v==null: return "—"
	return ("%."+str(int(precision.value))+"f")%float(v)

func curve(name: String,x: Array,y: Array,color: int,points: bool=false) -> Dictionary:
	return {"name":name,"x":x,"y":y,"color":color,"points":points}

func render(d: Dictionary) -> void:
	var v: Dictionary=d.verification
	var active_channel: int=int(d.channel) if graph_channels.is_empty() else int(graph_channels[maxi(graph_channel.selected,0)])
	var active_label: String=Locale.channel(str(schemas[d.model].channels[active_channel]))
	var dense: Dictionary=d.dense_by_channel.get(str(active_channel),{"pinn":d.pinn_dense,"forward":d.forward_dense})
	var scoped: Dictionary=d.by_channel.get(str(active_channel),v)
	var xs: Array=[]; var ys: Array=[]; var p: Array=[]; var f: Array=[]; var h: Array=[]; var inside: Array=[]; var train_x: Array=[]; var train_y: Array=[]; var test_x: Array=[]; var test_y: Array=[]; var train_h: Array=[]; var test_h: Array=[]; var train_inside: Array=[]; var test_inside: Array=[]
	var errors: Array=[]; var r_physics: Array=[]; var bound: Array=[]; var lower: Array=[]
	var is_plate: bool=d.model=="plate"
	for i in range(d.coords.size()):
		if not is_plate and int(d.coords[i][1])!=active_channel: continue
		var x: float=float(i+1) if is_plate else float(d.coords[i][0])
		xs.append(x); ys.append(d.observed[i]); p.append(d.pinn[i]); f.append(d.forward_physics[i]); errors.append(v.pinn.residual[i]); r_physics.append(v.forward_physics.residual[i])
		var half: Variant=null if v.measurement_interval==null else v.measurement_interval[i]
		var ok: bool=true if v.forward_physics.inside==null else bool(v.forward_physics.inside[i])
		bound.append(half); lower.append(null if half==null else -float(half))
		if d.holdout[i]: test_x.append(x); test_y.append(d.observed[i]); test_h.append(half); test_inside.append(ok)
		else: train_x.append(x); train_y.append(d.observed[i]); train_h.append(half); train_inside.append(ok)
	var lines: Array=[]
	if not is_plate or xs.is_empty():
		lines.append(curve("PINN",d.t_dense,dense.pinn,0)); lines.append(curve(l("Пряма фізика, ті самі параметри","Forward physics, same parameters"),d.t_dense,dense.forward,1))
	else:
		lines.append(curve("PINN",xs,p,0,true)); lines.append(curve(l("Пряма фізика","Forward physics"),xs,f,1,true))
	if not train_x.is_empty():
		var c=curve(l("Доступні виміри","Fit observations"),train_x,train_y,6,true); c["error"]=train_h; c["inside"]=train_inside; lines.append(c)
	if not test_x.is_empty():
		var c=curve(l("Контрольні виміри","Held-out observations"),test_x,test_y,5,true); c["error"]=test_h; c["inside"]=test_inside; lines.append(c)
	var axis: String=l("Номер вимірювання (координати в таблиці)","Observation index (coordinates in table)") if is_plate and not xs.is_empty() else "t"
	graph.configure(l("Пряма перевірка · червоні межі: пряма фізика поза допуском","Forward check · red bars: physics outside interval"),axis,active_label,lines)
	var rlines: Array=[curve("PINN − y",xs,errors,0,true),curve(l("Фізика − y","Physics − y"),xs,r_physics,1,true)]
	if v.measurement_interval!=null: rlines.append(curve("+Δ",xs,bound,5)); rlines.append(curve("−Δ",xs,lower,5))
	residual.configure(l("Знаковий залишок · прогноз мінус вимір","Signed residual · prediction minus observation"),axis,active_label,rlines)
	var lines_out: PackedStringArray=[]
	lines_out.append(l("Параметри: ","Parameters: ")+str(d.params))
	if not d.identification.is_empty():
		var di: Dictionary=d.identification
		lines_out.append(l("Ідентифікація: ","Identification: ")+str(di.status)+" | rank "+str(di.get("rank","—"))+" / "+str(di.get("unknown_count","—")))
		for note in di.get("structural_ambiguities",[]): lines_out.append(str(note))
		if di.get("weak_identifiability",false): lines_out.append(l("Одна з допустимих комбінацій; унікальність не доведена.","One admissible combination; uniqueness not established."))
		if di.get("free_flight_warning",false): lines_out.append(l("Частина вимірів після розрахованого контакту із землею; модель вільного польоту не описує удар.","Some observations follow estimated ground contact; free-flight model excludes impacts."))
		if di.get("parameter_standard_errors")!=null: lines_out.append(l("Локальні стандартні похибки параметрів: ","Local parameter standard errors: ")+str(di.parameter_standard_errors))
	if not d.identifiable_combinations.is_empty(): lines_out.append(l("Комбінації: ","Combinations: ")+str(d.identifiable_combinations))
	for metric in ["fit","holdout"]:
		var a: Dictionary=scoped.pinn[metric]; var b: Dictionary=scoped.forward_physics[metric]
		lines_out.append(((l("Виміри","Observations") if d.mode=="forward" else l("Підбір","Fit")) if metric=="fit" else l("Контроль","Holdout"))+" n="+str(int(a.n))+" | PINN RMSE="+fmt(a.rmse)+" | "+l("пряма RMSE=","forward RMSE=")+fmt(b.rmse)+" | MAE="+fmt(b.mae)+" | bias="+fmt(b.bias))
		if b.coverage!=null: lines_out.append(l("У межах: PINN ","Within limits: PINN ")+fmt(100*float(a.coverage))+"% / "+l("пряма ","forward ")+fmt(100*float(b.coverage))+"% | "+l("поза межею: ","outside: ")+str(int(b.outside)))
	if v.measurement_interval==null: lines_out.append(l("Невизначеність не задано; відповідність допуску не визначена.","Uncertainty unspecified; interval compliance undetermined."))
	else:
		var both: int=0; var only_pinn: int=0; var only_forward: int=0
		for i in range(d.observed.size()):
			if not is_plate and int(d.coords[i][1])!=active_channel: continue
			var pin_ok: bool=bool(v.pinn.inside[i]); var phys_ok: bool=bool(v.forward_physics.inside[i])
			if not pin_ok and not phys_ok: both+=1
			elif not pin_ok: only_pinn+=1
			elif not phys_ok: only_forward+=1
		lines_out.append(l("Поза межами · обидва: ","Outside limits · both: ")+str(both)+l(" | лише PINN: "," | PINN only: ")+str(only_pinn)+l(" | лише фізика: "," | physics only: ")+str(only_forward))
		if both>0: lines_out.append(l("Обидва поза допуском: перевірте виміри, одиниці, модель та початкові умови.","Both outside: check measurements, units, model and initial conditions."))
		if only_pinn>0: lines_out.append(l("Лише PINN поза допуском: перевірте область навчання та похибку апроксимації.","PINN alone outside: check training domain and approximation error."))
		if only_forward>0: lines_out.append(l("Лише фізика поза допуском: перевірте розбіжність моделей та оцінені параметри.","Physics alone outside: examine model discrepancy and estimated parameters."))
		if both+only_pinn+only_forward>0: lines_out.append(l("Це діагностичні гіпотези, не встановлена причина.","These are diagnostic hypotheses, not established causes."))
	var all_m: Dictionary=scoped.forward_physics.all
	if all_m.n>0:
		lines_out.append(l("Максимальний |залишок|: ","Maximum |residual|: ")+fmt(all_m.max_abs)+l(" | кореляція сусідніх залишків: "," | adjacent residual correlation: ")+fmt(scoped.forward_physics.lag1_residual_correlation))
	if d.by_channel.size()>1 and uncertainty.selected not in [0,2]: lines_out.append(l("Одна межа застосована до кожного каналу в його власних одиницях; для різних приладів виконуйте окремі перевірки.","A shared limit is applied in each channel's units; use separate checks for different instruments."))
	var tr: Dictionary=d.get("training",{})
	if not tr.is_empty():
		lines_out.append(l("Використано ваги: ","Checkpoint used: ")+str(int(tr.get("steps",0)))+l(" кроків, "," steps, ")+str(int(tr.get("training_points",0)))+l(" колокаційних обчислень (не лабораторні виміри)."," collocation evaluations (not laboratory observations)."))
		render_training(tr)
	result_label.text="\n".join(lines_out)
	result_scroll.visible=graph_mode.selected!=3
	var tbl: PackedStringArray=["coordinates | y | PINN | forward | Δ | forward−y | split"]
	for i in range(d.coords.size()): tbl.append(str(d.coords[i])+" | "+fmt(d.observed[i])+" | "+fmt(d.pinn[i])+" | "+fmt(d.forward_physics[i])+" | "+fmt(null if v.measurement_interval==null else v.measurement_interval[i])+" | "+fmt(v.forward_physics.residual[i])+" | "+("holdout" if d.holdout[i] else "fit"))
	table_text.text="\n".join(tbl)
	export_button.disabled=false; forward_button.disabled=d.mode!="inverse"; transfer_button.disabled=false

func to_forward() -> void:
	if last.is_empty(): return
	var p: Dictionary=last.params.duplicate(true)
	var previous: Dictionary=last.duplicate(true)
	var lines: PackedStringArray=[]
	for i in range(previous.coords.size()):
		var vals: PackedStringArray=[]
		for v in previous.coords[i]: vals.append(str(v))
		vals.append(str(previous.observed[i])); lines.append(",".join(vals))
	ignore_changes=true; text.text="\n".join(lines); imported_split=previous.holdout.duplicate(true); imported_text=text.text
	inverse_known={}
	for param in controls: inverse_known[param]=controls[param].check.button_pressed
	mode.select(1); set_mode()
	for k in p:
		if controls.has(k): controls[k].field.value=p[k]
	ignore_changes=false
	invalidate(); status.text=l("Оцінки перенесено без повторного підбору. Натисніть «Обчислити PINN».","Estimates transferred without refitting. Click Run PINN.")

func transfer() -> void:
	if last.is_empty(): return
	app.open_forward_params(str(last.model),last.params,last)

func save_json(path: String) -> void:
	if last.is_empty(): return
	var file=FileAccess.open(path,FileAccess.WRITE)
	if file!=null: file.store_string(JSON.stringify(last,"\t")); status.text=l("Збережено ","Saved ")+path

func setup_graph_channels(d: Dictionary) -> void:
	graph_channels=[]; graph_channel.clear()
	for ch in (d.dense_by_channel if d.by_channel.is_empty() else d.by_channel):
		graph_channels.append(int(ch)); graph_channel.add_item(Locale.channel(str(schemas[d.model].channels[int(ch)])))
	graph_channel.select(maxi(0,graph_channels.find(int(d.channel))))
	graph_channel.visible=graph_channels.size()>1

func round_values() -> void:
	if not pending.is_empty(): return
	var data_rows: Array=rows()
	if data_rows.is_empty(): return
	var digits: int=int(precision.value)
	var lines: PackedStringArray=[]
	for row in data_rows:
		var vals: PackedStringArray=[]
		for i in range(row.size()-1): vals.append(str(row[i]))
		vals.append(("%."+str(digits)+"f")%float(row.back())); lines.append(",".join(vals))
	var keep_split: bool=imported_text==text.text and imported_split.size()==data_rows.size()
	ignore_changes=true; text.text="\n".join(lines); source_name+=" | rounded"
	if keep_split: imported_text=text.text
	if uncertainty.selected==0:
		uncertainty.select(3); uncertainty_value.value=pow(10.0,-digits)
	update_uncertainty(); ignore_changes=false
	invalidate(); status.text=l("Округлено лише вимірювання. Якщо вже задано невизначеність, її збережено; перевірте сумарний допуск.","Only observations rounded. Existing uncertainty is preserved; check the combined limit.")

func capture_state() -> Dictionary:
	if schemas.is_empty(): return {}
	return {"model":key(),"mode":mode.selected,"params":params(true),"known":params(),"text":text.text,"source":source_name,"reference":reference_params,"uncertainty":uncertainty.selected,"value":uncertainty_value.value,"k":coverage_factor.value,"precision":precision.value,"channel":channel.selected,"holdout":holdout_fraction.value,"starts":starts.value,"iterations":max_eval.value,"seed":seed_value.value,"count":sample_count.value,"noise":noise.value,"last":last.duplicate(true),"split":imported_split if text.text==imported_text else [],"inverse_known":inverse_known.duplicate(true),"graph_mode":graph_mode.selected}

func restore_state(state: Dictionary) -> void:
	if state.is_empty(): open_lab(); return
	if schemas.is_empty() or pending=="models": pending_state=state.duplicate(true); open_lab(); return
	app.show_workspace("scientific")
	selector.select(maxi(0,MODELS.find(str(state.get("model","oscillator"))))); rebuild()
	ignore_changes=true
	mode.select(int(state.get("mode",0))); set_mode(); inverse_known=state.get("inverse_known",{}).duplicate(true)
	if mode.selected==1 and inverse_known.is_empty():
		for param in controls: inverse_known[param]=param!=default_unknown()
	for param in controls:
		var item: Dictionary=controls[param]
		if state.get("params",{}).has(param): item.field.value=state.params[param]
		item.check.set_pressed_no_signal(mode.selected==1 or state.get("known",{}).has(param)); item.field.editable=item.check.button_pressed
	text.text=str(state.get("text","")); source_name=str(state.get("source","user supplied")); reference_params=state.get("reference",{})
	uncertainty.select(int(state.get("uncertainty",0))); uncertainty_value.value=state.get("value",.01); coverage_factor.value=state.get("k",2); precision.value=state.get("precision",6); channel.select(int(state.get("channel",schemas[key()].default_channel)))
	holdout_fraction.value=state.get("holdout",25); starts.value=state.get("starts",3); max_eval.value=state.get("iterations",70); seed_value.value=state.get("seed",2026); sample_count.value=state.get("count",24); noise.value=state.get("noise",1)
	imported_split=state.get("split",[]); imported_text=text.text
	update_format(); update_uncertainty(); ignore_changes=false; invalidate()
	last=state.get("last",{})
	if not last.is_empty(): setup_graph_channels(last); render(last)
	graph_mode.select(int(state.get("graph_mode",0))); select_graph(graph_mode.selected)
	refresh_sources()

func import_case(model_key: String,known: Dictionary,observations: Array,origin: String="user supplied",u: Dictionary={},split: Array=[],forward: bool=false) -> void:
	if not schemas.is_empty() and key()!=model_key: model_drafts[key()]=capture_state()
	var lines: PackedStringArray=[]
	for row in observations:
		var vals: PackedStringArray=[]
		for v in row: vals.append(str(v))
		lines.append(",".join(vals))
	restore_state({"model":model_key,"mode":1 if forward else 0,"params":known,"known":known,"text":"\n".join(lines),"source":origin,"uncertainty":maxi(0,["none","absolute","relative","resolution","standard"].find(str(u.get("mode","none")))),"value":u.get("value",.01),"k":u.get("k",2),"split":split})


func preview_half(value: float) -> Variant:
	match uncertainty.selected:
		1: return uncertainty_value.value
		2: return absf(value)*uncertainty_value.value/100.0
		3: return uncertainty_value.value/2.0
		4: return uncertainty_value.value*coverage_factor.value
	return null

func select_graph(i: int) -> void:
	graph.visible=i==0; residual.visible=i==1; table_text.visible=i==2; training_plot.visible=i==3; training_info.visible=i==3; training_button.visible=i==3
	result_scroll.visible=i!=3 and not last.is_empty()
	if i==3: render_training(last.get("training",{}))

func zoom_graph(factor: float) -> void:
	for plot in [graph,residual,training_plot]:
		if plot.visible: plot.zoom_at(plot.plot_area.get_center(),factor)

func reset_graph() -> void:
	for plot in [graph,residual,training_plot]:
		if plot.visible: plot.reset_view()

func render_training(metadata: Dictionary={}) -> void:
	if schemas.is_empty(): return
	var tr: Dictionary=metadata if not metadata.is_empty() else schemas[key()].get("training",{})
	var tx: Array=tr.get("loss_steps",[]); var ty: Array=tr.get("loss",[])
	var axis: String=l("Крок оптимізації","Optimization step")
	if tx.size()!=ty.size():
		tx=[]
		for i in range(ty.size()): tx.append(i+1)
		axis=l("Номер запису журналу","Log sample index")
	training_plot.configure(l("Історія навчання збережених ваг","Saved checkpoint training history"),axis,"loss",[curve("PINN",tx,ty,0)] if not ty.is_empty() else [],true)
	training_info.text=l("Цей графік показує, як під час попереднього навчання зменшувалася фізична нев’язка. Зміна вимірів або параметрів не перенавчає мережу. Нижчий loss не є доказом меншої експериментальної похибки.","This chart shows the physics residual during prior training. Editing measurements or parameters does not retrain the network. Lower loss does not prove lower experimental error.")
	if not ty.is_empty(): training_info.text+="\n"+str(tr.get("architecture","PINN"))+" · "+str(int(tr.get("steps",0)))+l(" кроків · "," steps · ")+str(int(tr.get("training_points",0)))+l(" колокаційних обчислень · loss: "," collocation evaluations · loss: ")+String.num_scientific(float(ty[0]))+" → "+String.num_scientific(float(ty.back()))
	else: training_info.text+="\n"+l("Для цих ваг журнал втрат недоступний.","No loss history is available for these weights.")

func switch_model(i: int) -> void:
	if schemas.is_empty() or i==active_model: return
	selector.select(active_model)
	model_drafts[key()]=capture_state()
	selector.select(i)
	if model_drafts.has(key()): restore_state(model_drafts[key()])
	else: rebuild()

func refresh_sources() -> void:
	if schemas.is_empty(): return
	source_choice.clear()
	source_choice.add_item(l("Власні вимірювання · порожня форма","Own observations · blank form"),0)
	source_choice.add_item(l("Готовий чисельний приклад · стандартні умови","Prepared numerical example · standard conditions"),1)
	source_choice.add_item(l("Чисельний експеримент · поточні умови","Numerical experiment · current conditions"),2)
	if key() in ["pendulum","oscillator"]: source_choice.add_item(l("Лабораторні записи · окрема модель","Laboratory records · separate model"),3)
	source_records=app.direct_experiment.records.get(key(),[]) if is_instance_valid(app.direct_experiment) else []
	for i in range(source_records.size()):
		var record: Dictionary=source_records[i]
		source_choice.add_item(str(record.date)+" · "+str(record.origin)+" · n="+str(record.observed.size()),100+i)
	source_choice.select(0)
	if source_name.begins_with("synthetic control"): source_choice.select(2)
	update_source_help()

func update_source_help() -> void:
	var id: int=source_choice.get_selected_id()
	generator_box.visible=id==2
	match id:
		0: source_help.text=l("Введіть власні точки або імпортуйте CSV. Завантажити очищає поточні виміри, але не параметри.","Enter your points or import CSV. Load clears observations, not parameters.")
		1: source_help.text=l("Заповнить стандартні параметри, залишить один невідомий і створить синтетичні точки.","Restores standard parameters, marks one unknown and generates synthetic points.")
		2: source_help.text=l("Згенерує синтетичні точки за поточними умовами, кількістю точок і шумом.","Generates synthetic points using current parameters, sample count and noise.")
		3: source_help.text=l("Відкриє окремий лабораторний режим з реальною пружиною або маятником; рівняння відрізняються.","Opens the separate laboratory mode for the real spring or pendulum; equations differ.")
		_: source_help.text=l("Відновить виміри, поділ, допуски та оцінені параметри для прямої перевірки.","Restores observations, partition, limits and estimated parameters for forward verification.")

func load_source() -> void:
	if not pending.is_empty() or schemas.is_empty(): return
	var id: int=source_choice.get_selected_id()
	if id==0:
		ignore_changes=true; text.text=""; source_name="user supplied"; imported_split=[]; imported_text=""; reference_params={}; uncertainty.select(0); update_uncertainty(); ignore_changes=false
		graph_mode.select(0); select_graph(0); invalidate(); return
	if id==1:
		var spec: Dictionary=schemas[key()]
		ignore_changes=true; mode.select(0); inverse_known={}
		for param in controls:
			controls[param].field.value=spec.defaults[param]; controls[param].check.set_pressed_no_signal(param!=default_unknown())
		set_mode(); channel.select(int(spec.default_channel)); sample_count.value=24; noise.value=1; seed_value.value=2026; update_format(); ignore_changes=false; invalidate(); generate(true); return
	if id==2: generate(); return
	if id==3:
		app.evidence_lab.open_center(0); app.evidence_lab.open_measurement_system(0 if key()=="pendulum" else 1); return
	if id>=100 and id-100<source_records.size():
		var record: Dictionary=source_records[id-100].duplicate(true)
		var obs: Array=[]
		for i in range(record.observed.size()):
			var row: Array=record.coords[i].duplicate(); row.append(record.observed[i]); obs.append(row)
		var known: Dictionary={}
		for param in schemas[key()].defaults:
			if record.params.has(param): known[param]=record.params[param]
		import_case(key(),known,obs,str(record.origin),record.uncertainty,record.holdout,known.size()==schemas[key()].defaults.size())

func import_csv(path: String) -> void:
	ignore_changes=true; text.text=FileAccess.get_file_as_string(path); source_name=path.get_file(); imported_split=[]; imported_text=""; reference_params={}; ignore_changes=false
	graph_mode.select(0); select_graph(0); invalidate()

func open_rig() -> void:
	if not pending.is_empty() or schemas.is_empty() or app.inverse_lab.busy: return
	model_drafts[key()]=capture_state()
	app.inverse_lab.open_lab(); app.inverse_lab.select_case(MODELS.find(key()))


func parameter_caption(param: String) -> String:
	if param=="amplitude": return l("Амплітуда, °C","Amplitude, °C") if key() in ["heat","plate"] else l("Амплітуда, м","Amplitude, m")
	if param=="duration" and key()=="orbit": return l("Тривалість, TU","Duration, TU")
	return Locale.parameter(param)

func open_training() -> void:
	if app.loading or not pending.is_empty(): return
	if key()=="plate":
		app.show_direct_plate()
	else:
		app.choose(key()); app.show_workspace("direct"); app.inspector_tabs.current_tab=2

func open_table() -> void:
	if schemas.is_empty() or not pending.is_empty(): return
	var data_rows: Array=rows()
	if not preview_error.is_empty(): status.text=preview_error; return
	var plate: bool=key()=="plate"
	var multi: bool=false
	for row in data_rows:
		if not plate and row.size()==3: multi=true
	if data_rows.size()>2048: status.text=l("Ліміт 2048 вимірювань.","Limit: 2048 observations."); return
	var dlg=AcceptDialog.new(); dlg.title=l("Вимірювання · таблиця","Observations · table"); dlg.min_size=Vector2i(680,500); dlg.get_ok_button().text=l("Застосувати","Apply"); dlg.dialog_hide_on_ok=false; add_child(dlg)
	var layout=VBoxContainer.new(); layout.custom_minimum_size=Vector2(650,460); dlg.add_child(layout)
	var header: String=l("t, x/L, y/L, T (°C)","t, x/L, y/L, T (°C)") if plate else (l("t, канал (індекс), значення","t, channel (index), value") if multi else "t, "+channel.get_item_text(channel.selected))
	var msg=app.label(layout,header,14,Color("#aebccd")); msg.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var scroll=ScrollContainer.new(); scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL; layout.add_child(scroll)
	var grid=GridContainer.new(); grid.columns=5 if plate else (4 if multi else 3); grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL; scroll.add_child(grid)
	var fields: Array=[]
	var cols: int=grid.columns-1
	var append_row: Callable=func(row: Array):
		var entries: Array=[]
		app.label(grid,str(fields.size()+1),12,Color("#9bb0cb"))
		for j in range(cols):
			var edit=LineEdit.new(); edit.size_flags_horizontal=Control.SIZE_EXPAND_FILL; edit.custom_minimum_size.x=100; edit.placeholder_text="—"; edit.text=str(row[j]) if j<row.size() else ""; grid.add_child(edit); entries.append(edit)
		fields.append(entries)
	for row in data_rows:
		if not plate and not multi and row.size()==3: append_row.call([row[0],row[2]])
		elif multi and row.size()==2: append_row.call([row[0],channel.selected,row[1]])
		else: append_row.call(row)
	for i in range(maxi(3,12-fields.size())): append_row.call([])
	app.button(layout,l("+ 12 рядків","+ 12 rows"),func():
		for i in range(12): append_row.call([])
	)
	var feedback=app.label(layout,"",12,Color("#ffbd6c"))
	dlg.confirmed.connect(func():
		var lines: PackedStringArray=[]
		for row in fields:
			var vals: PackedStringArray=[]
			var filled: int=0
			for edit in row:
				var token: String=edit.text.strip_edges().replace(",",".")
				if not token.is_empty(): filled+=1
				vals.append(token)
			if filled==0: continue
			if filled!=cols: feedback.text=l("Заповніть усі клітинки непорожнього рядка.","Complete all cells in every nonempty row."); return
			for token in vals:
				if not token.is_valid_float(): feedback.text=l("Потрібні числові значення.","Numeric values required."); return
			lines.append(",".join(vals))
		if lines.size()>2048: feedback.text=l("Ліміт 2048 вимірювань.","Limit: 2048 observations."); return
		var updated: String="\n".join(lines)
		var equivalent: bool=lines.size()==data_rows.size()
		if equivalent:
			for i in range(lines.size()):
				var numbers: PackedStringArray=lines[i].split(",")
				var original: Array=data_rows[i]
				if multi and original.size()==2: original=[original[0],channel.selected,original[1]]
				if numbers.size()!=original.size(): equivalent=false; break
				for j in range(numbers.size()):
					if float(numbers[j])!=float(original[j]): equivalent=false; break
				if not equivalent: break
		if not equivalent:
			ignore_changes=true; text.text=updated; source_name="synthetic control | edited" if source_name.begins_with("synthetic control") else "user supplied"; imported_split=[]; imported_text=""; reference_params={}; ignore_changes=false; invalidate()
		graph_mode.select(0); select_graph(0); dlg.queue_free()
	)
	dlg.canceled.connect(func(): dlg.queue_free())
	dlg.popup_centered_ratio(.75)
