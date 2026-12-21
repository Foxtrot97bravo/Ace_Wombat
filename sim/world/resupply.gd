## Supply trucks topping up the guns of their own side's vehicles
## (res://data/ground/resupply.json), as part of the world's step: a truck
## with stock and a vehicle short of its load, both stopped, their middles
## within reach of each other, hand over one shell every shell_every_s and
## rounds_per_s rounds a second, on the world's clock. Each truck serves the
## emptiest vehicle in its reach (by share of its load, the nearer of two
## alike, then the first), and no vehicle takes from two trucks at once. It
## goes until the vehicle is full or the truck is out.
##
## It changes only the trucks' stock and the vehicles' loads, both in their
## state, so replays and rewinds hand over the same.
extends RefCounted


## One tick's handing over in a world, by the resupply numbers.
static func step(world: RefCounted, numbers: Dictionary) -> void:
	if numbers.is_empty():
		return
	var shell_ticks: int = maxi(roundi(float(numbers.shell_every_s) * 120.0), 1)
	var shell_tick: bool = world.tick % shell_ticks == 0
	var round_tick: bool = world.tick % 120 == 0
	if not shell_tick and not round_tick:
		return
	var reach: float = float(numbers.reach_m)
	var still: float = float(numbers.stopped_m_s)
	# Only vehicles short of their load and stopped can take anything.
	var short: Array = []
	for k in world.vehicles.size():
		var vehicle: RefCounted = world.vehicles[k]
		if not vehicle.wrecked and vehicle.load_full > 0 and vehicle.ammo < vehicle.load_full \
				and absf(vehicle.speed) <= still and world.vehicle_sides[k] >= 0:
			short.append(k)
	if short.is_empty():
		return
	var served: Dictionary = {}
	for t in world.vehicles.size():
		var truck: RefCounted = world.vehicles[t]
		if truck.wrecked or absf(truck.speed) > still or (truck.stock_shells <= 0 and truck.stock_rounds <= 0):
			continue
		var side: int = world.vehicle_sides[t]
		if side < 0:
			continue
		var at: Vector3 = truck.centre()
		var best: int = -1
		var best_share: float = 2.0
		var best_d: float = INF
		for k in short:
			var vehicle: RefCounted = world.vehicles[k]
			if k == t or served.has(k) or world.vehicle_sides[k] != side or vehicle.ammo >= vehicle.load_full:
				continue
			if (vehicle.fires_shells and (not shell_tick or truck.stock_shells <= 0)) \
					or (not vehicle.fires_shells and (not round_tick or truck.stock_rounds <= 0)):
				continue
			var d: float = at.distance_to(vehicle.centre())
			if d > reach:
				continue
			var share: float = float(vehicle.ammo) / float(vehicle.load_full)
			if share < best_share or (share == best_share and d < best_d):
				best = k
				best_share = share
				best_d = d
		if best < 0:
			continue
		var client: RefCounted = world.vehicles[best]
		served[best] = true
		if client.fires_shells:
			client.ammo += 1
			truck.stock_shells -= 1
		else:
			var given: int = mini(mini(int(numbers.rounds_per_s), client.load_full - client.ammo), truck.stock_rounds)
			client.ammo += given
			truck.stock_rounds -= given
