extends SceneTree

## 全枪册影棚探针（外观优化批产线专用，2026-11-29）：
## 每把枪 5 张标准化图证——进场腰射（实战取景）+ 冻结摆拍右侧/左侧/顶视/
## 前 3/4 四机位，合距按枪根 AABB 自适应（手枪到机枪同一套机位不裁切）。
## 与 probe_shot 的关系：probe_shot 是全站大巡检（≈5 分钟 305s 健身全程），
## 本探针只管逐枪美照，门禁逐轮单枪快拍（≈10s）不背全站负担。
## 摆拍协议照 probe_shot 冻结摆枪架先例（set_process(false) + hud 隐藏 +
## holder 直摆 + _wait_draw 对齐真实绘制再抓帧）。
## 环境变量：HD_GALLERY_GUNS="mcxlt,mp5" 子集快拍；缺省=全册 28 把。
## 专属配件拍摄（2026-12-20 ASH-12 强化高速旋风导气套件验收）：
##   HD_GALLERY_MODS="cyclone"  拍摄前把配件 id 追加进 stash.m14_mods 并同步
##                              HD_M14_MODS 环境变量（静态枪匠工厂据此挂视觉件）
##   HD_GALLERY_TAG="_kit"      文件名后缀：gal_<gid><tag>_<机位>.png（原厂/改装
##                              两套图并存不互相覆盖；缺省无后缀=原厂图）
##   HD_GALLERY_CLOSEUP=1       加拍近摄 4 机位（前段右侧面/前 3/4 看枪口导气件，
##                              后段右侧面/后下 3/4 看握把弹匣井弹鼓）——对焦点
##                              取 holder 局部可见 AABB，合距/对焦比例见近摄段注释
## stdout 汇总（门禁判据——退出码恒 0 无意义，数 IMG 行）：
##   [gallery] IMG <abs path>
##   [gallery] GUN <gid> ok=<n>/5（近摄开时 ok=<n>/9）
##   [gallery] DONE saved=<m>
## 注：合成 AABB 只计可见网格（2026-12-20 修：holder 下隐藏占位网格曾把合距
## 撑大 1.4×）——同枪图证与 2026-12-20 之前的旧图相比会更大更居中
## 运行：/Applications/Godot.app/Contents/MacOS/Godot --path huodai \
##       --audio-driver Dummy -s res://scripts/probe_gallery.gd
## 存档隔离照 probe_shot v2（probe 档 + bak 自愈 + 收尾还原），真实档零接触。

const WATCHDOG_SEC := 280.0
const GUNS := ["mk4", "m4a1", "akm", "scarh", "mp5", "p90", "uzi", "vector",
		"mp7", "m14", "m250", "smg", "rifle", "shotgun", "pistol", "sniper",
		"asval", "k416", "an94", "sr25", "k437", "qcq171", "tenglong",
		"ash12", "qjb201", "mcxlt", "m3", "ar57", "fs12", "awm", "mk47", "kc17"]
## 视场半角正切（75° 垂直 fov 假设）——AABB 合距用
const HALF_FOV_TAN := 0.767

var _m
var _done := false
var save_bak := ""
var saved := 0
var gun_ok := 0
var shots_planned := 5          # 单枪计划张数（5 常规 / 9 含近摄）
var _mods: Array = []           # HD_GALLERY_MODS：拍摄时挂的专属配件 id
var _tag := ""                  # HD_GALLERY_TAG：文件名后缀
var _closeup := false           # HD_GALLERY_CLOSEUP：是否加拍近摄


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
	_pose_focus(h, dist, lift, xoff, yaw, pitch, Vector3.ZERO)


## 带对焦点的摆拍：focus 是 holder 局部坐标里要看清的点（枪根局部 AABB 内
## 取），旋转变换后整体抵消——对焦点落在相机空间 (xoff, lift, -dist)，深度
## 精确等于 dist（只抵 x/y 不抵 z 的话斜机位会多出 |q.z| 的距离，拉不近）
func _pose_focus(h: Node3D, dist: float, lift: float, xoff: float,
		yaw: float, pitch: float, focus: Vector3) -> void:
	_m.guns._ads = 0.0
	_m.player.ads = 0.0
	var rot := Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), 0.0))
	h.position = Vector3(xoff, lift, -dist) - (rot * focus)
	h.rotation_degrees = Vector3(pitch, yaw, 0)


## 枪根全体「可见」MeshInstance3D 的合成 AABB，**含 holder 自身变换**——即
## 摆拍前 hip 位姿下的相机空间包围盒：常规机位的合距（只用尺寸）与 lift
## （中心高度抬到画面里）沿用此口径。隐藏件不计：holder 下常驻 vis=false 的
## 占位网格（动画匣盒/枪口光斑球，后者在枪口前 0.7 处）会把 AABB 撑到枪外
## ——2026-12-20 实测 ASH-12 合距被撑大 1.4×（枪在画面里偏小）
func _gun_aabb(holder: Node3D) -> AABB:
	return _aabb_walk(holder, true)


## 同上但不含 holder 自身变换 = holder 局部坐标的枪身包围盒（近摄对焦点用：
## z 轴枪口端为最小 z，机匣/握把/弹匣沿 z 向枪托展开）
func _gun_local_aabb(holder: Node3D) -> AABB:
	return _aabb_walk(holder, false)


func _aabb_walk(top_node: Node3D, include_self: bool) -> AABB:
	var total := AABB()
	var first := true
	var stack: Array = [[top_node, Transform3D.IDENTITY, false]]
	while not stack.is_empty():
		var top: Array = stack.pop_back()
		var node: Node = top[0]
		var xf: Transform3D = top[1]
		var hidden: bool = top[2]
		if node is Node3D:
			var n3 := node as Node3D
			if node != top_node or include_self:
				xf = xf * n3.transform
			if not n3.visible:
				hidden = true
		if node is MeshInstance3D and not hidden:
			var mi := node as MeshInstance3D
			if mi.mesh != null:
				var wx: AABB = xf * mi.mesh.get_aabb()
				if first:
					total = wx
					first = false
				else:
					total = total.merge(wx)
		for c in node.get_children():
			stack.append([c, xf, hidden])
	return total


## 输出路径：gal_<gid><后缀>_<机位>.png（后缀见 HD_GALLERY_TAG）
func _out_path(gid: String, k: String) -> String:
	return "res://out/gal_%s%s_%s.png" % [gid, _tag, k]


## 单枪连拍：进场腰射 + 冻结摆拍四机位（近摄开时再加 4 机位）。返回成功张数
func _shoot_gun(gid: String) -> int:
	shots_planned = 9 if _closeup else 5
	if not _m.stash.guns_owned.has(gid):
		_m.stash.guns_owned.append(gid)   # 摆拍直拥（收尾还原真实存档）
	# 专属配件（HD_GALLERY_MODS）：追加解锁态并同步环境变量——静态枪匠工厂
	# _ar_build 读 HD_M14_MODS 挂视觉件（照 main._sync_m14_mods_env；探针存档
	# 隔离，收尾 _restore_save 还原真实档）
	for mid in _mods:
		if not _m.stash.m14_mods.has(mid):
			_m.stash.m14_mods.append(mid)
	_m._sync_m14_mods_env()
	_m.stash.loadout = {"primary": gid, "secondary": "pistol"}
	_m._enter_range()
	await frames(35)
	_m.player.recoil_pitch = 0.0
	_m.player.recoil_yaw = 0.0
	await frames(2)
	await _wait_draw()
	await _shot(_out_path(gid, "hip"))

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
	await _shot(_out_path(gid, "side_r"))
	_pose(h, fit, lift, -0.06, 78.0)
	await frames(2)
	await _wait_draw()
	await _shot(_out_path(gid, "side_l"))
	# 顶视取景（2026-12-21 ASH-12 弹鼓套件独立终审「俯视图里弹鼓被机匣完全挡住且
	# 被画框下沿裁掉」）：挂了专属配件、且枪身局部包围盒底下探过 -0.15（holder
	# 尺；ASH-12 原厂匣底 -0.140 不触发，60 发弹鼓贴弹匣井时 -0.158 触发——2026-12-21
	# 用户定案弹鼓贴井后鼓底比吊在输弹塔下时高了 0.03，阈值由 -0.17 收到 -0.15，
	# 否则卡在鼓底之上、顶视退回贴身机位、整鼓被裁在画外）时改用「整枪入画」
	# 的 55° 俯拍、绕枪斜 30°——弹鼓盘面法线朝枪身横向：正俯拍下盘面侧立、只
	# 露两道轮缘弧，斜 30° 才看得到鼓面；贴身 70° 俯拍则整鼓被裁在画外。合距
	# 按包围盒在 55° 俯角下的屏向投影反算，对焦点取包围盒中心。其余枪沿用原机位
	# 零改动
	# 「挂了专属配件」按本枪算（2026-12-21 主会话复核）：HD_GALLERY_MODS 对多枪
	# 连拍里的每一把都生效，_mods 非空不代表这把枪挂了件——只有 _mods 里有 id
	# 落在该枪专属表（Guns.mods_of_gun）才算；没有专属表的枪（asval/mk47…）恒走
	# 原机位
	var own_mod := false
	for mid in _mods:
		if Guns.mods_of_gun(gid).has(str(mid)):
			own_mod = true
	var lab := _gun_local_aabb(h)
	if own_mod and lab.position.y < -0.15:
		# 合距/抬升按「包围盒 8 角投影」反算：相机近（≈0.6m）透视强，枪尾离相机近、
		# 投影下沉——按中心对焦会整枪下坠出画。合距取 8 角投影纵向半幅 ≤392px 的最小
		# 值，抬升取投影上下沿对称的解
		var trot := Basis.from_euler(Vector3(deg_to_rad(55.0), deg_to_rad(30.0), 0.0))

		var tctr: Vector3 = lab.get_center()
		var tcs: Array[Vector3] = []
		for i in 8:
			tcs.append(trot * (lab.position + Vector3(lab.size.x * float(i & 1),
					lab.size.y * float((i >> 1) & 1), lab.size.z * float((i >> 2) & 1)) - tctr))
		var tpx: float = 405.0 / HALF_FOV_TAN
		var tdt := 0.95
		var tlift := 0.0
		var tdi := 40
		while tdi <= 95:
			var td := float(tdi) * 0.01
			var ttop := -1e9
			var tbot := 1e9
			var tit := 0.0
			var tib := 0.0
			for c in tcs:
				var tiz: float = 1.0 / (td - c.z)
				var v: float = c.y * tiz
				if v > ttop:
					ttop = v
					tit = tiz
				if v < tbot:
					tbot = v
					tib = tiz
			var tlv: float = -(ttop + tbot) / (tit + tib)
			if (ttop + tlv) * tit * tpx <= 392.0:
				tdt = td
				tlift = tlv
				break
			tdi += 1
		# 参数序照 _pose_focus 签名 (dist, lift, xoff, yaw, pitch, focus)：yaw 30° / pitch 55°，
		# 与上面 trot 的一致（2026-12-21 代码复审：此前写反成 yaw 0° / pitch 30°，实拍是从枪尾
		# 正后方看，合距/抬升却按 55°/30° 反算——机位与构图两边不对齐）
		_pose_focus(h, tdt, tlift, 0.0, 30.0, 55.0, tctr)

	else:
		_pose(h, fit * 0.6, -0.18, 0.0, 0.0, 70.0)
	await frames(2)
	await _wait_draw()
	await _shot(_out_path(gid, "top"))
	_pose(h, fit * 0.9, lift, 0.02, -40.0, 8.0)
	await frames(2)
	await _wait_draw()
	await _shot(_out_path(gid, "quarter"))
	if _closeup:
		# 近摄四机位：对焦点取 holder 局部可见 AABB（z 轴枪口端为最小 z；ASH-12
		# 原厂 z -0.456..+0.227 / y -0.14..+0.09），深度精确等于合距——
		#   前段（合距 fit×0.52 再 ×0.62/×0.78）：护木前端与制退器之间的裸管段
		#     只有 ~0.05 holder 尺，拉近才看得清导气件；焦点 12% 处、高度取
		#     AABB 65%（枪管轴在包络上部）；右侧面平视 + 前 3/4
		#   后段（合距 fit×0.52 / ×1.15）：握把/弹匣井/弹鼓（78%）；AABB 随弹鼓
		#     下垂自动变高、焦点跟着下移；右侧面平视 + 后 3/4 压低 20° 仰拍
		var cu := clampf(fit * 0.52, 0.11, 0.32)
		var lb := _gun_local_aabb(h)
		var z0: float = lb.position.z
		var front := Vector3(0.0, lb.position.y + lb.size.y * 0.65,
				z0 + lb.size.z * 0.12)
		var rear := Vector3(0.0, lb.get_center().y - lb.size.y * 0.12,
				z0 + lb.size.z * 0.78)
		_pose_focus(h, cu * 0.62, 0.0, 0.0, -78.0, 5.0, front)
		await frames(2)
		await _wait_draw()
		await _shot(_out_path(gid, "cu_front_side"))
		_pose_focus(h, cu * 0.78, 0.0, 0.0, -40.0, 12.0, front)
		await frames(2)
		await _wait_draw()
		await _shot(_out_path(gid, "cu_front_quarter"))
		_pose_focus(h, cu, 0.0, 0.0, -78.0, 5.0, rear)
		await frames(2)
		await _wait_draw()
		await _shot(_out_path(gid, "cu_rear_side"))
		_pose_focus(h, cu * 1.15, 0.0, 0.0, 150.0, -20.0, rear)
		await frames(2)
		await _wait_draw()
		await _shot(_out_path(gid, "cu_rear_quarter"))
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
	# 专属配件拍摄三开关（见文件头；环境变量——工作流沙箱 world.run 只能传
	# 固定 argv，用 /usr/bin/env VAR=… Godot … 注入）
	for mv in OS.get_environment("HD_GALLERY_MODS").split(",", false):
		var mid := str(mv).strip_edges()
		if mid != "" and not _mods.has(mid):
			_mods.append(mid)
	_tag = OS.get_environment("HD_GALLERY_TAG")
	_closeup = OS.get_environment("HD_GALLERY_CLOSEUP") == "1"
	print("[gallery] 计划拍摄 %d 把：%s" % [todo.size(), ", ".join(todo)])
	print("[gallery] 配件拍摄：mods=[%s] tag=\"%s\" closeup=%s" % [
			", ".join(_mods), _tag, "on" if _closeup else "off"])
	for gid_v in todo:
		var gid := str(gid_v)
		gun_ok = 0
		await _shoot_gun(gid)
		print("[gallery] GUN %s ok=%d/%d" % [gid, gun_ok, shots_planned])
	# 让最后一张图排出绘制队列再收尾
	await frames(5)
	print("[gallery] DONE saved=%d" % saved)
	_restore_save()
	_done = true
	quit(0)
