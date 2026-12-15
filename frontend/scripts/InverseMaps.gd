extends Control
var data: Dictionary={}
func configure(d: Dictionary) -> void:
	data=d
	queue_redraw()
func heat(x: float) -> Color:
	var q: float=clampf(x,0,1)
	return Color("#142e6d").lerp(Color("#27d9d6"),q*2.0) if q<.5 else Color("#27d9d6").lerp(Color("#ff6c39"),(q-.5)*2.0)
func _draw() -> void:
	if data.is_empty(): return
	var f=ThemeDB.fallback_font
	var grids: Array=[data.exact_mid,data.pinn_mid,data.classical_mid,data.idw_mid]
	var captions: Array=data.get("captions",[Locale.t("Еталон","Reference"),"PINN",Locale.t("Класичний","Classical"),"IDW"])
	var first: int=1 if data.get("skip_first",false) else 0
	var n: int=grids[0].size()
	var lo: float=INF; var hi: float=-INF
	for k in range(first,4):
		for row in grids[k]:
			for v in row: lo=minf(lo,float(v)); hi=maxf(hi,float(v))
	if data.get("error_mode",false): lo=0
	var count: int=4-first
	var w: float=minf((size.x-44-(count-1)*20)/count,size.y-113)
	if w<=0 or n==0: return
	var cell: float=w/n
	var start: float=(size.x-(count*w+(count-1)*20))*.5
	draw_rect(Rect2(Vector2.ZERO,size),Color("#121b25"))
	for k in range(first,4):
		var origin=Vector2(start+(k-first)*(w+20),33)
		draw_string(f,origin-Vector2(0,11),str(captions[k]),HORIZONTAL_ALIGNMENT_CENTER,w,15,Color("#e8eff6"))
		for y in range(n):
			for x in range(n):
				var v: float=float(grids[k][y][x])
				draw_rect(Rect2(origin+Vector2(x,n-1-y)*cell,Vector2.ONE*(cell+.25)),heat((v-lo)/maxf(hi-lo,.00001)))
		draw_string(f,origin+Vector2(0,w+14),"0     x [0–1]     1",HORIZONTAL_ALIGNMENT_CENTER,w,11,Color("#aebccd"))
		draw_string(f,origin+Vector2(2,12),"y=1",HORIZONTAL_ALIGNMENT_LEFT,45,10,Color.WHITE)
		draw_string(f,origin+Vector2(2,w-4),"y=0",HORIZONTAL_ALIGNMENT_LEFT,45,10,Color.WHITE)
		for sensor in data.get("sensor_xy",[]):
			var pt=origin+Vector2(float(sensor[0]),1.0-float(sensor[1]))*(w-cell)+Vector2.ONE*cell*.5
			draw_circle(pt,3.7,Color("#0d1116")); draw_circle(pt,2.5,Color.WHITE)
	var legend_width: float=minf(260.0,size.x*.50)
	var ox: float=(size.x-legend_width)*.5
	for i in range(100): draw_rect(Rect2(ox+i*legend_width/100.0,w+55,legend_width/100.0+.4,12),heat(i/99.0))
	draw_string(f,Vector2(ox-74,w+66),"%.2f"%lo,HORIZONTAL_ALIGNMENT_RIGHT,67,13,Color("#aebccd"))
	draw_string(f,Vector2(ox+legend_width+7,w+66),"%.2f °C"%hi,HORIZONTAL_ALIGNMENT_LEFT,100,13,Color("#aebccd"))
	var label_text: String=Locale.t("Спільна шкала • абсолютна похибка, °C","Shared scale • absolute error, °C") if data.get("error_mode",false) else (Locale.t("Спільна шкала • білі точки — датчики","Shared scale • white points are sensors") if data.get("custom_data",false) else Locale.t("Спільна шкала • білі точки — датчики • синтетичний тест","Shared scale • white points are sensors • synthetic test"))
	draw_string(f,Vector2(10,w+87),label_text,HORIZONTAL_ALIGNMENT_CENTER,size.x-20,13,Color("#aebccd"))
