extends Control

var curves: Array = []
var caption: String = ""
var xlabel: String = ""
var ylabel: String = ""
var logarithmic: bool = false
var hidden_curves: Dictionary = {}
var plot_area: Rect2
var bounds: Vector4
var legend_regions: Array = []
var view_bounds: Vector4=Vector4.ZERO
var full_bounds: Vector4=Vector4.ZERO
var zoomed: bool=false
var dragging: bool=false
var drag_position: Vector2=Vector2.ZERO
var cursor_x: float=NAN
var compact: bool=false
var display_digits: int=6
const PAL = [Color("#45d8c7"),Color("#ffbd6c"),Color("#a8a5ff"),Color("#77aaff"),Color("#e7edf5"),Color("#ed8595"),Color("#f4d35e"),Color("#8ce79d"),Color("#ffbd6c")]

func configure(title_text: String,x_text: String,y_text: String,data: Array,log_y: bool=false) -> void:
	var changed: bool=caption!=title_text or xlabel!=x_text or ylabel!=y_text or logarithmic!=log_y or curves!=data
	caption=title_text; xlabel=x_text; ylabel=y_text; curves=data; logarithmic=log_y
	if changed:
		zoomed=false; hidden_curves={}
		for i in range(curves.size()):
			if curves[i].get("initially_hidden",false): hidden_curves[i]=true
	mouse_filter=Control.MOUSE_FILTER_PASS
	queue_redraw()

func val(y: float) -> float:
	return log(maxf(y,1e-15))/log(10.0) if logarithmic else y

func num(v: float) -> String:
	if absf(v)>0 and (absf(v)<.0001 or absf(v)>100000):
		var exp_value: int=floori(log(absf(v))/log(10.0))
		return "%.2f e%d"%[v/pow(10.0,exp_value),exp_value]
	return String.num(v,display_digits)

func reset_view() -> void:
	zoomed=false; dragging=false; queue_redraw()

func zoom_at(point: Vector2, factor: float) -> void:
	if bounds.z<=0 or bounds.w<=0 or plot_area.size.x<=0 or plot_area.size.y<=0: return
	var u: float=clampf((point.x-plot_area.position.x)/plot_area.size.x,0,1)
	var v: float=clampf((plot_area.end.y-point.y)/plot_area.size.y,0,1)
	var dx: float=clampf(bounds.z*factor,full_bounds.z/10000.0,full_bounds.z*8.0)
	var dy: float=clampf(bounds.w*factor,full_bounds.w/10000.0,full_bounds.w*8.0)
	view_bounds=Vector4(bounds.x+u*(bounds.z-dx),bounds.y+v*(bounds.w-dy),dx,dy)
	zoomed=true; queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
			for i in range(legend_regions.size()):
				if legend_regions[i].has_point(event.position):
					hidden_curves[i]=not hidden_curves.get(i,false); reset_view(); accept_event(); return
		if plot_area.has_point(event.position):
			if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				zoom_at(event.position,.8 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.25); accept_event(); return
			if event.pressed and event.button_index==MOUSE_BUTTON_LEFT and event.double_click:
				reset_view(); accept_event(); return
			if event.pressed and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_MIDDLE,MOUSE_BUTTON_RIGHT]:
				dragging=true; drag_position=event.position; accept_event(); return
		if not event.pressed and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_MIDDLE,MOUSE_BUTTON_RIGHT]: dragging=false
	if event is InputEventMouseMotion and dragging:
		if event.button_mask==0: dragging=false; return
		var delta: Vector2=event.position-drag_position
		view_bounds=Vector4(bounds.x-delta.x/plot_area.size.x*bounds.z,bounds.y+delta.y/plot_area.size.y*bounds.w,bounds.z,bounds.w)
		zoomed=true; drag_position=event.position; queue_redraw(); accept_event(); return
	if event is InputEventMouseMotion:
		if not plot_area.has_point(event.position):
			tooltip_text=Locale.t("Колесо: масштаб · перетягування: панорама · подвійний клік: скинути · легенда: видимість","Wheel: zoom · drag: pan · double-click: reset · legend: visibility")
			return
		var nearest: float=INF
		var tip: String=""
		if bounds.z<=0 or bounds.w<=0: return
		for k in range(curves.size()):
			if hidden_curves.get(k,false): continue
			var c: Dictionary=curves[k]
			for j in range(mini(c.x.size(),c.y.size())):
				if c.y[j]==null or c.x[j]==null: continue
				if not is_finite(float(c.x[j])) or not is_finite(float(c.y[j])): continue
				var point=Vector2(plot_area.position.x+(float(c.x[j])-bounds.x)/bounds.z*plot_area.size.x,plot_area.end.y-(val(float(c.y[j]))-bounds.y)/bounds.w*plot_area.size.y)
				if not plot_area.has_point(point): continue
				var dist: float=event.position.distance_squared_to(point)
				if dist<nearest:
					nearest=dist
					tip="%s\n%s: %s\n%s: %s"%[c.name,xlabel,num(float(c.x[j])),ylabel,num(float(c.y[j]))]
					if c.has("error") and j<c.error.size() and c.error[j]!=null: tip+=" ± "+num(float(c.error[j]))
		tooltip_text=tip if nearest<625.0 else ""

func _draw() -> void:
	var f=ThemeDB.fallback_font
	var columns: int=3 if size.x>=1000 else (2 if size.x>=530 else 1)
	var legend_rows: int=ceili(float(curves.size())/columns)
	var a=Rect2(Vector2(52,35),size-Vector2(65,78)) if compact else Rect2(Vector2(100,49),size-Vector2(128,103+maxi(1,legend_rows)*18))
	plot_area=a
	legend_regions=[]
	draw_rect(Rect2(Vector2.ZERO,size),Color("#121b25"))
	if not compact: draw_string(f,Vector2(12,20),caption,HORIZONTAL_ALIGNMENT_LEFT,size.x-20,17,Color("#edf4fc"))
	draw_string(f,Vector2(8,18 if compact else 39),Locale.t("Y · ","Y · ")+ylabel+(Locale.t("  [лог. шкала]","  [log scale]") if logarithmic else ""),HORIZONTAL_ALIGNMENT_LEFT,size.x-20,12 if compact else 13,Color("#9bb0cb"))
	if a.size.x<=0 or a.size.y<=0: return
	var xmin: float=INF; var xmax: float=-INF; var ymin: float=INF; var ymax: float=-INF
	for k in range(curves.size()):
		if hidden_curves.get(k,false): continue
		var c: Dictionary=curves[k]
		for j in range(mini(c.x.size(),c.y.size())):
			if c.y[j]==null or c.x[j]==null: continue
			if not is_finite(float(c.x[j])) or not is_finite(float(c.y[j])): continue
			xmin=minf(xmin,float(c.x[j])); xmax=maxf(xmax,float(c.x[j]))
			ymin=minf(ymin,val(float(c.y[j]))); ymax=maxf(ymax,val(float(c.y[j])))
			if c.has("error") and j<c.error.size() and c.error[j]!=null and not logarithmic:
				ymin=minf(ymin,float(c.y[j])-float(c.error[j])); ymax=maxf(ymax,float(c.y[j])+float(c.error[j]))
	if not is_finite(xmin):
		var notice: String=Locale.t("Немає даних для цього графіка","No data for this chart")
		draw_string(f,Vector2(a.position.x,a.get_center().y),notice,HORIZONTAL_ALIGNMENT_CENTER,a.size.x,14,Color("#9bb0cb"))
		bounds=Vector4.ZERO; full_bounds=Vector4.ZERO
		return
	if absf(xmax-xmin)<1e-10: xmin-=.5; xmax+=.5
	if absf(ymax-ymin)<1e-10: ymin-=.5; ymax+=.5
	var dx: float=xmax-xmin; var dy: float=ymax-ymin
	var positive_x: bool=xmin>=0
	var positive_y: bool=ymin>=0 and not logarithmic
	xmin-=dx*.025; xmax+=dx*.025; ymin-=dy*.06; ymax+=dy*.06
	if positive_x: xmin=maxf(0,xmin)
	if positive_y: ymin=maxf(0,ymin)
	dx=xmax-xmin; dy=ymax-ymin
	full_bounds=Vector4(xmin,ymin,dx,dy)
	if zoomed:
		xmin=view_bounds.x; ymin=view_bounds.y; dx=view_bounds.z; dy=view_bounds.w; xmax=xmin+dx; ymax=ymin+dy
	bounds=Vector4(xmin,ymin,dx,dy)
	for i in range(3 if compact else 5):
		var u: float=float(i)/(2.0 if compact else 4.0)
		var py: float=a.position.y+u*a.size.y; var px: float=a.position.x+u*a.size.x
		draw_line(Vector2(a.position.x,py),Vector2(a.end.x,py),Color("#344252"))
		draw_line(Vector2(px,a.position.y),Vector2(px,a.end.y),Color("#344252"))
		var yv: float=ymax-u*dy
		draw_string(f,Vector2(8,py+5),num(pow(10.0,yv) if logarithmic else yv),HORIZONTAL_ALIGNMENT_LEFT,43 if compact else 80,10 if compact else 13,Color("#aebccd"))
		draw_string(f,Vector2(px-28,a.end.y+18),num(xmin+u*dx),HORIZONTAL_ALIGNMENT_CENTER,56,10 if compact else 12,Color("#aebccd"))
	draw_string(f,Vector2(a.position.x,a.end.y+36),Locale.t("X · ","X · ")+xlabel,HORIZONTAL_ALIGNMENT_LEFT,a.size.x,13,Color("#aebccd"))
	for k in range(curves.size()):
		var c: Dictionary=curves[k]
		var color: Color=PAL[int(c.get("color",k))%PAL.size()]
		var lx: float=12+float(k%columns)*(size.x-24)/columns
		var ly: float=a.end.y+53+float(floori(float(k)/columns))*19.0
		legend_regions.append(Rect2(lx,ly-15,(size.x-24)/columns,19) if not compact else Rect2())
		var muted: bool=hidden_curves.get(k,false)
		if not compact and muted:
			draw_rect(Rect2(lx,ly-12,10,10),Color("#475569"),false,1.0)
		elif not compact:
			draw_rect(Rect2(lx,ly-12,10,10),color)
		if not compact: draw_string(f,Vector2(lx+16,ly),str(c.name),HORIZONTAL_ALIGNMENT_LEFT,(size.x-24)/columns-20,12,color if not muted else Color("#64748b"))
		if muted: continue
		var points=PackedVector2Array()
		for j in range(mini(c.x.size(),c.y.size())):
			if c.y[j]==null or c.x[j]==null or not is_finite(float(c.x[j])) or not is_finite(float(c.y[j])):
				if not c.get("points",false):
					if points.size()>1: stroke_curve(points,color,int(c.get("color",k)))
					elif points.size()==1 and a.has_point(points[0]): draw_circle(points[0],3.0,color)
				points.clear()
				continue
			var p=Vector2(a.position.x+(float(c.x[j])-xmin)/dx*a.size.x,a.end.y-(val(float(c.y[j]))-ymin)/dy*a.size.y)
			points.append(p)
			if c.has("error") and j<c.error.size() and c.error[j]!=null and not logarithmic:
				var half: float=float(c.error[j])/dy*a.size.y
				var cap: float=4.0
				var upper: Vector2=p-Vector2(0,half)
				var lower: Vector2=p+Vector2(0,half)
				var bar_color: Color=color
				if c.has("inside") and j<c.inside.size() and c.inside[j]==false: bar_color=Color("#ff778a")
				draw_clipped(upper,lower,bar_color,1.6)
				draw_clipped(upper-Vector2(cap,0),upper+Vector2(cap,0),bar_color,1.6)
				draw_clipped(lower-Vector2(cap,0),lower+Vector2(cap,0),bar_color,1.6)
			if c.get("points",false) and a.has_point(p):
				var point_color: Color=Color("#ff778a") if c.has("inside") and j<c.inside.size() and c.inside[j]==false else color
				draw_circle(p,2.4 if c.x.size()>100 else 3.5,point_color)
		if points.size()>1 and not c.get("points",false): stroke_curve(points,color,int(c.get("color",k)))
		if not c.get("points",false) and points.size()<15:
			for p in points:
				if a.has_point(p): draw_circle(p,3.0,color)

	if is_finite(cursor_x) and not logarithmic:
		var px: float=a.position.x+(cursor_x-xmin)/dx*a.size.x
		if px>=a.position.x and px<=a.end.x: draw_line(Vector2(px,a.position.y),Vector2(px,a.end.y),Color("#dce6f2"),1.0,true)

func clipped_segment(a: Vector2,b: Vector2) -> PackedVector2Array:
	var d: Vector2=b-a
	var lo: float=0.0; var hi: float=1.0
	for i in range(2):
		var lower: float=plot_area.position[i]; var upper: float=plot_area.end[i]
		if absf(d[i])<1e-12:
			if a[i]<lower or a[i]>upper: return PackedVector2Array()
		else:
			var u: float=(lower-a[i])/d[i]; var v: float=(upper-a[i])/d[i]
			lo=maxf(lo,minf(u,v)); hi=minf(hi,maxf(u,v))
			if lo>hi: return PackedVector2Array()
	return PackedVector2Array([a+d*lo,a+d*hi])

func draw_clipped(a: Vector2,b: Vector2,color: Color,width: float) -> void:
	var segment: PackedVector2Array=clipped_segment(a,b)
	if segment.size()==2: draw_line(segment[0],segment[1],color,width,true)

func stroke_curve(points: PackedVector2Array,color: Color,index: int) -> void:
	for i in range(points.size()-1):
		var segment: PackedVector2Array=clipped_segment(points[i],points[i+1])
		if segment.size()!=2: continue
		if index!=1: draw_line(segment[0],segment[1],color,2.1,true)
		else: draw_dashed_line(segment[0],segment[1],color,2.1,5.0,true,true)
