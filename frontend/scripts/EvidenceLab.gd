extends Control
const API = "http://127.0.0.1:8771"
const CHART = preload("res://scripts/InversePlot.gd")
const MAP = preload("res://scripts/InverseMaps.gd")
const EMPIRICAL_SCENE = preload("res://scripts/EmpiricalScene.gd")
const TABLE = preload("res://scripts/MeasurementTable.gd")
const RESULT_TABLE=preload("res://scripts/ResultTable.gd")
const SPRING_SCENE=preload("res://scripts/SpringEvidenceScene.gd")
var measurement_dialog
const MODELS = ["projectile","oscillator","pendulum","heat","drag","circuit","wave","orbit","plate2d"]
const METHODS = ["Small-angle formula","Ideal ODE","Calibrated ODE","PCHIP","Data-only NN","PINN"]
const MODES = ["gap","sparse","tail"]
var app: Control
var view_mode: int = 0
var controls: VBoxContainer
var content: VBoxContainer
var plots: VBoxContainer
var graph_select: OptionButton
var graph_pages: Array=[]
var summary: Label
var status: Label
var client: HTTPRequest
var selector: OptionButton
var record: OptionButton
var saved_select: OptionButton
var fields: Dictionary = {}
var numeric_params: Dictionary = {}
var catalog: Dictionary = {}
var dataset: Dictionary = {}
var saved_runs: Array = []
var last: Dictionary = {}
var run_btn: Button
var load_btn: Button
var pending: String = ""
var nav_buttons: Array = []
var export_btn: Button
var frame_box: VBoxContainer
var map_widget: Control
var custom_panel: VBoxContainer
var system_picker: OptionButton
var data_scope: Label
var custom_csv: TextEdit
var custom_length: SpinBox
var source_file: FileDialog
var laboratory_system: int=0
var group_select: OptionButton
var graph_names: Array=[]
var graph_groups: Array=[]
var current_page: int=0
var graph_group: int=0
var loading_settings: bool=false
var training_toggle: Button
var frozen_controls: Array=[]
var archive_rows: Array=[]
var archive_visible: Array=[]
var archive_list: ItemList
var archive_system: OptionButton
var archive_scenario: OptionButton
var archive_origin: OptionButton
var archive_search: LineEdit
var archive_status: Label
var forms_by_system: Dictionary={}
var result_by_system: Dictionary={}
var current_config: Dictionary={}
var archive_selected: String=""
var session_id: String=Locale.session_id
var archive_index_path: String="user://research_archive_index.json"
var preview_only: bool=false
var showing_preview: bool=false

func build(owner_app: Control) -> void:
	app=owner_app
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	var root=VBoxContainer.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left=14; root.offset_right=-14; root.offset_top=10; root.offset_bottom=-10
	root.theme=app.theme
	app.label(root,Locale.t("PINN LAB  /  НАУКОВИЙ ЕКСПЕРИМЕНТ","PINN LAB / SCIENTIFIC EXPERIMENT"),22,Color("#45d8c7"))
	var nav: HBoxContainer=app.hbox(root,6)
	nav_buttons.append(app.button(nav,Locale.t("Обернені задачі","Inverse problems"),func(): app.inverse_lab.open_lab()))
	nav_buttons.append(app.button(nav,Locale.t("Лабораторні досліди","Laboratory experiments"),open_archive_tab))
	nav_buttons.append(app.button(nav,Locale.t("Повторні запуски","Repeated runs"),func(): select_mode(1)))
	nav_buttons.append(app.button(nav,Locale.t("Чисельний контроль","Numerical verification"),func(): select_mode(2)))
	nav_buttons.append(app.button(nav,Locale.t("Пряме моделювання","Forward modelling"),func(): app.show_workspace("direct")))
	for i in [0,3,4]: nav_buttons[i].hide()
	export_btn=app.button(nav,Locale.t("Експорт JSON + CSV","Export JSON + CSV"),export_result)
	status=app.label(root,"",13,Color("#aebccd"))
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var body=HBoxContainer.new()
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var side=ScrollContainer.new()
	side.custom_minimum_size.x=285
	side.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(side)
	controls=VBoxContainer.new()
	controls.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	side.add_child(controls)
	content=VBoxContainer.new()
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_child(content)
	client=HTTPRequest.new()
	client.timeout=600
	add_child(client)
	client.request_completed.connect(receive)
	catalog=read_json("res://demo/native/catalog.json")
	dataset=read_json("res://demo/native/replication.json")
	var listing=read_json("res://demo/native/runs.json")
	saved_runs=listing.get("runs",[])
	var local=read_json("user://native_run_index.json")
	for r in local.get("runs",[]): saved_runs.append(r)

func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var obj=JSON.parse_string(FileAccess.get_file_as_string(path))
	return obj if obj is Dictionary else {}

func open_center(which: int=0) -> void:
	if pending.is_empty() and (which==3 or which==1 or view_mode!=which or not is_instance_valid(selector)): select_mode(which)
	app.show_workspace("evidence")

func clear_children(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func option(parent: Control, title_text: String, values: Array) -> OptionButton:
	app.label(parent,title_text,12,Color("#aebccd"))
	var o=OptionButton.new()
	o.fit_to_longest_item=false
	o.clip_text=true
	for v in values: o.add_item(str(v))
	parent.add_child(o)
	return o

func number(key: String, caption: String, lo: float, hi: float, value: float, step: float) -> void:
	fields[key]=app.spin(controls,caption,lo,hi,value,step)
	fields[key].value_changed.connect(func(_v): mark_settings_changed())

func select_mode(which: int) -> void:
	if not pending.is_empty(): return
	if view_mode==0 and is_instance_valid(selector):
		forms_by_system[laboratory_system]=capture_settings()
		result_by_system[laboratory_system]=last.duplicate(true)
	view_mode=which
	if app.workspace_mode=="evidence": app.update_workspace_buttons()
	for i in range(1,4):
		nav_buttons[i].toggle_mode=true; nav_buttons[i].set_pressed_no_signal(i==view_mode+1)
	for i in [0,1,2,4]: nav_buttons[i].hide()
	if view_mode==0:
		nav_buttons[0].text=Locale.t("До обернених задач","Back to inverse problems"); nav_buttons[0].show()
	if view_mode==2: nav_buttons[4].show(); nav_buttons[4].text=Locale.t("Повернутися до 3D","Back to 3D")
	if view_mode==1 or view_mode==3:
		nav_buttons[1].show(); nav_buttons[2].show()
		nav_buttons[1].text=Locale.t("Виконані запуски","Completed runs")
		nav_buttons[2].text=Locale.t("Повторні запуски","Repeated runs")
		nav_buttons[1].set_pressed_no_signal(view_mode==3)
	else:
		nav_buttons[1].text=Locale.t("Лабораторні досліди","Laboratory experiments")
	clear_children(controls)
	fields={}; numeric_params={}; last={}
	export_btn.disabled=true
	if view_mode==0:
		app.label(controls,Locale.t("ЛАБОРАТОРНІ ВИМІРЮВАННЯ","LABORATORY MEASUREMENTS"),14,Color("#45d8c7"))
		system_picker=option(controls,Locale.t("Фізична система","Physical system"),[Locale.t("Маятник • William & Mary","Pendulum • William & Mary"),Locale.t("Пружина • CODEE Journal","Spring • CODEE Journal")])
		system_picker.select(laboratory_system)
		system_picker.item_selected.connect(open_measurement_system)
		data_scope=app.label(controls,Locale.t("Виберіть фізичний дослід. Для власних температурних вимірювань використовуйте «Обернені задачі».","Select a physical experiment. For your own temperature measurements, use Inverse problems."),12,Color("#aebccd")); data_scope.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		if laboratory_system==0: build_pendulum_controls()
		else: build_spring_controls()
		if forms_by_system.has(laboratory_system): restore_settings(forms_by_system[laboratory_system])
		if not result_by_system.get(laboratory_system,{}).is_empty():
			if laboratory_system==0: render_empirical(result_by_system[laboratory_system])
			else: render_spring(result_by_system[laboratory_system])
			mark_settings_changed()
	elif view_mode==3:
		build_archive()
	elif view_mode==1:
		app.label(controls,Locale.t("ПОРІВНЯННЯ ВИКОНАНИХ ЗАПУСКІВ","COMPLETED RUN COMPARISON"),14,Color("#45d8c7"))
		selector=option(controls,Locale.t("Фізична система","Physical system"),[Locale.t("Маятник","Pendulum"),Locale.t("Пружина","Spring")])
		selector.item_selected.connect(func(_i): render_local_repeats())
		app.label(controls,Locale.t("Порівнюються лише завершені локальні досліди з однаковими вимірюваннями, поділом і налаштуваннями. Різні записи не об’єднуються.","Only completed local experiments with identical measurements, split and settings are compared. Different recordings are not pooled."),12,Color("#aebccd")).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		app.button(controls,Locale.t("Оновити результати","Refresh results"),render_local_repeats)
		render_local_repeats()
	else:
		app.label(controls,Locale.t("ПРЯМІ ЗАДАЧІ • КОНТРОЛЬ","FORWARD PROBLEMS • VERIFICATION"),14,Color("#45d8c7"))
		selector=option(controls,Locale.t("Система","System"),[Locale.t("Балістика","Projectile"),Locale.t("Осцилятор","Oscillator"),Locale.t("Маятник","Pendulum"),Locale.t("Стрижень","Heat rod"),Locale.t("Опір повітря","Air resistance"),Locale.t("RC-коло","RC circuit"),Locale.t("Струна","String"),Locale.t("Орбіта","Orbit"),Locale.t("Пластина 2D","2D plate")])
		selector.selected=5
		selector.item_selected.connect(func(_i): rebuild_numeric())
		rebuild_numeric()

func open_measurement_system(i: int) -> void:
	if not pending.is_empty(): return
	if i==laboratory_system: return
	if is_instance_valid(selector):
		forms_by_system[laboratory_system]=capture_settings()
		result_by_system[laboratory_system]=last.duplicate(true)

	selector=null
	laboratory_system=i
	select_mode(0)

func build_pendulum_controls() -> void:
	record=option(controls,Locale.t("Джерело","Source"),[Locale.t("William & Mary — запис 1","William & Mary — recording 1"),Locale.t("William & Mary — запис 3","William & Mary — recording 3"),Locale.t("Повна серія (завантаження)","Full series (download)"),Locale.t("Власний запис CSV","Custom CSV record")])
	selector=option(controls,Locale.t("Задача","Task"),[Locale.t("Великий пропуск","Large gap"),Locale.t("Рідкі спостереження","Sparse observations"),Locale.t("Прогноз кінця","Tail prediction")])
	number("length",Locale.t("Довжина • індекс","Length index"),1,5,1,1)
	number("condition",Locale.t("Гальмування • індекс","Damping index"),1,3,1,1)
	number("attempt",Locale.t("Повтор","Replicate"),1,3,1,1)
	custom_panel=app.vbox(controls,5)
	custom_length=app.spin(custom_panel,Locale.t("Довжина, м","Length, m"),.1,2,.236,.001)
	app.label(custom_panel,Locale.t("CSV: time,angle,angular_velocity; с, рад, рад/с. Довжину задають незалежно.","CSV: time,angle,angular_velocity; s, rad, rad/s. Length is specified independently."),12,Color("#aebccd")).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	app.button(custom_panel,Locale.t("Таблиця вимірювань","Measurement table"),open_pendulum_table,true)
	app.button(custom_panel,Locale.t("Імпорт CSV","Import CSV"),import_pendulum_csv)
	custom_csv=TextEdit.new(); custom_csv.custom_minimum_size.y=110; custom_panel.add_child(custom_csv); custom_csv.hide()
	custom_panel.hide()
	record.item_selected.connect(func(i): update_record_mode(i); mark_settings_changed())
	selector.item_selected.connect(func(_i): refresh_empirical_button(); mark_settings_changed())
	number("start_s",Locale.t("Початок, с","Start, s"),0,59,0,.5)
	number("seconds",Locale.t("Тривалість, с","Duration, s"),1,20,6,.5)
	number("fraction",Locale.t("Доступні виміри, %","Available measurements, %"),5,90,20,1)
	training_toggle=app.button(controls,Locale.t("Налаштування навчання ▸","Training settings ▸"),toggle_training_options)
	training_toggle.toggle_mode=true
	number("epochs",Locale.t("Кроки Adam","Adam steps"),1,10000,1000,100)
	number("seed",Locale.t("Початкове число ГВЧ","Random seed"),0,2147483647,17,1)
	number("weight",Locale.t("Фізичний штраф","Physics weight"),.01,100,1,.1)
	number("lr",Locale.t("Швидкість навчання","Learning rate"),.00001,.02,.002,.00001)
	number("collocation",Locale.t("Точки фізичного рівняння","Physics equation points"),32,2048,256,32)
	for k in ["epochs","seed","weight","lr","collocation"]: fields[k].get_parent().hide()
	fields.epochs.tooltip_text=Locale.t("Кількість оновлень ваг мережі оптимізатором Adam.","Number of network weight updates by Adam.")
	fields.weight.tooltip_text=Locale.t("Вага порушення диференціального рівняння у функції втрат.","Weight of differential-equation residual in the loss.")
	fields.collocation.tooltip_text=Locale.t("Точки часу, де обчислюється фізична нев’язка; це не вимірювання.","Time points for the physics residual; these are not measurements.")
	app.button(controls,Locale.t("Переглянути вхідні виміри","Preview input observations"),preview_live)
	run_btn=app.button(controls,Locale.t("Провести експеримент","Run experiment"),run_live,true)
	var names: Array=[]
	for row in saved_runs: names.append(str(row.label).replace("len1_cond1_1_first_601.csv",Locale.t("Запис 1","Record 1")).replace("len1_cond1_3_first_601.csv",Locale.t("Запис 3","Record 3")).replace("gap",Locale.mode("gap")).replace("sparse",Locale.mode("sparse")).replace("tail",Locale.mode("tail")))
	saved_select=option(controls,Locale.t("Збережені запуски","Saved experiments"),names)
	load_btn=app.button(controls,Locale.t("Відкрити результат","Open result"),load_saved)
	app.label(controls,Locale.t("Довжина/гальмування/повтор застосовуються лише до повної серії.","Length/damping/replicate apply to the full series only."),11,Color("#aebccd")).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	saved_select.hide(); load_btn.hide(); saved_select.get_parent().get_child(saved_select.get_index()-1).hide()
	update_record_mode(record.selected)
	show_new_experiment()

func toggle_training_options() -> void:
	if not fields.has("collocation"): return
	var visible_now: bool=not fields.epochs.get_parent().visible
	for k in ["epochs","seed","weight","lr","collocation"]: fields[k].get_parent().visible=visible_now
	training_toggle.text=Locale.t("Налаштування навчання ▾","Training settings ▾") if visible_now else Locale.t("Налаштування навчання ▸","Training settings ▸")

func build_spring_controls() -> void:
	app.label(controls,Locale.t("601 вимірювання положення; маса 0,545 кг. Жорсткість і коефіцієнти гальмування невідомі.","601 position measurements; mass 0.545 kg. Stiffness and damping coefficients are unknown."),12,Color("#aebccd")).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	selector=option(controls,Locale.t("Що потрібно відновити?","What should be recovered?"),[Locale.t("Пропущений інтервал","Missing interval"),Locale.t("Розріджені вимірювання","Sparse measurements"),Locale.t("Майбутню ділянку","Future segment")])
	number("fraction",Locale.t("Доступні виміри, %","Available measurements, %"),5,90,20,1)
	number("epochs",Locale.t("Кроки оптимізації","Optimization steps"),1,5000,1200,100)
	number("seed",Locale.t("Початкове число ГВЧ","Random seed"),0,2147483647,17,1)
	number("weight",Locale.t("Вага фізичної нев’язки","Physics residual weight"),.01,100,1,.1)
	app.button(controls,Locale.t("Переглянути вхідні виміри","Preview input observations"),preview_live)
	run_btn=app.button(controls,"",run_live,true)
	load_btn=app.button(controls,Locale.t("Відкрити готовий результат","Open recorded result"),load_saved)
	selector.item_selected.connect(func(_i): refresh_empirical_button(); mark_settings_changed())
	refresh_empirical_button()
	load_btn.hide()
	show_new_experiment()

func rebuild_numeric() -> void:
	var index: int=selector.selected
	while controls.get_child_count()>3:
		var child=controls.get_child(3)
		controls.remove_child(child); child.queue_free()
	fields={}; numeric_params={}
	var key: String=MODELS[index]
	var spec: Dictionary=catalog.get(key,{})
	for k in spec.get("defaults",{}):
		var limits: Array=spec.limits[k]
		numeric_params[k]=app.spin(controls,Locale.parameter(str(k)),float(limits[0]),float(limits[1]),float(spec.defaults[k]),.001)
		numeric_params[k].value_changed.connect(func(_v): mark_settings_changed())
	number("frames",Locale.t("Часові точки","Time points"),41,81 if key=="plate2d" else 481,41 if key=="plate2d" else 121,1)
	number("repeats",Locale.t("Повтори часу","Timing repeats"),1,5,3,1)
	number("rtol",Locale.t("Допуск RK45","RK45 tolerance"),.000000001,.001,.000001,.000000001)
	fields.rtol.get_parent().visible=key!="plate2d"
	fields.rtol.tooltip_text=Locale.t("Менший допуск зазвичай збільшує точність і час адаптивного інтегрування.","Smaller tolerance usually increases accuracy and adaptive integration cost.")
	number("resolution",Locale.t("Сітка пластини","Plate grid"),9,51,25,1)
	fields.resolution.get_parent().visible=key=="plate2d"
	fields.frames.tooltip_text=Locale.t("Кількість вихідних точок; це не кількість внутрішніх кроків розв’язувача.","Number of output points; not the number of internal solver steps.")
	run_btn=app.button(controls,Locale.t("Порівняти: ","Compare: ")+Locale.model_name(key),run_live,true)
	app.label(controls,Locale.t("Усі фізичні параметри тут відомі. Мета — перевірити похибку, збіжність та вартість методів; не відновити невідомі.","All physical parameters are known here. The goal is to verify error, convergence and computational cost, not estimate unknowns."),12,Color("#aebccd")).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	load_btn=app.button(controls,Locale.t("Збережений тест","Recorded test"),load_saved)
	load_btn.hide()
	if DisplayServer.get_name()=="headless" or get_tree().current_scene!=app:
		load_saved()
	else:
		last={}
		clear_children(content)
		graph_pages=[]; graph_names=[]; graph_groups=[]
		export_btn.disabled=true
		status.text=Locale.t("Порівняння за поточними параметрами","Comparison using current parameters")
		var note=app.label(content,Locale.t("Порівнюємо точність, час та збіжність алгоритмів на однакових умовах.","Compare accuracy, runtime and convergence under identical conditions."),18)
		note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		call_deferred("auto_numeric")

func auto_numeric() -> void:
	if view_mode==2 and app.workspace_mode=="evidence" and pending.is_empty() and last.is_empty() and is_instance_valid(selector): run_live()

func mark_settings_changed() -> void:
	if loading_settings or not pending.is_empty(): return
	if showing_preview:
		show_new_experiment(); return
	if last.is_empty(): return
	status.text=Locale.t("Умови змінено. Графіки показують попередній результат; виконайте новий розрахунок.","Settings changed. Charts show the previous result; run a new calculation.")

func freeze_controls(parent: Node) -> void:
	for node in parent.get_children():
		if node is BaseButton:
			frozen_controls.append({"node":node,"disabled":node.disabled}); node.disabled=true
		elif node is SpinBox or node is TextEdit or node is LineEdit:
			frozen_controls.append({"node":node,"editable":node.editable}); node.editable=false
		freeze_controls(node)

func request_json(path: String, kind: String, payload: Dictionary={}) -> void:
	if not pending.is_empty(): return
	pending=kind
	for b in nav_buttons: b.disabled=true
	frozen_controls=[]; freeze_controls(controls)
	status.text=Locale.t("Виконуємо розрахунок. Параметри тимчасово заблоковано.","Running calculation. Settings are temporarily locked.")
	var err: int=client.request(API+path,PackedStringArray(["Content-Type: application/json"]),HTTPClient.METHOD_GET if payload.is_empty() else HTTPClient.METHOD_POST,"" if payload.is_empty() else JSON.stringify(payload))
	if err!=OK: finish(Locale.t("Не вдалося надіслати запит.","Unable to send request."))

func finish(message: String) -> void:
	pending=""
	for b in nav_buttons: b.disabled=false
	for state in frozen_controls:
		if not is_instance_valid(state.node): continue
		if state.has("disabled"): state.node.disabled=state.disabled
		elif state.has("editable"): state.node.editable=state.editable
	frozen_controls=[]
	status.text=message

func receive(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var d=JSON.parse_string(body.get_string_from_utf8())
	var kind: String=pending
	if code!=200 or not d is Dictionary:
		finish(Locale.error_message(str(d.get("detail",""))) if d is Dictionary else Locale.t("Локальне ядро недоступне.","Local solver unavailable."))
		return
	if kind=="preview":
		render_preview(d)
		finish(Locale.t("Доступні виміри • модель ще не навчено","Available observations • model not trained"))
		return
	if kind=="empirical":
		render_empirical(d)
		archive_live(d,"pendulum")
	elif kind=="spring":
		render_spring(d)
		archive_live(d,"spring")
	elif kind=="numerical":
		render_numeric(d)
		archive_live(d,"numerical")
	elif kind=="replication": dataset=d; render_replication(d)
	finish(Locale.t("Експеримент завершено. Час обчислення виміряно на цьому комп’ютері.","Experiment complete. Runtime measured on this computer."))

func preview_live() -> void:
	preview_only=true
	run_live()
	preview_only=false

func run_live() -> void:
	var payload: Dictionary={}
	for k in fields: payload[k]=fields[k].value
	if view_mode==0:
		if laboratory_system==1:
			request_json("/insights/spring/preview" if preview_only else "/insights/spring","preview" if preview_only else "spring",{"mode":MODES[selector.selected],"fraction":float(payload.fraction)/100.0,"epochs":int(payload.epochs),"seed":int(payload.seed),"weight":payload.weight})
			return
		payload["sample"]=record.selected<2
		if record.selected==3:
			if custom_csv.text.strip_edges().is_empty():
				status.text=Locale.t("Відкрийте таблицю або виберіть готовий лабораторний запис.","Open the table or choose a recorded laboratory dataset."); return
			payload["custom_csv"]=custom_csv.text; payload["custom_length"]=custom_length.value
		payload["sample_attempt"]=3 if record.selected==1 else 1
		payload["mode"]=MODES[selector.selected]
		payload["fraction"]=float(payload.fraction)/100.0
		for k in ["length","condition","attempt","epochs","seed","collocation"]: payload[k]=int(payload[k])
		request_json("/empirical/api/preview" if preview_only else "/empirical/api/experiment","preview" if preview_only else "empirical",payload)
	elif view_mode==2:
		payload["model"]=MODELS[selector.selected]
		payload["params"]={}
		for k in numeric_params: payload.params[k]=numeric_params[k].value
		for k in ["frames","repeats","resolution"]: payload[k]=int(payload[k])
		request_json("/numerical/benchmark","numerical",payload)

func load_saved() -> void:
	loading_settings=true
	_load_saved()
	loading_settings=false

func _load_saved() -> void:
	if view_mode==0 and laboratory_system==1:
		var spring=read_json("res://demo/inverse_lab/spring_"+str(MODES[selector.selected])+".json")
		if not spring.is_empty():
			fields.fraction.value=100.0*float(spring.settings.fraction); fields.epochs.value=spring.settings.epochs; fields.seed.value=spring.settings.seed; fields.weight.value=spring.settings.weight
			render_spring(spring)
			status.text=Locale.t("Збережений дослід із пружиною; час виміряний під час записаного запуску.","Recorded spring experiment; timing belongs to the recorded run.")
		return
	if view_mode==0 and saved_select.selected>=0 and saved_select.selected<saved_runs.size():
		var selected: Dictionary=saved_runs[saved_select.selected]
		var d=read_json(("user://native_" if selected.get("local",false) else "res://demo/native/empirical/")+str(selected.id)+".json")
		if not d.is_empty():
			render_empirical(d)
			var cfg: Dictionary=d.report.settings
			selector.selected=MODES.find(cfg.mode)
			fields.start_s.value=cfg.start_s; fields.seconds.value=cfg.end_s-cfg.start_s
			fields.fraction.value=100*float(cfg.fraction_requested); fields.epochs.value=cfg.epochs; fields.seed.value=cfg.seed
			fields.weight.value=cfg.physics_weight; fields.lr.value=cfg.lr; fields.collocation.value=cfg.collocation
			if str(d.report.dataset.record).begins_with("len1_cond1_1_first_"): record.selected=0
			elif str(d.report.dataset.record).begins_with("len1_cond1_3_first_"): record.selected=1
			elif str(d.report.dataset.record)=="custom_observations.csv":
				record.selected=3; custom_length.value=cfg.length_m
			else: record.selected=2
			update_record_mode(record.selected)
			status.text=Locale.t("Збережений лабораторний запуск; таймінг належить середовищу його виконання.","Recorded laboratory experiment • execution timing recorded with result.")
	elif view_mode==2:
		var d=read_json("res://demo/native/numerical/"+str(MODELS[selector.selected])+".json")
		if not d.is_empty():
			render_numeric(d)
			for k in numeric_params: numeric_params[k].value=d.params[k]
			fields.frames.value=d.frames; fields.repeats.value=d.repeats
			if d.has("side"): fields.resolution.value=d.side.size()
			if d.has("rk45_rtol"): fields.rtol.value=d.rk45_rtol
			status.text=Locale.t("Чисельний тест • зафіксований час виконання.","Recorded numerical test • recorded execution timing.")

func save_local_run(d: Dictionary) -> void:
	if not d.has("id"): return
	var rid: String=str(d.id)
	var f=FileAccess.open("user://native_"+rid+".json",FileAccess.WRITE)
	if f==null: return
	f.store_string(JSON.stringify(d)); f.close()
	var label_text: String="%s / %s / %s"%[d.report.dataset.record,d.report.settings.mode,d.report.settings.seed]
	var row: Dictionary={"id":rid,"label":label_text,"local":true}
	saved_runs.append(row)
	saved_select.add_item(label_text.replace(str(d.report.settings.mode),Locale.mode(str(d.report.settings.mode))))
	saved_select.selected=saved_runs.size()-1
	var local: Array=[]
	for r in saved_runs:
		if r.get("local",false): local.append(r)
	var index=FileAccess.open("user://native_run_index.json",FileAccess.WRITE)
	if index!=null: index.store_string(JSON.stringify({"runs":local})); index.close()

func new_content(d: Dictionary) -> void:
	showing_preview=false
	last=d
	clear_children(content)
	graph_pages=[]; graph_names=[]; graph_groups=[]; current_page=0; graph_group=0
	var toolbar=app.hbox(content,8)
	group_select=OptionButton.new(); group_select.fit_to_longest_item=false; group_select.custom_minimum_size.x=220
	var categories: Array=[Locale.t("Підсумки","Summary"),Locale.t("Виміри й реконструкція","Data and reconstruction"),Locale.t("Точність і час","Accuracy and runtime"),Locale.t("Діагностика моделі","Model diagnostics")]
	if view_mode==1: categories[1]=Locale.t("Дані","Data"); categories[2]=Locale.t("Медіани і альтернативи","Medians and alternatives"); categories[3]=Locale.t("Окремі запуски","Individual runs")
	if view_mode==2: categories[1]=Locale.t("Стан системи","System state"); categories[3]=Locale.t("Збіжність алгоритмів","Solver convergence")
	for category_name in categories: group_select.add_item(category_name)
	toolbar.add_child(group_select); group_select.item_selected.connect(select_graph_group)
	for i in range(4): group_select.set_item_disabled(i,true)
	graph_select=OptionButton.new()
	graph_select.fit_to_longest_item=false
	graph_select.clip_text=true
	graph_select.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	toolbar.add_child(graph_select)
	graph_select.item_selected.connect(func(i): show_graph(graph_select.get_item_id(i)))
	plots=VBoxContainer.new()
	plots.size_flags_vertical=Control.SIZE_EXPAND_FILL
	content.add_child(plots)
	var summary_scroll=ScrollContainer.new()
	summary_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var summary_box=VBoxContainer.new()
	summary_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	summary_scroll.add_child(summary_box)
	summary=app.label(summary_box,"",16)
	summary.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	add_graph_page(Locale.t("Підсумок і методи","Summary and methods"),summary_scroll)
	frame_box=VBoxContainer.new()
	frame_box.size_flags_vertical=Control.SIZE_EXPAND_FILL
	if d.get("model","")=="plate2d": add_graph_page(Locale.t("Температурне поле","Temperature field"),frame_box,1)
	else: frame_box.queue_free()
	export_btn.disabled=false

func add_graph_page(name: String,node: Control,category: int=0) -> void:
	node.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	node.size_flags_vertical=Control.SIZE_EXPAND_FILL
	plots.add_child(node)
	graph_pages.append(node)
	graph_names.append(name); graph_groups.append(category)
	group_select.set_item_disabled(category,false)
	node.visible=graph_pages.size()==1
	if category==graph_group: graph_select.add_item(name,graph_pages.size()-1)

func show_graph(i: int) -> void:
	if i<0 or i>=graph_pages.size(): return
	current_page=i
	for j in range(graph_pages.size()): graph_pages[j].visible=i==j

func select_graph_group(group: int) -> void:
	graph_group=group
	graph_select.clear()
	for i in range(graph_names.size()):
		if graph_groups[i]==group: graph_select.add_item(graph_names[i],i)
	if graph_select.item_count>0:
		graph_select.select(0); show_graph(graph_select.get_item_id(0))

func choose_graph_page(i: int) -> void:
	if i<0 or i>=graph_pages.size(): return
	group_select.select(int(graph_groups[i])); select_graph_group(int(graph_groups[i]))
	for j in range(graph_select.item_count):
		if graph_select.get_item_id(j)==i: graph_select.select(j)
	show_graph(i)

func compare_table(name: String,description: String,rows: Array,columns: Array,bar_key: String="",log_scale: bool=false,category: int=2) -> void:
	var panel=RESULT_TABLE.new()
	add_graph_page(name,panel,category)
	panel.configure(name,description,rows,columns,bar_key,log_scale)

func chart(caption: String,x: String,y: String,curves: Array,log_y: bool=false,category: int=1) -> void:
	var p=CHART.new()
	p.custom_minimum_size.y=350
	add_graph_page(caption,p,category)
	p.configure(caption,x,y,curves,log_y)

func curve(n: String,x: Array,y: Array,c: int,points: bool=false) -> Dictionary:
	return {"name":Locale.method(n),"x":x,"y":y,"color":method_color(n,c),"points":points}

func method_color(n: String,fallback: int) -> int:
	if n in ["PINN","PINN inverse","Hybrid PINN","Direct PINN"]: return 1
	if n in ["Calibrated ODE","Classical inverse"]: return 0
	if n=="Data-only NN": return 2
	if n=="PCHIP": return 5
	if n in ["Small-angle formula","Calibrated linear formula","Nominal physics"]: return 3
	if n=="Ideal ODE": return 7
	return fallback

func fmt(v: Variant) -> String:
	return "—" if v==null else "%.5f"%float(v)

func render_empirical(d: Dictionary) -> void:
	new_content(d)
	var r: Dictionary=d.report
	var p: Dictionary=d.predictions
	var t: Array=p.t_s
	var txt: String=Locale.t("%s • %s\nРежим: %s | видимі: %d | приховані: %d | ГВЧ: %d\nДжерело: %s\n","%s • %s\nMode: %s | available: %d | held out: %d | seed: %d\nSource: %s\n")%[Locale.t("Власні вимірювання","Custom observations") if str(r.dataset.source).begins_with("user") else "William & Mary",r.dataset.record,Locale.mode(r.settings.mode),r.counts.train,r.counts.test,r.settings.seed,r.dataset.source]
	var best: String=""
	var minimum: float=INF
	var ang: Array=[]; var vel: Array=[]; var phase: Array=[]; var err: Array=[]; var energy: Array=[]; var residual: Array=[]; var metrics: Array=[]; var times: Array=[]; var loss: Array=[]; var coeffs: Array=[]
	var train_x: Array=[]; var train_y: Array=[]; var test_x: Array=[]; var test_y: Array=[]
	for i in range(t.size()):
		if p.split[i]=="train": train_x.append(t[i]); train_y.append(p.angle_measured_rad[i])
		else: test_x.append(t[i]); test_y.append(p.angle_measured_rad[i])
	for i in range(r.metrics.size()):
		var m: Dictionary=r.metrics[i]
		var n: String=m.method
		if bool(m.get("optimizer_success",true)) and float(m.rmse_rad)<minimum: minimum=float(m.rmse_rad); best=n
		txt+=Locale.t("%s  | RMSE %s рад  | MAE %s  | max %s  | підбір %s с\n","%s  | RMSE %s rad  | MAE %s  | max %s  | fit %s s\n")%[Locale.method(n),fmt(m.rmse_rad),fmt(m.mae_rad),fmt(m.max_abs_rad),fmt(m.fit_s)]
		if not bool(m.get("optimizer_success",true)): txt+=Locale.t("  Підбір не збігся.\n","  Fit did not converge.\n")
		var initial_hidden: bool=n not in ["PINN","Calibrated ODE"]
		var ac=curve(n,t,p[n+"_angle"],i); ac["initially_hidden"]=initial_hidden; ang.append(ac)
		var vc=curve(n,t,p[n+"_omega"],i); vc["initially_hidden"]=initial_hidden; vel.append(vc)
		var pc=curve(n,p[n+"_angle"],p[n+"_omega"],i); pc["initially_hidden"]=initial_hidden; phase.append(pc)
		energy.append(curve(n,t,p[n+"_energy_per_L2"],i))
		residual.append(curve(n,t,p[n+"_residual_common"],i))
		var e: Array=[]
		for j in range(t.size()): e.append(absf(float(p[n+"_angle"][j])-float(p.angle_measured_rad[j])) if p.split[j]!="train" else null)
		var ec=curve(n,t,e,i); ec["initially_hidden"]=initial_hidden; err.append(ec)
		metrics.append({"name":Locale.method(n),"rmse":m.rmse_rad,"mae":m.mae_rad,"max":m.max_abs_rad,"time":float(m.fit_s)+float(m.evaluate_s),"color":method_color(n,i)})
	for n in r.history:
		var steps: Array=[]; var total: Array=[]; var phy: Array=[]; var data_loss: Array=[]; var b: Array=[]; var c: Array=[]
		for h in r.history[n]:
			steps.append(h.step); total.append(h.total); phy.append(h.physics); data_loss.append(h.data); b.append(h.b); c.append(h.c)
		loss.append(curve(n+" total",steps,total,0 if n=="PINN" else 1))
		loss.append(curve(n+" data",steps,data_loss,2 if n=="PINN" else 3))
		if n=="PINN":
			loss.append(curve(Locale.t("Фізична нев’язка","Physics residual"),steps,phy,4)); coeffs.append(curve("b",steps,b,0)); coeffs.append(curve("c",steps,c,1))
	ang.append(curve(Locale.t("Видимі","Available"),train_x,train_y,6,true)); ang.append(curve(Locale.t("Приховані","Held out"),test_x,test_y,7,true))
	vel.append(curve(Locale.t("Вимірювання","Measurements"),t,p.omega_measured_rad_s,4,true))
	phase.append(curve(Locale.t("Вимірювання","Measurements"),p.angle_measured_rad,p.omega_measured_rad_s,4,true))
	summary.text=Locale.t("Найменша тестова RMSE: %s (%s рад).\n","Lowest test RMSE: %s (%s rad).\n")%[Locale.method(best),fmt(minimum)]+txt+Locale.t("Оцінювання в межах одного запису, не перенесення на нову систему. Збіжність каліброваної ODE: ","Evaluation within one recording, not transfer to a new system. Calibrated ODE convergence: ")+str(r.baseline_optimizer_success)
	if view_mode==0:
		var view3d=EMPIRICAL_SCENE.new()
		add_graph_page(Locale.t("3D • лабораторний маятник","3D • laboratory pendulum"),view3d,1)
		view3d.configure(d)
	chart(Locale.t("Доступні вимірювання","Available measurements"),Locale.t("Час, с","Time, s"),Locale.t("Кут, рад","Angle, rad"),[curve(Locale.t("Доступні виміри","Available observations"),train_x,train_y,6,true)])
	chart(Locale.t("Відновлення кута","Angle reconstruction"),Locale.t("Час, с","Time, s"),Locale.t("Кут, рад","Angle, rad"),ang)
	var primary_page: int=graph_pages.size()-1
	chart(Locale.t("Кутова швидкість","Angular velocity"),Locale.t("Час, с","Time, s"),Locale.t("Кутова швидкість, рад/с","Angular velocity, rad/s"),vel)
	chart(Locale.t("Фазовий портрет: швидкість від кута","Phase portrait: velocity vs angle"),Locale.t("Кут відхилення, рад","Deflection angle, rad"),Locale.t("Кутова швидкість, рад/с","Angular velocity, rad/s"),phase,false,3)
	chart(Locale.t("Похибка на контрольних вимірах","Error on held-out measurements"),Locale.t("Час, с","Time, s"),Locale.t("Абсолютна похибка, рад","Absolute error, rad"),err,false,2)
	chart(Locale.t("Нев’язка рівняння руху","Equation-of-motion residual"),Locale.t("Час, с","Time, s"),Locale.t("рад/с²","rad/s²"),residual,false,3)
	chart(Locale.t("Механічна енергія / L²","Mechanical energy / L²"),Locale.t("Час, с","Time, s"),Locale.t("Енергія на одиницю mL², с⁻²","Energy per mL², s⁻²"),energy,false,3)
	metrics.sort_custom(func(a,b): return float(a.rmse)<float(b.rmse))
	compare_table(Locale.t("Точність методів","Method accuracy"),Locale.t("Менша RMSE означає точнішу реконструкцію на прихованих вимірюваннях. Усі методи отримали однакові доступні точки.","Lower RMSE means more accurate reconstruction on held-out observations. Methods receive the same available points."),metrics,[{"key":"rmse","label":Locale.t("RMSE, рад","RMSE, rad")},{"key":"mae","label":Locale.t("MAE, рад","MAE, rad")}],"rmse",true)
	var by_time: Array=metrics.duplicate(); by_time.sort_custom(func(a,b): return float(a.time)<float(b.time))
	compare_table(Locale.t("Час та точність","Time and accuracy"),Locale.t("Час включає підбір параметрів або навчання та прогноз. Не плутати з часом фізичного руху.","Time includes fitting or training and prediction. It is not the duration of the physical motion."),by_time,[{"key":"time","label":Locale.t("Час, с","Time, s")},{"key":"rmse","label":Locale.t("RMSE, рад","RMSE, rad")}],"time",true)
	chart(Locale.t("Компоненти навчання","Training components"),Locale.t("Крок Adam","Adam step"),Locale.t("Функція втрат","Loss function"),loss,true,3)
	chart(Locale.t("Оцінювання коефіцієнтів гальмування","Damping coefficient estimation"),Locale.t("Крок Adam","Adam step"),Locale.t("b, с⁻¹","b, s⁻¹"),[coeffs[0]] if coeffs.size()>0 else [],false,3)
	if coeffs.size()>1: chart(Locale.t("Квадратичне гальмування","Quadratic damping"),Locale.t("Крок Adam","Adam step"),Locale.t("c, рад⁻¹","c, rad⁻¹"),[coeffs[1]],false,3)
	add_error_distribution(err,Locale.t("рад","rad"))
	choose_graph_page(primary_page if view_mode==0 else 0)

func render_spring(d: Dictionary) -> void:
	new_content(d)
	var train_x: Array=[]; var train_y: Array=[]; var test_x: Array=[]; var test_y: Array=[]
	for i in range(d.t.size()):
		if d.holdout[i]: test_x.append(d.t[i]); test_y.append(d.observed[i])
		else: train_x.append(d.t[i]); train_y.append(d.observed[i])
	var traces: Array=[curve(Locale.t("Доступні вимірювання","Available measurements"),train_x,train_y,6,true)]
	var errors: Array=[]; var rows: Array=[]; var coefficients: Array=[]
	var best: Dictionary=d.summary[0]
	for i in range(d.methods.size()):
		var m: Dictionary=d.methods[i]; var r: Dictionary=d.summary[i]
		var hidden: bool=m.name not in ["PINN inverse","Classical inverse"]
		var c=curve(str(m.name),m.t_dense,m.dense,i); c["initially_hidden"]=hidden; traces.append(c)
		var e: Array=[]
		for j in range(d.t.size()): e.append(absf(float(m.predicted[j])-float(d.observed[j])) if d.holdout[j] else null)
		var ec=curve(str(m.name),d.t,e,i); ec["initially_hidden"]=hidden; errors.append(ec)
		rows.append({"name":Locale.method(str(r.method)),"rmse":r.holdout_rmse,"time":float(r.time_ms)/1000.0,"color":method_color(str(r.method),i)})
		if float(r.holdout_rmse)<float(best.holdout_rmse): best=r
		if not r.get("estimated_params",{}).is_empty():
			var p: Dictionary=r.estimated_params
			coefficients.append({"name":Locale.method(str(r.method)),"k":p.get("stiffness"),"c":p.get("damping"),"d":p.get("quadratic_damping"),"x":p.get("equilibrium"),"color":method_color(str(r.method),i)})
	traces.append(curve(Locale.t("Контрольні виміри","Held-out measurements"),test_x,test_y,4,true))
	summary.text=Locale.t("Пружина • CODEE Journal\nВідомо: маса 0,545 кг.\nСценарій: %s\nДоступні виміри: %d; контрольні: %d.\n\nНайменша тестова RMSE: %s — %s м.\nPINN і фізичні методи оцінюють невідомі параметри лише за доступними точками. Усі результати можна порівняти в розділі «Точність і витрати». Це один фізичний запис, а не незалежна серія дослідів.","Spring • CODEE Journal\nKnown: mass 0.545 kg.\nScenario: %s\nAvailable measurements: %d; held out: %d.\n\nLowest test RMSE: %s — %s m.\nPINN and physics methods estimate unknown parameters using available observations only. Compare results in Accuracy and cost. This is one physical recording, not an independent experimental series.")%[Locale.mode(str(d.settings.mode)),train_x.size(),test_x.size(),Locale.method(str(best.method)),fmt(best.holdout_rmse)]
	if view_mode==0:
		var rig=SPRING_SCENE.new(); add_graph_page(Locale.t("3D • рух пружини","3D • spring motion"),rig,1); rig.configure(d)
	chart(Locale.t("Доступні вимірювання","Available measurements"),Locale.t("Час, с","Time, s"),Locale.t("Зміщення, м","Displacement, m"),[traces[0]])
	chart(Locale.t("Реконструкція зміщення","Displacement reconstruction"),Locale.t("Час, с","Time, s"),Locale.t("Зміщення, м","Displacement, m"),traces)
	var primary_page: int=graph_pages.size()-1
	chart(Locale.t("Похибка на контрольних вимірах","Error on held-out observations"),Locale.t("Час, с","Time, s"),Locale.t("Абсолютна похибка, м","Absolute error, m"),errors,false,2)
	rows.sort_custom(func(a,b): return float(a.rmse)<float(b.rmse))
	compare_table(Locale.t("Точність методів","Method accuracy"),Locale.t("Менша RMSE — точніше відновлений рух. Усі числові результати збережені.","Lower RMSE means more accurate reconstruction. All numerical results are retained."),rows,[{"key":"rmse","label":Locale.t("RMSE, м","RMSE, m")},{"key":"time","label":Locale.t("Час, с","Time, s")}],"rmse",true)
	var runtime: Array=rows.duplicate(); runtime.sort_custom(func(a,b): return float(a.time)<float(b.time))
	compare_table(Locale.t("Час методів","Method runtime"),Locale.t("Час підбору і обчислення; не час фізичного руху.","Fitting and evaluation time; not the duration of physical motion."),runtime,[{"key":"time","label":Locale.t("Час, с","Time, s")},{"key":"rmse","label":Locale.t("RMSE, м","RMSE, m")}],"time",true)
	compare_table(Locale.t("Оцінені фізичні величини","Estimated physical quantities"),Locale.t("Абсолютні коефіцієнти не мають незалежного еталона; це оцінки, а не безпосередні вимірювання.","There is no independent reference for absolute coefficients; these are estimates, not direct measurements."),coefficients,[{"key":"k","label":Locale.t("k, Н/м","k, N/m")},{"key":"c","label":Locale.t("c, кг/с","c, kg/s")},{"key":"d","label":Locale.t("d, кг/м","d, kg/m")},{"key":"x","label":Locale.t("xₑ, м","xₑ, m")}],"",false,3)
	var loss: Array=[]
	for n in d.get("history",{}):
		var steps: Array=[]; var values: Array=[]
		for r in d.history[n]: steps.append(r.step); values.append(r.total)
		loss.append(curve(str(n),steps,values,loss.size()))
	if not loss.is_empty(): chart(Locale.t("Збіжність навчання","Training convergence"),Locale.t("Крок оптимізації","Optimization step"),Locale.t("Функція втрат","Loss function"),loss,true,3)
	add_error_distribution(errors,Locale.t("м","m"))
	choose_graph_page(primary_page if view_mode==0 else 0)

func median(a: Array) -> Variant:
	if a.is_empty(): return null
	a.sort()
	return (float(a[floori((a.size()-1)/2.0)])+float(a[floori(a.size()/2.0)]))/2.0

func render_replication(d: Dictionary) -> void:
	new_content(d)
	var selected: String=MODES[selector.selected]
	var runs: Array=[]
	for r in d.get("runs",[]):
		if r.mode==selected: runs.append(r)
	var paired: Array=[]; var median_rows: Array=[]; var alternatives: Array=[]
	var wins: int=0; var valid: int=0; var nn_wins: int=0
	for j in range(runs.size()):
		var r: Dictionary=runs[j]
		var ok: bool=bool(r.baseline_success)
		var change: Variant=null
		if ok:
			valid+=1
			if float(r.PINN)<float(r["Calibrated ODE"]): wins+=1
			if float(r["Calibrated ODE"])>1e-12: change=100.0*(float(r["Calibrated ODE"])-float(r.PINN))/float(r["Calibrated ODE"])
		if float(r.PINN)<float(r["Data-only NN"]): nn_wins+=1
		paired.append({"name":Locale.t("Запис %d · ГВЧ %d","Record %d · seed %d")%[r.attempt,r.seed],"pinn":r.PINN,"ode":r["Calibrated ODE"] if ok else null,"change":change,"nn":r["Data-only NN"],"pchip":r.PCHIP,"color":1})
	for i in range(METHODS.size()):
		var n: String=METHODS[i]
		var first: Array=[]; var third: Array=[]
		for r in runs:
			if n=="Calibrated ODE" and not r.baseline_success: continue
			if int(r.attempt)==1: first.append(r[n])
			elif int(r.attempt)==3: third.append(r[n])
		median_rows.append({"name":Locale.method(n),"record1":median(first),"record3":median(third),"color":i})
	for n in ["PINN","Calibrated ODE","ODE + effective length","Fourier ridge"]:
		var first: Array=[]; var third: Array=[]
		if n in METHODS:
			for r in runs:
				if n=="Calibrated ODE" and not r.baseline_success: continue
				if int(r.attempt)==1: first.append(r[n])
				elif int(r.attempt)==3: third.append(r[n])
		else:
			for r in d.get("strong_baselines",[]):
				if r.mode!=selected or r.method!=n or not r.optimizer_success: continue
				if int(r.attempt)==1: first.append(r.rmse_rad)
				elif int(r.attempt)==3: third.append(r.rmse_rad)
		alternatives.append({"name":Locale.method(n),"record1":median(first),"record3":median(third),"color":alternatives.size()})
	summary.text=Locale.t("Чи є результат стійким?\n\nСценарій: %s\nДва незалежні лабораторні записи; по три початкові числа генератора випадкових чисел (ГВЧ). Це повторення обчислення, а не нові фізичні досліди.\n\nPINN точніша за каліброване ЗДР: %d із %d запусків зі збіжним калібруванням.\nPINN точніша за звичайну нейромережу: %d із %d запусків.\n\nПерейдіть до парного порівняння, щоб побачити всі перемоги й поразки. Медіани показано окремо для двох записів. Екстраполяція PCHIP може давати дуже великі похибки, які не приховано. Не робимо висновку про універсальну перевагу за двома записами.","Is the result stable?\n\nScenario: %s\nTwo independent laboratory recordings; three random seeds per recording. These are computational repeats, not new physical experiments.\n\nPINN beats calibrated ODE: %d of %d converged fits.\nPINN beats the data-only network: %d of %d runs.\n\nOpen paired comparison for every win and loss. Medians are shown separately for each recording. PCHIP extrapolation may produce very large errors, which are not hidden. Two recordings cannot establish universal superiority.")%[Locale.mode(selected),wins,valid,nn_wins,runs.size()]
	status.text=Locale.t("Серія повторних запусків • маятник","Repeated runs • pendulum")
	compare_table(Locale.t("PINN проти фізичної моделі","PINN versus physics model"),Locale.t("RMSE у радіанах. Додатний відсоток означає меншу похибку PINN; пропуск — незбіжний класичний підбір.","RMSE in radians. Positive percentages mean lower PINN error; missing values indicate an unconverged classical fit."),paired,[{"key":"pinn","label":Locale.t("PINN, рад","PINN, rad")},{"key":"ode","label":Locale.t("ЗДР, рад","ODE, rad")},{"key":"change","label":Locale.t("Зниження, %","Reduction, %"),"signed":true}],"",false,0)
	compare_table(Locale.t("Медіани двох записів","Medians of both recordings"),Locale.t("Медіана трьох початкових станів для кожного запису; менше — краще. Усі значення, включно з аномально великими, збережені.","Median of three seeds per recording; lower is better. All values, including very large ones, are retained."),median_rows,[{"key":"record1","label":Locale.t("Запис 1, рад","Record 1, rad")},{"key":"record3","label":Locale.t("Запис 3, рад","Record 3, rad")}],"",false,2)
	compare_table(Locale.t("Додаткові класичні методи","Additional classical methods"),Locale.t("Сильніші класичні альтернативи на тих самих вимірах. У таблиці медіани RMSE.","Stronger classical alternatives on the same observations. Table shows median RMSE."),alternatives,[{"key":"record1","label":Locale.t("Запис 1, рад","Record 1, rad")},{"key":"record3","label":Locale.t("Запис 3, рад","Record 3, rad")}],"",false,2)
	compare_table(Locale.t("Усі алгоритмічні повтори","All computational repeats"),Locale.t("Порівняння PINN, звичайної мережі та інтерполяції. Точні значення RMSE у радіанах.","Comparison of PINN, data-only network and interpolation. Exact RMSE values in radians."),paired,[{"key":"pinn","label":"PINN"},{"key":"nn","label":Locale.t("Нейромережа","Neural network")},{"key":"pchip","label":"PCHIP"}],"",false,3)
	choose_graph_page(0)

func render_numeric(d: Dictionary) -> void:
	new_content(d)
	var best: String=""; var minimum: float=INF
	var txt: String=Locale.t("Відомі параметри: контроль чисельного методу. Тут не очікуємо обов’язкової переваги PINN.\nЧисельна верифікація: ","Known parameters: numerical-method verification. PINN is not expected to always win here.\nNumerical verification: ")+Locale.model_name(str(d.model))+"\n"+Locale.t("Еталон незалежний від навчання. Час включає обчислення однакових вихідних сіток, але не завантаження ваг.","Reference is independent of training. Timing includes identical output grids, excluding weight loading.")+"\n"
	var lines: Array=[curve(Locale.t("Еталон","Reference"),d.t,d.reference,4)]
	var errors: Array=[]; var score: Array=[]; var timings: Array=[]; var pareto: Array=[]
	for i in range(d.methods.size()):
		var m: Dictionary=d.methods[i]
		if m.status!="ok": continue
		var n: String=m.method
		if float(m.l2_percent)<minimum: minimum=float(m.l2_percent); best=n
		txt+=Locale.t("%s | L2 %s %% | RMSE %s | медіана %s мс\n","%s | L2 %s %% | RMSE %s | median %s ms\n")%[Locale.method(n),fmt(m.l2_percent),fmt(m.scaled_rmse),fmt(m.median_ms)]
		if d.traces.has(n):
			lines.append(curve(n,d.t,d.traces[n].value,i)); errors.append(curve(n,d.t,d.traces[n].scaled_error,i))
		score.append({"name":Locale.method(n),"l2":m.l2_percent,"rmse":m.scaled_rmse,"time":m.median_ms,"color":method_color(n,i)})
	summary.text=Locale.t("Найточніший метод: %s (%s%%).\n","Most accurate method: %s (%s%%).\n")%[Locale.method(best),fmt(minimum)]+txt+Locale.t("Зафіксований час навчання ваг: ","Recorded weight training time: ")+fmt(d.training_seconds_recorded)+Locale.t(" с. Це не лабораторний експеримент."," s. This is not a laboratory experiment.")
	var time_axis: String=Locale.t("Час, с","Time, s")
	if d.model=="plate2d": time_axis=Locale.t("Нормований час","Normalized time")
	elif d.model=="orbit": time_axis=Locale.t("Час, TU","Time, TU")
	chart(Locale.t("Стан системи","System state"),time_axis,Locale.channel(str(d.channel)),lines)
	chart(Locale.t("Нормована похибка у часі","Normalized error over time"),time_axis,Locale.t("Нормована похибка (безрозмірна)","Normalized error (dimensionless)"),errors,false,2)
	score.sort_custom(func(a,b): return float(a.l2)<float(b.l2))
	compare_table(Locale.t("Похибка за методами","Error by method"),Locale.t("Відомі параметри. Порівнюємо відхилення від математичного еталона. Нуль для аналітичної формули не є емпіричним результатом.","Known parameters. Compare deviations from the mathematical reference. A zero for the analytic formula is not an empirical result."),score,[{"key":"l2","label":"L2, %"},{"key":"rmse","label":"RMSE"}],"l2",true)
	var time_rows: Array=score.duplicate(); time_rows.sort_custom(func(a,b): return float(a.time)<float(b.time))
	compare_table(Locale.t("Час і точність методів","Method runtime and accuracy"),Locale.t("Медіана часу обчислення на однаковій вихідній сітці. Початкове навчання ваг не враховано; воно наведене в підсумку.","Median runtime on the same output grid. Initial weight training is excluded and is reported in the summary."),time_rows,[{"key":"time","label":Locale.t("Час, мс","Time, ms")},{"key":"l2","label":"L2, %"}],"time",true)
	if d.has("convergence"):
		var hx: Array=[]; var ey: Array=[]; var counts: Array=[]
		for r in d.convergence:
			hx.append(r.max_step_s); ey.append(r.l2_percent); counts.append(r.steps)
		var step_unit: String=Locale.t("Крок, TU","Step, TU") if d.model=="orbit" else Locale.t("Крок, с","Step, s")
		chart(Locale.t("Збіжність RK4","RK4 convergence"),step_unit,"L2, %",[curve("RK4",hx,ey,3)],true,3)
		chart(Locale.t("Точність і кількість кроків","Accuracy and step count"),Locale.t("Внутрішні кроки RK4","Internal RK4 steps"),"L2, %",[curve("RK4",counts,ey,3)],true,3)
	if d.has("spatial_convergence"):
		var hx: Array=[]; var ey: Array=[]; var counts: Array=[]
		for r in d.spatial_convergence:
			hx.append(r.dx); ey.append(r.l2_percent); counts.append(r.cell_updates)
		chart(Locale.t("Збіжність FTCS за сіткою","FTCS spatial convergence"),Locale.t("Крок сітки, безрозмірний","Grid spacing, dimensionless"),"L2, %",[curve("FTCS",hx,ey,3)],true,3)
		chart(Locale.t("Точність / обсяг роботи FTCS","FTCS accuracy / work"),Locale.t("Оновлення внутрішніх вузлів","Interior cell updates"),"L2, %",[curve("FTCS",counts,ey,3)],true,3)
	if d.model=="plate2d":
		summary.text+="\n"+Locale.t("Аналітична формула збігається з еталоном за побудовою. Збіжність FTCS вимірюємо на кінцевому кадрі за стабільного часового кроку.","The analytic formula equals the reference by construction. FTCS convergence is measured at the final frame with a stable time step.")
		var slider=HSlider.new()
		slider.min_value=0; slider.max_value=d.t.size()-1; slider.step=1; slider.value=floori(d.t.size()/2.0)
		frame_box.add_child(slider)
		var text=app.label(frame_box,"",13)
		map_widget=MAP.new()
		map_widget.custom_minimum_size=Vector2(0,270)
		map_widget.size_flags_vertical=Control.SIZE_EXPAND_FILL
		frame_box.add_child(map_widget)
		slider.value_changed.connect(func(v): show_numeric_frame(d,int(v),text))
		show_numeric_frame(d,int(slider.value),text)
	choose_graph_page(0)

func show_numeric_frame(d: Dictionary,i: int,text: Label) -> void:
	text.text=Locale.t("Безрозмірний час: ","Dimensionless time: ")+fmt(d.t[i])+Locale.t(" • температурне поле, °C"," • temperature field, °C")
	map_widget.configure({"exact_mid":d.reference_field[i],"pinn_mid":d.fields["Direct PINN"][i],"classical_mid":d.fields["Finite difference FTCS"][i],"idw_mid":d.fields["Analytic formula"][i],"sensor_xy":[],"captions":[Locale.t("Еталон","Reference"),"PINN","FTCS",Locale.t("Аналітична","Analytical")]})

func export_result() -> void:
	if last.is_empty(): return
	var stem: String="user://evidence_"+str(Time.get_ticks_msec())
	var f=FileAccess.open(stem+".json",FileAccess.WRITE)
	if f==null: status.text=Locale.t("Не вдалося зберегти файл.","Unable to save file."); return
	f.store_string(JSON.stringify(last,"\t")); f.close()
	var rows: Array=[]
	if last.has("report"): rows=last.report.metrics
	elif last.has("summary"): rows=last.summary
	elif last.has("methods"): rows=last.methods
	elif last.has("runs"): rows=last.runs
	if not rows.is_empty():
		var keys: Array=rows[0].keys()
		var csv=FileAccess.open(stem+".csv",FileAccess.WRITE)
		if csv!=null:
			csv.store_csv_line(PackedStringArray(keys))
			for r in rows:
				var values: PackedStringArray=[]
				for k in keys: values.append(str(r.get(k,"")))
				csv.store_csv_line(values)
			csv.close()
	if last.has("predictions"):
		var pred: Dictionary=last.predictions
		var keys: Array=pred.keys()
		var raw=FileAccess.open(stem+"_predictions.csv",FileAccess.WRITE)
		if raw!=null:
			raw.store_csv_line(PackedStringArray(keys))
			for i in range(pred.t_s.size()):
				var vals: PackedStringArray=[]
				for key in keys: vals.append(str(pred[key][i]))
				raw.store_csv_line(vals)
			raw.close()
	status.text=Locale.t("Збережено: ","Saved: ")+ProjectSettings.globalize_path(stem)+".json / .csv"

func refresh_empirical_button() -> void:
	if not is_instance_valid(run_btn) or view_mode!=0: return
	run_btn.text=Locale.t("Відновити пропуск","Recover gap") if selector.selected==0 else (Locale.t("Відновити сигнал","Reconstruct signal") if selector.selected==1 else Locale.t("Спрогнозувати кінець","Predict tail"))
	run_btn.tooltip_text=Locale.t("Навчити PINN та звичайну мережу, калібрувати фізичну модель, перевірити на прихованих вимірах.","Train PINN and a data-only network, calibrate the physics model and validate on held-out observations.")

func update_record_mode(i: int) -> void:
	refresh_empirical_button()
	if is_instance_valid(custom_panel): custom_panel.visible=i==3
	for k in ["length","condition","attempt"]:
		if fields.has(k): fields[k].get_parent().visible=i==2

func open_pendulum_table() -> void:
	if not pending.is_empty(): return
	if is_instance_valid(measurement_dialog): measurement_dialog.queue_free()
	measurement_dialog=TABLE.new(); add_child(measurement_dialog)
	measurement_dialog.measurements_applied.connect(func(csv: String): custom_csv.text=csv; status.text=Locale.t("Вимірювання прийнято. Задайте довжину та проведіть тест.","Measurements accepted. Set length and run the test."))
	measurement_dialog.setup(3,custom_csv.text)

func import_pendulum_csv() -> void:
	if not is_instance_valid(source_file):
		source_file=FileDialog.new(); source_file.access=FileDialog.ACCESS_FILESYSTEM; source_file.file_mode=FileDialog.FILE_MODE_OPEN_FILE; source_file.filters=PackedStringArray(["*.csv ; CSV"]); add_child(source_file)
		source_file.file_selected.connect(func(path):
			var f=FileAccess.open(path,FileAccess.READ)
			if f==null or f.get_length()>1000000: status.text=Locale.t("CSV недоступний або надто великий.","CSV unavailable or too large."); return
			custom_csv.text=f.get_as_text(); status.text=Locale.t("CSV завантажено. Відкрийте таблицю для перевірки.","CSV loaded. Open the table to review it."))
	source_file.popup_centered_ratio(.65)

func capture_settings() -> Dictionary:
	if view_mode==3 and is_instance_valid(archive_list):
		return {"archive_system":archive_system.selected,"archive_scenario":archive_scenario.selected,"archive_origin":archive_origin.selected,"archive_search":archive_search.text,"archive_path":archive_selected,"page":current_page}
	var settings: Dictionary={"system":laboratory_system,"selector":selector.selected if is_instance_valid(selector) else 0,"page":current_page,"fields":{},"params":{}}
	for k in fields: settings.fields[k]=fields[k].value
	for k in numeric_params: settings.params[k]=numeric_params[k].value
	if view_mode==0 and laboratory_system==0 and is_instance_valid(record) and is_instance_valid(saved_select):
		settings["record"]=record.selected; settings["saved"]=saved_select.selected; settings["csv"]=custom_csv.text; settings["length"]=custom_length.value
	return settings

func restore_settings(settings: Dictionary) -> void:
	if settings.is_empty(): return
	if view_mode==3:
		archive_system.select(int(settings.get("archive_system",0))); archive_scenario.select(int(settings.get("archive_scenario",0))); archive_origin.select(clampi(int(settings.get("archive_origin",0)),0,archive_origin.item_count-1))
		archive_search.text=str(settings.get("archive_search","")); filter_archive()
		for i in range(archive_visible.size()):
			if str(archive_visible[i].path)==str(settings.get("archive_path","")):
				archive_list.select(i); open_archive_row(i); choose_graph_page(int(settings.get("page",0))); break
		return
	loading_settings=true
	if view_mode==2:
		selector.select(int(settings.get("selector",5))); rebuild_numeric()
	else: selector.select(int(settings.get("selector",0)))
	for k in settings.get("fields",{}):
		if fields.has(k): fields[k].value=settings.fields[k]
	for k in settings.get("params",{}):
		if numeric_params.has(k): numeric_params[k].value=settings.params[k]
	if view_mode==0 and laboratory_system==0:
		record.select(int(settings.get("record",0))); saved_select.select(int(settings.get("saved",0)))
		custom_csv.text=str(settings.get("csv","")); custom_length.value=float(settings.get("length",.236)); update_record_mode(record.selected)
	if view_mode==0: refresh_empirical_button()
	loading_settings=false

func show_new_experiment() -> void:
	showing_preview=false
	last={}
	clear_children(content)
	graph_pages=[]; graph_names=[]; graph_groups=[]
	export_btn.disabled=true
	status.text=Locale.t("Новий обчислювальний експеримент • результат ще не отримано","New computational experiment • no result yet")
	var title=app.label(content,Locale.t("Вхідні дані експерименту","Experiment input data"),24)
	var note=app.label(content,Locale.t("Прогнози та тестові похибки з’являться після нового розрахунку. Вхідні графіки будуються з вибраного фізичного запису, не із готової відповіді.","Predictions and test errors appear after a new calculation. Input charts use the selected physical recording, not a stored answer."),15,Color("#aebccd"))
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if DisplayServer.get_name()!="headless" and get_tree().current_scene==app: call_deferred("auto_preview")

func auto_preview() -> void:
	if app.workspace_mode=="evidence" and view_mode==0 and pending.is_empty() and last.is_empty() and not showing_preview and is_instance_valid(selector):
		if laboratory_system==0 and is_instance_valid(record) and record.selected==3 and custom_csv.text.strip_edges().is_empty(): return
		preview_live()

func archive_live(d: Dictionary, kind: String) -> void:
	var index_data: Dictionary=read_json(archive_index_path)
	var rows: Array=index_data.get("runs",[])
	var rid: String=str(Time.get_unix_time_from_system()).replace(".","_")+"_"+str(Time.get_ticks_usec())
	var path: String="user://research_run_"+rid+".json"
	var file=FileAccess.open(path,FileAccess.WRITE)
	if file==null: return
	file.store_string(JSON.stringify(d)); file.close()
	var cfg: Dictionary=d.report.settings if d.has("report") else d.get("settings",{})
	rows.append({"path":path,"kind":kind,"scenario":"numerical" if kind=="numerical" else str(cfg.get("mode","")),"source":str(d.report.dataset.record) if d.has("report") else str(d.get("model",kind)) if kind=="numerical" else str(d.get("input_provenance",d.get("origin",kind))),"local":true,"session":session_id,"date":Time.get_datetime_string_from_system(),"id":rid,"seed":cfg.get("seed",0),"fraction":cfg.get("fraction",cfg.get("fraction_requested",null))})
	var index=FileAccess.open(archive_index_path,FileAccess.WRITE)
	if index!=null: index.store_string(JSON.stringify({"runs":rows})); index.close()

func archive_name(kind: String) -> String:
	match kind:
		"pendulum": return Locale.t("Маятник • лабораторний","Pendulum • laboratory")
		"pendulum_inverse": return Locale.t("Маятник • ідентифікація","Pendulum • identification")
		"spring": return Locale.t("Пружина","Spring")
		"oscillator": return Locale.t("Підвіска","Suspension")
		"heat": return Locale.t("Тепловий стрижень","Heat rod")
		"plate": return Locale.t("Теплова пластина","Heat plate")
		"numerical": return Locale.t("Порівняння алгоритмів","Solver comparison")
	return Locale.model_name(kind)

func build_archive() -> void:
	selector=null
	clear_children(content)
	graph_pages=[]; graph_names=[]; graph_groups=[]
	archive_rows=[]
	for row in read_json(archive_index_path).get("runs",[]):
		if row.get("local",false) and str(row.get("path","")).begins_with("user://research_run_") and FileAccess.file_exists(str(row.path)):
			archive_rows.append(row)
	archive_rows.reverse()
	app.label(controls,Locale.t("ЗАВЕРШЕНІ ДОСЛІДЖЕННЯ","COMPLETED EXPERIMENTS"),14,Color("#45d8c7"))
	archive_system=option(controls,Locale.t("Фізична система","Physical system"),[Locale.t("Усі системи","All systems"),archive_name("pendulum"),archive_name("spring"),archive_name("oscillator"),archive_name("heat"),archive_name("plate"),archive_name("projectile"),archive_name("pendulum_inverse"),archive_name("drag"),archive_name("circuit"),archive_name("wave"),archive_name("orbit"),Locale.t("Порівняння алгоритмів","Solver comparison")])
	archive_scenario=option(controls,Locale.t("Сценарій","Scenario"),[Locale.t("Усі сценарії","All scenarios"),Locale.mode("gap"),Locale.mode("sparse"),Locale.mode("tail"),Locale.t("Ідентифікація","Identification"),Locale.t("Чисельна верифікація","Numerical verification")])
	archive_origin=option(controls,Locale.t("Походження","Origin"),[Locale.t("Поточний сеанс","Current session"),Locale.t("Усі мої запуски","All my runs")])
	archive_search=LineEdit.new(); archive_search.placeholder_text=Locale.t("Запис, дата, частка, ГВЧ","Record, date, fraction, seed"); archive_search.text_changed.connect(func(_text): filter_archive()); controls.add_child(archive_search)
	archive_list=ItemList.new(); archive_list.custom_minimum_size=Vector2(0,300); archive_list.size_flags_horizontal=Control.SIZE_EXPAND_FILL; controls.add_child(archive_list)
	archive_list.item_selected.connect(open_archive_row)
	for picker in [archive_system,archive_scenario,archive_origin]: picker.item_selected.connect(func(_i): filter_archive())
	archive_status=app.label(controls,"",12,Color("#aebccd")); archive_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	filter_archive()

func filter_archive() -> void:
	archive_list.clear(); archive_visible=[]; archive_selected=""
	for row in archive_rows:
		if archive_system.selected>0 and row.kind!=["pendulum","spring","oscillator","heat","plate","projectile","pendulum_inverse","drag","circuit","wave","orbit","numerical"][archive_system.selected-1]: continue
		if archive_scenario.selected>0 and row.scenario!=["gap","sparse","tail","","numerical"][archive_scenario.selected-1]: continue
		if archive_origin.selected==0 and str(row.get("session",""))!=session_id: continue
		var scenario: String=Locale.t("Чисельна верифікація","Numerical verification") if row.kind=="numerical" else (Locale.mode(row.scenario) if row.scenario!="" else Locale.t("Ідентифікація","Identification"))
		var label_text: String=archive_name(row.kind)+" · "+scenario+" · "+str(row.get("date",""))
		if row.kind=="numerical": label_text+=" · "+Locale.model_name(str(row.source))
		if row.kind=="pendulum": label_text+=" · "+str(row.source).replace("_first_601.csv","")
		if row.kind in ["pendulum","spring"]: label_text+=" · "+str(row.get("seed",0))
		var fraction: Variant=row.get("fraction",null)
		if fraction!=null: label_text+=" · %.0f%%"%(100.0*float(fraction))
		var query: String=archive_search.text.strip_edges().to_lower()
		if not query.is_empty() and not (label_text+" "+str(row.source)+" "+str(row.get("date",""))).to_lower().contains(query): continue
		archive_list.add_item(label_text); archive_list.set_item_tooltip(archive_list.item_count-1,str(row.source)+"\n"+str(row.id))
		archive_visible.append(row)
	archive_status.text=Locale.t("Знайдено записів: %d","Matching runs: %d")%archive_visible.size()
	last={}; export_btn.disabled=true; clear_children(content); graph_pages=[]; graph_names=[]; graph_groups=[]
	app.label(content,Locale.t("Виберіть завершений запуск","Choose a completed run") if not archive_visible.is_empty() else Locale.t("У цьому сеансі ще немає результатів. Розв’яжіть задачу або порівняйте алгоритми.","No results in this session yet. Solve a problem or compare solvers."),19).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.text=Locale.t("Лише фактично виконані локальні обчислення","Only completed local computations")

func open_archive_row(i: int) -> void:
	if i<0 or i>=archive_visible.size(): return
	var row: Dictionary=archive_visible[i]
	var d: Dictionary=read_json(str(row.path))
	if d.is_empty(): status.text=Locale.t("Файл результату не знайдено","Result file not found"); return
	archive_selected=str(row.path)
	if row.kind=="pendulum": render_empirical(d)
	elif row.kind=="spring": render_spring(d)
	elif row.kind=="numerical": render_numeric(d)
	else: render_inverse_archive(d,str(row.kind))
	var stamp: String=str(row.get("date",""))
	status.text=Locale.t("Завершений запуск • зафіксовані умови й результати","Completed run • fixed settings and results")+(" • "+stamp if not stamp.is_empty() else "")
	summary.text+="\n"+Locale.t("Ідентифікатор запису: ","Run identifier: ")+str(row.id)

func render_inverse_archive(d: Dictionary,kind: String) -> void:
	new_content(d)
	var plate: bool=d.kind in ["plate_sparse","plate_custom"]
	var rows: Array=[]
	var key: String="field_rmse_c" if d.kind=="plate_sparse" else "holdout_rmse"
	var raw: Array=d.methods if plate else d.summary
	if d.kind=="plate_custom": key="holdout_rmse_c" if raw[0].has("holdout_rmse_c") else "holdout_rmse"
	for r in raw:
		rows.append({"name":Locale.method(str(r.method)),"rmse":r.get(key),"time":r.get("time_ms"),"parameter":r.get("alpha_estimated" if plate else "estimated_parameter"),"color":method_color(str(r.method),rows.size())})
	var unit: String=Locale.t("м","m") if kind in ["oscillator","projectile","wave"] else (Locale.t("рад","rad") if kind=="pendulum_inverse" else (Locale.t("м/с","m/s") if kind=="drag" else (Locale.t("В","V") if kind=="circuit" else ("DU" if kind=="orbit" else "°C"))))
	summary.text=archive_name(kind)+"\n"+Locale.t("Збережений результат. Походження: ","Recorded result. Origin: ")+str(d.get("input_provenance",d.get("origin",Locale.t("синтетичний контроль","synthetic control"))))+"\n"+Locale.t("Оцінки параметрів і тестові метрики наведено в таблиці.","Parameter estimates and test metrics are listed in the table.")
	compare_table(Locale.t("Метрики методів","Method metrics"),Locale.t("Менша похибка — кращий результат за цієї постановки.","Lower error is better for this experiment."),rows,[{"key":"parameter","label":Locale.t("Оцінка","Estimate")},{"key":"rmse","label":"RMSE, "+unit},{"key":"time","label":Locale.t("Час, мс","Time, ms")}],"rmse" if not rows.is_empty() and rows[0].rmse!=null else "",true)
	if not plate:
		var traces: Array=[]; var train_x: Array=[]; var train_y: Array=[]; var test_x: Array=[]; var test_y: Array=[]
		for i in range(d.t.size()):
			if d.holdout[i]: test_x.append(d.t[i]); test_y.append(d.observed[i])
			else: train_x.append(d.t[i]); train_y.append(d.observed[i])
		for m in d.methods:
			var c=curve(str(m.name),m.t_dense,m.dense,method_color(str(m.name),traces.size()))
			c["initially_hidden"]=str(m.name) not in ["PINN inverse","Classical inverse"]; traces.append(c)
		traces.append(curve(Locale.t("Доступні виміри","Available measurements"),train_x,train_y,6,true)); traces.append(curve(Locale.t("Контрольні виміри","Held-out measurements"),test_x,test_y,7,true))
		var xaxis: String=Locale.t("Час, TU","Time, TU") if kind=="orbit" else Locale.t("Час, с","Time, s")
		chart(Locale.t("Реконструкція","Reconstruction"),xaxis,unit,traces)
		var errs: Array=[]
		for m in d.methods:
			var e: Array=[]
			for i in range(d.t.size()): e.append(absf(float(m.predicted[i])-float(d.observed[i])) if d.holdout[i] else null)
			var c=curve(str(m.name),d.t,e,method_color(str(m.name),errs.size()),true)
			c["initially_hidden"]=str(m.name) not in ["PINN inverse","Classical inverse"]; errs.append(c)
		chart(Locale.t("Похибка контрольних вимірів","Holdout error"),xaxis,unit,errs,false,2)
		add_error_distribution(errs,unit,xaxis)
		if d.has("profile"):
			chart(Locale.t("Профіль ідентифікації","Identification profile"),Locale.parameter(str(d.parameter)),"MSE",[curve("PINN",d.profile.x,d.profile.pinn,1),curve(Locale.t("Фізична модель","Physics model"),d.profile.classical_x,d.profile.classical,0)],true,3)
		if d.has("noise_curve"): archive_sweep(d.noise_curve,"noise","holdout_rmse",Locale.t("Стійкість до шуму","Noise robustness"),Locale.t("Шум, %","Noise, %"),unit)
		if d.has("sensor_curve"): archive_sweep(d.sensor_curve,"count","holdout_rmse",Locale.t("Вплив кількості вимірів","Measurement count effect"),Locale.t("Кількість вимірів","Number of observations"),unit)
	elif d.has("pinn_mid"):
		var maps=MAP.new(); var map_data: Dictionary=d.duplicate(true)
		if not d.has("exact_mid"):
			map_data["exact_mid"]=d.pinn_mid; map_data["skip_first"]=true; map_data["custom_data"]=true
			map_data["captions"]=["","PINN",Locale.t("Калібрована","Calibrated"),Locale.t("Без калібрування","Uncalibrated")]
		add_graph_page(Locale.t("Температурні поля","Temperature fields"),maps,1); maps.configure(map_data)
	choose_graph_page(0)

func render_preview(d: Dictionary) -> void:
	new_content(d)
	summary.text=Locale.t("Доступно %d спостережень; %d залишено тільки для незалежної перевірки.\nЦе вхідні дані, не прогноз.\nПісля запуску з'являться результати навчання й контрольні похибки.","%d observations are available; %d are reserved for independent testing.\nThese are inputs, not predictions.\nRun the experiment to obtain predictions and test errors.")%[d.available,d.held_out]
	chart(Locale.t("Доступні вимірювання","Available observations"),Locale.t("Час, с","Time, s"),Locale.t("Кут, рад","Angle, rad") if d.model=="pendulum" else Locale.t("Зміщення, м","Displacement, m"),[curve(Locale.t("Вимірювання","Observations"),d.t,d.observed,6,true)])
	var axis: String=Locale.t("Кут, рад","Angle, rad") if d.model=="pendulum" else Locale.t("Зміщення, м","Displacement, m")
	var intervals: Array=[]; var times: Array=[]
	for i in range(1,d.t.size()): times.append(d.t[i]); intervals.append(float(d.t[i])-float(d.t[i-1]))
	var coverage_x: Array=[d.get("window",[d.t[0],d.t[-1]])[0]]; var coverage_y: Array=[0]
	for i in range(d.t.size()):
		coverage_x.append(d.t[i]); coverage_y.append(i)
		coverage_x.append(d.t[i]); coverage_y.append(i+1)
	coverage_x.append(d.get("window",[d.t[0],d.t[-1]])[1]); coverage_y.append(d.t.size())
	chart(Locale.t("Часове покриття вимірювань","Temporal measurement coverage"),Locale.t("Час, с","Time, s"),Locale.t("Кількість доступних вимірів","Available observation count"),[curve(Locale.t("Доступні виміри","Available observations"),coverage_x,coverage_y,6)])
	chart(Locale.t("Інтервали між спостереженнями","Sampling intervals"),Locale.t("Час, с","Time, s"),Locale.t("Δt, с","Δt, s"),[curve(Locale.t("Інтервал","Interval"),times,intervals,6,true)],false,3)
	var scroll=ScrollContainer.new(); scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var table=VBoxContainer.new(); table.size_flags_horizontal=Control.SIZE_EXPAND_FILL; scroll.add_child(table)
	add_graph_page(Locale.t("Таблиця вхідних вимірів","Input observation table"),scroll,1)
	app.label(table,Locale.t("Час, с","Time, s")+"     |     "+axis,15)
	for i in range(d.t.size()): app.label(table,fmt(d.t[i])+"     |     "+fmt(d.observed[i]),13)
	choose_graph_page(1)
	export_btn.disabled=true
	last={}
	showing_preview=true

func open_archive_tab() -> void:
	select_mode(3)

func add_error_distribution(errors: Array,unit: String,xaxis: String="") -> void:
	var cumulative: Array=[]; var cdf: Array=[]
	for m in errors:
		var tx: Array=[]; var rms: Array=[]; var absolute: Array=[]; var ss: float=0.0
		for i in range(m.y.size()):
			if m.y[i]==null: continue
			var e: float=absf(float(m.y[i])); ss+=e*e; tx.append(m.x[i]); absolute.append(e); rms.append(sqrt(ss/tx.size()))
		if absolute.is_empty(): continue
		var c=curve(str(m.name),tx,rms,int(m.color)); c["initially_hidden"]=m.get("initially_hidden",false); cumulative.append(c)
		absolute.sort(); var fraction: Array=[]
		for i in range(absolute.size()): fraction.append(100.0*(i+1)/absolute.size())
		var ec=curve(str(m.name),absolute,fraction,int(m.color)); ec["initially_hidden"]=m.get("initially_hidden",false); cdf.append(ec)
	chart(Locale.t("Накопичена тестова RMSE","Cumulative test RMSE"),(Locale.t("Час, с","Time, s") if xaxis.is_empty() else xaxis),"RMSE, "+unit,cumulative,false,2)
	chart(Locale.t("Розподіл абсолютної похибки","Absolute error distribution"),Locale.t("Абсолютна похибка, ","Absolute error, ")+unit,Locale.t("Частка контрольних точок, %","Share of held-out points, %"),cdf,false,2)

func archive_sweep(rows: Array,xkey: String,ykey: String,title_text: String,xlabel: String,unit: String) -> void:
	var grouped: Dictionary={}; var curves: Array=[]
	for r in rows:
		if r.get(ykey)==null: continue
		if not grouped.has(r.method): grouped[r.method]={"x":[],"y":[]}
		grouped[r.method].x.append(float(r[xkey])*100.0 if xkey=="noise" else r[xkey]); grouped[r.method].y.append(r[ykey])
	for name in grouped: curves.append(curve(str(name),grouped[name].x,grouped[name].y,method_color(str(name),curves.size())))
	if not curves.is_empty(): chart(title_text,xlabel,"RMSE, "+unit,curves,true,3)


func render_local_repeats() -> void:
	var kind: String="pendulum" if selector.selected==0 else "spring"
	var groups: Dictionary={}
	for row in read_json(archive_index_path).get("runs",[]):
		if row.get("kind","")!=kind or not row.get("local",false) or str(row.get("session",""))!=session_id: continue
		var d: Dictionary=read_json(str(row.get("path","")))
		if d.is_empty(): continue
		var cfg: Dictionary=(d.report.settings if kind=="pendulum" else d.settings).duplicate(true)
		var seed: int=int(cfg.get("seed",0)); cfg.erase("seed")
		var observed: Array=[]; var mask: Array=[]; var times: Array=[]
		var a: Variant=null; var b: Variant=null; var valid: bool=true
		var protocol: String="spring"
		var omega: Array=[]
		if kind=="pendulum":
			times=d.predictions.t_s; observed=d.predictions.angle_measured_rad; mask=d.predictions.split
			protocol=str(d.report.get("protocol_version","historical"))
			omega=d.predictions.get("omega_measured_rad_s",[])
			valid=bool(d.report.get("baseline_optimizer_success",false))
			var strong: bool=false
			for metric in d.report.metrics:
				if metric.method=="ODE + effective length": strong=true
			for metric in d.report.metrics:
				if metric.method=="PINN": a=metric.rmse_rad
				elif metric.method==("ODE + effective length" if strong else "Calibrated ODE"):
					b=metric.rmse_rad
					valid=bool(metric.get("optimizer_success",valid))
		else:
			times=d.t; observed=d.observed; mask=d.holdout
			valid=bool(d.get("classical_converged",false))
			for metric in d.summary:
				if metric.method=="PINN inverse": a=metric.holdout_rmse
				elif metric.method=="Classical inverse": b=metric.holdout_rmse
		if a==null or b==null or not valid: continue
		var key: String=JSON.stringify([cfg,times,observed,mask,omega,protocol]).sha256_text()
		if not groups.has(key): groups[key]=[]
		groups[key].append({"seed":seed,"pinn":float(a),"physics":float(b),"date":str(row.get("date",""))})
	new_content({"kind":"local_repeats","system":kind,"groups":groups})
	var rows: Array=[]; var paired: Array=[]; var group_no: int=0
	for group_key in groups:
		var runs: Array=groups[group_key]
		var seeds: Dictionary={}
		for r in runs: seeds[r.seed]=true
		if runs.size()<2: continue
		group_no+=1
		var pin: Array=[]; var phy: Array=[]
		for r in runs:
			pin.append(r.pinn); phy.append(r.physics)
			paired.append({"name":Locale.t("Група %d • ГВЧ %d","Group %d • seed %d")%[group_no,r.seed],"pinn":r.pinn,"physics":r.physics,"color":1})
		rows.append({"name":Locale.t("Група %d • %d запусків / %d початкових станів","Group %d • %d runs / %d seeds")%[group_no,runs.size(),seeds.size()],"pinn":median(pin),"physics":median(phy),"spread":float(pin.max())-float(pin.min()),"color":1})
	var unit: String=Locale.t("рад","rad") if kind=="pendulum" else Locale.t("м","m")
	summary.text=Locale.t("Порівняння запусків поточного сеансу. Групи мають ідентичні спостереження, контрольні точки та параметри (крім початкового числа ГВЧ).\n","Comparison of completed runs in this session. Groups have identical observations, holdout points and settings (except the seed).\n")+Locale.t("Зіставних груп: %d. Якщо груп немає, повторіть один і той самий дослід з незмінними вимірами та параметрами.","Matched groups: %d. If none exist, repeat an experiment with unchanged observations and settings.")%rows.size()
	status.text=Locale.t("Повторюваність • власні обчислення","Repeatability • your computations")
	if not rows.is_empty():
		var columns: Array=[{"key":"pinn","label":"PINN, "+unit},{"key":"physics","label":Locale.t("Калібрована модель, ","Calibrated model, ")+unit}]
		compare_table(Locale.t("Медіани та розкид","Medians and spread"),Locale.t("Медіани RMSE і розмах PINN. Не є незалежними фізичними експериментами.","Median RMSE and PINN range. These are not independent physical experiments."),rows,columns+[{"key":"spread","label":Locale.t("Розмах, ","Range, ")+unit}],"",false,2)
		compare_table(Locale.t("Окремі запуски","Individual runs"),Locale.t("Точні тестові похибки для зіставних запусків.","Exact held-out errors for matched runs."),paired,columns,"",false,3)
	export_btn.disabled=true
	choose_graph_page(0)
