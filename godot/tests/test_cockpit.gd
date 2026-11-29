# 回归：程序化内饰 + 车内相机档位——内饰节点/眼点、方向盘联动确定性、
# 玻璃只作用玩家车、切档 near 面与玻璃还原、换车型后内饰重建稳定。
# 探针约定照 test_aero.gd：RR_SETTINGS_PATH 隔离存档 + 出场先 exit_roam 回库；
# 漫游段 npc_solid=false（防 NPC 追尾→通缉→被捕重置现场）。
extends SceneTree

const DT := 0.005

var game
var ok_all := true


func frames(n: int) -> void:
	for i in n:
		await process_frame


func check(cond: bool, label: String) -> void:
	print("[cockpit] %s ... %s" % [label, "OK" if cond else "FAIL"])
	if not cond:
		ok_all = false


## 收集子树里激活材质名为 GlassDark 的 MeshInstance3D（与 set_cockpit_view 同口径）
func glass_nodes(vis: Node) -> Array:
	var out: Array = []
	var stack: Array = [vis]
	while not stack.is_empty():
		var n = stack.pop_back()
		stack.append_array(n.get_children())
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m = mi.get_active_material(i)
			if m != null and String(m.resource_name) == "GlassDark":
				out.append(mi)
				break
	return out


func _initialize() -> void:
	OS.set_environment("RR_SETTINGS_PATH", "user://rr_settings_probe_cockpit.cfg")
	# 清残留：上一个探针留下的存档不该决定本次结果
	DirAccess.remove_absolute(ProjectSettings.globalize_path(
			"user://rr_settings_probe_cockpit.cfg"))
	var scene: PackedScene = load("res://scenes/main.tscn")
	game = scene.instantiate()
	root.add_child(game)
	await frames(10)
	# 开机即自动 enter_roam：先退回车库再测（同 test_aero 的开场处理）
	game.exit_roam()
	await frames(10)

	# ---- ① 默认车（gt3）内饰节点与眼点 ----
	var vis: CarVisual = game.player.visual
	check(vis.find_child("CockpitDash", true, false) != null
			and vis.find_child("CockpitWheelPivot", true, false) != null,
			"gt3 仪表台/方向盘枢轴节点可寻址")
	check(vis.find_child("CockpitSeatL", true, false) != null
			and vis.find_child("CockpitSeatR", true, false) != null,
			"gt3 左右座椅节点可寻址")
	var hl: float = vis._tree_aabb(vis).size.z * 0.5
	var eye: Vector3 = vis.cockpit_eye_local
	check(eye.y >= 0.8 and eye.y <= 1.5,
			"眼点高度 %.2f ∈ [0.8, 1.5]" % eye.y)
	check(absf(eye.z) < hl,
			"眼点纵向 %.2f 在车长半轴 %.2f 内" % [eye.z, hl])

	# ---- ①b 内饰不得穿出壳体（事故回归：gt3 原生大尾翼曾把度量顶抬高，
	#      头枕/A 柱衬按尾翼高度落位穿出车顶、门板衬凸出车身侧面）----
	var shell: AABB = vis.shell_aabb
	check(shell.size.y > 0.5, "shell_aabb 已缓存（%.2f×%.2f×%.2f）" % [
			shell.size.x, shell.size.y, shell.size.z])
	var roof: float = vis.cabin_roof_y
	check(roof > 0.5, "座舱开口肩线已缓存（%.2f）" % roof)
	var side: float = shell.size.x * 0.5
	var bad_y := 0
	var bad_x := 0
	# 起点乘 vis 变换的逆：抵消车的世界摆放，输出 vis 本地系（与 shell_aabb
	# 同口径——那口缓存自「壳体建完、vis 未摆放/未动画」时刻）
	var stack: Array = [[vis, vis.transform.affine_inverse()]]
	while not stack.is_empty():
		var e: Array = stack.pop_back()
		if e[0] is Node3D:
			e[1] = e[1] * (e[0] as Node3D).transform
		if e[0] is MeshInstance3D:
			var mi := e[0] as MeshInstance3D
			if String(mi.name).begins_with("Cockpit"):
				var ab: AABB = e[1] * mi.get_aabb()
				# 红线：内饰件全线压在座舱开口肩线下（车外一眼可见即穿帮）、
				# |x| 不出壳侧（容差 2cm）
				if ab.position.y + ab.size.y > roof + 0.02:
					bad_y += 1
				if maxf(absf(ab.position.x), absf(ab.position.x + ab.size.x)) \
						> side + 0.02:
					bad_x += 1
		for c in e[0].get_children():
			stack.append([c, e[1]])
	check(bad_y == 0, "内饰件无一高出座舱开口线（违规 %d 个，肩线 %.2f）" % [bad_y, roof])
	check(bad_x == 0, "内饰件无一凸出壳侧（违规 %d 个，壳半宽 %.2f）" % [bad_x, side])

	# ---- ② 方向盘联动确定性：直调 animate，一帧即公式值（联动无滤波器）----
	# ±180° 落在欧拉反解的 atan2 分支切口上（−π 会吐 +π 等价值），直比
	# rotation.z 会假挂——改为枢轴 basis 与「倾角∘自转」复合基的整基比对
	var wp: Node3D = vis.cockpit_wheel_pivot
	check(wp != null, "cockpit_wheel_pivot 缓存成员非空")
	var tilt_x: float = wp.rotation.x
	for pair in [[0.52, -180.0], [-0.52, 180.0], [0.26, -90.0], [0.0, 0.0]]:
		vis.animate(DT, 0.0, pair[0], false)
		var expect := Basis(Vector3(1, 0, 0), tilt_x) \
				* Basis(Vector3(0, 0, 1), deg_to_rad(pair[1]))
		check(wp.basis.is_equal_approx(expect),
				"steer=%+.2f → 盘面整基 = 倾角%.0f°∘自转%.0f°" % [pair[0],
						rad_to_deg(tilt_x), pair[1]])
	check(absf(rad_to_deg(tilt_x - wp.rotation.x)) < 0.01,
			"联动不破坏枢轴 25° 倾角（仍 %.1f°）" % rad_to_deg(wp.rotation.x))
	# 材质分层：皮纹与碳黑都保哑光不吃亮漆（_aero_mats 登记生效）
	var seat_mi: MeshInstance3D = vis.find_child("CockpitSeatL", true, false)
	var seat_mat: BaseMaterial3D = seat_mi.get_active_material(0)
	check(not seat_mat.clearcoat_enabled and seat_mat.roughness > 0.7,
			"座椅皮纹哑光（clearcoat 关 / roughness %.2f）" % seat_mat.roughness)

	# ---- ③ 档位表 + 车内档相机落位 ----
	check(TrackData.CAM_MODES.size() == 4 and TrackData.CAM_MODES[3] == "车内",
			"CAM_MODES 第 4 档为「车内」")
	OS.set_environment("ROAM_SPAWN", "0,20,0")   # 出生在 x=0 南北向街道
	game.npc_solid = false
	game.enter_roam()
	await frames(30)
	check(game.state == 5, "漫游状态（state=5 ROAM）")
	game.cam_mode = 3
	for i in 30:
		game._now_s += 1.0 / 60.0
		game._step_sim(1.0 / 60.0)
		game._sync_visual(game.player, 1.0 / 60.0)
		game._update_camera(1.0 / 60.0)
	check(game.camera.near < 0.1,
			"车内档近裁剪面 %.3f < 0.1（方向盘 0.6m 不被裁）" % game.camera.near)
	var eye_dist: float = game.camera.global_position.distance_to(
			game.player.veh.pos)
	check(eye_dist < 2.5, "相机贴车 %.2fm < 2.5m（真在舱内）" % eye_dist)

	# ---- ④ 玻璃处理只作用玩家车 ----
	var p_glass: Array = glass_nodes(game.player.visual)
	var ai_glass: Array = glass_nodes(game.cars[1].visual)
	check(p_glass.size() > 0 and ai_glass.size() > 0,
			"玩家(gt3)/AI(hyper) 车都有 GlassDark 网格（材质名匹配可寻址）")
	var p_hidden := p_glass.size() > 0 and p_glass.all(func(mi): return not mi.visible)
	var ai_shown := ai_glass.size() > 0 and ai_glass.all(func(mi): return mi.visible)
	check(p_hidden, "车内档玩家车 GlassDark 全部隐藏")
	check(ai_shown, "AI 车 GlassDark 不受影响（外观无回归）")

	# ---- 切回追尾档：near 与玻璃还原 ----
	game.cam_mode = 0
	for i in 10:
		game._now_s += 1.0 / 60.0
		game._step_sim(1.0 / 60.0)
		game._update_camera(1.0 / 60.0)
	check(absf(game.camera.near - 0.8) < 0.01, "切回追尾档近面恢复 0.8")
	var p_restored: bool = glass_nodes(game.player.visual).all(
			func(mi): return mi.visible)
	check(p_restored, "切回追尾档玩家车玻璃还原可见")

	# ---- ⑦ exit_roam 状态复位（评审遗留：玻璃也要查，不只查 near）----
	game.exit_roam()
	await frames(10)
	check(absf(game.camera.near - 0.8) < 0.01,
			"exit_roam 后近面 0.8（float32 存储按容差比）")
	check(glass_nodes(game.player.visual).all(func(mi): return mi.visible),
			"exit_roam 后玻璃还原（车库展台车有窗户）")

	# ---- ⑤ 换 Tripo 整壳车（aigt，无轮骨架走另一条定位路径）----
	game.set_car_model("aigt")
	await frames(5)
	var vis_t: CarVisual = game.player.visual
	check(vis_t.find_child("CockpitDash", true, false) != null
			and vis_t.find_child("CockpitSeatL", true, false) != null,
			"aigt（Tripo 整壳）内饰照建")
	check(vis_t.cockpit_eye_local.y >= 0.8 and vis_t.cockpit_eye_local.y <= 1.5,
			"aigt 眼点高度 %.2f 合理" % vis_t.cockpit_eye_local.y)
	for i in 10:   # animate 10 帧稳定不炸
		vis_t.animate(1.0 / 60.0, 30.0 / 3.6, 0.3, false)

	# ---- ⑥ gt3 加内饰后不侵 test_aero 名字域 ----
	game.set_car_model("gt3")
	await frames(5)
	var vis_g: CarVisual = game.player.visual
	check(vis_g.find_child("WingPivot", true, false) == null
			and vis_g.find_child("WingBlade", true, false) == null,
			"gt3 无 WingPivot/WingBlade（test_aero 名字域未侵入）")
	check(vis_g.find_child("CockpitDash", true, false) != null,
			"gt3 内饰仍在（换车往返无损）")

	print("[cockpit] %s" % ("PASS" if ok_all else "FAIL"))
	quit(0 if ok_all else 1)
