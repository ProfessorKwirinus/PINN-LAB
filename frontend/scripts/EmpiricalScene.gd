extends VBoxContainer

const WORLD=preload("res://scripts/LabWorld.gd")
var world: Node3D
var seek: HSlider
var play: Button
var clock: Label
var method: OptionButton
var predictions: Dictionary={}
var ts: Array=[]
var length_m: float=.236
var playing: bool=false
var view_select: OptionButton
var follow: Button
var follow_target: OptionButton

func configure(d: Dictionary) -> void:
	predictions=d.predictions
	ts=predictions.t_s
	length_m=float(d.report.settings.length_m)
	var intro=Label.new()
	intro.text=Locale.t("Реконструкція маятника. Довжина: %.3f м. Масштаб стенда ілюстративний.","Pendulum reconstruction. Length: %.3f m. Rig scale is illustrative.")%length_m
	intro.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	add_child(intro)
	var vc=SubViewportContainer.new()
	vc.stretch=true
	vc.custom_minimum_size.y=320
	vc.size_flags_vertical=Control.SIZE_EXPAND_FILL
	add_child(vc)
	var vp=SubViewport.new()
	vp.own_world_3d=true
	vp.size=Vector2i(900,480)
	vp.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	vc.add_child(vp)
	world=WORLD.new()
	vp.add_child(world)
	vc.gui_input.connect(camera_input)
	vc.resized.connect(func(): world.call_deferred("update_camera"))
	var row=HBoxContainer.new()
	add_child(row)
	play=Button.new()
	play.text=Locale.t("▶ Відтворити","▶ Play")
	row.add_child(play)
	play.pressed.connect(toggle_play)
	method=OptionButton.new()
	method.add_item(Locale.t("Каліброване ЗДР","Calibrated ODE"))
	method.add_item(Locale.t("Формула малих коливань","Small-angle formula"))
	method.add_item(Locale.t("Вимірювання (контроль)","Measurements (control)"))
	method.add_item(Locale.t("Звичайна нейромережа","Data-only NN"))
	row.add_child(method)
	method.item_selected.connect(change_method)
	var cam=Button.new()
	cam.text=Locale.t("Огляд стенда","Fit view")
	row.add_child(cam)
	cam.pressed.connect(func(): follow.set_pressed_no_signal(false); follow_target.disabled=true; follow.text=Locale.t("Стежити: ні","Follow: off"); world.focus_object=false; reset_camera())
	follow=Button.new(); follow.text=Locale.t("Стежити: ні","Follow: off"); row.add_child(follow); follow.toggle_mode=true; follow.toggled.connect(func(v): follow_target.disabled=not v; world.inspect_follow(v,view_select.selected==1); follow.text=Locale.t("Стежити: так","Follow: on") if v else Locale.t("Стежити: ні","Follow: off"); world.update_camera())
	view_select=OptionButton.new(); row.add_child(view_select)
	for title in ["PINN",Locale.t("Фізична модель","Physics model"),Locale.t("Порівняти","Compare")]: view_select.add_item(title)
	view_select.item_selected.connect(change_view)
	follow_target=OptionButton.new(); follow_target.add_item("PINN"); follow_target.add_item(method.get_item_text(method.selected)); follow_target.fit_to_longest_item=false; follow_target.clip_text=true; follow_target.custom_minimum_size.x=150; follow_target.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(follow_target); follow_target.disabled=true; follow_target.tooltip_text=Locale.t("Оберіть прогноз, який потрібно показати окремо.","Choose the prediction to inspect separately."); follow_target.item_selected.connect(func(i): world.inspect_follow(follow.button_pressed,i==1))
	follow_target.hide()
	seek=HSlider.new()
	seek.min_value=0
	seek.max_value=float(maxi(0,ts.size()-1))
	seek.step=1
	seek.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	add_child(seek)
	seek.value_changed.connect(scrub)
	clock=Label.new()
	clock.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	add_child(clock)
	change_method(0)

func reset_camera() -> void:
	world.pan=Vector3.ZERO
	world.inspection_camera=true
	world.overview_width=11.2
	world.overview_height=4.8
	world.tracking_height=3.6
	world.yaw=.06
	world.pitch=.13
	world.zoom=1.0
	world.update_camera()

func change_method(i: int) -> void:
	follow_target.set_item_text(1,method.get_item_text(i))
	playing=false
	play.text=Locale.t("▶ Відтворити","▶ Play")
	var angles: Array=predictions["Calibrated ODE_angle"]
	var omega: Array=predictions["Calibrated ODE_omega"]
	if i==1:
		angles=predictions["Small-angle formula_angle"]
		omega=predictions["Small-angle formula_omega"]
	elif i==2:
		angles=predictions.angle_measured_rad
		omega=predictions.omega_measured_rad_s
	elif i==3:
		angles=predictions["Data-only NN_angle"]
		omega=predictions["Data-only NN_omega"]
	var classical: Array=[]
	var neural: Array=[]
	for j in range(ts.size()):
		classical.append([angles[j],omega[j]])
		neural.append([predictions.PINN_angle[j],predictions.PINN_omega[j]])
	world.show_vectors=false
	world.show_trails=false
	world.show_ref=true
	world.show_pinn=true
	world.construct("pendulum",{"params":{"length":2.3,"gravity":9.81},"t":ts,"reference":classical,"pinn":neural,"laboratory_rig":true})
	for node in world.objects.get_children():
		if node is Label3D: node.hide()
	world.set_presentation(view_select.selected)
	method.visible=view_select.selected!=0
	world.focus_object=follow.button_pressed
	world.follow_reference=view_select.selected==1
	reset_camera()
	scrub(seek.value)

func scrub(v: float) -> void:
	if ts.is_empty(): return
	var i: int=clampi(roundi(v),0,ts.size()-1)
	world.show_sample(i)
	var source: String=Locale.t("Доступне","Available") if predictions.split[i]=="train" else Locale.t("Приховане (контрольне)","Held out (control)")
	var parts: Array=[Locale.t("Час %.2f с","Time %.2f s")%float(ts[i])]
	if view_select.selected!=1: parts.append(Locale.t("PINN: %.4f рад","PINN: %.4f rad")%float(predictions.PINN_angle[i]))
	if view_select.selected!=0: parts.append(method.get_item_text(method.selected)+Locale.t(": %.4f рад",": %.4f rad")%float(world.data.reference[i][0]))
	parts.append(source+Locale.t(" спостереження"," observation"))
	clock.text="  |  ".join(PackedStringArray(parts))

func toggle_play() -> void:
	playing=not playing
	if playing and seek.value>=seek.max_value: seek.value=0
	play.text=Locale.t("Ⅱ Пауза","Ⅱ Pause") if playing else Locale.t("▶ Відтворити","▶ Play")

func _process(delta: float) -> void:
	if not playing or not is_visible_in_tree() or ts.size()<2: return
	var spacing: float=(float(ts[-1])-float(ts[0]))/float(ts.size()-1)

	elapsed_frames+=delta/maxf(spacing,.00001)
	var advance: int=floori(elapsed_frames)
	if advance>0:
		elapsed_frames-=advance
		seek.value=minf(seek.max_value,seek.value+advance)
	if seek.value>=seek.max_value:
		playing=false
		play.text=Locale.t("▶ Відтворити","▶ Play")

var elapsed_frames: float=0.0

func camera_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		world.yaw-=event.relative.x*.008
		world.pitch=clampf(world.pitch+event.relative.y*.007,-1.45,1.5)
		world.update_camera()
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		world.pan-=world.camera.global_transform.basis.x*event.relative.x*.006*world.extent*world.zoom
		world.pan+=world.camera.global_transform.basis.y*event.relative.y*.006*world.extent*world.zoom
		world.update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP: world.zoom=maxf(.55,world.zoom*.9)
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN: world.zoom=minf(2.7,world.zoom*1.1)
		world.update_camera()

func change_view(i: int) -> void:
	follow.set_pressed_no_signal(false); follow.text=Locale.t("Стежити: ні","Follow: off"); follow.disabled=i==2
	method.visible=i!=0
	world.set_presentation(i); reset_camera(); scrub(seek.value)
