extends TestCase
## Isometric camera of the 3D view: 90° steps, view direction, front walls follow the rotation.


func _view() -> HouseView:
	var v: HouseView = HouseView.new()
	v.setup(EditorController.new(Installation.new_default()))
	v.sync_state()
	return v


func test_rotate_cycles() -> void:
	var v: HouseView = _view()
	for i: int in 4:
		v.rotate_view(1)  # off the tree there is no animation: the turn lands at once
	assert_near(v.yaw_deg, 0.0, 1e-3)
	v.rotate_view(-1)
	assert_near(v.yaw_deg, 270.0, 1e-3)
	v.free()


func test_free_yaw() -> void:
	var v: HouseView = _view()
	v.set_yaw(30.0)
	assert_true(v.view_dir().distance_to(Vector2(-1, -1).normalized().rotated(deg_to_rad(30.0))) < 1e-4)
	v.rotate_view(1)  # from a free angle a 90° step snaps to the next quarter
	assert_near(v.yaw_deg, 90.0, 1e-3)
	v.set_yaw(-30.0)
	assert_near(v.yaw_deg, 330.0, 1e-3)
	v.free()


func test_view_dir_matches_yaw() -> void:
	var v: HouseView = _view()
	assert_true(v.view_dir().distance_to(Vector2(-1, -1).normalized()) < 1e-4, "camera in the south-east")
	v.rotate_view(2)
	assert_true(v.view_dir().distance_to(Vector2(1, 1).normalized()) < 1e-4, "camera in the north-west")
	v.free()


func test_rotate_updates_front_walls() -> void:
	var v: HouseView = _view()
	assert_near(v.wall_alpha(Vector2(0, 0), Vector2(5.5, 0)), 1.0, 1e-6)
	v.rotate_view(2)
	assert_near(v.wall_alpha(Vector2(0, 0), Vector2(5.5, 0)), HouseView.FRONT_WALL_ALPHA, 1e-6)
	v.free()


func test_camera_looks_along_view_dir() -> void:
	var v: HouseView = _view()
	v.fit()
	var fwd: Vector3 = -v.camera.transform.basis.z
	var flat: Vector2 = Vector2(fwd.x, fwd.z).normalized()
	assert_true(flat.distance_to(v.view_dir()) < 1e-3, "camera forward matches view_dir")
	assert_true(fwd.y < -0.4, "camera looks down")
	v.free()
