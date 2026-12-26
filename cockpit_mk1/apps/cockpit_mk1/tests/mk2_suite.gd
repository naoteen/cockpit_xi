extends SceneTree
const Machine = preload("res://scripts/machines/assembly.gd")
var errors := 0

func check(ok: bool, label: String, actual = "") -> void:
	print("PASS " if ok else "FAIL ",label," ",actual)
	if not ok:
		errors += 1

func finish() -> void:
	print("MK2 FAILURES ",errors)
	quit(int(errors!=0))

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	finish()
