class_name HDTargets
extends Node3D
## 烽火地带 —— 室内靶馆靶道（3 条 ×2 靶）。
## 2026-10-31 靶场 2.0（用户四连需求）：① 假人带血量（DUMMY_HP=100，打空
## 才倒、自动立起时回满血——不再一打就倒）；② 移动靶四模式可调（G 键循环
## 慢/中/快/随机——随机=每 1~2.2s 随机换移速）；③ 靶距三道统一可调
## 1~200m（T/Y 键 ±5m，分值=靶距米数）；④ 馆体拉深 210m 配合远距靶道。
## 移动靶=左右平移（2026-10-31 用户定案「平移不是摆动」）：滑轨式横移
## ±0.95m、比固定靶后退 3.5m（同 z 错开——相邻道平移假人永不互穿），
## 底座圆盘随假人同移（滑车观感）+ 脚下钢轨视觉件。
## 假人=人形训练假人（头/躯干/双臂/腿+底座，胸口靶环保留计分视觉锚），
## 站馆内地坪（root.y = 馆心 + HALL_FLOOR_Y）；倒靶绕脚底后仰；
## 倒地途中/倒地不判定。

signal score_changed(score: int)
signal dummy_hit(hp_left: float, killed: bool)   # 命中反馈（main 接 hitmark/播报）

const LANE_DX := [-6.0, 0.0, 6.0]       # 三条射击位横向间距（2026-11-01 用户定案：假人分远点、馆收窄）
const FIRE_DZ := 11.0                   # 射击线在馆心 +Z 侧的距离
const FIXED_DX := -0.6                  # 固定靶在道内左偏
const SWING_DX := 0.6                   # 移动靶滑轨中心在道内右偏
const SWING_AMP := 0.95                 # 移动靶左右平移半幅（m，滑轨全长 1.9m）
const SWING_DEPTH := 3.5                # 移动靶比固定靶后退（m，同 z 错开防互穿）
const AUTO_RISE := 1.9                  # 倒靶 1.9s 后自动立起
const FALL_TIME := 0.28                 # 倒下动画时长
const RISE_TIME := 0.3                  # 立起动画时长
const POST_H := 0.0                     # 假人 pivot=脚底（旧立杆吊点已废）
const MIN_HIT_D := 0.1                  # 贴脸忽略（与网页版 t>0.1 同源）
## 假人命中盒（pivot 本地=脚底原点：覆盖腿到头全身 1.55m 的保守 AABB，
## 躯干/头为主——2026-10-31 假人改版随假人全身重新标定）
const HIT_C := Vector3(0.0, 0.85, 0.0)
const HIT_H := Vector3(0.26, 0.72, 0.12)
## 血量 / 靶距 / 移动（2026-10-31 需求 ①②③；2026-11-01 平板控制升级）
const DUMMY_HP := 100.0                 # 用户定案「至少 100 血」
const DIST_MIN := 1.0                   # 固定靶距下限（m）
const DIST_MAX := 200.0                 # 固定靶距上限（m）——馆深 210m 的内界
const DIST_STEP := 5.0                  # T/Y 每按一次 ±5m
const DIST_DEF := 25.0                  # 默认靶距
const MOVER_PRESETS := [25.0, 50.0, 75.0]   # 移动靶三档靶距（平板按钮，用户定案）
const SWING_MODE_NAMES := ["慢速", "中速", "快速", "随机"]
const SWING_MODE_PERIOD := [3.4, 2.0, 1.0]   # 模式 0/1/2 平移周期（s）；3=随机
## CQB 房内假人（相对馆心 x/z，房间矩形见 HDData.CQB_*；hd_world 建房）：
## 3 个面朝西门口的近距靶，调固定/移动靶距都不动，计分 = 距射击线实际米数
const CQB_DUMMIES := [Vector2(8.6, 4.8), Vector2(10.9, 6.8), Vector2(8.9, 9.8)]

var score: int = 0
var best: int = 0
var range_dist := DIST_DEF              # 当前固定靶距（三道统一）
var mover_dist := 25.0                  # 当前移动靶距（滑条 1~200，快捷 25/50/75）
var swing_mode := 1                     # 0 慢 / 1 中 / 2 快 / 3 随机
var armor_lv := 1                       # 假人护甲 1~6 级（2026-11-01 用户需求）
var dummy_hp_max := 100.0               # 假人血量上限 100~800（同上）
var tablet_pos := Vector3.ZERO          # 射击台平板世界坐标（近距交互判定）

var _hall_c: Vector3 = Vector3.ZERO
var _targets: Array = []   # {root,pivot,lane,swing,dist,ph,r_per,r_t,hp,alive,down_t,rise_t}
var _rails: Array = []     # 移动靶钢轨（随移动靶距重摆）
var _tablet: MeshInstance3D
var _m_post: StandardMaterial3D
var _m_board: StandardMaterial3D
var _m_ring: StandardMaterial3D
var _m_heart: StandardMaterial3D
var _m_head: StandardMaterial3D      # 白色头壳（三角洲训练假人）
var _m_accent: StandardMaterial3D    # 三角洲蓝点缀（护耳带/肩标/靴帮）
var _m_steel_lt: StandardMaterial3D  # 亮钢（底座盘/滑轨——旧深灰钢提亮）


func build(hall_center: Vector3) -> void:
	for tg in _targets:
		(tg["root"] as Node3D).queue_free()
	_targets.clear()
	for r in _rails:
		(r as Node3D).queue_free()
	_rails.clear()
	score = 0
	_hall_c = hall_center
	_ensure_mats()
	var fixed_z := _hall_c.z + FIRE_DZ - range_dist
	var mover_z := _hall_c.z + FIRE_DZ - mover_dist - SWING_DEPTH
	var floor_y: float = _hall_c.y + HDData.HALL_FLOOR_Y
	for lane in 3:
		_make_target(_hall_c.x + LANE_DX[lane] + FIXED_DX, floor_y, fixed_z, lane, false)
		_make_target(_hall_c.x + LANE_DX[lane] + SWING_DX, floor_y, mover_z, lane, true)
		# 移动靶钢轨（平移视觉锚：亮钢低轨 + 两端橙警示帽，贴地 3cm）
		var rail := MeshInstance3D.new()
		var rm2 := BoxMesh.new()
		rm2.size = Vector3(SWING_AMP * 2.0 + 0.9, 0.06, 0.12)
		rm2.material = _m_steel_lt
		rail.mesh = rm2
		rail.position = Vector3(_hall_c.x + LANE_DX[lane] + SWING_DX,
				floor_y + 0.03, mover_z)
		add_child(rail)
		_rails.append(rail)
		for ex2 in [-1.0, 1.0]:
			var cap := MeshInstance3D.new()
			var cm3 := BoxMesh.new()
			cm3.size = Vector3(0.12, 0.09, 0.15)
			cm3.material = _m_board
			cap.mesh = cm3
			cap.position = Vector3(rail.position.x + ex2 * (SWING_AMP + 0.45),
					floor_y + 0.045, mover_z)
			add_child(cap)
			_rails.append(cap)
	# CQB 房内假人 ×3（房间几何由 hd_world 按 HDData.CQB_* 建；面朝西门口，
	# 计分 = 距射击线实际米数，调靶距不动——见 set_range_dist 的 room 跳过）
	for ci in CQB_DUMMIES.size():
		var dp: Vector2 = CQB_DUMMIES[ci]
		_make_target(_hall_c.x + dp.x, floor_y, _hall_c.z + dp.y, 6 + ci, false, true)
	# 射击台控制平板（2026-11-01：中射位台面，近距按 F 开控制面板）
	tablet_pos = Vector3(_hall_c.x + LANE_DX[1], _hall_c.y + HDData.HALL_FLOOR_Y + 1.03,
			_hall_c.z + FIRE_DZ - 1.0)
	_build_tablet()


## 射击台平板近距判定（站中射位台边即可开面板）
func pad_near(p: Vector3) -> bool:
	return Vector2(p.x - tablet_pos.x, p.z - tablet_pos.z).length() <= 1.8


## 调固定靶距（三道统一 1~200m）：重摆固定假人 + 立起回满血（移动靶/房内假人不动）
func set_range_dist(d: float) -> bool:
	var nd := clampf(d, DIST_MIN, DIST_MAX)
	if is_equal_approx(nd, range_dist):
		return false
	range_dist = nd
	var z_t := _hall_c.z + FIRE_DZ - range_dist
	for tg in _targets:
		if not bool(tg["swing"]) and not bool(tg.get("room", false)):
			(tg["root"] as Node3D).position.z = z_t
			tg["dist"] = range_dist
			_revive(tg)
	return true


## 调移动靶距（滑条 1~200m 任意调，25/50/75 是平板快捷档）：重摆移动
## 假人与钢轨 + 回满血
func set_mover_dist(d: float) -> bool:
	var nd := clampf(d, DIST_MIN, DIST_MAX)
	if is_equal_approx(nd, mover_dist):
		return false
	mover_dist = nd
	var z_t := _hall_c.z + FIRE_DZ - mover_dist - SWING_DEPTH
	for tg in _targets:
		if bool(tg["swing"]):
			(tg["root"] as Node3D).position.z = z_t
			tg["dist"] = mover_dist
			_revive(tg)
	for r in _rails:
		(r as Node3D).position.z = z_t
	return true


## 摆动模式四档循环（G 键）：慢 → 中 → 快 → 随机 → 慢
func cycle_swing_mode() -> void:
	swing_mode = (swing_mode + 1) % SWING_MODE_NAMES.size()


## 调假人护甲（1~6 级，平板按钮）：全体立起回满（新甲新假人）+ 甲板换色
func set_armor_lv(lv: int) -> void:
	armor_lv = clampi(lv, 1, 6)
	for tg in _targets:
		_revive(tg)
	_apply_armor_visual()


## 调假人血量上限（100~800，平板滑条）：全体立起回满
func set_dummy_hp(v: float) -> void:
	dummy_hp_max = clampf(v, 100.0, 800.0)
	for tg in _targets:
		_revive(tg)


## TTK 静态推演（平板/枪械变化时 main 调）：与 on_hit 同一套甲公式，
## 返回 {shots, ttk}；cd 取枪稳定射速（cd_profile 取末档）+ 扳机蓄力
func ttk_sim(dmg: float, ad: float, pen: int, cd: float, delay := 0.0) -> Dictionary:
	var hp := dummy_hp_max
	var armor := float(HDData.ARMOR_CLASSES[armor_lv]["dur"])
	var shots := 0
	while hp > 0.0 and shots < 400:
		var d := dmg
		if armor > 0.0:
			var coef := HDData.pen_coef(pen, armor_lv)
			if armor <= ad:
				var ratio := armor / maxf(ad, 0.01)
				armor = 0.0
				d = d * coef * ratio + d * (1.0 - ratio)
			else:
				armor -= ad
				d = d * coef
		hp -= d
		shots += 1
	return {"shots": shots, "ttk": delay + maxf(0.0, float(shots - 1)) * cd}


func update(dt: float) -> void:
	for tg in _targets:
		var piv: Node3D = tg["pivot"]
		# 移动靶：左右平移（滑轨式 ±SWING_AMP，alive 才移，倒下即停）；
		# 移速由 swing_mode 决定，随机模式 _swing_period 内随机换档——
		# sin 相位累积制：换速率时位置连续不瞬移
		if bool(tg["swing"]) and bool(tg["alive"]):
			var per := _swing_period(tg, dt)
			tg["ph"] = float(tg["ph"]) + dt * TAU / maxf(per, 0.2)
			piv.position.x = SWING_AMP * sin(float(tg["ph"]))
		# 倒下 / 自动立起动画（rotation.x 后仰倒）
		if not bool(tg["alive"]):
			if float(tg["down_t"]) >= 0.0:
				tg["down_t"] = float(tg["down_t"]) + dt
				var kf := minf(float(tg["down_t"]) / FALL_TIME, 1.0)
				piv.rotation.x = -PI * 0.5 * kf
				if float(tg["down_t"]) >= AUTO_RISE + FALL_TIME:
					tg["down_t"] = -1.0
					tg["rise_t"] = 0.0
			elif float(tg["rise_t"]) >= 0.0:
				tg["rise_t"] = float(tg["rise_t"]) + dt
				var kr := minf(float(tg["rise_t"]) / RISE_TIME, 1.0)
				piv.rotation.x = -PI * 0.5 * (1.0 - kr)
				if kr >= 1.0:
					tg["rise_t"] = -1.0
					tg["alive"] = true
					tg["hp"] = dummy_hp_max   # 立起=新假人，血量/甲回满
					tg["armor"] = float(HDData.ARMOR_CLASSES[armor_lv]["dur"])
					piv.rotation.x = 0.0


## 射线命中（与士兵 raycast 同风格）：{"type":"target","i":i,"d":d,"point":...}
## 或 {"type":"","d":max_d,...}；倒地途中/倒地靶不判定
func raycast(from: Vector3, dir: Vector3, max_d: float) -> Dictionary:
	var best_d := max_d
	var best_i := -1
	for i in _targets.size():
		var tg: Dictionary = _targets[i]
		if not bool(tg["alive"]):
			continue
		var root: Node3D = tg["root"]
		var piv: Node3D = tg["pivot"]
		# 世界 → pivot 本地（root 平移 + pivot 横移量；移动靶无旋转——平移制）
		var ox := from.x - (root.position.x + piv.position.x)
		var oy := from.y - (root.position.y + POST_H)
		var oz := from.z - root.position.z
		var lo := Vector3(ox, oy, oz)
		var ld := dir
		# 对命中 AABB（中心 HIT_C 半 HIT_H）做平板求交
		var t0 := 0.0
		var t1 := best_d
		var hit := true
		for ax in 3:
			var o: float = lo[ax]
			var d: float = ld[ax]
			var c: float = HIT_C[ax]
			var h: float = HIT_H[ax]
			if absf(d) < 0.000001:
				if absf(o - c) > h:
					hit = false
					break
				continue
			var ta := (c - h - o) / d
			var tb := (c + h - o) / d
			if ta > tb:
				var tt := ta
				ta = tb
				tb = tt
			t0 = maxf(t0, ta)
			t1 = minf(t1, tb)
			if t0 > t1:
				hit = false
				break
		if not hit or t0 <= MIN_HIT_D or t0 >= best_d:
			continue
		best_d = t0
		best_i = i
	if best_i < 0:
		return {"type": "", "d": max_d, "point": from + dir * max_d}
	return {"type": "target", "i": best_i, "d": best_d, "point": from + dir * best_d}


## 命中扣血（血量+护甲制，2026-11-01）：与士兵 apply_hit 同一套三角洲
## 甲公式（甲伤削耐久/穿透系数入肉/碎甲溢出全额），打空血才倒、计分=
## 该假人自己的靶距米数；未倒发 dummy_hit(hp,false)、打空发 (0,true)
func on_hit(i: int, dmg: float, ad := 0.0, pen := 2) -> void:
	if i < 0 or i >= _targets.size():
		return
	var tg: Dictionary = _targets[i]
	if not bool(tg["alive"]):
		return
	if armor_lv > 0 and float(tg["armor"]) > 0.0:
		var armor_dur := float(tg["armor"])
		var coef := HDData.pen_coef(pen, armor_lv)
		var armor_dmg := maxf(0.0, ad)
		if armor_dur <= armor_dmg:
			# 碎甲溢出（三角洲公式）：被甲吃的份额按穿透系数打折入肉
			var ratio := armor_dur / maxf(armor_dmg, 0.01)
			tg["armor"] = 0.0
			dmg = dmg * coef * ratio + dmg * (1.0 - ratio)
		else:
			tg["armor"] = armor_dur - armor_dmg
			dmg = dmg * coef
	tg["hp"] = maxf(0.0, float(tg["hp"]) - dmg)
	if float(tg["hp"]) > 0.0:
		dummy_hit.emit(float(tg["hp"]), false)
		return
	tg["alive"] = false
	tg["down_t"] = 0.0
	tg["rise_t"] = -1.0
	score += int(round(float(tg.get("dist", range_dist))))
	if score > best:
		best = score
	score_changed.emit(score)
	dummy_hit.emit(0.0, true)


## 重置全场：计分清零 + 全部立起回满血（best 保留为纪录）
func reset_all() -> void:
	score = 0
	score_changed.emit(score)
	for tg in _targets:
		_revive(tg)


## 破片 AoE（2027-01-01 靶场练习雷）：半径内立起假人吃距离衰减伤害，
## 走 on_hit 同一套三角洲甲公式（甲伤=伤害、pen4、击杀计分）——实战雷
## 炸兵同款口径在靶场复现，调甲档/血量直接拿真实数字。返回命中假人数
func aoe_hit(at: Vector3, r: float, dmg0: float) -> int:
	var n := 0
	for i in _targets.size():
		var tg: Dictionary = _targets[i]
		if not bool(tg["alive"]):
			continue
		var root: Node3D = tg["root"]
		var piv: Node3D = tg["pivot"]
		# 胸位：root 地坪 + 1.0m，移动靶随 pivot 横移（与弹道射线同款取位）
		var tc := Vector3(root.position.x + piv.position.x,
				root.position.y + 1.0, root.position.z)
		var d := tc.distance_to(at)
		if d > r:
			continue
		var dm := dmg0 * (1.0 - 0.6 * d / r)
		on_hit(i, dm, dm, 4)
		n += 1
	return n


# ================= 内部 =================

func _revive(tg: Dictionary) -> void:
	tg["alive"] = true
	tg["down_t"] = -1.0
	tg["rise_t"] = -1.0
	tg["hp"] = dummy_hp_max
	tg["armor"] = float(HDData.ARMOR_CLASSES[armor_lv]["dur"])   # 立起=新假人新甲
	(tg["pivot"] as Node3D).rotation = Vector3.ZERO


## 平移周期：定档模式查表；随机模式每 1.0~2.2s 在 0.7~3.4s 重抽
## （速度阶跃、位置连续——换速率不动 sin 相位，不瞬移）
func _swing_period(tg: Dictionary, dt: float) -> float:
	if swing_mode < SWING_MODE_PERIOD.size():
		return SWING_MODE_PERIOD[swing_mode]
	tg["r_t"] = float(tg["r_t"]) - dt
	if float(tg["r_t"]) <= 0.0:
		tg["r_per"] = randf_range(0.7, 3.4)
		tg["r_t"] = randf_range(1.0, 2.2)
	return maxf(float(tg["r_per"]), 0.2)


func _ensure_mats() -> void:
	if _m_post != null:
		return
	_m_post = StandardMaterial3D.new()
	_m_post.albedo_color = Color(0.29, 0.29, 0.27)   # 钢杆
	_m_post.roughness = 0.7
	_m_post.metallic = 0.3
	# 靶建模 2.0（2026-12-26 用户「仿三角洲新靶场，内部要鲜艳」）：做旧米黄换
	# 三角洲训练橙——靶场主视觉，白圈/红心计分锚不变
	_m_board = StandardMaterial3D.new()
	_m_board.albedo_color = Color(0.93, 0.38, 0.10)  # 训练橙
	_m_board.roughness = 0.55
	_m_ring = StandardMaterial3D.new()
	_m_ring.albedo_color = Color(0.95, 0.94, 0.9)    # 白圈
	_m_ring.roughness = 0.6
	_m_heart = StandardMaterial3D.new()
	_m_heart.albedo_color = Color(0.82, 0.16, 0.12)  # 红心（橙底上提饱和）
	_m_heart.roughness = 0.6
	_m_head = StandardMaterial3D.new()
	_m_head.albedo_color = Color(0.9, 0.9, 0.88)     # 白头壳
	_m_head.roughness = 0.5
	_m_accent = StandardMaterial3D.new()
	_m_accent.albedo_color = Color(0.22, 0.48, 0.85) # 三角洲蓝
	_m_accent.roughness = 0.5
	_m_steel_lt = StandardMaterial3D.new()
	_m_steel_lt.albedo_color = Color(0.60, 0.63, 0.67)
	_m_steel_lt.roughness = 0.45
	_m_steel_lt.metallic = 0.55


## 单个假人（靶建模 2.0，2026-12-26 三角洲训练假人风）：亮钢底座盘 + 橙圈 +
## pivot（脚底）+ 双段腿/靴/骨盆/腰带/双段臂/肩球/白头壳护耳带 + 胸口甲板
## （颜色跟护甲级，见 _apply_armor_visual）+ 白圈红心计分锚。
## 骨架高度照旧（命中盒 AABB 中心 0.85 半高 0.72 → 0.13..1.57，视觉件全填进）。
## room=true = CQB 房内靶：root 转 -90° 面朝西门口，dist = 距射击线实际米数
func _make_target(x: float, floor_y: float, z: float, lane: int, swing: bool,
		room := false) -> void:
	var root := Node3D.new()
	root.position = Vector3(x, floor_y, z)
	if room:
		root.rotation.y = -PI * 0.5   # 本体前脸（局部 +Z）→ 世界 -X（门口方向）
	add_child(root)
	# pivot=脚底（倒靶绕脚后仰；移动靶 pivot.position.x 沿轨平移）
	var piv := Node3D.new()
	piv.position = Vector3(0.0, 0.05, 0.0)
	root.add_child(piv)
	# 底座：亮钢圆盘 + 橙圈描边（挂 pivot 下=随假人平移/倒靶随整体绕脚翻）
	var base := MeshInstance3D.new()
	var bm0 := CylinderMesh.new()
	bm0.top_radius = 0.2
	bm0.bottom_radius = 0.24
	bm0.height = 0.05
	bm0.material = _m_steel_lt
	base.mesh = bm0
	base.position = Vector3(0.0, -0.025, 0.0)
	piv.add_child(base)
	var brim := MeshInstance3D.new()
	var brm := TorusMesh.new()
	brm.inner_radius = 0.19
	brm.outer_radius = 0.235
	brm.material = _m_board
	brim.mesh = brm
	brim.position = Vector3(0.0, 0.005, 0.0)
	piv.add_child(brim)
	var m_body: StandardMaterial3D = _m_board     # 本体：训练橙
	var m_joint: StandardMaterial3D = _m_post     # 裤装/颈：深灰
	# 双腿（双段：小腿 + 大腿，脚口橙靴——0.01..0.62）
	for lx in [-0.065, 0.065]:
		var shin := MeshInstance3D.new()
		var sm1 := BoxMesh.new()
		sm1.size = Vector3(0.075, 0.26, 0.09)
		sm1.material = m_joint
		shin.mesh = sm1
		shin.position = Vector3(lx, 0.21, 0.0)
		piv.add_child(shin)
		var thigh := MeshInstance3D.new()
		var tm3 := BoxMesh.new()
		tm3.size = Vector3(0.10, 0.28, 0.115)
		tm3.material = m_joint
		thigh.mesh = tm3
		thigh.position = Vector3(lx, 0.48, 0.0)
		piv.add_child(thigh)
		var boot := MeshInstance3D.new()
		var bm3 := BoxMesh.new()
		bm3.size = Vector3(0.095, 0.08, 0.16)
		bm3.material = _m_accent
		boot.mesh = bm3
		boot.position = Vector3(lx, 0.05, 0.02)
		piv.add_child(boot)
	# 骨盆（0.62..0.76）+ 白腰带
	var pelvis := MeshInstance3D.new()
	var pm2 := BoxMesh.new()
	pm2.size = Vector3(0.3, 0.14, 0.16)
	pm2.material = m_body
	pelvis.mesh = pm2
	pelvis.position = Vector3(0.0, 0.69, 0.0)
	piv.add_child(pelvis)
	var belt := MeshInstance3D.new()
	var bm4 := BoxMesh.new()
	bm4.size = Vector3(0.315, 0.035, 0.17)
	bm4.material = _m_ring
	belt.mesh = bm4
	belt.position = Vector3(0.0, 0.745, 0.0)
	piv.add_child(belt)
	# 躯干（0.76..1.28，上宽下窄两段拼）
	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.34, 0.4, 0.15)
	tm.material = m_body
	torso.mesh = tm
	torso.position = Vector3(0.0, 0.97, 0.0)
	piv.add_child(torso)
	var chest := MeshInstance3D.new()
	var cm2 := BoxMesh.new()
	cm2.size = Vector3(0.42, 0.14, 0.15)
	cm2.material = m_body
	chest.mesh = cm2
	chest.position = Vector3(0.0, 1.22, 0.0)
	piv.add_child(chest)
	# 胸口甲板背心（装甲可视化：颜色 = 当前护甲级色；每假人独立材质，
	# set_armor_lv 时全体换色）
	var vest := MeshInstance3D.new()
	vest.name = "vest"   # 回归按名找（甲板颜色跟护甲级）
	var vm3 := BoxMesh.new()
	vm3.size = Vector3(0.36, 0.36, 0.03)
	var vest_mat := StandardMaterial3D.new()
	vest_mat.albedo_color = HDData.ARMOR_CLASSES[armor_lv]["color"]
	vest_mat.roughness = 0.5
	vm3.material = vest_mat
	vest.mesh = vm3
	vest.position = Vector3(0.0, 1.0, 0.072)
	piv.add_child(vest)
	# 双臂双段垂放（肩球 + 上臂 + 前臂 + 手球，0.62..1.26）
	for ax in [-0.245, 0.245]:
		var shd := MeshInstance3D.new()
		var shm := SphereMesh.new()
		shm.radius = 0.055
		shm.height = 0.11
		shm.material = m_body
		shd.mesh = shm
		shd.position = Vector3(ax, 1.20, 0.0)
		piv.add_child(shd)
		var uparm := MeshInstance3D.new()
		var um := BoxMesh.new()
		um.size = Vector3(0.075, 0.24, 0.09)
		um.material = m_body
		uparm.mesh = um
		uparm.position = Vector3(ax, 1.06, 0.0)
		piv.add_child(uparm)
		var fore := MeshInstance3D.new()
		var fm2 := BoxMesh.new()
		fm2.size = Vector3(0.065, 0.24, 0.08)
		fm2.material = m_body
		fore.mesh = fm2
		fore.position = Vector3(ax, 0.80, 0.0)
		piv.add_child(fore)
		var hand := MeshInstance3D.new()
		var hm3 := SphereMesh.new()
		hm3.radius = 0.04
		hm3.height = 0.08
		hm3.material = _m_head
		hand.mesh = hm3
		hand.position = Vector3(ax, 0.66, 0.0)
		piv.add_child(hand)
	# 颈（1.28..1.38）
	var neck := MeshInstance3D.new()
	var nm := CylinderMesh.new()
	nm.top_radius = 0.03
	nm.bottom_radius = 0.035
	nm.height = 0.1
	nm.material = m_joint
	neck.mesh = nm
	neck.position = Vector3(0.0, 1.33, 0.0)
	piv.add_child(neck)
	# 头（白壳球，中心 1.46）+ 三角洲蓝护耳带（过顶环）+ 双耳罩
	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.095
	hm.height = 0.19
	hm.material = _m_head
	head.mesh = hm
	head.position = Vector3(0.0, 1.46, 0.0)
	piv.add_child(head)
	# 三角洲蓝护耳带（过顶环，YZ 平面=洞沿 X 轴穿耳）+ 双耳罩
	var band := MeshInstance3D.new()
	var bandm := TorusMesh.new()
	bandm.inner_radius = 0.075
	bandm.outer_radius = 0.098
	bandm.material = _m_accent
	band.mesh = bandm
	band.rotation.z = PI * 0.5
	band.position = Vector3(0.0, 1.46, 0.0)
	piv.add_child(band)
	for ex in [-0.092, 0.092]:
		var cup := MeshInstance3D.new()
		var cpm := CylinderMesh.new()
		cpm.top_radius = 0.032
		cpm.bottom_radius = 0.032
		cpm.height = 0.02
		cpm.material = _m_accent
		cup.mesh = cpm
		cup.rotation.z = PI * 0.5
		cup.position = Vector3(ex, 1.46, 0.0)
		piv.add_child(cup)
	# 胸口靶环 + 红心（计分视觉锚，贴甲板前沿 z+；甲板前脸 0.087，环 0.10 起）
	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 0.085
	rm.outer_radius = 0.115
	rm.material = _m_ring
	ring.mesh = rm
	ring.position = Vector3(0.0, 1.0, 0.10)
	piv.add_child(ring)
	var heart := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.038
	dm.bottom_radius = 0.038
	dm.height = 0.02
	dm.material = _m_heart
	heart.mesh = dm
	heart.rotation.x = PI * 0.5
	heart.position = Vector3(0.0, 1.0, 0.112)
	piv.add_child(heart)
	_targets.append({"root": root, "pivot": piv, "lane": lane, "swing": swing,
		"dist": (int(round(Vector2(x - _hall_c.x, z - _hall_c.z - FIRE_DZ).length()))
			if room else (mover_dist if swing else range_dist)),
		"ph": randf() * TAU, "r_per": 2.0, "r_t": 1.0,
		"hp": dummy_hp_max, "armor": float(HDData.ARMOR_CLASSES[armor_lv]["dur"]),
		"alive": true, "down_t": -1.0, "rise_t": -1.0, "vest_mat": vest_mat,
		"room": room})


## 全体假人甲板换色（平板调甲级时调）：颜色 = HDData.ARMOR_CLASSES[lv].color
func _apply_armor_visual() -> void:
	for tg in _targets:
		(tg["vest_mat"] as StandardMaterial3D).albedo_color \
				= HDData.ARMOR_CLASSES[armor_lv]["color"]


## 射击台平板（视觉件）：深灰外壳 + 青绿发光屏，斜立面向 +Z 射手
func _build_tablet() -> void:
	if _tablet != null:
		_tablet.queue_free()
	var t := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.30, 0.02, 0.21)
	var shell := StandardMaterial3D.new()
	shell.albedo_color = Color(0.12, 0.13, 0.14)
	shell.roughness = 0.5
	tm.material = shell
	t.mesh = tm
	t.rotation.x = 0.42
	t.position = tablet_pos
	add_child(t)
	_tablet = t
	var scr := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.26, 0.008, 0.17)
	var scrmat := StandardMaterial3D.new()
	scrmat.albedo_color = Color(0.1, 0.3, 0.28)
	scrmat.emission_enabled = true
	scrmat.emission = Color(0.3, 0.9, 0.8)
	scrmat.emission_energy_multiplier = 0.9
	sm.material = scrmat
	scr.mesh = sm
	scr.position = Vector3(0.0, 0.013, 0.0)
	t.add_child(scr)
