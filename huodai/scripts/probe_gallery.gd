extends SceneTree

## 全枪册影棚探针（外观优化批产线专用，2026-11-29）：
## 每把枪 5 张标准化图证——进场腰射（实战取景）+ 冻结摆拍右侧/左侧/顶视/
## 前 3/4 四机位，合距按枪根 AABB 自适应（手枪到机枪同一套机位不裁切）。
## 与 probe_shot 的关系：probe_shot 是全站大巡检（≈5 分钟 305s 健身全程），
## 本探针只管逐枪美照，门禁逐轮单枪快拍（≈10s）不背全站负担。
## 摆拍协议照 probe_shot 冻结摆枪架先例（set_process(false) + hud 隐藏 +
## holder 直摆 + _wait_draw 对齐真实绘制再抓帧）。
## 环境变量：HD_GALLERY_GUNS="mcxlt,mp5" 子集快拍；缺省=全册 28 把。
## stdout 汇总（门禁判据——退出码恒 0 无意义，数 IMG 行）：
##   [gallery] IMG <abs path>
##   [gallery] GUN <gid> ok=<n>/5
##   [gallery] DONE saved=<m>
## 运行：/Applications/Godot.app/Contents/MacOS/Godot --path huodai \
##       --audio-driver Dummy -s res://scripts/probe_gallery.gd
## 存档隔离照 probe_shot v2（probe 档 + bak 自愈 + 收尾还原），真实档零接触。

const WATCHDOG_SEC := 280.0
const GUNS := ["mk4", "m4a1", "akm", "scarh", "mp5", "p90", "uzi", "vector",
		"mp7", "m14", "m250", "smg", "rifle", "shotgun", "pistol", "sniper",
		"asval", "k416", "an94", "sr25", "k437", "qcq171", "tenglong",
		"ash12", "qjb201", "mcxlt", "m3", "ar57", "fs12", "awm", "mk47"]
## 视场半角正切（75° 垂直 fov 假设）——AABB 合距用
const HALF_FOV_TAN := 0.767

var _m
var _done := false
var save_bak := ""
var saved := 0
var gun_ok := 0


func frames(n: int) -> void:
	for i in n:
		await process_frame


## 等一帧真实绘制完成再抓帧（照 probe_shot _wait_draw：遮挡/卡顿机上
## get_image() 会读到上一段残帧）
func _wait_draw() -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw


func _watchdog() -> void:
	var deadline := Time.get_ticks_msec() + int(WATCHDOG_SEC * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await create_timer(5.0).timeout
		if _done:
			return
	if _done:
		return
	print("[gallery] 看门狗超时（%.0fs 未跑完）——还原存档退出" % WATCHDOG_SEC)
	_restore_save()
	quit(1)


func _restore_save() -> void:
	var gp := ProjectSettings.globalize_path(HDData.SAVE_PATH)
	if FileAccess.file_exists(gp):
		DirAccess.remove_absolute(gp)
	if save_bak != "":
		DirAccess.rename_absolute(save_bak, gp)


## 截图统一出口：headless 无渲染目标跳过（照 probe_shot 同款防挂起）；
## 窗口模式存 PNG 后打 IMG 行（门禁数行判过）
func _shot(path: String) -> bool:
	if _m != null and _m.hud != null and _m.hud.menu_visible:
		_m.hud.hide_menu()
	if root.get_texture() == null:
		print("[gallery] SKIP %s（headless 无渲染目标）" % path)
		return false
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("[gallery] SKIP %s（渲染目标无图像）" % path)
		return false
	var gp := ProjectSettings.globalize_path(path)
	img.save_png(gp)
	saved += 1
	gun_ok += 1
	print("[gallery] IMG %s" % gp)
	return true


## 冻结摆拍机位：dist 拉近距离 / lift 垂直 / xoff 横向偏置 / yaw 绕 Y /
## pitch 绕 X（腾龙 ⑱ 段实测参数泛化：右侧=-78°，左侧=+78°，
## 顶视=pitch 62°，3/4=yaw -40°）
func _pose(h: Node3D, dist: float, lift: float, xoff: float,
		yaw: float, pitch := 5.0) -> void:
	_m.guns._ads = 0.0
	_m.player.ads = 0.0
	h.position = Vector3(xoff, lift, -dist)
	h.rotation_degrees = Vector3(pitch, yaw, 0)


## 枪根全体 MeshInstance3D 的 holder 局部合成 AABB（栈循环——递归 lambda
## 是解析错；分件/GLB 树通吃，中间节点缩放已并入变换）
func _gun_aabb(holder: Node3D) -> AABB:
	var total := AABB()
	var first := true
	var stack: Array = [[holder, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var top: Array = stack.pop_back()
		var node: Node = top[0]
		var xf: Transform3D = top[1]
		if node is Node3D:
			var n3 := node as Node3D
			xf = xf * n3.transform
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh != null:
				var wx: AABB = xf * mi.mesh.get_aabb()
				if first:
					total = wx
					first = false
				else:
					total = total.merge(wx)
		for c in node.get_children():
			stack.append([c, xf])
	return total


## 单枪五连拍：进场腰射 + 冻结摆拍四机位。返回成功张数
func _shoot_gun(gid: String) -> int:
	if not _m.stash.guns_owned.has(gid):
		_m.stash.guns_owned.append(gid)   # 摆拍直拥（收尾还原真实存档）
	_m.stash.loadout = {"primary": gid, "secondary": "pistol"}
	_m._enter_range()
	await frames(35)
	_m.player.recoil_pitch = 0.0
	_m.player.recoil_yaw = 0.0
	await frames(2)
	await _wait_draw()
	await _shot("res://out/gal_%s_hip.png" % gid)

	# 冻结摆拍段：主循环停、HUD 收、holder 直摆四机位（收尾复原）
	_m.set_process(false)
	_m.hud.visible = false
	var g: Dictionary = _m.guns._cur_gun()
	var h: Node3D = g["holder"]
	var pos0: Vector3 = h.position
	var rot0: Vector3 = h.rotation_degrees
	var ab := _gun_aabb(h)
	var fit := clampf(ab.size.length() * 0.8 / (2.0 * HALF_FOV_TAN),
			0.24, 0.70)
	var lift := clampf(-ab.get_center().y, -0.25, 0.15)
	_pose(h, fit, lift, 0.06, -78.0)
	await frames(2)
	await _wait_draw()
	await _shot("res://out/gal_%s_side_r.png" % gid)
	_pose(h, fit, lift, -0.06, 78.0)
	await frames(2)
	await _wait_draw()
	await _shot("res://out/gal_%s_side_l.png" % gid)
	_pose(h, fit * 0.6, -0.18, 0.0, 0.0, 70.0)
	await frames(2)
	await _wait_draw()
	await _shot("res://out/gal_%s_top.png" % gid)
	_pose(h, fit * 0.9, lift, 0.02, -40.0, 8.0)
	await frames(2)
	await _wait_draw()
	await _shot("res://out/gal_%s_quarter.png" % gid)
	h.position = pos0
	h.rotation_degrees = rot0
	_m.hud.visible = true
	_m.set_process(true)
	return gun_ok


func _initialize() -> void:
	_watchdog()
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(
				DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
		DisplayServer.window_set_title(
				"烽火地带 · 枪械影棚探针（请勿关闭）")
	auto_accept_quit = false
	# 存档隔离 v2（照 probe_shot：probe 档 + bak 自愈 + 收尾还原）
	HDData.SAVE_PATH = "user://huodai_save_probe.json"
	var save := HDData.SAVE_PATH
	var gp0 := ProjectSettings.globalize_path(save)
	if FileAccess.file_exists(gp0 + ".probe_bak"):
		if FileAccess.file_exists(gp0):
			DirAccess.remove_absolute(gp0)
		DirAccess.rename_absolute(gp0 + ".probe_bak", gp0)
	if FileAccess.file_exists(save):
		save_bak = gp0 + ".probe_bak"
		if FileAccess.file_exists(save_bak):
			DirAccess.remove_absolute(save_bak)
		DirAccess.rename_absolute(gp0, save_bak)
	DirAccess.make_dir_recursive_absolute("res://out")
	var main = load("res://main.tscn").instantiate()
	_m = main
	root.add_child(main)
	print("[gallery] 影棚探针启动：存档已备份、main.tscn 已入树")
	await frames(30)
	# 鼠标事件隔离（照 probe_shot：跑批期间桌面真实点击会读成开火/开镜）
	for act_off in ["hd_fire", "hd_scope"]:
		if InputMap.has_action(act_off):
			InputMap.action_erase_events(act_off)
	_m.stash.tutorial_done = true

	var todo: Array = GUNS
	var src := ""
	for ua_v in OS.get_cmdline_user_args():
		var ua := str(ua_v)
		if ua.begins_with("--guns="):
			src = ua.substr(7)
	if src == "":
		src = OS.get_environment("HD_GALLERY_GUNS")
	if src != "":
		todo = []
		for part in src.split(",", false):
			var gid := part.strip_edges()
			if GUNS.has(gid):
				todo.append(gid)
	print("[gallery] 计划拍摄 %d 把：%s" % [todo.size(), ", ".join(todo)])
	for gid_v in todo:
		var gid := str(gid_v)
		gun_ok = 0
		await _shoot_gun(gid)
		print("[gallery] GUN %s ok=%d/5" % [gid, gun_ok])
	# 让最后一张图排出绘制队列再收尾
	await frames(5)
	print("[gallery] DONE saved=%d" % saved)
	_restore_save()
	_done = true
	quit(0)
