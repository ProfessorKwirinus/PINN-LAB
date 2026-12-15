extends ScrollContainer



const GOLD=Color("#ffbd6c")
const TEAL=Color("#45d8c7")
const MUTED=Color("#9bb0cb")
const PAL=[Color("#45d8c7"),Color("#ffbd6c"),Color("#a8a5ff"),Color("#77aaff"),Color("#e7edf5"),Color("#ed8595"),Color("#f4d35e"),Color("#8ce79d")]

func text(parent: Control,value: String,font_size: int=14,color: Color=Color("#e8eff6")) -> Label:
	var node=Label.new()
	node.text=value
	node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	node.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	node.add_theme_font_size_override("font_size",font_size)
	node.add_theme_color_override("font_color",color)
	parent.add_child(node)
	return node

func number(value: Variant) -> String:
	if value==null: return "—"
	if value is String: return str(value)
	var n: float=float(value)
	if not is_finite(n): return "—"
	if n==0.0: return "0"
	if absf(n)<.0001 or absf(n)>=100000.0:
		var e: int=floori(log(absf(n))/log(10.0))
		return "%.3f × 10^%d"%[n/pow(10.0,e),e]
	return "%.5f"%n if absf(n)<1.0 else "%.3f"%n

func configure(heading: String,description: String,rows: Array,columns: Array,bar_key: String="",log_scale: bool=false) -> void:
	horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var body=VBoxContainer.new()
	body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",8)
	add_child(body)
	text(body,heading,20,Color("#edf4fc"))
	text(body,description,13,MUTED)
	if rows.is_empty():
		text(body,Locale.t("Немає придатних результатів.","No valid results."))
		return
	var max_value: float=0.0
	var min_positive: float=INF
	for row in rows:
		if row.get(bar_key)==null: continue
		var v: float=float(row[bar_key])
		max_value=maxf(max_value,absf(v))
		if v!=0.0: min_positive=minf(min_positive,absf(v))
	var use_log: bool=log_scale and max_value>0 and is_finite(min_positive)
	var floor_value: float=min_positive*.1 if use_log else 0.0
	var hdr=HBoxContainer.new(); body.add_child(hdr)
	var name_header=text(hdr,Locale.t("Метод / запуск","Method / run"),12,MUTED); name_header.size_flags_stretch_ratio=2.0
	for col in columns: text(hdr,str(col.label),12,MUTED)
	if bar_key!="":
		var h=text(hdr,Locale.t("Відносний масштаб (лог.)","Relative scale (log)") if use_log else Locale.t("Шкала від нуля","Zero-origin scale"),12,MUTED); h.size_flags_stretch_ratio=1.3
	body.add_child(HSeparator.new())
	for row in rows:
		var h=HBoxContainer.new(); h.add_theme_constant_override("separation",12); body.add_child(h)
		var label=text(h,str(row.name),14,PAL[int(row.get("color",0))%PAL.size()]); label.size_flags_stretch_ratio=2.0
		for col in columns:
			var v: Variant=row.get(str(col.key))
			var ll=text(h,number(v),14)
			ll.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
			if col.get("signed",false) and v!=null and not v is String:
				ll.add_theme_color_override("font_color",Color("#8ce79d") if float(v)>0 else Color("#ed8595") if float(v)<0 else MUTED)
		if bar_key!="":
			var bar=ProgressBar.new(); bar.show_percentage=false; bar.min_value=0; bar.max_value=1; bar.step=0; bar.custom_minimum_size=Vector2(72,14); bar.size_flags_horizontal=Control.SIZE_EXPAND_FILL; bar.size_flags_stretch_ratio=1.3; bar.size_flags_vertical=Control.SIZE_SHRINK_CENTER
			var value: float=absf(float(row[bar_key])) if row.get(bar_key)!=null else 0.0
			if use_log and value>0:
				bar.value=clampf(log(value/floor_value)/maxf(.000001,log(max_value/floor_value)),0,1)
			elif max_value>0: bar.value=value/max_value
			var bg=StyleBoxFlat.new(); bg.bg_color=Color("#263441"); bg.set_corner_radius_all(4); bar.add_theme_stylebox_override("background",bg)
			var fill=StyleBoxFlat.new(); fill.bg_color=PAL[int(row.get("color",0))%PAL.size()]; fill.set_corner_radius_all(4); bar.add_theme_stylebox_override("fill",fill)
			h.add_child(bar)
		body.add_child(HSeparator.new())
	if use_log: text(body,Locale.t("Стовпчики відображають логарифмічний масштаб; точні числові значення наведено поруч. Нуль позначено порожнім стовпчиком.","Bars use a logarithmic scale; exact values are printed alongside. Zero is represented by an empty bar."),12,MUTED)
