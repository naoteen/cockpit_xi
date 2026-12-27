extends Control

# All geometry is in the MFD's own pixel coordinates.
const LENS := Color("161633")
const VIOLET := Color("8884bd")
const ETCH := Color("45446e")
const ROSE := Color("db97ab")
const LILAC := Color("b7b4e1")
const DARK := Color("0c0b1e")

func facet(rect: Rect2, bevel: float, fill: Color, rim: Color, width := 2.0) -> void:
	var a := rect.position
	var b := rect.end
	var x := Vector2(minf(bevel,rect.size.x*0.45),0)
	var y := Vector2(0,minf(bevel,rect.size.y*0.45))
	var tr := Vector2(b.x,a.y)
	var bl := Vector2(a.x,b.y)
	var points := PackedVector2Array([a+x,tr-x,tr+y,b-y,b-x,bl+x,bl-y,a+y])
	if fill.a>0:
		draw_colored_polygon(points,fill)
	points.append(points[0])
	draw_polyline(points,rim,width,true)

func faceplate() -> void:
	var corners := PackedVector2Array([Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)])
	draw_polygon(corners,PackedColorArray([Color("26254d"),Color("202043"),DARK,Color("17162b")]))
	var bounds := Rect2(Vector2.ZERO,size)
	facet(bounds.grow(-5),24,DARK,VIOLET,2.5)
	facet(bounds.grow(-10),22,Color("191835"),ETCH)
	facet(Rect2(18,129,size.x-36,size.y-232),24,LENS,ETCH)
	for side in [-1,1]:
		var x: float = size.x*0.5+side*(size.x*0.5-17)
		for y in [154.0,size.y-128]:
			for n in 4:
				var start := Vector2(x,y+(n*9 if y<200 else -n*9))
				draw_line(start,start+Vector2(-side*8,4),VIOLET,2,true)
		for n in 5:
			var start := Vector2(size.x*0.5+side*(12+n*9),size.y-22)
			draw_line(start,start+Vector2(side*7,8),ROSE if n==0 else VIOLET,3,true)
	var tint := Color("665fc4",0.065)
	draw_colored_polygon(PackedVector2Array([Vector2(11,36),Vector2(37,11),Vector2(size.x-38,11),Vector2(11,size.y*0.63)]),tint)

func iris(center: Vector2, r: float, fraction: float, ink: Color) -> void:
	var start := PI*0.73
	var sweep := PI*1.54
	var stop := start+sweep*clampf(fraction,0.0,1.0)
	draw_circle(center,r+9,DARK)
	draw_circle(center,r+6,ETCH,false,3,true)
	draw_circle(center,r-6,LENS)
	draw_circle(center,r*0.63,Color("242141"))
	draw_arc(center,r*0.95,start,start+sweep,90,Color("514366"),r*0.13,true)
	draw_arc(center,r*0.95,start,stop,90,Color(ink,0.52),r*0.12,true)
	draw_arc(center,r*0.87,start,stop,90,ink,2.5,true)
	draw_arc(center,r*0.69,start,start+sweep,80,VIOLET,2,true)
	for n in 51:
		var angle := start+sweep*n/50.0
		var axis := Vector2.from_angle(angle)
		var major := n%5==0
		draw_line(center+axis*r*0.82,center+axis*r*(0.70 if major else 0.775),LILAC if major else VIOLET,3 if major else 1.6,true)
		draw_line(center+axis*r*0.91,center+axis*r*1.01,DARK,1.25,true)
	var pointer := Vector2.from_angle(stop)
	var side := pointer.orthogonal()*r*0.068
	var foot := center+pointer*(r+6)
	draw_colored_polygon(PackedVector2Array([foot+side,foot-side,center+pointer*r*0.82]),ink)
	for sign_x in [-1,1]:
		var base := center+Vector2(sign_x*r*0.14,r*0.88)
		draw_line(base,base+Vector2(sign_x*0.34*r,0),VIOLET,3,true)
		draw_line(base,base+Vector2(-sign_x*0.10*r,r*0.11),LILAC,3,true)

func gyro(center: Vector2, r: float, pitch: float, roll: float, valid: bool) -> void:
	draw_circle(center,r+14,DARK)
	draw_circle(center,r+11,ETCH,false,4,true)
	draw_circle(center,r-16,Color("242145"))
	for n in 6:
		var theta := n*PI/3.0
		draw_arc(center,r+3,theta-0.45,theta+0.45,24,VIOLET,4,true)
		draw_arc(center,r-10,theta-0.46,theta+0.46,24,Color("6c587a"),13,true)
	for n in 72:
		var ray := Vector2.from_angle(TAU*n/72.0)
		draw_line(center+ray*(r-22),center+ray*(r-(39 if n%6==0 else 30)),LILAC if n%6==0 else VIOLET,2.3,true)
	if not valid:
		return
	# Positive ship Z rotation tilts the outside horizon clockwise in canvas space.
	draw_set_transform(center,roll)
	draw_arc(Vector2.ZERO,r-10,-PI*0.7,-PI*0.3,40,ROSE,11,true)
	draw_colored_polygon(PackedVector2Array([Vector2(-10,-r+18),Vector2(10,-r+18),Vector2(0,-r+37)]),LILAC)
	for deg in range(-90,91,5):
		var y := (pitch-deg)*4.6
		if absf(y)>102:
			continue
		var w := 101 if deg==0 else (53 if deg%10==0 else 33)
		for side in [-1,1]:
			draw_line(Vector2(15*side,y),Vector2(w*side,y),LILAC if deg==0 else VIOLET,4 if deg==0 else 2,true)
	draw_set_transform(Vector2.ZERO)
	for side in [-1,1]:
		draw_polyline(PackedVector2Array([center+Vector2(87*side,0),center+Vector2(33*side,0),center+Vector2(0,19)]),Color("ffbf94"),6,true)
		draw_line(center+Vector2(side*(r+2),0),center+Vector2(side*(r+22),0),ROSE,5,true)
	draw_circle(center,5,LILAC)
