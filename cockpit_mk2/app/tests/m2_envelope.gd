extends "res://tests/sfs_envelope.gd"

# Reuse every original assertion, changing only the body profile under test.
func pad_heavy() -> void:
	super.pad_heavy()
	preload("res://scripts/physics/nozzle_bank.gd").install(ship)
	ship.drive.bank.cutoff_test = true
