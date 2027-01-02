extends Node
## 烽火地带 —— 投掷物系统（2026-10「更好玩」阶段 D）
## 破片雷（AoE 130 伤害 7m 衰减 + 惊动 90m）/ 烟雾弹（12s 烟球遮 AI 视线）/
## 闪光弹（9m 内有视线士兵致盲 2.5s · 玩家正对白屏渐退）。
## 抛物线弹道（重力 9.8 + 出手 17 m/s + 多次弹跳 + 落地滚动）；引信分型=破片 2.6s 延时
## /闪光 1.8s 空爆/烟雾撞击落地放烟。无 class_name（preload 先例）。
## 士兵视线遮蔽：smoke_spheres 静态表 + blocks_sight(a,b)——HDSoldiers._blocked 调。

static var smoke_spheres: Array = []   # [{pos, r, t}]（本局活烟球；reset 清）

const THROW_LOFT := 0.625              # 出手恒抬仰角（tan 32°）——高抛物线弧度源
                                     # （2027-01-02 用户「画面也要是弧形的」：20° 弧顶 1.6m/24m 远第一人称读成直线，32° 弧顶 ~3.2m 才有看得见的弧）

var _world
var _player
var _soldiers
var _hud
var _projs: Array = []                 # {kind, node, vel, t, landed, fuse_t}
var _fx: Array = []                    # 爆炸/烟云视觉 {node, t, dur, kind}
var _flash_t := 0.0                    # 玩家白屏剩余
var practice := false                  # 靶场练习雷（main 出手前按模式设）：不自伤
var targets_ref = null                 # HDTargets（practice 时破片喂假人——main 注入）

func setup(world, player, soldiers, hud) -> void:
	_world = world
	_player = player
	_soldiers = soldiers
	_hud = hud

func reset_all() -> void:
	for p0 in _projs:
		(p0["node"] as Node3D).queue_free()
	_projs.clear()
	smoke_spheres.clear()
	for f0 in _fx:
		(f0["node"] as Node3D).queue_free()
	_fx.clear()
	_flash_t = 0.0
	if _hud != null and _hud.has_method("flash_screen"):
		_hud.flash_screen(0.0)   # 白屏立即清掉（旧版只在局内 update 里衰减：阵亡/撤离/
		                         # 重开后白屏会一直糊在结算页、靶场和之后的局里）


## 爆点到目标之间有没有墙（爆炸/闪光都不穿墙）
func _clear_line(at: Vector3, to: Vector3) -> bool:
	var a := at + Vector3(0.0, 0.3, 0.0)
	var d := a.distance_to(to)
	if d < 0.05:
		return true
	return _world.wall_hit(a, (to - a) / d, d) >= d - 0.3


static func blocks_sight(a: Vector3, b: Vector3) -> bool:
	for sm in smoke_spheres:
		var c: Vector3 = sm["pos"]
		var r: float = float(sm["r"]) * 0.85
		var ab := b - a
		var ab2 := ab.length_squared()
		if ab2 < 0.01:
			continue
		var t := clampf((c - a).dot(ab) / ab2, 0.0, 1.0)
		var closest := a + ab * t
		if closest.distance_to(c) < r:
			return true
	return false


## 出手：从眼位沿视线抛出（速度 13 + 上抛 3.5）
func throw_one(kind: String, from: Vector3, dir: Vector3) -> void:
	var node := Node3D.new()
	var body := MeshInstance3D.new()
	var mesh: Mesh
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.5
	match kind:
		"frag":
			var fg := SphereMesh.new()
			fg.radius = 0.055
			fg.height = 0.11
			mesh = fg
			mat.albedo_color = Color(0.25, 0.3, 0.22)
		"smoke":
			# M18 式烟罐弹体（旧版裸 CylinderMesh 默认半径 0.5/高 2.0——出手时
			# 相机前一根两米黑柱，用户读作「黑色的剑」）
			var sk := CylinderMesh.new()
			sk.top_radius = 0.032
			sk.bottom_radius = 0.032
			sk.height = 0.13
			mesh = sk
			mat.albedo_color = Color(0.4, 0.42, 0.4)
		_:
			# 闪光柱（旧裸 BoxMesh 默认 1m 立方，同为巨物）
			var fb := BoxMesh.new()
			fb.size = Vector3(0.035, 0.09, 0.035)
			mesh = fb
			mat.albedo_color = Color(0.5, 0.5, 0.55)
	body.mesh = mesh
	body.set_surface_override_material(0, mat)
	node.add_child(body)
	node.position = from
	add_child(node)
	# 出手：15 m/s + 恒抬 32° 仰角——抛物线出手（2027-01-01 用户
	# 「手雷应该按抛物线来，不能延直线」：旧固定 +2.5 上抬太弱，平瞄弧顶只比
	# 视线高 0.3m，弧线读成直线坠地；tan32°×水平速度 → 平瞄弧顶 ~3.2m、射程 ~23m）
	var d := dir.normalized()
	var v := d * 15.0
	v.y += THROW_LOFT * Vector2(d.x, d.z).length() * 15.0
	_projs.append({"kind": kind, "node": node, "vel": v, "t": 0.0, "landed": false,
			"fuse_t": 0.0,
			"touched": false})


func update(dt: float) -> void:
	# 投掷物弹道（重力 + 地面反弹一次后停）
	for i in range(_projs.size() - 1, -1, -1):
		var p: Dictionary = _projs[i]
		var n := p["node"] as Node3D
		var v: Vector3 = p["vel"]
		if not bool(p["landed"]):
			# 飞行段：真实重力 9.8（旧 19 ≈ 两倍重力——砸地太快 = 「下坠不科学」根因）
			v.y -= 9.8 * dt
			# 撞墙反弹（旧版只看地面高度，雷直接穿墙飞进楼里）
			var step := v * dt
			var sl := step.length()
			if sl > 0.0001 and _world.wall_hit(n.position, step / sl, sl + 0.08) < sl + 0.08:
				v.x *= -0.45
				v.z *= -0.45
				step = Vector3(0.0, v.y * dt, 0.0)
			n.position += step
			n.rotate_x(dt * 7.0)
			var gy: float = _world.ground_height(n.position.x, n.position.z, n.position.y)
			if n.position.y <= gy + 0.05:
				n.position.y = gy + 0.05
				p["touched"] = true   # 撞击引信记号（烟雾弹落地即放烟）
				if v.y < -2.2:
					v.y = -v.y * 0.42   # 真实弹性：蹦起再落（可多次，每次衰能）
					v.x *= 0.72
					v.z *= 0.72
				else:
					p["landed"] = true   # 弹不起来 → 转入滚动
				p["vel"] = v
		else:
			# 滚动段（旧版落地即钉死——雷落地纹丝不动同样不科学）：贴地随坡滚 +
			# 摩擦减速（~0.66g），慢到 0.25 m/s 以下静止；滚中撞墙折返
			var hv := Vector3(v.x, 0.0, v.z)
			var sp := hv.length()
			if sp > 0.25:
				hv = hv.normalized() * maxf(0.0, sp - 6.5 * dt)
				var step2 := hv * dt
				var sl2 := step2.length()
				if sl2 > 0.0001 and _world.wall_hit(n.position, step2 / sl2, sl2 + 0.08) < sl2 + 0.08:
					hv *= -0.4
					step2 = Vector3.ZERO
				n.position += step2
				n.position.y = _world.ground_height(
						n.position.x, n.position.z, n.position.y) + 0.05
				n.rotate_x(dt * 8.0)
				v = Vector3(hv.x, 0.0, hv.z)
			else:
				v = Vector3.ZERO
			p["vel"] = v
		p["fuse_t"] = float(p["fuse_t"]) + dt
		p["t"] = float(p["t"]) + dt
		# 引信分型（2027-01-01 弹道科学化）：破片延时 2.6s（三角洲 ~3s 档；旧 0.9s
		# 经常还在空中就炸）/ 闪光空爆 1.8s / 烟雾撞击引信落地即放烟
		var kind_p := str(p["kind"])
		var boom := false
		if kind_p == "frag":
			boom = float(p["fuse_t"]) >= 2.6
		elif kind_p == "flash":
			boom = float(p["fuse_t"]) >= 1.8
		else:
			boom = bool(p.get("touched", false))
		if boom or float(p["t"]) > 8.0:
			_detonate(kind_p, n.position)
			n.queue_free()
			_projs.remove_at(i)
	# 视觉寿元
	for j in range(_fx.size() - 1, -1, -1):
		var f: Dictionary = _fx[j]
		f["t"] = float(f["t"]) + dt
		var fn := f["node"] as Node3D
		var k := float(f["t"]) / float(f["dur"])
		if str(f["kind"]) == "boom":
			fn.scale = Vector3.ONE * (0.4 + 2.6 * k)
			var m: StandardMaterial3D = (fn.get_child(0) as MeshInstance3D).get_active_material(0)
			m.albedo_color.a = 0.85 * (1.0 - k)
		elif str(f["kind"]) == "cloud":
			var cm: StandardMaterial3D = (fn.get_child(0) as MeshInstance3D).get_active_material(0)
			cm.albedo_color.a = 0.62 * (1.0 - k) if k > 0.75 else 0.62
		if float(f["t"]) >= float(f["dur"]):
			fn.queue_free()
			_fx.remove_at(j)
	# 烟球表寿元
	for m2 in range(smoke_spheres.size() - 1, -1, -1):
		var sm2: Dictionary = smoke_spheres[m2]
		sm2["t"] = float(sm2["t"]) - dt
		if float(sm2["t"]) <= 0.0:
			smoke_spheres.remove_at(m2)
	# 玩家白屏渐退
	if _flash_t > 0.0:
		_flash_t = maxf(0.0, _flash_t - dt)
		if _hud != null and _hud.has_method("flash_screen"):
			_hud.flash_screen(_flash_t / 2.0)


## 起爆：三分支效果 + 视觉
func _detonate(kind: String, at: Vector3) -> void:
	match kind:
		"frag":
			var def: Dictionary = HDData.THROWABLES["frag"]
			var r: float = float(def["r"])
			var dmg0: float = float(def["dmg"])
			for si in _soldiers.soldiers.size():
				var s: Dictionary = _soldiers.soldiers[si]
				if bool(s.get("dead", true)):
					continue
				var sc := Vector3(s["pos"].x, float(s["pos"].y) + 1.0, s["pos"].z)
				var d := sc.distance_to(at)
				if d <= r and _clear_line(at, sc):
					# 破片：甲伤 = 伤害、四级穿透（旧版走默认 ad0/pen2——精英四级甲/首领
					# 五级甲入肉系数 0，雷炸精英首领恒 0 伤、甲也永不磨损）
					var dm := dmg0 * (1.0 - 0.6 * d / r)
					_soldiers.apply_hit(si, dm, false, dm, 4)
			# 练习雷（靶场）：不自伤（range 无死亡结算链，炸倒自己=坏档态）；
			# 破片喂假人——targets.aoe_hit 走 on_hit 同款三角洲甲公式（击杀计分）
			if not practice:
				var pc := Vector3(_player.pos.x, _player.pos.y + 1.2, _player.pos.z)
				var pd := pc.distance_to(at)
				if pd <= r and _clear_line(at, pc):
					var pdm := dmg0 * 0.8 * (1.0 - 0.6 * pd / r)
					_player.hit(pdm, pdm, 4)
			elif targets_ref != null:
				targets_ref.aoe_hit(at, r, dmg0)
			_soldiers.hear_shot(at, 90.0)
			_fx.push_back(_mk_fx(at, "boom", 0.45, Color(1.0, 0.6, 0.25)))
		"smoke":
			var def2: Dictionary = HDData.THROWABLES["smoke"]
			var cloud := _mk_fx(at, "cloud", float(def2["cloud_t"]), Color(0.75, 0.76, 0.74))
			(cloud["node"] as Node3D).scale = Vector3.ONE * (float(def2["r"]) * 0.55)
			smoke_spheres.append({"pos": at + Vector3(0.0, 1.2, 0.0),
					"r": float(def2["r"]), "t": float(def2["cloud_t"])})
		"flash":
			var def3: Dictionary = HDData.THROWABLES["flash"]
			var rf: float = float(def3["r"])
			var pe := Vector3(_player.pos.x, _player.pos.y + 1.55, _player.pos.z)
			var to_f := (at - pe).normalized()
			var fwd: Vector3 = -_player.cam.global_transform.basis.z
			if pe.distance_to(at) <= rf + 1.0 and fwd.dot(to_f) > 0.25 \
					and not blocks_sight(pe, at) and _clear_line(at, pe):
				_flash_t = 2.0
			for si2 in _soldiers.soldiers.size():
				var s2: Dictionary = _soldiers.soldiers[si2]
				if bool(s2.get("dead", true)):
					continue
				var se := Vector3(s2["pos"].x, float(s2["pos"].y) + 1.5, s2["pos"].z)
				if se.distance_to(at) <= rf and not blocks_sight(se, at) and _clear_line(at, se):
					s2["blind_t"] = float(def3["blind_t"])
			_fx.push_back(_mk_fx(at, "boom", 0.25, Color(1.0, 1.0, 0.95)))


func _mk_fx(at: Vector3, kind: String, dur: float, col: Color) -> Dictionary:
	var root := Node3D.new()
	root.position = at
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5 if kind == "boom" else 1.0
	sm.height = 1.0 if kind == "boom" else 2.0
	mi.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.set_surface_override_material(0, m)
	root.add_child(mi)
	if kind == "boom":
		var li := OmniLight3D.new()
		li.light_color = col
		li.omni_range = 9.0
		li.light_energy = 2.4
		root.add_child(li)
	add_child(root)
	return {"node": root, "t": 0.0, "dur": dur, "kind": kind}
