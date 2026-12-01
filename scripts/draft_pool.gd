extends RefCounted
## Host-owned inventory. Equipped items and visible offers account for every unavailable copy.

const OPENING := ["s", "s", "w", "n"]
const REGULAR := ["w", "s", "u", "n"]
const STOCK := {"w": [8], "s": [8, 5, 3], "u": [3], "n": [16, 12, 8], "r": [4]}
const REFERENCE_PLAYERS := 8

var shops := {}
var stock := {}
var rng := RandomNumberGenerator.new()
var _carried := {}
var _next_first := {"shop": 0, "relic": 0}
var _order: Array = []
var _shelf: Array = REGULAR

func setup(peers: Array) -> void:
	rng.randomize()
	_order = peers.duplicate()
	_order.sort()
	for peer: int in _order:
		var shop := Draft.Shop.new()
		shop.gold = Draft.START_GOLD
		shops[peer] = shop
	for id: String in Draft.all_ids():
		var kind := Draft.kind(id)
		if not STOCK.has(kind) or id in [Draft.BONK, Draft.HOOK]:
			continue
		if kind == "n" and not Draft.is_trial_rune(id):
			continue
		var tier := Draft.skill_tier(id) if kind == "s" else (Draft.rune_tier(id) if kind == "n" else 0)
		stock[id] = ceili(float(STOCK[kind][tier] * peers.size()) / REFERENCE_PLAYERS)

func _rotated(peers: Array, phase: String) -> Array[int]:
	var ordered: Array[int] = []
	for i in _order.size():
		var peer: int = _order[(_next_first[phase] + i) % _order.size()]
		if peer in peers and shops.has(peer):
			ordered.append(peer)
	if not ordered.is_empty():
		_next_first[phase] = (_order.find(ordered.front()) + 1) % _order.size()
	return ordered

func counts() -> Dictionary:
	var out := {}
	for id: String in stock:
		out[id] = [stock[id], 0, 0] # available, reserved, equipped
	for shop: Draft.Shop in shops.values():
		for id: String in shop.build:
			if out.has(id):
				out[id][2] += int(shop.build[id])
		for id: String in shop.offers:
			if out.has(id):
				out[id][1] += 1
		for reward: Dictionary in shop.rewards:
			out[reward.id][1] += 1
	for row: Array in out.values():
		row[0] -= row[1] + row[2]
	return out

func _draw(kind: String, excluded: Array, different_role := "") -> String:
	var tickets: Array[String] = []
	var available := counts()
	for id: String in available:
		if Draft.kind(id) != kind or id in excluded:
			continue
		if different_role != "" and Draft.skill_role(id) == different_role:
			continue
		for copy in int(available[id][0]):
			tickets.append(id)
	return "" if tickets.is_empty() else tickets[rng.randi_range(0, tickets.size() - 1)]

func deal_shop(peers: Array, opening := false) -> void:
	_shelf = OPENING if opening else REGULAR
	var order := _rotated(peers, "shop")
	for peer: int in order:
		var shop: Draft.Shop = shops[peer]
		var carried: String = shop.locked.front() if not shop.locked.is_empty() else ""
		shop.offers.clear()
		shop.offers.resize(_shelf.size())
		var slot := _shelf.find(Draft.kind(carried))
		_carried[peer] = carried if slot >= 0 else ""
		if slot >= 0:
			shop.offers[slot] = carried
		else:
			shop.locked.clear()
	for i in _shelf.size():
		for peer: int in order:
			_deal_slot(shops[peer], i, opening)

func _deal_slot(shop: Draft.Shop, i: int, opening: bool) -> void:
	if shop.offers[i] != "":
		return
	var role := Draft.skill_role(shop.offers[0]) if opening and i == 1 and shop.offers[0] != "" else ""
	var id := _draw(_shelf[i], shop.offers, role)
	if id == "" and role != "":
		id = _draw(_shelf[i], shop.offers)
	shop.offers[i] = id

func deal_relics(peers: Array) -> void:
	var order := _rotated(peers, "relic")
	for i in 2:
		for peer: int in order:
			var shop: Draft.Shop = shops[peer]
			var excluded := shop.rewards.map(func(reward: Dictionary) -> String: return reward.id)
			var id := _draw("r", excluded)
			if id != "":
				shop.rewards.append({"id": id, "levels": 1})

func close_shop(peer: int) -> void:
	var shop: Draft.Shop = shops[peer]
	if _carried.get(peer, "") in shop.locked:
		shop.locked.clear()
	for i in shop.offers.size():
		if shop.offers[i] not in shop.locked:
			shop.offers[i] = ""

func reroll(peer: int, opening: bool) -> bool:
	var shop: Draft.Shop = shops[peer]
	if not shop.can_reroll():
		return false
	shop.gold -= Draft.REROLL_COST
	for i in shop.offers.size():
		if shop.offers[i] not in shop.locked:
			shop.offers[i] = ""
	for i in shop.offers.size():
		_deal_slot(shop, i, opening)
	return true

func lock_offer(peer: int, index: int) -> void:
	var shop: Draft.Shop = shops[peer]
	var id := shop.offers[index]
	if id in shop.locked:
		shop.locked.clear()
	elif id != "" and id != _carried.get(peer, ""):
		shop.locked.assign([id])

func claim(peer: int, index: int) -> bool:
	var shop: Draft.Shop = shops[peer]
	if index < 0 or index >= shop.rewards.size() or not Draft.can_take(shop.build, shop.rewards[index].id):
		return false
	return shop.take_reward(index)

func remove_departed(living: Array) -> bool:
	var changed := false
	for peer: int in shops.keys():
		if peer not in living:
			shops.erase(peer)
			_carried.erase(peer)
			changed = true
	return changed
