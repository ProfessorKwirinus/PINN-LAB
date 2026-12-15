extends Control
const API="http://127.0.0.1:8771"
const CHART=preload("res://scripts/InversePlot.gd")
const MAPS=preload("res://scripts/InverseMaps.gd")
const SCENE=preload("res://scripts/InverseScene.gd")
const TABLE=preload("res://scripts/MeasurementTable.gd")
var table_button: Button
var preview_input_button: Button
var preview_pending: bool=false
var no_data_button: Button
var guide_label: Label
var forward_check_button: Button
var science_button: Button
var measurement_dialog
var spring_controls: VBoxContainer
var spring_mode: OptionButton
var spring_fraction: SpinBox
var spring_epochs: SpinBox
var spring_seed: SpinBox
var spring_weight: SpinBox
const CASES=["oscillator","heat","plate","projectile","pendulum","drag","circuit","wave","orbit"]
const UK_NAMES=["Підвіска","Тепловий стрижень","Теплова пластина","Балістика","Маятник","Опір повітря","RC-коло","Струна","Орбітальна механіка"]
const EN_NAMES=["Suspension","Heat rod","Heat plate","Projectile motion","Pendulum","Air resistance","RC circuit","String","Orbital mechanics"]
const PARAMETERS_UK=["c, кг/с","α, 10⁻⁴ м²/с","α, безрозмірне","g, м/с²","L, м","b, кг/м","R, кОм","c, м/с","μ, DU³/TU²"]
const PARAMETERS_EN=["c, kg/s","α, 10⁻⁴ m²/s","α, dimensionless","g, m/s²","L, m","b, kg/m","R, kΩ","c, m/s","μ, DU³/TU²"]
const DEFAULTS=[0.62,1.7,0.09,8.7,1.55,0.09,1.55,1.1,1.2]
const TRUTH_RANGES=[[0,1.5,0.01],[0.2,2,0.01],[0.03,0.15,0.001],[1.62,15,0.01],[1,3,0.01],[0.005,0.12,0.001],[0.5,2,0.01],[0.25,1.5,0.01],[0.6,1.4,0.01]]
const EXTENDED_DEFAULTS={"projectile":{"speed":10.0,"angle":48.0,"gravity":8.7,"height":0.5},"pendulum":{"length":1.55,"angle":55.0,"gravity":9.81,"duration":6.0},"drag":{"mass":1.2,"drag":0.09,"gravity":9.81,"initial_speed":0.0,"duration":4.0},"circuit":{"resistance":1.55,"capacitance":1.0,"voltage":12.0,"initial_fraction":0.05,"duration":5.0},"wave":{"wave_speed":1.1,"amplitude":0.7,"duration":5.0},"orbit":{"radius":2.0,"mu":1.2,"velocity_ratio":0.95,"duration":12.0}}
const Y_UK=["Зміщення, м","Температура, °C","Температура, °C","Висота, м","Кут, рад","Швидкість падіння, м/с","Напруга, В","Зміщення струни, м","Координата y, DU"]
const Y_EN=["Displacement, m","Temperature, °C","Temperature, °C","Height, m","Angle, rad","Fall velocity, m/s","Voltage, V","String displacement, m","Coordinate y, DU"]
const UNIT_UK=["м","°C","°C","м","рад","м/с","В","м","DU"]
const UNIT_EN=["m","°C","°C","m","rad","m/s","V","m","DU"]
const EXTRA_UNKNOWN={"pendulum":["angle"],"drag":["initial_speed"],"circuit":["voltage","initial_fraction"],"wave":["amplitude"]}
const OPTIONAL_FIELDS={
	"oscillator":[
		{"key":"mass","uk":"Маса, кг","en":"Mass, kg","min":0.5,"max":3.0,"default":1.0,"step":0.1},
		{"key":"stiffness","uk":"Жорсткість, Н/м","en":"Stiffness, N/m","min":1.0,"max":8.0,"default":5.4,"step":0.1},
		{"key":"amplitude","uk":"Амплітуда, м","en":"Amplitude, m","min":0.3,"max":2.0,"default":1.4,"step":0.05},
		{"key":"duration","uk":"Тривалість, с","en":"Duration, s","min":2.0,"max":8.0,"default":6.2,"step":0.1}
	],
	"heat":[
		{"key":"amplitude","uk":"Амплітуда, °C","en":"Amplitude, °C","min":20.0,"max":100.0,"default":72.0,"step":1.0},
		{"key":"ambient","uk":"Фон, °C","en":"Ambient, °C","min":10.0,"max":35.0,"default":18.0,"step":1.0},
		{"key":"duration","uk":"Тривалість, с","en":"Duration, s","min":0.5,"max":3.0,"default":2.4,"step":0.1}
	],
	"plate":[
		{"key":"amplitude","uk":"Амплітуда, °C","en":"Amplitude, °C","min":20.0,"max":120.0,"default":80.0,"step":1.0},
		{"key":"ambient","uk":"Фон, °C","en":"Ambient, °C","min":10.0,"max":35.0,"default":20.0,"step":1.0},
		{"key":"resolution","uk":"Сітка","en":"Grid","min":17.0,"max":41.0,"default":21.0,"step":2.0},
		{"key":"frames","uk":"Часові кадри","en":"Time frames","min":11.0,"max":31.0,"default":15.0,"step":2.0}
	],
"projectile":[{"key":"speed","uk":"Початкова швидкість, м/с","en":"Initial speed, m/s","min":3,"max":20,"default":10.0,"step":0.1},{"key":"angle","uk":"Початковий кут, °","en":"Initial angle, °","min":15,"max":75,"default":48.0,"step":0.1},{"key":"height","uk":"Початкова висота, м","en":"Initial height, m","min":0.2,"max":2,"default":0.5,"step":0.1}],"pendulum":[{"key":"angle","uk":"Початковий кут, °","en":"Initial angle, °","min":10,"max":85,"default":55.0,"step":0.1},{"key":"gravity","uk":"Прискорення тяжіння, м/с²","en":"Gravitational acceleration, m/s²","min":1.62,"max":15,"default":9.81,"step":0.1},{"key":"duration","uk":"Тривалість, с","en":"Duration, s","min":2,"max":8,"default":6.0,"step":0.1}],"drag":[{"key":"mass","uk":"Маса, кг","en":"Mass, kg","min":0.5,"max":4,"default":1.2,"step":0.1},{"key":"gravity","uk":"Прискорення тяжіння, м/с²","en":"Gravitational acceleration, m/s²","min":1.62,"max":15,"default":9.81,"step":0.1},{"key":"initial_speed","uk":"Початкова швидкість, м/с","en":"Initial speed, m/s","min":0,"max":12,"default":0.0,"step":0.1},{"key":"duration","uk":"Тривалість, с","en":"Duration, s","min":1,"max":5,"default":4.0,"step":0.1}],"circuit":[{"key":"capacitance","uk":"Ємність, мФ","en":"Capacitance, mF","min":0.5,"max":2,"default":1.0,"step":0.1},{"key":"voltage","uk":"Напруга джерела, В","en":"Source voltage, V","min":3,"max":24,"default":12.0,"step":0.1},{"key":"initial_fraction","uk":"Початкова частка заряду","en":"Initial charge fraction","min":0,"max":0.8,"default":0.05,"step":0.01},{"key":"duration","uk":"Тривалість, с","en":"Duration, s","min":1,"max":8,"default":5.0,"step":0.1}],"wave":[{"key":"amplitude","uk":"Амплітуда, м","en":"Amplitude, m","min":0.1,"max":1.0,"default":0.7,"step":0.1},{"key":"duration","uk":"Тривалість, с","en":"Duration, s","min":1,"max":8,"default":5.0,"step":0.1}],"orbit":[{"key":"radius","uk":"Початковий радіус, DU","en":"Initial radius, DU","min":1.5,"max":2.5,"default":2.0,"step":0.1},{"key":"velocity_ratio","uk":"Відношення швидкостей","en":"Velocity ratio","min":0.82,"max":1.12,"default":0.95,"step":0.01},{"key":"duration","uk":"Тривалість, TU","en":"Duration, TU","min":2,"max":18,"default":12.0,"step":0.1}]
}
var app: Control
var index: int=0
var lang: String="uk"
var comparison_select: OptionButton
var generator_button: Button
var fixed_controls: VBoxContainer
var optional_caption: Label
var custom_caption: Label
var camera_button: Button
var follow_target: OptionButton
var last_error: String=""
var nav: Array=[]
var nav_legacy_button: Button
var evidence_button: Button
var repeat_button: Button
var numeric_button: Button
var left_title: Label
var left_evidence_label: Label
var left_control_label: Label
var left_note: Label
var source_caption: Label
var scene_title_label: Label
var analysis_caption: Label
var panel01: Label
var panel02: Label
var data_source_select: OptionButton
var lang_button: Button
var noise: SpinBox
var count: SpinBox
var seed_input: SpinBox
var truth: SpinBox
var title_label: Label
var question: Label
var known_label: Label
var status: Label
var data_label: Label
var winner: Label
var pin_value: Label
var classic_value: Label
var delta_value: Label
var stats: VBoxContainer
var run: Button
var saved: Button
var export_btn: Button
var reveal: CheckButton
var chart_select: OptionButton
var chart_group_select: OptionButton
var chart_names: Array=[]
var chart_groups: Array=[]
var chart_page: int=0
var chart_group: int=0
const RESULT_TABLE=preload("res://scripts/ResultTable.gd")
var chart_box: VBoxContainer
var charts: Array=[]
var scene_panel: PanelContainer
var analysis_panel: PanelContainer
var scene_world: Node3D
var scene_view: SubViewportContainer
var scene_label: Label
var seek: HSlider
var play: Button
var plate_method: OptionButton
var client: HTTPRequest
var data: Dictionary={}
var solved: bool=false
var resetting: bool=false
var busy: bool=false
var playing: bool=false
var initialized: bool=false
var result_origin: String=""
var inputs: Array=[]
var scene_toggle_button: Button
var analysis_toggle_button: Button
var follow_button: Button
var view_select: OptionButton
var case_states: Dictionary={}
var current_case_ready: bool=false
var follow_active: bool=false
var labels_active: bool=false
var generator: VBoxContainer
var generator_desc: Label
var custom_box: VBoxContainer
var custom_help: Label
var custom_text: TextEdit
var custom_example: bool=false
var custom_status: Label
var custom_file: FileDialog
var optional_box: VBoxContainer
var optional_rows: Dictionary={}
var option_rows_by_case: Dictionary={}
var preview_example_button: Button
var clear_custom_button: Button

func l(uk: String, en: String) -> String:
	return uk if lang=="uk" else en

func case_name(i: int) -> String:
	return UK_NAMES[i] if lang=="uk" else EN_NAMES[i]

func parameter_name(i: int) -> String:
	return PARAMETERS_UK[i] if lang=="uk" else PARAMETERS_EN[i]

func build(owner_app: Control) -> void:
	app=owner_app
	lang=Locale.language
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	var layout=app.hbox(self,12)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var rail=app.panel(layout,204)
	var left=app.vbox(rail,8)
	left_title=app.section(left,l("ОБЕРНЕНІ ЗАДАЧІ","INVERSE PROBLEMS"))
	nav.resize(CASES.size())
	for group in [[l("МЕХАНІКА","MECHANICS"),[3,0,4,5]],[l("ПОЛЯ ТА ХВИЛІ","FIELDS AND WAVES"),[1,7,2]],[l("ЕЛЕКТРОНІКА / КОСМОС","ELECTRONICS / SPACE"),[6,8]]]:
		app.section(left,group[0])
		for i in group[1]:
			var case_index: int=int(i)
			var b=app.button(left,"",func(): select_case(case_index))
			b.alignment=HORIZONTAL_ALIGNMENT_LEFT; b.toggle_mode=true; b.custom_minimum_size.y=39
			nav[case_index]=b
	app.split_line(left)
	left_evidence_label=app.section(left,l("ЛАБОРАТОРНІ ДОКАЗИ","LABORATORY EVIDENCE"))
	evidence_button=app.button(left,"",open_measured_experiment)
	evidence_button.alignment=HORIZONTAL_ALIGNMENT_LEFT
	repeat_button=app.button(left,"",func(): app.evidence_lab.open_center(1))
	repeat_button.alignment=HORIZONTAL_ALIGNMENT_LEFT
	app.split_line(left)
	left_control_label=app.section(left,l("КОНТРОЛЬ","CONTROL"))
	nav_legacy_button=app.button(left,"",func(): app.show_workspace("direct"))
	nav_legacy_button.alignment=HORIZONTAL_ALIGNMENT_LEFT
	numeric_button=app.button(left,"",func(): app.evidence_lab.open_center(2))
	numeric_button.alignment=HORIZONTAL_ALIGNMENT_LEFT
	for node in [left_evidence_label,evidence_button,repeat_button,left_control_label,nav_legacy_button,numeric_button]: node.hide()
	var gap=Control.new(); gap.size_flags_vertical=Control.SIZE_EXPAND_FILL; left.add_child(gap)
	left_note=app.label(left,"",13,Color("#9bb0cb")); left_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

	var center=app.vbox(layout,8); center.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var header_row=app.hbox(center,8)
	title_label=app.label(header_row,"",25)
	title_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	lang_button=app.button(header_row,"EN" if lang=="uk" else "UK",func(): app.switch_language())
	lang_button.hide()
	question=app.label(center,"",14,Color("#9bb0cb")); question.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	scene_panel=app.panel(center); scene_panel.size_flags_vertical=Control.SIZE_EXPAND_FILL; scene_panel.size_flags_stretch_ratio=2.0
	var scene_box=app.vbox(scene_panel,5)
	var sr=app.hbox(scene_box,6)
	scene_title_label=app.label(sr,"",12,Color("#9bb0cb")); scene_title_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	plate_method=OptionButton.new()
	for name in ["PINN",l("Класичний","Classical"),l("Інтерполяція","Interpolation"),l("Еталон","Reference")]: plate_method.add_item(name)
	plate_method.item_selected.connect(func(i): scene_world.paint_plate(["PINN","classical","baseline","reference"][i]))
	sr.add_child(plate_method); plate_method.hide()
	comparison_select=OptionButton.new(); comparison_select.fit_to_longest_item=false; comparison_select.clip_text=true; comparison_select.custom_minimum_size.x=190
	comparison_select.add_item(l("Формула з підбором параметрів","Formula with parameter fitting"))
	comparison_select.add_item(l("Формула без підбору","Formula without fitting"))
	comparison_select.item_selected.connect(change_comparison)
	comparison_select.tooltip_text=l("Виберіть фізичну модель з оціненими параметрами або формулу без підбору.","Select a fitted physical model or a formula with preset parameters without fitting.")
	sr.add_child(comparison_select); comparison_select.hide()
	scene_view=SubViewportContainer.new(); scene_view.stretch=true; scene_view.custom_minimum_size.y=205; scene_view.size_flags_vertical=Control.SIZE_EXPAND_FILL; scene_box.add_child(scene_view)
	scene_label=app.label(scene_box,"",13,Color("#9bb0cb")); scene_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var vp=SubViewport.new(); vp.size=Vector2i(940,360); vp.own_world_3d=true; vp.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE; scene_view.add_child(vp)
	scene_world=SCENE.new(); vp.add_child(scene_world)
	scene_view.gui_input.connect(camera_input)
	scene_view.resized.connect(func(): scene_world.call_deferred("update_camera"))
	var play_row=app.hbox(scene_box,5)
	camera_button=app.button(play_row,l("Огляд стенда","Fit view"),reset_camera)
	camera_button.tooltip_text=l("Повернути ракурс, у якому видно весь стенд.","Restore a view of the entire rig.")
	follow_button=app.button(play_row,l("Стежити","Follow"),toggle_follow)
	follow_button.tooltip_text=l("Прив’язати камеру до рухомого тіла або вимірювальної області.","Attach camera to the moving body or measurement region.")
	follow_target=OptionButton.new(); follow_target.add_item("PINN"); follow_target.add_item(l("Фізична модель","Physics model")); follow_target.fit_to_longest_item=false; follow_target.clip_text=true; follow_target.custom_minimum_size.x=110; follow_target.size_flags_horizontal=Control.SIZE_EXPAND_FILL; play_row.add_child(follow_target)
	follow_target.hide()
	follow_target.tooltip_text=l("Оберіть, за яким прогнозом стежитиме камера.","Choose which prediction the camera follows.")
	view_select=OptionButton.new(); view_select.fit_to_longest_item=false; view_select.clip_text=true; view_select.custom_minimum_size.x=146; view_select.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for title in ["PINN",l("Фізична модель","Physics model"),l("Порівняти обидва","Compare both")]: view_select.add_item(title)
	play_row.add_child(view_select); view_select.select(0); view_select.hide(); view_select.item_selected.connect(change_view)
	var playback_row=app.hbox(scene_box,6)
	scene_toggle_button=app.button(playback_row,l("3D / весь екран","3D / full screen"),toggle_scene_size)
	play=app.button(playback_row,l("▶ Відтворити","▶ Play"),toggle_play); play.disabled=true
	var timeline=playback_row
	seek=HSlider.new(); seek.min_value=0; seek.max_value=1; seek.step=.001; seek.size_flags_horizontal=Control.SIZE_EXPAND_FILL; seek.editable=false; timeline.add_child(seek); seek.value_changed.connect(scrub)

	var analysis=app.panel(center); analysis_panel=analysis; analysis.size_flags_vertical=Control.SIZE_EXPAND_FILL; analysis.size_flags_stretch_ratio=1.0
	var ab=app.vbox(analysis,5)
	var ar=app.hbox(ab,8)
	analysis_caption=app.section(ar,l("Аналітика","Analysis")); analysis_caption.hide()
	chart_group_select=OptionButton.new(); chart_group_select.fit_to_longest_item=false; chart_group_select.custom_minimum_size.x=185
	for name in [l("Виміри й реконструкція","Data and reconstruction"),l("Точність методів","Method accuracy"),l("Аналіз чутливості","Sensitivity analysis"),l("Діагностика моделі","Model diagnostics")]: chart_group_select.add_item(name)
	ar.add_child(chart_group_select); chart_group_select.item_selected.connect(select_chart_group)
	chart_select=OptionButton.new(); chart_select.fit_to_longest_item=false; chart_select.clip_text=true; chart_select.size_flags_horizontal=Control.SIZE_EXPAND_FILL; ar.add_child(chart_select); chart_select.item_selected.connect(func(i): show_chart(chart_select.get_item_id(i)))
	analysis_toggle_button=app.button(ar,l("Розгорнути","Expand"),toggle_analysis_size)
	chart_box=app.vbox(ab,0); chart_box.size_flags_vertical=Control.SIZE_EXPAND_FILL

	var inspector=app.panel(layout,326)
	var inspector_scroll=ScrollContainer.new(); inspector_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED; inspector_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL; inspector.add_child(inspector_scroll)
	var right=app.vbox(inspector_scroll,8); right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	panel01=app.section(right,l("ДАНІ ТА УМОВИ","DATA AND CONDITIONS"))
	data_label=app.label(right,"",13,Color("#45d8c7")); data_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var settings=app.vbox(right,6); settings.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	known_label=app.label(settings,"",13,Color("#aebccd")); known_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	source_caption=app.label(settings,"",12,Color("#9bb0cb"))
	data_source_select=OptionButton.new(); data_source_select.fit_to_longest_item=false; data_source_select.clip_text=true; settings.add_child(data_source_select); data_source_select.item_selected.connect(func(_i): change_source_mode(source_mode()))
	evidence_button.reparent(settings)
	evidence_button.tooltip_text=l("Відновлення реального сигналу маятника, навчання PINN і перевірка на прихованих точках.","Reconstruct a real pendulum signal, train a PINN and evaluate held-out observations.")
	fixed_controls=app.vbox(settings,5)
	noise=app.spin(fixed_controls,l("Шум, %","Noise, %"),0,10,1,.5)
	count=app.spin(fixed_controls,l("Спостереження / датчики","Observations / sensors"),4,64,16,1)
	seed_input=app.spin(fixed_controls,l("Початкове число ГВЧ","Random seed"),0,2147483647,2026,1)
	inputs=[noise,count,seed_input]
	for spin in inputs: spin.value_changed.connect(invalidate)

	generator_button=app.button(fixed_controls,l("Умови генератора (контроль)","Generator settings (control)"),func(): generator.visible=not generator.visible)
	generator_button.toggle_mode=false
	generator=app.vbox(fixed_controls,5)
	generator_desc=app.label(generator,"",12,Color("#ffbd6c")); generator_desc.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	truth=app.spin(generator,l("Істинний параметр","True parameter"),0,2,.62,.01)
	generator.hide()
	preview_input_button=app.button(fixed_controls,l("Сформувати спостереження","Generate observations"),preview_input)
	truth.value_changed.connect(invalidate)
	inputs.append(truth)

	optional_box=app.vbox(settings,5)
	optional_caption=app.section(optional_box,l("Відомі параметри","Known parameters"))
	build_optional_rows(optional_box)

	custom_box=app.vbox(settings,5)
	custom_caption=app.section(custom_box,l("Власні вимірювання","Custom observations"))
	custom_help=app.label(custom_box,"",12,Color("#9bb0cb")); custom_help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	table_button=app.button(custom_box,l("Відкрити таблицю вимірювань","Open measurement table"),open_measurements,true)
	no_data_button=app.button(custom_box,l("Немає даних — чисельний дослід","No data — numerical experiment"),use_control_example)
	var custom_buttons=app.hbox(custom_box,6)
	preview_example_button=app.button(custom_buttons,l("Чисельний приклад","Numerical example"),fill_example)
	clear_custom_button=app.button(custom_buttons,l("Очистити","Clear"),func(): custom_example=false; custom_text.text=""; invalidate(0))
	app.button(custom_buttons,"CSV",func(): custom_file.popup_centered_ratio(.65))
	custom_text=TextEdit.new(); custom_text.custom_minimum_size=Vector2(0,120); custom_text.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY; custom_text.size_flags_vertical=Control.SIZE_EXPAND_FILL; custom_box.add_child(custom_text)
	custom_text.hide()
	custom_text.text_changed.connect(func(): invalidate(0))
	custom_status=app.label(custom_box,"",12,Color("#aebccd")); custom_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	custom_box.hide()
	custom_file=FileDialog.new(); custom_file.file_mode=FileDialog.FILE_MODE_OPEN_FILE; custom_file.access=FileDialog.ACCESS_FILESYSTEM; custom_file.filters=PackedStringArray(["*.csv ; CSV","*.txt ; TXT"]); add_child(custom_file)
	custom_file.file_selected.connect(func(path: String): custom_example=false; custom_text.text=FileAccess.get_file_as_string(path); invalidate(0))

	spring_controls=app.vbox(settings,5)
	spring_mode=OptionButton.new(); spring_controls.add_child(spring_mode)
	spring_mode.add_item(l("Великий пропуск","Large gap")); spring_mode.add_item(l("Рідкі вимірювання","Sparse observations")); spring_mode.add_item(l("Прогноз кінця","Tail prediction"))
	spring_fraction=app.spin(spring_controls,l("Доступні вимірювання, %","Available measurements, %"),5,90,20,1)
	spring_epochs=app.spin(spring_controls,l("Кроки Adam","Adam steps"),1,5000,1200,100)
	spring_seed=app.spin(spring_controls,l("Початкове число ГВЧ","Random seed"),0,2147483647,17,1)
	spring_weight=app.spin(spring_controls,l("Вага фізичної нев’язки","Physics residual weight"),.01,100,1,.1)
	spring_mode.item_selected.connect(func(_i): refresh_spring_preview())
	app.button(spring_controls,l("Переглянути доступні виміри","Preview available observations"),preview_spring)
	for spin in [spring_fraction,spring_epochs,spring_seed,spring_weight]: spin.value_changed.connect(invalidate)
	spring_controls.hide()
	guide_label=app.label(right,"",12,Color("#9bb0cb")); guide_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	run=app.button(right,"",execute,true)
	science_button=app.button(right,l("Ці дані → експеримент PINN","These data → PINN experiment"),open_scientific)
	forward_check_button=app.button(right,l("Цей дослід → пряме 3D","This experiment → forward 3D"),transfer_forward)
	forward_check_button.disabled=true
	saved=app.button(right,"",open_prepared_result)
	app.split_line(right)
	panel02=app.section(right,l("РЕЗУЛЬТАТ ІДЕНТИФІКАЦІЇ","IDENTIFICATION RESULT"))
	winner=app.label(right,"",15,Color("#e8eff6")); winner.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	stats=app.vbox(right,3)
	pin_value=app.label(stats,"",15,Color("#ffbd6c")); pin_value.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	classic_value=app.label(stats,"",15,Color("#45d8c7")); classic_value.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	delta_value=app.label(stats,"",13,Color("#aebccd")); delta_value.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	reveal=CheckButton.new(); reveal.text=""; reveal.disabled=true; right.add_child(reveal); reveal.toggled.connect(toggle_reveal)
	export_btn=app.button(right,"",export_json); export_btn.disabled=true
	status=app.label(right,"",12,Color("#9bb0cb")); status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	client=HTTPRequest.new(); client.timeout=600; add_child(client); client.request_completed.connect(receive)
	apply_language()

func build_optional_rows(parent: VBoxContainer) -> void:
	for case_name_key in OPTIONAL_FIELDS.keys():
		option_rows_by_case[case_name_key]=[]
		for spec in OPTIONAL_FIELDS[case_name_key]:
			var row=HBoxContainer.new(); row.add_theme_constant_override("separation",6); parent.add_child(row)
			var cb=CheckBox.new(); cb.size_flags_horizontal=Control.SIZE_EXPAND_FILL; cb.add_theme_icon_override("unchecked",checkbox_icon(false)); cb.add_theme_icon_override("checked",checkbox_icon(true)); row.add_child(cb)
			var sp=SpinBox.new(); sp.min_value=spec.min; sp.max_value=spec.max; sp.step=spec.step; sp.value=spec.default; sp.custom_minimum_size=Vector2(92,28); sp.editable=false; row.add_child(sp)
			var unknown=Label.new(); unknown.text=l("Невідомо","Unknown"); unknown.custom_minimum_size.x=92; unknown.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; unknown.add_theme_color_override("font_color",Color("#aebccd")); row.add_child(unknown)
			sp.hide()
			cb.toggled.connect(func(v): sp.editable=v; sp.visible=v; unknown.visible=not v)
			sp.value_changed.connect(invalidate)
			cb.toggled.connect(func(_v): invalidate(0))
			optional_rows[case_name_key+":"+str(spec.key)]={"check":cb,"spin":sp,"spec":spec,"case":case_name_key,"row":row,"unknown":unknown}
			option_rows_by_case[case_name_key].append(row)

func truth_key() -> String:
	return ["damping","diffusivity","alpha","gravity","length","drag","resistance","wave_speed","mu"][index]

func set_scene_labels() -> void:
	if not is_instance_valid(scene_world): return
	var moving: bool=solved and CASES[index] in ["oscillator","projectile","pendulum","drag","orbit"]
	follow_button.visible=moving
	follow_button.disabled=not moving or view_select.selected==2
	if follow_button.disabled: follow_active=false
	follow_target.hide()
	scene_world.focus_object=follow_active and moving
	scene_world.follow_reference=view_select.selected==1
	scene_world.set_overlay_labels_visible(false)
	follow_button.text=l("Стежити: ","Follow: ")+(l("так","on") if follow_active else l("ні","off"))
	scene_world.update_camera()

func apply_language() -> void:
	left_title.text=l("ОБЕРНЕНІ ЗАДАЧІ","INVERSE PROBLEMS")
	left_evidence_label.text=l("ЛАБОРАТОРНІ ДОКАЗИ","LABORATORY EVIDENCE")
	left_control_label.text=l("КОНТРОЛЬ","CONTROL")
	for i in range(nav.size()): nav[i].text="%02d  %s"%[[3,0,4,5,1,7,2,6,8].find(i)+1,case_name(i)]
	evidence_button.text=l("Реальні виміри маятника","Measured pendulum motion")
	repeat_button.text=l("Повторюваність","Repeatability")
	nav_legacy_button.text=l("Пряме моделювання","Forward modelling")
	numeric_button.text=l("Чисельні методи","Numerical methods")
	left_note.text=""
	title_label.text=case_name(index)+" / "+l("ідентифікація","identification")
	question.text=case_question()
	scene_title_label.text=l("3D СЦЕНА / стенд і реконструкція","3D SCENE / rig and reconstruction")
	analysis_caption.text=l("АНАЛІТИКА","ANALYTICS")
	panel01.text=l("ДАНІ ТА УМОВИ","DATA AND CONDITIONS")
	panel02.text=l("РЕЗУЛЬТАТ ІДЕНТИФІКАЦІЇ","IDENTIFICATION RESULT")
	source_caption.text=l("Джерело даних","Data source")
	var source_index: int=source_mode() if is_instance_valid(data_source_select) else 2
	data_source_select.clear(); data_source_select.add_item(l("Керований чисельний дослід","Controlled numerical experiment"),2); data_source_select.add_item(l("Власні вимірювання","Custom observations"),1)
	if index==0: data_source_select.add_item(l("Лабораторний запис • пружина","Laboratory record • spring"),3)
	select_source_mode(source_index)
	generator_desc.text=l("Параметри синтетичного контролю.","Synthetic control parameters.")
	custom_help.text=l("Вставте рядки у форматі: час, значення. Наприклад: 0.10, 1.24. Допускаються коми, крапка з комою, пробіли або табуляція.","Paste rows in the format: time, value. Example: 0.10, 1.24. Commas, semicolons, spaces or tabs are accepted.")
	preview_example_button.text=l("Приклад даних","Sample data"); preview_example_button.hide()
	clear_custom_button.text=l("Очистити","Clear")
	run.text=l("Розв’язати обернену задачу","Solve inverse problem")
	saved.text=l("Відкрити готовий результат","Open saved result")
	winner.text=l("Невідомий параметр не визначено","Hidden parameter has not been estimated") if not solved else winner.text
	pin_value.text=l("PINN —","PINN —") if not solved else pin_value.text
	classic_value.text=l("Класичний —","Classical —") if not solved else classic_value.text
	reveal.text=l("Показати контрольний еталон","Show control reference")
	export_btn.text=l("Експорт JSON + CSV","Export JSON + CSV")
	noise.get_parent().get_child(0).text=l("Шум, %","Noise, %")
	count.get_parent().get_child(0).text=l("Спостереження / датчики","Observations / sensors")
	seed_input.get_parent().get_child(0).text=l("Початкове число ГВЧ","Random seed")
	truth.get_parent().get_child(0).text=l("Істинний параметр","True parameter")
	for key in optional_rows:
		var item: Dictionary=optional_rows[key]
		var spec: Dictionary=item.spec
		(item.check as CheckBox).text=(spec.uk if lang=="uk" else spec.en)
	set_scene_labels()
	analysis_toggle_button.text=l("Згорнути" if not scene_panel.visible else "Розгорнути","Collapse" if not scene_panel.visible else "Expand")
	scene_toggle_button.text=l("Показати аналітику" if not analysis_panel.visible else "3D / весь екран","Show analytics" if not analysis_panel.visible else "3D / full screen")
	if not data.is_empty():
		render(data,solved)
	else:
		update_known()
		invalidate(0)

func toggle_language() -> void:
	app.switch_language()

func toggle_scene_size() -> void:
	analysis_panel.visible=not analysis_panel.visible
	scene_panel.show()
	analysis_toggle_button.text=l("Розгорнути","Expand")
	scene_toggle_button.text=l("Показати аналітику" if not analysis_panel.visible else "3D / весь екран","Show analytics" if not analysis_panel.visible else "3D / full screen")

func toggle_analysis_size() -> void:
	scene_panel.visible=not scene_panel.visible
	analysis_panel.show()
	scene_toggle_button.text=l("3D / весь екран","3D / full screen")
	analysis_toggle_button.text=l("Згорнути" if not scene_panel.visible else "Розгорнути","Collapse" if not scene_panel.visible else "Expand")

func toggle_follow() -> void:
	if not solved or CASES[index] not in ["oscillator","projectile","pendulum","drag","orbit"] or view_select.selected==2: return
	follow_active=not follow_active
	if follow_active: scene_world.inspect_follow(true,view_select.selected==1)
	else: scene_world.focus_object=false; scene_world.reset_view()
	set_scene_labels()

func change_view(i: int) -> void:
	if not solved or data.get("kind","")!="timeseries": return
	follow_active=false
	scene_world.set_presentation(i)
	scene_world.reset_view()
	set_scene_labels()
	scrub(seek.value)

func open_measured_experiment() -> void:
	if busy or not app.evidence_lab.pending.is_empty(): return
	app.evidence_lab.open_center(0)
	app.evidence_lab.open_measurement_system(0)

func source_ui() -> void:
	var mode: int=source_mode()
	evidence_button.visible=index==4
	evidence_button.disabled=busy
	custom_box.visible=mode==1
	fixed_controls.visible=mode==2 or mode==0
	preview_input_button.visible=mode==2
	optional_box.visible=mode in [0,1,2]
	spring_controls.visible=mode==3
	saved.hide()
	saved.text=l("Відкрити контрольний результат","Open reference experiment")
	run.text=l("Повторити контрольний експеримент","Repeat control experiment") if mode==0 else (l("Розв’язати за вимірюваннями","Solve from observations") if mode==1 else l("Розв’язати обернену задачу","Solve inverse problem"))
	custom_help.text=l("Відкрийте таблицю або імпортуйте CSV. Для пластини потрібно щонайменше 12 точок; час і координати нормовані до [0; 1].","Open the table or import CSV. For the plate use at least 12 samples; time and coordinates are normalized to [0, 1].") if index==2 else l("Відкрийте таблицю або імпортуйте CSV. Потрібно щонайменше 8 вимірювань. Одиниці обираються в таблиці.","Open the table or import CSV. At least 8 samples are required. Units are selected in the table.")
	guide_label.text=l("Введіть виміри та відомі умови. Для власної невизначеності або кількох невідомих натисніть «Ці дані → експеримент PINN»; повторно вводити їх не потрібно.","Enter observations and known conditions. For custom uncertainty or multiple unknowns, use These data → PINN experiment; no re-entry required.") if mode==1 else (l("Задайте умови. Сформуйте нові виміри або одразу розв’яжіть задачу. Контрольний параметр прихований від алгоритмів.","Set conditions. Generate new observations or solve directly. The control parameter is hidden from the algorithms.") if mode==2 else l("Готові синтетичні вимірювання. Спочатку перегляньте дані, потім відкрийте або обчисліть розв’язок.","Prepared synthetic observations. Inspect the data, then open or compute the solution."))
	if mode==3:
		title_label.text=l("Пружинний осцилятор / лабораторний дослід","Spring oscillator / laboratory experiment")
		question.text=l("Відновіть рух і оцініть нелінійне гальмування за частиною справжніх вимірів.","Recover motion and nonlinear damping from partial measured data.")
		guide_label.text=l("CODEE Journal • 601 вимірювання. Маса 545 г. Приховані точки — лише для перевірки.","CODEE Journal • 601 observations. Mass 545 g. Held-out points are used only for evaluation.")
		run.text=l("Провести лабораторний тест","Run laboratory test")
	else:
		title_label.text=case_name(index)+" / "+l("ідентифікація","identification")
		question.text=case_question()
	optional_caption.text=l("Позначте тільки відомі величини","Select only known quantities") if mode==1 else l("Умови контрольного експерименту","Controlled experiment conditions")
	if mode==1 and index>=3: optional_caption.text=l("Відомі величини та обов’язкові умови","Known quantities and required conditions")
	for case_key in option_rows_by_case:
		for row in option_rows_by_case[case_key]: row.visible=case_key==CASES[index]
	for spec in OPTIONAL_FIELDS[CASES[index]]:
		var item: Dictionary=optional_rows[CASES[index]+":"+str(spec.key)]
		if index==2 and spec.key in ["resolution","frames"]: item.row.visible=mode==2
		item.spin.visible=item.check.button_pressed; item.unknown.visible=not item.check.button_pressed
		item.unknown.text=l("Невідомо","Unknown") if mode==1 else l("Типове","Preset")
		if mode==1 and spec.key=="duration": item.unknown.text=l("За часом даних","From data")
		elif mode==1 and index>=3 and spec.key not in EXTRA_UNKNOWN.get(CASES[index],[]): item.unknown.text=l("Потрібно задати","Required")
		item.check.tooltip_text=l("Відоме значення. Без позначки — невідоме (власні дані) або типове (синтетичні).","Known value. Unchecked means unknown (custom data) or preset (synthetic data).")

func change_source_mode(i: int) -> void:
	if busy or resetting: return
	resetting=true
	for spec in OPTIONAL_FIELDS[CASES[index]]:
		var item: Dictionary=optional_rows[CASES[index]+":"+str(spec.key)]
		item.check.set_pressed_no_signal(i==2); item.spin.editable=i==2
	resetting=false
	source_ui()
	if i==0:
		load_saved(false)
	elif i==3:
		refresh_spring_preview()
	else:
		invalidate(0)

func open_lab() -> void:
	app.show_workspace("inverse")
	if not initialized:
		initialized=true
		select_case(0)

func select_case(i: int) -> void:
	if busy: return
	if current_case_ready and i==index: return
	if current_case_ready: case_states[index]=capture_case_state()
	scene_panel.show(); analysis_panel.show()
	index=i
	follow_target.select(0)
	follow_active=false; labels_active=false
	data={}; solved=false
	generator.hide()
	for j in range(nav.size()): nav[j].set_pressed_no_signal(j==i)
	for case_key in option_rows_by_case:
		for row in option_rows_by_case[case_key]: row.visible=(case_key==CASES[index])
	apply_language()
	load_saved(false)
	if case_states.has(i): restore_case_state(case_states[i])
	elif DisplayServer.get_name()!="headless" and get_tree().current_scene==app: call_deferred("auto_generate_initial",i)
	current_case_ready=true

func capture_case_state() -> Dictionary:
	var opt: Dictionary={}
	for key in optional_rows:
		var row: Dictionary=optional_rows[key]
		opt[key]=[row.check.button_pressed,row.spin.value]
	return {"data":data.duplicate(true),"solved":solved,"source":source_mode(),"values":[noise.value,count.value,seed_input.value,truth.value],"csv":custom_text.text,"example":custom_example,"optional":opt,"chart":chart_page,"view":view_select.selected,"comparison":comparison_select.selected,"phase":seek.value,"reveal":reveal.button_pressed,"spring":[spring_mode.selected,spring_fraction.value,spring_epochs.value,spring_seed.value,spring_weight.value]}

func restore_case_state(state: Dictionary) -> void:
	resetting=true
	select_source_mode(int(state.source)); source_ui()
	noise.value=state.values[0]; count.value=state.values[1]; seed_input.value=state.values[2]; truth.value=state.values[3]
	custom_text.text=state.csv; custom_example=state.example
	for key in state.optional:
		if not optional_rows.has(key): continue
		var row: Dictionary=optional_rows[key]
		row.check.set_pressed_no_signal(state.optional[key][0]); row.spin.value=state.optional[key][1]; row.spin.editable=row.check.button_pressed
	spring_mode.select(state.spring[0]); spring_fraction.value=state.spring[1]; spring_epochs.value=state.spring[2]; spring_seed.value=state.spring[3]; spring_weight.value=state.spring[4]
	view_select.select(state.view); comparison_select.select(state.comparison); reveal.set_pressed_no_signal(state.reveal)
	resetting=false
	source_ui(); update_known()
	if not state.data.is_empty():
		render(state.data,state.solved)
		seek.value=state.phase; choose_chart_page(state.chart)
		status.text=l("Відновлено поточний стан задачі.","Restored task state.")
	else: invalidate(0)

func toggle_reveal(_v: bool) -> void:
	if solved: render(data,true)

func read_demo() -> Dictionary:
	var d=JSON.parse_string(FileAccess.get_file_as_string("res://demo/inverse_lab/"+str(CASES[index])+".json"))
	return d if d is Dictionary else {}

func open_prepared_result() -> void:
	if source_mode()==3: load_spring(true)
	else: load_saved(true)

func refresh_spring_preview() -> void:
	if DisplayServer.get_name()=="headless" or get_tree().current_scene!=app:
		load_spring(false)
	else:
		preview_spring()

func preview_spring() -> void:
	if busy or source_mode()!=3: return
	invalidate(0)
	busy=true; preview_pending=true; run.disabled=true; data_source_select.disabled=true
	for b in nav: b.disabled=true
	for spin in [spring_fraction,spring_epochs,spring_seed,spring_weight]: spin.editable=false
	spring_mode.disabled=true
	status.text=l("Вибираємо доступні лабораторні виміри…","Selecting available laboratory observations…")
	var payload: Dictionary={"mode":["gap","sparse","tail"][spring_mode.selected],"fraction":spring_fraction.value/100.0,"epochs":int(spring_epochs.value),"seed":int(spring_seed.value),"weight":spring_weight.value}
	var err: int=client.request(API+"/insights/spring/preview",PackedStringArray(["Content-Type: application/json"]),HTTPClient.METHOD_POST,JSON.stringify(payload))
	if err!=OK: preview_pending=false; finish(l("Локальне ядро недоступне.","Local solver unavailable."))

func load_spring(as_result: bool=false) -> void:
	if busy: return
	var key: String=["gap","sparse","tail"][spring_mode.selected]
	var d: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://demo/inverse_lab/spring_"+key+".json"))
	if not d is Dictionary:
		invalidate(0); return
	resetting=true
	spring_fraction.value=float(d.settings.fraction)*100.0; spring_epochs.value=d.settings.epochs; spring_seed.value=d.settings.seed; spring_weight.value=d.settings.weight
	reveal.set_pressed_no_signal(false); resetting=false
	update_known(); source_ui()
	result_origin=l("Лабораторний запис • контрольні точки не використано для підбору.","Laboratory record • held-out points excluded from fitting.")
	render(d,as_result)
	status.text=result_origin if as_result else l("Перегляньте доступні вимірювання або проведіть тест.","Inspect visible observations or run the test.")

func load_saved(as_result: bool=false) -> void:
	if busy: return
	resetting=true
	noise.value=1; seed_input.value=2026
	count.min_value=4 if index==2 else 8; count.max_value=25 if index==2 else 64; count.value=9 if index==2 else 16
	var ranges: Array=TRUTH_RANGES[index]
	truth.min_value=ranges[0]; truth.max_value=ranges[1]; truth.step=ranges[2]; truth.value=DEFAULTS[index]
	for case_key in OPTIONAL_FIELDS.keys():
		for spec in OPTIONAL_FIELDS[case_key]:
			var item: Dictionary=optional_rows[case_key+":"+str(spec.key)]
			(item.check as CheckBox).set_pressed_no_signal(case_key==CASES[index])
			(item.spin as SpinBox).value=spec.default
			(item.spin as SpinBox).editable=case_key==CASES[index]
	select_source_mode(2)
	source_ui()
	custom_box.visible=false
	custom_example=false
	custom_text.text=""
	reveal.set_pressed_no_signal(false)
	resetting=false
	update_known()
	var d: Dictionary=read_demo()
	if d.is_empty(): invalidate(0); return
	if index>=3: as_result=false
	result_origin=l("Контрольний набір • збережені результати вимірювання часу.","Control dataset • recorded execution timings.") if as_result else l("Сформовані доступні спостереження; розв’язок ще не отримано.","Generated available observations; solution not yet computed.")
	render(d,as_result)
	source_ui()
	status.text=result_origin if as_result else l("Доступні вимірювання. Розв’яжіть задачу для отримання нового результату.","Available observations. Solve the task for a new result.")

func collect_params(include_truth: bool=false) -> Dictionary:
	var out: Dictionary={}
	for spec in OPTIONAL_FIELDS[CASES[index]]:
		var item: Dictionary=optional_rows[CASES[index]+":"+str(spec.key)]
		if (item.check as CheckBox).button_pressed:
			out[spec.key]=(item.spin as SpinBox).value
	if include_truth:
		out[truth_key()]=truth.value
	return out

func update_known() -> void:
	if source_mode()==3:
		known_label.text=l("Відомо: маса 0,545 кг. Оцінюємо жорсткість, лінійне та квадратичне демпфування, положення рівноваги.","Known: mass 0.545 kg. Estimate stiffness, linear and quadratic damping, and equilibrium position.")
		return
	var params: Dictionary=collect_params(false)
	if source_mode()==1:
		var known: PackedStringArray=[]; var missing: PackedStringArray=[]
		for spec in OPTIONAL_FIELDS[CASES[index]]:
			if spec.key in ["resolution","frames"] or (index<3 and spec.key=="duration"): continue
			var name: String=str(spec.uk if lang=="uk" else spec.en)
			if params.has(spec.key): known.append(name+" = "+str(params[spec.key]))
			else: missing.append(name)
		if index>=3:
			var estimates: PackedStringArray=[parameter_name(index)]
			var required: PackedStringArray=[]
			for spec in OPTIONAL_FIELDS[CASES[index]]:
				if params.has(spec.key) or spec.key=="duration": continue
				var label_text: String=str(spec.uk if lang=="uk" else spec.en)
				if spec.key in EXTRA_UNKNOWN.get(CASES[index],[]): estimates.append(label_text)
				else: required.append(label_text)
			known_label.text=l("Задані: ","Specified: ")+("—" if known.is_empty() else "; ".join(known))+"\n"+l("Оцінюємо: ","Estimate: ")+"; ".join(estimates)
			if not required.is_empty(): known_label.text+="\n"+l("Потрібно задати: ","Required: ")+"; ".join(required)
			return
		missing.insert(0, parameter_name(index))
		known_label.text=l("Задані: ","Specified: ")+("—" if known.is_empty() else "; ".join(known))+"\n"+l("Оцінюємо: ","Estimate: ")+"; ".join(missing)
		return
	if index>=3:
		var known: PackedStringArray=[]
		for spec in OPTIONAL_FIELDS[CASES[index]]:
			known.append(str(spec.uk if lang=="uk" else spec.en)+" = "+str(params.get(spec.key,spec.default)))
		known_label.text=l("Відомі умови: ","Known conditions: ")+"; ".join(known)+"\n"+l("Оцінюємо: ","Estimate: ")+parameter_name(index)
	elif index==0:
		known_label.text=l("Відомі: m = %.2f кг; k = %.2f Н/м; x₀ = %.2f м; v₀ = 0.\nНевідоме: c (кг/с)."%[float(params.get("mass",1.0)),float(params.get("stiffness",5.4)),float(params.get("amplitude",1.4))],"Known: m = %.2f kg; k = %.2f N/m; x₀ = %.2f m; v₀ = 0.\nUnknown: c (kg/s)."%[float(params.get("mass",1.0)),float(params.get("stiffness",5.4)),float(params.get("amplitude",1.4))])
	elif index==1:
		known_label.text=l("Відомі: стрижень 30 мм; фон %.0f °C; початкова амплітуда %.0f °C; форма sin(πx).\nНевідоме: α (10⁻⁴ м²/с)."%[float(params.get("ambient",18.0)),float(params.get("amplitude",72.0))],"Known: rod 30 mm; ambient %.0f °C; initial amplitude %.0f °C; shape sin(πx).\nUnknown: α (10⁻⁴ m²/s)."%[float(params.get("ambient",18.0)),float(params.get("amplitude",72.0))])
	else:
		known_label.text=l("Відомі: форма початкового поля, граничні умови, фон %.0f °C, амплітуда %.0f °C.\nНевідоме: безрозмірне α."%[float(params.get("ambient",20.0)),float(params.get("amplitude",80.0))],"Known: initial field shape, boundary conditions, ambient %.0f °C, amplitude %.0f °C.\nUnknown: dimensionless α."%[float(params.get("ambient",20.0)),float(params.get("amplitude",80.0))])

func invalidate(_v: float) -> void:
	if resetting or busy: return
	update_known()
	data={}; solved=false; playing=false; follow_active=false
	clear_charts()
	reset_result()
	scene_world.preview("spring" if source_mode()==3 else CASES[index],[],scene_parameters())
	set_scene_labels()
	scene_label.text=l("СТЕНД • нові умови","RIG • new conditions")
	data_label.text=l("Лабораторний запис • змінено умови тесту","Laboratory record • test settings changed") if source_mode()==3 else (l("Власні вимірювання • очікування розв’язку","Custom observations • awaiting solution") if source_mode()==1 else l("Налаштування контрольного експерименту","Controlled experiment settings"))
	status.text=l("Натисніть «Розв’язати обернену задачу» для нового експерименту.","Press ‘Solve inverse problem’ to run a new experiment.")
	var note=app.label(chart_box,l("Нові умови • виконайте експеримент, щоб побачити вимірювання та реконструкцію.","New settings • run the experiment to see measurements and reconstruction."),16,Color("#aebccd")); note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; chart_box.remove_child(note); add_panel(l("Очікування","Waiting"),note); choose_chart_page(0)
	custom_status.text=l("Відкрийте таблицю або сформуйте чисельний дослід.","Open the table or generate a numerical experiment.")
	if source_mode()==1: preview_custom_data()

func reset_result() -> void:
	if is_instance_valid(forward_check_button): forward_check_button.disabled=true
	follow_active=false
	follow_button.disabled=true; follow_target.disabled=true
	comparison_select.hide(); follow_target.hide(); view_select.hide(); view_select.select(0)
	winner.text=l("Невідомий параметр не визначено","Hidden parameter has not been estimated")
	pin_value.text="PINN —"; classic_value.text=l("Класичний —","Classical —"); delta_value.text=""
	export_btn.disabled=true; reveal.disabled=true; reveal.set_pressed_no_signal(false)
	play.disabled=true; seek.editable=false; playing=false; play.text=l("▶ Відтворити","▶ Play"); plate_method.hide(); comparison_select.hide()

func checkbox_icon(checked: bool) -> Texture2D:
	var img=Image.create(20,20,false,Image.FORMAT_RGBA8)
	img.fill(Color("#0b1626"))
	for x in range(20):
		for y in range(20):
			if x<2 or x>17 or y<2 or y>17: img.set_pixel(x,y,Color("#8da9bd"))
			elif checked: img.set_pixel(x,y,Color("#198276"))
	if checked:
		for x in range(4,16):
			var y: int=12-absi(x-7) if x>=7 else x+5
			for j in range(2): img.set_pixel(x,clampi(y+j,2,17),Color.WHITE)
	return ImageTexture.create_from_image(img)

func open_measurements() -> void:
	if busy: return
	if is_instance_valid(measurement_dialog): measurement_dialog.queue_free()
	measurement_dialog=TABLE.new(); add_child(measurement_dialog)
	measurement_dialog.measurements_applied.connect(func(csv: String): custom_text.text=csv; invalidate(0))
	measurement_dialog.setup(index if index<3 else index+1,custom_text.text)

func use_control_example() -> void:
	if busy: return
	load_saved(false)
	preview_input()

func preview_custom_data() -> void:
	var obs: Array=parse_custom_observations()
	if obs.is_empty():
		table_button.text=l("Відкрити таблицю вимірювань","Open measurement table")
		if not last_error.is_empty(): custom_status.text=last_error
		return
	table_button.text=l("Таблиця вимірювань (%d)","Measurement table (%d)")%obs.size()
	var x: Array=[]; var y: Array=[]
	for r in obs: x.append(r[0]); y.append(r[-1])
	clear_charts()
	chart(l("Введені дані","Entered data"),l("Вимірювання до розв’язування","Observations before solving"),l("Час (нормований)","Normalized time") if index==2 else time_axis(),measurement_axis(),[curve(l("Вимірювання","Measurements"),x,y,6,true)])
	custom_status.text=(l("Синтетичний приклад: %d точок.","Synthetic example: %d points.") if custom_example else l("Введено %d вимірювань.","%d observations entered."))%obs.size()
	data_label.text=custom_status.text

func parse_custom_observations() -> Array:
	var rows: Array=[]
	last_error=""
	var expected: int=4 if index==2 else 2
	var line_number: int=0
	for raw in custom_text.text.split("\n"):
		line_number+=1
		var line: String=raw.strip_edges()
		if line.is_empty(): continue
		if line_number==1 and line.to_lower() in ["t,value","time,value","t,x,y,t_c","t,x,y,temperature","time,x,y,temperature"]: continue
		line=line.replace(";",",").replace("\t",",").replace(" ",",")
		while line.find(",,")!=-1: line=line.replace(",,",",")
		var parts: PackedStringArray=line.split(",",false)
		if parts.size()!=expected:
			last_error=l("Некоректний рядок №","Invalid row #")+str(line_number); return []
		var values: Array=[]
		for part in parts:
			if not part.is_valid_float() or not is_finite(float(part)):
				last_error=l("Некоректне число в рядку №","Invalid number in row #")+str(line_number); return []
			values.append(float(part))
		rows.append(values)
	rows.sort_custom(func(a,b): return float(a[0])<float(b[0]))
	return rows

func fill_example() -> void:
	var d: Dictionary=read_demo()
	if d.is_empty(): return
	var lines: PackedStringArray=[]
	if index==2:
		for i in range(d.train_times.size()):
			for j in range(d.sensor_xy.size()):
				lines.append("%.6f, %.6f, %.6f, %.6f"%[float(d.times[int(d.train_times[i])]),float(d.sensor_xy[j][0]),float(d.sensor_xy[j][1]),float(d.observed[i][j])])
	else:
		for i in range(d.t.size()):
			if not d.holdout[i]: lines.append("%.6f, %.6f"%[float(d.t[i]),float(d.observed[i])])
	custom_example=true
	custom_text.text="\n".join(lines)
	invalidate(0)
	custom_status.text=l("Приклад із синтетичного контрольного набору.","Example from the synthetic control dataset.")

func execute() -> void:
	if busy: return
	var payload: Dictionary={"noise":noise.value/100.0,"seed":int(seed_input.value)}
	var endpoint: String=""
	if source_mode()==3:
		payload={"mode":["gap","sparse","tail"][spring_mode.selected],"fraction":spring_fraction.value/100.0,"epochs":int(spring_epochs.value),"seed":int(spring_seed.value),"weight":spring_weight.value}
		endpoint="/insights/spring"
	elif source_mode()==1:
		var obs: Array=parse_custom_observations()
		if obs.size()<(12 if index==2 else 8) or not last_error.is_empty():
			finish(last_error if not last_error.is_empty() else l("Недостатньо вимірювань. Відкрийте таблицю або сформуйте чисельний дослід без власних даних.","Not enough observations. Open the table or generate a numerical experiment without your own data."))
			return
		payload["model"]=CASES[index]
		payload["params"]=collect_params(false)
		if index>=3:
			for spec in OPTIONAL_FIELDS[CASES[index]]:
				if spec.key!="duration" and spec.key not in EXTRA_UNKNOWN.get(CASES[index],[]) and not payload.params.has(spec.key):
					finish(l("Потрібно задати: ","Required: ")+str(spec.uk if lang=="uk" else spec.en)); return
		if index==2:
			payload["params"].erase("resolution"); payload["params"].erase("frames")
		payload["observations"]=obs
		endpoint="/insights/custom"
	elif index==2:
		var pp: Dictionary=collect_params(false)
		payload.merge({"sensors":int(count.value),"resolution":int(pp.get("resolution",21)),"frames":int(pp.get("frames",15)),"alpha":truth.value,"amplitude":pp.get("amplitude",80.0),"ambient":pp.get("ambient",20.0)})
		endpoint="/insights/plate"
	else:
		payload["model"]=CASES[index]
		payload["observations"]=int(count.value)
		payload["params"]=collect_params(true)
		endpoint="/insights/timeseries"
	busy=true; run.disabled=true; saved.disabled=true; data_source_select.disabled=true
	for b in nav: b.disabled=true
	for s in inputs+[spring_fraction,spring_epochs,spring_seed,spring_weight]: s.editable=false
	spring_mode.disabled=true
	custom_text.editable=false
	for item in optional_rows.values(): item.check.disabled=true
	for spec in OPTIONAL_FIELDS[CASES[index]]:
		(optional_rows[CASES[index]+":"+str(spec.key)].spin as SpinBox).editable=false
	status.text=l("Розв’язуємо задачу та перевіряємо стійкість…","Solving the inverse problem and checking robustness…")
	var err: int=client.request(API+endpoint,PackedStringArray(["Content-Type: application/json"]),HTTPClient.METHOD_POST,JSON.stringify(payload))
	if err!=OK: finish(l("Не вдалося надіслати запит.","Failed to send request."))

func finish(message: String) -> void:
	busy=false; run.disabled=false; saved.disabled=false; data_source_select.disabled=false; preview_input_button.disabled=false
	evidence_button.disabled=false
	for b in nav: b.disabled=false
	for s in inputs+[spring_fraction,spring_epochs,spring_seed,spring_weight]: s.editable=true
	spring_mode.disabled=false
	custom_text.editable=true
	for item in optional_rows.values(): item.check.disabled=false
	for spec in OPTIONAL_FIELDS[CASES[index]]:
		(optional_rows[CASES[index]+":"+str(spec.key)].spin as SpinBox).editable=(optional_rows[CASES[index]+":"+str(spec.key)].check as CheckBox).button_pressed
	status.text=message

func receive(_result: int,code: int,_headers: PackedStringArray,body: PackedByteArray) -> void:
	var d=JSON.parse_string(body.get_string_from_utf8())
	if preview_pending:
		preview_pending=false
		if code==200 and d is Dictionary:
			if d.get("model","")=="spring" and not d.has("kind"):
				d["kind"]="timeseries"; d["origin"]="codee laboratory"
				var visible_mask: Array=[]; visible_mask.resize(d.t.size()); visible_mask.fill(false); d["holdout"]=visible_mask
			render(d,false); finish(l("Сформовано спостереження. Контрольні точки приховані.","Observations generated. Held-out points remain hidden."))
		else: finish(l("Не вдалося сформувати спостереження.","Unable to generate observations."))
		return
	if code!=200 or not d is Dictionary:
		finish(Locale.error_message(str(d.get("detail",""))) if d is Dictionary else l("Локальне ядро недоступне.","Local solver unavailable.")); return
	result_origin=l("Розрахунок завершено. Час виміряно локально.","Calculation complete. Timing measured locally.")
	if d.get("origin","")=="user observations":
		result_origin=l("Користувацькі вимірювання; контрольної істини немає.","User observations; no control truth is available.")
		if custom_example:
			d["input_provenance"]="synthetic_example"
			result_origin=l("Синтетичний приклад у режимі власних даних; не лабораторні виміри.","Synthetic example in custom-data mode; not laboratory measurements.")
	reveal.set_pressed_no_signal(false)
	render(d,true)
	app.evidence_lab.archive_live(d,"spring" if d.get("origin","")=="codee laboratory" else ("pendulum_inverse" if CASES[index]=="pendulum" else CASES[index]))
	finish(result_origin)

func clear_charts() -> void:
	for child in chart_box.get_children(): chart_box.remove_child(child); child.queue_free()
	charts=[]; chart_names=[]; chart_groups=[]; chart_page=0; chart_group=0; chart_select.clear()
	chart_group_select.select(0)
	for i in range(4):
		chart_group_select.set_item_disabled(i,true)

func add_panel(name: String,node: Control,category: int=0) -> void:
	node.size_flags_horizontal=Control.SIZE_EXPAND_FILL; node.size_flags_vertical=Control.SIZE_EXPAND_FILL
	chart_box.add_child(node); charts.append(node); chart_names.append(name); chart_groups.append(category)
	chart_group_select.set_item_disabled(category,false)
	if category==chart_group: chart_select.add_item(name,charts.size()-1)
	node.visible=charts.size()==1

func show_chart(i: int) -> void:
	if i<0 or i>=charts.size(): return
	chart_page=i
	for j in range(charts.size()): charts[j].visible=i==j
	analysis_caption.text=l("Аналітика","Analysis")

func select_chart_group(i: int) -> void:
	chart_group=i; chart_select.clear()
	for j in range(chart_names.size()):
		if chart_groups[j]==i: chart_select.add_item(chart_names[j],j)
	if chart_select.item_count>0: chart_select.select(0); show_chart(chart_select.get_item_id(0))

func choose_chart_page(i: int) -> void:
	if i<0 or i>=charts.size(): return
	chart_group_select.select(int(chart_groups[i])); select_chart_group(int(chart_groups[i]))
	for j in range(chart_select.item_count):
		if chart_select.get_item_id(j)==i: chart_select.select(j)
	show_chart(i)

func chart(name: String,caption: String,x: String,y: String,curves: Array,log_y: bool=false,category: int=0) -> void:
	var p=CHART.new(); p.custom_minimum_size.y=235
	add_panel(name,p,category); p.configure(caption,x,y,curves,log_y)

func add_method_comparison(rows: Array,metric: String,unit: String) -> void:
	var values: Array=[]
	for row in rows:
		values.append({"name":Locale.method(str(row.method)),"error":row.get(metric),"time":row.get("time_ms"),"color":color_for(str(row.method))})
	values.sort_custom(func(a,b): return float(a.error)<float(b.error))
	var p=RESULT_TABLE.new()
	add_panel(l("Точність методів","Method accuracy"),p,1)
	p.configure(l("Точність методів","Method accuracy"),l("Менша похибка — точніше відновлення. Числові значення відображено без округлення до нуля.","Lower error means more accurate reconstruction. Small values are not rounded to zero."),values,[{"key":"error","label":"RMSE, "+unit},{"key":"time","label":l("Час, мс","Time, ms")}],"error",true)
	var q=RESULT_TABLE.new(); var times: Array=values.duplicate(); times.sort_custom(func(a,b): return float(a.time)<float(b.time))
	add_panel(l("Час розв’язування","Solving time"),q,1)
	q.configure(l("Час розв’язування","Solving time"),l("Час підбору та прогнозу; попереднє навчання сурогатної моделі не враховано. Для лабораторного досліду включено навчання в цьому запуску.","Fitting and prediction time; prior surrogate training is excluded. Laboratory experiments include training in this run."),times,[{"key":"time","label":l("Час, мс","Time, ms")},{"key":"error","label":"RMSE, "+unit}],"time",true)

func curve(n: String,x: Array,y: Array,color: int,points: bool=false) -> Dictionary:
	var suppress: bool=data.get("origin","")=="codee laboratory" and data.get("settings",{}).get("mode","")=="tail" and n=="PCHIP"
	return {"name":Locale.method(n),"x":x,"y":y,"color":color,"points":points,"initially_hidden":suppress}

func color_for(name: String) -> int:
	if name=="PINN inverse": return 1
	if name=="Classical inverse": return 0
	if name in ["Nominal physics","Calibrated linear formula"]: return 3
	if name=="Data-only NN": return 2
	if name=="PCHIP": return 5
	return 2

func grouped(rows: Array,xkey: String,ykey: String) -> Array:
	var out: Array=[]; var groups: Dictionary={}
	for r in rows:
		if r.get(ykey)==null: continue
		if not groups.has(r.method): groups[r.method]={"x":[],"y":[]}
		groups[r.method].x.append(float(r[xkey])*100.0 if xkey=="noise" else r[xkey]); groups[r.method].y.append(r[ykey])
	for n in groups: out.append(curve(n,groups[n].x,groups[n].y,color_for(n)))
	return out

func fmt(x: Variant) -> String:
	return "—" if x==null else (str(float(x)) if absf(float(x))>0 and absf(float(x))<.00001 else "%.5f"%float(x))

func add_table(rows: Array,plate: bool) -> void:
	var table=VBoxContainer.new(); table.add_theme_constant_override("separation",8)
	var table_scroll=ScrollContainer.new(); table_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED; table.size_flags_horizontal=Control.SIZE_EXPAND_FILL; table_scroll.add_child(table)
	add_panel(l("Таблиця методів","Methods table"),table_scroll,1)
	var headers: Array=[l("Метод","Method"),l("Оцінка α","Estimated α") if plate else l("Оцінка параметра","Estimated parameter"),l("RMSE (°C)","RMSE (°C)") if plate else l("RMSE тесту","Test RMSE"),l("Час, мс","Time, ms")]
	var values_rows: Array=[headers]
	for r in rows:
		values_rows.append([Locale.method(r.method),fmt(r.get("alpha_estimated" if plate else "estimated_parameter")),fmt(r.get("field_rmse_c" if plate else "holdout_rmse")),fmt(r.time_ms)])
	for row in values_rows:
		var h=app.hbox(table,6)
		for value in row:
			var ll=app.label(h,str(value),14,Color("#aebccd") if row==headers else Color("#e8eff6")); ll.size_flags_horizontal=Control.SIZE_EXPAND_FILL; ll.custom_minimum_size.x=85; ll.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		app.split_line(table)
	var explain=app.label(table,l("Час включає підбір і прогноз; для попередньо навчених моделей не включає первинне навчання. У лабораторному тесті пружини мережі навчаються заново.\n","Time includes fitting and prediction; for pretrained models it excludes pretraining. In the spring laboratory test, networks are trained from scratch.\n")+result_origin,13,Color("#aebccd")); explain.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func render(d: Dictionary,as_result: bool) -> void:
	var previous: int=chart_page
	data=d; solved=as_result; playing=false; play.text=l("▶ Відтворити","▶ Play")
	clear_charts()
	var plate: bool=d.kind in ["plate_sparse","plate_custom","plate_preview"]
	if not solved:
		reset_result()
		scene_world.preview("spring" if d.get("origin","")=="codee laboratory" else CASES[index],d.get("sensor_xy",[]),scene_parameters()); scene_label.text=l("СТЕНД • лише відомі дані","RIG • known data only")
	else:
		if not plate:
			comparison_select.set_item_text(0,l("Каліброване нелінійне ЗДР","Calibrated nonlinear ODE") if d.get("origin","")=="codee laboratory" else l("Фізична модель з підбором","Fitted physics model"))
			comparison_select.set_item_text(1,Locale.method(str(d.methods[2].name)))
		scene_world.show_result(d,comparison_select.selected)
		view_select.visible=not plate
		if not plate: scene_world.set_presentation(view_select.selected)
		comparison_select.visible=not plate and view_select.selected!=0
		follow_target.hide()
		follow_target.set_item_text(1,comparison_select.get_item_text(comparison_select.selected))
		if plate: scene_label.text=l("Температурне поле • обраний метод","Temperature field • selected method")
		else: update_view_caption(0.0)
		plate_method.visible=plate; plate_method.select(0)
		plate_method.set_item_text(2,l("Формула без підбору","Formula without fitting") if d.kind=="plate_custom" else l("Інтерполяція","Interpolation"))
		plate_method.set_item_disabled(3,not reveal.button_pressed or d.kind=="plate_custom")
		play.disabled=plate; seek.editable=not plate; seek.set_value_no_signal(0)
		reveal.disabled=d.get("parameter_true",null)==null and not d.has("true")
		export_btn.disabled=false
	set_scene_labels()
	forward_check_button.disabled=not as_result or not d.has("forward_verification")
	if as_result and d.has("forward_verification"):
		render_forward_check(d.forward_verification)
		if is_instance_valid(app.direct_experiment): app.direct_experiment.remember(d.forward_verification,experiment_origin())
	if d.kind=="plate_custom": render_custom_plate(d)
	elif plate: render_plate(d)
	else: render_series(d)
	if charts.size()>0:
		var selected: int=0 if d.has("forward_verification") else (clampi(previous,0,charts.size()-1) if solved else 0)
		choose_chart_page(selected)

func summarize(rows: Array,key: String,parameter_key: String,unit: String,truth_value: Variant) -> void:
	if rows.size()<2: return
	var best: Dictionary=rows[0]
	for r in rows:
		if float(r[key])<float(best[key]): best=r
	var parameter_title: String=parameter_name(index)
	if data.get("origin","")=="codee laboratory": parameter_title=l("c, кг/с","c, kg/s")
	winner.text=l("Найменша тестова похибка: ","Lowest test error: ")+Locale.method(str(best.method))+"\nRMSE "+fmt(best[key])+" "+unit
	pin_value.text="PINN: "+parameter_title+" ≈ "+fmt(rows[0][parameter_key])+"\nRMSE "+fmt(rows[0][key])+" "+unit
	classic_value.text=l("Фізична модель: ","Physics model: ")+parameter_title+" ≈ "+fmt(rows[1][parameter_key])+"\nRMSE "+fmt(rows[1][key])+" "+unit
	var classical_error: float=float(rows[1][key])
	if classical_error<=1e-12:
		delta_value.text=l("Похибка класичного методу близька до нуля; відсоткова перевага не визначена.","Classical error is near zero; percentage improvement is undefined.")
	else:
		var delta: float=100.0*(classical_error-float(rows[0][key]))/classical_error
		delta_value.text=l("Зниження RMSE відносно фізичної моделі: ","RMSE reduction versus physics model: ")+"%+.2f %%"%delta
		if absf(delta)<1.0: delta_value.text+="\n"+l("Різниця менша за 1% у цьому запуску; це не доказ переваги.","Difference below 1% in this run; not evidence of superiority.")
		elif delta>0: delta_value.text+="\n"+l("PINN точніша в цьому тесті.","PINN is more accurate in this test.")
		else: delta_value.text+="\n"+l("Фізична модель точніша в цьому тесті.","The physics model is more accurate in this test.")
	if reveal.button_pressed and truth_value!=null: delta_value.text+="\n"+l("Контрольне значення: ","Control value: ")+fmt(truth_value)+" "+parameter_title

func render_series(d: Dictionary) -> void:
	var xt: Array=[]; var yt: Array=[]; var xh: Array=[]; var yh: Array=[]
	for i in range(d.t.size()):
		if d.holdout[i]: xh.append(d.t[i]); yh.append(d.observed[i])
		else: xt.append(d.t[i]); yt.append(d.observed[i])
	if d.get("origin","")=="codee laboratory":
		data_label.text=l("Лабораторні виміри CODEE • ","CODEE laboratory data • ")+"%d / %d "%[xt.size(),int(d.get("held_out",xh.size()))]+l("доступних / контрольних","visible / held-out")
	elif d.get("origin","")=="user observations":
		data_label.text=(l("Синтетичний приклад • ","Synthetic example • ") if d.get("input_provenance","")=="synthetic_example" else l("Користувацькі вимірювання • ","User observations • "))+"%d "%[xt.size()+xh.size()]+l("точок","points")
	else:
		data_label.text=l("Синтетичний контроль • ","Synthetic control • ")+"%d / %d "%[xt.size(),int(d.get("held_out",xh.size()))]+l("доступних / прихованих","visible / hidden")
	var unit: String=UNIT_UK[index] if lang=="uk" else UNIT_EN[index]
	var lines: Array=[curve(l("Доступні виміри","Visible measurements"),xt,yt,6,true)]
	if solved:
		for m in d.methods:
			var signal_curve=curve(m.name,m.t_dense,m.dense,color_for(m.name)); signal_curve["initially_hidden"]=m.name not in ["PINN inverse","Classical inverse"]; lines.append(signal_curve)
		if reveal.button_pressed and d.has("dense_reference_t"):
			lines.append(curve(l("Контрольний сигнал","Control signal"),d.dense_reference_t,d.dense_reference,4))
		lines.append(curve(l("Контрольні виміри","Holdout measurements"),xh,yh,5,true))
	chart((l("Реконструкція: ","Reconstruction: ")+measurement_axis()) if solved else l("Доступні вимірювання","Available observations"),(l("Реконструкція: ","Reconstruction: ")+measurement_axis()) if solved else l("Доступні спостереження","Available observations"),time_axis(),measurement_axis(),lines)
	if not solved:
		add_observation_charts(xt,yt)
		return
	add_observation_charts(xt,yt)
	if d.get("bank_sweeps",false):
		var note=app.label(chart_box,l("Серії шуму й кількості спостережень: однакова сітка з 33 кандидатів та лінійна інтерполяція між ними. Основна оцінка додатково уточнюється прямим обчисленням.","Noise and sample sweeps: same grid of 33 candidates with linear interpolation. The main estimate is additionally refined by direct evaluation."),14); note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		chart_box.remove_child(note); add_panel(l("Методика серій","Sweep methodology"),note,2)
	summarize(d.summary,"holdout_rmse","estimated_parameter",unit,d.get("parameter_true",null))
	if d.has("profile"):
		chart(l("Профіль ідентифікованості","Identifiability profile"),l("Профіль похибки: мінімум указує на оцінку параметра","Error profile: the minimum indicates the parameter estimate"),parameter_name(index),l("MSE видимих вимірів (лог)","MSE on visible measurements (log)"),[curve("PINN",d.profile.x,d.profile.pinn,1),curve(l("Класична","Classical"),d.profile.classical_x,d.profile.classical,0)],true,3)
	if d.has("sensor_curve"):
		chart(l("Похибка за різної кількості вимірів","Error vs measurement count"),l("Чутливість до обсягу даних","Sensitivity to data amount"),l("Спостереження","Observations"),l("RMSE тесту, ","Test RMSE, ")+unit,grouped(d.sensor_curve,"count","holdout_rmse"),true,2)
		chart(l("Похибка параметра від кількості вимірів","Parameter error vs sample count"),l("Кількість спостережень → похибка параметра","Observation count → parameter error"),l("Спостереження","Observations"),l("Похибка, %","Error, %"),grouped(d.sensor_curve,"count","parameter_error_percent"),false,2)
	if d.has("noise_curve"):
		chart(l("Похибка за різного шуму","Error at different noise levels"),l("Стійкість до шуму","Noise robustness"),l("Шум, %","Noise, %"),l("RMSE тесту, ","Test RMSE, ")+unit,grouped(d.noise_curve,"noise","holdout_rmse"),true,2)
		chart(l("Вплив шуму на оцінку параметра","Noise effect on parameter estimate"),l("Шум → похибка оцінки параметра","Noise → estimation error"),l("Шум, %","Noise, %"),l("Похибка, %","Error, %"),grouped(d.noise_curve,"noise","parameter_error_percent"),false,2)
		add_advantage(d.noise_curve,"noise","holdout_rmse")
	var points: Array=[]; var errors: Array=[]
	for r in d.summary: points.append(curve(r.method,[r.time_ms],[r.holdout_rmse],color_for(r.method),true))
	for m in d.methods:
		var ey: Array=[]
		for i in range(d.t.size()): ey.append(absf(float(m.predicted[i])-float(d.observed[i])) if d.holdout[i] else null)
		var error_curve=curve(m.name,d.t,ey,color_for(m.name),true); error_curve["initially_hidden"]=m.name not in ["PINN inverse","Classical inverse"]; errors.append(error_curve)
	chart(l("Абсолютна тестова похибка","Absolute test error"),l("Абсолютна похибка на тестових точках","Absolute error on holdout points"),time_axis(),l("Абсолютна похибка, ","Absolute error, ")+unit,errors,false,1)
	add_error_diagnostics(d)
	add_method_comparison(d.summary,"holdout_rmse",unit)
	add_table(d.summary,false)
	if d.has("unknown_params"): add_identification_table(d.summary)
	if d.get("origin","")=="codee laboratory" and d.settings.mode=="tail":
		var note=app.label(chart_box,l("PCHIP має нестійку екстраполяцію; крива початково прихована, її можна відкрити через легенду. Числова похибка збережена в таблиці.","PCHIP extrapolation is unstable; the curve is initially hidden and can be enabled via the legend. Its numerical error remains in the table."),14); note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

		chart_box.remove_child(note); add_panel(l("Пояснення екстраполяції","Extrapolation note"),note)
	if d.has("history"):
		var hcurves: Array=[]
		for name in d.history:
			var xs: Array=[]; var ys: Array=[]
			for row in d.history[name]: xs.append(row.step); ys.append(row.total)
			hcurves.append(curve(name,xs,ys,color_for(name)))
		chart(l("Збіжність функції втрат","Loss convergence"),l("Функція втрат під час оптимізації","Loss during optimization"),l("Крок Adam","Adam step"),l("Функція втрат","Loss function"),hcurves,true,3)

func render_plate(d: Dictionary) -> void:
	data_label.text=l("Синтетичний контроль • ","Synthetic control • ")+"%d / %d"%[d.train_times.size(),d.hold_times.size()]+l(" доступних / прихованих кадрів"," visible / hidden frames")
	var times: Array=[]; var curves: Array=[]
	for i in d.train_times: times.append(d.times[int(i)])
	for j in range(d.sensor_xy.size()):
		var vals: Array=[]
		for row in d.observed: vals.append(row[j])
		curves.append(curve((l("Датчик ","Sensor ")+str(j+1)),times,vals,j,true))
	for start in range(0,curves.size(),6):
		var stop: int=mini(start+6,curves.size())
		chart(l("Датчики ","Sensors ")+"%d–%d"%[start+1,stop],l("Відомі вимірювання температури","Known temperature measurements"),l("Час (безрозмірний)","Time (dimensionless)"),l("Температура, °C","Temperature, °C"),curves.slice(start,stop))
	if not solved: return
	summarize(d.methods,"field_rmse_c","alpha_estimated","°C",float(d["true"]["alpha"]) if d.has("true") else null)
	var fields=MAPS.new(); fields.custom_minimum_size.y=205
	var map_data: Dictionary=d.duplicate()
	map_data["captions"]=[l("Еталон","Reference"),"PINN",l("Класичний","Classical"),"IDW"]
	if not reveal.button_pressed:
		map_data["exact_mid"]=d.pinn_mid; map_data["captions"]=["PINN","PINN",l("Класичний","Classical"),"IDW"]; map_data["skip_first"]=true
	add_panel(l("Температурні поля","Temperature fields"),fields); fields.configure(map_data)
	var err: Dictionary={"sensor_xy":d.sensor_xy,"captions":[l("Еталон","Reference"),"PINN",l("Класичний","Classical"),"IDW"],"error_mode":true,"skip_first":true}
	for key in ["exact_mid","pinn_mid","classical_mid","idw_mid"]:
		var grid: Array=[]
		for y in range(d.exact_mid.size()):
			var row: Array=[]
			for x in range(d.exact_mid[y].size()): row.append(absf(float(d[key][y][x])-float(d.exact_mid[y][x])))
			grid.append(row)
		err[key]=grid
	if reveal.button_pressed:
		var errors=MAPS.new(); errors.custom_minimum_size.y=205; add_panel(l("Карти похибок","Error maps"),errors,1); errors.configure(err)
	chart(l("Профіль ідентифікованості","Identifiability profile"),l("Мінімум втрат → оцінка α","Loss minimum → α estimate"),"α",l("MSE на видимих датчиках (лог)","MSE on visible sensors (log)"),[curve("PINN",d.profile.alpha,d.profile.pinn,1),curve(l("Класичний","Classical"),d.profile.alpha,d.profile.classical,0)],true,3)
	chart(l("Похибка поля від кількості датчиків","Field error vs sensor count"),l("Кількість датчиків → похибка поля","Sensor count → field error"),l("Датчики","Sensors"),"RMSE, °C",grouped(d.sensor_curve,"count","field_rmse_c"),true,2)
	chart(l("Похибка за різного шуму","Error at different noise levels"),l("Стійкість до шуму","Noise robustness"),l("Шум, %","Noise, %"),"RMSE, °C",grouped(d.noise_curve,"noise","field_rmse_c"),true,2)
	chart(l("Вплив шуму на оцінку параметра","Noise effect on parameter estimate"),l("Похибка оцінки α","α estimation error"),l("Шум, %","Noise, %"),l("Похибка, %","Error, %"),grouped(d.noise_curve,"noise","alpha_error_percent"),false,2)
	var points: Array=[]
	for r in d.methods: points.append(curve(r.method,[r.time_ms],[r.field_rmse_c],color_for(r.method),true))
	add_method_comparison(d.methods,"field_rmse_c","°C")
	add_table(d.methods,true)

func camera_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		scene_world.yaw-=event.relative.x*.008; scene_world.pitch=clampf(scene_world.pitch+event.relative.y*.007,-1.45,1.5); scene_world.update_camera()
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		scene_world.pan-=scene_world.camera.global_transform.basis.x*event.relative.x*.006*scene_world.extent*scene_world.zoom
		scene_world.pan+=scene_world.camera.global_transform.basis.y*event.relative.y*.006*scene_world.extent*scene_world.zoom
		scene_world.update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP: scene_world.zoom=maxf(.55,scene_world.zoom*.9); scene_world.update_camera()
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN: scene_world.zoom=minf(2.7,scene_world.zoom*1.1); scene_world.update_camera()

func toggle_play() -> void:
	if not solved or data.kind in ["plate_sparse","plate_custom"]: return
	if seek.value>=.999: seek.value=0
	playing=!playing; play.text=l("Пауза","Pause") if playing else l("▶ Відтворити","▶ Play")

func scrub(v: float) -> void:
	if not solved or data.kind in ["plate_sparse","plate_custom"] or scene_world.times.is_empty(): return
	var i: int=roundi(v*(scene_world.times.size()-1)); scene_world.show_sample(i)
	update_view_caption(float(scene_world.times[i]))

func update_view_caption(t: float) -> void:
	comparison_select.visible=solved and view_select.selected!=0
	var name: String="PINN" if view_select.selected==0 else comparison_select.get_item_text(comparison_select.selected)
	if view_select.selected==2: name=(l("Фізичний метод: ","Physical method: ")+name+l(" | PINN" ," | PINN"))
	scene_label.text=name+"  |  "+l("Час: ","Time: ")+"%.2f "%t+("TU" if index==8 else l("с","s"))

func _process(delta: float) -> void:
	if playing and is_visible_in_tree() and not scene_world.times.is_empty():
		seek.value=minf(1.0,seek.value+delta/maxf(.01,float(scene_world.times[-1])-float(scene_world.times[0])))
		if seek.value>=1.0: playing=false; play.text=l("▶ Відтворити","▶ Play")

func export_json() -> void:
	if not solved or data.is_empty(): return
	var stem: String="user://inverse_"+str(Time.get_unix_time_from_system()).replace(".","_")
	var f=FileAccess.open(stem+".json",FileAccess.WRITE)
	if f==null: status.text=l("Не вдалося зберегти JSON.","Could not save JSON."); return
	f.store_string(JSON.stringify(data,"\t")); f.close()
	var rows: Array=data.methods if data.kind in ["plate_sparse","plate_custom"] else data.summary
	var csv=FileAccess.open(stem+".csv",FileAccess.WRITE)
	if csv!=null and not rows.is_empty():
		var keys: Array=rows[0].keys(); csv.store_csv_line(PackedStringArray(keys))
		for row in rows:
			var values: PackedStringArray=[]
			for key in keys: values.append(str(row.get(key,"")))
			csv.store_csv_line(values)
		csv.close()
	status.text=l("Збережено: ","Saved: ")+ProjectSettings.globalize_path(stem)+".json / .csv"

func reset_camera() -> void:
	follow_active=false
	scene_world.focus_object=false
	scene_world.reset_view()
	set_scene_labels()

func change_comparison(_i: int) -> void:
	follow_target.set_item_text(1,comparison_select.get_item_text(comparison_select.selected))
	if not solved or data.kind!="timeseries": return
	var phase: float=seek.value
	scene_world.show_result(data,comparison_select.selected)
	scene_world.set_presentation(view_select.selected)
	if follow_active: scene_world.inspect_follow(true,view_select.selected==1)
	set_scene_labels()
	scrub(phase)

func add_identification_table(rows: Array) -> void:
	var scroll=ScrollContainer.new(); scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var table=VBoxContainer.new(); table.size_flags_horizontal=Control.SIZE_EXPAND_FILL; scroll.add_child(table)
	add_panel(l("Оцінені величини","Identified quantities"),scroll,1)
	for r in rows:
		if not r.has("estimated_params") or r.estimated_params.is_empty(): continue
		var message: String=Locale.method(str(r.method))+"\n"
		for k in r.estimated_params: message+=Locale.parameter(k)+" = "+fmt(r.estimated_params[k])+"\n"
		if r.has("weak_identifiability"):
			message+=l("Увага: слабка ідентифікованість. ","Warning: weak identifiability. ") if r.weak_identifiability else l("Локальна чутливість достатня. ","Local sensitivity is sufficient. ")
			if r.boundary: message+=l("Оцінка на межі діапазону. ","Estimate at a bound. ")
			if not r.converged: message+=l("Оптимізація не збіглася.","Optimization did not converge.")
		app.label(table,message,16).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		app.split_line(table)

func add_advantage(rows: Array,xkey: String,ykey: String) -> void:
	var pairs: Dictionary={}
	for r in rows:
		if not pairs.has(r[xkey]): pairs[r[xkey]]={}
		pairs[r[xkey]][r.method]=r[ykey]
	var xs: Array=[]; var ys: Array=[]; var zero: Array=[]
	for x in pairs:
		var p: Dictionary=pairs[x]
		if p.has("PINN inverse") and p.has("Classical inverse") and float(p["Classical inverse"])>1e-12:
			xs.append(float(x)*100.0 if xkey=="noise" else x); ys.append(100.0*(float(p["Classical inverse"])-float(p["PINN inverse"]))/float(p["Classical inverse"])); zero.append(0.0)
	if not xs.is_empty(): chart(l("Відносна зміна RMSE","Relative change in RMSE"),l("Додатне: PINN точніша; від’ємне: класичний метод точніший","Positive: PINN more accurate; negative: classical more accurate"),l("Шум, %","Noise, %"),l("Зниження RMSE, %","RMSE reduction, %"),[curve("PINN",xs,ys,1),curve(l("Паритет","Parity"),xs,zero,4)],false,2)

func render_custom_plate(d: Dictionary) -> void:
	data_label.text=(l("Синтетичний приклад • ","Synthetic example • ") if d.get("input_provenance","")=="synthetic_example" else l("Власні вимірювання • ","Custom observations • "))+str(d.t.size())+l(" точок"," points")
	var tx: Array=[]; var ty: Array=[]; var hx: Array=[]; var hy: Array=[]
	for i in range(d.t.size()):
		if d.holdout[i]: hx.append(d.t[i]); hy.append(d.observed[i])
		else: tx.append(d.t[i]); ty.append(d.observed[i])
	var visible_curves: Array=[curve(l("Доступні","Available"),tx,ty,6,true)]
	if solved: visible_curves.append(curve(l("Контрольні","Holdout"),hx,hy,5,true))
	chart(l("Вимірювання","Measurements"),l("Температурні вимірювання","Temperature observations"),l("Нормований час","Normalized time"),l("Температура, °C","Temperature, °C"),visible_curves)
	if not solved: return
	summarize(d.methods,"holdout_rmse","alpha_estimated","°C",null)
	var fields=MAPS.new(); fields.custom_minimum_size.y=205
	var maps: Dictionary=d.duplicate(); maps["exact_mid"]=d.pinn_mid; maps["skip_first"]=true; maps["captions"]=["","PINN",l("Калібрована","Calibrated"),l("Без калібрування","Uncalibrated")]; maps["custom_data"]=true
	add_panel(l("Реконструйовані поля","Reconstructed fields"),fields); fields.configure(maps)
	var errors: Array=[]
	for r in d.methods:
		var ey: Array=[]
		for i in range(d.t.size()): ey.append(absf(float(r.predicted[i])-float(d.observed[i])) if d.holdout[i] else null)
		errors.append(curve(r.method,d.t,ey,color_for(r.method),true))
	chart(l("Контрольна похибка","Holdout error"),l("Похибки лише в контрольних вимірюваннях","Errors on held-out observations only"),l("Нормований час","Normalized time"),l("Похибка, °C","Error, °C"),errors,false,1)
	add_identification_table(d.methods)

func source_mode() -> int:
	return data_source_select.get_selected_id() if data_source_select.selected>=0 else 2

func select_source_mode(which: int) -> void:
	for i in range(data_source_select.item_count):
		if data_source_select.get_item_id(i)==which:
			data_source_select.select(i); return
	data_source_select.select(0)

func case_question() -> String:
	if index==3: return l("Визначення g за висотою вільного польоту до контакту.","Estimate g from free-flight height before contact.")
	return l("Відновити невідому величину ","Recover unknown quantity ")+parameter_name(index)+l(" за спостереженнями: "," from observations: ")+measurement_axis()

func measurement_axis() -> String:
	return Y_UK[index] if lang=="uk" else Y_EN[index]

func time_axis() -> String:
	return l("Час, с","Time, s") if index!=8 else l("Час, TU","Time, TU")

func scene_parameters() -> Dictionary:
	if index<3: return {}
	var p: Dictionary=EXTENDED_DEFAULTS[CASES[index]].duplicate()
	p.erase(truth_key())
	p.merge(collect_params(false),true)
	return p

func preview_input() -> void:
	if busy: return
	var payload: Dictionary={"model":CASES[index],"params":collect_params(true),"noise":noise.value/100.0,"seed":int(seed_input.value),"observations":int(count.value)}
	if index==2:
		var pp: Dictionary=collect_params(false)
		payload={"model":"plate","params":{"alpha":truth.value,"amplitude":pp.get("amplitude",80.0),"ambient":pp.get("ambient",20.0),"resolution":pp.get("resolution",21),"frames":pp.get("frames",15)},"noise":noise.value/100.0,"seed":int(seed_input.value),"observations":int(count.value)}
	busy=true; preview_pending=true; run.disabled=true; data_source_select.disabled=true; preview_input_button.disabled=true
	for b in nav: b.disabled=true
	for spin in inputs: spin.editable=false
	for item in optional_rows.values(): item.check.disabled=true; item.spin.editable=false
	status.text=l("Формуємо доступні спостереження…","Generating available observations…")
	var err: int=client.request(API+"/insights/preview",PackedStringArray(["Content-Type: application/json"]),HTTPClient.METHOD_POST,JSON.stringify(payload))
	if err!=OK: preview_pending=false; finish(l("Локальне ядро недоступне.","Local solver unavailable."))

func add_observation_charts(x: Array,y: Array) -> void:
	if x.size()<2: return
	var gap_x: Array=[]; var gap_y: Array=[]
	for i in range(1,x.size()):
		gap_x.append(x[i]); gap_y.append(float(x[i])-float(x[i-1]))
	var coverage_x: Array=[data.get("window",[x[0],x[-1]])[0]]; var coverage_y: Array=[0]
	for i in range(x.size()):
		coverage_x.append(x[i]); coverage_y.append(i)
		coverage_x.append(x[i]); coverage_y.append(i+1)
	coverage_x.append(data.get("window",[x[0],x[-1]])[1]); coverage_y.append(x.size())
	chart(l("Часове покриття вимірювань","Temporal measurement coverage"),l("Накопичена кількість доступних вимірів","Cumulative available observations"),time_axis(),l("Кількість вимірювань","Observation count"),[curve(l("Доступні виміри","Available observations"),coverage_x,coverage_y,6)],false,0)
	chart(l("Інтервали між вимірами","Measurement intervals"),l("Крок спостережень","Sampling intervals"),time_axis(),l("Δt, с","Δt, s") if index!=8 else "Δt, TU",[curve(l("Інтервал","Interval"),gap_x,gap_y,6,true)],false,3)
	var scroll=ScrollContainer.new(); scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var grid=VBoxContainer.new(); grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL; scroll.add_child(grid)
	add_panel(l("Таблиця доступних вимірів","Available observations table"),scroll,0)
	app.label(grid,time_axis()+"     |     "+measurement_axis(),15)
	for i in range(x.size()): app.label(grid,fmt(x[i])+"     |     "+fmt(y[i]),13)

func add_error_diagnostics(d: Dictionary) -> void:
	var residuals: Array=[]; var cumulative: Array=[]; var signed_bias: Array=[]
	for m in d.methods:
		var t: Array=[]; var err: Array=[]; var rms: Array=[]; var bias: Array=[]
		var sum_sq: float=0.0; var sum_err: float=0.0
		for i in range(d.t.size()):
			if not d.holdout[i]: continue
			var e: float=float(m.predicted[i])-float(d.observed[i]); t.append(d.t[i]); err.append(e); sum_sq+=e*e; sum_err+=e
			rms.append(sqrt(sum_sq/t.size())); bias.append(sum_err/t.size())
		for entry in [[residuals,err],[cumulative,rms],[signed_bias,bias]]:
			var c=curve(str(m.name),t,entry[1],color_for(str(m.name)),true); c["initially_hidden"]=m.name not in ["PINN inverse","Classical inverse"]; entry[0].append(c)
	var unit: String=UNIT_UK[index] if lang=="uk" else UNIT_EN[index]
	chart(l("Знакова похибка прогнозу","Signed prediction error"),l("Прогноз мінус контрольне вимірювання","Prediction minus held-out observation"),time_axis(),l("Похибка, ","Error, ")+unit,residuals,false,1)
	chart(l("Накопичена RMSE","Cumulative RMSE"),l("Як зростає тестова похибка","Evolution of test error"),time_axis(),"RMSE, "+unit,cumulative,false,1)
	chart(l("Систематичне зміщення","Systematic bias"),l("Середня знакова похибка","Mean signed error"),time_axis(),l("Середня похибка, ","Mean error, ")+unit,signed_bias,false,3)

func auto_generate_initial(expected_case: int) -> void:
	if index==expected_case and not busy and not solved and source_mode()==2 and app.workspace_mode=="inverse": preview_input()

func experiment_origin() -> String:
	return "synthetic control" if source_mode()==2 or custom_example else l("Власні виміри","Custom observations")

func open_scientific() -> void:
	if busy: return
	if source_mode()==3:
		data_label.text=l("Цей лабораторний запис має окрему нелінійну модель пружини.","This laboratory record uses a separate nonlinear spring model."); return
	var rows: Array=[]
	var u: Dictionary={}
	var split: Array=[]
	if solved and data.has("forward_verification"):
		var v: Dictionary=data.forward_verification
		for i in range(v.coords.size()):
			var row: Array=v.coords[i].duplicate(); row.append(v.observed[i]); rows.append(row)
		u=v.get("uncertainty",{}); split=v.get("holdout",[])
	elif source_mode()==1:
		rows=parse_custom_observations()
		if not last_error.is_empty(): status.text=last_error; return
	elif index==2 and data.has("train_times"):
		for i in range(data.train_times.size()):
			for j in range(data.sensor_xy.size()):
				rows.append([data.times[int(data.train_times[i])],data.sensor_xy[j][0],data.sensor_xy[j][1],data.observed[i][j]])
	elif data.has("t") and data.has("observed"):
		for i in range(data.t.size()):
			if not data.get("holdout",[]).is_empty() and data.holdout[i]: continue
			rows.append([data.t[i],data.observed[i]])
	var known: Dictionary=collect_params(false)
	known.erase("resolution"); known.erase("frames")
	if not solved and source_mode()==2 and float(data.get("sigma",0))>0: u={"mode":"standard","value":float(data.sigma),"k":2}
	var origin: String=experiment_origin() if not rows.is_empty() else "user supplied"
	if not solved and source_mode()==2 and not rows.is_empty(): origin+=" | available points only"
	app.scientific_lab.import_case(CASES[index],known,rows,origin,u,split)

func transfer_forward() -> void:
	if not solved or not data.has("forward_verification"): return
	var v: Dictionary=data.forward_verification
	var experiment: Dictionary=v.duplicate(true)
	experiment["measurement_source"]=experiment_origin()
	app.open_forward_params(str(v.model),v.params,experiment)

func render_forward_check(v: Dictionary) -> void:
	var xs: Array=[]; var train_x: Array=[]; var train_y: Array=[]; var train_e: Array=[]; var train_ok: Array=[]; var test_x: Array=[]; var test_y: Array=[]; var test_e: Array=[]; var test_ok: Array=[]
	var is_plate: bool=v.model=="plate"
	for i in range(v.coords.size()):
		var x: float=float(i+1) if is_plate else float(v.coords[i][0]); xs.append(x)
		var h: Variant=null if v.measurement_interval==null else v.measurement_interval[i]
		var ok: bool=true if v.forward_metrics.inside==null else bool(v.forward_metrics.inside[i])
		if v.holdout[i]: test_x.append(x); test_y.append(v.observed[i]); test_e.append(h); test_ok.append(ok)
		else: train_x.append(x); train_y.append(v.observed[i]); train_e.append(h); train_ok.append(ok)
	var lines: Array=[curve("PINN",xs,v.pinn,0,is_plate),curve(l("Пряма фізика · ті самі параметри","Forward physics · same parameters"),xs,v.forward_physics,1,is_plate)]
	if not train_x.is_empty():
		var c=curve(l("Доступні виміри","Fit measurements"),train_x,train_y,6,true); c["error"]=train_e; c["inside"]=train_ok; lines.append(c)
	if not test_x.is_empty():
		var c=curve(l("Контрольні виміри","Held-out measurements"),test_x,test_y,5,true); c["error"]=test_e; c["inside"]=test_ok; lines.append(c)
	var summary_text: String=l("Невизначеність не задана","Uncertainty not specified") if v.measurement_interval==null else l("У межах прямого прогнозу: ","Forward within limits: ")+"%.1f%%"%(100*float(v.forward_metrics.all.coverage))
	chart(l("Пряма перевірка","Forward verification"),summary_text,l("Номер вимірювання","Observation index") if is_plate else time_axis(),measurement_axis(),lines)
