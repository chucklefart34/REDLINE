class_name FreeRoamSession
extends DriveSession
## Cruise the port district at night. No timer, no rivals — but the car is still your car:
## crashes and abuse still cost condition, and mileage still adds wear.

var map: PortMap


func start_free_roam(b: VehicleBuild) -> void:
	setup_session(b)
	map = PortMap.new()
	add_child(map)
	spawn_player(map.spawn)
	hud.race_info = "FREE ROAM — Port District"


func pause_options() -> Array:
	return [["Resume", close_pause], ["Back to garage", func() -> void: finish_session({"free_roam": true})]]
