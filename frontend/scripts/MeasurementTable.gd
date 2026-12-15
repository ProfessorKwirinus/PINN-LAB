extends AcceptDialog
signal measurements_applied(csv: String)
var model_index: int=0
var entries: Array=[]
var cells: Array=[]
var units: Array=[]
var unit_names: Array=[]
var previous_units: Array=[]
var table: GridContainer
var page_label: Label
var feedback: Label
var prev_btn: Button
var next_btn: Button
var page: int=0
const PAGE_SIZE=12

func l(uk: String,en: String) -> String:
	return Locale.t(uk,en)

func make_button(parent: Control,caption: String,fn: Callable) -> Button:
	var b=Button.new(); b.text=caption; b.pressed.connect(fn); parent.add_child(b); return b

func setup(which: int, source: String) -> void:
	model_index=which
	title=l("Таблиця вимірювань","Measurement table")
	get_ok_button().text=l("Застосувати вимірювання","Apply measurements")

	dialog_hide_on_ok=false
	get_ok_button().hide()
	var layout=VBoxContainer.new(); layout.custom_minimum_size=Vector2(650,500); add_child(layout)
	var intro=Label.new(); intro.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	intro.text=l("Заповніть рядки. Порожні рядки не враховуються. Одиниці можна вибирати для кожного стовпця. Оберіть одиниці перед введенням. Зміна одиниць перераховує наявні значення, зберігаючи фізичну величину. При застосуванні значення перетворюються до одиниць моделі. Виміри не створюються автоматично.","Fill the rows. Empty rows are ignored. Select units for each column. Choose units before entering values. Changing units converts existing values without changing their physical magnitude. Applying converts values into model units. No observations are generated automatically.")
	layout.add_child(intro)
	var names: Array=[l("Час","Time"),l("Зміщення","Displacement") if which==0 else l("Температура","Temperature")]
	unit_names=[["s","ms"],["m","cm","mm"] if which==0 else ["°C","K","°F"]]
	if which==2:
		names=[l("Час (норм.)","Time (normalized)"),l("Координата x","Coordinate x"),l("Координата y","Coordinate y"),l("Температура","Temperature")]
		unit_names=[["0–1","%"],["0–1","%"],["0–1","%"],["°C","K","°F"]]
	if which==3:
		names=[l("Час","Time"),l("Кут","Angle"),l("Кутова швидкість","Angular velocity")]
		unit_names=[["s","ms"],["rad","°"],["rad/s","°/s"]]
	if which>=4:
		var labels: Array=[l("Висота","Height"),l("Кут","Angle"),l("Швидкість","Velocity"),l("Напруга","Voltage"),l("Зміщення струни","String displacement"),l("Координата y","Coordinate y")]
		var values: Array=[["m","cm","mm"],["rad","°"],["m/s","cm/s"],["V","mV"],["m","cm","mm"],["DU"]]
		names=[l("Час","Time") if which!=9 else l("Час, TU","Time, TU"),labels[which-4]]
		unit_names=[["s","ms"] if which!=9 else ["TU"],values[which-4]]

	var headers=GridContainer.new(); headers.columns=names.size()+1; layout.add_child(headers)
	var number=Label.new(); number.text="№"; number.custom_minimum_size.x=38; headers.add_child(number)
	for i in range(names.size()):
		var col=VBoxContainer.new(); col.size_flags_horizontal=Control.SIZE_EXPAND_FILL; col.custom_minimum_size.x=90; headers.add_child(col)
		var label=Label.new(); label.text=names[i]; col.add_child(label)
		var opt=OptionButton.new(); opt.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		for u in unit_names[i]: opt.add_item(l("с","s") if u=="s" else (l("мс","ms") if u=="ms" else (l("м","m") if u=="m" else (l("см","cm") if u=="cm" else (l("мм","mm") if u=="mm" else u)))))
		col.add_child(opt); units.append(opt); previous_units.append(0)
		opt.item_selected.connect(func(selected): change_unit(i,selected))
	var scroll=ScrollContainer.new(); scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL; scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED; layout.add_child(scroll)
	table=GridContainer.new(); table.columns=names.size()+1; table.size_flags_horizontal=Control.SIZE_EXPAND_FILL; scroll.add_child(table)
	var footer=HBoxContainer.new(); layout.add_child(footer)
	prev_btn=make_button(footer,l("← Попередні","← Previous"),func(): change_page(-1))
	page_label=Label.new(); page_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL; footer.add_child(page_label)
	next_btn=make_button(footer,l("Наступні →","Next →"),func(): change_page(1))
	make_button(footer,l("+ 12 рядків","+ 12 rows"),add_page)
	feedback=Label.new(); feedback.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; layout.add_child(feedback)
	var actions=HBoxContainer.new(); layout.add_child(actions)
	make_button(actions,l("Скасувати","Cancel"),hide)
	make_button(actions,l("Вставити з буфера","Paste clipboard"),paste_rows)
	make_button(actions,l("Очистити таблицю","Clear table"),func(): entries.clear(); page=0; ensure_rows(PAGE_SIZE); draw_page())
	var apply=make_button(actions,l("Застосувати вимірювання","Apply measurements"),apply_rows); apply.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for raw in source.split("\n"):
		var line: String=raw.strip_edges()
		if line.is_empty(): continue
		line=line.replace(";",",").replace("\t",",")
		var parts: PackedStringArray=line.split(",",true)
		if parts.size()==1: parts=line.split(" ",false)
		if parts.size()>0 and parts[0].strip_edges().to_lower() in ["t","time","час"]: continue
		var r: Array=[]
		for i in range(names.size()): r.append(parts[i].strip_edges() if i<parts.size() else "")
		entries.append(r)
	ensure_rows(maxi(PAGE_SIZE,ceili(float(entries.size())/PAGE_SIZE)*PAGE_SIZE))
	draw_page()
	popup_centered_ratio(.78)

func ensure_rows(n: int) -> void:
	while entries.size()<n:
		var row: Array=[]; row.resize(unit_names.size()); row.fill(""); entries.append(row)

func save_page() -> void:
	for i in range(cells.size()):
		for j in range(cells[i].size()): entries[page*PAGE_SIZE+i][j]=cells[i][j].text

func draw_page() -> void:
	for child in table.get_children(): table.remove_child(child); child.queue_free()
	cells=[]
	for i in range(PAGE_SIZE):
		var k: int=page*PAGE_SIZE+i
		var number=Button.new(); number.text=str(k+1)+" ×"; number.tooltip_text=l("Очистити рядок","Clear row"); number.custom_minimum_size.x=38; table.add_child(number); number.pressed.connect(func(): clear_row(k))
		var r: Array=[]
		for j in range(unit_names.size()):
			var ed=LineEdit.new(); ed.text=str(entries[k][j]); ed.placeholder_text="—"; ed.size_flags_horizontal=Control.SIZE_EXPAND_FILL; ed.custom_minimum_size=Vector2(90,30); table.add_child(ed); r.append(ed)
		cells.append(r)
	page_label.text=l("Рядки %d–%d / %d","Rows %d–%d / %d")%[page*PAGE_SIZE+1,(page+1)*PAGE_SIZE,entries.size()]
	prev_btn.disabled=page==0; next_btn.disabled=(page+1)*PAGE_SIZE>=entries.size()

func change_page(offset: int) -> void:
	save_page(); page=clampi(page+offset,0,ceili(float(entries.size())/PAGE_SIZE)-1); draw_page()

func add_page() -> void:
	save_page()
	if entries.size()>=(2052 if model_index==2 else 20004 if model_index==3 else 516):
		feedback.text=l("Досягнуто межі кількості рядків.","Row limit reached."); return
	ensure_rows(entries.size()+PAGE_SIZE); page=ceili(float(entries.size())/PAGE_SIZE)-1; draw_page()

func converted(value: float,col: int) -> float:
	return to_base(value,str(unit_names[col][units[col].selected]))

func to_base(value: float,unit: String) -> float:
	match unit:
		"ms","mm","mV": return value/1000.0
		"cm","%","cm/s": return value/100.0
		"°","°/s": return deg_to_rad(value)
		"K": return value-273.15
		"°F": return (value-32.0)*5.0/9.0
	return value

func apply_rows() -> void:
	save_page()
	var lines: PackedStringArray=[]
	var previous_time: float=-INF
	var seen: Dictionary={}
	for i in range(entries.size()):
		var row: Array=entries[i]; var filled: int=0; var values: PackedStringArray=[]
		for j in range(row.size()):
			var value: String=str(row[j]).strip_edges().replace(",",".")
			if value.is_empty(): continue
			filled+=1
			if not value.is_valid_float() or not is_finite(float(value)):
				feedback.text=l("Некоректне число: рядок %d, стовпець %d.","Invalid number: row %d, column %d.")%[i+1,j+1]; return
			values.append("%.12f"%converted(float(value),j))
		if filled==0: continue
		if filled!=row.size():
			feedback.text=l("Заповніть усі клітинки рядка %d або залиште його порожнім.","Complete row %d or leave it empty.")%[i+1]; return
		var time: float=float(values[0])
		if time<0.0 or (model_index!=2 and time<=previous_time):
			feedback.text=l("Час має бути невід’ємним і строго зростати (рядок %d).","Time must be nonnegative and strictly increasing (row %d).")%[i+1]; return
		previous_time=time
		if model_index==2:
			if time>1.0 or float(values[1])<0.0 or float(values[1])>1.0 or float(values[2])<0.0 or float(values[2])>1.0:
				feedback.text=l("Для пластини t, x та y мають бути у [0; 1] (рядок %d).","Plate t, x and y must be in [0, 1] (row %d).")%[i+1]; return
			var key: String=values[0]+","+values[1]+","+values[2]
			if seen.has(key): feedback.text=l("Повтор координат і часу (рядок %d).","Duplicate coordinates and time (row %d).")%[i+1]; return
			seen[key]=true
		lines.append(",".join(values))
	if lines.size()>(2048 if model_index==2 else 20000 if model_index==3 else 512):
		feedback.text=l("Забагато вимірювань.","Too many observations."); return
	if not lines.is_empty() and lines.size()<(12 if model_index==2 else 30 if model_index==3 else 8):
		feedback.text=l("Недостатньо вимірювань для цієї задачі.","Too few observations for this task."); return
	if model_index==3 and not lines.is_empty():
		if lines.size()<30:
			feedback.text=l("Для маятника потрібно не менше 30 вимірювань.","At least 30 pendulum samples are required."); return
		lines.insert(0,"time,angle,angular_velocity")
	measurements_applied.emit("\n".join(lines)); hide()

func from_base(value: float,unit: String) -> float:
	match unit:
		"ms","mm","mV": return value*1000.0
		"cm","%","cm/s": return value*100.0
		"°","°/s": return rad_to_deg(value)
		"K": return value+273.15
		"°F": return value*9.0/5.0+32.0
	return value

func change_unit(col: int,new_index: int) -> void:
	save_page()
	var old: int=int(previous_units[col])
	if old==new_index: return
	for row in entries:
		var value: String=str(row[col]).strip_edges().replace(",",".")
		if not value.is_empty() and (not value.is_valid_float() or not is_finite(float(value))):
			units[col].select(old); feedback.text=l("Виправте некоректне число перед зміною одиниць.","Correct invalid numbers before changing units."); return
	for row in entries:
		var value: String=str(row[col]).strip_edges().replace(",",".")
		if not value.is_empty(): row[col]="%.12f"%from_base(to_base(float(value),str(unit_names[col][old])),str(unit_names[col][new_index]))
	previous_units[col]=new_index
	draw_page()

func clear_row(i: int) -> void:
	save_page()
	entries[i].fill("")
	draw_page()

func paste_rows() -> void:
	var pasted: Array=[]
	for raw in DisplayServer.clipboard_get().split("\n"):
		var line: String=raw.strip_edges()
		if line.is_empty(): continue
		var values: PackedStringArray=line.split("\t",true) if line.contains("\t") else line.split(";",true) if line.contains(";") else line.split(",",true)
		if values.size()>0 and values[0].strip_edges().to_lower() in ["t","time","час"]: continue
		if values.size()!=unit_names.size(): feedback.text=l("Кількість стовпців у буфері не відповідає таблиці.","Clipboard column count does not match this table."); return
		pasted.append(Array(values))
	if pasted.is_empty(): return
	if pasted.size()>(2048 if model_index==2 else 20000 if model_index==3 else 512): feedback.text=l("Забагато рядків.","Too many rows."); return
	entries=pasted; page=0; ensure_rows(ceili(float(entries.size())/PAGE_SIZE)*PAGE_SIZE); draw_page()
	feedback.text=l("Дані вставлено. Перевірте одиниці та натисніть «Застосувати».","Data pasted. Check units and press Apply.")
