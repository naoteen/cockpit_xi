extends RefCounted

const WARMUP_US := 5_000_000
var target := ""
var seconds := 20
var start := 0
var last := 0
var frames := PackedFloat64Array()

func configure(args: PackedStringArray) -> void:
	for arg in args:
		if arg.begins_with("--measure-output="):
			target = arg.trim_prefix("--measure-output=")
		elif arg.begins_with("--measure-seconds="):
			seconds = clampi(arg.trim_prefix("--measure-seconds=").to_int(),5,180)

func active() -> bool:
	return target != ""

func update(view: Viewport, art: String, preset: String) -> int:
	var now := Time.get_ticks_usec()
	if start == 0:
		start = now
	if now-start >= WARMUP_US and last >= start+WARMUP_US:
		frames.append((now-last)/1000.0)
	last = now
	if now-start < (seconds*1_000_000+WARMUP_US):
		return 0
	if frames.is_empty():
		push_error("No frame samples collected.")
		return -1
	var elapsed := 0.0
	for sample in frames:
		elapsed += sample
	frames.sort()
	var file := FileAccess.open(target,FileAccess.WRITE)
	if file == null:
		push_error("Cannot write visual measurement: "+target)
		return -1
	var resolution := view.get_visible_rect().size
	var window_size := DisplayServer.window_get_size()
	file.store_string(JSON.stringify({
		"art":art,"preset":preset,"renderer":"gl_compatibility","pid":OS.get_process_id(),
		"viewport":[resolution.x,resolution.y],"window":[window_size.x,window_size.y],
		"vsync_mode":DisplayServer.window_get_vsync_mode(),"fps_cap":Engine.max_fps,
		"gpu":RenderingServer.get_video_adapter_name(),"godot":Engine.get_version_info().string,
		"draw_calls_last":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"frames":frames.size(),"fps":frames.size()*1000.0/elapsed,
		"sample_s":elapsed/1000.0,"frame_ms":{"p50":percentile(0.5),"p95":percentile(0.95),
			"p99":percentile(0.99),"max":frames[-1]}}, "  "))
	file.close()
	return 1

func percentile(p: float) -> float:
	return frames[clampi(ceili(p*frames.size())-1,0,frames.size()-1)]
