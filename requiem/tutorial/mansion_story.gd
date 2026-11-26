extends RefCounted

const ZONE := "mansion_ground"
const SPRITES := preload("res://tutorial/offering_sprites.tres")
const NOTE := preload("res://assets/art/items/item_note.png")
const KEY := preload("res://assets/art/items/item_key.png")
const PETALS := preload("res://assets/art/ritual/ritual_petals_a.png")
const BATTERY := preload("res://assets/art/items/item_battery.png")
const STONE := preload("res://assets/art/items/item_pebble_a.png")
const BEACON := preload("res://tutorial/hint_beacon.gd")
const Art := preload("res://tutorial/art.gd")
# The offering textures use the standard pickup beacon without separate glint sheets.
const GLINTS := {
	NOTE: preload("res://assets/art/items/item_note_glint.png"),
	BATTERY: preload("res://assets/art/items/item_battery_glint.png"),
	STONE: preload("res://assets/art/items/item_pebble_a_glint.png"),
}

const ALTARS := {
	"altar_1": {"item": "fountain_marigold", "words": "Inés, I leave you a marigold so your name is remembered."},
	"altar_4": {"item": "chapel_rosary", "words": "Inés, may someone hear you this time."},
	"altar_6": {"item": "study_letter", "words": "Inés, Eli locked that door and left with the key. It was never your fault."},
}

# Positions are local to the Hacienda scene.
const NOTES := {
	"fountain_dedication": [Vector2(1048, 1104), "the dedication", "For Inés. She always asked us to leave a marigold when the fountain ran dry."],
	"hearth_reminder": [Vector2(400, 758), "the kitchen note", "Inés always saved bread for me before she sat down to sew. She said her first dress was going straight to the market. — Rosa"],
	"chapel_note": [Vector2(1136, 352), "the chapel note", "Bring Inés's wooden rosary to the chapel altar and remember her hands at work."],
	"portrait_inscription": [Vector2(1472, 208), "the inscription", "Inés and her aunt Rosa, at the end of summer. Rosa wrote: You always had a place at my table."],
	"ancestors_letter": [Vector2(1664, 208), "Inés's letter", "Tía Rosa, when I finish this dress, I want to take it to the market myself. I marked the seams with my blue thread. — Inés"],
	"study_confession": [Vector2(1960, 1232), "Eli's account", "I locked Inés in as a game. I heard her asking me to open it. I left with the key. I told everyone the door shut on its own. — Eli"],
	"tapanco_note": [Vector2(576, 1120), "the sewing note", "The blue thread was her favorite. Say her name and tell the truth about the door. — Rosa"],
}

# Item names are also the pickup and placement prompt labels.
const ITEMS := {
	"fountain_marigold": ["marigold", "marigold", PETALS],
	"chapel_rosary": ["wooden rosary", "rosary", KEY],
	"study_letter": ["Eli's letter", "letter", NOTE],
	"spare_battery_chapel": ["spare battery", "", BATTERY],
	"spare_battery_dining": ["spare battery", "", BATTERY],
	"spare_stones_storage": ["stones", "", STONE],
	"spare_stones_ballroom": ["stones", "", STONE],
	"spare_stones_south_salon": ["stones", "", STONE],
}
const OFFERING_LABELS := {
	"fountain_marigold": "Marigold",
	"chapel_rosary": "Rosary",
	"study_letter": "Letter",
}
const OFFERING_SPOTS := [
	Vector2(256, 1552),
	Vector2(304, 1200),
	Vector2(2000, 950),
	Vector2(2064, 336),
	Vector2(1552, 272),
	Vector2(2016, 1552),
]
const CHESTS := {
	"chest_dining_key": "spare_battery_dining",
	"chest_storage": "spare_stones_storage",
	"chest_chapel": "spare_battery_chapel",
	"chest_ballroom": "spare_stones_ballroom",
	"chest_south_salon": "spare_stones_south_salon",
}
var game
var chest_displays: Dictionary = {}


func setup(owner_game: Node) -> void:
	game = owner_game
	for id: String in NOTES:
		var note: Array = NOTES[id]
		_add_prop(id, "Read " + note[1], note[0], NOTE)
	GameState.total_altars = ALTARS.size()
	_scatter_offerings()
	for chest_id: String in CHESTS:
		var chest := _node(chest_id)
		var display := _sprite(_texture(CHESTS[chest_id]))
		chest.add_child(display)
		display.global_position = chest.get_loot_origin() + Vector2(0, -9)
		display.z_index = 44
		var unlit := CanvasItemMaterial.new()
		unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		display.material = unlit
		_add_beacon(display)
		display.hide()
		chest_displays[chest_id] = display
	for id: String in ALTARS:
		var altar = _node(id)
		var display := _sprite(_texture(ALTARS[id]["item"]))
		altar.add_child(display)
		display.position = Vector2(24, -28)
		display.hide()
		altar.configure_offering(display, _can_place_offering.bind(id))
		if id == "altar_6" and altar.has_signal("lights_cut"):
			altar.lights_cut.connect(_on_study_altar_lights_cut)


func _scatter_offerings() -> void:
	var available := OFFERING_SPOTS.duplicate()
	available.shuffle()
	for altar: Dictionary in ALTARS.values():
		var id: String = altar["item"]
		_add_prop(id, "Take " + ITEMS[id][0], available.pop_back(), _texture(id))


func _node(id: String) -> Node2D:
	return game.world.interactables[id]["node"]


func _texture(id: String) -> Texture2D:
	var item: Array = ITEMS[id]
	if not String(item[1]).is_empty():
		var texture := SPRITES.get(item[1]) as Texture2D
		if texture != null:
			return texture
	return item[2]


## Chest loot and altar offerings: drawn at the same size as every pickup (Units.PICKUP_ART_SCALE).
func _sprite(texture: Texture2D) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2.ONE * Units.PICKUP_ART_SCALE
	return sprite


## Notes and loose offerings are ordinary pickups: same size, glint, star and focus outline.
func _add_prop(id: String, label: String, at: Vector2, texture: Texture2D) -> void:
	var prop := Art.new()
	prop.name = id
	prop.kind = "story_item"
	prop.item_texture = texture
	prop.item_glint = GLINTS.get(texture)
	game.world.zones[ZONE].get_node("Props").add_child(prop)
	prop.position = at
	game.world.interactables[id] = {"node": prop, "position": prop.global_position, "label": label}


func _add_beacon(sprite: Sprite2D) -> void:
	# The star keeps the size it has everywhere else, whatever the scale of the sprite it marks.
	var beacon := BEACON.new()
	beacon.scale = Vector2.ONE * Units.ART_SCALE / sprite.scale
	sprite.add_child(beacon)


func altar_name(id: String) -> String:
	return _node(id).altar_name


func offering_name(id: String) -> String:
	return ITEMS[ALTARS[id]["item"]][0]


func offering_status(id: String) -> String:
	var altar = _node(id)
	var item: String = ALTARS[id]["item"]
	if altar.is_completed: return "Prayer complete"
	if altar.offering_placed: return "Offering placed · hold E to pray"
	if game.collected.has(item): return "In your inventory · bring it here"
	return "Offering still missing"


func label(id: String) -> String:
	if CHESTS.has(id) and _node(id).is_open:
		return "Take " + ITEMS[CHESTS[id]][0]
	if ALTARS.has(id) and not _node(id).offering_placed:
		if _placement_blocker(id).is_empty():
			return "Place " + offering_name(id)
		return "Inspect the " + altar_name(id).to_lower()
	return ""


func interact(id: String) -> bool:
	if NOTES.has(id):
		game.say(NOTES[id][2], 12.0)
		return true
	if ITEMS.has(id):
		_take_item(id)
		_node(id).hide()
		return true
	if CHESTS.has(id):
		var chest = _node(id)
		if not chest.is_open:
			chest.open(game.breath.is_holding)
			chest_displays[id].show()
			game.say("Inside: %s. Press E again to take it." % ITEMS[CHESTS[id]][0], 5.0)
		else:
			if _take_item(CHESTS[id]):
				chest_displays[id].hide()
				game.collected[id] = true
		return true
	if ALTARS.has(id):
		var altar = _node(id)
		if not altar.offering_placed:
			var blocker := _placement_blocker(id)
			if not blocker.is_empty():
				game.say(blocker, 5.0)
			else:
				altar.place_offering()
				game.hud.hide_offering(ALTARS[id]["item"])
				game.say("The offering is ready. Hold E to pray.")
		return true
	return false


func _take_item(id: String) -> bool:
	if id.begins_with("spare_stones_"):
		if game.thrower.rocks >= 3:
			game.say("I have enough stones. I can leave these here.")
			return false
		game.thrower.rocks = 3
		game.stone_hint_seen = true
	elif id.begins_with("spare_battery_"):
		game.batteries += 1
		game.hud.pulse_slot("battery")
		if game.has_flashlight and game.flashlight.battery_percent <= 0.0:
			game.insert_battery()
	game.collected[id] = true
	if OFFERING_LABELS.has(id):
		game.hud.show_offering(id, OFFERING_LABELS[id], _texture(id))
	game._player_visual("play_pickup")
	game.play_sound("pickup", game.player.global_position)
	for altar_id: String in ALTARS:
		if ALTARS[altar_id]["item"] == id:
			game.say("Found %s. Bring it to the %s. [M] Map" % [
				ITEMS[id][0], altar_name(altar_id).to_lower()], 8.0)
			return true
	game.say("Found " + ITEMS[id][0] + ".")
	return true


func _can_place_offering(id: String) -> bool:
	return _placement_blocker(id).is_empty()


func _placement_blocker(id: String) -> String:
	var item: String = ALTARS[id]["item"]
	if game.collected.has(item):
		return ""
	return "This altar needs the %s." % offering_name(id)


func _on_study_altar_lights_cut(_altar: Node) -> void:
	if game.world.landmarks.has("StudyRouteLight"):
		var study_light := game.world.landmarks["StudyRouteLight"] as PointLight2D
		if is_instance_valid(study_light):
			study_light.energy = 0.0
			study_light.enabled = false


func on_altar_completed(altar: Node) -> String:
	var seal := _node("mansion_main_porton").get_node("PrayerSeal") as Sprite2D
	seal.frame = 2 if GameState.altars_completed >= GameState.total_altars else 1
	if altar.get_meta("interaction_id", "") == "altar_1":
		var fountain: AnimationPlayer = game.world.zones[ZONE].get_node("PatioCentral/CanteraFountain/AnimationPlayer")
		fountain.play(&"running")
		game.world.landmarks["HearthRouteLight"].enabled = true
	return "%s complete." % altar.altar_name
