extends Control

# Presentation only. The collection decides which earned badges may replay.
const PROFILES:={
	"first_1":["cup","ffc749",1.0],
	"classic_10":["swing","62f5e1",.85],"classic_50":["swing","65caff",-1.0],"classic_100":["halo","ffd460",1.0],
	"rush_10":["bolt","ffba42",1.0],"rush_50":["launch","ff883e",1.0],"rush_100":["prism","ba82ff",1.0],
	"clean_1":["wave","21dbbc",1.0],"unassisted_1":["wave","68d5ff",-.82],
	"best_3":["stars","ff9751",.78],"best_5":["stars","ff763b",-.9],"best_10":["stars","ff56a5",1.0],
	"fast_1":["swing","5cdfff",1.12],"morning_1":["halo","ffc258",.82],"day_1":["halo","ffdd45",1.12],
	"night_1":["stars","ae95ff",-.85],"daily_best_1":["swing","50dffc",.65],
	"daily_best_3":["stars","3fe9ce",-.66],"daily_best_7":["stars","66aaff",.79],
	"daily_best_14":["stars","bb8eff",-.95],"daily_best_30":["halo","ffbd32",1.18]
}
var profile:Array
var texture:Texture2D
var earned:=false
var motion:Tween
var phase:=0.0

func setup(id:String,owned:bool) -> void:
	mouse_filter=MOUSE_FILTER_IGNORE
	profile=PROFILES[id]
	texture=load("res://ui/neon/assets/stickers/%s.png"%id)
	earned=owned
	stop()

func stop() -> void:
	if motion: motion.kill()
	motion=null
	set_phase(0.0)

func play() -> void:
	if not earned or not is_visible_in_tree(): return
	stop()
	motion=create_tween()
	motion.tween_method(set_phase,0.0,1.0,.84)
	motion.tween_callback(stop)

func set_phase(t:float) -> void:
	phase=t
	queue_redraw()

func sparkle(p:Vector2,r:float,ink:Color) -> void:
	var points:=PackedVector2Array()
	for j in 8:
		points.append(p+Vector2.from_angle(j*PI/4)*r*(.33 if j%2 else 1.0))
	draw_colored_polygon(points,ink)

func _draw() -> void:
	if not texture: return
	var r:=minf(size.x,size.y)*.431
	var c:=size*.5
	var kind:String=profile[0]
	var strength:float=profile[2]
	var t:=phase
	var pulse:=sin(PI*t)
	var gold:=Color("ce8612" if get_theme_color("bg","Flow").get_luminance()>.5 else "ffcf54")
	var color:=Color(profile[1])
	var angle:=0.0
	if kind=="swing": angle=sin(TAU*t)*pulse*.25*strength
	if kind=="launch": c.y-=r*.14*pulse
	if kind=="cup": r*=1+.11*pulse
	if earned:
		draw_arc(c,r*1.07,0,TAU,64,gold,maxf(2,r*.045),true)
		if kind=="halo" and t>0:
			for i in 4:
				draw_circle(c,r*(1.08+.04*i),Color(gold,.16*pulse*strength))
	draw_set_transform(c,angle)
	draw_texture_rect(texture,Rect2(-Vector2.ONE*r,Vector2.ONE*r*2),false,Color.WHITE if earned else Color(.88,.9,.95,.78))
	draw_set_transform(Vector2.ZERO)
	if not earned: return
	sparkle(c+Vector2(-.74,-.74)*r,.12*r,gold)
	if t<=0 or t>=1: return
	match kind:
		"cup","stars","halo":
			for i in 8:
				var point:=c+Vector2.from_angle(TAU*i/8+t*strength*.45)*r*(.84+.26*t)
				sparkle(point,r*.15*pulse*absf(strength),color if i%2 else gold)
		"swing","prism":
			var x:=(2*t-1)*.89
			var span:=sqrt(1-x*x)*r*.86
			var line:=c+Vector2.RIGHT*x*r
			draw_line(line+Vector2(.17,-1)*span,line-Vector2(.17,-1)*span,Color(Color.WHITE,.62*pulse),.14*r,true)
			if kind=="prism":
				draw_colored_polygon(PackedVector2Array([c,c+Vector2(.55,-.32)*r,c+Vector2(.26,.51)*r]),Color(color,.68*pulse))
				sparkle(line,.19*r*pulse,Color.WHITE)
		"wave":
			draw_arc(c,r*(.43+.68*t),0,TAU,64,Color(color,pulse),r*.07,true)
		"bolt":
			for sign_x in [-1,1]:
				var edge:=c+Vector2(sign_x*.74*r,0)
				var path:=PackedVector2Array()
				for i in 6:
					path.append(edge+Vector2((i%2-.5)*.24,(i-2.5)*.29)*r)
				draw_polyline(path,Color(color,pulse),r*.07,true)
		"launch":
			for i in [-1,0,1]:
				var p:=c+Vector2(.11*i,.31)*r
				draw_line(p,p+Vector2(0,.73-.23*abs(i))*r,Color(color,pulse),.07*r,true)
