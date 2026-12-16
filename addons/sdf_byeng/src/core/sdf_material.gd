@tool
class_name SDFMaterial
extends Resource

@export var albedo_color: Color = Color.GRAY:
	set(value):
		albedo_color = value
		emit_changed()

@export var albedo_texture: Texture2D:
	set(value):
		albedo_texture = value
		emit_changed()

@export var normal_texture: Texture2D:
	set(value):
		normal_texture = value
		emit_changed()

@export_range(-16.0, 16.0, 0.01) var normal_strength: float = 1.0:
	set(value):
		normal_strength = value
		emit_changed()

@export var roughness_texture: Texture2D:
	set(value):
		roughness_texture = value
		emit_changed()

@export_range(0.0, 1.0, 0.01) var roughness: float = 1.0:
	set(value):
		roughness = value
		emit_changed()

@export_range(0.0, 1.0, 0.01) var metallic: float = 0.0:
	set(value):
		metallic = value
		emit_changed()

@export var uv_scale: Vector2 = Vector2.ONE:
	set(value):
		uv_scale = value
		emit_changed()
