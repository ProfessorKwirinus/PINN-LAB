extends VBoxContainer

const WORLD=preload("res://scripts/InverseScene.gd")
var world: Node3D
var data: Dictionary={}
var viewport_box: SubViewportContainer
var method: OptionButton
var focus: OptionButton
var follow: CheckButton
var play: Button
var seek: HSlider
var clock: Label
var playing: bool=false
var view_select: OptionButton

func configure(d: Dictionary) -> void:
	data=d
	var heading=Label.new(); heading.text=Locale.t("Реконструкція пружинних коливань за вимірюваннями.","Reconstructed spring oscillations from measurements."); heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; add_child(heading)
	viewport_box=SubViewportContainer.new(); viewport_box.stretch=true; viewport_box.custom_minimum_size.y=240; viewport_box.size_flags_vertical=Control.SIZE_EXPAND_FILL; add_child(viewport_box)
	var vp=SubViewport.new(); vp.size=Vector2i(900,480); vp.own_world_3d=true; vp.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE; viewport_box.add_child(vp)
	world=WORLD.new(); vp.add_child(world)
	viewport_box.resized.connect(func(): world.call_deferred("update_camera"))
	viewport_box.gui_input.connect(camera_input)
	var controls=HBoxContainer.new(); add_child(controls)
	method=OptionButton.new(); method.fit_to_longest_item=false; method.clip_text=true; method.custom_minimum_size.x=175; method.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	method.add_item(Locale.t("Нелінійна фізична модель","Nonlinear physics model")); method.add_item(Locale.t("Лінійна формула","Linear formula")); controls.add_child(method)
	var reset=Button.new(); reset.text=Locale.t("Огляд стенда","Fit view"); controls.add_child(reset); reset.pressed.connect(reset_camera)
	follow=CheckButton.new(); follow.text=Locale.t("Стежити","Follow"); controls.add_child(follow)
	view_select=OptionButton.new(); controls.add_child(view_select)
	for title in ["PINN",Locale.t("Фізична модель","Physics model"),Locale.t("Порівняти","Compare")]: view_select.add_item(title)
	view_select.item_selected.connect(change_view)
	focus=OptionButton.new(); focus.add_item("PINN"); focus.add_item(Locale.t("Фізична модель","Physics model")); controls.add_child(focus); focus.disabled=true
	follow.toggled.connect(func(v): focus.disabled=not v; world.inspect_follow(v,view_select.selected==1))
	focus.item_selected.connect(func(i): world.inspect_follow(follow.button_pressed,i==1))
	focus.hide()
	var bottom=HBoxContainer.new(); add_child(bottom)
	play=Button.new(); play.text=Locale.t("▶ Відтворити","▶ Play"); bottom.add_child(play); play.pressed.connect(toggle_play)
	seek=HSlider.new(); seek.min_value=0; seek.max_value=1; seek.step=.001; seek.size_flags_horizontal=Control.SIZE_EXPAND_FILL; bottom.add_child(seek); seek.value_changed.connect(scrub)
	clock=Label.new(); clock.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; add_child(clock)
	method.item_selected.connect(change_method)
	change_method(0)

func reset_camera() -> void:
	follow.set_pressed_no_signal(false); focus.disabled=true; world.focus_object=false; world.reset_view()

func change_method(i: int) -> void:
	playing=false; play.text=Locale.t("▶ Відтворити","▶ Play")
	world.show_result(data,i)
	world.set_presentation(view_select.selected)
	method.visible=view_select.selected!=0
	reset_camera()
	scrub(seek.value)

func scrub(v: float) -> void:
	if world.times.is_empty(): return
	var i: int=clampi(roundi(v*(world.times.size()-1)),0,world.times.size()-1)
	world.show_sample(i)
	var parts: Array=[Locale.t("Час %.3f с","Time %.3f s")%float(world.times[i])]
	if view_select.selected!=0: parts.append(method.get_item_text(method.selected)+Locale.t(": %.5f м",": %.5f m")%float(world.data.reference[i][0]))
	if view_select.selected!=1: parts.append(Locale.t("PINN: %.5f м","PINN: %.5f m")%float(world.data.pinn[i][0]))
	clock.text="  |  ".join(PackedStringArray(parts))

func toggle_play() -> void:
	if seek.value>=.999: seek.value=0
	playing=not playing; play.text=Locale.t("Пауза","Pause") if playing else Locale.t("▶ Відтворити","▶ Play")

func _process(delta: float) -> void:
	if not playing or not is_visible_in_tree() or world.times.size()<2: return
	seek.value=minf(1.0,seek.value+delta/maxf(.01,float(world.times[-1])-float(world.times[0])))
	if seek.value>=1.0:
		playing=false; play.text=Locale.t("▶ Відтворити","▶ Play")

func camera_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		world.yaw-=event.relative.x*.006; world.pitch=clampf(world.pitch+event.relative.y*.006,-.9,1.2); world.update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP: world.zoom=maxf(.65,world.zoom*.9)
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN: world.zoom=minf(2.7,world.zoom*1.1)
		world.update_camera()

func change_view(i: int) -> void:
	follow.disabled=i==2
	method.visible=i!=0
	world.set_presentation(i); reset_camera(); scrub(seek.value)
