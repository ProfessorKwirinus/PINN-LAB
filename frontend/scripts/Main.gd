extends Control

const WORLD = preload("res://scripts/LabWorld.gd")
const PLOT = preload("res://scripts/Plot.gd")
const API := "http://127.0.0.1:8771"
const RESEARCH=preload("res://scripts/ResearchPanel.gd")
const INVERSE_LAB=preload("res://scripts/InverseLab.gd")
const EVIDENCE_LAB=preload("res://scripts/EvidenceLab.gd")
const TEAL := Color("#45d8c7")
const GOLD := Color("#ffbd6c")
const MUTED := Color("#9aa9bb")
const BG := Color("#0d1116")
const PANEL := Color("#181e26")
const STROKE := Color("#303a45")
const WHITE := Color("#f1f5f9")
var model := "projectile"
var specs: Dictionary = {
	"projectile":{"title":Locale.t("Балістика","Projectile motion"),"subtitle":Locale.t("Рух тіла під дією тяжіння","Motion under gravity"),"equation":"x′′ = 0     y′′ = −g","defaults":{"speed":10.0,"angle":48.0,"gravity":9.81,"height":.5},"limits":{"speed":[3,20],"angle":[15,75],"gravity":[1.62,15],"height":[.2,2]}},
	"oscillator":{"title":Locale.t("Осцилятор","Oscillator"),"subtitle":Locale.t("Згасаючі пружинні коливання","Damped spring oscillations"),"equation":"m x′′ + c x′ + k x = 0","defaults":{"mass":1.0,"stiffness":4.0,"damping":.35,"amplitude":1.5,"duration":6.0},"limits":{"mass":[.5,3],"stiffness":[1,8],"damping":[0,1.5],"amplitude":[.3,2],"duration":[2,8]}},
	"pendulum":{"title":Locale.t("Маятник","Pendulum"),"subtitle":Locale.t("Нелінійна механічна система","Nonlinear mechanical system"),"equation":"θ′′ + (g/L) sin θ = 0","defaults":{"length":2.3,"angle":55.0,"gravity":9.81,"duration":6.0},"limits":{"length":[1,3],"angle":[10,85],"gravity":[1.62,15],"duration":[2,8]}},
	"heat":{"title":Locale.t("Теплопровідність","Heat conduction"),"subtitle":Locale.t("Температурне поле вздовж стрижня 30 мм","Temperature field along a 30 mm rod"),"equation":"∂T/∂t = α ∂²T/∂x²","defaults":{"diffusivity":1.1,"amplitude":65.0,"ambient":20.0,"duration":2.0},"limits":{"diffusivity":[.2,2.0],"amplitude":[20,100],"ambient":[10,35],"duration":[.5,3]}},
	"drag":{"title":Locale.t("Опір повітря","Air resistance"),"subtitle":Locale.t("Вертикальний політ із квадратичним опором","Vertical motion with quadratic drag"),"equation":"m v′ = mg − b v|v|","defaults":{"mass":1.2,"drag":.06,"gravity":9.81,"initial_speed":0.,"duration":4.},"limits":{"mass":[.5,4],"drag":[.005,.12],"gravity":[1.62,15],"initial_speed":[0,12],"duration":[1,5]}},
	"circuit":{"title":Locale.t("RC-коло","RC circuit"),"subtitle":Locale.t("Зарядження конденсатора у електричному колі","Capacitor charging in an electrical circuit"),"equation":"RC V′ = Vₛ − V","defaults":{"resistance":1.,"capacitance":1.,"voltage":12.,"initial_fraction":.05,"duration":5.},"limits":{"resistance":[.5,2],"capacitance":[.5,2],"voltage":[3,24],"initial_fraction":[0,.8],"duration":[1,8]}},
	"wave":{"title":Locale.t("Хвиля","Wave"),"subtitle":Locale.t("Стояча хвиля на струні, одна просторова мода","Standing wave on a string, one spatial mode"),"equation":"∂²u/∂t² = c² ∂²u/∂x²","defaults":{"wave_speed":.8,"amplitude":.7,"duration":5.},"limits":{"wave_speed":[.25,1.5],"amplitude":[.1,1],"duration":[1,8]}},
	"orbit":{"title":Locale.t("Орбітальна механіка","Orbital mechanics"),"subtitle":Locale.t("Супутник у центральному гравітаційному полі","Satellite in a central gravitational field"),"equation":"r′′ = −μr / |r|³","defaults":{"radius":2.,"mu":1.,"velocity_ratio":.95,"duration":12.},"limits":{"radius":[1.5,2.5],"mu":[.6,1.4],"velocity_ratio":[.82,1.12],"duration":[2,18]}}
}
var field_names := {"speed":Locale.t("Швидкість (м/с)","Speed (m/s)"),"angle":Locale.t("Кут (°)","Angle (°)"),"gravity":Locale.t("Гравітація (м/с²)","Gravity (m/s²)"),"height":Locale.t("Висота (м)","Height (m)"),"mass":Locale.t("Маса (кг)","Mass (kg)"),"stiffness":Locale.t("Жорсткість (Н/м)","Stiffness (N/m)"),"damping":Locale.t("Демпфування","Damping"),"amplitude":Locale.t("Амплітуда","Amplitude"),"duration":Locale.t("Тривалість (с)","Duration (s)"),"length":Locale.t("Довжина (м)","Length (m)"),"diffusivity":Locale.t("α (10⁻⁴ м²/с)","α (10⁻⁴ m²/s)"),"ambient":Locale.t("Середовище (°C)","Ambient temperature (°C)")}
var data: Dictionary = {}
var contact_toggle: CheckButton
var impact_button: Button
var world: Node3D
var view: SubViewportContainer
var title: Label
var subtitle: Label
var equation: Label
var status: Label
var source: Label
var live: Label
var metrics: Label
var detail: Label
var time_label: Label
var seek: HSlider
var progress: ProgressBar
var fields: VBoxContainer
var field_controls: Dictionary = {}
var nav: Dictionary = {}
var train_button: Button
var demo_button: Button
var play_button: Button
var history_button: Button
var epochs: SpinBox
var seed_input: SpinBox
var chart: Control
var loss_chart: Control
var client: HTTPRequest
var job := ""
var request_kind := ""
var loading := false
var playing := false
var time := 0.0
var speed := 1.0
var poll := 0.0
var suppress_seek := false
var history_dialog: AcceptDialog
var history_list: ItemList
var history_ids: Array = []
var current_sample := -1
var chart_kind := 0
var channel := 0
var chart_selector: OptionButton
var channel_selector: OptionButton
var tour := false
var tour_time := 0.0
var tour_index := 0
var tour_models := ["projectile","oscillator","pendulum","heat"]
var manifest: Dictionary={}
var model_selector: OptionButton
var predict_button: Button
var general_button: Button
var report_button: Button
var count_steps: SpinBox
var sweep_count: SpinBox
var sweep_button: Button
var info: Label
var dirty_params := false
var editing_params := false
var auto_predict: CheckButton
var change_wait := 0.0
var report_dialog: AcceptDialog
var report_text: RichTextLabel
var save_next := false
var tour_extended := false
var tour_contact:=false
var compare_values: Array[Label]=[]
var measurement_card: PanelContainer
var measurement_dialog: FileDialog
var measured_note: Label
var measured: Array[Vector2]=[]
var force_readout: Label
var forces_toggle: Button
var focus_toggle: Button
var inspector_tabs: TabContainer
var research: Window
var inverse_lab: Control
var scientific_lab: Control
var evidence_lab: Control
var direct_workspace: Control
var direct_center: Control
var direct_inspector: Control
var direct_plate_panel: Control
var plate_nav: Button
var direct_plate_active: bool=false
var workspace_mode: String="direct"
var workspace_buttons: Dictionary={}
var parameter_sliders: Dictionary={}
var camera_selector: OptionButton
var direct_experiment: AcceptDialog
var replay_button: Button
var replay_note: Label
var reference_toggle: Button
var reference_legend: Label
var reference_visible: bool=false
var compare_cards: Array[PanelContainer]=[]

func field_model() -> bool:
	return model in ["heat","wave"]

func style(fill: Color, border: Color, radius: int = 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 9
	s.content_margin_bottom = 9
	return s

func label(parent: Control, value: String, font_size: int = 15, color: Color = WHITE) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_font_size_override("font_size",font_size)
	l.add_theme_color_override("font_color",color)
	parent.add_child(l)
	return l

func section(parent: Control, value: String) -> Label:
	return label(parent,value,12,MUTED)

func vbox(parent: Control, separation: int = 8) -> VBoxContainer:
	var c := VBoxContainer.new()
	c.add_theme_constant_override("separation",separation)
	parent.add_child(c)
	return c

func hbox(parent: Control, separation: int = 8) -> HBoxContainer:
	var c := HBoxContainer.new()
	c.add_theme_constant_override("separation",separation)
	parent.add_child(c)
	return c

func panel(parent: Control, width: int = 0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel",style(PANEL,STROKE))
	p.custom_minimum_size.x = width
	parent.add_child(p)
	return p

func button(parent: Control, text: String, action: Callable, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 36
	b.add_theme_stylebox_override("normal",style(Color("#17675f") if primary else Color("#202831"),Color("#3aab9a") if primary else STROKE,7))
	b.add_theme_stylebox_override("hover",style(Color("#227e72") if primary else Color("#303b47"),TEAL if primary else MUTED,7))
	b.add_theme_stylebox_override("pressed",style(Color("#19433f"),TEAL,7))
	b.add_theme_font_size_override("font_size",13)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func split_line(parent: Control) -> void:
	parent.add_child(HSeparator.new())

func _ready() -> void:
	var design:=Theme.new()
	design.default_font_size=14
	design.set_stylebox("panel","PopupMenu",style(Color("#14263a"),STROKE,8))
	design.set_stylebox("hover","PopupMenu",style(Color("#174b58"),TEAL,5))
	design.set_stylebox("normal","OptionButton",style(Color("#0b1626"),STROKE,7))
	design.set_stylebox("hover","OptionButton",style(Color("#19384a"),TEAL,7))
	design.set_stylebox("pressed","OptionButton",style(Color("#174b58"),TEAL,7))
	design.set_stylebox("panel","AcceptDialog",style(PANEL,STROKE,10))
	design.set_stylebox("embedded_border","Window",style(PANEL,STROKE,10))
	design.set_stylebox("normal","LineEdit",style(Color("#0a1525"),STROKE,5))
	design.set_stylebox("focus","LineEdit",style(Color("#10283c"),TEAL,5))
	design.set_stylebox("background","ProgressBar",style(Color("#0b1728"),STROKE,5))
	design.set_stylebox("fill","ProgressBar",style(Color("#218c7c"),TEAL,5))
	design.set_color("font_color","Label",WHITE)
	design.set_color("font_color","PopupMenu",WHITE)
	theme=design
	field_names.merge({"drag":Locale.t("Опір b (кг/м)","Drag b (kg/m)"),"initial_speed":Locale.t("Поч. швидкість (м/с)","Initial speed (m/s)"),"resistance":Locale.t("Опір (кОм)","Resistance (kΩ)"),"capacitance":Locale.t("Ємність (мФ)","Capacitance (mF)"),"voltage":Locale.t("Джерело (В)","Supply (V)"),"initial_fraction":Locale.t("Початковий заряд","Initial charge fraction"),"wave_speed":Locale.t("Швидкість хвилі (м/с)","Wave speed (m/s)"),"radius":Locale.t("Радіус (DU)","Radius (DU)"),"mu":"μ (DU³/TU²)","velocity_ratio":Locale.t("v / v круг.","v / circular speed")})
	var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://demo/manifest.json"))
	if parsed is Dictionary: manifest=parsed
	var back := ColorRect.new()
	back.color=BG
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var margins:=MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]:
		margins.add_theme_constant_override("margin_"+side,12)
	add_child(margins)
	var root:=vbox(margins,10)
	var top:=hbox(root,12)
	var brand:=label(top,"◈  PINN LAB",25,WHITE)
	label(top,Locale.t("ДОСЛІДЖЕННЯ","RESEARCH"),12,TEAL)
	var spacer:=Control.new()
	spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	source=label(top,Locale.t("●  Локальне ядро","● Local solver"),12,TEAL)
	source.clip_text=true
	source.custom_minimum_size.x=0
	source.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	spacer.hide()
	history_button=button(top,Locale.t("Історія","History"),request_history)
	history_button.hide()
	workspace_buttons["scientific"]=button(top,Locale.t("PINN · Експеримент","PINN · Experiment"),func(): scientific_lab.open_lab())
	workspace_buttons["inverse"]=button(top,Locale.t("Обернені стенди 3D","Inverse 3D rigs"),func(): inverse_lab.open_lab())
	workspace_buttons["numerical"]=button(top,Locale.t("Чисельна перевірка","Numerical verification"),func(): evidence_lab.open_center(2))
	workspace_buttons["numerical"].hide()
	for tab in workspace_buttons.values(): tab.toggle_mode=true
	workspace_buttons["direct"]=button(top,Locale.t("Пряме моделювання","Forward modelling"),func(): show_workspace("direct"))
	workspace_buttons["direct"].toggle_mode=true
	workspace_buttons["archive"]=button(top,Locale.t("Результати","Results"),func(): evidence_lab.open_center(3))
	workspace_buttons["archive"].toggle_mode=true
	report_button=workspace_buttons["archive"]
	button(top,"EN" if Locale.language=="uk" else "UK",switch_language)
	var row:=hbox(root,10)
	direct_workspace=row
	row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var sidebar:=panel(row,194)
	var lb:=vbox(sidebar,6)
	section(lb,Locale.t("ПРЯМІ ЗАДАЧІ","FORWARD PROBLEMS"))
	var groups: Array=[[Locale.t("МЕХАНІКА","MECHANICS"),["projectile","oscillator","pendulum","drag"]],[Locale.t("ПОЛЯ ТА ХВИЛІ","FIELDS AND WAVES"),["heat","wave","plate2d"]],[Locale.t("ЕЛЕКТРОНІКА / КОСМОС","ELECTRONICS / SPACE"),["circuit","orbit"]]]
	var count:=0
	for group in groups:
		section(lb,group[0])
		for key in group[1]:
			count+=1
			var k: String=key
			var b:=button(lb,Locale.t("Теплова пластина","Heat plate") if k=="plate2d" else str(specs[k].title),func(): choose(k))
			b.alignment=HORIZONTAL_ALIGNMENT_LEFT
			b.toggle_mode=true
			b.custom_minimum_size.y=39
			if k=="plate2d": plate_nav=b
			else: nav[k]=b
		var gap:=Control.new()
		gap.custom_minimum_size.y=8
		lb.add_child(gap)
	button(lb,Locale.t("Чисельна перевірка","Numerical verification"),open_numeric_for_model)
	model_selector=OptionButton.new()
	for k in specs: model_selector.add_item(specs[k].title)
	lb.add_child(model_selector)
	model_selector.hide()
	var space:=Control.new()
	space.size_flags_vertical=Control.SIZE_EXPAND_FILL
	lb.add_child(space)
	section(lb,Locale.t("НАВЧЕНА МОДЕЛЬ","TRAINED MODEL"))
	info=label(lb,"",12,TEAL)
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label(lb,Locale.t("Не виміри: колокація","Collocation, not measurements"),12,GOLD)
	label(lb,Locale.t("8 моделей потоку + 1 PINN для РЧП","8 flow models + 1 PDE PINN"),12,MUTED)
	var center:=vbox(row,8)
	direct_center=center
	center.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var headline:=hbox(center,12)
	var hb:=vbox(headline,2)
	hb.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	title=label(hb,Locale.t("Балістика","Projectile motion"),26,WHITE)
	subtitle=label(hb,"",13,MUTED)
	subtitle.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	equation=label(hb,"",15,TEAL)
	var display:=panel(center)
	display.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var db:=vbox(display,6)
	var legend:=hbox(db,8)
	label(legend,"● PINN",13,GOLD)
	reference_legend=label(legend,Locale.t("● Чисельний контроль","● Numerical verification"),13,TEAL)
	reference_legend.hide()
	var grow:=Control.new()
	grow.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	legend.add_child(grow)
	var camera_hint:=label(legend,Locale.t("Ліва кнопка: обертання · права: панорама · колесо: масштаб","Left mouse: orbit · right: pan · wheel: zoom"),11,MUTED)
	camera_hint.clip_text=true
	camera_hint.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	camera_hint.tooltip_text=camera_hint.text
	grow.hide()
	view=SubViewportContainer.new()
	view.stretch=true
	view.custom_minimum_size.y=310
	view.size_flags_vertical=Control.SIZE_EXPAND_FILL
	db.add_child(view)
	var vp:=SubViewport.new()
	vp.size=Vector2i(850,500)
	vp.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	vp.own_world_3d=true
	vp.msaa_3d=Viewport.MSAA_2X
	view.add_child(vp)
	world=WORLD.new()
	vp.add_child(world)
	view.gui_input.connect(camera_input)
	view.resized.connect(func(): world.call_deferred("update_camera"))
	var toggles:=hbox(db,5)
	for entry in [[Locale.t("Чисельний контроль","Numerical check"),"show_ref"],["PINN","show_pinn"],[Locale.t("Сили / поля","Forces / fields"),"show_vectors"],[Locale.t("Траєкторія","Trajectory"),"show_trails"],[Locale.t("Фокус","Focus"),"focus_object"]]:
		var prop: String=entry[1]
		var b:=button(toggles,entry[0],func(): pass)
		b.toggle_mode=true
		b.button_pressed=prop!="focus_object" and prop!="show_vectors" and prop!="show_ref"
		b.toggled.connect(func(value):
			if prop=="show_ref": set_reference_visibility(value)
			else: world.set(prop,value); refresh_sample(true); world.update_camera()
		)
		if prop=="show_ref": reference_toggle=b
		if prop=="show_vectors":
			forces_toggle=b
			world.show_vectors=false
		elif prop=="focus_object":
			focus_toggle=b
	var playback:=hbox(db,5)
	play_button=button(playback,Locale.t("▶ Старт","▶ Start"),toggle_play,true)
	button(playback,"↺",reset_play)
	button(playback,Locale.t("Темп","Speed"),change_speed)
	camera_selector=OptionButton.new()
	for name in [Locale.t("Камера","Camera"),Locale.t("Перспектива","Perspective"),Locale.t("Спереду","Front"),Locale.t("Збоку","Side"),Locale.t("Зверху","Top")]: camera_selector.add_item(name)
	camera_selector.item_selected.connect(set_camera)
	playback.add_child(camera_selector)
	button(playback,"−1",func(): step_frame(-1))
	button(playback,"+1",func(): step_frame(1))
	var flex:=Control.new()
	flex.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	playback.add_child(flex)
	time_label=label(playback,Locale.t("t = 0.00 с","t = 0.00 s"),13,WHITE)
	seek=HSlider.new()
	seek.min_value=0
	seek.max_value=1
	seek.step=.001
	seek.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	seek.value_changed.connect(scrub)
	db.add_child(seek)
	live=label(db,"",12,MUTED)
	live.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var scoreboard:=panel(center)
	var sb:=vbox(scoreboard,5)
	var sh:=hbox(sb,8)
	var sl:=section(sh,Locale.t("ПРОГНОЗ І ВИМІРЮВАННЯ","PREDICTION AND OBSERVATIONS"))
	sl.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	channel_selector=OptionButton.new()
	channel_selector.item_selected.connect(func(i): channel=i; configure_chart(); refresh_sample(true))
	sh.add_child(channel_selector)
	var cards:=hbox(sb,6)
	for k in range(4):
		var card:=panel(cards)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		compare_cards.append(card)
		if k in [1,2]: card.hide()
		var cb:=vbox(card,2)
		label(cb,[Locale.t("PINN / ПРОГНОЗ","PINN / PREDICTION"),Locale.t("ЧИСЕЛЬНИЙ КОНТРОЛЬ","NUMERICAL CHECK"),Locale.t("АБС. РОЗБІЖНІСТЬ","ABS. DIFFERENCE"),Locale.t("НАЙБЛИЖЧИЙ ВИМІР","NEAREST OBSERVATION")][k],11,MUTED)
		var val:=label(cb,"—",22,[GOLD,TEAL,WHITE,Color("#a6b8ff")][k])
		val.clip_text=true
		val.custom_minimum_size.x=90
		compare_values.append(val)
		if k==3:
			measurement_card=card
			card.hide()
	measured_note=label(sb,Locale.t("Підключіть експеримент для перевірки прогнозу.","Attach an experiment to validate the prediction."),11,MUTED)
	measured_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var right:=vbox(row,8)
	direct_inspector=right
	right.custom_minimum_size.x=320
	var inspector:=panel(right)
	inspector.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var ib:=vbox(inspector,5)
	section(ib,Locale.t("КЕРУВАННЯ","CONTROLS"))
	var tabs:=TabContainer.new()
	inspector_tabs=tabs
	tabs.add_theme_font_size_override("font_size",12)
	tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL
	ib.add_child(tabs)
	var tab_names:=[Locale.t("Параметри","Parameters"),Locale.t("Сили","Forces"),Locale.t("Навчання PINN","PINN training"),Locale.t("Метрики","Metrics")]
	var tab_boxes: Array=[]
	for tab_name in tab_names:
		var sc:=ScrollContainer.new()
		sc.name=tab_name
		sc.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		tabs.add_child(sc)
		var boxy:=vbox(sc,6)
		boxy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		tab_boxes.append(boxy)
	var params_box: VBoxContainer=tab_boxes[0]
	section(params_box,Locale.t("ПОЧАТКОВІ УМОВИ","INITIAL CONDITIONS"))
	fields=vbox(params_box,5)
	var presets:=hbox(params_box,3)
	button(presets,Locale.t("Стандарт","Default"),func(): preset(0))
	button(presets,Locale.t("Межа","Bound"),func(): preset(1))
	button(presets,Locale.t("Випадк.","Random"),func(): preset(2))
	auto_predict=CheckButton.new()
	auto_predict.text=Locale.t("Живий прогноз","Live prediction")
	auto_predict.button_pressed=true
	params_box.add_child(auto_predict)
	predict_button=button(params_box,Locale.t("Застосувати • PINN","Apply • PINN"),func(): predict(true),true)
	replay_button=button(params_box,Locale.t("Експеримент · виміри ± похибка","Experiment · observations ± uncertainty"),func(): direct_experiment.open_for_model(),true)
	replay_note=label(params_box,"",12,MUTED); replay_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	button(params_box,Locale.t("Підключити останній дослід","Attach latest experiment"),attach_latest_experiment)
	button(params_box,Locale.t("Від’єднати вимірювання","Detach observations"),func(): direct_experiment.detach())
	button(params_box,Locale.t("Серія прогнозів","Prediction series"),func(): research.open_center(0))
	button(params_box,Locale.t("Обернені задачі","Inverse problems"),func(): inverse_lab.open_lab(),true)
	var forcebox: VBoxContainer=tab_boxes[1]
	label(forcebox,Locale.t("Векторний аналіз","Vector analysis"),19,WHITE)
	button(forcebox,Locale.t("Показати / сховати вектори","Show / hide vectors"),func(): forces_toggle.button_pressed=not forces_toggle.button_pressed,true)
	force_readout=label(forcebox,"",14,WHITE)
	force_readout.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	impact_button=button(forcebox,Locale.t("Наступний удар →","Next impact →"),next_impact,true)
	impact_button.hide()
	var training: VBoxContainer=tab_boxes[2]
	var note:=label(training,Locale.t("Навчання та верифікація PINN. Колокація — точки рівняння, не вимірювання.","PINN training and verification. Collocation points represent the equation, not measurements."),12,GOLD)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	button(training,Locale.t("Перевірка точності та часу","Accuracy and runtime verification"),open_numeric_for_model,true)
	epochs=spin(training,Locale.t("Епох Adam","Adam epochs"),20,400,120,20)
	seed_input=spin(training,Locale.t("Початкове число ГВЧ","Random seed"),0,2147483647,42,1)
	train_button=button(training,Locale.t("Розв’язати PINN заново","Solve PINN again"),start_training)
	count_steps=spin(training,Locale.t("Кроки (2048 точок)","Steps (2048 points)"),100,20000,650,100)
	general_button=button(training,Locale.t("Калібрувати чисельну схему","Calibrate numerical scheme"),start_general,true)
	demo_button=button(training,Locale.t("Відкрити контрольний приклад","Load reference example"),load_demo)
	sweep_count=spin(training,Locale.t("Чисельні сценарії","Numerical scenarios"),8,1024,128,8)
	sweep_button=button(training,Locale.t("Стрес-тест + CSV","Stress test + CSV"),start_sweep)
	loss_chart=PLOT.new()
	loss_chart.custom_minimum_size=Vector2(270,140)
	training.add_child(loss_chart)
	var mb: VBoxContainer=tab_boxes[3]
	metrics=label(mb,"",13,WHITE)
	metrics.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	detail=label(mb,"",12,MUTED)
	detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	button(mb,Locale.t("Експорт JSON","Export JSON"),export_result)
	var charts:=panel(right)
	var rb:=vbox(charts,5)
	var plot_controls:=hbox(rb,4)
	var pl:=section(plot_controls,Locale.t("АНАЛІТИКА","ANALYTICS"))
	pl.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	chart_selector=OptionButton.new()
	for option in [Locale.t("Прогноз","Prediction"),Locale.t("Залишки","Residuals"),Locale.t("Енергія / тепло","Energy / heat")]: chart_selector.add_item(option)
	chart_selector.item_selected.connect(func(i): chart_kind=i; configure_chart())
	plot_controls.add_child(chart_selector)
	chart=PLOT.new()
	chart.custom_minimum_size=Vector2(294,190)
	rb.add_child(chart)
	button(rb,Locale.t("Розгорнути графік / похибки","Expand graph / uncertainty"),func(): direct_experiment.open_for_model())
	progress=ProgressBar.new()
	progress.show_percentage=false
	progress.custom_minimum_size.y=5
	right.add_child(progress)
	status=label(right,Locale.t("Готово","Ready"),11,MUTED)
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y=28
	var foot:=label(root,Locale.t("PINN RESEARCH    /    Доступні дані → ідентифікація → незалежна перевірка    /    LMB: обертання · колесо: масштаб","PINN RESEARCH    /    Observations → identification → independent verification    /    Left mouse: orbit · wheel: zoom"),12,MUTED)
	foot.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	foot.hide()
	measurement_dialog=FileDialog.new()
	measurement_dialog.title=Locale.t("CSV: t,value — вибраний канал та одиниці","CSV: t,value — selected channel and units")
	measurement_dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	measurement_dialog.access=FileDialog.ACCESS_FILESYSTEM
	measurement_dialog.filters=PackedStringArray(["*.csv ; CSV values"])
	measurement_dialog.file_selected.connect(load_measurements)
	add_child(measurement_dialog)
	client=HTTPRequest.new()
	client.timeout=15
	add_child(client)
	client.request_completed.connect(on_response)
	history_dialog=AcceptDialog.new()
	history_dialog.title=Locale.t("Збережені локальні експерименти","Saved local experiments")
	history_dialog.min_size=Vector2i(650,400)
	history_list=ItemList.new()
	history_list.custom_minimum_size=Vector2(600,330)
	history_dialog.add_child(history_list)
	history_list.item_activated.connect(load_history)
	add_child(history_dialog)
	report_dialog=AcceptDialog.new()
	report_dialog.title=Locale.t("Дослідницький звіт","Research report")
	report_dialog.min_size=Vector2i(760,530)
	report_text=RichTextLabel.new()
	report_text.bbcode_enabled=true
	report_text.custom_minimum_size=Vector2(720,460)
	report_dialog.add_child(report_text)
	add_child(report_dialog)
	research=RESEARCH.new()
	research.visible=false
	add_child(research)
	research.build(self)
	direct_plate_panel=panel(direct_workspace)
	direct_plate_panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	direct_plate_panel.size_flags_vertical=Control.SIZE_EXPAND_FILL
	research.plate_page.reparent(direct_plate_panel)
	research.plate_page.show()
	direct_plate_panel.hide()
	inverse_lab=INVERSE_LAB.new()
	inverse_lab.visible=false
	root.add_child(inverse_lab)
	root.move_child(inverse_lab,2)
	inverse_lab.build(self)
	evidence_lab=EVIDENCE_LAB.new()
	evidence_lab.visible=false
	root.add_child(evidence_lab)
	root.move_child(evidence_lab,3)
	evidence_lab.build(self)
	scientific_lab=preload("res://scripts/ScientificLab.gd").new()
	scientific_lab.visible=false
	root.add_child(scientific_lab)
	scientific_lab.build(self)
	direct_experiment=preload("res://scripts/DirectExperiment.gd").new()
	add_child(direct_experiment); direct_experiment.build(self)
	specs.projectile.title=Locale.t("Балістика","Projectile")
	specs.projectile.subtitle=Locale.t("PINN у польоті • щит, обід, підлога • контактний імпульс","PINN in flight • backboard, rim, floor • contact impulse")
	specs.oscillator.title=Locale.t("Підвіска","Suspension")
	specs.oscillator.subtitle=Locale.t("Спрощена вертикальна підвіска: один ступінь свободи","Simplified vertical suspension: one degree of freedom")
	specs.pendulum.title=Locale.t("Маятник","Pendulum")
	specs.pendulum.subtitle=Locale.t("Модель вільного маятника, без механізму спуску","Free pendulum model, without escapement")
	specs.drag.title=Locale.t("Опір повітря","Air resistance")
	specs.drag.subtitle=Locale.t("Сталий розкритий купол • вертикальний рух","Fixed open canopy • vertical motion")
	specs.wave.title=Locale.t("Струна","String")
	specs.wave.subtitle=Locale.t("Стояча хвиля на ідеальній струні, одна мода","Standing wave on an ideal string, one mode")
	specs.orbit.subtitle=Locale.t("МКС • ілюстративна модель двох тіл в умовних одиницях","ISS • illustrative two-body model in dimensionless units")
	var order: Array=["projectile","oscillator","pendulum","drag","heat","wave","plate2d","circuit","orbit"]
	for k in nav: nav[k].text="%02d  %s"%[order.find(k)+1,specs[k].title]
	plate_nav.text="07  "+Locale.t("Теплова пластина","Heat plate")
	choose("projectile")
	if not ("--demo-tour" in OS.get_cmdline_user_args() or "--pro-tour" in OS.get_cmdline_user_args() or "--research-tour" in OS.get_cmdline_user_args() or "--contact-tour" in OS.get_cmdline_user_args()):
		if "--scientific-lab" in OS.get_cmdline_user_args(): scientific_lab.call_deferred("open_lab")
		else: inverse_lab.call_deferred("open_lab")
		if not Locale.snapshot.is_empty(): call_deferred("restore_language_state")
	tour="--demo-tour" in OS.get_cmdline_user_args()
	tour_extended="--pro-tour" in OS.get_cmdline_user_args()
	if tour_extended:
		tour=true
		tour_models=specs.keys()
	if "--research-tour" in OS.get_cmdline_user_args():
		tour=true
		tour_extended=true
		tour_index=tour_models.size()
		research.call_deferred("open_center",2)
	if "--contact-tour" in OS.get_cmdline_user_args():
		contact_toggle.set_pressed_no_signal(true); load_demo()
		tour=false
		tour_contact=true
		world.yaw=.5
		world.pitch=.34
		world.zoom=.83
		world.update_camera()
		forces_toggle.button_pressed=true
		inspector_tabs.current_tab=1

func update_workspace_buttons() -> void:
	var active: String=workspace_mode
	if workspace_mode=="evidence":
		if evidence_lab.view_mode==2: active="numerical"
		elif evidence_lab.view_mode in [1,3]: active="archive"
		else: active="inverse"
	for key in workspace_buttons: workspace_buttons[key].set_pressed_no_signal(key==active)

func show_workspace(which: String) -> void:
	workspace_mode=which
	source.tooltip_text=""
	update_workspace_buttons()
	direct_workspace.visible=which=="direct"
	inverse_lab.visible=which=="inverse"
	evidence_lab.visible=which=="evidence"
	scientific_lab.visible=which=="scientific"
	if which=="direct":
		direct_center.visible=not direct_plate_active
		direct_inspector.visible=not direct_plate_active
		direct_plate_panel.visible=direct_plate_active
	if which!="direct":
		playing=false
		play_button.text=Locale.t("Старт","Start")
	source.text=Locale.t("●  Обернена задача","● Inverse problem") if which=="inverse" else Locale.t("●  Прямий контроль","● Forward verification")
	if which=="scientific": source.text=Locale.t("●  Експеримент PINN","● PINN experiment")
	if which=="evidence":
		if evidence_lab.view_mode in [1,3]: source.text=Locale.t("●  Результати","● Results")
		elif evidence_lab.view_mode==0: source.text=Locale.t("●  Відновлення вимірювань","● Measurement reconstruction")
		elif evidence_lab.view_mode==2: source.text=Locale.t("●  Порівняння алгоритмів","● Solver comparison")

func open_lab() -> void:
	inverse_lab.open_lab()

func open_empirical() -> void:
	inverse_lab.hide()
	evidence_lab.open_center(0)

func show_report() -> void:
	report_dialog.title=Locale.t("Дослідницький звіт","Research report")
	var txt=Locale.t("[font_size=22][b]Параметричне навчання · контроль якості[/b][/font_size]\nСинтетичні точки фізичної нев'язки, не готові розв'язки. Перевірка на незалежних комбінаціях параметрів, включно з межами діапазонів.\n\n","[font_size=22][b]Parametric training · quality verification[/b][/font_size]\nSynthetic physics residual points, not target solutions. Verification on independent parameter combinations, including domain bounds.\n\n")
	var total:=0
	for k in manifest:
		var m: Dictionary=manifest[k]
		total+=int(m.training_points)
		txt+=Locale.t("[color=#33ddc6][b]%s[/b][/color]    %s точок · %d тестів\nМедіана L2 %.4f%%   |   максимум %.4f%%   |   межі %.4f%%   |   прогноз %.1f мс\n\n","[color=#33ddc6][b]%s[/b][/color]    %s points · %d tests\nMedian L2 %.4f%%   |   maximum %.4f%%   |   bounds %.4f%%   |   prediction %.1f ms\n\n")%[specs[k].title,str(int(m.training_points)),int(m.holdout_count),float(m.median_l2_percent),float(m.max_l2_percent),float(m.critical_max_percent),float(m.inference_ms)]
	txt+=Locale.t("[b]Загалом: %d точок колокації.[/b]\n\n","[b]Total: %d collocation samples.[/b]\n\n")%total
	var ablation:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://demo/ablation.json"))
	if ablation is Dictionary:
		txt+=Locale.t("[font_size=20][b]Внесок нейронної поправки[/b][/font_size]\nМедіана L2: схема Тейлора → PINN (однаковий крок)\n","[font_size=20][b]Contribution of neural correction[/b][/font_size]\nMedian L2: Taylor scheme → PINN (equal step)\n")
		for k in ablation:
			var a:Dictionary=ablation[k]
			txt+=Locale.t("%s: %.5f%% → %.5f%%   (%d/%d покращено)\n","%s: %.5f%% → %.5f%%   (%d/%d improved)\n")%[specs[k].title,float(a.taylor_median),float(a.hybrid_median),int(a.improved_cases),int(a.scenarios)]
	var s:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://demo/research_summary.json"))
	if s is Dictionary:
		txt+=Locale.t("\n[font_size=20][b]Пряма 2D PINN[/b][/font_size]\n1 689 600 точок нев’язки · %d тестів α\nМедіана L2 %.3f%% · максимум %.3f%%\n\n[b]Зворотні задачі · %d синтетичних тестів[/b]\n","\n[font_size=20][b]Direct 2D PINN[/b][/font_size]\n1,689,600 residual points · %d α tests\nMedian L2 %.3f%% · maximum %.3f%%\n\n[b]Inverse problems · %d synthetic tests[/b]\n")%[int(s.plate_cases),float(s.plate_median_l2_percent),float(s.plate_max_l2_percent),int(s.inverse_cases)]
		for n in s.inverse_by_noise:
			txt+=Locale.t("Шум %.0f%% · медіана похибки %.3f%% · максимум %.3f%%\n","Noise %.0f%% · median error %.3f%% · maximum %.3f%%\n")%[float(n.noise)*100,float(n.median_error_percent),float(n.max_error_percent)]
	txt+=Locale.t("\n[font_size=20][b]Контактна балістика · гібрид PINN[/b][/font_size]\n49 сценаріїв · 49 збігів послідовності контактів\nМін. зазор 0 м на контрольних кадрах\nRMSE положення: медіана 0.00229 м, максимум 0.20159 м\nДані: research/contact_validation.csv; L2 вище для станів у момент удару.\n","\n[font_size=20][b]Contact dynamics · hybrid PINN[/b][/font_size]\n49 scenarios · 49 matching contact sequences\nMinimum clearance 0 m at control frames\nPosition RMSE: median 0.00229 m, maximum 0.20159 m\nData: research/contact_validation.csv; L2 is higher at impact states.\n")
	txt+=Locale.t("\n[font_size=20][b]Лабораторна ідентифікація: пружина[/b][/font_size]\nCODEE Journal • 601 точка, маса 0,545 кг. Одна серія, три способи приховування; не три незалежні досліди.\n","\n[font_size=20][b]Laboratory identification: spring[/b][/font_size]\nCODEE Journal • 601 samples, mass 0.545 kg. One recording, three holdout schemes; not three independent experiments.\n")
	for key in ["gap","sparse","tail"]:
		var result: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://demo/inverse_lab/spring_"+key+".json"))
		if result is Dictionary:
			txt+=Locale.mode(key)+": "+Locale.t("RMSE контрольних точок, м","Held-out RMSE, m")+"\n"
			for r in result.summary: txt+=Locale.method(r.method)+": %.6f\n"%float(r.holdout_rmse)
	report_text.text=txt+Locale.t("\nТочність не гарантується поза заданими межами. Для сумнівного прогнозу виконай точне навчання або перевір еталон.","\nAccuracy is not guaranteed outside the specified domain. For uncertain predictions, solve again or verify against a reference.")
	report_dialog.popup_centered()

func spin(parent: Control, caption: String, lo: float, hi: float, value: float, step: float) -> SpinBox:
	var row := hbox(parent,4)
	var lab := label(row,caption,12,MUTED)
	lab.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	lab.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var s := SpinBox.new()
	s.min_value=lo
	s.max_value=hi
	s.step=step
	s.value=value
	s.custom_minimum_size=Vector2(125 if step<.001 else 92,28)
	s.get_line_edit().custom_minimum_size.x=100 if step<.001 else 70
	s.get_line_edit().alignment=HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(s)
	return s

func slider_spin(parent:Control,caption:String,lo:float,hi:float,value:float,step:float,key:String)->SpinBox:
	var card:=vbox(parent,1)
	var s:=spin(card,caption,lo,hi,value,step)
	var slider:=HSlider.new()
	slider.min_value=lo
	slider.max_value=hi
	slider.step=step
	slider.value=value
	slider.custom_minimum_size.y=15
	card.add_child(slider)
	slider.value_changed.connect(func(v): s.value=v)
	s.value_changed.connect(func(v): slider.set_value_no_signal(v))
	parameter_sliders[key]=slider
	return s

func set_camera(i:int)->void:
	world.pan=Vector3.ZERO
	world.zoom=1.
	world.yaw=[.22,.22,0.,PI/2,0.][i]
	world.pitch=[.32,.32,0.,0.,PI/2-.001][i]
	world.update_camera()

func step_frame(direction:int)->void:
	if data.is_empty(): return
	playing=false
	time=clampf(time+direction*float(data.t[-1])/(data.t.size()-1),0,float(data.t[-1]))
	refresh_sample(true)

func next_impact()->void:
	if not data.has("contacts"): return
	var events:Array=data.contacts.pinn
	if events.is_empty(): return
	var dt:float=float(data.t[-1])/(data.t.size()-1)
	var selected:Dictionary=events[0]
	for event in events:
		if float(event.time)>time+dt*.55:
			selected=event
			break
	time=minf(float(data.t[-1]),ceilf(float(selected.time)/dt)*dt)
	playing=false
	play_button.text=Locale.t("Старт","Start")
	refresh_sample(true)

func camera_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		if event.shift_pressed and not loading:
			var key:String={"projectile":"angle","oscillator":"amplitude","pendulum":"angle","heat":"amplitude","drag":"initial_speed","circuit":"voltage","wave":"amplitude","orbit":"velocity_ratio"}[model]
			var lim: Array=specs[model].limits[key]
			field_controls[key].value=clampf(field_controls[key].value+event.relative.x*(lim[1]-lim[0])*.004,lim[0],lim[1])
			return
		world.yaw -= event.relative.x*.008
		world.pitch=clampf(world.pitch+event.relative.y*.007,-1.50,1.56)
		world.update_camera()
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		world.pan-=world.camera.global_transform.basis.x*event.relative.x*.006*world.extent*world.zoom
		world.pan+=world.camera.global_transform.basis.y*event.relative.y*.006*world.extent*world.zoom
		world.update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:
			world.zoom=maxf(.55,world.zoom*.9)
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:
			world.zoom=minf(2.7,world.zoom*1.1)
		world.update_camera()

func set_locked(value: bool) -> void:
	loading=value
	train_button.disabled=value
	demo_button.disabled=value
	history_button.disabled=value
	predict_button.disabled=value
	general_button.disabled=value
	sweep_button.disabled=value
	model_selector.disabled=value
	for b in nav.values():
		b.disabled=value
	plate_nav.disabled=value
	for s in field_controls.values():
		s.editable=not value
	for slider in parameter_sliders.values():
		slider.editable=not value
	if is_instance_valid(contact_toggle): contact_toggle.disabled=value
	epochs.editable=not value
	seed_input.editable=not value

func show_direct_plate() -> void:
	if loading: return
	playing=false
	dirty_params=false
	direct_plate_active=true
	for b in nav.values(): b.set_pressed_no_signal(false)
	plate_nav.set_pressed_no_signal(true)
	research.hide()
	research.prepare_plate()
	show_workspace("direct")
	info.text=Locale.t("2D PINN: просторово-часове поле температури.","2D PINN: space-time temperature field.")
	if is_instance_valid(direct_experiment): sync_forward_experiment()

func choose(key: String) -> void:
	if loading: return
	if key=="plate2d":
		show_direct_plate()
		return
	if not specs.has(key):
		push_warning("Unknown forward model: "+key)
		return
	direct_plate_active=false
	direct_plate_panel.hide()
	direct_center.show()
	direct_inspector.show()
	plate_nav.set_pressed_no_signal(false)
	world.focus_object=false
	focus_toggle.set_pressed_no_signal(false)
	model=key
	editing_params=true
	model_selector.select(specs.keys().find(model))
	var spec: Dictionary=specs[model]
	title.text=spec.title
	subtitle.text=spec.subtitle
	equation.text=spec.equation
	for k in nav:
		nav[k].set_pressed_no_signal(k==model)
	measured.clear()
	measurement_card.hide()
	for c in fields.get_children():
		fields.remove_child(c)
		c.queue_free()
	field_controls.clear()
	parameter_sliders.clear()
	for k in spec.defaults:
		var lim: Array=spec.limits[k]
		var step:=.00000001
		var field_caption: String=Locale.t("Тривалість (TU)","Duration (TU)") if model=="orbit" and k=="duration" else field_names.get(k,k)
		if k=="amplitude": field_caption=Locale.t("Амплітуда (°C)","Amplitude (°C)") if model=="heat" else Locale.t("Амплітуда (м)","Amplitude (m)")
		if k=="damping": field_caption=Locale.t("Демпфування (кг/с)","Damping (kg/s)")
		field_controls[k]=slider_spin(fields,field_caption,lim[0],lim[1],spec.defaults[k],step,k)
		field_controls[k].value_changed.connect(func(_value): parameter_changed())
	if model=="projectile":
		contact_toggle=CheckButton.new()
		contact_toggle.text=Locale.t("Щит, обід і відскоки","Backboard, rim and rebounds")
		contact_toggle.button_pressed=false
		fields.add_child(contact_toggle)
		contact_toggle.toggled.connect(func(_v): parameter_changed())
	var m: Dictionary=manifest.get(model,{})
	info.text=Locale.t("Колокація: %s точок · %d тестів\nМакс. L2 %.3f%%","Collocation: %s points · %d tests\nMax L2 %.3f%%")%[str(int(m.get("training_points",0))),int(m.get("holdout_count",0)),float(m.get("max_l2_percent",0))]
	if model=="projectile": info.text=Locale.t("Колокація: %s точок\nВільний політ: %d тестів\nМакс. L2 %.3f%%","Collocation: %s points\nFree flight: %d tests\nMax L2 %.3f%%")%[str(int(m.get("training_points",0))),int(m.get("holdout_count",0)),float(m.get("max_l2_percent",0))]
	editing_params=false
	dirty_params=false
	inspector_tabs.current_tab=0
	load_demo()

func parameter_changed() -> void:
	if editing_params or loading: return
	dirty_params=true
	if is_instance_valid(direct_experiment): direct_experiment.invalidate_trace()
	change_wait=.3
	status.text=Locale.t("Змінено параметри · очікує прогнозу","Parameters changed · awaiting prediction")

func preset(kind: int) -> void:
	editing_params=true
	var spec: Dictionary=specs[model]
	for k in field_controls:
		var lim: Array=spec.limits[k]
		field_controls[k].value=spec.defaults[k] if kind==0 else (lim[1] if kind==1 else randf_range(lim[0],lim[1]))
	editing_params=false
	parameter_changed()

func params() -> Dictionary:
	var p: Dictionary={}
	for k in field_controls: p[k]=field_controls[k].value
	return p

func predict(save: bool=false) -> void:
	if loading: return
	dirty_params=false
	set_locked(true)
	status.text=Locale.t("Обчислення параметричної PINN…","Evaluating parametric PINN…")
	send("predict",API+"/predict",HTTPClient.METHOD_POST,JSON.stringify({"model":model,"params":params(),"save":save,"contacts":model=="projectile" and is_instance_valid(contact_toggle) and contact_toggle.button_pressed}))

func start_general() -> void:
	if loading: return
	dirty_params=false
	set_locked(true)
	playing=false
	play_button.text=Locale.t("Старт","Start")
	progress.value=0
	status.text=Locale.t("Навчання по всій області параметрів…","Training across the parameter domain…")
	send("train",API+"/train-surrogate",HTTPClient.METHOD_POST,JSON.stringify({"model":model,"params":params(),"steps":int(count_steps.value),"batch":2048,"seed":int(seed_input.value),"contacts":model=="projectile" and is_instance_valid(contact_toggle) and contact_toggle.button_pressed}))

func start_sweep() -> void:
	if loading: return
	dirty_params=false
	set_locked(true)
	progress.value=0
	status.text=Locale.t("Незалежна серія: випадкові + всі крайні параметри","Independent series: random and boundary parameters")
	send("train",API+"/sweep",HTTPClient.METHOD_POST,JSON.stringify({"model":model,"count":int(sweep_count.value),"seed":int(seed_input.value)}))

func load_demo() -> void:
	var path := "res://demo/"+model+"_surrogate.json"
	if model=="projectile" and is_instance_valid(contact_toggle) and contact_toggle.button_pressed:
		path="res://demo/projectile_contacts.json"
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			set_result(parsed,Locale.t("Параметрична • контрольний приклад","Parametric • reference example"))
			status.text=Locale.t("Зміни параметри для нового прогнозу.","Change parameters to obtain a new prediction.")
			return
	status.text=Locale.t("Завантаження з API…","Loading from local solver…")
	send("demo",API+"/demo/"+model)

func send(kind: String,url: String,method: int=HTTPClient.METHOD_GET,payload: String="") -> void:
	request_kind=kind
	var err := client.request(url,PackedStringArray(["Content-Type: application/json"]),method,payload)
	if err!=OK:
		fail("HTTP request failed: "+str(err))

func start_training() -> void:
	if loading:
		return
	var p := {}
	for k in field_controls:
		p[k]=field_controls[k].value
	set_locked(true)
	playing=false
	play_button.text=Locale.t("Старт","Start")
	progress.value=0
	status.text=Locale.t("Запуск навчання через локальний API…","Starting training in the local solver…")
	send("train",API+"/train",HTTPClient.METHOD_POST,JSON.stringify({"model":model,"params":p,"epochs":int(epochs.value),"seed":int(seed_input.value)}))

func fail(message: String) -> void:
	job=""
	set_locked(false)
	status.text=message
	source.text=Locale.t("• Перевірте локальне ядро","• Check local solver")

func on_response(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var response: Variant=JSON.parse_string(body.get_string_from_utf8())
	if result!=HTTPRequest.RESULT_SUCCESS or code<200 or code>=300:
		fail("API: HTTP "+str(code)+" · "+str(response.get("detail",Locale.t("запустіть локальне ядро","Start local solver")) if response is Dictionary else Locale.t("запустіть локальне ядро","Start local solver")))
		return
	match request_kind:
		"train":
			job=response.id
			poll=.4
			source.text=Locale.t("•  PyTorch / навчання","• PyTorch / training")
		"poll":
			progress.value=float(response.progress)*100
			status.text=(Locale.t("Стрес-тест","Stress test") if response.get("kind","")=="sweep" else Locale.t("Навчання","Training"))+" %.0f%% · %s"%[progress.value,String.num_scientific(float(response.loss))]
			if response.status=="complete":
				var id := job
				job=""
				if response.get("kind","")=="sweep":
					set_locked(false)
					var s:Dictionary=response.summary
					var txt: String=Locale.t("[font_size=22][b]Стрес-тест: ","[font_size=22][b]Stress test: ")+specs[model].title+Locale.t("[/b][/font_size]\n\n%d сценаріїв   |   Медіана %.5f%%  |  Макс. %.5f%%\nГраничні параметри %.5f%%\n\n[b]Найважчі випадки[/b]\n","[/b][/font_size]\n\n%d scenarios   |   Median %.5f%%  |  Max %.5f%%\nBoundary parameters %.5f%%\n\n[b]Most difficult cases[/b]\n")%[int(s.count),float(s.median_percent),float(s.max_percent),float(s.critical_max)]
					for w in s.worst:
						txt+="\n#%d   L2 %.5f%%\n"%[int(w.index),float(w.relative_l2_percent)]
						for k in specs[model].defaults:
							txt+=str(field_names.get(k,k))+" = %.3f   "%float(w[k])
						txt+="\n"
					report_text.text=txt+"\nCSV: "+str(s.csv)
					report_dialog.popup_centered()
					status.text=Locale.t("Серію завершено, CSV збережено.","Series completed; CSV saved.")
					source.text=Locale.t("•  Стрес-тест завершено","• Stress test complete")
				else:
					send("result",API+"/experiments/"+id)
			elif response.status=="error":
				fail(str(response.get("error","Training failed")))
		"demo":
			set_result(response,Locale.t("Попередньо навчена • контрольний приклад","Pretrained • reference example"))
		"predict":
			var was_playing:=playing
			var phase:=time/float(data.t[-1]) if not data.is_empty() else 0.
			set_locked(false)
			set_result(response,Locale.t("Параметрична • прогноз","Parametric • prediction"))
			time=phase*float(data.t[-1])
			playing=was_playing and time<float(data.t[-1])
			play_button.text=Locale.t("Пауза","Pause") if playing else Locale.t("Старт","Start")
			refresh_sample(true)
			status.text=Locale.t("Новий прогноз · незалежний еталон перевірено.","New prediction · independent reference verified.")
		"result":
			set_locked(false)
			set_result(response,Locale.t("Навчена локально • SQLite","Trained locally • SQLite"))
			status.text=Locale.t("Експеримент завершено та збережено.","Experiment completed and saved.")
		"history":
			set_locked(false)
			history_list.clear()
			history_ids.clear()
			for entry in response:
				history_ids.append(entry.id)
				history_list.add_item("%s   |   %s   |   L2 %.4f%%"%[entry.model,entry.created.substr(0,19),float(entry.metrics.relative_l2)*100])
			history_dialog.popup_centered()
		"history_result":
			set_locked(false)
			choose(str(response.model))
			set_result(response,Locale.t("Відновлено з SQLite","Restored from SQLite"))

func set_result(value: Dictionary, origin: String) -> void:
	data=value
	if workspace_mode=="direct" and not direct_plate_active:
		source.text=Locale.t("● Прямий контроль","● Forward verification")
		source.tooltip_text=origin
	impact_button.visible=data.has("contacts")
	impact_button.disabled=not data.has("contacts") or data.get("contacts",{}).get("pinn",[]).is_empty()
	if model=="projectile" and is_instance_valid(contact_toggle):
		contact_toggle.set_pressed_no_signal(data.has("contacts"))
		subtitle.text=Locale.t("PINN у польоті • контактний закон","PINN in flight • contact law") if data.has("contacts") else Locale.t("Вільний політ • щит поза розрахунковою траєкторією","Free flight • backboard outside simulated path")
		equation.text="x′′ = 0; y′′ = −g   |   vₙ⁺ = −e·vₙ⁻" if data.has("contacts") else specs.projectile.equation
	editing_params=true
	for k in data.params:
		if field_controls.has(k):
			field_controls[k].value=float(data.params[k])
	if data.get("method","")!="parametric": epochs.value=float(data.epochs)
	seed_input.value=float(data.seed)
	editing_params=false
	dirty_params=false
	var m: Dictionary=data.metrics
	var state_error := ""
	var labels: Array=data.labels
	for i in range(m.rmse_by_state.size()):
		state_error+="\n"+str(labels[i])+": "+sci(float(m.rmse_by_state[i]))
	metrics.text=Locale.t("Відносна L2: %.4f%% · %s\nНорм. loss MSE: %s\nНавчання: %.2f с  |  еталон %.3f с\nRMSE:%s","Relative L2: %.4f%% · %s\nNormalized loss MSE: %s\nTraining: %.2f s  |  reference %.3f s\nRMSE:%s")%[float(m.relative_l2)*100,Locale.t("ПЕРЕВІР","CHECK") if float(m.relative_l2)>.01 else "OK",sci(float(m.residual_mse)),float(m.train_seconds),float(m.reference_seconds),state_error]
	if data.get("method","")=="parametric":
		metrics.text+=Locale.t("\nІнференс %.1f мс · %d точок","\nInference %.1f ms · %d points")%[float(m.inference_seconds)*1000,int(data.training.training_points)]
	if data.has("contacts"):
		metrics.text+=Locale.t("\nRMSE положення: %.4f м\nПослідовність контактів: %s\nМакс. Δt: %s с","\nPosition RMSE: %.4f m\nContact sequence: %s\nMax Δt: %s s")%[float(m.position_rmse_m),Locale.t("збіг","match") if data.contacts.same_sequence else Locale.t("відмінність","difference"),sci(float(m.contact_time_max_error_s)) if m.contact_time_max_error_s!=null else "—"]
	if data.has("validation"):
		metrics.text+=Locale.t("\nВласні тести: %d · max %.3f%%","\nCustom tests: %d · max %.3f%%")%[int(data.validation.count),float(data.validation.max_percent)]
	chart_kind=0
	chart_selector.select(0)
	channel=32 if field_model() else (1 if model in ["projectile","drag","orbit"] else 0)
	channel_selector.clear()
	if field_model():
		for j in range(65):
			channel_selector.add_item(("x = %.3f mm"%(30.0*j/64.0)) if model=="heat" else ("x/L = %.4f"%(j/64.0)))
	else:
		for name in labels:
			channel_selector.add_item(Locale.channel(str(name)))
	channel_selector.select(channel)
	configure_chart()
	loss_chart.configure([data.loss],Locale.t("log₁₀ норм. loss · навчання","log₁₀ normalized loss · training"),true)
	detail.text=Locale.t("Чисельна верифікація (не лабораторні виміри). Еталон не входить до навчання. ","Numerical verification (not laboratory measurements). The reference is excluded from training. ")+(Locale.t("Спектральна PINN: одна просторова мода.","Spectral PINN: one spatial mode.") if field_model() else Locale.t("Мережа прогнозує локальну еволюцію стану. Вектори масштабовано.","The network predicts local state evolution. Vectors are scaled."))
	if data.has("contacts"):
		detail.text=Locale.t("Гібрид: навчена PINN між контактами + імпульсний закон удару. L2 чутлива до різниці часу удару; окремо наведено RMSE положення та Δt.","Hybrid: trained PINN between contacts + impulse law. L2 is sensitive to impact timing; position RMSE and Δt are reported separately.")
	var visual_data: Dictionary=data.duplicate(false)
	visual_data["direct_view"]=true
	world.construct(model,visual_data)
	apply_reference_visibility()
	if is_instance_valid(direct_experiment) and not direct_plate_active: direct_experiment.set_trace(model,data)
	time=0
	current_sample=-1
	playing=false
	play_button.text=Locale.t("Старт","Start")
	progress.value=100
	refresh_sample(true)

func sci(v: float) -> String:
	if v==0:
		return "0"
	var e := floori(log(absf(v))/log(10.0))
	return "%.2fE%d"%[v/pow(10,e),e]

func configure_chart() -> void:
	if data.is_empty():
		return
	chart.duration=float(data.t[-1])
	chart.time_unit="TU" if model=="orbit" else Locale.t("с","s")
	update_comparison(clampi(current_sample,0,data.t.size()-1))
	var r: Array=[]
	var n: Array=[]
	var e: Array=[]
	var i: int = direct_channel_index()
	chart.x_values=data.t; chart.x_start=float(data.t[0]); chart.axis_override=true
	chart.overlays=[]
	chart.series_names=[Locale.t("Чисельний контроль","Numerical check"),"PINN"] if reference_visible else ["PINN"]
	chart.series_colors=[0,8] if reference_visible else [8]
	if chart_kind==2:
		chart.configure([data.energy_ref,data.energy_pinn] if reference_visible else [data.energy_pinn],{"heat":Locale.t("Середній надлишок T (°C)","Mean excess T (°C)"),"wave":Locale.t("Макс. |u| (м)","Max |u| (m)"),"circuit":Locale.t("Енергія конденсатора (Дж)","Capacitor energy (J)"),"orbit":Locale.t("Питома енергія (DU²/TU²)","Specific energy (DU²/TU²)"),"oscillator":Locale.t("Енергія (Дж)","Energy (J)")}.get(model,Locale.t("Енергія / маса (Дж/кг)","Energy / mass (J/kg)")))
		return
	for j in range(data.reference.size()):
		r.append(data.reference[j][i])
		n.append(data.pinn[j][i])
		e.append(absf(float(r[-1])-float(n[-1])))
	var name: String = ("T · " if model=="heat" else "u · ")+channel_selector.get_item_text(channel) if field_model() else str(data.labels[i])
	if chart_kind==1:
		if reference_visible: chart.configure([e],Locale.t("Чисельна розбіжність · ","Numerical difference · ")+name)
		else:
			chart.overlays=replay_overlays(true); chart.configure([],Locale.t("Залишки · ","Residuals · ")+name)
	else:
		chart.overlays=replay_overlays(false); chart.configure([r,n] if reference_visible else [n],name)

func request_history() -> void:
	set_locked(true)
	send("history",API+"/experiments")

func load_history(index: int) -> void:
	history_dialog.hide()
	set_locked(true)
	send("history_result",API+"/experiments/"+history_ids[index])

func export_result() -> void:
	if data.is_empty():
		return
	var file := FileAccess.open("user://"+model+"_experiment.json",FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data,"  "))
		file.close()
		status.text=Locale.t("Експорт: ","Export: ")+ProjectSettings.globalize_path("user://"+model+"_experiment.json")

func toggle_play() -> void:
	if data.is_empty():
		return
	if time>=float(data.t[-1]):
		time=0
	playing=not playing
	play_button.text=Locale.t("Пауза","Pause") if playing else Locale.t("Старт","Start")

func reset_play() -> void:
	time=0
	playing=false
	play_button.text=Locale.t("Старт","Start")
	refresh_sample(true)

func change_speed() -> void:
	speed=.25 if speed>=2 else speed*2
	refresh_sample(true)

func scrub(value: float) -> void:
	if suppress_seek or data.is_empty():
		return
	time=value*float(data.t[-1])
	refresh_sample(true)

func refresh_sample(force: bool=false) -> void:
	if data.is_empty():
		return
	var duration := float(data.t[-1])
	var q := clampf(time/maxf(duration,1e-12),0,1)
	var i := clampi(roundi(q*(data.t.size()-1)),0,data.t.size()-1)
	if force or i!=current_sample:
		current_sample=i
		world.show_sample(i)
		chart.cursor=q
		chart.queue_redraw()
		var n: Array=data.pinn[i]
		var r: Array=data.reference[i]
		update_comparison(i)
		force_readout.text=world.force_description(n)
		if model=="projectile":
			live.text=Locale.t("PINN: x %.3f м  ·  y %.3f м  ·  |v| %.3f м/с  ·  g %.2f м/с²","PINN: x %.3f m  ·  y %.3f m  ·  |v| %.3f m/s  ·  g %.2f m/s²")%[float(n[0]),float(n[1]),Vector2(float(n[2]),float(n[3])).length(),float(data.params.gravity)]
		elif model=="oscillator":
			live.text=Locale.t("PINN: x %.4f м  ·  v %.4f м/с  ·  E %.4f Дж","PINN: x %.4f m  ·  v %.4f m/s  ·  E %.4f J")%[float(n[0]),float(n[1]),float(data.energy_pinn[i])]
		elif model=="pendulum":
			live.text=Locale.t("PINN: θ %.2f°  ·  ω %.3f рад/с  ·  натяг/m %.2f Н/кг  ·  Δθ %.4f°","PINN: θ %.2f°  ·  ω %.3f rad/s  ·  tension/m %.2f N/kg  ·  Δθ %.4f°")%[rad_to_deg(float(n[0])),float(n[1]),float(data.params.gravity)*cos(float(n[0]))+float(data.params.length)*float(n[1])*float(n[1]),rad_to_deg(abs(float(n[0])-float(r[0])))]
			if not reference_visible: live.text=live.text.split("  ·  Δθ")[0]
		elif model=="heat":
			live.text=Locale.t("PINN: T(15 мм) %.3f °C  ·  еталон %.3f °C  ·  ΔT %.4f °C","PINN: T(15 mm) %.3f °C  ·  reference %.3f °C  ·  ΔT %.4f °C")%[float(n[32]),float(r[32]),abs(float(n[32])-float(r[32]))]
		elif model=="wave":
			live.text=Locale.t("PINN: u(0.5 м) %.4f м  ·  еталон %.4f м  ·  Δ %.4f м","PINN: u(0.5 m) %.4f m  ·  reference %.4f m  ·  Δ %.4f m")%[float(n[32]),float(r[32]),abs(float(n[32])-float(r[32]))]
		elif model=="drag":
			live.text=Locale.t("PINN: спад %.3f м  ·  v %.3f м/с  ·  vₜ %.3f м/с","PINN: drop %.3f m  ·  v %.3f m/s  ·  vₜ %.3f m/s")%[float(n[0]),float(n[1]),sqrt(float(data.params.mass)*float(data.params.gravity)/float(data.params.drag))]
		elif model=="circuit":
			live.text=Locale.t("PINN: V %.3f В  ·  I %.3f мА  ·  Q %.3f мКл","PINN: V %.3f V  ·  I %.3f mA  ·  Q %.3f mC")%[float(n[0]),(float(data.params.voltage)-float(n[0]))/float(data.params.resistance),float(data.params.capacitance)*float(n[0])]
		elif model=="orbit":
			live.text="PINN: r %.3f DU  ·  |v| %.3f DU/TU  ·  E %.4f"%[Vector2(float(n[0]),float(n[1])).length(),Vector2(float(n[2]),float(n[3])).length(),float(data.energy_pinn[i])]
	suppress_seek=true
	seek.value=q
	suppress_seek=false
	time_label.text="t = %.2f / %.2f %s  ·  %.2f×"%[time,duration,"TU" if model=="orbit" else Locale.t("с","s"),speed]

func format_value(v: float) -> String:
	return sci(v) if v!=0 and (absf(v)<.001 or absf(v)>9999) else "%.4f"%v

func update_comparison(i: int) -> void:
	if data.is_empty() or compare_values.is_empty(): return
	var j: int=direct_channel_index()
	var a: float=float(data.pinn[i][j]); var b: float=float(data.reference[i][j])
	compare_values[0].text=format_value(a); compare_values[1].text=format_value(b); compare_values[2].text=format_value(absf(a-b))
	measurement_card.visible=false
	measured_note.text=Locale.t("Прогноз PINN. Підключіть вимірювання для перевірки.","PINN prediction. Attach observations for validation.")
	if not is_instance_valid(direct_experiment) or direct_experiment.last.is_empty() or direct_experiment.current_key!=model: return
	var v: Dictionary=direct_experiment.last
	var g: Dictionary=v.groups.get(str(j),{})
	if g.is_empty(): return
	measurement_card.visible=true
	var nearest: int=-1; var distance: float=INF
	for k in g.indices:
		if v.predicted[k]==null: continue
		var dt: float=absf(float(v.coords[k][0])-float(data.t[i]))
		if dt<distance: nearest=k; distance=dt
	compare_values[3].text="—" if nearest<0 else format_value(float(v.observed[nearest]))
	if nearest>=0:
		var h: String="—" if v.interval==null else format_value(float(v.interval[nearest]))
		measured_note.text=Locale.t("Точка t=%.4f · ±%s · залишок %s (у час виміру)","Sample t=%.4f · ±%s · residual %s (at observation time)")%[float(v.coords[nearest][0]),h,format_value(float(v.residual[nearest]))]

func direct_channel_index() -> int:
	return clampi(channel,0,64) if field_model() else channel

func replay_overlays(residuals: bool) -> Array:
	if not is_instance_valid(direct_experiment) or direct_experiment.current_key!=model or direct_experiment.last.is_empty(): return []
	var v: Dictionary=direct_experiment.last
	var g: Dictionary=v.groups.get(str(direct_channel_index()),{})
	var out: Array=[]
	for held in [false,true]:
		var xs: Array=[]; var ys: Array=[]; var es: Array=[]; var ok: Array=[]
		for i in g.get("indices",[]):
			if bool(v.holdout[i])!=held: continue
			xs.append(v.coords[i][0]); ys.append(v.residual[i] if residuals else v.observed[i]); es.append(null if v.interval==null else v.interval[i]); ok.append(v.inside[i])
		if not xs.is_empty():
			var line: Dictionary={"name":Locale.t("Контроль","Holdout") if held else Locale.t("Виміри","Observations"),"x":xs,"y":ys,"inside":ok,"points":true,"color":5 if held else 6}
			if not residuals: line["error"]=es
			out.append(line)
			if residuals and v.interval!=null:
				var lower: Array=[]
				for e in es: lower.append(-float(e))
				out.append({"name":"+Δ","x":xs,"y":es,"points":true,"color":4}); out.append({"name":"−Δ","x":xs,"y":lower,"points":true,"color":4})
	return out

func current_forward_parameters() -> Dictionary:
	if direct_plate_active:
		var v: Dictionary=research.plate_field.data
		return {"alpha":v.get("alpha",research.plate_alpha.value),"amplitude":v.get("amplitude",research.plate_amplitude.value),"ambient":v.get("ambient",research.plate_ambient.value)}
	return data.get("params",{}).duplicate(true)

func sync_forward_experiment() -> void:
	if direct_plate_active:
		var d: Dictionary=research.plate_field.data
		var changed: bool=d.is_empty() or not is_equal_approx(float(d.get("alpha",0)),research.plate_alpha.value) or not is_equal_approx(float(d.get("amplitude",0)),research.plate_amplitude.value) or not is_equal_approx(float(d.get("ambient",0)),research.plate_ambient.value)
		direct_experiment.set_trace("plate",{} if changed else d)
	else: direct_experiment.set_trace(model,{} if dirty_params or loading else data)

func attach_latest_experiment() -> void:
	sync_forward_experiment()
	direct_experiment.use_latest("plate" if direct_plate_active else model)
	direct_experiment.open_for_model()

func replay_updated() -> void:
	if not is_instance_valid(direct_experiment): return
	if is_instance_valid(replay_note):
		replay_note.text=direct_experiment.summary if not direct_experiment.summary.is_empty() else (Locale.t("Немає підключеного досліду","No experiment attached") if direct_experiment.attached.is_empty() else direct_experiment.status_note.text)
	if not direct_plate_active and not data.is_empty() and is_instance_valid(chart): configure_chart()

func set_reference_visibility(value: bool) -> void:
	reference_visible=value; apply_reference_visibility()
	if not data.is_empty(): configure_chart(); refresh_sample(true)

func apply_reference_visibility() -> void:
	world.show_ref=reference_visible
	if world.comparison_layers: world.set_presentation(2 if reference_visible else 0)
	else: world.update_camera()
	if is_instance_valid(reference_legend): reference_legend.visible=reference_visible
	if compare_cards.size()>2:
		compare_cards[1].visible=reference_visible; compare_cards[2].visible=reference_visible

func open_measurements() -> void:
	measurement_dialog.popup_centered_ratio(.65)

func load_measurements(path: String) -> void:
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null or f.get_length()>10000000:
		status.text=Locale.t("CSV недоступний або перевищує 10 МБ.","CSV unavailable or larger than 10 MB.")
		return
	var header:=f.get_csv_line()
	if header.size()!=2 or header[0].strip_edges()!="t" or header[1].strip_edges()!="value":
		status.text=Locale.t("Очікується заголовок t,value.","Expected header t,value.")
		return
	var values: Array[Vector2]=[]
	while not f.eof_reached():
		var line:=f.get_csv_line()
		if line.size()==1 and line[0].strip_edges().is_empty(): continue
		if line.size()!=2 or not line[0].is_valid_float() or not line[1].is_valid_float():
			status.text=Locale.t("Некоректний CSV: потрібні два числа.","Invalid CSV: two numbers required.")
			return
		var v:=Vector2(float(line[0]),float(line[1]))
		if not v.is_finite() or (not values.is_empty() and v.x<=values[-1].x):
			status.text=Locale.t("Час має суворо зростати, значення скінченні.","Time must be strictly increasing; values must be finite.")
			return
		values.append(v)
		if values.size()>100000:
			status.text=Locale.t("Ліміт 100 000 вимірів.","Limit: 100,000 measurements.")
			return
	if values.size()<2:
		status.text=Locale.t("Потрібні щонайменше два виміри.","At least two measurements are required.")
		return
	measured=values
	status.text=Locale.t("CSV накладено для поточного каналу. Ваги мережі не змінюються.","CSV overlaid on the current channel. Network weights are unchanged.")
	refresh_sample(true)

func _process(delta: float) -> void:
	if tour_contact:
		tour_time+=delta
		if tour_time>.5 and not playing and time==0:
			speed=1.
			toggle_play()
		if tour_time>9.1:
			get_tree().quit()
			return
	if workspace_mode=="direct" and not direct_plate_active and dirty_params and auto_predict.button_pressed and not loading:
		change_wait-=delta
		if change_wait<=0: predict()
	if tour:
		tour_time+=delta
		if tour_index>=tour_models.size():
			if tour_time<5.7:
				research.plate_seek.value=clampf(tour_time/6,0,1)
			elif tour_time<11.4:
				if research.tabs.current_tab!=1:
					research.open_center(1)
					research.show_inverse_demo()
			else:
				get_tree().quit()
			return
		if tour_time>5.5:
			tour_index+=1
			if tour_index>=tour_models.size():
				if tour_extended:
					tour_time=0
					playing=false
					research.open_center(2)
				else: get_tree().quit()
				return
			tour_time=0
			choose(tour_models[tour_index])
			inspector_tabs.current_tab=0
			forces_toggle.button_pressed=false
		if tour_time>.8 and not playing and time==0:
			speed=float(data.t[-1])/3.8
			toggle_play()
		if tour_time>2.0 and tour_time<2.2:
			forces_toggle.button_pressed=true
			inspector_tabs.current_tab=1
		if tour_extended:
			var focused:=tour_time>3.2 and tour_time<5.1
			if focused!=world.focus_object:
				focus_toggle.button_pressed=focused
		if tour_time>.8:
			world.yaw=.14+sin(tour_time*.55)*.16
			world.update_camera()
	if playing and not data.is_empty():
		time=minf(time+delta*speed,float(data.t[-1]))
		refresh_sample()
		if time>=float(data.t[-1]):
			playing=false
			play_button.text=Locale.t("Старт","Start")
	if job!="":
		poll-=delta
		if poll<=0 and client.get_http_client_status()==HTTPClient.STATUS_DISCONNECTED:
			poll=.5
			send("poll",API+"/jobs/"+job)

func switch_language() -> void:
	if loading or inverse_lab.busy or not evidence_lab.pending.is_empty() or not research.pending.is_empty() or not scientific_lab.pending.is_empty():
		var dialog=AcceptDialog.new(); dialog.dialog_text=Locale.t("Завершіть поточний експеримент перед зміною мови.","Finish the current experiment before switching language."); add_child(dialog); dialog.popup_centered(); return
	if evidence_lab.view_mode==0 and is_instance_valid(evidence_lab.selector):
		evidence_lab.forms_by_system[evidence_lab.laboratory_system]=evidence_lab.capture_settings()
		evidence_lab.result_by_system[evidence_lab.laboratory_system]=evidence_lab.last.duplicate(true)
	var opt: Dictionary={}
	for k in inverse_lab.optional_rows:
		var item: Dictionary=inverse_lab.optional_rows[k]; opt[k]=[item.check.button_pressed,item.spin.value]
	Locale.snapshot={"workspace":workspace_mode,"case":inverse_lab.index,"solved":inverse_lab.solved,"inverse":inverse_lab.data.duplicate(true),"mode":inverse_lab.source_mode(),"input":inverse_lab.custom_text.text,"custom_example":inverse_lab.custom_example,"values":[inverse_lab.noise.value,inverse_lab.count.value,inverse_lab.seed_input.value,inverse_lab.truth.value],"optional":opt,"chart":inverse_lab.chart_page,"scene":inverse_lab.scene_panel.visible,"analysis":inverse_lab.analysis_panel.visible,"reveal":inverse_lab.reveal.button_pressed,"compare":inverse_lab.comparison_select.selected,"presentation":inverse_lab.view_select.selected,"follow":inverse_lab.follow_active,"labels":inverse_lab.labels_active,"phase":inverse_lab.seek.value,"direct_model":model,"direct_data":data.duplicate(true),"direct_plate":direct_plate_active,"plate_data":research.plate_field.data.duplicate(true),"plate_controls":[research.plate_alpha.value,research.plate_amplitude.value,research.plate_ambient.value,research.plate_seek.value,research.plate_view.selected],"evidence_mode":evidence_lab.view_mode,"evidence_system":evidence_lab.laboratory_system,"evidence_page":evidence_lab.current_page,"evidence_settings":evidence_lab.capture_settings(),"evidence_data":evidence_lab.last.duplicate(true),"inverse_cases":inverse_lab.case_states.duplicate(true),"evidence_forms":evidence_lab.forms_by_system.duplicate(true),"evidence_results":evidence_lab.result_by_system.duplicate(true),"spring":[inverse_lab.spring_mode.selected,inverse_lab.spring_fraction.value,inverse_lab.spring_epochs.value,inverse_lab.spring_seed.value,inverse_lab.spring_weight.value]}
	Locale.snapshot["scientific"]=scientific_lab.capture_state()
	Locale.snapshot["direct_attachment"]=direct_experiment.attached.duplicate(true)
	Locale.snapshot["direct_uncertainty"]=direct_experiment.current_uncertainty()
	Locale.snapshot["direct_reference"]=reference_visible
	Locale.toggle_language()
	get_tree().reload_current_scene()

func restore_language_state() -> void:
	var d: Dictionary=Locale.snapshot.duplicate(true); Locale.snapshot.clear()
	if d.is_empty(): return
	inverse_lab.select_case(int(d["case"]))
	inverse_lab.case_states=d.get("inverse_cases",{}).duplicate(true)
	evidence_lab.forms_by_system=d.get("evidence_forms",{}).duplicate(true)
	evidence_lab.result_by_system=d.get("evidence_results",{}).duplicate(true)
	inverse_lab.resetting=true
	inverse_lab.select_source_mode(int(d.mode)); inverse_lab.source_ui()
	if d.has("spring"):
		inverse_lab.spring_mode.select(d.spring[0]); inverse_lab.spring_fraction.value=d.spring[1]; inverse_lab.spring_epochs.value=d.spring[2]; inverse_lab.spring_seed.value=d.spring[3]; inverse_lab.spring_weight.value=d.spring[4]
	inverse_lab.noise.value=d["values"][0]; inverse_lab.count.value=d["values"][1]; inverse_lab.seed_input.value=d["values"][2]; inverse_lab.truth.value=d["values"][3]
	inverse_lab.custom_example=bool(d.get("custom_example",false))
	inverse_lab.custom_text.text=d.input
	for k in d.optional:
		if not inverse_lab.optional_rows.has(k): continue
		var item: Dictionary=inverse_lab.optional_rows[k]; item.check.set_pressed_no_signal(d.optional[k][0]); item.spin.value=d.optional[k][1]; item.spin.editable=d.optional[k][0]
	inverse_lab.resetting=false
	inverse_lab.source_ui()
	inverse_lab.update_known(); inverse_lab.reveal.set_pressed_no_signal(d.reveal); inverse_lab.comparison_select.select(d.compare)
	inverse_lab.view_select.select(int(d.get("presentation",0)))
	inverse_lab.follow_active=bool(d.get("follow",false)); inverse_lab.labels_active=bool(d.get("labels",false))
	if not d.inverse.is_empty(): inverse_lab.render(d.inverse,d.solved)
	else: inverse_lab.invalidate(0)
	inverse_lab.seek.value=float(d.get("phase",0.0))
	if d.chart>=0 and d.chart<inverse_lab.charts.size(): inverse_lab.choose_chart_page(int(d.chart))
	inverse_lab.scene_panel.visible=d.scene; inverse_lab.analysis_panel.visible=d.analysis
	inverse_lab.analysis_toggle_button.text=Locale.t("Розгорнути","Expand") if d.scene else Locale.t("Згорнути","Collapse")
	inverse_lab.scene_toggle_button.text=Locale.t("3D / весь екран","3D / full screen") if d.analysis else Locale.t("Показати аналітику","Show analytics")
	if d.workspace=="scientific":
		scientific_lab.restore_state(d.get("scientific",{}))
	elif d.workspace=="direct":
		reference_visible=bool(d.get("direct_reference",false)); reference_toggle.set_pressed_no_signal(reference_visible)
		choose(str(d.direct_model))
		if not d.direct_data.is_empty(): set_result(d.direct_data,Locale.t("Контрольний результат","Verification result"))
		show_workspace("direct")
		if d.get("direct_plate",false):
			show_direct_plate()
			var pc: Array=d.get("plate_controls",[])
			if pc.size()>=4:
				research.plate_alpha.value=pc[0]; research.plate_amplitude.value=pc[1]; research.plate_ambient.value=pc[2]; research.plate_seek.value=pc[3]
			if not d.get("plate_data",{}).is_empty(): research.show_plate(d.plate_data)
			if pc.size()>=5:
				research.plate_view.select(int(pc[4])); research.set_plate_view(int(pc[4]))
			research.mark_plate_dirty(0)
		if not d.get("direct_attachment",{}).is_empty():
			direct_experiment.attached=d.direct_attachment
			direct_experiment.attached["uncertainty"]=d.get("direct_uncertainty",direct_experiment.attached.uncertainty)
			direct_experiment.rebuild_choices(); direct_experiment.load_settings(); direct_experiment.refresh()
	elif d.workspace=="evidence":
		evidence_lab.laboratory_system=int(d.get("evidence_system",0))
		evidence_lab.open_center(int(d.evidence_mode))
		evidence_lab.restore_settings(d.get("evidence_settings",{}))
		if not d.evidence_data.is_empty() and int(d.evidence_mode)!=3:
			if int(d.evidence_mode)==0:
				if d.evidence_data.get("origin","")=="codee laboratory": evidence_lab.render_spring(d.evidence_data)
				else: evidence_lab.render_empirical(d.evidence_data)
			elif int(d.evidence_mode)==1: evidence_lab.render_local_repeats()
			elif int(d.evidence_mode)==2: evidence_lab.render_numeric(d.evidence_data)
			elif d.evidence_data.has("report"): evidence_lab.render_empirical(d.evidence_data)
			elif d.evidence_data.get("origin","")=="codee laboratory": evidence_lab.render_spring(d.evidence_data)
			else: evidence_lab.render_inverse_archive(d.evidence_data,"plate" if str(d.evidence_data.kind).begins_with("plate") else ("pendulum_inverse" if str(d.evidence_data.model)=="pendulum" else str(d.evidence_data.model)))
			evidence_lab.choose_graph_page(int(d.get("evidence_page",0)))

func show_methods() -> void:
	var path: String="res://documentation/methods_"+Locale.language+".txt"
	report_dialog.title=Locale.t("Фізичні моделі та методика","Physical models and methodology")
	report_text.text=FileAccess.get_file_as_string(path)
	report_dialog.popup_centered()

func open_numeric_for_model() -> void:
	if not evidence_lab.pending.is_empty(): return
	var key: String="plate2d" if direct_plate_active else model
	var params: Dictionary={}
	if direct_plate_active:
		params={"alpha":research.plate_alpha.value,"amplitude":research.plate_amplitude.value,"ambient":research.plate_ambient.value}
	else:
		for name in field_controls: params[name]=field_controls[name].value
	evidence_lab.open_center(2)
	var selected: int=evidence_lab.MODELS.find(key)
	if selected<0: return
	evidence_lab.selector.select(selected); evidence_lab.rebuild_numeric()
	for name in params:
		if evidence_lab.numeric_params.has(name): evidence_lab.numeric_params[name].value=params[name]

func open_forward_params(key: String, values: Dictionary, experiment: Dictionary={}) -> void:
	if loading: return
	if not experiment.is_empty(): direct_experiment.remember(experiment,str(experiment.get("measurement_source",Locale.t("Обернена задача","Inverse experiment"))))
	if key=="plate":
		show_direct_plate()
		for item in [[research.plate_alpha,"alpha"],[research.plate_amplitude,"amplitude"],[research.plate_ambient,"ambient"]]:
			item[0].step=.00000001
			if values.has(item[1]): item[0].value=float(values[item[1]])
		if not experiment.is_empty(): direct_experiment.use_latest(key)
		direct_experiment.invalidate_trace()
		research.request_plate()
		return
	choose(key)
	editing_params=true
	for k in values:
		if field_controls.has(k): field_controls[k].value=float(values[k])
	if key=="projectile" and is_instance_valid(contact_toggle): contact_toggle.set_pressed_no_signal(false)
	editing_params=false
	show_workspace("direct")
	inspector_tabs.current_tab=0
	if not experiment.is_empty(): direct_experiment.use_latest(key)
	direct_experiment.invalidate_trace()
	predict()
