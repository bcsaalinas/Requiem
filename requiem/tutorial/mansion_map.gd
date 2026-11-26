extends Control
## Floor plan for the Hacienda, using the same walls as the exploration minimap.
const Story := preload("res://tutorial/mansion_story.gd")
const PANEL := Rect2(80, 56, 1120, 608)
const PLAN := Rect2(108, 135, 622, 462)
const RULE := Color("575342")
const TITLE_FONT := preload("res://assets/fonts/cormorant_garamond/CormorantGaramond.ttf")

var atlas: Node


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP


func open() -> void:
	show()
	queue_redraw()


func _draw() -> void:
	var game: Node = atlas.game
	var story = game.mansion_story
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.014, 0.014, 0.82))
	draw_rect(PANEL, UIPalette.PANEL_SOLID)
	draw_rect(PANEL, RULE, false, 2.0)
	draw_string(TITLE_FONT, Vector2(108, 108), "Hacienda floor plan",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 43, UIPalette.CANDLE)
	_text(Vector2(782, 105), "%d / %d dedications complete" % [
		GameState.altars_completed, GameState.total_altars], 24, UIPalette.CANDLE)
	draw_line(Vector2(754, 134), Vector2(754, 597), RULE)
	draw_line(Vector2(108, 612), Vector2(1172, 612), RULE)
	draw_rect(PLAN, UIPalette.TRACK)
	draw_rect(PLAN, RULE, false, 1.0)
	_text(Vector2(697, 161), "N", 20, UIPalette.AMBER)
	_draw_floor(game)
	var row_y := 182.0
	for id: String in Story.ALTARS:
		var state_color := _altar_color(id)
		_diamond(Vector2(792, row_y - 8), state_color)
		_text(Vector2(814, row_y), story.altar_name(id), 26, state_color)
		_text(Vector2(814, row_y + 31), "Offering · %s" % story.offering_name(id).capitalize(), 19, UIPalette.TEXT_DIM)
		_text(Vector2(814, row_y + 62), story.offering_status(id), 19, UIPalette.TEXT)
		draw_line(Vector2(782, row_y + 97), Vector2(1172, row_y + 97), RULE)
		row_y += 123.0
	var gate_open := GameState.altars_completed >= GameState.total_altars
	var gate_hint := "The main gate is open." if gate_open else "Return to the main gate after all three prayers."
	_text(Vector2(782, 581), gate_hint, 18, UIPalette.CANDLE if gate_open else UIPalette.TEXT_DIM)
	_text(Vector2(947, 644), "[M / Esc] Back to game", 20, UIPalette.TEXT)


func _draw_floor(game: Node) -> void:
	for wall in atlas.sheet.terrain.wall_polygons(Story.ZONE):
		var points := PackedVector2Array()
		for point in wall:
			points.append(_project(point))
		draw_colored_polygon(points, Color("7b7462"))
	var doors: Node = game.world.zones[Story.ZONE].get_node("Doors")
	for door in doors.get_children():
		var at := _project(door.global_position)
		draw_rect(Rect2(at - Vector2(2, 2), Vector2(4, 4)), UIPalette.AMBER)
	for id: String in Story.ALTARS:
		_altar_pin(_position(id), game.mansion_story.altar_name(id), _altar_color(id))
	_landmark(_position("mansion_main_porton"), "Main gate")
	var player_position := _project(game.player.global_position)
	draw_circle(player_position, 8.0, UIPalette.PANEL_SOLID)
	draw_circle(player_position, 5.0, UIPalette.BREATH_HOLD)
	draw_circle(Vector2(133, 573), 5.0, UIPalette.BREATH_HOLD)
	_text(Vector2(146, 579), "You are here", 18, UIPalette.BREATH_HOLD)


func _position(id: String) -> Vector2:
	return atlas.game.world.interactables[id]["node"].global_position


func _project(point: Vector2) -> Vector2:
	var region: Rect2 = atlas.REGIONS[Story.ZONE]
	var zoom := (PLAN.size.y - 74.0) / region.size.y
	return PLAN.get_center() + Vector2(0, 4) + (point - region.get_center()) * zoom


func _altar_color(id: String) -> Color:
	var altar: Node = atlas.game.world.interactables[id]["node"]
	if altar.is_completed:
		return UIPalette.EXERTION_REST.lightened(0.26)
	if altar.offering_placed or atlas.game.collected.has(Story.ALTARS[id]["item"]):
		return UIPalette.CANDLE
	return UIPalette.TEXT_DIM


func _altar_pin(point: Vector2, label: String, color: Color) -> void:
	var at := _project(point)
	draw_circle(at, 10.0, UIPalette.PANEL_SOLID)
	_diamond(at, color)
	_pin_label(at, label, color)


func _landmark(point: Vector2, label: String) -> void:
	var at := _project(point)
	draw_rect(Rect2(at - Vector2(5, 5), Vector2(10, 10)), UIPalette.PANEL_SOLID)
	draw_rect(Rect2(at - Vector2(5, 5), Vector2(10, 10)), UIPalette.AMBER, false, 1.0)
	_pin_label(at, label, UIPalette.AMBER)


func _diamond(at: Vector2, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, -6), at + Vector2(6, 0),
		at + Vector2(0, 6), at + Vector2(-6, 0)]), color)


func _pin_label(at: Vector2, label: String, color: Color) -> void:
	var width := get_theme_default_font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var x := at.x + 13.0
	if x + width > PLAN.end.x - 12.0:
		x = at.x - 13.0 - width
	var baseline := Vector2(x, at.y + 5.0)
	draw_rect(Rect2(baseline - Vector2(4, 16), Vector2(width + 8, 22)), UIPalette.PANEL_SOLID)
	_text(baseline, label, 17, color)


func _text(at: Vector2, message: String, size_px: int, color: Color) -> void:
	draw_string(get_theme_default_font(), at, message, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)
