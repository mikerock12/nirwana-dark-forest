extends SceneTree

var checks := 0
var failures: Array[String] = []


func _init() -> void:
	_test_lives()
	_test_score()
	_test_inventory()
	_test_clock()
	_test_session()
	_test_persistence()
	print("DOMAIN_QA checks=%d failures=%d" % [checks, failures.size()])
	for failure in failures:
		printerr("FAIL ", failure)
	quit(0 if failures.is_empty() else 1)


func check(condition: bool, name: String) -> void:
	checks += 1
	if not condition:
		failures.append(name)


func _test_lives() -> void:
	var p := PlayerState.new("a")
	check(p.hp == 100 and p.lives == 3, "initial hp/lives")
	p.invulnerable_left = 3
	check(not p.damage(100, "test"), "spawn protection")
	p.cancel_spawn_protection()
	check(p.damage(30, "bite") and p.hp == 70, "damage")
	p.heal(20, 10)
	check(p.hp == 90 and p.lives == 3, "heal does not add life")
	p.die("one")
	check(p.lives == 2 and p.state == "respawning", "first death")
	check(not p.damage(100, "respawn hit"), "no damage while respawning")
	p.tick(5.0)
	check(p.state == "alive" and p.hp == 100 and p.invulnerable_left > 0, "first respawn")
	p.cancel_spawn_protection()
	p.die("two")
	p.tick(5.0)
	p.cancel_spawn_protection()
	p.die("three")
	check(p.lives == 0 and p.state == "eliminated", "third death eliminates")
	check(not p.respawn() and not p.damage(1, "late"), "eliminated cannot act")


func _test_score() -> void:
	var s := ScoreService.new()
	s.register_player("a")
	s.register_player("b")
	s.tick(10.9, true)
	s.tick(4.0, false)
	check(s.team_score() == 10, "active time only once")
	s.register_damage("e1", "a", 60, s.active_seconds)
	s.register_damage("e1", "b", 40, s.active_seconds)
	check(s.register_monster_death("e1", 100, 100), "first kill")
	check(not s.register_monster_death("e1", 100, 100), "duplicate kill rejected")
	check(s.team_score() == 110 and s.statistics["a"]["kills"] == 1, "killer and score")
	check(s.statistics["b"]["assists"] == 1 and s.monster_points == 100, "assist not duplicated")
	s.register_damage("e2", "b", 20, s.active_seconds)
	s.register_monster_death("e2", 350, 100, true)
	check(s.monster_points == 100, "low environment contribution no points")
	s.register_damage("e3", "b", 30, s.active_seconds)
	s.register_monster_death("e3", 350, 100, true)
	check(s.monster_points == 450 and s.statistics["b"]["kills"] == 1, "valid environment contribution")


func _inventory() -> InventoryModel:
	return InventoryModel.new()


func _test_inventory() -> void:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))
	var inv := _inventory()
	var leftover := inv.add_item("ammo_9mm", 75, catalog)
	print("QA_INVENTORY leftover=", leftover, " slots=", inv.slots)
	check(leftover == 0, "stack limit")
	check(inv.count_item("ammo_9mm") == 75, "count stacked")
	check(inv.remove_item("ammo_9mm", 25) and inv.count_item("ammo_9mm") == 50, "remove stack")
	check(not inv.remove_item("ammo_9mm", 100), "overspend rejected")
	check(inv.add_item("knife", 1, catalog) == 0, "basic weapon")
	inv.add_item("raw_meat", 1, catalog)
	inv.add_item("wood", 1, catalog)
	check(not inv.cook_meat(catalog, false), "cook needs fire")
	check(inv.cook_meat(catalog, true) and inv.count_item("cooked_meat") == 1, "cook transforms")
	var effect := inv.consume("cooked_meat", catalog)
	check(effect.get("hp", 0) == 25 and inv.count_item("cooked_meat") == 0, "consume effect")
	inv.add_item("water", 5, catalog)
	var dropped := inv.split("water", 2)
	check(dropped.get("count", 0) == 2 and inv.count_item("water") == 3, "split stack")
	var saved := inv.serialize()
	var restored := _inventory()
	check(restored.restore(saved, catalog) and restored.count_item("water") == 3, "inventory roundtrip")
	check(not restored.restore({"slots": [{"id": "invalid", "count": 1}]}, catalog), "invalid item rejected")


func _test_clock() -> void:
	var rules := MatchRules.validated({"day_minutes": 24, "season": "spring", "ranked": false})
	var c := WorldClock.new()
	c.configure(42, rules)
	check(c.day_minutes == 24, "day duration")
	c.tick(720)
	print("QA_CLOCK hours=", c.hours, " day=", c.day_index, " minutes=", c.day_minutes)
	check(c.hours >= 5.99 and c.hours < 6.01 and c.day_index == 1, "half day crosses midnight")
	c.tick(720)
	check(c.day_index == 1 and c.moon_phase == 5, "day and moon advance")
	for i in 7:
		c.tick(1440)
	check(c.day_index == 8 and c.moon_phase == 4, "eight moon phases")
	check(c.season == "summer", "season transition")
	check(c.force_weather_for_qa("snow"), "QA weather")
	c.tick(40)
	check(c.weather_transition > 0, "weather transitions")
	var restored := WorldClock.new()
	restored.configure(42, rules)
	restored.restore(c.snapshot())
	check(restored.weather == "snow" and restored.day_index == c.day_index, "clock snapshot")
	var ranked := WorldClock.new()
	ranked.configure(42, MatchRules.defaults())
	check(not ranked.force_weather_for_qa("snow"), "ranked rejects QA")


func _session(players: Array) -> GameSession:
	var s := GameSession.new()
	s.begin(1234, {"mode": "coop" if players.size() == 2 else "solo", "ranked": false}, players)
	return s


func _test_session() -> void:
	var s := _session([{"id": "a"}, {"id": "b", "character": "female"}])
	var finishes: Array = []
	s.finished.connect(func(result: Dictionary): finishes.append(result))
	var item := s.spawn_item("medkit", 1)
	check(s.collect_item(item, "a"), "first collect")
	check(not s.collect_item(item, "b"), "concurrent collect atomic")
	check(s.players["a"].inventory.count_item("medkit") == 1 and s.players["b"].inventory.count_item("medkit") == 0, "only one owner")
	for death_index in 3:
		for id in ["a", "b"]:
			s.players[id].invulnerable_left = 0
			s.apply_damage(id, 100, "death-%d" % death_index)
		if death_index < 2:
			s.tick(5.0)
	check(s.ended and finishes.size() == 1, "simultaneous elimination finishes once")
	check(not s.finish("again") and finishes.size() == 1, "result idempotent")
	check(s.summary["team_score"] >= 0 and s.summary["status"] == "finished", "summary")
	check(s.items.size() > 0, "death backpacks")
	check(not s.attack("a", "knife").has("damage"), "dead cannot attack")

	var combat := _session([{"id": "a"}])
	combat.give_item("a", "pistol", 1)
	combat.give_item("a", "ammo_9mm", 12)
	combat.players["a"].inventory.magazines["pistol"] = 0
	check(combat.attack("a", "pistol").is_empty(), "empty magazine")
	check(combat.begin_reload("a", "pistol"), "reload starts")
	combat.tick(1.7)
	check(combat.players["a"].inventory.magazines["pistol"] == 12, "reload fills")
	check(combat.players["a"].inventory.count_item("ammo_9mm") == 0, "reload consumes stock")
	var shot := combat.attack("a", "pistol")
	check(shot.get("damage", 0) == 30 and combat.players["a"].inventory.magazines["pistol"] == 11, "shot consumes one")
	check(combat.attack("a", "pistol").is_empty(), "fire cooldown")
	check(combat.players["a"].lives == 3, "combat no extra lives")
	check(combat.consume_item("a", "bandage"), "bandage consumed")


func _test_persistence() -> void:
	var path := "user://ndf_domain_test.json"
	check(JsonFile.write(path, {"value": 42}) == OK, "atomic write")
	check(JsonFile.read(path, {}).get("value") == 42, "atomic read")
	check(JsonFile.write(path, {"value": 84}) == OK, "backup write")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	check(JsonFile.read(path, {}).get("value") == 42, "corruption recovered")
	var history := HistoryStore.new()
	history.path = "user://ndf_history_test.json"
	history.records = []
	var summary := {"match_id": "one", "status": "finished", "integrity": "abc", "ranked": true, "mode": "solo", "difficulty": "normal", "team_score": 100}
	check(history.append_result(summary), "history insert")
	check(not history.append_result(summary) and history.records.size() == 1, "history match id idempotent")
	check(history.best("solo", "normal") == 100 and history.best("coop") == 0, "record filters")
	for p in [path, path + ".bak", path + ".tmp", history.path, history.path + ".bak", history.path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	history.free()
	var settings := SettingsStore.new()
	check(settings.defaults().get("show_fps") == false, "FPS overlay is opt-in")
	var restored := settings._sanitized({"show_fps": true})
	check(bool(restored["show_fps"]), "FPS overlay preference persists")
	settings.free()
