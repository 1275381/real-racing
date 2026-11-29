# 回归：自动导航规划——无路不再退化直线冲刺（穿楼卡死事故）、终点吸附
# 连通节点（体育馆断头匝道孤段）、楼本体 POI 终点回退可行点、起步掉头不倒车。
# 纯规划断言为主 + 一段短程实驾，headless 快跑。
extends SceneTree

var game
var fm
var ok_all := true

func frames(n: int) -> void:
	for i in n:
		await process_frame

func check(cond: bool, label: String) -> void:
	print("[nv] %s ... %s" % [label, "OK" if cond else "FAIL"])
	if not cond:
		ok_all = false

func _initialize() -> void:
	OS.set_environment("RR_SETTINGS_PATH", "user://rr_settings_probe_nav.cfg")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(
			"user://rr_settings_probe_nav.cfg"))
	var scene: PackedScene = load("res://scenes/main.tscn")
	game = scene.instantiate()
	root.add_child(game)
	await frames(12)
	fm = game.freeroam
	game.npc_solid = false
	game.enter_roam()
	await frames(20)

	# ================= ① 全 POI：路线非空且 ≥2 点（杜绝直线冲刺退化） =================
	var starts := [Vector2(180.0, 300.0), Vector2(1650.0, 460.0)]
	var all_ok := true
	var gym_ok := false
	var tower_ok := false
	for st in starts:
		for poi in game.hud.nav_pois():
			var r: PackedVector2Array = fm.nav_route(st, poi["pos"])
			if r.size() < 2:
				all_ok = false
				print("[nv] 退化路线：%s from (%.0f,%.0f) size=%d" % [
						poi["label"], st.x, st.y, r.size()])
			if str(poi["label"]) == "云湖体育馆" and r.size() >= 6:
				gym_ok = true
			if str(poi["label"]) == "双辉双子塔" and r.size() >= 2:
				tower_ok = tower_ok or true
	check(all_ok, "全部 POI × 双起点：路线非空且 ≥2 点（无直线冲刺）")
	check(gym_ok, "体育馆：吸附连通节点后路线成立（原断头匝道孤段无路）")

	# ================= ② 楼本体 POI：终点回退到可行点 =================
	var r_t: PackedVector2Array = fm.nav_route(Vector2(180.0, 300.0), Vector2(450.0, 116.0))
	var end_t: Vector2 = r_t[r_t.size() - 1]
	check(not fm._nav_point_blocked(end_t),
			"双子塔终点可行（回退点 (%.0f,%.0f) 不嵌障碍）" % [end_t.x, end_t.y])
	check(end_t.distance_to(Vector2(450.0, 116.0)) < 80.0,
			"回退点离楼心 %.0fm（应 <80 就近停靠）" % end_t.distance_to(Vector2(450.0, 116.0)))

	# ================= ③ 短程实驾：前进驾驶不掉进倒车循环 =================
	game.player.veh.place_at({"pos": Vector3(180.0, 0.0, 300.0),
			"heading": 0.0, "idx": null})
	game.nav_dest = Vector2(34.0, 34.0)
	game.nav_dest_label = "配件店"
	game._nav_start()
	check(game.nav_on, "导航启动")
	var v = game.player.veh
	var max_fwd := 0.0
	for i in int(20.0 * 60.0):
		game._now_s += 1.0 / 60.0
		game._step_sim(1.0 / 60.0)
		if not game.nav_on:
			break
		max_fwd = maxf(max_fwd, v.vf)
	var moved: float = Vector2(v.pos.x, v.pos.z).distance_to(Vector2(180.0, 300.0))
	check(moved > 40.0, "20s 内实驾推进 %.0fm（非原地卡滞）" % moved)
	check(max_fwd > 5.0, "出现前进车速 %.1fm/s（掉头生效，非全程倒车）" % max_fwd)

	print("[nv] %s" % ("PASS" if ok_all else "FAIL"))
	quit(0 if ok_all else 1)
