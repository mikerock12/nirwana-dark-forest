class_name InventoryModel
extends RefCounted

const SLOT_COUNT := 8
var slots: Array[Dictionary] = []
var magazines: Dictionary = {}


func _init() -> void:
	clear()


func clear() -> void:
	slots.clear()
	for i in SLOT_COUNT:
		slots.append({})
	magazines.clear()


func add_item(item_id: String, count: int, catalog: Dictionary) -> int:
	if not catalog.has(item_id) or count <= 0:
		return count
	var remaining := count
	var stack := maxi(1, int(catalog[item_id].get("stack", 1)))
	for slot in slots:
		if slot.get("id", "") == item_id and int(slot.get("count", 0)) < stack:
			var moved := mini(remaining, stack - int(slot["count"]))
			slot["count"] = int(slot["count"]) + moved
			remaining -= moved
			if remaining == 0:
				return 0
	for slot in slots:
		if slot.is_empty():
			var moved := mini(remaining, stack)
			slot["id"] = item_id
			slot["count"] = moved
			remaining -= moved
			if remaining == 0:
				return 0
	return remaining


func count_item(item_id: String) -> int:
	var total := 0
	for slot in slots:
		if slot.get("id", "") == item_id:
			total += int(slot.get("count", 0))
	return total


func remove_item(item_id: String, count: int) -> bool:
	if count <= 0 or count_item(item_id) < count:
		return false
	var remaining := count
	for i in range(slots.size() - 1, -1, -1):
		if slots[i].get("id", "") != item_id:
			continue
		var taken := mini(remaining, int(slots[i]["count"]))
		slots[i]["count"] = int(slots[i]["count"]) - taken
		remaining -= taken
		if int(slots[i]["count"]) == 0:
			slots[i] = {}
		if remaining == 0:
			return true
	return true


func consume(item_id: String, catalog: Dictionary) -> Dictionary:
	if not catalog.has(item_id) or count_item(item_id) < 1:
		return {}
	var item: Dictionary = catalog[item_id]
	if item.get("type") != "consumable":
		return {}
	remove_item(item_id, 1)
	return {"hp": float(item.get("hp", 0)), "hunger": float(item.get("hunger", 0))}


func cook_meat(catalog: Dictionary, near_fire: bool) -> bool:
	if not near_fire or not catalog.has("raw_meat") or count_item("raw_meat") < 1 or count_item("wood") < 1:
		return false
	remove_item("raw_meat", 1)
	remove_item("wood", 1)
	return add_item("cooked_meat", 1, catalog) == 0


func drop(item_id: String, count: int) -> Dictionary:
	if count <= 0 or count_item(item_id) < count:
		return {}
	remove_item(item_id, count)
	return {"item_id": item_id, "count": count}


func split(item_id: String, count: int) -> Dictionary:
	if count <= 0 or count >= count_item(item_id):
		return {}
	return drop(item_id, count)


func serialize() -> Dictionary:
	return {"slots": slots.duplicate(true), "magazines": magazines.duplicate(true)}


func restore(data: Dictionary, catalog: Dictionary) -> bool:
	if not data.has("slots") or not data["slots"] is Array or data["slots"].size() != SLOT_COUNT:
		return false
	var candidate := InventoryModel.new()
	for raw in data["slots"]:
		if raw.is_empty():
			candidate.slots[candidate.slots.find(raw)] = {}
			continue
		if not raw is Dictionary or not catalog.has(str(raw.get("id", ""))):
			return false
		var item_id := str(raw["id"])
		var count := int(raw.get("count", 0))
		if count < 1 or count > int(catalog[item_id].get("stack", 1)):
			return false
		var index: int = data["slots"].find(raw)
		candidate.slots[index] = {"id": item_id, "count": count}
	var mags: Variant = data.get("magazines", {})
	if not mags is Dictionary:
		return false
	for weapon in mags:
		if not is_finite(float(mags[weapon])) or int(mags[weapon]) < 0 or int(mags[weapon]) > 100:
			return false
	candidate.magazines = mags.duplicate(true)
	slots = candidate.slots
	magazines = candidate.magazines
	return true
