extends Control

const GRAPH=preload("res://scripts/InversePlot.gd")
var series: Array=[]
var colors: Array=[Color("#45d8c7"),Color("#ffbd6c"),Color("#a8a5ff"),Color("#ff77a1"),Color("#77aaff")]
var caption: String=""
var logarithmic: bool=false
var duration: float=1.0
var time_unit: String=Locale.t("с","s")
var x_start: float=0.0
var x_values: Array=[]
var axis_override: bool=false
var overlays: Array=[]
var series_names: Array=[]
var series_colors: Array=[]
var plot: Control
var cursor: float=0.0:
	set(value):
		cursor=value
		if is_instance_valid(plot):
			plot.cursor_x=lerpf(x_start,duration,cursor) if not logarithmic else NAN
			plot.queue_redraw()

func _ready() -> void:
	plot=GRAPH.new(); plot.compact=true
	add_child(plot); plot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	update_plot()

func configure(lines: Array,label: String,log_scale: bool=false) -> void:
	series=lines; caption=label; logarithmic=log_scale
	if is_instance_valid(plot): update_plot()

func update_plot() -> void:
	var curves: Array=[]
	for i in range(series.size()):
		var line: Array=series[i]; var xs: Array=[]
		for j in range(line.size()):
			if x_values.size()==line.size(): xs.append(x_values[j])
			elif logarithmic and not axis_override: xs.append(j+1)
			else: xs.append(lerpf(x_start,duration,float(j)/maxi(1,line.size()-1)))
		curves.append({"name":str(series_names[i]) if i<series_names.size() else ("PINN" if series.size()==1 else str(i+1)),"x":xs,"y":line,"color":int(series_colors[i]) if i<series_colors.size() else (0 if series.size()==1 else i)})
	curves.append_array(overlays)
	plot.configure(caption,Locale.t("Крок","Step") if logarithmic and not axis_override else time_unit,caption,curves,logarithmic)
	plot.cursor_x=lerpf(x_start,duration,cursor) if not logarithmic else NAN
	plot.queue_redraw()
