extends "res://tests/sfs_penetration.gd"

# Replay the frozen fixture unchanged on a freshly assembled R1 body.
func run() -> void:
	node_added.connect(func(n):
		if n is HeavyBody:
			n.ready.connect(install.bind(n),CONNECT_ONE_SHOT))
	await super.run()

func install(body) -> void:
	var rig = preload("res://scripts/physics/articulation.gd")
	if rig.test_features().is_empty(): preload("res://scripts/physics/nozzle_bank.gd").install(body)
	else: rig.install(body,rig.test_features())

const HeavyBody = preload("res://scripts/physics/heavy.gd")
