extends ColorRect

const V = preload("res://scripts/ui/visual_profile.gd")
var selectors := {}
const PANORAMA_FOV := 80.0
var values := {"gain":1.0,"deadzone":0.16,"fov":PANORAMA_FOV,"volume":0.68,"warning":0.68,"hd":false,"fullscreen":false,
	"seams":false,"hud_brightness":1.0,"style":0,"world":0,"mfd_brightness":1.0,"master":1.0,"ui":0.68,"coordinates":false,"guides":true}
var flight
var path: String
var resume: Button
var reset: Button

func configure(host, dir: String, testing: bool, hd: bool) -> void:
	flight = host
	path = dir.path_join("settings.cfg")
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color("070e17ed")
	visible = false
	var ini := ConfigFile.new()
	if not testing and ini.load(path)==OK:
		for key in values:
			var stored = ini.get_value("flight",key,values[key])
			if typeof(stored)==typeof(values[key]):
				values[key] = stored
		# Upgrade only the old factory presets. Subsequent choices, including 60°, persist.
		if not ini.has_section_key("flight","panorama") and values.fov in [60.0,63.0]:
			values.fov = PANORAMA_FOV
		if not ini.has_section_key("flight","style") and ini.get_value("flight","hud_night",false):
			values.style = 2
	if hd:
		values.hd = true
	var row := HBoxContainer.new()
	row.position = Vector2(44,45)
	row.add_theme_constant_override("separation",40)
	add_child(row)
	var guide := VBoxContainer.new()
	row.add_child(guide)
	_label(guide, "TERN    /    操縦早見表", 24)
	var help_text := """
1  バッテリー     2  発電機（2.6 秒待機）
3  主母線            4  冷却 AUTO      5  推進 ARM

W A S D    移動       Q E    旋回
Space / C    上昇・降下       矢印    ピッチ・ロール
G    脚       H    高度保持       T    姿勢保持
X    支援解除       M    警報確認
右短押し 見回し切替 ・ 右長押し MFD     F1 正面   F2 MFD   F3 機外
F4 HUD ページ    F12 撮影    V 照明   B HUD（プレビュー）

パッド    左スティック 移動 ／ 右 旋回・ピッチ
RB / LB    上下      左右キーで機器選択 → A
X    脚       Y    視点       B    支援解除
RT    射撃       LT    武器切替       F5    対機訓練

接地・停止後  5 → 3 → 2 → 1 で電源 OFF
橙の標柱の間を抜け、北の B パッドへ。""".replace("\r","")
	if host.get("mk2")==true:
		help_text=help_text.replace("G    脚       H    高度保持       T    姿勢保持","G 屈伸   自動着地緩衝   H 制動板   T 姿勢補助")
		help_text=help_text.replace("X    支援解除","X    姿勢補助ON").replace("B    支援解除","B    姿勢補助ON")
		help_text=help_text.replace("橙の標柱の間を抜け、北の B パッドへ。","Mk.II   Space で離陸。離すと滞空、C で着陸。横移動は微調整用。")
	_label(guide,help_text,16)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 285
	row.add_child(box)
	_label(box,"PAUSE    /    設定",24)
	for spec in [["gain","入力感度",0.5,1.5],["deadzone","デッドゾーン",0.05,0.4],["fov","全天周視野角",52,94],
		["master","総合音量",0.0,1.0],["ui","UI・情報音",0.0,1.0],["volume","機内・推進・機械音",0.0,1.0],["warning","警報音",0.0,1.0],["hud_brightness","HUD 輝度",V.MIN_LIGHT,V.MAX_LIGHT],["mfd_brightness","MFD 輝度",V.MIN_LIGHT,V.MAX_LIGHT]]:
		var label := _label(box,spec[1],16)
		var slider := HSlider.new()
		slider.min_value = spec[2]
		slider.max_value = spec[3]
		slider.step = 1.0 if spec[0]=="fov" else 0.01
		slider.value = values[spec[0]]
		values[spec[0]] = slider.value
		label.text = "%s     %.2f" % [spec[1],slider.value]
		slider.value_changed.connect(func(v):
			values[spec[0]] = v
			label.text = "%s     %.2f" % [spec[1],v])
		box.add_child(slider)
	box = VBoxContainer.new()
	box.custom_minimum_size.x = 250
	row.add_child(box)
	for name_key in ["world","style"]:
		_label(box,"LIGHTING   /   外界" if name_key=="world" else "HUD STYLE",17)
		var choice := OptionButton.new()
		for entry in V.STYLE:
			choice.add_item(entry)
		values[name_key] = clampi(values[name_key],0,2)
		choice.select(values[name_key])
		choice.item_selected.connect(func(index): values[name_key] = index)
		box.add_child(choice)
		selectors[name_key] = choice
	var toggles := {"hd":"1920 × 1080   /   60 fps","fullscreen":"全画面",
		"seams":"全天周モニターの分割線","coordinates":"座標ラベル E / N / Y","guides":"操作ガイド"}
	for key in toggles:
		var cb := CheckBox.new()
		cb.text = toggles[key]
		cb.button_pressed = values[key]
		selectors[key] = cb
		cb.toggled.connect(func(v): values[key] = v)
		box.add_child(cb)
	resume = _button(box,"再開・設定保存    Esc",close_menu)
	reset = _button(box,"冷間状態へリセット",_reset)
	_button(box,"試験を終了",func(): get_tree().quit())
	flight.apply_preferences()

func _label(parent: Control, text: String, px: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_constant_override("line_spacing",1)
	parent.add_child(label)
	return label

func _button(parent: Control, text: String, call: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(call)
	parent.add_child(b)
	return b

func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("mk_menu") or event.is_action_pressed("mk_cancel")):
		get_viewport().set_input_as_handled()
		close_menu()

func open_menu() -> void:
	for key in ["world","style"]:
		selectors[key].select(values[key])
	selectors.coordinates.set_pressed_no_signal(values.coordinates)
	visible = true
	flight.look(false)
	flight.ship.pilot.clear_input()
	get_tree().paused = true
	reset.text = "冷間状態へリセット"
	resume.grab_focus()

func save_settings() -> void:
	if not flight.test and not flight.preview_scene:
		var ini := ConfigFile.new()
		for key in values:
			ini.set_value("flight",key,values[key])
		ini.set_value("flight","panorama",true)
		ini.save(path)

func close_menu() -> void:
	save_settings()
	visible = false
	flight.apply_preferences()
	flight.sync_mouse_mode()
	get_tree().paused = false

func _reset() -> void:
	if reset.text == "もう一度押してリセット":
		close_menu()
		get_tree().reload_current_scene()
	else:
		reset.text = "もう一度押してリセット"
