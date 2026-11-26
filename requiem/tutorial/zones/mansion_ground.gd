extends Node2D
## Generador de Paredes Coloniales para Planta Baja (70 x 56 u, 1 u = 32 px)
## Distribución de múltiples habitaciones reales interconectadas (sin pasillos de laberinto artificial)

@onready var walls: TileMapLayer = $Walls
const TUTORIAL_ARCHITECTURE := preload("res://assets/art/tiles/tileset_architecture.tres")
## Same bit as the wall tiles' occlusion layer: every light that stops at a wall stops at these.
const WALL_OCCLUDER_MASK := 1
## How far a north-south wall's occluder runs into the wall top or door line at each end, so the
## joint leaves no pinhole.
const JOINT_OVERLAP := 2.0

## Seen from a light outside it, a pillar top with this culling is as solid as a wall top: the edges
## facing the light cast the shadow. A light inside it, the lamp mounted on the pillar, faces only
## culled edges and shines out on every side. (The props' tops use the opposite mode, which keeps a
## top lit by the lights around it.)
const PILLAR_TOP_CULL := OccluderPolygon2D.CULL_CLOCKWISE

## Wall cells by role, recorded as the walls are laid. A top blocks light; a face is the south side
## of an east-west wall, which catches the light of the room in front of it and blocks nothing.
var _top_cells := {}
var _face_cells := {}
## The patio pillars' tops, by their west cell. They block light like any other top, but not the
## light of their own lamp.
var _pillar_tops: Array[Vector2i] = []
## North-south wall runs between openings, as (x, first row, last row).
var _north_south_runs: Array[Vector3i] = []

func _ready() -> void:
	_build_walls()
	_build_wall_occluders()
	_bake_navigation()
	_build_tutorial_floor()


## The Hacienda's light stops at its walls by these occluders, not the tile set's (house_walls.tres,
## shared with every tutorial zone), because the tile set's are wrong for this house in three places:
## - It only occludes in the top row. North-south walls are laid with face-row tiles, so without
##   their own occluders every lamp, door glow and the flashlight would shine through them into the
##   next room. Each run gets a line down its middle, the same line a closed side door uses, so each
##   room lights its own side of the wall. The line carries on up through the faces of the east-west
##   wall it meets, so a lamp on one side of that corner cannot light the face on the other.
## - Where a north-south wall was laid over an east-west wall's top, that top lost its occluder.
## - A top's square shuts in a light inside it, and the patio lamps are mounted on the pillars, with
##   their light inside the pillar's top.
## So every top is occluded here, as the tile set does (a full square on light bit 1), joined into one
## rectangle per run of tops.
func _build_wall_occluders() -> void:
	if walls == null:
		return
	walls.occlusion_enabled = false
	var old := walls.get_node_or_null("WallOccluders")
	if old != null:
		walls.remove_child(old)
		old.free()
	var holder := Node2D.new()
	holder.name = "WallOccluders"
	walls.add_child(holder)
	var tile := Vector2(walls.tile_set.tile_size)
	for run: Vector3i in _north_south_runs:
		var top := run.y
		while _face_cells.has(Vector2i(run.x, top - 1)) and not _top_cells.has(Vector2i(run.x, top - 1)):
			top -= 1
		var centre := (run.x + 0.5) * tile.x
		_add_wall_occluder(holder, PackedVector2Array([
			Vector2(centre, top * tile.y - JOINT_OVERLAP),
			Vector2(centre, (run.z + 1) * tile.y + JOINT_OVERLAP)]), false)
	var pillar_cells := {}
	for cell: Vector2i in _pillar_tops:
		pillar_cells[cell] = true
		pillar_cells[cell + Vector2i.RIGHT] = true
		_add_top_occluder(holder, cell, 2, PILLAR_TOP_CULL)
	var cells: Array = _top_cells.keys().filter(func(cell: Vector2i) -> bool:
		return not pillar_cells.has(cell))
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var index := 0
	while index < cells.size():
		var first: Vector2i = cells[index]
		var length := 1
		while index + length < cells.size() and cells[index + length] == first + Vector2i(length, 0):
			length += 1
		_add_top_occluder(holder, first, length, OccluderPolygon2D.CULL_DISABLED)
		index += length


## A closed rectangle over `length` top cells running east from `first`.
func _add_top_occluder(holder: Node2D, first: Vector2i, length: int,
		cull: OccluderPolygon2D.CullMode) -> void:
	var tile := Vector2(walls.tile_set.tile_size)
	var corner := Vector2(first) * tile
	var size := Vector2(tile.x * length, tile.y)
	var shape := _add_wall_occluder(holder, PackedVector2Array([corner, corner + Vector2(size.x, 0.0),
		corner + size, corner + Vector2(0.0, size.y)]), true)
	shape.cull_mode = cull


func _add_wall_occluder(holder: Node2D, points: PackedVector2Array, closed: bool) -> OccluderPolygon2D:
	var shape := OccluderPolygon2D.new()
	shape.closed = closed
	shape.polygon = points
	var occluder := LightOccluder2D.new()
	occluder.occluder = shape
	occluder.occluder_light_mask = WALL_OCCLUDER_MASK
	holder.add_child(occluder)
	return shape


## The walls are built here, at load, so the mesh the entity walks on is baked here too, from
## them and the props (group "mansion_nav"). The mesh stored in the scene is one rectangle
## over the whole floor: without this every path is a straight line through the walls, the
## entity grinds against them, and sound measured along its path (audio/acoustics.gd) passes
## through them as if they were not there. Doors are not part of it: the mesh runs through
## every doorway, and a closed door is pushed open by the entity that reaches it.
func _bake_navigation() -> void:
	if walls == null:
		return
	walls.update_internals()
	for child in get_children():
		var navigation := child as NavigationRegion2D
		if navigation != null:
			navigation.bake_navigation_polygon(false)

func _build_tutorial_floor() -> void:
	# Use the tutorial's own 80 px architectural tiles at the same 0.4 art scale
	# as the house, for a 32 px grid matching this map's walls and room layout.
	var old_floor := get_node_or_null("Floor") as CanvasItem
	if old_floor != null: old_floor.hide()
	var floor_layer := TileMapLayer.new()
	floor_layer.name = "TutorialArtFloor"
	floor_layer.tile_set = TUTORIAL_ARCHITECTURE
	floor_layer.scale = Vector2(0.4, 0.4)
	floor_layer.z_index = -10
	floor_layer.light_mask = 17
	add_child(floor_layer)
	move_child(floor_layer, 0)
	for y in range(2, 53):
		for x in range(2, 69):
			var tile_index := posmod(x * 7 + y * 11, 4)
			floor_layer.set_cell(Vector2i(x, y), 0, Vector2i(tile_index, 0))

func _build_walls() -> void:
	if walls == null:
		return
	walls.clear()
	_top_cells.clear()
	_face_cells.clear()
	_pillar_tops.clear()
	_north_south_runs.clear()

	# --- 1. Muros Perimetrales Exteriores (x = 2..68, y = 2..54) ---
	_h_wall_interior(2, 68, 2)
	_h_wall_south(2, 68, 52, [34, 35])
	_v_wall(2, 2, 54)
	_v_wall(68, 2, 54)

	# --- 2. Gran Zaguán (Sur-Centro, x = 22..50, y = 40..52) ---
	_v_wall(22, 43, 52, [47, 48])
	_v_wall(50, 43, 52, [47, 48])
	var arch_zaguan: Array[int] = [33, 34, 35, 36]
	_h_wall_interior(22, 50, 40, arch_zaguan)

	# --- 3. Ala Oeste: Gran Comedor, Cava, Antecomedor, Cocina Antigua (ALTAR 2), Troje y Cámara del Altar 3 ---
	# Muro Norte del Gran Comedor (y = 40..42)
	_h_wall_interior(2, 22, 40, [8, 9, 17, 18])
	# División entre Cava de Vinos (x=2..13) y Antecomedor (x=13..22)
	_v_wall(13, 31, 40, [35, 36])
	# Muro Este del Ala Oeste hacia el Patio con Fuente (x = 22)
	_v_wall(22, 18, 40, [22, 23, 34, 35])
	# Muro Sur de Cocina Antigua y Alacena (y = 28..30)
	_h_wall_interior(2, 22, 28, [8, 9, 17, 18])
	# División entre Cocina Antigua (x=2..15) y Alacena (x=15..22)
	_v_wall(15, 19, 28, [22, 23])
	# Muro Norte de Cocina hacia Cámara del Altar 3 y Sacristía Oeste (y = 16..18)
	_h_wall_interior(2, 26, 16, [8, 9, 18, 19])
	# División entre Troje/Bodega Superior (y=2..8) y Cámara del Altar 3 (y=8..16)
	_h_wall_interior(2, 15, 8, [8, 9])
	# División vertical entre Troje/Altar 3 (x=2..15) y Sacristía Oeste (x=15..26)
	_v_wall(15, 2, 16, [5, 6, 13, 14])

	# --- 4. Ala Norte: Capilla Colonial (ALTAR 4) y Biblioteca ---
	_v_wall(26, 2, 16, [8, 9])
	_v_wall(42, 2, 16, [8, 9])
	_v_wall(56, 2, 16, [8, 9])
	# Muro Sur de Capilla y Biblioteca hacia el Patio (y = 16..18)
	_h_wall_interior(26, 56, 16, [33, 34, 48, 49])

	# --- 5. Ala Este: Gran Salón de Baile, Sala de Música, Estudio y Salón Sur ---
	# Muro Oeste inferior del Salón de Baile (x = 56, y = 16..24)
	_v_wall(56, 16, 24, [20, 21])
	# Muro Oeste hacia el Patio (x = 50, y = 18..40)
	_v_wall(50, 18, 40, [20, 21, 29, 30, 37, 38])
	# Muro entre Salón de Baile y Sala de Música (y = 24..26)
	_h_wall_interior(50, 68, 24, [53, 54, 61, 62])
	# Muro entre Sala de Música y Estudio (y = 33..35)
	_h_wall_interior(50, 68, 33, [55, 56])
	# Muro entre Estudio y Salón Sur (y = 40..42)
	_h_wall_interior(50, 68, 40, [55, 56])

	# --- 6. Columnas de Cantera del Patio Central ---
	_pillar(25, 21)
	_pillar(45, 21)
	_pillar(25, 36)
	_pillar(45, 36)


func _h_wall_interior(x1: int, x2: int, y: int, openings: Array[int] = []) -> void:
	for x in range(min(x1, x2), max(x1, x2) + 1):
		if x in openings:
			continue
		walls.set_cell(Vector2i(x, y), 0, Vector2i((x % 4) + 4, 0))
		walls.set_cell(Vector2i(x, y + 1), 0, Vector2i(x % 8, 1))
		walls.set_cell(Vector2i(x, y + 2), 0, Vector2i(x % 8, 2))
		_mark_east_west(x, y)


func _h_wall_south(x1: int, x2: int, y: int, openings: Array[int] = []) -> void:
	for x in range(min(x1, x2), max(x1, x2) + 1):
		if x in openings:
			continue
		walls.set_cell(Vector2i(x, y), 0, Vector2i((x % 4) + 4, 0))
		walls.set_cell(Vector2i(x, y + 1), 0, Vector2i(x % 8, 3))
		walls.set_cell(Vector2i(x, y + 2), 0, Vector2i(x % 8, 4))
		_mark_east_west(x, y)


func _mark_east_west(x: int, y: int) -> void:
	_top_cells[Vector2i(x, y)] = true
	_face_cells[Vector2i(x, y + 1)] = true
	_face_cells[Vector2i(x, y + 2)] = true


func _v_wall(x: int, y1: int, y2: int, openings: Array[int] = []) -> void:
	var run_start := -1
	for y in range(min(y1, y2), max(y1, y2) + 1):
		if y in openings:
			if run_start >= 0:
				_north_south_runs.append(Vector3i(x, run_start, y - 1))
			run_start = -1
			continue
		walls.set_cell(Vector2i(x, y), 0, Vector2i(y % 8, 2))
		if run_start < 0:
			run_start = y
	if run_start >= 0:
		_north_south_runs.append(Vector3i(x, run_start, max(y1, y2)))


func _pillar(x: int, y: int) -> void:
	walls.set_cell(Vector2i(x, y), 0, Vector2i(4, 0))
	walls.set_cell(Vector2i(x + 1, y), 0, Vector2i(5, 0))
	walls.set_cell(Vector2i(x, y + 1), 0, Vector2i(4, 2))
	walls.set_cell(Vector2i(x + 1, y + 1), 0, Vector2i(5, 2))
	_pillar_tops.append(Vector2i(x, y))
	for column in [x, x + 1]:
		_top_cells[Vector2i(column, y)] = true
		_face_cells[Vector2i(column, y + 1)] = true
