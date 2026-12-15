extends Window

const PLOT=preload("res://scripts/Plot.gd")
const FIELD=preload("res://scripts/ThermalField.gd")
const API="http://127.0.0.1:8771"
var app: Control
var http: HTTPRequest
var tabs: TabContainer
var cmp_parameter: OptionButton
var cmp_count: SpinBox
var cmp_plot: Control
var cmp_text: Label
var cmp_mode: OptionButton
var cmp_data: Dictionary={}
var inv_plot: Control
var profile_plot: Control
var inv_text: Label
var noise: SpinBox
var measurement: CheckButton
var plate_page: VBoxContainer
var plate_alpha: SpinBox
var plate_amplitude: SpinBox
var plate_ambient: SpinBox
var plate_field: Control
var plate_seek: HSlider
var plate_text: Label
var plate_loss: Control
var plate_view: OptionButton
var plate_inputs: HBoxContainer
var plate_time_row: HBoxContainer
var plate_time_label: Label
var plate_export: Button
var run_buttons:Array[Button]=[]
var pending:=""
var inverse_data:Dictionary={}
var last_model:=""
var compare_keys:Array=[]
var inverse_map:Dictionary={"projectile":["gravity",1],"oscillator":["damping",0],"pendulum":["length",0],"heat":["diffusivity",32],"drag":["drag",1],"circuit":["resistance",0],"wave":["wave_speed",32],"orbit":["mu",1]}

func build(owner_app: Control) -> void:
	app=owner_app
	title=Locale.t("PINN RESEARCH • ЦЕНТР ДОСЛІДЖЕНЬ","PINN RESEARCH • RESEARCH CENTRE")
	min_size=Vector2i(920,580)
	transient=true
	exclusive=true
	close_requested.connect(hide)
	var root:=VBoxContainer.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left=14
	root.offset_right=-14
	root.offset_top=12
	root.offset_bottom=-12
	root.add_theme_constant_override("separation",6)
	tabs=TabContainer.new()
	tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL
	root.add_child(tabs)
	var compare:=VBoxContainer.new()
	compare.name=Locale.t("Порівняння сценаріїв","Scenario comparison")
	tabs.add_child(compare)
	app.label(compare,Locale.t("Чисельний параметричний експеримент","Parametric numerical experiment"),22)
	app.label(compare,Locale.t("Виберіть параметр: незалежні PINN-прогнози та еталони на спільній часовій сітці.","Select a parameter: independent PINN predictions and references on a common time grid."),13,Color("#9aa9bb"))
	var cr:HBoxContainer=app.hbox(compare,8)
	cmp_parameter=OptionButton.new()
	cr.add_child(cmp_parameter)
	cmp_count=app.spin(cr,Locale.t("Сценарії","Scenarios"),2,5,3,1)
	cmp_mode=OptionButton.new()
	for name in ["PINN",Locale.t("Еталон","Reference"),Locale.t("Похибка","Error")]: cmp_mode.add_item(name)
	cmp_mode.item_selected.connect(func(_i): if not cmp_data.is_empty(): show_compare(cmp_data))
	cr.add_child(cmp_mode)
	run_buttons.append(app.button(cr,Locale.t("Обчислити серію PINN","Evaluate PINN series"),request_compare,true))
	cmp_plot=PLOT.new()
	cmp_plot.custom_minimum_size=Vector2(850,290)
	cmp_plot.size_flags_vertical=Control.SIZE_EXPAND_FILL
	compare.add_child(cmp_plot)
	cmp_text=app.label(compare,Locale.t("Виберіть параметр і запустіть серію.","Select a parameter and run the series."),13)
	cmp_text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var inv:=VBoxContainer.new()
	inv.name=Locale.t("Зворотна задача","Inverse problem")
	tabs.add_child(inv)
	app.label(inv,Locale.t("Визначення невідомого параметра","Unknown parameter identification"),22)
	app.label(inv,Locale.t("PINN підбирає параметр за видимими точками; без CSV спостереження синтетичні. Кожна четверта точка прихована.","PINN fits a parameter using available points; without CSV the observations are synthetic. Every fourth point is held out."),13,Color("#9aa9bb"))
	var ir:HBoxContainer=app.hbox(inv,8)
	noise=app.spin(ir,Locale.t("Шум, %","Noise, %"),0,10,1,.1)
	measurement=CheckButton.new()
	measurement.text=Locale.t("Використати імпорт CSV","Use imported CSV")
	ir.add_child(measurement)
	run_buttons.append(app.button(ir,Locale.t("Відновити параметр","Recover parameter"),request_inverse,true))
	app.button(ir,Locale.t("Готовий тест","Recorded test"),show_inverse_demo)
	var plots:HBoxContainer=app.hbox(inv,8)
	plots.size_flags_vertical=Control.SIZE_EXPAND_FILL
	inv_plot=PLOT.new()
	inv_plot.custom_minimum_size=Vector2(415,290)
	inv_plot.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	plots.add_child(inv_plot)
	profile_plot=PLOT.new()
	profile_plot.custom_minimum_size=Vector2(415,290)
	profile_plot.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	plots.add_child(profile_plot)
	inv_text=app.label(inv,Locale.t("Підготуйте синтетичний експеримент або власні виміри.","Prepare a synthetic experiment or your own measurements."),14)
	inv_text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var plate:=VBoxContainer.new()
	plate_page=plate
	plate.add_theme_constant_override("separation",10)
	plate.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	plate.size_flags_vertical=Control.SIZE_EXPAND_FILL
	plate.name=Locale.t("2D теплова пластина","2D heat plate")
	tabs.add_child(plate)
	app.label(plate,Locale.t("Теплова пластина / пряме моделювання","Heat plate / forward modelling"),24)
	var explanation: Label=app.label(plate,Locale.t("Прогноз PINN. Підключіть датчики з оберненого досліду або CSV для перевірки.","PINN prediction. Attach inverse experiment sensors or CSV for validation."),13)
	explanation.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	app.label(plate,Locale.t("Tₜ = α(Tₓₓ + Tᵧᵧ)  ·  x,y ∈ [0,1]  ·  тверді початкові й граничні умови","Tₜ = α(Tₓₓ + Tᵧᵧ)  ·  x,y ∈ [0,1]  ·  hard initial and boundary conditions"),14,Color("#45d8c7"))
	plate_inputs=app.hbox(plate,12)
	plate_alpha=plate_input(plate_inputs,Locale.t("Температуропровідність α (норм.)","Normalized diffusivity α"),.03,.15,.09,.005)
	plate_amplitude=plate_input(plate_inputs,Locale.t("Початкова амплітуда, °C","Initial amplitude, °C"),20,120,80,1)
	plate_ambient=plate_input(plate_inputs,Locale.t("Температура меж, °C","Boundary temperature, °C"),10,35,20,1)
	var go: Button=app.button(plate_inputs,Locale.t("Розрахувати поле","Calculate field"),request_plate,true)
	go.size_flags_vertical=Control.SIZE_SHRINK_END
	go.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	go.clip_text=true
	go.tooltip_text=go.text
	run_buttons.append(go)
	var views: HBoxContainer=app.hbox(plate,8)
	app.section(views,Locale.t("РЕЗУЛЬТАТ","RESULT"))
	plate_view=OptionButton.new()
	plate_view.add_item(Locale.t("Температурне поле PINN","PINN temperature field"))
	plate_view.add_item(Locale.t("Збіжність навчання PINN","PINN training convergence"))
	plate_view.add_item(Locale.t("Чисельна перевірка","Numerical verification"))
	plate_view.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	plate_view.fit_to_longest_item=false
	plate_view.clip_text=true
	views.add_child(plate_view)
	plate_view.item_selected.connect(set_plate_view)
	app.button(views,Locale.t("Виміри ± похибка","Observations ± uncertainty"),func(): app.direct_experiment.open_for_model(),true)
	app.button(views,Locale.t("Останній дослід","Latest experiment"),func(): app.attach_latest_experiment())
	plate_export=app.button(views,Locale.t("Експорт JSON","Export JSON"),export_plate)
	plate_export.disabled=true
	plate_field=FIELD.new()
	plate_field.custom_minimum_size=Vector2(0,275)
	plate_field.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	plate_field.size_flags_vertical=Control.SIZE_EXPAND_FILL
	plate.add_child(plate_field)
	plate_loss=PLOT.new()
	plate_loss.custom_minimum_size=Vector2(0,275)
	plate_loss.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	plate_loss.size_flags_vertical=Control.SIZE_EXPAND_FILL
	plate.add_child(plate_loss)
	plate_time_row=app.hbox(plate,8)
	plate_time_label=app.label(plate_time_row,Locale.t("Нормований час: 0.000","Normalized time: 0.000"),13)
	plate_seek=HSlider.new()
	plate_seek.min_value=0
	plate_seek.max_value=1
	plate_seek.step=.025
	plate_seek.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	plate_seek.value_changed.connect(update_plate_time)
	plate_time_row.add_child(plate_seek)
	plate_text=app.label(plate,Locale.t("Завантаження моделі пластини…","Loading plate model…"),13)
	plate_text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	set_plate_view(0)
	for field in [plate_alpha,plate_amplitude,plate_ambient]: field.value_changed.connect(mark_plate_dirty)
	var footer:HBoxContainer=app.hbox(root)
	var export_button:Button=app.button(footer,Locale.t("Експорт результату JSON","Export result JSON"),export_research)
	export_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	app.button(footer,Locale.t("Закрити","Close"),hide)
	http=HTTPRequest.new()
	http.timeout=60
	add_child(http)
	http.request_completed.connect(response)

func plate_input(parent: Control,caption: String,lo: float,hi: float,value: float,step: float) -> SpinBox:
	var group: VBoxContainer=app.vbox(parent,4)
	group.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var lab: Label=app.label(group,caption,12,Color("#aebccd"))
	lab.clip_text=true
	lab.tooltip_text=caption
	var sp:=SpinBox.new()
	sp.min_value=lo; sp.max_value=hi; sp.step=step; sp.value=value
	sp.custom_minimum_size=Vector2(100,34)
	sp.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	group.add_child(sp)
	return sp

func mark_plate_dirty(_v: float) -> void:
	if plate_field.data.is_empty(): return
	var d: Dictionary=plate_field.data
	if absf(plate_alpha.value-float(d.alpha))>1e-8 or absf(plate_amplitude.value-float(d.amplitude))>1e-8 or absf(plate_ambient.value-float(d.ambient))>1e-8:
		if is_instance_valid(app.direct_experiment) and app.direct_plate_active: app.direct_experiment.invalidate_trace()
		plate_text.text=Locale.t("Параметри змінено. Поля показують останній розрахунок: α=%.3f, A=%.1f °C, T₀=%.1f °C. Натисніть «Розрахувати поле».","Parameters changed. Fields show the last calculation: α=%.3f, A=%.1f °C, T₀=%.1f °C. Select Calculate field.")%[float(d.alpha),float(d.amplitude),float(d.ambient)]
	else:
		show_plate(d)

func set_plate_view(i: int) -> void:
	plate_field.visible=i!=1
	plate_field.show_reference=i==2
	plate_field.queue_redraw()
	plate_time_row.visible=i!=1
	plate_loss.visible=i==1
	if not plate_field.data.is_empty(): update_plate_summary(plate_field.data)

func update_plate_time(v: float) -> void:
	plate_field.set_time(v)
	var t: float=v
	if not plate_field.data.is_empty():
		var ts: Array=plate_field.data.t
		if not ts.is_empty(): t=float(ts[clampi(roundi(v*(ts.size()-1)),0,ts.size()-1)])
	plate_time_label.text=Locale.t("Нормований час: %.3f","Normalized time: %.3f")%t

func open_center(tab_index:int=0) -> void:
	if tab_index==2:
		app.show_direct_plate()
		return
	if last_model!=app.model:
		cmp_data={}
		inverse_data={}
		cmp_plot.configure([],Locale.t("Порівняння сценаріїв","Scenario comparison"))
		inv_plot.configure([],Locale.t("Спостереження / PINN","Observations / PINN"))
		profile_plot.configure([],Locale.t("Профіль функції втрат","Loss profile"))
		cmp_text.text=Locale.t("Виберіть параметр і запустіть серію.","Select a parameter and run the series.")
	last_model=app.model
	cmp_parameter.clear()
	compare_keys=[]
	for k in app.specs[app.model].defaults:
		if k!="duration":
			compare_keys.append(k)
			cmp_parameter.add_item(app.field_names.get(k,k))
	var im: Array=inverse_map[app.model]
	var channel_name:String=Locale.t("центр поля (x=0.5)","Field centre (x=0.5)") if app.field_model() else str(app.data.labels[im[1]])
	inv_text.text=Locale.t("Відновлюється: %s. Канал: %s. Решта параметрів відомі.","Estimating: %s. Channel: %s. Other parameters are known.")%[app.field_names.get(im[0],im[0]),channel_name]
	if app.model=="projectile":
		inv_text.text+=Locale.t(" Використовується вільний політ до першого удару, без контакту."," Free flight until first impact; no contacts.")
		cmp_text.text=Locale.t("Порівняння вільних траєкторій до землі (без контактів).","Free trajectories to the ground (no contacts).")
	tabs.current_tab=tab_index
	if DisplayServer.get_name()!="headless":
		size=Vector2i(1000,650)
		popup_centered(Vector2i(1000,650))

func submit(kind:String, payload:Dictionary) -> void:
	if not pending.is_empty(): return
	pending=kind
	for b in run_buttons: b.disabled=true
	var err:=http.request(API+"/"+kind,PackedStringArray(["Content-Type: application/json"]),HTTPClient.METHOD_POST,JSON.stringify(payload))
	if err!=OK:
		finish_error(Locale.t("Не вдалося запустити запит.","Unable to start request."))

func request_compare() -> void:
	var key:String=compare_keys[cmp_parameter.selected]
	var limits:Array=app.specs[app.model].limits[key]
	var vals:Array=[]
	var count:=int(cmp_count.value)
	for i in range(count): vals.append(lerpf(limits[0],limits[1],float(i)/(count-1)))
	var j:int=[32,16,48][app.channel] if app.field_model() else app.channel
	cmp_text.text=Locale.t("Обчислення сценаріїв…","Computing scenarios…")
	submit("compare",{"model":app.model,"params":app.params(),"parameter":key,"values":vals,"channel":j})

func request_inverse() -> void:
	var payload:Dictionary={"model":app.model,"params":app.params(),"noise":noise.value/100.0}
	if measurement.button_pressed:
		var j:int=[32,16,48][app.channel] if app.field_model() else app.channel
		if j!=inverse_map[app.model][1] or app.measured.size()<8 or app.measured.size()>512:
			inv_text.text=Locale.t("CSV: потрібні 8–512 точок саме каналу з інструкції. Перевірте канал.","CSV: 8–512 points required for the specified channel. Check the channel.")
			return
		var values:Array=[]
		for v in app.measured: values.append([v.x,v.y])
		payload.observations=values
	inv_text.text=Locale.t("Пошук параметра через багато PINN-прогнозів…","Searching parameter through PINN evaluations…")
	submit("inverse",payload)

func prepare_plate() -> void:
	if not plate_field.data.is_empty(): return
	var demo: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://demo/plate2d.json"))
	if demo is Dictionary:
		plate_alpha.value=demo.alpha; plate_amplitude.value=demo.amplitude; plate_ambient.value=demo.ambient
		show_plate(demo)

func export_plate() -> void:
	if plate_field.data.is_empty(): return
	var path: String="user://plate_"+str(Time.get_unix_time_from_system()).replace(".","_")+".json"
	var f=FileAccess.open(path,FileAccess.WRITE)
	if f==null:
		plate_text.text=Locale.t("Не вдалося зберегти файл.","Unable to save file.")
		return
	f.store_string(JSON.stringify(plate_field.data,"  ")); f.close()
	plate_text.text=Locale.t("Збережено: ","Saved: ")+ProjectSettings.globalize_path(path)

func request_plate() -> void:
	if not pending.is_empty(): return
	plate_text.text=Locale.t("Обчислення просторово-часового поля…","Computing space-time field…")
	submit("plate",{"alpha":plate_alpha.value,"amplitude":plate_amplitude.value,"ambient":plate_ambient.value})

func show_inverse_demo()->void:
	var demo:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://demo/inverse_demo.json"))
	if demo is Dictionary and demo.has(app.model):
		show_inverse(demo[app.model])
	else:
		inv_text.text=Locale.t("Готовий тест недоступний.","Recorded test unavailable.")

func finish_error(msg:String) -> void:
	if pending=="compare": cmp_text.text=msg
	elif pending=="inverse": inv_text.text=msg
	else: plate_text.text=msg
	pending=""
	for b in run_buttons: b.disabled=false

func response(_result:int,code:int,_headers:PackedStringArray,body:PackedByteArray) -> void:
	var value:Variant=JSON.parse_string(body.get_string_from_utf8())
	if code!=200 or not value is Dictionary:
		finish_error(Locale.t("API недоступний або некоректні параметри. Запустіть start.command.","Local solver unavailable or invalid parameters. Run start.command."))
		return
	if pending=="compare": show_compare(value)
	elif pending=="inverse": show_inverse(value)
	else: show_plate(value)
	pending=""
	for b in run_buttons: b.disabled=false

func show_compare(value:Dictionary) -> void:
	cmp_data=value
	var lines:Array=[]
	var txt:=""
	var i:=0
	for c in value.cases:
		if cmp_mode.selected==0: lines.append(c.pinn)
		elif cmp_mode.selected==1: lines.append(c.reference)
		else:
			var errors:Array=[]
			for j in range(c.pinn.size()): errors.append(absf(float(c.pinn[j])-float(c.reference[j])))
			lines.append(errors)
		i+=1
		txt+="%d. %s = %.4f • RMSE %s • max |Δ| %s\n"%[i,value.parameter,float(c.value),app.sci(float(c.rmse)),app.sci(float(c.max_error))]
	cmp_plot.duration=float(value.t[-1])
	cmp_plot.time_unit="TU" if value.model=="orbit" else Locale.t("с","s")
	cmp_plot.configure(lines,["PINN",Locale.t("Еталон","Reference"),Locale.t("Абсолютна похибка","Absolute error")][cmp_mode.selected]+Locale.t(" • сценарії 1–%d"," • scenarios 1–%d")%lines.size())
	cmp_text.text=txt

func show_inverse(value:Dictionary) -> void:
	inverse_data=value
	inv_plot.duration=float(value.t[-1])
	inv_plot.x_start=float(value.t[0])
	inv_plot.x_values=value.t
	inv_plot.axis_override=true
	inv_plot.time_unit="TU" if value.model=="orbit" else Locale.t("с","s")
	inv_plot.configure([value.observed,value.predicted],Locale.t("Спостереження / відновлений PINN","Observations / reconstructed PINN"))
	var losses:Array=[]
	for q in value.profile: losses.append(q[1])
	profile_plot.x_start=float(value.bounds[0])
	profile_plot.duration=float(value.bounds[1])
	profile_plot.axis_override=true
	profile_plot.time_unit=value.parameter
	profile_plot.configure([losses],Locale.t("Профіль функції втрат (log₁₀ MSE)","Loss profile (log₁₀ MSE)"),true)
	var truth_text:String=Locale.t("Невідоме (CSV)","Unknown (CSV)") if value["true"]==null else Locale.t("%.6f • похибка %.3f%%","%.6f • error %.3f%%")%[float(value["true"]),float(value.relative_error_percent)]
	inv_text.text=Locale.t("Параметр %s: %.6f    |    Істина: %s\nRMSE підбору: %s (%d)    |    RMSE незалежної перевірки: %s (%d)\nДжерело: %s • %d оцінювань PINN%s","Parameter %s: %.6f    |    Truth: %s\nFit RMSE: %s (%d)    |    Holdout RMSE: %s (%d)\nSource: %s • %d PINN evaluations%s")%[value.parameter,float(value.estimated),truth_text,app.sci(float(value.train_rmse)),int(value.train_count),app.sci(float(value.holdout_rmse)),int(value.holdout_count),value.origin,int(value.evaluations),Locale.t(" • слабка ідентифікованість!"," • weak identifiability!") if value.weak_identifiability else ""]

func show_plate(value:Dictionary) -> void:
	plate_field.configure(value)
	if is_instance_valid(app.direct_experiment) and app.direct_plate_active: app.direct_experiment.set_trace("plate",value)
	update_plate_time(plate_seek.value)
	plate_export.disabled=false
	update_plate_summary(value)
	plate_loss.configure([value.training.loss],Locale.t("Навчання 2D PINN • log₁₀ MSE","2D PINN training • log₁₀ MSE"),true)

func update_plate_summary(value: Dictionary) -> void:
	if plate_view.selected==2:
		plate_text.text=Locale.t("L2 %.3f%%  •  RMSE %.4f °C  •  Max |Δ| %.4f °C  •  %.1f мс\n%d точок нев’язки • MSE PDE %s • пряме навчання без еталонних полів","L2 %.3f%%  •  RMSE %.4f °C  •  Max |Δ| %.4f °C  •  %.1f ms\n%d residual points • PDE MSE %s • direct training without reference fields")%[float(value.relative_l2)*100,float(value.rmse_c),float(value.max_error_c),float(value.inference_ms),int(value.training.training_points),app.sci(float(value.training.residual_mse))]
	else:
		plate_text.text=Locale.t("Прогноз PINN · %.1f мс · %d точок колокації · MSE фізичної нев’язки %s. Підключіть виміри для експериментальної перевірки.","PINN prediction · %.1f ms · %d collocation samples · physics residual MSE %s. Attach measurements for experimental verification.")%[float(value.inference_ms),int(value.training.training_points),app.sci(float(value.training.residual_mse))]

func export_research() -> void:
	var value:Dictionary=cmp_data if tabs.current_tab==0 else inverse_data
	if value.is_empty(): return
	var f:=FileAccess.open("user://research_result.json",FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(value,"  "))
