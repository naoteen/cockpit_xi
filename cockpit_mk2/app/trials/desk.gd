extends ColorRect
const Course = preload("res://trials/course.gd")
var hot := CheckBox.new()
var experimental := CheckBox.new()
var detail := CheckBox.new()
var choices := []
var switches := {}
var gain := SpinBox.new()
var descent := CheckBox.new()

var cone:=CheckBox.new()
var angle:=SpinBox.new()
var geometry:=OptionButton.new()
var adaptive:=CheckBox.new()
var mount_axis:=OptionButton.new()

func update_cone() -> void:
	cone.disabled=not (experimental.button_pressed and switches.legs.button_pressed)
	var inactive:=cone.disabled or not cone.button_pressed
	angle.editable=not inactive
	geometry.disabled=inactive
	mount_axis.disabled=inactive
	adaptive.disabled=inactive

func available(on: bool) -> void:
	for button in switches.values(): button.disabled = not on
	update_cone()

func add_switch(row, id: String, title: String) -> void:
	var button := CheckBox.new()
	switches[id] = button
	button.text = title
	row.add_child(button)

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	center.add_child(box)
	box.add_theme_constant_override("separation",4)
	line(box,"T E R N    /    Mk.2      +      COASTAL  TEST  RANGE",16,Color("75ded5"))
	line(box,"試験ミッション",28)
	for spec in [Course.FLIGHT,Course.MOBILITY,Course.ALIGNMENT,Course.ENCOUNTER]:
		var button := Button.new()
		box.add_child(button)
		button.text = "    %s      /      %-12s      ·      %s" % [spec.id,spec.name,spec.machine]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(850,41)
		button.add_theme_font_size_override("font_size",21)
		line(box,"    "+spec.brief,17)
		choices.append(button)
		button.pressed.connect(start.bind(spec))
	hot.text = "HOT   /   推進準備済みで開始     （OFF で冷間始動）"
	hot.button_pressed = true
	detail.text = "詳細記録   /   物理 tick ごとに保存     （通常は 2 Hz ＋ イベント）"
	descent.text = "01    高度連動降下    1.5 – 6 m/s     （OFF で従来の 2.1 m/s）"
	descent.button_pressed = true
	box.add_child(descent)
	var row := HBoxContainer.new()
	box.add_child(row)
	experimental.text = "02 / 03    実験機 EXP    （OFF で基準機 REF）"
	row.add_child(experimental)
	line(row,"        MS 操縦ゲイン  ",16)
	gain.min_value = 0.5
	gain.max_value = 1.5
	gain.step = 0.1
	gain.value = 1.0
	row.add_child(gain)
	var parts := HBoxContainer.new()
	box.add_child(parts)
	var labels := preload("res://scripts/physics/articulation.gd").LABELS
	for key in labels: add_switch(parts,key,labels[key])
	# M3 vectoring and the fixed M4 main axis are mutually exclusive.
	switches.legs.toggled.connect(func(on):
		if on: switches.vector.button_pressed=false)
	switches.vector.toggled.connect(func(on):
		if on: switches.legs.button_pressed=false)
	line(parts,"    全項目 OFF で M2.4",15,Color("75ded5"))
	var experiment:=HBoxContainer.new()
	box.add_child(experiment)
	cone.text="円錐 FCS  半頂角"
	experiment.add_child(cone)
	angle.max_value=60
	angle.value=30
	angle.suffix="°"
	experiment.add_child(angle)
	for title in ["A0  固定","A1  膝のみ","A2  軸のみ","A3  膝＋軸"]: geometry.add_item(title)
	geometry.select(3)
	experiment.add_child(geometry)
	adaptive.text="要求レンチで脚制御"
	adaptive.button_pressed=true
	experiment.add_child(adaptive)
	for title in ["M4.7","M4.8 下腿軸","M4.8 大腿軸"]: mount_axis.add_item(title)
	experiment.add_child(mount_axis)
	for button in [cone,switches.legs]:
		button.toggled.connect(func(_on): update_cone())
	experimental.toggled.connect(available)
	available(false)
	box.add_child(hot)
	box.add_child(detail)
	line(box,"Esc / START  で設定・中断・再試行      |      記録   "+ProjectSettings.globalize_path("user://trials"),14,Color("b2bdd8"))
	if "--vr" in OS.get_cmdline_user_args():
		var xr := XRServer.find_interface("OpenXR")
		var ready := xr!=null and xr.is_initialized()
		get_tree().set_meta("vr_ready",ready)
		line(box,"VR0   /   OpenXR  ·  Home で視点を校正" if ready else "OpenXR 未接続   /   通常画面で起動します",16,Color("efb87e"))
	var exit := Button.new()
	box.add_child(exit)
	exit.text = "終了"
	exit.pressed.connect(get_tree().quit)
	choices[0].grab_focus()

func line(parent, value: String, px: int, tint:=Color("e6edff")) -> void:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size",px)
	label.modulate = tint
	parent.add_child(label)

func start(spec: Dictionary) -> void:
	var features := {}
	if spec.scene=="heavy":
		for key in switches:
			if switches[key].button_pressed: features[key] = true
	if features.has("legs") and cone.button_pressed:
		features.merge({"cone_deg":angle.value,"ablation":geometry.selected,"adaptive":adaptive.button_pressed})
		if mount_axis.selected>0:
			features.merge({"m48":5,"thigh":mount_axis.selected==2})
	if spec.id=="TRIAL-04": features={"legs":true}
	get_tree().set_meta("trial",{"spec":spec,"features":features,"gain":gain.value,"descent":descent.button_pressed,"experimental":spec.scene=="heavy" and (experimental.button_pressed or spec.id=="TRIAL-04"),"hot":hot.button_pressed,"detail":detail.button_pressed})
	get_tree().change_scene_to_file("res://scenes/"+spec.scene+".tscn")
