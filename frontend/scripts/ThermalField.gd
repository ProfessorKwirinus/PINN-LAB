extends Control

var data: Dictionary={}
var phase: float=0.0
var probe:=Vector2i(12,12)
var low: float=0.0
var high: float=1.0
var error_high: float=1.0
var regions: Array[Rect2]=[]
var show_reference: bool=true

func configure(value: Dictionary) -> void:
	data=value
	low=INF; high=-INF
	for key in ["pinn","reference"]:
		for frame in data[key]:
			for row in frame:
				for item in row:
					low=minf(low,float(item)); high=maxf(high,float(item))
	if not is_finite(low) or high<=low: low=0.0; high=1.0
	error_high=maxf(float(data.get("max_error_c",0)),1e-12)
	var n: int=int(data.resolution)
	probe=Vector2i(int(n/2.0),int(n/2.0))
	queue_redraw()

func set_time(v: float) -> void:
	phase=clampf(v,0,1)
	queue_redraw()

func heat(v: float) -> Color:
	var q:=clampf(v,0,1)
	if q<.5: return Color("#162c6d").lerp(Color("#27d9d6"),q*2.)
	return Color("#27d9d6").lerp(Color("#ff6c39"),(q-.5)*2.)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and not data.is_empty():
		for rect in regions:
			if not rect.has_point(event.position): continue
			var p: Vector2=(event.position-rect.position)/rect.size
			var n: int=int(data.resolution)
			probe=Vector2i(clampi(int(p.x*n),0,n-1),clampi(int(p.y*n),0,n-1))
			queue_redraw(); accept_event(); return

func scale_bar(origin: Vector2,w: float,lo: float,hi: float) -> void:
	for i in range(80):
		draw_rect(Rect2(origin+Vector2(i*w/80,0),Vector2(w/80+.5,9)),heat(float(i)/79.0))
	var font=ThemeDB.fallback_font
	draw_string(font,origin+Vector2(0,24),("%.4f °C"%lo),HORIZONTAL_ALIGNMENT_LEFT,w/2,12,Color("#aebccd"))
	draw_string(font,origin+Vector2(w/2,24),("%.4f °C"%hi),HORIZONTAL_ALIGNMENT_RIGHT,w/2,12,Color("#aebccd"))

func _draw() -> void:
	regions.clear()
	if data.is_empty(): return
	var n: int=int(data.resolution)
	var frame: int=clampi(roundi(phase*(data.t.size()-1)),0,data.t.size()-1)
	var a: Array=data.pinn[frame]
	var b: Array=data.reference[frame]
	var columns: int=3 if show_reference else 1
	var w: float=minf((size.x-96)/columns,size.y-105)
	if w<=0: return
	var cell: float=w/n
	var font=ThemeDB.fallback_font
	var offset: float=(size.x-columns*w-(columns-1)*24)/2
	for k in range(columns):
		var origin:=Vector2(offset+k*(w+24),32)
		regions.append(Rect2(origin,Vector2.ONE*w))
		draw_string(font,origin-Vector2(0,9),["PINN · °C",Locale.t("Еталон · °C","Reference · °C"),Locale.t("Абс. похибка · °C","Absolute error · °C")][k],HORIZONTAL_ALIGNMENT_LEFT,w,15,Color("#dce6f2"))
		for y in range(n):
			for x in range(n):
				var v: float=float(a[y][x]) if k==0 else (float(b[y][x]) if k==1 else absf(float(a[y][x])-float(b[y][x])))
				var q: float=(v-low)/(high-low) if k<2 else v/error_high
				draw_rect(Rect2(origin+Vector2(x,y)*cell,Vector2.ONE*(cell+.25)),heat(q))
		draw_rect(Rect2(origin+Vector2(probe)*cell,Vector2.ONE*cell),Color.WHITE,false,2)
		draw_string(font,origin+Vector2(0,w+15),"x: 0 → 1",HORIZONTAL_ALIGNMENT_LEFT,w,12,Color("#aebccd"))
		draw_string(font,origin+Vector2(0,w+15),"y: 0 ↓ 1",HORIZONTAL_ALIGNMENT_RIGHT,w,12,Color("#aebccd"))
		scale_bar(origin+Vector2(0,w+23),w,low if k<2 else 0.0,high if k<2 else error_high)
	var t: float=float(data.t[frame])
	if not show_reference:
		draw_string(font,Vector2(offset,32+w+68),"t = %.3f | (%.2f; %.2f) | PINN %.3f °C"%[t,probe.x/float(n-1),probe.y/float(n-1),float(a[probe.y][probe.x])],HORIZONTAL_ALIGNMENT_LEFT,size.x-offset,14,Color("#f1f5f9")); return
	draw_string(font,Vector2(offset,32+w+68),Locale.t("Норм. час %.3f | точка (%.2f; %.2f) | PINN %.3f °C | еталон %.3f °C | Δ %.4f °C","Normalized time %.3f | point (%.2f; %.2f) | PINN %.3f °C | reference %.3f °C | Δ %.4f °C")%[t,probe.x/float(n-1),probe.y/float(n-1),float(a[probe.y][probe.x]),float(b[probe.y][probe.x]),absf(float(a[probe.y][probe.x])-float(b[probe.y][probe.x]))],HORIZONTAL_ALIGNMENT_LEFT,size.x-offset,14,Color("#f1f5f9"))
