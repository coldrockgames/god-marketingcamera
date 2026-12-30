## Camera node to take marketing screenshots. Allows free camera movement in the scene.
##
## Allows you to explore the scene from arbitrary angles and perspectives 
## that are outside standard gameplay mechanics.[br][br]
## [color=orange]How to use[/color][br]
## Just add the MarketingCamera3D to the scene at any position in the tree.[br]
## When you activate the Camera, the scene freezes, all animations stand still to give you time to take the
## perfect screenshot.[br][br]
## [color=orange]Setup[/color][br]
## You can configure all movement values through the inspector.[br][br]
## [color=orange]Hotkeys[/color][br]
## If you do not set custom hotkeys, these are the defaults,
## which mirror 1:1 the Godot Editors behavior:[br][br]
## [param TAB]: Activate/Deactivate the MarketingCamera.[br]
## [param SPACE]: Dump camera transform, rotation & FOV to log and clipboard.[br]
## [param WASD]: Move the camera freely over the scene.[br]
## [param QE]: Move the camera up/down along the Y-axis.[br]
## [param Arrow Keys]: Rotate strictly around Y-axis ([param Left/Right]) or X-axis ([param Up/Down]). Hold [param ALT] + [param Left/Right] to roll (Z-axis).[br]
## [param R]: Reset the camera to default position, FOV and rotation. Hold [param ALT] + [param R] to reset roll (Z-axis) only.[br]
## [param Mouse Wheel]: Zoom in/out. Hold [param SHIFT] to modify FOV, or hold [param ALT] to roll (Z-axis).[br]
## [param Right / Middle Mouse Button]: Rotate the camera (or orbit around focus). Hold [param ALT] to lock rotation strictly to the Y-axis.[br]
## [param SHIFT + Middle Mouse Button]: Pan the camera.[br]
## [param CTRL + Left Mouse Button]: Select 3D object under cursor as orbit-focus.[br]
## [param CTRL + Right Mouse Button]: Clear active orbit-focus.[br][br]
## [color=orange]Slow-Mo and scene freeze[/color][br]
## While the camera is inactive, hold down [param CTRL] to set the scene in slow-mo mode, reducing the animation speed by 90% (default).
@tool
class_name MarketingCamera3D
extends Camera3D

const PITCH_LIMIT:float = PI * 0.499

## Is this the active camera rendering the scene?
@export var active:bool = false:
	set(value):
		active = value
		if not is_editor_context:
			_update_camera_state()
## If [code]true[/code], the camera will hide all CanvasLayer nodes in the scene while active.
@export var hide_ui_when_active:bool = true
## If [code]true[/code], the camera will automatically turn silent in exported games.
@export var disable_in_exports:bool = true
## If [code]true[/code], [param WASD] movement and [param SHIFT + MMB] panning stay locked to the horizontal world XZ-plane instead of the camera view plane.
@export var lock_horizontal_plane:bool = false
## The MarketingCamera will start at the exact position of this camera.
@export var base_camera:Camera3D:
	set(value):
		base_camera = value
		update_configuration_warnings()
## "Input Map" name for the activation hotkey.[br]
## If empty, the [code]TAB[/code] key will toggle activation state.
@export var activate_action:StringName = &""
## "Input Map" name for dumping camera data.[br]
## If empty, the [code]SPACE[/code] key will trigger the dump.
@export var dump_action:StringName = &""
## "Input Map" name for the slow-mo hotkey.[br]
## If empty, the [code]CTRL[/code] key will toggle slow-mo.
@export var slow_mo_action:StringName = &""
## The time scale during slow-mo.
@export var slow_mo_scale:float = 0.1
## The [param WASD] move speed of the camera.
@export_custom(PROPERTY_HINT_NONE, "suffix:m/s") var move_speed:float = 10.0
## The rotation speed when using the right or middle mouse button.
@export_custom(PROPERTY_HINT_NONE, "suffix:°/px") var look_sensitivity:float = 0.2
## The rotation speed when using the arrow keys.
@export_custom(PROPERTY_HINT_NONE, "suffix:°/s") var key_rotation_speed:float = 45.0
## The roll angle step when tilting the camera around its Z-axis using [param ALT] + mouse wheel.
@export_range(0.1, 15.0, 0.1, "or_greater", "suffix:°/scroll") var roll_speed:float = 2.0
## The movement speed while panning the camera using [param SHIFT] and drag with the middle button held.
@export_custom(PROPERTY_HINT_NONE, "suffix:m/px") var pan_sensitivity:float = 0.01
## All [param WASD/QE] and arrow-key speeds will be multiplied with this value if you hold down the [param SHIFT]
## key.
@export var shift_speed_multiplier:float = 2.0
## The FOV change speed when using SHIFT + mouse wheel.
@export_range(0.1, 10.0, 0.1, "or_greater", "suffix:°/scroll") var fov_speed:float = 2.0
## The minimum FOV value the camera has.[br]
## [color=orange]NOTE:[/color] If the [member base_camera]'s fov is less than the value you set here, 
## the [member base_camera]'s FOV wins.
@export_range(1.0, 179.0, 1.0, "suffix:°") var min_fov:float = 10.0
## The maximum FOV value the camera has.[br]
## [color=orange]NOTE:[/color] If the [member base_camera]'s fov is greater than the value you set here, 
## the [member base_camera]'s FOV wins.
@export_range(1.0, 179.0, 1.0, "suffix:°") var max_fov:float = 120.0
## How fast the camera interpolates rotation, zoom and panning inputs.
@export_range(1.0, 30.0, 0.1, "suffix:1/s") var smoothing_speed:float = 7.5

var is_editor_context:bool = Engine.is_editor_hint() or DisplayServer.get_name() == "headless"
var is_export:bool = not OS.has_feature("editor")

var _initial_fov:float
var _runtime_min_fov:float
var _runtime_max_fov:float
var _initial_transform:Transform3D
var _current_rotation:Vector3 = Vector3.ZERO
var _target_rotation:Vector3 = Vector3.ZERO
var _target_fov:float
var _target_pan_offset:Vector3 = Vector3.ZERO
var _current_velocity:Vector3 = Vector3.ZERO
var _is_rmb_held:bool = false
var _is_mmb_held:bool = false
var _saved_mouse_mode:Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var _orbit_target:Node3D = null
var _orbit_local_offset:Vector3 = Vector3.ZERO


func _ready() -> void:
	update_configuration_warnings()
	if is_editor_context or (disable_in_exports and is_export):
		process_mode = Node.PROCESS_MODE_DISABLED
		set_process_unhandled_input(false)
		set_process(false)
		if is_export and base_camera:
			base_camera.current = true
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	if base_camera:
		_initial_transform = base_camera.global_transform
		global_transform = _initial_transform
		_initial_fov = base_camera.fov
		fov = _initial_fov
	else:
		_initial_transform = global_transform
		_initial_fov = fov
	_runtime_min_fov = minf(_initial_fov, min_fov)
	_runtime_max_fov = maxf(_initial_fov, max_fov)
	_current_rotation = global_transform.basis.orthonormalized().get_euler(EULER_ORDER_YXZ)
	_target_rotation = _current_rotation
	_target_fov = fov
	_target_pan_offset = Vector3.ZERO
	_saved_mouse_mode = Input.mouse_mode
	_update_camera_state()


func _notification(what:int) -> void:
	if is_editor_context or not active:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_is_rmb_held = false
		_is_mmb_held = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _get_configuration_warnings() -> PackedStringArray:
	var warnings:PackedStringArray = []
	if not base_camera:
		warnings.append("Base Camera is not set! MarketingCamera3D needs a starting reference.")
	return warnings


func _update_camera_state() -> void:
	if not is_inside_tree():
		return
	if active:
		_saved_mouse_mode = Input.mouse_mode
		_is_rmb_held = false
		_is_mmb_held = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_print_help()
		make_current()
		get_tree().paused = true
		_toggle_canvas_layers(false)
	else:
		_is_rmb_held = false
		_is_mmb_held = false
		Input.mouse_mode = _saved_mouse_mode
		if base_camera:
			base_camera.make_current()
		get_tree().paused = false
		Engine.time_scale = 1.0
		_toggle_canvas_layers(true)


func _update_mouse_capture() -> void:
	if _is_rmb_held or _is_mmb_held:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _print_help() -> void:
	print_rich("\n[color=cyan]Marketing Camera Controls[/color]")
	print_rich("[color=cyan]-------------------------[/color]")
	print_rich("[color=yellow]TAB[/color]                 Activate/Deactivate the MarketingCamera.")
	print_rich("[color=yellow]SPACE[/color]               Dump camera transform, rotation & FOV to log and clipboard.")
	print_rich("[color=yellow]WASD[/color]                Move camera freely (view direction, or horizontal XZ if locked).")
	print_rich("[color=yellow]QE[/color]                  Move camera up/down along the world Y-axis.")
	print_rich("                    (Hold [color=yellow]SHIFT[/color] with [color=yellow]WASD/QE[/color] or [color=yellow]ARROWS[/color] to boost speed.)")
	print_rich("[color=yellow]RIGHT / MIDDLE BTN[/color]  Rotate camera (or orbit around focus). Hold [color=yellow]ALT[/color] to lock strictly to Y-axis.")
	print_rich("[color=yellow]SHIFT + MIDDLE BTN[/color]  Pan camera across view plane (or horizontal XZ if locked).")
	print_rich("[color=yellow]ARROW KEYS[/color]          Rotate strictly around Y-axis ([color=yellow]LEFT/RIGHT[/color]) or X-axis ([color=yellow]UP/DOWN[/color]).")
	print_rich("[color=yellow]ALT + LEFT/RIGHT[/color]    Roll camera around Z-axis (Dutch angle).")
	print_rich("[color=yellow]WHEEL[/color]               Zoom in/out. Hold [color=yellow]SHIFT[/color] for FOV, or hold [color=yellow]ALT[/color] to roll (Z-axis).")
	print_rich("[color=yellow]CTRL + LEFT CLICK[/color]   Select 3D object under cursor as orbit-focus.")
	print_rich("[color=yellow]CTRL + RIGHT CLICK[/color]  Clear active orbit-focus and restore free rotation.")
	print_rich("[color=yellow]R[/color]                   Reset camera to default ([color=yellow]ALT + R[/color] resets roll/horizon only).")
	print_rich("[color=yellow]CTRL[/color]                Hold down for slow-mo mode (while camera is inactive).")
	print_rich("[color=cyan]-------------------------[/color]")


func _print_camera_data() -> void:
	var pos:Vector3 = global_position
	var rot:Vector3 = global_rotation_degrees
	var log_str:String = "\n[b][color=yellow]--- MARKETING CAMERA 3D TELEMETRY DUMP ---[/color][/b]\n"
	log_str += "Path: %s\n" % get_path()
	log_str += "Position: Vector3(%.3f, %.3f, %.3f)\n" % [pos.x, pos.y, pos.z]
	log_str += "Rotation (Deg): Vector3(%.3f, %.3f, %.3f)\n" % [rot.x, rot.y, rot.z]
	log_str += "FOV: %.2f°\n" % fov
	log_str += "[color=yellow]-----------------------------------------[/color]"
	print_rich(log_str)
	var snippet:String = "global_position = Vector3(%.3f, %.3f, %.3f)\n" % [pos.x, pos.y, pos.z]
	snippet += "global_rotation_degrees = Vector3(%.3f, %.3f, %.3f)\n" % [rot.x, rot.y, rot.z]
	snippet += "fov = %.2f" % fov
	DisplayServer.clipboard_set(snippet)
	print_rich("[color=green]Transform snippet copied to clipboard![/color]")


func _toggle_canvas_layers(show_ui:bool) -> void:
	if not hide_ui_when_active:
		return
	var root_node:Node = get_tree().current_scene
	if root_node:
		var canvas_layers:Array[Node] = root_node.find_children("*", "CanvasLayer", true, false)
		for layer:Node in canvas_layers:
			var canvas_layer:CanvasLayer = layer as CanvasLayer
			if canvas_layer:
				canvas_layer.visible = show_ui


func _select_orbit_focus_at(screen_pos:Vector2) -> void:
	var picked:Node3D = _pick_orbit_target(screen_pos)
	if not picked:
		print_rich("[color=orange]No 3D object found under cursor for orbit-focus.[/color]")
		return
	_orbit_target = picked
	var yp_basis:Basis = Basis.from_euler(Vector3(_current_rotation.x, _current_rotation.y, 0.0), EULER_ORDER_YXZ)
	_orbit_local_offset = yp_basis.inverse() * (global_position - _get_orbit_pivot(_orbit_target))
	print_rich("[color=cyan]Selected orbit-focus on %s. Ctrl-RightClick to clear orbiting.[/color]" % _orbit_target.name)


func _clear_orbit_focus(log_message:bool) -> void:
	if _orbit_target == null:
		return
	_orbit_target = null
	_orbit_local_offset = Vector3.ZERO
	if log_message:
		print_rich("[color=cyan]Orbit-focus cleared. Free rotation restored.[/color]")


func _get_orbit_pivot(target:Node3D) -> Vector3:
	if target is VisualInstance3D:
		var vis:VisualInstance3D = target as VisualInstance3D
		return vis.global_transform * vis.get_aabb().get_center()
	return target.global_position


func _pick_orbit_target(screen_pos:Vector2) -> Node3D:
	var ray_origin:Vector3 = project_ray_origin(screen_pos)
	var ray_dir:Vector3 = project_ray_normal(screen_pos)
	var ray_end:Vector3 = ray_origin + (ray_dir * far)
	var best_node:Node3D = null
	var best_dist:float = INF
	var world:World3D = get_world_3d()
	if world:
		var query:PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
		query.collide_with_bodies = true
		query.collide_with_areas = false
		var phys_hit:Dictionary = world.direct_space_state.intersect_ray(query)
		if not phys_hit.is_empty():
			var collider:Object = phys_hit.get("collider")
			if collider is Node3D:
				best_node = collider as Node3D
				best_dist = ray_origin.distance_to(phys_hit["position"] as Vector3)
	var root_node:Node = get_tree().current_scene
	if root_node:
		var geometries:Array[Node] = root_node.find_children("*", "GeometryInstance3D", true, false)
		for node:Node in geometries:
			var geom:GeometryInstance3D = node as GeometryInstance3D
			if not geom or not geom.is_visible_in_tree():
				continue
			if geom.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				continue
			var inv_xform:Transform3D = geom.global_transform.affine_inverse()
			var local_origin:Vector3 = inv_xform * ray_origin
			var local_dir:Vector3 = ((inv_xform * ray_end) - local_origin).normalized()
			var aabb:AABB = geom.get_aabb()
			var aabb_hit:Variant = aabb.intersects_ray(local_origin, local_dir)
			var inside_aabb:bool = aabb.has_point(local_origin)
			if aabb_hit == null and not inside_aabb:
				continue
			if geom is MeshInstance3D:
				var mesh_inst:MeshInstance3D = geom as MeshInstance3D
				if mesh_inst.mesh:
					var tri_mesh:TriangleMesh = mesh_inst.mesh.generate_triangle_mesh()
					if tri_mesh:
						var tri_hit:Dictionary = tri_mesh.intersect_ray(local_origin, local_dir)
						if not tri_hit.is_empty():
							var world_hit:Vector3 = geom.global_transform * (tri_hit["position"] as Vector3)
							var dist:float = ray_origin.distance_to(world_hit)
							if dist < best_dist:
								best_dist = dist
								best_node = geom
			elif aabb_hit is Vector3:
				var world_hit:Vector3 = geom.global_transform * (aabb_hit as Vector3)
				var dist:float = ray_origin.distance_to(world_hit)
				if dist < best_dist:
					best_dist = dist
					best_node = geom
	return best_node


func _unhandled_input(event:InputEvent) -> void:
	if is_editor_context:
		return
	var toggled:bool = false
	if activate_action != &"" and event.is_action_pressed(activate_action):
		toggled = true
	elif activate_action == &"" and event is InputEventKey:
		if event.keycode == KEY_TAB and event.pressed and not event.echo:
			toggled = true
	if toggled:
		active = !active
		if active:
			Engine.time_scale = 1.0
		return
	if not active:
		var is_slow_pressed:bool = false
		var is_slow_released:bool = false
		if slow_mo_action != &"":
			is_slow_pressed = event.is_action_pressed(slow_mo_action)
			is_slow_released = event.is_action_released(slow_mo_action)
		elif event is InputEventKey and event.keycode == KEY_CTRL and not event.echo:
			is_slow_pressed = event.pressed
			is_slow_released = not event.pressed
		if is_slow_pressed:
			Engine.time_scale = slow_mo_scale
		elif is_slow_released:
			Engine.time_scale = 1.0
		return
	if event is InputEventKey and event.keycode == KEY_R and event.pressed and not event.echo:
		if event.alt_pressed:
			_current_rotation.z = wrapf(_current_rotation.z, -PI, PI)
			_target_rotation.z = 0.0
		else:
			_clear_orbit_focus(true)
			global_transform = _initial_transform
			fov = _initial_fov
			_current_rotation = _initial_transform.basis.orthonormalized().get_euler(EULER_ORDER_YXZ)
			_target_rotation = _current_rotation
			_target_fov = fov
			_target_pan_offset = Vector3.ZERO
			_current_velocity = Vector3.ZERO
	var is_dump:bool = false
	if dump_action != &"" and event.is_action_pressed(dump_action):
		is_dump = true
	elif event is InputEventKey and event.keycode == KEY_SPACE and event.pressed and not event.echo:
		is_dump = true
	if is_dump:
		_print_camera_data()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and event.ctrl_pressed and not _is_rmb_held and not _is_mmb_held:
				_select_orbit_focus_at(event.position)
				get_viewport().set_input_as_handled()
				return
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed and event.ctrl_pressed:
				_clear_orbit_focus(true)
				get_viewport().set_input_as_handled()
				return
			_is_rmb_held = event.pressed
			_update_mouse_capture()
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_is_mmb_held = event.pressed
			_update_mouse_capture()
		elif event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var dir:float = 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1.0
			if Input.is_key_pressed(KEY_ALT):
				_target_rotation.z -= dir * deg_to_rad(roll_speed)
			elif Input.is_key_pressed(KEY_SHIFT):
				_target_fov = clampf(_target_fov + (dir * fov_speed), _runtime_min_fov, _runtime_max_fov)
			else:
				var zoom_dir:Vector3 = global_transform.basis.z.normalized() * (dir * move_speed * 0.1)
				_target_pan_offset += zoom_dir
	if event is InputEventMouseMotion:
		if _is_mmb_held and Input.is_key_pressed(KEY_SHIFT):
			var pan_right:Vector3
			var pan_up_or_forward:Vector3
			if lock_horizontal_plane:
				pan_up_or_forward = Vector3(-sin(_current_rotation.y), 0.0, -cos(_current_rotation.y))
				pan_right = Vector3(cos(_current_rotation.y), 0.0, -sin(_current_rotation.y))
			else:
				pan_right = global_transform.basis.x.normalized()
				pan_up_or_forward = global_transform.basis.y.normalized()
			var pan_offset:Vector3 = (-pan_right * event.relative.x + pan_up_or_forward * event.relative.y) * pan_sensitivity
			_target_pan_offset += pan_offset
		elif _is_rmb_held or _is_mmb_held:
			var look_rad:float = deg_to_rad(look_sensitivity)
			_target_rotation.y -= event.relative.x * look_rad
			if not Input.is_key_pressed(KEY_ALT):
				_target_rotation.x = clampf(_target_rotation.x - (event.relative.y * look_rad), -PITCH_LIMIT, PITCH_LIMIT)


func _process(delta:float) -> void:
	if not active:
		return
	var multiplier:float = shift_speed_multiplier if Input.is_key_pressed(KEY_SHIFT) else 1.0
	var key_rot_rad:float = deg_to_rad(key_rotation_speed) * multiplier * delta
	var alt_held:bool = Input.is_key_pressed(KEY_ALT)
	if Input.is_key_pressed(KEY_LEFT):
		if alt_held:
			_target_rotation.z += key_rot_rad
		else:
			_target_rotation.y += key_rot_rad
	if Input.is_key_pressed(KEY_RIGHT):
		if alt_held:
			_target_rotation.z -= key_rot_rad
		else:
			_target_rotation.y -= key_rot_rad
	if not alt_held:
		if Input.is_key_pressed(KEY_UP):
			_target_rotation.x = clampf(_target_rotation.x + key_rot_rad, -PITCH_LIMIT, PITCH_LIMIT)
		if Input.is_key_pressed(KEY_DOWN):
			_target_rotation.x = clampf(_target_rotation.x - key_rot_rad, -PITCH_LIMIT, PITCH_LIMIT)
	var weight:float = clampf(delta * smoothing_speed, 0.0, 1.0)
	_current_rotation.x = lerpf(_current_rotation.x, _target_rotation.x, weight)
	_current_rotation.y = lerpf(_current_rotation.y, _target_rotation.y, weight)
	_current_rotation.z = lerpf(_current_rotation.z, _target_rotation.z, weight)
	global_basis = Basis.from_euler(_current_rotation, EULER_ORDER_YXZ)
	fov = lerpf(fov, _target_fov, weight)
	var pan_step:Vector3 = _target_pan_offset * weight
	_target_pan_offset -= pan_step
	var forward:Vector3
	var right:Vector3
	if lock_horizontal_plane:
		forward = Vector3(-sin(_current_rotation.y), 0.0, -cos(_current_rotation.y))
		right = Vector3(cos(_current_rotation.y), 0.0, -sin(_current_rotation.y))
	else:
		forward = -global_transform.basis.z.normalized()
		right = global_transform.basis.x.normalized()
	var target_dir:Vector3 = Vector3.ZERO
	if Input.is_key_pressed(KEY_W): target_dir += forward
	if Input.is_key_pressed(KEY_S): target_dir -= forward
	if Input.is_key_pressed(KEY_A): target_dir -= right
	if Input.is_key_pressed(KEY_D): target_dir += right
	if Input.is_key_pressed(KEY_E): target_dir += Vector3.UP
	if Input.is_key_pressed(KEY_Q): target_dir -= Vector3.UP
	if target_dir.length_squared() > 0.0:
		target_dir = target_dir.normalized() * move_speed * multiplier
	_current_velocity = _current_velocity.lerp(target_dir, weight)
	var move_step:Vector3 = pan_step + (_current_velocity * delta)
	if _orbit_target != null and not is_instance_valid(_orbit_target):
		_orbit_target = null
	if _orbit_target != null:
		var yp_basis:Basis = Basis.from_euler(Vector3(_current_rotation.x, _current_rotation.y, 0.0), EULER_ORDER_YXZ)
		if move_step.length_squared() > 0.0:
			_orbit_local_offset += yp_basis.inverse() * move_step
		global_position = _get_orbit_pivot(_orbit_target) + (yp_basis * _orbit_local_offset)
	else:
		global_position += move_step
