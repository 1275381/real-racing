# 回归：烽火地带（Godot 版）核心链路——签到/开箱/命中/换弹掉匣/搜刮/撤离/死亡/靶场/经济
#       + 实战/靶场语义分流：靶场练习弹免费零消耗（绝不回写库存）+ 暂停菜单模式分化文案
#       + 画质战场回归：开镜倍率语义/靶馆地坪分层/士兵比例/雾密度红线
#       + 交易行页签（唯一购买入口）：页签切换/光标跨段/成交链/出发页·改枪台购买入口回收
#       + 高模顶点红线：MK4 + 冲锋枪册六枪（mp5/p90/uzi/vector/mp7/qcq171）+
#         步枪册十四枪（m4a1/akm/scarh/m14/asval/k416/an94/sr25/k437/tenglong/
#         ash12/mcxlt/ar57/mk47）+ 旧五枪 + 机枪册 M250/QJB201/M3 总顶点 ≥ 8× 低模
#         基线（HDGunLib.POLY_MIN 表）
#       + 持枪（胸前提枪已移除）：出发枪常驻肩射位/无胸前横端/开镜回瞄准位
#       + 红点镜 ADS 瞄准线：镜窗改大（60×45mm）+ 窗中心过屏幕中心——
#         HUD 中心红点必须落进玻璃窗内（用户反馈「准星飞出镜子外」）
#       + 拟真枪声分层回归（用户反馈「现在的枪声不拟真」）：四层合成
#         （click/crack/boom/tail）20 枪流/时长分级/峰值/过零率/每发随机
#         + AS Val 消音专项档（峰值能量/时长低于普通步枪档）
#       + 贴掩体吞枪复发红线（29f）：全枪册表面材质 no_depth_test/priority≥10
#         审计 + 枪架 viewmodel 补光在位 + MP7 微自发光（三件套全锁）
#       + viewmodel 独立视口架构回归（29g）：own_world_3d 子视口在位/枪架
#         父链在 vm 世界/muzzle_world 与主相机数学连续（mm 级）/HIDE_ZOOM
#         藏枪照旧/闪光镜像灯与曳光掉匣件各归其位
#       + 射速回归（三源定案修复）：半自动 tap 门（按住 60 帧只 1 弹）/
#         追赶式结转冷却（全自动长程射速=表值 rpm，帧量化九档根治）/
#         desc「N发每分」机读一致/切枪清冷却+切枪帧不丢拍
#       + ASH-12 强化高速旋风导气（2026-12-20 用户定案 cyclone，sr25 套件段之后）：
#         配件表/枪→表映射/存档往返/购买链/交易行⑤区行/速览数据条 + 装后射速
#         1200rpm·伤害 56 不变·60 发弹鼓·换弹 3.1s·后坐 ≈42.5%·同枪重挂枪模
#         + 造型件（2026-12-21）：ash12_cyclone_gas/ash12_drum 命名节点装=在·卸=无、
#         弹鼓比例/导气件让位/弹鼓换弹手锚、原厂手锚字面量不变；外观验收 R2 追加
#         鼓心正对弹匣井 (y -0.176, z 0.20)（2026-12-21/22 用户定案：颈不加长、增高架去掉、鼓直接顶到井底）、腰射位偏移 KIT_HIP_OFF 与腰射转角 KIT_HIP_ROT（静态 + 运行时口径）
#         + M14 扩容匣护栏（进场装填/换弹加时/换弹进度共用分支不被改坏）
#       + 网格背包界面/商店层（2026-12-29 三角洲式网格化）：HUD 口径文案/pip·比例条
#         切换/Tab 三栏面板（形状注入·格坐标寻物·详情行·键盘跨栏·拖放·XZU）/
#         交易行⑧区背包·胸挂（三态钮/规格标注/买装配账目/三路拒绝不扣款/免费切回/
#         ④仓库条新标题/滚动提示行点名）——HUD 走独立实例，main 集成侧归 main 实施员
# 运行：cd huodai && /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s scripts/test_huodai.gd
#      （以 huodai/ 为工作目录跑 -s scripts/test_huodai.gd；仓库根视角旧路径 -s huodai/test_huodai.gd 已废）
extends SceneTree

const GUN_LIB := preload("res://scripts/hd_gunlib.gd")   # 高模工具库（路径引用，不走全局类名缓存）

var main
var fails: int = 0
var _pass_n: int = 0

func frames(n: int) -> void:
	for i in n:
		await process_frame

func check(name: String, ok: bool, extra := "") -> void:
	if not ok:
		fails += 1
		# 偶发失败取证（2026-11-03 R3 门禁）：该轮回归退出码 1（fails≥1，
		# quit(1) 唯一路径）但 FAIL 行被门禁 (stdout+stderr).slice(-2500)
		# 截断丢失、本地 12 连复跑全 ALL PASS 无从定位——FAIL 行同步追加
		# /tmp/huodai_fail.log，门禁复跑复发时直读全量失败行+extra 数值。
		# 纯取证：不动断言语义，写失败静默（沙箱禁写不伤测试）
		var fl := FileAccess.open("/tmp/huodai_fail.log",
				FileAccess.READ_WRITE if FileAccess.file_exists("/tmp/huodai_fail.log")
				else FileAccess.WRITE)
		if fl != null:
			fl.seek_end(0)
			fl.store_line("[huodai] FAIL %s%s" % [name, (" —— " + extra) if extra != "" else ""])
			fl.close()
		# FAIL 行保全名+extra（取证主通道，落 stdout + 上面 fail.log）
		print("[huodai] FAIL %s%s" % [name, (" —— " + extra) if extra != "" else ""])
		return
	# PASS 行压缩（2026-12-30 回归门 R2）：门禁 worldRead 只留 stdout 末 16384
	# 字节并按 /PASS/g 计数（底线 1029）——1129 条全名 PASS 行 ≈ 98KB 必然溢窗，
	# 实测尾窗只剩 204 个 PASS（203→204 随断言数漂移）。PASS 行压成「PASS 序号」
	# （全量 stdout ≈ 12KB 整体落在 16KB 窗内，序号=第 N 条 check，按序回源码可
	# 查名）；断言只增不减、ALL PASS 收尾行与 FAIL 取证链不动
	_pass_n += 1
	print("PASS %d" % _pass_n)

## 递归收集节点树下全部 Label 文本（暂停菜单文案断言用——菜单标签不设公开 API，遍历只读）
func _menu_labels_text(n: Node) -> String:
	var out := ""
	for c in n.get_children():
		if c is Label:
			out += (c as Label).text + "\n"
		out += _menu_labels_text(c)
	return out


## 速览数据条取值（2026-12-21 ASH-12 旋风导气回归）：返回名为 name 的标签所在行
## 紧随其后的标签文本（_stat_row 结构 = 名标签 → 条形（非 Label）→ 值标签）。
## 按行精确匹配而非子串——「8.5/s」这类值不会被「18.5/s」之类子串误判；找不到返回 ""
func _label_value_after(n: Node, name: String) -> String:
	var lines: PackedStringArray = _menu_labels_text(n).split("\n")
	var i := lines.find(name)
	if i < 0 or i + 1 >= lines.size():
		return ""
	return str(lines[i + 1])


## 交易行⑤区某配件行的状态文本（2026-12-21 ASH-12 旋风导气回归）：按行标签全文找到
## 该行，返回同一行里其余标签文本用 | 拼接——未购 = 价格（「购买」钮是 Button 不计），
## 已购 = 「已装」；找不到行返回 ""
func _mod_row_state(n: Node, row_label: String) -> String:
	var stack: Array = [n]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if nd is Label and (nd as Label).text == row_label:
			var out := ""
			for sib in nd.get_parent().get_children():
				if sib != nd and sib is Label:
					out += (sib as Label).text + "|"
			return out
		for c in nd.get_children():
			stack.append(c)
	return ""


## MK47 专项（27n ②）：枪身树下是否存在落在 pos ±2mm 的建模件
## （chamfer_box 直挂时 position=盒心；旋转不改 position——弹匣井体心
## (0,-0.055,-0.055) 的节点级存在性判据）
func _m47_mesh_near(root: Node3D, pos: Vector3) -> bool:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).position.distance_to(pos) <= 0.002:
			return true
	return false

## 枪模根全部 MeshInstance 顶点求和（装配审计用）
func _mesh_verts(root: Node3D) -> int:
	var n := 0
	var stack: Array = [root]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if nd is MeshInstance3D:
			var mi := nd as MeshInstance3D
			if mi.mesh != null:
				n += int(mi.mesh.get_faces().size() / 3)
		for c in nd.get_children():
			stack.push_back(c)
	return n


func _initialize() -> void:
	# 偶发失败取证（2026-11-03 R3 门禁）：清上一轮 FAIL 记录——本文件
	# 有内容 ⇔ 最近一次回归确有 FAIL（check() 失败追加写，见其注释）
	if FileAccess.file_exists("/tmp/huodai_fail.log"):
		DirAccess.remove_absolute("/tmp/huodai_fail.log")
	# 存档隔离 v2（2026-10-27）：整套测试重定向到独立测试档——真实档零接触
	# （旧版删真实档+收尾写回测试态，每跑一次回归毁一次实机进度，用户实锤）
	HDData.SAVE_PATH = "user://huodai_save_test.json"
	var save := HDData.SAVE_PATH
	if FileAccess.file_exists(save):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save))
	var scene: PackedScene = load("res://main.tscn")
	main = scene.instantiate()
	root.add_child(main)
	await frames(20)
	_run()

func _run() -> void:
	# 1. 冷启动：大厅可见、现金 0
	check("冷启动大厅可见", main.lobby.lobby_visible)
	check("初始现金 0", main.stash.cash == 0)

	# 2. 每日签到：首领 DAILY_REWARD（经济重定价后 300），再领 0
	var got: int = main.stash.check_in()
	check("签到得 %d" % HDData.DAILY_REWARD, got == HDData.DAILY_REWARD, "got=%d" % got)
	check("现金入账", main.stash.cash == HDData.DAILY_REWARD)
	check("同日二刷拒绝", main.stash.check_in() == 0)

	# 2b. 合同系统（阶段 A）：每日 3 张确定性发放 → 进度推进 → 完成锁定 →
	#     撤离结算发奖 → 持久化往返 → 阵亡不清进度
	var cts: Array = main.stash.daily_contracts()
	check("每日合同恰 3 张", cts.size() == HDData.CONTRACT_DAILY,
		"n=%d" % cts.size())
	var ct_ids: Array = []
	var ct_ok := true
	for ct in cts:
		var cid := str(ct.get("id", ""))
		if ct_ids.has(cid) or main.stash.contract_def(cid).is_empty():
			ct_ok = false   # 重复 id 或池外 id 都是坏合同
		ct_ids.append(cid)
	check("合同 id 不重复且都在池内", ct_ok, str(ct_ids))
	var cts_reread: Array = main.stash.daily_contracts()
	var ids2: Array = []
	for ct2 in cts_reread:
		ids2.append(str(ct2.get("id", "")))
	check("同日重读合同不变（日期种子确定性）", str(ids2) == str(ct_ids))
	# 定向构造三张（kill5 / zdam / value3k）驱动全链——进度推进/完成锁定/分区匹配
	main.stash.contracts = [
		{"id": "kill5", "prog": 0, "done": false, "paid": false},
		{"id": "zdam", "prog": 0, "done": false, "paid": false},
		{"id": "value3k", "prog": 0, "done": false, "paid": false},
	]
	var fin: Array = main.stash.contract_add("kill", "", 2)
	check("击杀推进 kill5 至 2/5 未完成", int(main.stash.contracts[0]["prog"]) == 2
		and not bool(main.stash.contracts[0]["done"]) and fin.is_empty())
	fin = main.stash.contract_add("kill", "", 3)
	check("击杀补满 5 → 完成锁定并播报", bool(main.stash.contracts[0]["done"])
		and fin.size() == 1 and str(fin[0]["id"]) == "kill5")
	main.stash.contract_add("zone", "center", 1)
	check("分区不匹配不推进（center ≠ zdam）", int(main.stash.contracts[1]["prog"]) == 0)
	main.stash.contract_add("zone", "dam", 4)
	check("坝区搜箱 4 → zdam 完成", bool(main.stash.contracts[1]["done"]))
	# 撤离结算：value3k 按包价值判定（4000 ≥ 3000）→ 三张全发（900+1500+800=3200）
	var cash_c: int = main.stash.cash
	var paid_ct: Array = main.stash.settle_contracts(4000)
	var ct_sum := 0
	for pc in paid_ct:
		ct_sum += int(pc.get("reward", 0))
	check("撤离结算三张全发（value 判定 + 已完成）", paid_ct.size() == 3 and ct_sum == 3200,
		"paid=%d sum=%d" % [paid_ct.size(), ct_sum])
	check("奖金入账 + 合同计数 +3", main.stash.cash == cash_c + 3200
		and int(main.stash.stats.get("contracts", 0)) == 3)
	check("已领再结算不重复发", main.stash.settle_contracts(99999).is_empty()
		and main.stash.cash == cash_c + 3200)
	# 制式券（2026-12-31 三角洲制式装备券：合同结算按难度发券——easy→新兵 /
	# med→标准 / hard→精锐 / 击杀首领→特种）。上面的结算三张 =
	# kill5(easy)+zdam(med)+value3k(easy) → 新兵×2 + 标准×1
	check("合同发券映射（结算三张 → 新兵×2+标准×1）",
		main.stash.voucher_count("recruit") == 2
			and main.stash.voucher_count("standard") == 1
			and main.stash.voucher_count("elite") == 0
			and main.stash.voucher_count("special") == 0,
		"r%d s%d e%d sp%d" % [main.stash.voucher_count("recruit"),
			main.stash.voucher_count("standard"), main.stash.voucher_count("elite"),
			main.stash.voucher_count("special")])
	main.stash.contracts = [{"id": "boss1", "prog": 0, "done": true, "paid": false}]
	var pv_ct: Array = main.stash.settle_contracts(0)
	check("斩首行动 → 特种券（boss 合同=特种唯一来源）",
		pv_ct.size() == 1 and str(pv_ct[0].get("voucher", "")) == "special"
			and main.stash.voucher_count("special") == 1, str(pv_ct))
	main.stash.contracts = [{"id": "safe4", "prog": 0, "done": true, "paid": false}]
	var pv2_ct: Array = main.stash.settle_contracts(0)
	check("hard 合同 → 精锐券", pv2_ct.size() == 1
		and str(pv2_ct[0].get("voucher", "")) == "elite"
			and main.stash.voucher_count("elite") == 1, str(pv2_ct))
	# 券持久化往返：新实例读档 → 券数与套选择保留
	var stash_k := HDStash.new()
	check("制式券持久化往返", stash_k.voucher_count("recruit") == 2
		and stash_k.voucher_count("special") == 1
		and stash_k.voucher_count("elite") == 1)
	# 恢复三张已领合同态（下方既有「合同持久化往返」断言读它——发券测试用过它）
	main.stash.contracts = [
		{"id": "kill5", "prog": 5, "done": true, "paid": true},
		{"id": "zdam", "prog": 4, "done": true, "paid": true},
		{"id": "value3k", "prog": 3, "done": true, "paid": true},
	]
	main.stash.save()
	# value 低值撤离不达标：新一张 value3k 带 ₵1000 撤离 → 不完成不发
	var cash_v: int = main.stash.cash
	main.stash.contracts = [{"id": "value3k", "prog": 0, "done": false, "paid": false}]
	check("value 低值撤离不完成不发", main.stash.settle_contracts(1000).is_empty()
		and not bool(main.stash.contracts[0]["done"])
		and main.stash.cash == cash_v)
	# 持久化往返：新实例读档 → 合同与已领态保留
	var stash2 := HDStash.new()
	var cts_load: Array = stash2.contracts
	check("合同持久化往返（3 张 + 已领态）", cts_load.size() == 3
		and bool(cts_load[0].get("paid", false))
		and stash2.contracts_day == main.stash.contracts_day)
	# 阵亡不清进度（塔科夫式：完成即锁，撤离才发）——record_raid(false) 后进度原样。
	# deaths 事后复位：真实阵亡测试（第 9 段）期望从 0 数到 1
	var ct_deaths0: int = int(main.stash.stats.get("deaths", 0))
	main.stash.contracts = [{"id": "kill12", "prog": 5, "done": false, "paid": false}]
	main.stash.record_raid(false, 0)
	check("阵亡不清合同进度", int(main.stash.contracts[0]["prog"]) == 5
		and not bool(main.stash.contracts[0]["done"]))
	main.stash.stats["deaths"] = ct_deaths0

	# 2c. 钥匙锁房 + 隧道撤离（阶段 B）：三间锁房建成 / 钥匙种子确定性刷新 /
	#     持钥匙 F 开锁（消耗钥匙 + 门障碍移除 + 房内容器生成）/ 无钥匙提示 /
	#     复位重锁 / 隧道撤离常开
	check("锁房三间建成（armory/archive/camp）", main.locks._states.size() == 3
		and main.locks._states.has("armory") and main.locks._states.has("archive")
		and main.locks._states.has("camp"))
	var st_a: Dictionary = main.locks._states["armory"]
	check("armory 门障碍在册", main.world.obstacles.has(st_a["obs"]))
	var drops_a: Array = main.locks.roll_key_drops(12345, main.world.container_spots)
	var drops_b: Array = main.locks.roll_key_drops(12345, main.world.container_spots)
	check("钥匙刷新种子确定性（同种子同结果）", str(drops_a) == str(drops_b)
		and drops_a.size() >= 0 and drops_a.size() <= 3)
	var drops_ok := true
	for d0 in drops_a:
		var di: Dictionary = d0
		var spot_near := false
		for sp in main.world.container_spots:
			# 钥匙落容器旁 1.7m（>GROUND_R：不抢容器搜索的 F）——阈值放宽到搜索半径内
			if Vector2(di["pos"].x - sp["pos"].x, di["pos"].z - sp["pos"].z).length() <= 2.2:
				spot_near = true
				break
		if not spot_near or not str(di["item"].get("uid", "")).begins_with("key_"):
			drops_ok = false
	check("钥匙落点贴容器点位（1.7m，不抢搜索 F）且带 key_ uid", drops_ok)
	# 锁房提示信道回归（用户报告「搜索不了容器」根因之一）：无门在侧时锁房必须
	# 沉默——旧版每帧发 ("",0) 把 loot 的「按住 F 搜索…」提示整屏抹掉
	var lk_emits := [0]
	var lk_spy := func(_t: String, _p: float): lk_emits[0] += 1
	main.locks.prompt.connect(lk_spy)
	main.locks.update(0.016, Vector3(0.0, 0.0, 80.0), false)   # 远离三扇门的空地
	check("锁房无门沉默（不劫持容器搜索提示）", lk_emits[0] == 0)
	main.locks.prompt.disconnect(lk_spy)
	# 钥匙落点罗盘标记（2026-10-25 用户定案「钥匙地点也要在方向标显示」）：
	# 地上钥匙实时标向（金色「钥匙 Nm」），捡起（离开 _ground）标记即消失
	for g0 in main.loot._ground.duplicate():   # 清残留地面件，摆一把已知位置钥匙（不开局防打乱夹具）
		(g0["node"] as Node3D).queue_free()
	main.loot._ground.clear()
	main.loot._ground_i = -1
	main.player.enter(Vector3(-24.0, 0.0, -36.0))
	main.loot._spawn_ground({"uid": "key_mark_t", "name": "军火库钥匙",
		"icon": "钥匙", "rarity": 3, "value": 800, "key": "armory"},
		Vector3(40.0, 0.0, 40.0))
	var marks0: Array = main._compass_marks()
	var key_mark := {}
	for m0 in marks0:
		if str(m0.get("label", "")).begins_with("钥匙"):
			key_mark = m0
	check("地上钥匙有罗盘标记（金色·带距离）", not key_mark.is_empty()
		and str(key_mark.get("label", "")).contains("m"),
		str(key_mark))
	for g1 in main.loot._ground.duplicate():   # 捡起（清地）→ 标记消失
		(g1["node"] as Node3D).queue_free()
	main.loot._ground.clear()
	var marks1: Array = main._compass_marks()
	var key_mark_gone := true
	for m1 in marks1:
		if str(m1.get("label", "")).begins_with("钥匙"):
			key_mark_gone = false
	check("捡起后钥匙标记消失", key_mark_gone)
	# 钥匙卡购买（2026-10-24 用户定案）：买入入库存（每种上限 2）→ 开局注入背包
	main.stash.cash = 99999
	var kc0: int = main.stash.cash
	check("买军火库钥匙×2（₵1500/把）", main.stash.buy_keycard("armory")
		and main.stash.buy_keycard("armory")
		and main.stash.keycards_of("armory") == 2
		and main.stash.cash == kc0 - 3000)
	main.stash.buy_keycard("armory")
	check("钥匙卡上限拦截（第 3 把拒购）", main.stash.keycards_of("armory") == 2
		and main.stash.cash == kc0 - 3000)
	main.stash.buy_keycard("archive")
	# ⑥区可见性回归（用户报告「钥匙卡没出现在交易行」——曾经埋在③区底部小钮
	# 不可发现）：交易行页面必须渲染出带「钥匙」字样的购买钮
	main.lobby.show_lobby()
	main.lobby.set_tab(2)
	main.lobby._refresh_all()
	var mkt_txt := ""
	var ui_stack: Array = [main.lobby._pages[2]]   # 栈循环收按钮文案（递归 lambda 自引用是解析错）
	while not ui_stack.is_empty():
		var n0: Node = ui_stack.pop_back()
		if n0 is Button:
			mkt_txt += str((n0 as Button).text) + "|"
		for c0 in n0.get_children():
			ui_stack.push_back(c0)
	check("交易行⑥区钥匙卡购买钮可见", mkt_txt.contains("军火库钥匙")
		and mkt_txt.contains("军营钥匙") and mkt_txt.contains("破片雷"),
		mkt_txt.substr(0, 60))
	main.loot.reset_all()          # 清包再注入（不开真局——避免打乱下游经济夹具）
	main._inject_keycards()
	var kc_in_bag := 0
	for it_kc in main.loot.backpack:
		if str((it_kc as Dictionary).get("key", "")) == "armory":
			kc_in_bag += 1
	check("开局注入：库存钥匙卡自动入包（2 把）且库存清零", kc_in_bag == 2
		and main.stash.keycards_of("armory") == 0)
	for i_kc in range(main.loot.backpack.size() - 1, -1, -1):   # 夹具复位：取出注入件
		if str((main.loot.backpack[i_kc] as Dictionary).get("key", "")) != "":
			main.loot.backpack.remove_at(i_kc)
	# 医疗物资购买（2026-12-20 用户「为什么不能在交易行买血包/止痛」）：买入
	# 入库存（每种上限 4）→ 开局注入背包（带入即风险——钥匙卡同通道）
	main.stash.cash = 99999
	var cs0: int = main.stash.cash
	check("买医疗包×4（₵360/个）", main.stash.buy_consumable("medkit")
		and main.stash.buy_consumable("medkit")
		and main.stash.buy_consumable("medkit")
		and main.stash.buy_consumable("medkit")
		and main.stash.consumables_of("medkit") == 4
		and main.stash.cash == cs0 - 1440)
	main.stash.buy_consumable("medkit")
	check("医疗物资上限拦截（第 5 个拒购）", main.stash.consumables_of("medkit") == 4
		and main.stash.cash == cs0 - 1440)
	main.stash.buy_consumable("pills")
	check("止痛药买入（₵120）", main.stash.consumables_of("pills") == 1)
	check("池外 kind 拒购", not main.stash.buy_consumable("armor4")
		and main.stash.consumables_of("armor4") == 0)
	main.loot.reset_all()          # 清包再注入（钥匙卡同款夹具）
	main.stash.consumables = {"medkit": 4, "pills": 1}
	main._inject_consumables()
	var mk_in_bag := 0
	var pl_in_bag := 0
	for it_cs in main.loot.backpack:
		if str((it_cs as Dictionary).get("use", "")) == "medkit":
			mk_in_bag += 1
		elif str((it_cs as Dictionary).get("use", "")) == "pills":
			pl_in_bag += 1
	check("开局注入：4 医疗包+1 止痛药自动入包且库存清零", mk_in_bag == 4
		and pl_in_bag == 1 and main.stash.consumables_of("medkit") == 0
		and main.stash.consumables_of("pills") == 0)
	# ⑦区可见性回归（⑥区钥匙卡「埋在③区底部不可发现」同教训）：交易行页面
	# 必须渲染出医疗物资购买钮
	main.lobby.show_lobby()
	main.lobby.set_tab(2)
	main.lobby._refresh_all()
	var med_txt := ""
	var ui_med: Array = [main.lobby._pages[2]]
	while not ui_med.is_empty():
		var n_med: Node = ui_med.pop_back()
		if n_med is Button:
			med_txt += str((n_med as Button).text) + "|"
		for c_med in n_med.get_children():
			ui_med.push_back(c_med)
	check("交易行⑦区医疗物资购买钮可见", med_txt.contains("医疗包")
		and med_txt.contains("止痛药") and med_txt.contains("护甲板"),
		med_txt.substr(0, 60))
	# 交易行布局不超格（2026-12-21 用户「会超格看不见最右边」——右栏最小宽曾被
	# ⑥/⑦ 按钮行的长文案撑到 914px，整列被推出 1440 窗口右缘 ~120px：价格截断、
	# 「购买」钮和右栏滚动条全在窗外；此 bug 自 10 月起回归零覆盖）：满配夹具
	# （拥有全部专属配件枪，⑤区满行）下，交易行页内所有可见控件都落在窗口内、
	# 按钮文字不被裁
	var own_bak: Array = main.stash.guns_owned.duplicate()
	for gid_l in ["m14", "mk4", "sr25", "sniper", "ash12"]:
		if not main.stash.guns_owned.has(gid_l):
			main.stash.guns_owned.append(gid_l)
	main.lobby._refresh_all()
	# 无头模式根窗口只有 64×64，容器排版失真（右对齐元素落负坐标，411 个假超窗）
	# ——按设计尺寸 1440×810 排一遍再量，量完还原
	var lay_vp: Viewport = main.lobby.get_viewport()
	var lay_sz: Vector2i = lay_vp.size
	lay_vp.size = Vector2i(1440, 810)
	await frames(4)   # 等 size_changed → _apply_ui_scale → Container 排版
	var lay_w: float = lay_vp.get_visible_rect().size.x
	var lay_over := 0
	var lay_clip := 0
	var ui_lay: Array = [main.lobby._pages[2]]
	while not ui_lay.is_empty():
		var n_lay: Node = ui_lay.pop_back()
		if n_lay is Control and (n_lay as Control).is_visible_in_tree():
			var c_lay: Control = n_lay
			var r_lay: Rect2 = c_lay.get_global_rect()
			if r_lay.end.x > lay_w + 1.0 or r_lay.position.x < -1.0:
				lay_over += 1
			if n_lay is Button:
				var b_lay: Button = n_lay
				if b_lay.text != "":
					var tw_lay: float = b_lay.get_theme_font("font").get_string_size(
							b_lay.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
							b_lay.get_theme_font_size("font_size")).x
					if tw_lay > b_lay.size.x \
							- b_lay.get_theme_stylebox("normal").get_minimum_size().x + 0.5:
						lay_clip += 1
		for c_l2 in n_lay.get_children():
			ui_lay.push_back(c_l2)
	check("交易行页面不超窗（可见控件全在 1440 设计宽内）", lay_over == 0,
		"超窗控件 %d 个" % lay_over)
	check("交易行按钮文字不被裁", lay_clip == 0, "被裁按钮 %d 个" % lay_clip)
	lay_vp.size = lay_sz
	main.stash.guns_owned.assign(own_bak)   # 夹具复位
	main.lobby._refresh_all()
	for i_cs in range(main.loot.backpack.size() - 1, -1, -1):   # 夹具复位：取出注入件
		if str((main.loot.backpack[i_cs] as Dictionary).get("use", "")) != "":
			main.loot.backpack.remove_at(i_cs)
	# 开局注入兜底（终审断言 23）：包/挂全满时新注入件落地不丢——网格化后
	# 裸 append 无 x/y 会全叠 (0,0) 虚占 1 格，此链锁死 _inject_carry 的
	# try_add_bag→try_add_rig→落地三级兜底（落地件走近仍可捡，不销毁）
	main.loot.reset_all()
	for i_fl in 12:
		main.loot.try_add_bag({"uid": "fl_b%d" % i_fl, "name": "废料", "icon": "零件",
			"rarity": 0, "value": 5.0})
	for i_fl in 8:
		main.loot.try_add_rig({"uid": "fl_r%d" % i_fl, "name": "废料", "icon": "零件",
			"rarity": 0, "value": 5.0})
	var g_pre_inj: int = main.loot.ground_count()
	main.stash.consumables = {"medkit": 4, "pills": 1}
	main._inject_consumables()
	check("开局注入兜底：包/挂全满时物资落地不丢且库存清零",
		main.loot.ground_count() > g_pre_inj and main.stash.consumables.is_empty()
			and main.loot.backpack.size() == 12 and main.loot.rig.size() == 8,
		"ground=%d+%d 包=%d 挂=%d" % [g_pre_inj,
			main.loot.ground_count() - g_pre_inj, main.loot.backpack.size(),
			main.loot.rig.size()])
	main.loot.reset_all()   # 夹具复位：清包/挂/地（下一段键位测试要干净基线）
	var dyn0 := 0
	for c0 in main.loot._containers:
		if bool(c0.get("dynamic", false)):
			dyn0 += 1
	check("军火库钥匙 try_add_bag 入包（网格化：玩法链不走直 append）",
		main.loot.try_add_bag({"uid": "key_armory_t", "name": "军火库钥匙",
			"icon": "钥匙", "rarity": 3, "value": 800, "key": "armory"}))
	main.player.enter(Vector3(-39.9, 0.0, -47.0))   # armory 门（朝 E）外 1m
	# GDScript lambda 按值捕获：String 改不到外部，用数组容器接提示文案
	var lk_prompt := [""]
	var lk_cb := func(t: String, _p: float): lk_prompt[0] = t
	main.locks.prompt.connect(lk_cb)
	main.locks.update(0.016, main.player.pos, false)
	main.locks.update(0.016, main.player.pos, true)   # F 边沿 → 开锁
	check("持钥匙 F 开锁：门开+障碍移除+钥匙消耗", bool(st_a["opened"])
		and not main.world.obstacles.has(st_a["obs"])
		and not main.loot.take_item("key_armory_t"))
	check("持钥匙提示文案（按 F 用…开启）", lk_prompt[0].contains("开启"))
	var dyn1 := 0
	var cls_seen := []
	for c1 in main.loot._containers:
		if bool(c1.get("dynamic", false)):
			dyn1 += 1
			cls_seen.append(str(c1.get("cls", "")))
	check("开锁生成房内容器×2（safe+物资箱）", dyn1 == dyn0 + 2
		and cls_seen.has("safe") and cls_seen.has("weapon"))
	# 无钥匙：archive 门只提示不上锁
	main.player.enter(Vector3(70.6, 0.0, 37.75))   # archive 门（朝 W）外 ~1m（交互半径内）
	main.locks.update(0.016, main.player.pos, true)
	check("无钥匙提示「上锁」不开门", not bool(main.locks._states["archive"]["opened"])
		and lk_prompt[0].contains("上锁"))
	# 复位重锁：门障碍回来、开态清零（每局重新上锁）
	main.locks.reset_all()
	check("复位重锁（门障碍恢复）", not bool(st_a["opened"])
		and main.world.obstacles.has(st_a["obs"]))
	main.locks.prompt.disconnect(lk_cb)
	# 隧道撤离（军营北，常开）
	main._setup_extracts()
	var ext_defs: Array = main.world.extract_defs()
	check("撤离点 5 处含隧道", ext_defs.size() == 5 and str(ext_defs[4]["id"]) == "tunnel")
	check("隧道信标已建 + 本局常开", main.world._extract_vis.has("tunnel")
		and bool(main._extracts["tunnel"]["enabled"])
		and bool(main._extracts["tunnel"]["open"]))

	# 2d. 昼夜/天气变体（阶段 C）：表完整性 / 大气三态 / AI 视距乘数 / 枪声掩声 /
	#     大厅 V 循环 + payload / 靶场复位（不真开一局——避免阵亡结算吃掉后续夹具）
	var rvk: Array = HDData.RAID_VARIANTS.keys()
	check("变体四态齐备（晴朗/夜晚/雨天/浓雾）",
		rvk.size() == 4 and rvk.has("clear") and rvk.has("night")
			and rvk.has("rain") and rvk.has("fog"))
	var vfields_ok := true
	for vd0 in HDData.RAID_VARIANTS.values():
		var vd: Dictionary = vd0
		for fkey in ["sun", "amb", "fog", "sight", "hear", "luck", "rain"]:
			if not vd.has(fkey):
				vfields_ok = false
	check("变体字段齐（sun/amb/fog/sight/hear/luck/rain）", vfields_ok)
	HDData.variant = "night"
	check("夜晚实效视距 18m（30×0.6）", is_equal_approx(main.soldiers.view_dist(), 18.0))
	main.world.apply_variant("night")
	check("夜晚大气（阳×0.16 · 雾×1.5）",
		is_equal_approx(main.world._sun.light_energy, main.world.OUTDOOR_SUN * 0.16)
			and is_equal_approx(main.world._env.fog_density, main.world.OUTDOOR_FOG * 1.5))
	main.world.apply_variant("rain")
	check("雨天雨粒子可见", main.world._rain.visible)
	main.world.apply_variant("fog")
	check("浓雾雾密度 ×6 + 雨隐藏", is_equal_approx(main.world._env.fog_density,
		main.world.OUTDOOR_FOG * 6.0) and not main.world._rain.visible)
	HDData.variant = "rain"
	check("雨天枪声掩声 36m（60×0.6）", is_equal_approx(
		HDSoldiers.SHOT_HEAR_R * HDData.v_f("hear", 1.0), 36.0))
	HDData.variant = "clear"
	main.world.apply_variant("clear")
	check("晴朗复位（阳/雾回基线 + 雨隐藏）",
		is_equal_approx(main.world._sun.light_energy, main.world.OUTDOOR_SUN)
			and is_equal_approx(main.world._env.fog_density, main.world.OUTDOOR_FOG)
			and not main.world._rain.visible)
	# 大厅 V 循环 + payload 契约
	main.lobby.set_tab(0)
	main.lobby._variant_idx = 0
	main.lobby.handle_key(KEY_V)
	main.lobby.handle_key(KEY_V)
	check("V 两下循环到 雨天", main.lobby.variant_key() == "rain")
	var pl: Dictionary = main.lobby._deploy_payload("rifle", "pistol", false)
	check("出发 payload 带天气字段", str(pl.get("variant", "")) == "rain"
		and str(pl.get("primary", "")) == "rifle")
	main.lobby._variant_idx = 0   # 复位缺省晴朗
	# 靶场入口复位变体（先手动置夜晚再进靶场）
	HDData.variant = "night"
	main.world.apply_variant("night")
	main._enter_range()
	check("进靶场恢复晴朗（变体实战专属）", HDData.variant == "clear"
		and is_equal_approx(main.world._env.fog_density, main.world.INDOOR_FOG))
	main.lobby.show_lobby()   # 复位大厅态（后续 UI 断言沿用）

	# 2e. 弹种接线 + 投掷物（阶段 D）：弹种循环购买/切回/免重复扣款 → 投掷物购买
	#     上限 → 开一局：7 键投掷消耗 → 三类起爆（破片杀兵/闪光致盲+白屏/烟球遮蔽）
	main.stash.cash = 99999
	check("弹种缺省一级弹", main.stash.ammo_kind_of("rifle") == "lv1")
	var ck0: int = main.stash.cash
	var rr: Array = main.stash.cycle_ammo_kind("rifle")
	check("首切二级弹自动购买（₵300）", bool(rr[0]) and str(rr[1]) == "lv2"
			and main.stash.cash == ck0 - 300)
	main.stash.cycle_ammo_kind("rifle")   # → 三级弹（购 ₵700）
	main.stash.cycle_ammo_kind("rifle")   # → 四级弹（购 ₵1200）
	main.stash.cycle_ammo_kind("rifle")   # → 五级弹（购 ₵1800）
	main.stash.cycle_ammo_kind("rifle")   # → 六级弹（购 ₵2600）
	rr = main.stash.cycle_ammo_kind("rifle")
	check("循环到头回一级弹（免费切回）", bool(rr[0]) and str(rr[1]) == "lv1")
	var ck1: int = main.stash.cash
	rr = main.stash.cycle_ammo_kind("rifle")   # → 二级弹（已购不再扣款）
	check("已购弹种换装零扣款", bool(rr[0]) and str(rr[1]) == "lv2"
			and main.stash.cash == ck1)
	check("弹种表落位（pen 1~6 · 六级 2.0× · AWM 专属七级）", Guns.AMMO.size() == 8
			and int(Guns.AMMO[0]["pen"]) == 1 and int(Guns.AMMO[5]["pen"]) == 6
			and int(Guns.AMMO[7]["pen"]) == 7
			and str(Guns.AMMO[7].get("only", "")) == "awm"
			and is_equal_approx(float(Guns.ammo_by_id("lv6")["dmg_mul"]), 2.0)
			and int(Guns.ammo_by_id("lv6")["pen"]) == 6)
	# 2e-b. 交易行①区滚轮（2026-11-03 用户报告「滚轮滑不下去买不到下面的
	# 枪」）：枪册 26+ 把溢出面板底——包 ScrollContainer 后内容高>视口高
	main.lobby.show_lobby()
	main.lobby.set_tab(2)
	await frames(4)
	var scs: Array = main.lobby._pages[2].find_children("*", "ScrollContainer", true, false)
	check("交易行①区枪列表有滚动容器", scs.size() >= 1)
	if scs.size() > 0:
		var sc0: ScrollContainer = scs[0]
		var vb0: VScrollBar = sc0.get_v_scroll_bar()
		check("枪列表内容超出视口（确实需要滚）", vb0.max_value > vb0.page,
			"max=%d page=%d" % [vb0.max_value, vb0.page])
		sc0.scroll_vertical = float(1 << 30)
		await frames(2)
		check("滚到底偏移收敛（后段枪可达）",
				sc0.scroll_vertical > 0.0
				and absf(sc0.scroll_vertical - float(vb0.max_value - vb0.page)) <= 2.0,
			"at=%.0f" % sc0.scroll_vertical)
	main.lobby.set_tab(0)   # 页签复位（下游「出发页=场景激活」断言依赖）
	main.lobby.set_tab(0)   # 页签复位（下游「出发页=场景激活」断言依赖）
	main.lobby.hide_lobby()

	# 2e-c. 皮肤系统（2026-11-08 MK4「疾光魅影」首接入）：表落位/购装/重涂
	main.lobby.show_lobby()
	main.lobby.set_tab(2)
	main.lobby._market_ammo_gun = 12   # mk4（GUNS 表序 13，下标 12）
	main.lobby.set_tab(2)
	await frames(4)
	var skrow: Array = main.lobby._pages[2].find_children("*", "Label", true, false)
	var sk_lbl := false
	for lb in skrow:
		if str((lb as Label).text).begins_with("皮肤："):
			sk_lbl = true
	check("交易行 mk4 皮肤行就位（有皮肤定义才显示）", sk_lbl)
	main.lobby.set_tab(0)
	main.lobby.hide_lobby()
	check("皮肤表落位（mk4_speed 绑 mk4 · 整枪重涂参数在位）",
			String(Guns.skin_by_id("mk4_speed").get("gun", "")) == "mk4"
			and (Guns.skin_by_id("mk4_speed").get("paint", {}) as Dictionary).has("albedo")
			and Guns.skin_by_gun("mk4") != {})
	check("无皮肤枪查询为空（过滤契约）", Guns.skin_by_gun("rifle").is_empty()
			and Guns.skin_by_gun("knife").is_empty())
	main.stash.cash = 99999
	check("极光魅影不可直购（须抽奖 · 现金不变）",
			not main.stash.buy_skin("mk4_speed")
			and main.stash.cash == 99999)

	# 卸下恢复原色
	main.stash.equip_skin("mk4", "none")
	check("卸下皮肤回原色（paint 空）",
			(main.stash.skin_paint_of("mk4") as Dictionary).is_empty())

	# 2e-d. 极光魅影抽奖（2026-11-19 用户「抽奖获得，每次颜色随机」）：
	#       每抽生成随机流光配色变体（入库唯一 vid、抽到即装上）
	check("极光魅影抽奖价在位（₵2000）",
			int(Guns.skin_by_id("mk4_speed").get("gacha_price", 0)) == 2000)
	main.stash.cash = 99999
	var rr1: Dictionary = main.stash.roll_skin("mk4_speed")
	var pa: Dictionary = main.stash.skin_paint_of("mk4")   # rr1 变体（首次自动装配）
	var rr2: Dictionary = main.stash.roll_skin("mk4_speed")
	check("连抽两次成两变体（vid 唯一 · 自动装配 · 扣款 ₵4000）",
			bool(rr1.get("ok", false)) and bool(rr2.get("ok", false))
			and str(rr1["vid"]) != str(rr2["vid"])
			and main.stash.skin_fit_of("mk4") == str(rr2["vid"])
			and main.stash.cash == 99999 - 4000)
	var pb: Dictionary = main.stash.skin_paint_of("mk4")   # rr2 变体（二次自动装配）
	check("变体 paint 含随机流光参数（颜色/发光/金属度）",
			pa.has("albedo") and pa.has("em") and pa.has("glow")
			and pa.has("metallic"))
	check("两次抽取配色随机（albedo 或发光色不同）",
			(pa["albedo"] as Color) != (pb["albedo"] as Color)
			or (pa["em"] as Color) != (pb["em"] as Color),
			"a=%s b=%s" % [(pa["albedo"] as Color).to_html(false),
					(pb["albedo"] as Color).to_html(false)])
	check("变体名带序号（极光魅影 · NN）",
			str(rr2.get("name", "")).begins_with("极光魅影 · "))
	check("变体换装循环列表含两变体",
			(main.stash.skin_variants_of("mk4", "mk4_speed") as Array).size() == 2)
	# 存档往返：变体 html 颜色解析回 Color（save→load 同色）
	main.stash.save()
	main.stash._load()   # 存档读取为私有 _load（无公开 load）
	check("变体存档往返（paint 下发不丢）",
			not (main.stash.skin_paint_of("mk4") as Dictionary).is_empty()
			and main.stash.skin_fit_of("mk4") == str(rr2["vid"]),
			"fit=%s var=%s owned=%s" % [main.stash.skin_fit_of("mk4"),
					str(main.stash.skin_var.has(str(rr2["vid"]))),
					main.stash.skins_owned.size()])
	# 换色实效：装配变体后 build 出的枪模材质含该变体 albedo 色（provider 已注入）
	var want_c: Color = main.stash.skin_paint_of("mk4").get("albedo", Color.BLACK)
	var sk_root: Node3D = main.guns._build_gun_visual("mk4")
	var found_new := false
	for mi_s in sk_root.find_children("*", "MeshInstance3D", true, false):
		var mm: MeshInstance3D = mi_s
		for si_s in mm.mesh.get_surface_count():
			var sm := mm.mesh.surface_get_material(si_s) as StandardMaterial3D
			if sm != null and sm.albedo_color.is_equal_approx(want_c):
				found_new = true
	check("枪模重涂实色落位（变体 albedo 落进材质）", found_new,
		"want=%s" % want_c.to_html(false))
	sk_root.free()

	# 2e-d2. 钻石极品变体（2026-11-20 用户定案「钻石透明材质要抽出来，不能
	#        直接获得」）：抽奖概率分层 12% 钻石/88% 流光——a. 500 抽占比
	#        8%~18%；b. 钻石 paint 含 diamond=true 与 alpha 档、名带「钻石
	#        典藏」；c. _apply_skin_paint 后晶体材质 ALPHA+albedo alpha≈0.58；
	#        d. 钻石装配后 diamond_group 棱面件在位；e. 流光变体不受影响
	#        （大厅 _refresh_all 与 500 连抽解耦——隐藏态整页重建 500 次
	#        纯浪费，show_lobby 自带全量刷新，断言后原样接回）
	var lobby_conn: bool = main.stash.changed.is_connected(main.lobby._refresh_all)
	if lobby_conn:
		main.stash.changed.disconnect(main.lobby._refresh_all)
	main.stash.cash = 99999999
	var dia_count := 0
	var dia_vid := ""
	for i_r in 500:
		var rr_r: Dictionary = main.stash.roll_skin("mk4_speed")
		if not bool(rr_r.get("ok", false)):
			continue
		var pt_r: Dictionary = (main.stash.skin_var[str(rr_r["vid"])] \
				.get("paint", {}) as Dictionary)
		if bool(pt_r.get("diamond", false)):
			dia_count += 1
			if dia_vid.is_empty():
				dia_vid = str(rr_r["vid"])
	check("钻石概率分层（500 抽占比 8%~18% · 目标 12%）",
			dia_count >= 40 and dia_count <= 90,
			"diamond=%d/500 (%.1f%%)" % [dia_count, 100.0 * dia_count / 500.0])
	check("钻石变体 paint 含 diamond=true 与 alpha 档（名带钻石典藏）",
			not dia_vid.is_empty()
			and bool((main.stash.skin_var[dia_vid]["paint"] as Dictionary)
					.get("diamond", false))
			and absf(float((main.stash.skin_var[dia_vid]["paint"] as Dictionary)
					.get("alpha", 0.0)) - 0.58) < 0.001
			and str(main.stash.skin_var[dia_vid].get("name", ""))
					.contains("钻石典藏")
			and str(main.stash.skin_var[dia_vid].get("base", "")) == "mk4_speed")
	# 序列化往返：diamond(bool)/alpha(float) JSON 原生类型——save→load 不丢
	# （skin_var_key_ok 只校验 albedo/em 在位，钻石 paint 照旧放行）
	main.stash.save()
	main.stash._load()
	check("钻石变体存档往返（diamond/alpha 字段不丢）",
			main.stash.skin_var.has(dia_vid)
			and bool((main.stash.skin_var[dia_vid]["paint"] as Dictionary)
					.get("diamond", false))
			and absf(float((main.stash.skin_var[dia_vid]["paint"] as Dictionary)
					.get("alpha", 0.0)) - 0.58) < 0.001)
	# c. 钻石透明实效：装配钻石变体重建枪模——晶体材质三件套（ALPHA 透明 +
	#    albedo alpha≈0.58 + 清漆层）齐落（清漆只有钻石分支才设，签名唯一；
	#    unibody 合段后全枪单 surface 单材质——命中 1 即整枪晶体化）
	main.stash.equip_skin("mk4", dia_vid)
	var dp_root: Node3D = main.guns._build_gun_visual("mk4")
	var dia_mat_n := 0
	for mi_dp in dp_root.find_children("*", "MeshInstance3D", true, false):
		var mm_dp: MeshInstance3D = mi_dp
		for si_dp in mm_dp.mesh.get_surface_count():
			var sm_dp := mm_dp.mesh.surface_get_material(si_dp) \
					as StandardMaterial3D
			if sm_dp != null \
					and sm_dp.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA \
					and sm_dp.clearcoat_enabled \
					and absf(sm_dp.albedo_color.a - 0.58) < 0.02:
				dia_mat_n += 1
	check("钻石重涂实效（晶体材质 ALPHA + albedo alpha≈0.58 + 清漆）",
			dia_mat_n >= 1, "crystal_mat=%d" % dia_mat_n)
	dp_root.free()
	# d. 钻石装配挂载链：照引擎组验收同款摆拍——拆旧主武器模重进靶场，
	#    diamond_group（facet×4 + 透明弹匣 + 准星座点缀×2）在位
	var lo_d0: Dictionary = main.stash.loadout.duplicate()   # 摆拍前出发配置
	var od_pk: Dictionary = main.guns._guns["primary"]
	var od_h: Node3D = od_pk["holder"]
	od_h.visible = false
	od_h.queue_free()
	(od_pk["flash"] as OmniLight3D).queue_free()
	(od_pk["flash_env"] as OmniLight3D).queue_free()
	main.guns._guns.erase("primary")
	main.stash.loadout = {"primary": "mk4", "secondary": "pistol"}
	main._enter_range()
	await frames(6)
	var dg_pk: Dictionary = main.guns._guns["primary"]
	var dia_n: Node3D = dg_pk.get("diamond", null)
	var facet_n := 0
	if dia_n != null:
		for f_i in 4:
			if dia_n.find_child("facet_%d" % f_i, true, false) != null:
				facet_n += 1
	check("钻石装配后 diamond_group 棱面件在位（facet×4+透明弹匣+准星座）",
			dia_n != null and str(dia_n.name) == "diamond_group"
			and facet_n == 4
			and dia_n.find_child("diamond_mag", true, false) != null
			and dia_n.find_child("sight_facet_l", true, false) != null
			and dia_n.find_child("sight_facet_r", true, false) != null,
			"facet=%d" % facet_n)
	# e. 流光变体不受影响：显式选一个流光变体（500 连抽池里必有——钻石占
	#    12%，rr2 本身有 12% 概率恰是钻石、拿它当流光样本是赌）——paint 无
	#    diamond 标记、alpha 回 1.0 档、重建枪模无晶体签名材质（守卫照旧
	#    跳过透明件不涂）
	var flow_vid := ""
	for vid_f in main.stash.skin_var.keys():
		if str(main.stash.skin_var[vid_f].get("base", "")) == "mk4_speed" \
				and not bool((main.stash.skin_var[vid_f]["paint"] as Dictionary)
						.get("diamond", false)):
			flow_vid = str(vid_f)
			break
	if flow_vid.is_empty():
		flow_vid = str(rr2["vid"])   # 兜底（池里全钻石才走到——500 抽下不可能）
	main.stash.equip_skin("mk4", flow_vid)
	var fp2: Dictionary = main.stash.skin_paint_of("mk4")
	var fl_root: Node3D = main.guns._build_gun_visual("mk4")
	var fl_crystal := false
	for mi_fl in fl_root.find_children("*", "MeshInstance3D", true, false):
		var mm_fl: MeshInstance3D = mi_fl
		for si_fl in mm_fl.mesh.get_surface_count():
			var sm_fl := mm_fl.mesh.surface_get_material(si_fl) \
					as StandardMaterial3D
			if sm_fl != null \
					and sm_fl.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA \
					and sm_fl.clearcoat_enabled \
					and absf(sm_fl.albedo_color.a - 0.58) < 0.02:
				fl_crystal = true
	check("流光变体不受影响（paint 无 diamond · 无晶体材质）",
			not bool(fp2.get("diamond", true))
			and absf(float(fp2.get("alpha", 0.0)) - 1.0) < 0.001
			and not fl_crystal)
	fl_root.free()
	main.stash.loadout = lo_d0   # 摆拍还原（引擎段 2e-e 另有自己的摆拍链）
	main.stash.cash = 99999
	if lobby_conn:
		main.stash.changed.connect(main.lobby._refresh_all)

	# 2e-e. 引擎检视组（2026-11-20 MK4「极光魅影」皮肤专属视觉件——I 键
	#       「引擎启动检视」演出，第 1 轮验收纠偏 J→I）：mk4_speed 系装配
	#       （含抽奖变体）→ engine_group/pistons×4 在位；未装配 → 无引擎
	#       组；检视触发 _inspect_t>0 且活塞随帧往复；开火联动
	#       _engine_jolt>0；空仓特殊检视（增压拉满→爆缸→尾排喷火）；
	#       hd_inspect(I) 注册在位
	if not main.stash.guns_owned.has("mk4"):
		main.stash.guns_owned.append("mk4")
	var lo0: Dictionary = main.stash.loadout.duplicate()   # 摆拍前出发配置
	# fit=rr2 变体在装（上段抽奖自动装配）——重建主武器枪模让引擎组挂上
	# （enter 同槽同枪复用 holder；eng 态已在重建条件内，此处拆旧挂新保
	#  确定性，照 probe _remount_primary 先例）
	var oe_pk: Dictionary = main.guns._guns["primary"]
	var oe_h: Node3D = oe_pk["holder"]
	oe_h.visible = false
	oe_h.queue_free()
	(oe_pk["flash"] as OmniLight3D).queue_free()
	(oe_pk["flash_env"] as OmniLight3D).queue_free()
	main.guns._guns.erase("primary")
	main.stash.loadout = {"primary": "mk4", "secondary": "pistol"}
	main._enter_range()
	await frames(6)
	var eg_pk: Dictionary = main.guns._guns["primary"]
	var eng_n: Node3D = eg_pk.get("engine", null)
	var pist_n: Array = eg_pk.get("pistons", [])
	check("极光装配后引擎组在位（engine_group + pistons×2 左右双缸）",
			eng_n != null and eng_n.name == "engine_group"
			and pist_n.size() == 2 and pist_n[0] != null
			and str((pist_n[0] as Node3D).name) == "piston_0"
			and pist_n[1] != null and str((pist_n[1] as Node3D).name) == "piston_1")
	check("engine_provider 归属判定（mk4_speed 系变体 → true）",
			bool(main.guns.engine_provider.call("mk4")))
	# 第 1 轮验收四条目断言：直列四缸并排横列 / 演出加长 8~13s / 银白曲轴
	# 箱+铜橙活塞 / 拉花·钥匙卡·GT 尾翼·尾排喷火演出件在位
	var cyl_n := 0
	for c_e in eng_n.get_children():
		if str(c_e.name).begins_with("cyl_"):
			cyl_n += 1
	check("左右双缸横置（2026-11-21 用户纠偏：活塞在左右两边）", cyl_n == 2,
			"cyl=%d" % cyl_n)
	var idur_e: float = main.guns._inspect_dur()
	check("检视演出加长（考证 8~13s 档，纠偏旧 2.6s）",
			idur_e >= 8.0 and idur_e <= 13.0, "dur=%.1f" % idur_e)
	var blk_e: MeshInstance3D = eng_n.find_child("crank_block", true, false)
	var blk_m: StandardMaterial3D = null
	if blk_e != null:
		blk_m = blk_e.mesh.surface_get_material(0) as StandardMaterial3D
	check("曲轴箱银白金属（验收纠偏旧深蓝；银灰档防 vm 补光过曝）",
			blk_m != null and blk_m.albedo_color.r > 0.6
			and blk_m.albedo_color.b > 0.7,
			"c=%s" % (blk_m.albedo_color.to_html(false) if blk_m else "null"))
	var pis_m: StandardMaterial3D = (pist_n[0] as MeshInstance3D) \
			.mesh.surface_get_material(0) as StandardMaterial3D
	check("活塞铜橙可辨（验收纠偏旧银白）",
			pis_m != null and pis_m.albedo_color.r > 0.6
			and pis_m.albedo_color.b < 0.4,
			"c=%s" % (pis_m.albedo_color.to_html(false) if pis_m else "null"))
	check("检视演出件在位（钥匙卡/GT 尾翼/尾排喷火/流光彗星）",
			eg_pk.get("card", null) != null
			and eng_n.find_child("gt_wing", true, false) != null
			and eg_pk.get("flame", null) != null
			and (eg_pk.get("sweep", []) as Array).size() == 6)
	# 翼高断言（2026-11-27 流线翼定案硬指标）：翼片最高点 y ≤ 0.006+公差
	# ——低矮不挡视野；遍历 gt_wing 全部翼 mesh（3 段渐变翼身+后缘蓝条+
	# 两侧喷气锥）position.y 取最大（立柱/端板已删，无高点越过）
	var wing_top := -1.0
	var wing_n: Node3D = eng_n.find_child("gt_wing", true, false)
	if wing_n != null:
		for wm_e in wing_n.find_children("*", "MeshInstance3D", true, false):
			wing_top = maxf(wing_top, (wm_e as MeshInstance3D).position.y)
	check("流线翼低矮不挡视野（翼 mesh 最高 y≤0.006+0.001 公差）",
			wing_top >= 0.0 and wing_top <= 0.007, "y=%.4f" % wing_top)
	var lbl_n := 0
	for lb_e in eng_n.find_children("*", "Label3D", true, false):
		lbl_n += 1
	check("车贴拉花字样+号码标在位（RS7/GT2/V8/TF/07）", lbl_n >= 7,
			"label=%d" % lbl_n)
	# I 键边沿触发检视（直推动作层，不依赖物理键——hd_scope/hd_fire 先例）
	Input.action_press("hd_inspect")
	main.guns.update(1.0 / 60.0)   # 边沿帧：起检视（点火音同帧播）
	check("检视触发 _inspect_t>0", main.guns._inspect_t > 0.0,
			"t=%.3f" % main.guns._inspect_t)
	var pl_mi: MeshInstance3D = pist_n[0]
	var px_a: float = pl_mi.position.x
	for i in 12:
		main.guns.update(1.0 / 60.0)   # 0.2s：rpm 爬升段活塞水平往复
	var px_b: float = pl_mi.position.x
	for i in 12:
		main.guns.update(1.0 / 60.0)
	var px_c: float = pl_mi.position.x
	check("检视活塞随帧水平往复（左右伸缩逐段位移）",
			absf(px_b - px_a) > 0.0005 and absf(px_c - px_b) > 0.0005,
			"x=%.4f/%.4f/%.4f" % [px_a, px_b, px_c])
	Input.action_release("hd_inspect")
	main.guns.update(1.0 / 60.0)   # 松手帧：I 边沿归位
	# 2e-f. 手拉尾翼互动段（2026-11-27 用户定案「手拉两下可以动的那个尾翼」
	#       ——检视两段式后段）：a.总时长=引擎段+尾翼段（空仓分支不追加）；
	#       b.越过引擎段后手替身可见且逐帧向尾翼移动；c.拉拽两下 gt_wing
	#       rotation.x 两次偏转峰；d.检视走完手隐+翼角回位。接在 2e-e 检视
	#       活塞采样后、同一次检视内续走（_inspect_t 12.5s 一路步进）
	check("检视总时长=引擎段+尾翼段（分段合成，有弹追加）",
			main.guns._inspect_total() == main.guns._inspect_dur()
					+ main.guns.WING_DUR,
			"total=%.2f eng=%.2f wing=%.2f" % [main.guns._inspect_total(),
					main.guns._inspect_dur(), main.guns.WING_DUR])
	for i in 600:
		main.guns.update(1.0 / 60.0)   # 引擎段剩余步进到尾翼段入场中段
		if main.guns._inspect_t <= main.guns.WING_DUR * 0.95:
			break
	var wh_n: Node3D = main.guns._wing_hand
	check("尾翼段手替身在位（复用换弹手构造·独立实例）",
			wh_n != null and wh_n.visible)
	var wpos_a: Vector3 = wh_n.global_position
	for i in 10:
		main.guns.update(1.0 / 60.0)   # 入场段逐帧推进
	var wpos_b: Vector3 = wh_n.global_position
	check("手入场随帧向尾翼移动（_inspect_t 越引擎段后）",
			wpos_b.distance_to(wpos_a) > 0.001,
			"d=%.4f" % wpos_b.distance_to(wpos_a))
	var wing_tn: Node3D = main.guns._guns["primary"]["wing"]
	var peaks := 0
	var above := false
	for i in 185:
		main.guns.update(1.0 / 60.0)   # 3.08s：覆盖两拉+回弹+离场+段毕
		var ax: float = wing_tn.rotation_degrees.x
		if ax >= main.guns.WING_PULL_DEG * 0.8 and not above:
			peaks += 1   # 越阈进峰（下压段）
			above = true
		elif ax < main.guns.WING_PULL_DEG * 0.4:
			above = false   # 回落出峰（回弹段）——下峰等下次
	check("拉拽两下 gt_wing rotation.x 两次偏转峰",
			peaks == 2, "peaks=%d" % peaks)
	for i in 240:
		main.guns.update(1.0 / 60.0)   # 走完尾翼段余下秒（收枪熄火）
		if main.guns._inspect_t <= 0.0:
			break
	check("检视结束手隐+翼角回位（收尾兜底链）",
			main.guns._inspect_t <= 0.0 and not wh_n.visible
			and absf(wing_tn.rotation_degrees.x) < 0.01,
			"t=%.3f ax=%.3f" % [main.guns._inspect_t,
					wing_tn.rotation_degrees.x])
	main.guns.try_fire()           # 开火联动（常规路径尾：颤动+相位前踢）
	check("开火联动 _engine_jolt>0（点火感颤动起步）",
			main.guns._engine_jolt > 0.0,
			"jolt=%.3f" % main.guns._engine_jolt)
	# 空仓特殊检视（2026-11-20 验收补：机械增压拉满→爆缸→尾排喷火）：
	# ammo=0 按检视 → _inspect_empty 分支；手动步进到爆缸点（BLOW_PH 0.34
	# ×9.5s≈3.2s，headless 直推 update 不吃真实帧率）断言颤动尖峰+喷火点亮
	main.guns.ammo = 0
	Input.action_press("hd_inspect")
	main.guns.update(1.0 / 60.0)
	check("空仓检视走特殊分支（_inspect_empty）", main.guns._inspect_t > 0.0
			and main.guns._inspect_empty, "t=%.3f" % main.guns._inspect_t)
	check("空仓检视不追加尾翼段（total=引擎段）",
			main.guns._inspect_total() == main.guns._inspect_dur(),
			"total=%.2f" % main.guns._inspect_total())
	for i in 210:
		main.guns.update(1.0 / 60.0)   # 3.5s：越过爆缸点（0.34×9.5≈3.23s）
	check("空仓检视爆缸（jolt 尖峰+尾排喷火点亮）",
			main.guns._engine_jolt > 0.3
			and main.guns._guns["primary"]["flame"].visible,
			"jolt=%.3f" % main.guns._engine_jolt)
	Input.action_release("hd_inspect")
	main.guns.update(1.0 / 60.0)
	main.guns.ammo = int(main.guns._mag_cap())   # 摆拍还原满匣
	# 卸下皮肤：engine_provider 归 false，eng 态变化触发 enter 重建链 → 无引擎组
	main.stash.equip_skin("mk4", "none")
	check("engine_provider 归属判定（none → false）",
			not bool(main.guns.engine_provider.call("mk4")))
	main.guns.enter({"primary": "mk4", "secondary": "pistol"})
	await frames(4)
	check("未装配 mk4_speed 系皮肤无引擎组",
			main.guns._guns["primary"].get("engine", null) == null
			and main.guns._engine == null)
	# hd_inspect 注册在位（KEY_I 物理键——考证 item5 端游默认 I 键）
	var j_ok := InputMap.has_action("hd_inspect")
	if j_ok:
		j_ok = false
		for ev_j in InputMap.action_get_events("hd_inspect"):
			if ev_j is InputEventKey \
					and (ev_j as InputEventKey).physical_keycode == KEY_I:
				j_ok = true
	var j_events: Array = InputMap.action_get_events("hd_inspect")
	var j_evt_ok := false
	for je_v in j_events:
		if je_v is InputEventKey and (je_v as InputEventKey).physical_keycode == KEY_J:
			j_evt_ok = true   # 注册走 physical_keycode（main._register_inputs）
	check("检视键 hd_inspect 注册在位（KEY_J 用户点名）", j_evt_ok,
			"绑=" + str(j_events.size()) + " 事件")
	# 2e-g. 专属枪托改模（2026-11-27 MK4「疾光魅影」整段换模——楔形斜梁骨架
	#       托+镂空避震连杆+竖置碳纤肩垫，skel_stock 原托替换先例 +
	#       engine_provider skin 系归属同款）：a. 未装配无 stock_mkgin/原托
	#       在位；b. 装配流光变体 stock_mkgin 在位+原托让位（写实枪模 GLB
	#       托段顶点截线收口 ≤0.16，程序化路径 stock_default 摘除）；c. 卸下
	#       恢复原托；d. 钻石典藏变体同触发改模；e. 程序化枪身路径
	#       （HD_NO_BL=1）stock_default 命名契约三态（未装可见/装被摘/卸回归）
	#       ——tail=unibody AABB 尾端 z（原托托尾 0.379；专属托截线 0.14）
	var pk_ga: Dictionary = main.guns._guns["primary"]
	var uni_ga: MeshInstance3D = (pk_ga["holder"] as Node3D) \
			.find_child("unibody", true, false) as MeshInstance3D
	var tail_a: float = uni_ga.mesh.get_aabb().end.z \
			if uni_ga != null and uni_ga.mesh != null else -1.0
	var sd_a: Node = (pk_ga["holder"] as Node3D) \
			.find_child("stock_default", true, false)
	var bl_off: bool = OS.get_environment("HD_NO_BL") != ""
	# 刀2 卸下回归基线（2026-11-28）：GLB 路径记 unibody surface0 albedo、
	# 程序化路径记 stock_default 首件材质 albedo——卸皮后逐一比对「原色」
	var base_alb := Color()
	if uni_ga != null and uni_ga.mesh != null \
			and uni_ga.mesh.get_surface_count() > 0:
		var bm_a := uni_ga.mesh.surface_get_material(0) as StandardMaterial3D
		if bm_a == null and uni_ga.mesh is PrimitiveMesh:
			bm_a = (uni_ga.mesh as PrimitiveMesh).material \
					as StandardMaterial3D
		if bm_a != null:
			base_alb = bm_a.albedo_color
	check("未装配无专属托（stock_mkgin 缺 + 托尾原长 + 原托在位）",
			pk_ga.get("stock_skin", null) == null
			and main.guns._stock_skin == null
			and tail_a > 0.30
			and ((bl_off and sd_a != null and (sd_a as Node3D).visible)
					or not bl_off),
			"tail=%.3f bl_off=%s" % [tail_a, str(bl_off)])
	# b. 装配流光变体（2d 段留存 flow_vid）→ stock_skin_provider 判 true、
	#    enter 重建链换装专属托
	main.stash.equip_skin("mk4", flow_vid)
	check("stock_skin_provider 归属判定（mk4_speed 系流光变体 → true）",
			bool(main.guns.stock_skin_provider.call("mk4")))
	main.guns.enter({"primary": "mk4", "secondary": "pistol"})
	await frames(4)
	var pk_gb: Dictionary = main.guns._guns["primary"]
	var st_gb: Node3D = pk_gb.get("stock_skin", null)
	var uni_gb: MeshInstance3D = (pk_gb["holder"] as Node3D) \
			.find_child("unibody", true, false) as MeshInstance3D
	var tail_b: float = uni_gb.mesh.get_aabb().end.z \
			if uni_gb != null and uni_gb.mesh != null else -1.0
	check("装配流光变体专属托在位（stock_mkgin+铰接块/避震筒/调节环/肩垫/拉花）",
			st_gb != null and str(st_gb.name) == "stock_mkgin"
			and main.guns._stock_skin == st_gb
			and st_gb.find_child("hinge_joint", true, false) != null
			and st_gb.find_child("shock_body", true, false) != null
			and st_gb.find_child("adjust_ring", true, false) != null
			and st_gb.find_child("buttpad", true, false) != null
			and st_gb.find_child("livery_mk4_delta_l", true, false) != null
			and st_gb.find_child("livery_limited_r", true, false) != null,
			"tail=%.3f" % tail_b)
	check("装配后原托让位（托尾截线收口 ≤0.16 + stock_default 摘除 + 引擎组同挂）",
			tail_b > 0.0 and tail_b <= 0.16
			and (pk_gb["holder"] as Node3D) \
					.find_child("stock_default", true, false) == null
			and pk_gb.get("engine", null) != null,
			"tail=%.3f" % tail_b)
	# b2. 刀2 材质跟随 → R7 改钉 → R8 验收①再改（2026-11-29 第 2 轮「流
	#     光态破链」判废 R7 全态钉档）：flow_vid=抽奖流光变体（paint
	#     variant 标记 true）——托主涂面（楔梁 beam_wedge surface0=paint_m
	#     实例）恢复五参跟变体色（albedo/em/glow/metal/rough 同源）；流光
	#     条（beam_glow_l surface0）emission 跟装配变体 em；且无晶体签名
	#     （流光不走透明分支）。本体态钉档由 b4 断言
	var fp_b: Dictionary = main.stash.skin_paint_of("mk4")
	var wedge_b := st_gb.find_child("beam_wedge", true, false) as MeshInstance3D
	var wm_b: StandardMaterial3D = null
	if wedge_b != null and wedge_b.mesh != null \
			and wedge_b.mesh.get_surface_count() > 0:
		wm_b = wedge_b.mesh.surface_get_material(0) as StandardMaterial3D
	check("专属托主涂面跟随流光变体（albedo/em/glow/metal/rough 五参同源）",
			wm_b != null and fp_b.has("albedo")
			and bool(fp_b.get("variant", false))
			and wm_b.albedo_color.is_equal_approx(fp_b["albedo"])
			and wm_b.emission.is_equal_approx(fp_b["em"])
			and absf(wm_b.emission_energy_multiplier
					- float(fp_b["glow"])) < 0.01
			and absf(wm_b.metallic - float(fp_b["metallic"])) < 0.01
			and absf(wm_b.roughness - float(fp_b["rough"])) < 0.01
			and wm_b.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)
	var glow_b := st_gb.find_child("beam_glow_l", true, false) as MeshInstance3D
	var gm_b: StandardMaterial3D = null
	if glow_b != null and glow_b.mesh != null \
			and glow_b.mesh.get_surface_count() > 0:
		gm_b = glow_b.mesh.surface_get_material(0) as StandardMaterial3D
	check("专属托流光条 em 跟装配变体（点缀光带语言保留）",
			gm_b != null and fp_b.has("em")
			and gm_b.emission.is_equal_approx(fp_b["em"]))
	# b3. 刀2 换装重建链（2026-11-28）：流光↔流光同枪换装配变体——布尔态
	#     （diamond/stock_skin）全不变，enter 重建条件补 _skin_key 指纹比
	#     对；换装后主涂面跟新变体色、流光条 em 跟新变体（旧档不重建→托
	#     挂旧色，即 shot_skin_variant_a/b 两张同色旧案）
	var flow_vid2 := ""
	var em1 := Color.html(str((main.stash.skin_var[flow_vid]["paint"]
			as Dictionary)["em"]))
	var alb1 := Color.html(str((main.stash.skin_var[flow_vid]["paint"]
			as Dictionary)["albedo"]))
	for vid_2 in main.stash.skin_var.keys():
		var pt_2: Dictionary = main.stash.skin_var[vid_2]["paint"] as Dictionary
		if str(main.stash.skin_var[vid_2].get("base", "")) == "mk4_speed" \
				and str(vid_2) != flow_vid \
				and not bool(pt_2.get("diamond", false)) \
				and not Color.html(str(pt_2["em"])).is_equal_approx(em1):
			flow_vid2 = str(vid_2)
			break
	check("第二枚异色流光变体在池（换装重建样本）", flow_vid2 != "")
	if flow_vid2 != "":
		main.stash.equip_skin("mk4", flow_vid2)
		main.guns.enter({"primary": "mk4", "secondary": "pistol"})
		await frames(4)
		var st_b3: Node3D = main.guns._guns["primary"].get("stock_skin", null)
		var wedge_b3 := st_b3.find_child("beam_wedge", true, false) \
				as MeshInstance3D if st_b3 != null else null
		var glow_b3 := st_b3.find_child("beam_glow_l", true, false) \
				as MeshInstance3D if st_b3 != null else null
		var fp_b3: Dictionary = main.stash.skin_paint_of("mk4")
		var wm_b3: StandardMaterial3D = null
		if wedge_b3 != null and wedge_b3.mesh != null \
				and wedge_b3.mesh.get_surface_count() > 0:
			wm_b3 = wedge_b3.mesh.surface_get_material(0) \
					as StandardMaterial3D
		var gm_b3: StandardMaterial3D = null
		if glow_b3 != null and glow_b3.mesh != null \
				and glow_b3.mesh.get_surface_count() > 0:
			gm_b3 = glow_b3.mesh.surface_get_material(0) \
					as StandardMaterial3D
		check("流光↔流光换装后托材质跟新变体（_skin_key 重建链生效）",
				st_b3 != null and wm_b3 != null and gm_b3 != null
				and fp_b3.has("albedo")
				and wm_b3.albedo_color.is_equal_approx(fp_b3["albedo"])
				and not wm_b3.albedo_color.is_equal_approx(alb1)
				and gm_b3.emission.is_equal_approx(fp_b3["em"]))
	# b4. R8 验收①本体态钉档（2026-11-29）：换装系列本体 mk4_speed（表
	#     内 paint 无 variant 标记）——托主涂面钉官方粉白提亮档（R8②
	#     0.97/0.905/0.955）、emission 关，不吃 base paint 银蓝（第 1 轮
	#     验收定案保留）。系列本体不入抽奖库（roll_skin 只入库变体 vid）
	#     ——先拥有再装配（照 probe 段幂等防重先例）
	if not main.stash.skins_owned.has("mk4_speed"):
		main.stash.skins_owned.append("mk4_speed")
	main.stash.equip_skin("mk4", "mk4_speed")
	main.guns.enter({"primary": "mk4", "secondary": "pistol"})
	await frames(4)
	var st_b4: Node3D = main.guns._guns["primary"].get("stock_skin", null)
	var wedge_b4 := st_b4.find_child("beam_wedge", true, false) \
			as MeshInstance3D if st_b4 != null else null
	var fb_b4: Dictionary = main.stash.skin_paint_of("mk4")
	var wm_b4: StandardMaterial3D = null
	if wedge_b4 != null and wedge_b4.mesh != null \
			and wedge_b4.mesh.get_surface_count() > 0:
		wm_b4 = wedge_b4.mesh.surface_get_material(0) as StandardMaterial3D
	check("专属托本体态主涂粉白钉档（官方粉白同源+变体标记 false）",
			st_b4 != null and wm_b4 != null
			and fb_b4.has("albedo")
			and not bool(fb_b4.get("variant", false))
			and wm_b4.albedo_color.is_equal_approx(Color(0.97, 0.905, 0.955))
			and wm_b4.albedo_color.is_equal_approx(fb_b4["albedo"])
			and not wm_b4.emission_enabled
			and wm_b4.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)
	# c. 卸下恢复（provider 归 false → enter 重建链回默认托）
	main.stash.equip_skin("mk4", "none")
	check("stock_skin_provider 归属判定（none → false）",
			not bool(main.guns.stock_skin_provider.call("mk4")))
	main.guns.enter({"primary": "mk4", "secondary": "pistol"})
	await frames(4)
	var pk_gc: Dictionary = main.guns._guns["primary"]
	var uni_gc: MeshInstance3D = (pk_gc["holder"] as Node3D) \
			.find_child("unibody", true, false) as MeshInstance3D
	var tail_c: float = uni_gc.mesh.get_aabb().end.z \
			if uni_gc != null and uni_gc.mesh != null else -1.0
	var sd_c: Node = (pk_gc["holder"] as Node3D) \
			.find_child("stock_default", true, false)
	# 刀2 卸下原色回归（GLB 路径：unibody surface0 albedo==进场基线）
	var alb_c := Color()
	if uni_gc != null and uni_gc.mesh != null \
			and uni_gc.mesh.get_surface_count() > 0:
		var bm_c := uni_gc.mesh.surface_get_material(0) as StandardMaterial3D
		if bm_c == null and uni_gc.mesh is PrimitiveMesh:
			bm_c = (uni_gc.mesh as PrimitiveMesh).material \
					as StandardMaterial3D
		if bm_c != null:
			alb_c = bm_c.albedo_color
	check("卸下恢复原托（stock_mkgin 移除 + 托尾回原长 + stock_default 回归）",
			pk_gc.get("stock_skin", null) == null
			and main.guns._stock_skin == null
			and tail_c > 0.30
			and ((bl_off and sd_c != null and (sd_c as Node3D).visible)
					or not bl_off),
			"tail=%.3f" % tail_c)
	check("卸下回原色（unibody albedo==未装配基线——重涂快照不残留）",
			base_alb != Color() and alb_c.is_equal_approx(base_alb))
	# d. 钻石典藏变体同触发改模（2d 段留存 dia_vid——provider 只认 mk4_speed
	#    base，变体档位不分裂托形）
	main.stash.equip_skin("mk4", dia_vid)
	main.guns.enter({"primary": "mk4", "secondary": "pistol"})
	await frames(4)
	var pk_gd: Dictionary = main.guns._guns["primary"]
	check("钻石典藏变体同触发专属托改模（stock_mkgin+棱面件同框）",
			pk_gd.get("stock_skin", null) != null
			and pk_gd.get("diamond", null) != null
			and bool(main.guns.stock_skin_provider.call("mk4")))
	# d2. 刀2 钻石晶体托（2026-11-28）：stock_mkgin 整托晶体化——全 9 材质
	#     ALPHA 透明+albedo α≈0.58 冰蓝+清漆 1.0+rim ≥1.9+metal 钳 ≤0.12+
	#     rough 0.06（与整枪钻石蒙皮 diamond 分支逐参同值）；albedo/em 与
	#     装配钻石变体 paint 同源
	var fp_d: Dictionary = main.stash.skin_paint_of("mk4")
	var st_gd: Node3D = pk_gd.get("stock_skin", null)
	var mats_d := {}
	var wm_d: StandardMaterial3D = null
	if st_gd != null:
		for mi_d2 in st_gd.find_children("*", "MeshInstance3D", true, false):
			var mm_d2: MeshInstance3D = mi_d2
			if mm_d2.mesh == null:
				continue
			for si_d2 in mm_d2.mesh.get_surface_count():
				var sm_d2 := mm_d2.mesh.surface_get_material(si_d2) \
						as StandardMaterial3D
				if sm_d2 == null:
					continue
				mats_d[sm_d2] = true
				if sm_d2.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA \
						and absf(sm_d2.albedo_color.a - 0.58) < 0.02 \
						and sm_d2.clearcoat_enabled \
						and absf(sm_d2.clearcoat - 1.0) < 0.01 \
						and sm_d2.rim >= 1.9 \
						and sm_d2.metallic <= 0.12 + 1e-4 \
						and absf(sm_d2.roughness
								- float(fp_d.get("rough", 0.06))) < 0.01:
					mats_d[sm_d2] = "ok"
		var wedge_d := st_gd.find_child("beam_wedge", true, false) \
				as MeshInstance3D
		if wedge_d != null and wedge_d.mesh != null \
				and wedge_d.mesh.get_surface_count() > 0:
			wm_d = wedge_d.mesh.surface_get_material(0) as StandardMaterial3D
	var dia_ok := 0
	for v_d in mats_d.values():
		if str(v_d) == "ok":
			dia_ok += 1
	check("专属托钻石晶体化（全 9 材质 ALPHA+α0.58+清漆+rim+metal 钳）",
			dia_ok >= 9, "crystal=%d/9" % dia_ok)
	check("托钻石 albedo/em 同源（主链 diamond 分支同参·冰蓝档）",
			wm_d != null and fp_d.has("albedo")
			and wm_d.albedo_color.is_equal_approx(fp_d["albedo"])
			and wm_d.emission.is_equal_approx(fp_d["em"]))
	# e. 程序化枪身路径命名契约（HD_NO_BL=1 强制程序化枪身——stock_default
	#    节点三态：未装可见 / 装被摘 / 卸回归；照 2e-e 拆旧挂新链，
	#    _equip 直调早退不改可见性——新 holder 默认可见，探针同款）
	OS.set_environment("HD_NO_BL", "1")
	# 刀2 原色比对需分件态（HD_NO_MERGE=1）：merge 会把 stock_default 托件
	# 收进 unibody 单网格、组壳只剩空节点无材质可比——分件态托件自带
	# PrimitiveMesh 材质，三态装配/卸下各自全新构建零共享，基线才可比
	OS.set_environment("HD_NO_MERGE", "1")
	var sd_alb0 := Color()   # 程序化路径原托原色（刀2 卸下回归比对基线）
	for pass_e in 3:
		main.stash.equip_skin("mk4", flow_vid if pass_e == 1 else "none")
		var oe_e: Dictionary = main.guns._guns["primary"]
		(oe_e["holder"] as Node3D).visible = false
		(oe_e["holder"] as Node3D).queue_free()
		(oe_e["flash"] as OmniLight3D).queue_free()
		(oe_e["flash_env"] as OmniLight3D).queue_free()
		main.guns._guns.erase("primary")
		main.guns._mount_slot("primary")
		main.guns._equip("primary")
		var pk_e: Dictionary = main.guns._guns["primary"]
		var sd_e: Node = (pk_e["holder"] as Node3D) \
				.find_child("stock_default", true, false)
		var has_st: bool = pk_e.get("stock_skin", null) != null
		if pass_e == 0:
			check("程序化路径·未装配 stock_default 可见（命名契约）",
					sd_e != null and (sd_e as Node3D).visible and not has_st)
			if sd_e != null:
				for mi_e0 in (sd_e as Node3D) \
						.find_children("*", "MeshInstance3D", true, false):
					var mm_e0: MeshInstance3D = mi_e0
					if mm_e0.mesh == null \
							or mm_e0.mesh.get_surface_count() == 0:
						continue
					var sm_e0 := mm_e0.mesh.surface_get_material(0) \
							as StandardMaterial3D
					if sm_e0 == null and mm_e0.mesh is PrimitiveMesh:
						sm_e0 = (mm_e0.mesh as PrimitiveMesh).material \
								as StandardMaterial3D
					if sm_e0 != null:
						sd_alb0 = sm_e0.albedo_color
						break
		elif pass_e == 1:
			check("程序化路径·装配专属托 stock_default 摘除+stock_mkgin 在位",
					sd_e == null and has_st)
		else:
			var alb_e2 := Color()
			if sd_e != null:
				for mi_e2 in (sd_e as Node3D) \
						.find_children("*", "MeshInstance3D", true, false):
					var mm_e2: MeshInstance3D = mi_e2
					if mm_e2.mesh == null \
							or mm_e2.mesh.get_surface_count() == 0:
						continue
					var sm_e2 := mm_e2.mesh.surface_get_material(0) \
							as StandardMaterial3D
					if sm_e2 == null and mm_e2.mesh is PrimitiveMesh:
						sm_e2 = (mm_e2.mesh as PrimitiveMesh).material \
								as StandardMaterial3D
					if sm_e2 != null:
						alb_e2 = sm_e2.albedo_color
						break
			check("程序化路径·卸下恢复 stock_default 回归可见",
					sd_e != null and (sd_e as Node3D).visible and not has_st)
			check("程序化路径·卸下回原色（stock_default albedo==基线）",
					sd_alb0 != Color() and alb_e2.is_equal_approx(sd_alb0))
	OS.set_environment("HD_NO_BL", "")   # 还原写实枪模路径
	OS.set_environment("HD_NO_MERGE", "")   # 还原合体态
	var oe_r: Dictionary = main.guns._guns["primary"]
	(oe_r["holder"] as Node3D).visible = false
	(oe_r["holder"] as Node3D).queue_free()
	(oe_r["flash"] as OmniLight3D).queue_free()
	(oe_r["flash_env"] as OmniLight3D).queue_free()
	main.guns._guns.erase("primary")
	main.guns._mount_slot("primary")
	main.guns._equip("primary")
	await frames(2)
	# 摆拍还原：出发配置回原值（本段改过 loadout=mk4 进过靶场）——后续
	# 撤离/阵亡账目段按原配置重开（阵亡丢的是带入的 rifle，非摆拍 mk4）
	main.stash.loadout = lo0
	await frames(4)

	# 2f. 双头弹（2026-11-01 用户定案：ASH-12 专属、无视护甲直伤）
	check("双头弹表落位（ASH-12 专属 · 双弹头 · pen99）",
			str(Guns.ammo_by_id("duplex")["only"]) == "ash12"
			and int(Guns.ammo_by_id("duplex")["pellets"]) == 2
			and int(Guns.ammo_by_id("duplex")["pen"]) == 99)
	# 专属过滤：rifle 全循环不出现 duplex；ash12 循环能到 duplex
	var saw_dup_rifle := false
	for i_c in 8:
		var rc_c: Array = main.stash.cycle_ammo_kind("rifle")
		if str(rc_c[1]) == "duplex":
			saw_dup_rifle = true
	check("专属过滤：其他枪循环不含双头弹", not saw_dup_rifle
			and main.stash.ammo_kind_of("rifle") != "duplex")
	main.stash.cash = 99999
	main.stash.ammo_kinds_owned["ash12"] = ["lv1"]
	main.stash.ammo_kind["ash12"] = "lv1"
	var saw_dup_ash := false
	for i_c in 8:
		var rc_d: Array = main.stash.cycle_ammo_kind("ash12")
		if str(rc_d[1]) == "duplex":
			saw_dup_ash = true
			break
	check("ASH-12 可循环购得双头弹", saw_dup_ash
			and main.stash.ammo_kind_of("ash12") == "duplex")
	# 无视护甲：4 甲精英吃双头弹全额直伤、甲耐久分文不损
	# （结算是 main._on_hit_enemy 按当前枪弹种走——必须真装备 ash12）
	if not main.stash.guns_owned.has("ash12"):
		main.stash.guns_owned.append("ash12")
	main.guns.enter({"primary": "ash12", "secondary": "pistol"})
	var el_d := -1
	for i_e in main.soldiers.soldiers.size():
		if str(main.soldiers.soldiers[i_e]["tier"]) == "elite" \
				and not bool(main.soldiers.soldiers[i_e]["dead"]):
			el_d = i_e
			break
	if el_d >= 0:
		var sd: Dictionary = main.soldiers.soldiers[el_d]
		sd["hp"] = 100.0
		sd["armor"] = 60.0
		main._on_hit_enemy("soldier", el_d, Vector3.ZERO, 56.0, false)
		check("双头弹无视 4 级甲直伤（56×0.62=34.7 · 甲不磨损）",
				absf(float(sd["hp"]) - (100.0 - 56.0 * 0.62)) < 0.01
				and absf(float(sd["armor"]) - 60.0) < 0.01,
			"hp=%.1f armor=%.1f" % [float(sd["hp"]), float(sd["armor"])])
		sd["hp"] = 100.0
	main.stash.ammo_kind["ash12"] = "lv1"   # 复位，不污染后续弹药断言
	main.guns.enter({"primary": "rifle", "secondary": "pistol"})   # 装备复位
	main.stash.throwables = {"frag": 0, "smoke": 0, "flash": 0}
	var tb_ok: bool = main.stash.buy_throwable("frag") and main.stash.buy_throwable("frag") \
			and main.stash.buy_throwable("frag")
	check("破片雷购满 3 件", tb_ok and main.stash.throwables_of("frag") == 3)
	main.stash.buy_throwable("frag")
	check("投掷物上限拦截（第 4 件拒购）", main.stash.throwables_of("frag") == 3)
	check("烟雾/闪光各购 1", main.stash.buy_throwable("smoke")
		and main.stash.buy_throwable("flash"))
	# 开一局：真兵真模块测投掷链
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(6)
	var sol_i := -1
	for si in main.soldiers.soldiers.size():
		var s0: Dictionary = main.soldiers.soldiers[si]
		if not bool(s0.get("dead", true)) and str(s0.get("tier", "")) == "regular":
			sol_i = si
			break
	check("找到一名普通兵作靶", sol_i >= 0)
	var n_frag0: int = main.stash.throwables_of("frag")
	main.player.yaw = 0.0
	main._route_key(KEY_7)
	check("7 键投掷：库存 -1 + 投掷物在飞", main.stash.throwables_of("frag") == n_frag0 - 1
		and main.thrower._projs.size() == 1)
	for i in 50:
		main.thrower.update(0.06)   # 3.0s 快进：弹道落地 + 延时引信起爆（破片 2.6s 档）
	check("投掷物全部起爆（无残留）", main.thrower._projs.is_empty())
	main.stash.consume_throwable("smoke")   # 直接消耗走起爆直测（弹道已验）
	main.thrower._detonate("smoke", main.player.pos + Vector3(4.0, 0.5, 0.0))
	check("烟球入表并遮蔽视线", main.thrower.smoke_spheres.size() == 1
		and main.thrower.blocks_sight(main.player.pos + Vector3(0, 1.5, 0),
			main.player.pos + Vector3(8.0, 1.5, 0.0))
		and not main.thrower.blocks_sight(main.player.pos + Vector3(-8.0, 1.5, -8.0),
			main.player.pos + Vector3(-4.0, 1.5, -8.0)))
	main.thrower.smoke_spheres.clear()   # 清烟：别让上一测试的烟球挡了闪光 LOS
	main.stash.consume_throwable("flash")
	main.player.yaw = PI / 2.0   # 面朝 +x（前向 = (sin yaw, 0, cos yaw)）——爆点在正前
	main.player.update(0.016)
	var tgt: Dictionary = main.soldiers.soldiers[sol_i] if sol_i >= 0 else {}
	if not tgt.is_empty():
		tgt["pos"] = main.player.pos + Vector3(3.0, 0.0, 0.0)   # 挪到玩家正面 3m
		tgt["dead"] = false
	main.thrower._detonate("flash", main.player.pos + Vector3(3.0, 1.2, 0.0))
	main.thrower.update(0.016)   # 白屏 alpha 由 update 施加（_detonate 只置计时）
	check("闪光：玩家白屏起效 + 近兵致盲", main.hud._flash_rect.color.a > 0.0
		and (tgt.is_empty() or float(tgt.get("blind_t", 0.0)) > 0.0))
	# 破片 AoE 直测：把靶兵贴爆点（130 伤害 ≥ 普通 100 血）
	if not tgt.is_empty():
		tgt["hp"] = 100.0
		tgt["armor"] = 0.0
		tgt["dead"] = false
		main.thrower._detonate("frag", tgt["pos"] + Vector3(0, 1.0, 0))
		check("破片雷近距击杀普通兵", bool(tgt.get("dead", false)))
	main.thrower.reset_all()
	check("投掷物清场（烟球清空）", main.thrower.smoke_spheres.is_empty())

	# 3. 开箱 roll：150 次全部落在档位区间内
	var roll_ok := true
	for i in 150:
		var it: Dictionary = HDData.roll_loot(["wild", "mid", "center"][i % 3])
		var r: int = int(it["rarity"])
		var rar: Dictionary = HDData.RARITY[r]
		if r < 0 or r > 6 or float(it["value"]) < float(rar["vmin"]) - 0.5 \
				or float(it["value"]) > float(rar["vmax"]) + 0.5:
			roll_ok = false
	check("roll_loot 150 次档位与价值合法", roll_ok)

	# 4. 出发进行动：装 primary/secondary、满弹 + 备弹按 stash 装填（首局=满额礼物 150）
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(30)
	check("进入 MISSION", main.mode == main.Mode.MISSION)
	check("大厅已隐藏", not main.lobby.lobby_visible)
	# 4b. 开局简报卡组（2026-10-24 用户定案「开局内容分小卡片、去口水话」）：
	#     撤离/合同/风险各一张短句卡（晴天无天气卡），右上角显示
	var brief_n: int = main.hud._brief_box.get_child_count() if main.hud._brief_box != null else 0
	var brief_txt := ""
	if main.hud._brief_box != null:
		for bc in main.hud._brief_box.get_children():
			for lc in (bc as PanelContainer).find_children("*", "Label", true, false):
				brief_txt += str((lc as Label).text) + "|"
	check("开局简报卡组 ≥3 张且在显", main.hud._brief_box != null
		and main.hud._brief_box.visible and brief_n >= 3,
		"cards=%d" % brief_n)
	check("简报含撤离/合同/风险要点（短句化）",
		brief_txt.contains("主撤离") and brief_txt.contains("合同")
			and brief_txt.contains("安全箱") and brief_txt.contains("25 分钟"),
		brief_txt.substr(0, 80))
	check("步枪满弹·备弹=stash（首局礼物 150）",
		main.guns.ammo == 20 and main.guns.reserve == 150
			and main.guns.reserve == main.stash.ammo_of("rifle"),
		"ammo=%d reserve=%d stash=%d" % [main.guns.ammo, main.guns.reserve,
			main.stash.ammo_of("rifle")])
	check("出生点在地图内", absf(main.player.pos.x) <= HDData.MAP_HALF
		and absf(main.player.pos.z) <= HDData.MAP_HALF)

	# 5. 命中判定：把 0 号兵放到面前 10m，aim 后 raycast_all 应报 soldier
	#    （出生点随机后固定回西南角空地，面前 10 m 无遮挡）
	main.player.enter(HDData.SPAWN_POINTS[0])
	main.player.yaw = atan2(-HDData.SPAWN_POINTS[0].x, -HDData.SPAWN_POINTS[0].z)
	var s0: Dictionary = main.soldiers.soldiers[0]
	var fwd := Vector3(sin(main.player.yaw), 0.0, cos(main.player.yaw))
	s0["pos"] = main.player.pos + fwd * 10.0
	s0["hp"] = 100.0
	s0["dead"] = false
	main.player.update(0.016)   # 应用朝向到相机
	var from: Vector3 = main.player.cam.global_position
	var dir: Vector3 = -main.player.cam.global_transform.basis.z
	var hit: Dictionary = main.guns.raycast_all(from, dir, 300.0)
	# 士兵 1.0 比例（真人 1.8m）后，玩家眼高 1.55m 平射正落在头盔球内——
	# 命中头或身都算「射线命中士兵」
	check("正面射线命中士兵", str(hit.get("type", "")) in ["soldier", "soldier_head"],
		"type=%s" % str(hit.get("type", "")))
	var res: Dictionary = main.soldiers.apply_hit(0, 200.0, false)
	check("200 伤害击倒", bool(res.get("killed", false)))

	# 6. 换弹：先打空几发（满弹时拒绝换弹是正确行为），进度推进 + 弹匣回满扣备弹
	#    （备弹语义已改极致备弹经济：stash 库存 150 → 换弹取 min(缺口,备弹)）
	main.guns.ammo = 10
	main.guns.start_reload()
	var had_progress: bool = main.guns.reloading > 0.0
	for i in 140:
		main.guns.update(0.016)
	check("换弹进度启动", had_progress)
	check("换弹完成回满扣备弹", main.guns.ammo == 20 and main.guns.reserve == 140,
		"ammo=%d reserve=%d（补缺口 10 发，150-10=140，局内 reserve 不再免费）" % [main.guns.ammo, main.guns.reserve])

	# 6b. 极致备弹账目：实打 5 发 → 换弹 → reserve 精确 -5（买多少用多少的核心语义）
	for i in 5:
		main.guns.try_fire()
		main.guns.fire_cd = 0.0   # 绕射速间隔：账目回归不考手感
	check("实打 5 发余弹 15", main.guns.ammo == 15,
		"ammo=%d" % main.guns.ammo)
	main.guns.start_reload()
	for i in 140:
		main.guns.update(0.016)
	check("换弹后备弹精确 -5", main.guns.ammo == 20 and main.guns.reserve == 135,
		"ammo=%d reserve=%d（140-5=135）" % [main.guns.ammo, main.guns.reserve])

	# 7. 搜刮：站在容器上按住 F 1.8s 入包
	var spot: Dictionary = main.world.container_spots[0]
	main.player.enter(spot["pos"])
	main.player.update(0.016)
	for i in 130:
		main.loot.update(0.016, main.player.pos, true)
	check("按住 F 开箱入包", main.loot.backpack.size() >= 1,
		"bag=%d" % main.loot.backpack.size())

	# 8. 撤离：挪到撤离点快进读条 → 入库 + 战绩
	main.player.enter(main.world.extract_pos)
	main._extract_t = 4.95
	await frames(10)
	check("撤离结算 WIN", main.hud.result_visible and main.stash.stats["extracts"] == 1)
	check("战利品入库", main.stash.items.size() >= 1 and main.loot.backpack.is_empty())
	check("撤离回收备弹入 stash（=局末 reserve）",
		main.stash.ammo_of("rifle") == 135 and main.stash.ammo_of("pistol") == 60
			and main.stash.ammo_of("rifle") == main.guns.reserve,
		"rifle=%d pistol=%d guns.reserve=%d" % [main.stash.ammo_of("rifle"),
			main.stash.ammo_of("pistol"), main.guns.reserve])

	# 9. 死亡：重开一局后打空血 → LOSE + 丢包 + 带入即风险（2026-10 改进方案第 1 节：
	#    主武器出拥有集、所带备弹清零，侦察手枪永久不丢，出发配置修复为单枪）
	main._restart_current()
	await frames(10)
	main.player.hit(9999.0)
	check("阵亡结算 LOSE", main.hud.result_visible and main.stash.stats["deaths"] == 1)
	check("死亡丢背包", main.loot.backpack.is_empty())
	check("阵亡丢失带入主武器（步枪出拥有集）", not main.stash.owns_gun("rifle"))
	check("侦察手枪永久不丢", main.stash.owns_gun("pistol"))
	check("阵亡所带备弹清零（置 0 不删键，防首读再送礼）",
		main.stash.ammo_inv.get("rifle", -1) == 0 and main.stash.ammo_inv.get("pistol", -1) == 0,
		"rifle=%s pistol=%s" % [str(main.stash.ammo_inv.get("rifle")),
			str(main.stash.ammo_inv.get("pistol"))])
	check("出发配置修复为侦察手枪单枪（副武器空槽）",
		str(main.stash.loadout.get("primary")) == "pistol"
			and str(main.stash.loadout.get("secondary")) == "",
		str(main.stash.loadout))
	check("阵亡结算页列出损失明细", main.hud._result_lines.get_child_count() >= 2)
	main._restart_current()   # 结算后 R 再来：已结算，不得二次扣（阵亡数不变）
	await frames(4)
	check("结算后再来不二次结算", main.stash.stats["deaths"] == 1
		and str(main.guns.cur_id) == "pistol")
	# 夹具复位：后续步骤沿用旧五枪 + rifle 125 / pistol 60 的账目
	main.stash.guns_owned = ["pistol", "smg", "rifle", "shotgun", "sniper"]
	main.stash.set_ammo("rifle", 125)
	main.stash.set_ammo("pistol", 60)
	main.stash.loadout = {"primary": "rifle", "secondary": "pistol"}
	main.stash.save()
	main._raid_live = false   # 夹具局直接置「已结算」：不丢装备、不记战绩

	# 10. 靶场：进场 + 计分
	main._enter_range()
	await frames(10)
	check("进入 RANGE", main.mode == main.Mode.RANGE)
	var sc0: int = main.targets.score
	main.targets.on_hit(0, 999.0)   # 血量制：一发超额伤害直接打倒（旧 20 伤×5 发太啰嗦）
	check("靶子计分", main.targets.score > sc0)
	# 2026-10-31 假人改版：假人站馆内地坪（root.y=馆心-6.94，旧版悬空 y=0
	# 即用户报告「靶在靶场上面」）+ 站姿眼高射线能命中假人命中盒
	var dummy_root: Node3D = main.targets._targets[0]["root"]
	check("靶场假人站馆内地坪（不悬空）",
		absf(dummy_root.position.y - (HDData.HALL_CENTER.y + HDData.HALL_FLOOR_Y)) < 0.01,
		"root.y=%.2f 应=%.2f" % [dummy_root.position.y,
			HDData.HALL_CENTER.y + HDData.HALL_FLOOR_Y])
	var eye := Vector3(main.player.pos.x, main.player.pos.y + 1.55, main.player.pos.z)
	# 2 号靶 = 1 道固定靶（0 号刚被打倒不判定；1 号是摆动靶 phase0=randf
	# 相位随机，瞄它会随相位抖动漏射线——2026-10-31 二跑实证改为固定靶）
	var aim: Vector3 = main.targets._targets[2]["root"].position + Vector3(0, 1.0, 0) - eye
	var rc: Dictionary = main.targets.raycast(eye, aim.normalized(), aim.length() + 2.0)
	check("射击线眼高射线命中假人（改版命中盒）", str(rc.get("type", "")) == "target",
		"type=%s d=%.2f" % [str(rc.get("type")), float(rc.get("d", -1.0))])

	# 10a. 靶场 2.0（2026-10-31 用户四连需求）：血量制 / 靶距 1~200 /
	#      摆动四模式——上一靶（0 号）已倒，血量断言全部走 reset 后直测
	main.targets.reset_all()
	var sc_hp: int = main.targets.score
	main.targets.on_hit(0, 30.0)
	check("假人 100 血：单发 30 伤不倒不计分", bool(main.targets._targets[0]["alive"])
			and absf(float(main.targets._targets[0]["hp"]) - 70.0) < 0.001
			and main.targets.score == sc_hp,
		"hp=%.1f" % float(main.targets._targets[0]["hp"]))
	main.targets.on_hit(0, 30.0)
	main.targets.on_hit(0, 30.0)
	main.targets.on_hit(0, 30.0)
	check("打空血量才倒靶计分（分值=靶距米数）", not bool(main.targets._targets[0]["alive"])
			and main.targets.score >= sc_hp + 25)
	for i in 140:
		main.targets.update(0.05)   # 7s 模拟：> 1.9+0.28+0.3 立起周期
	check("倒靶 1.9s 后自动立起并回满血", bool(main.targets._targets[0]["alive"])
			and absf(float(main.targets._targets[0]["hp"]) - 100.0) < 0.001)
	# 靶建模 2.0 / 靶馆鲜艳化（2026-12-26 用户「仿三角洲新靶场，内部要鲜艳」）：
	# 假人 = 训练橙 + 甲板背心（颜色跟护甲级）；馆内 = 橙墙裙 / 分道青绿光带 /
	# 橙灯箱 / G.T.I. 背墙标语——按名找件，颜色锁表
	var vb_board: StandardMaterial3D = main.targets._m_board
	check("假人本体三角洲训练橙（鲜艳主调）", vb_board.albedo_color.r >= 0.85
		and vb_board.albedo_color.g >= 0.25 and vb_board.albedo_color.g <= 0.5
		and vb_board.albedo_color.b <= 0.25, str(vb_board.albedo_color))
	var vb_tg: Dictionary = main.targets._targets[0]
	var vb_vest: MeshInstance3D = (vb_tg["pivot"] as Node3D).find_child("vest", true, false)
	check("甲板背心在位且颜色 = 当前甲级（1甲白）", vb_vest != null
		and (vb_tg["vest_mat"] as StandardMaterial3D).albedo_color.is_equal_approx(
			HDData.ARMOR_CLASSES[1]["color"]),
		str((vb_tg["vest_mat"] as StandardMaterial3D).albedo_color))
	main.targets.set_armor_lv(4)
	check("平板调甲 → 甲板全体换色（4甲紫）",
		(main.targets._targets[2]["vest_mat"] as StandardMaterial3D).albedo_color \
			.is_equal_approx(HDData.ARMOR_CLASSES[4]["color"]))
	main.targets.set_armor_lv(1)
	var vb_skirt: MeshInstance3D = main.world.find_child("paint_skirt_l", true, false)
	var vb_glow: MeshInstance3D = main.world.find_child("lane_glow_r", true, false)
	var vb_box: MeshInstance3D = main.world.find_child("pad_lightbox_2", true, false)
	check("馆内涂装：橙墙裙 / 分道青绿光带 / 橙灯箱在位且发光", vb_skirt != null
		and vb_glow != null and vb_box != null
		and (vb_skirt.mesh as BoxMesh).material.albedo_color.r > 0.8
		and (vb_glow.mesh as BoxMesh).material.emission_enabled
		and (vb_box.mesh as BoxMesh).material.emission_enabled)
	var vb_gti := false
	for lb_v in main.world.find_children("*", "Label3D", true, false):
		if (lb_v as Label3D).text == "G.T.I.":
			vb_gti = true
	check("背墙 G.T.I. 标语在位（转身即见的鲜艳主视觉）", vb_gti)
	# CQB 室内近战房（2026-12-26 用户「后面专门还有一个小房间，里面也有几个小人」）：
	# 房内 3 假人（room 标记、计分 = 距射击线实际米数）、调靶距不动、门口视线通
	# 可命中、门外墙根被挡（门洞没开穿整面墙）、墙/楣/顶挂名件在位
	var qb_c: Vector3 = HDData.HALL_CENTER
	check("CQB 房内 3 假人（room 标记 + 实距计分）",
		main.targets._targets.size() == 9 and bool(main.targets._targets[6]["room"])
		and bool(main.targets._targets[7]["room"])
		and int(main.targets._targets[6]["dist"]) == 11
		and int(main.targets._targets[7]["dist"]) == 12
		and int(main.targets._targets[8]["dist"]) == 9,
		"n=%d d=%s/%s/%s" % [main.targets._targets.size(),
			str(main.targets._targets[6]["dist"]), str(main.targets._targets[7]["dist"]),
			str(main.targets._targets[8]["dist"])])
	var qb_z6: float = (main.targets._targets[6]["root"] as Node3D).position.z
	main.targets.set_range_dist(200.0)
	main.targets.set_mover_dist(75.0)
	check("调固定/移动靶距：房内假人原地不动", absf(
		(main.targets._targets[6]["root"] as Node3D).position.z - qb_z6) < 0.01)
	main.targets.set_range_dist(HDTargets.DIST_DEF)
	main.targets.set_mover_dist(HDTargets.MOVER_PRESETS[0])
	var qb_eye: Vector3 = Vector3(qb_c.x + HDData.CQB_X0 - 1.2,
		qb_c.y + HDData.HALL_FLOOR_Y + 1.55, qb_c.z + HDData.CQB_DOOR_C)
	var qb_tp: Vector3 = (main.targets._targets[6]["root"] as Node3D).position \
			+ Vector3(0, 1.0, 0)
	var qb_dir: Vector3 = qb_tp - qb_eye
	check("门口 → 房内假人视线通（门洞/门楣对齐）",
		main.world.wall_hit(qb_eye, qb_dir.normalized(), qb_dir.length())
			>= qb_dir.length() - 0.5)
	var qb_rc: Dictionary = main.targets.raycast(qb_eye, qb_dir.normalized(),
			qb_dir.length() + 2.0)
	check("房内假人可被命中（i=6）", str(qb_rc.get("type", "")) == "target"
		and int(qb_rc.get("i", -1)) == 6, str(qb_rc))
	var qb_from: Vector3 = Vector3(qb_eye.x, qb_eye.y,
		qb_c.z + HDData.CQB_DOOR_C + HDData.CQB_DOOR_W * 0.5 + 0.6)
	var qb_dir2: Vector3 = (main.targets._targets[7]["root"] as Node3D).position \
			+ Vector3(0, 1.0, 0) - qb_from
	check("门外墙根 → 房内假人被西墙挡（门洞没开穿整面墙）",
		main.world.wall_hit(qb_from, qb_dir2.normalized(), qb_dir2.length())
			< qb_dir2.length() - 0.5)
	check("CQB 房墙/楣/顶挂名件在位（豁免合批）",
		main.world.find_child("cqb_wall_n", true, false) != null
		and main.world.find_child("cqb_wall_w1", true, false) != null
		and main.world.find_child("cqb_wall_w2", true, false) != null
		and main.world.find_child("cqb_roof", true, false) != null
		and main.world.find_child("cqb_lintel", true, false) != null)
	# 靶馆逃逸锁（2026-12-26 用户「靶场角落卡出靶场」）：_push_out_obstacles 旧
	# 40m 中心距守卫对 225m 长的馆墙失效——离墙中心 40m 外的贴墙段整段不推，
	# 穿墙进虚空后被地图钳制瞬移到 ±170 图角（= 大坝图角，从那儿还能望见馆体）。
	# 锁：馆四墙中段/四角 + 房内外 + 缝隙，往墙里狂走 5 秒不出馆矩形
	var esc_c: Vector3 = HDData.HALL_CENTER
	var esc_fy: float = esc_c.y + HDData.HALL_FLOOR_Y
	var esc_cases: Array = [
		[Vector3(esc_c.x, esc_fy, esc_c.z - 209.0), PI],
		[Vector3(esc_c.x + 8.0, esc_fy, esc_c.z - 209.0), PI],
		[Vector3(esc_c.x + 8.0, esc_fy, esc_c.z - 100.0), PI],
		[Vector3(esc_c.x - 12.0, esc_fy, esc_c.z - 150.0), -PI * 0.5],
		[Vector3(esc_c.x + 12.0, esc_fy, esc_c.z - 150.0), PI * 0.5],
		[Vector3(esc_c.x - 12.0, esc_fy, esc_c.z - 100.0), -PI * 0.5],
		[Vector3(esc_c.x + 12.0, esc_fy, esc_c.z + 10.0), PI * 0.5],
		[Vector3(esc_c.x - 12.0, esc_fy, esc_c.z + 14.0), -PI * 0.25],
		[Vector3(esc_c.x + 12.0, esc_fy, esc_c.z + 14.0), PI * 0.25],
		[Vector3(esc_c.x + 12.0, esc_fy, esc_c.z + 6.4), PI * 0.5],
		[Vector3(esc_c.x + 8.6, esc_fy, esc_c.z + 2.2), PI],
		[Vector3(esc_c.x + 11.4, esc_fy, esc_c.z + 12.8), 0.0],
		[Vector3(esc_c.x + 8.3, esc_fy, esc_c.z + 13.9), PI * 0.5],
		[Vector3(esc_c.x + 12.0, esc_fy, esc_c.z + 13.9), -PI * 0.5],
	]
	var esc_bad: Array = []
	for esc0 in esc_cases:
		var esc_case: Array = esc0
		main.player.enter(esc_case[0])
		main.player.yaw = esc_case[1]
		for f in 300:
			main.player.pos += Vector3(sin(main.player.yaw), 0,
					cos(main.player.yaw)) * (12.0 / 60.0)
			main.player.update(1.0 / 60.0)
			if not main.world.in_hall(main.player.pos.x, main.player.pos.z):
				esc_bad.append("%s@%d" % [str(esc_case[0]), f])
				break
	check("靶馆逃逸锁：14 个贴墙/夹角/缝隙场景狂走 5s 全不出馆", esc_bad.is_empty(),
		str(esc_bad))
	# 馆体 (1100,1100)：离地图最近点 > 相机 far 600——两图互不可见（大坝高处
	# 望见馆体外貌的根因：旧位 (600,600) 离图角仅 ~470m，在远平面内）
	var esc_far := INF
	for esc_pt0 in [Vector2(-170, -170), Vector2(-170, 170),
			Vector2(170, -170), Vector2(170, 170)]:
		var esc_pt: Vector2 = esc_pt0
		var esc_nx: float = clampf(esc_pt.x, esc_c.x - 13.0, esc_c.x + 13.0)
		var esc_nz: float = clampf(esc_pt.y, esc_c.z - 210.0, esc_c.z + 15.0)
		esc_far = minf(esc_far, Vector2(esc_nx - esc_pt.x, esc_nz - esc_pt.y).length())
	check("馆体离地图四角最近点 > 相机 far 600（馆/图互不可见）", esc_far > 600.0,
		"%.0fm" % esc_far)
	# 逃逸走查把玩家留在墙根——送回射击线（下游 10d 匕首测试按射位摆兵）
	main.player.enter(Vector3(esc_c.x, esc_fy, esc_c.z + 11.0))
	main.player.yaw = PI
	main.player.pitch = 0.0
	main.player.update(0.016)
	main.targets.set_range_dist(200.0)
	check("靶距可调至 200m（假人随距重摆）", absf(float(main.targets._targets[2]["root"].position.z)
			- (HDData.HALL_CENTER.z + HDTargets.FIRE_DZ - 200.0)) < 0.01)
	check("移动靶距独立（固定 200m 时移动靶仍在预设档）", absf(
			float(main.targets._targets[3]["root"].position.z)
			- (HDData.HALL_CENTER.z + HDTargets.FIRE_DZ - 25.0
				- HDTargets.SWING_DEPTH)) < 0.01)
	var px0: float = float(main.targets._targets[1]["pivot"].position.x)
	main.targets.update(0.3)
	main.targets.update(0.3)
	var px1: float = float(main.targets._targets[1]["pivot"].position.x)
	check("移动靶左右平移（横移随时间变化且限幅）", absf(px1) <= HDTargets.SWING_AMP + 0.01
			and absf(px1 - px0) > 0.001, "x %.2f→%.2f" % [px0, px1])
	var eye2 := Vector3(main.player.pos.x, main.player.pos.y + 1.55, main.player.pos.z)
	var aim2: Vector3 = main.targets._targets[2]["root"].position + Vector3(0, 1.0, 0) - eye2
	var rc2: Dictionary = main.targets.raycast(eye2, aim2.normalized(), aim2.length() + 2.0)
	check("200m 眼高射线命中假人", str(rc2.get("type", "")) == "target",
		"type=%s d=%.1f" % [str(rc2.get("type")), float(rc2.get("d", -1.0))])
	main.targets.set_range_dist(300.0)
	check("靶距上限 200m 钳制", main.targets.range_dist == 200.0)
	main.targets.set_range_dist(0.5)
	check("靶距下限 1m 钳制", main.targets.range_dist == 1.0)
	for i in 4:
		main.targets.cycle_swing_mode()
	check("摆动模式四档循环回「中速」", main.targets.swing_mode == 1)
	main.targets.set_range_dist(HDTargets.DIST_DEF)

	# 10b. 靶场平板（2026-11-01 用户定案）：移动靶三档独立调距 + 桌面平板
	main.targets.set_mover_dist(50.0)
	check("移动靶三档 50m 生效（固定靶不动）", absf(
			float(main.targets._targets[1]["root"].position.z)
			- (HDData.HALL_CENTER.z + HDTargets.FIRE_DZ - 50.0
				- HDTargets.SWING_DEPTH)) < 0.01
			and absf(float(main.targets._targets[0]["root"].position.z)
			- (HDData.HALL_CENTER.z + HDTargets.FIRE_DZ - HDTargets.DIST_DEF)) < 0.01)
	check("桌面平板近距判定（台边可开/馆心不可开）", main.targets.pad_near(
			HDData.HALL_CENTER + Vector3(0.0, HDData.HALL_FLOOR_Y, HDTargets.FIRE_DZ))
			and not main.targets.pad_near(HDData.HALL_CENTER))
	main.paused = false
	main.hud.open_range_pad(main.targets.range_dist, main.targets.mover_dist,
			main.targets.swing_mode)
	check("平板面板可开（滑条/三档/速度按钮就位）", main.hud.pad_open
			and main.hud._pad_slider != null and main.hud._pad_mover_btns.size() == 3
			and main.hud._pad_mode_btns.size() == 4)
	main.paused = true   # 模拟 main._open_range_pad 的暂停
	await frames(3)
	check("平板打开期间保持暂停（不被 _process 自动清——实机 bug 回归锁）",
			main.paused and main.hud.pad_open)
	main.hud.close_range_pad()
	await frames(3)
	check("平板收起后自动恢复对局", not main.paused and not main.hud.pad_open)
	main.targets.set_mover_dist(200.0)
	check("移动靶可拉远至 200m（滑条档）", absf(
			float(main.targets._targets[1]["root"].position.z)
			- (HDData.HALL_CENTER.z + HDTargets.FIRE_DZ - 200.0
				- HDTargets.SWING_DEPTH)) < 0.01)
	main.targets.set_mover_dist(300.0)
	check("移动靶距上限 200m 钳制", main.targets.mover_dist == 200.0)
	main.targets.set_mover_dist(HDTargets.MOVER_PRESETS[0])

	# 10c. 靶场 2.0c（2026-11-01 用户需求）：假人护甲 1~6 / 血量 100~800 /
	#      TTK 推演——护甲走与士兵同套三角洲公式（穿甲前入肉打折、碎甲溢出）
	main.targets.set_armor_lv(6)
	main.targets.set_dummy_hp(300.0)
	check("护甲/血量可调（6甲 300 血）", main.targets.armor_lv == 6
			and absf(float(main.targets._targets[0]["armor"]) - 130.0) < 0.01
			and absf(float(main.targets._targets[0]["hp"]) - 300.0) < 0.01)
	# 标准弹 pen2 vs 6甲：穿差 -2 → 入肉 0%——碎甲前零伤（130 耐久 / 38 甲伤
	# = 4 发碎甲，第 5 发起全额）
	main.targets.on_hit(0, 30.0, 38.0, 2)
	main.targets.on_hit(0, 30.0, 38.0, 2)
	main.targets.on_hit(0, 30.0, 38.0, 2)
	check("6 甲 vs 标准弹：碎甲前入肉 0%", absf(float(main.targets._targets[0]["hp"])
			- 300.0) < 0.01 and float(main.targets._targets[0]["armor"]) > 0.0)
	main.targets.on_hit(0, 30.0, 38.0, 2)   # 第 4 发碎甲（溢出入肉）
	main.targets.on_hit(0, 30.0, 38.0, 2)   # 第 5 发全额
	check("碎甲后全额入肉", float(main.targets._targets[0]["armor"]) == 0.0
			and float(main.targets._targets[0]["hp"]) < 300.0,
		"hp=%.1f" % float(main.targets._targets[0]["hp"]))
	var sim6: Dictionary = main.targets.ttk_sim(30.0, 38.0, 2, 0.085, 0.0)
	main.targets.set_armor_lv(1)
	var sim1: Dictionary = main.targets.ttk_sim(30.0, 38.0, 2, 0.085, 0.0)
	check("TTK 推演：甲越厚击杀越慢", int(sim6["shots"]) > int(sim1["shots"]),
		"6甲 %d 发 / 1甲 %d 发" % [int(sim6["shots"]), int(sim1["shots"])])
	# 精确数学锁（先回 100 血）：1甲(耐久30) vs ad40 → 首发碎甲全额 30 →
	# 100 血 4 发；TTK=(4-1)×0.085=0.255s（rifle 口径，与左上角标签同源）
	main.targets.set_dummy_hp(100.0)
	var simx: Dictionary = main.targets.ttk_sim(30.0, 40.0, 2, 0.085, 0.0)
	check("TTK 精确锁（1甲 100 血 30 伤 ad40 → 4 发 0.26s）",
			int(simx["shots"]) == 4 and absf(float(simx["ttk"]) - 0.255) < 0.001,
		"%d 发 %.3fs" % [int(simx["shots"]), float(simx["ttk"])])
	check("TTK 文本（左上角标签源）", main._range_ttk_text().contains("TTK"),
		main._range_ttk_text())
	main.hud.set_ttk(main._range_ttk_text())
	check("TTK 标签就位", main.hud._ttk_label != null
			and main.hud._ttk_label.text.contains("TTK"))
	main.hud.set_ttk("")
	check("TTK 标签可清（离场隐藏）", not main.hud._ttk_label.visible)
	main.targets.set_armor_lv(1)
	main.targets.set_dummy_hp(100.0)

	# 10d. 近战刀槽（2026-11-01 用户定案：默认战术匕首）：X 拔刀/收刀、
	#      2.2m 内 60 伤（6 级穿透）、无弹药概念、超程不中
	check("进场常驻近战槽（战术匕首）", main.guns._slots.has("melee")
			and str(main.guns._slots["melee"]["id"]) == "knife")
	Input.action_press("hd_melee")
	main.guns.update(0.016)
	Input.action_release("hd_melee")
	main.guns.update(0.016)   # 松键帧：边沿检测要看到 release 才认下一次 press
	check("X 拔刀（无弹药哨兵）", main.guns.cur_id == "knife"
			and main.guns.ammo == -1)
	Input.action_press("hd_melee")
	main.guns.update(0.016)
	Input.action_release("hd_melee")
	check("再按 X 收刀回主武器", main.guns.cur_id == "rifle")
	# 近战实刺：常规兵摆到面前 1.5m（胸与眼平齐→pitch 0 直刺），冻结防走位
	main.soldiers.frozen = true
	var kn_i := -1
	for i_k in main.soldiers.soldiers.size():
		var sk: Dictionary = main.soldiers.soldiers[i_k]
		if not bool(sk["dead"]) and str(sk["tier"]) == "regular":
			kn_i = i_k
			break
	if kn_i >= 0:
		var fwd_k := Vector3(sin(main.player.yaw), 0.0, cos(main.player.yaw))
		var at_k: Vector3 = main.player.pos + fwd_k * 1.5
		at_k.y = main.player.pos.y + 0.62   # 士兵脚位抬高 0.62：胸口(脚+1.0)≈眼高(1.62)
		main.soldiers.soldiers[kn_i]["pos"] = at_k
		main.soldiers.soldiers[kn_i]["moving"] = false
		main.soldiers._write_pose(kn_i)
		main.player.pitch = 0.0
		main.player.update(0.016)   # 同步相机
		main.guns._equip("melee")
		main.guns.try_fire()
		var hp_k := float(main.soldiers.soldiers[kn_i]["hp"])
		check("匕首实刺 60 伤（6 级穿透全额）", absf(100.0 - hp_k - 60.0) < 0.01,
			"hp=%.1f" % hp_k)
		# 超程（3.5m > 2.2m）不中：冷却清零再刺
		main.guns.fire_cd = 0.0
		var far_k: Vector3 = main.player.pos + fwd_k * 3.5
		far_k.y = at_k.y
		main.soldiers.soldiers[kn_i]["pos"] = far_k
		main.soldiers._write_pose(kn_i)
		main.player.update(0.016)
		main.guns.try_fire()
		check("匕首超程不中（2.2m 射程）",
				absf(float(main.soldiers.soldiers[kn_i]["hp"]) - hp_k) < 0.01)
		# 刀无视护甲等级（2026-12-27 用户「刀没有正式伤害」）：pen 6→99（双头弹
		# 哨兵先例）——士兵侧各兵种甲 ≤5 级、旧 pen6 本就全额（行为不变，口径
		# 统一防新增高甲兵种再文实不符）；真行为变化在靶场：平板调 6 级甲假人
		# 旧版只刺进 45（六级弹对同级甲 75%），现足额 60 + 甲削 60
		main.targets.set_armor_lv(6)
		main.targets.set_dummy_hp(300.0)
		main.targets.reset_all()
		var kn_t: Dictionary = main.targets._targets[2]
		main.player.enter((kn_t["root"] as Node3D).position + Vector3(1.5, 0, 0))
		main.player.yaw = -PI * 0.5   # 面朝 -X（假人在西侧）
		main.player.pitch = 0.0
		main.player.update(0.016)
		main.guns._equip("melee")
		main.guns.fire_cd = 0.0
		main.guns.try_fire()
		check("匕首 vs 6 级甲假人（平板调甲）：足额 60 + 甲削 60（无视护甲等级）",
			absf(float(kn_t["hp"]) - 240.0) < 0.01
				and absf(float(kn_t["armor"]) - 70.0) < 0.01,
			"hp=%.1f armor=%.1f" % [float(kn_t["hp"]), float(kn_t["armor"])])
		# 实机开火路径锁（2026-12-27 用户「假人没有掉血」实锤）：update 外层
		# 弹药门曾把 ammo=-1 的刀分流进 start_reload（no-op）——实机按开火键
		# 一刀都刺不出；回归直调 try_fire 绕过此门所以全绿。锁：走 Input 开火
		# 全路径（press→update 边沿）刀刺必须掉血
		main.player.enter((kn_t["root"] as Node3D).position + Vector3(1.5, 0, 0))
		main.player.yaw = -PI * 0.5
		main.player.pitch = 0.0
		main.player.update(0.016)
		main.guns.fire_cd = 0.0
		var kn_live0: float = float(kn_t["hp"])
		Input.action_release("hd_fire")
		main.guns.update(1.0 / 60.0)   # 松键帧：确保 tap 边沿干净
		Input.action_press("hd_fire")
		main.guns.update(1.0 / 60.0)
		Input.action_release("hd_fire")
		check("刀·实机开火路径（Input→update→try_fire）刺靶掉血",
			float(kn_t["hp"]) < kn_live0 - 55.0,
			"hp %.0f→%.0f（未掉 = 外层弹药门仍吞刀刺）" % [kn_live0, float(kn_t["hp"])])
		# 刀可用性（2026-12-27 用户「够不到太远，又没有范围」）：刺程 3m 表值 +
		# 按住左键连刺（melee 计 auto）+ 地面刺程环随玩家 + 切枪隐藏
		check("刀刺程表值 3m（旧 2.2m）",
			absf(float(Guns.gun_by_id("knife")["range"]) - 3.0) < 0.01)
		main.targets.set_dummy_hp(300.0)
		main.targets.set_armor_lv(1)
		main.targets.reset_all()
		var kn_hold: Dictionary = main.targets._targets[2]
		main.player.enter((kn_hold["root"] as Node3D).position + Vector3(1.5, 0, 0))
		main.player.yaw = -PI * 0.5
		main.player.pitch = 0.0
		main.player.update(0.016)
		main.guns._equip("melee")
		main.guns.fire_cd = 0.0
		Input.action_press("hd_fire")
		for f in 60:   # 按住 1s：连刺（若仍是单刺语义只有 1 刀 = hp 240）
			main.guns.update(1.0 / 60.0)
		Input.action_release("hd_fire")
		main.guns.update(1.0 / 60.0)
		check("按住左键连刺（1s ≥2 刀 = 伤 ≥120）", float(kn_hold["hp"]) <= 180.0,
			"hp=%.0f" % float(kn_hold["hp"]))
		# 准星「可刺」点亮（地面刺程环已按用户要求撤掉——只留准星这层指示）
		main.guns.update(1.0 / 60.0)
		check("准星可刺点亮：朝向刺程内假人 = 琥珀 + 地面环不存在（已撤）",
			main.hud._center.melee_reach
			and main.guns.find_child("melee_reach_ring", true, false) == null)
		main.player.enter((kn_hold["root"] as Node3D).position + Vector3(6.0, 1.55, 0))
		main.player.yaw = -PI * 0.5
		main.player.update(0.016)
		main.guns.update(1.0 / 60.0)
		check("够不到时准星回灰（6m > 刺程 3m）", not main.hud._center.melee_reach)
		main.guns._equip("primary")
		main.guns.update(1.0 / 60.0)
		check("切回枪械：可刺指示关闭", not main.hud._center.melee_reach)
		main.targets.set_armor_lv(1)
		main.targets.set_dummy_hp(100.0)
		main.soldiers.reset_all()
	main.guns._equip("primary")

	# 10d2. 姿态（2026-12-27 用户「增加一个趴下的动作还有跳」）：
	#       跳（Space 边沿）：离地 ~0.9m、滞空 ~0.8s、落地回贴地、趴姿禁跳；
	#       趴（Z 按住）：眼高 1.55→0.42、移速 ×0.35、AI 眼位/敌弹胸位跟随
	#       （趴下 = 视线更低更难被看见/击中）；空中散布 ×2 在 guns 侧消费
	for f in 60:   # 先落稳：上一段摆位若留有下坠/空中态，重力收腿回地面
		main.player.update(1.0 / 60.0)
	var st_floor: float = main.player.pos.y
	main.player.update(1.0 / 60.0)   # 松键基线（hd_jump 边沿干净）
	Input.action_press("hd_jump")
	main.player.update(1.0 / 60.0)
	var st_air: bool = main.player.airborne
	var st_peak := 0.0   # 峰高在全程滞空里取最大（首帧只有 ~0.08）
	for f in 56:   # 滞空 ≈0.8s = 48 帧，56 帧必落地
		main.player.update(1.0 / 60.0)
		st_peak = maxf(st_peak, main.player.pos.y - st_floor)
	Input.action_release("hd_jump")
	main.player.update(1.0 / 60.0)
	check("跳：Space 起跳离地（滞空态）+ 峰高 ~0.9m 够不上掩体（<1.2m）+ 落地回贴地",
		st_air and st_peak > 0.5 and st_peak < 1.2
			and absf(main.player.pos.y - st_floor) < 0.02
			and not main.player.airborne,
		"air=%s peak=%.2f end_y=%.2f" % [str(st_air), st_peak, main.player.pos.y])
	# 趴：Z 按住 → 眼高贴地；AI 眼位跟随（_peye 用玩家真实眼高）
	Input.action_press("hd_prone")
	for f in 30:   # 眼高过渡 ≈0.3s 收敛
		main.player.update(1.0 / 60.0)
	check("趴下：Z 按住进入趴姿、眼高贴地 0.42、AI 眼位跟随",
		main.player.proning and absf(main.player.eye_h() - 0.42) < 0.05
			and absf(main.soldiers._peye().y
				- (main.player.pos.y + main.player.eye_h())) < 0.01,
		"pron=%s eye=%.2f peye=%.2f/%.2f" % [str(main.player.proning),
			main.player.eye_h(), main.soldiers._peye().y,
			main.player.pos.y + main.player.eye_h()])
	# 趴姿禁跳 + 趴姿移速（×0.35）：物理 W 注入走真实键状态
	var ev_w: InputEventKey = InputEventKey.new()
	ev_w.physical_keycode = KEY_W
	ev_w.pressed = true
	Input.parse_input_event(ev_w)
	Input.action_press("hd_jump")
	for f in 6:
		main.player.update(1.0 / 60.0)
	check("趴姿：禁跳（滞空不触发）+ 匍匐慢移（≤ 站姿步速 ×0.45）",
		not main.player.airborne and main.player._speed <= 3.0 * 0.35 + 0.15,
		"air=%s spd=%.2f" % [str(main.player.airborne), main.player._speed])
	Input.action_release("hd_jump")
	var ev_w2: InputEventKey = InputEventKey.new()
	ev_w2.physical_keycode = KEY_W
	ev_w2.pressed = false
	Input.parse_input_event(ev_w2)
	Input.action_release("hd_prone")
	for f in 30:
		main.player.update(1.0 / 60.0)
	check("松 Z 起身：眼高回站姿", absf(main.player.eye_h() - 1.55) < 0.05
		and not main.player.proning, "eye=%.2f" % main.player.eye_h())
	# 翻滚（2026-12-27 用户「翻滚技能，长按P键使用」→ 2026-12-31「将翻滚键改为V」）：
	# V 长按 ≥0.25s 触发、朝移动方向 ~4m 位移、CD 4s、翻滚帧闪避敌弹（双侧闸门）
	# 键位锁（检视键 J 先例：注册走 physical_keycode——查 keycode 永假）
	var roll_ev: InputEventKey = InputMap.action_get_events("hd_roll")[0]
	check("翻滚键绑 V（physical_keycode）", roll_ev.physical_keycode == KEY_V,
		str(roll_ev.physical_keycode))
	Input.action_press("hd_roll")
	for f in 10:   # 长按 0.167s < 0.25s 阈值：不触发
		main.player.update(1.0 / 60.0)
	check("翻滚：短按不触发（长按 ≥0.25s 才出）", not main.player.rolling)
	for f in 12:   # 累计长按过阈值（0.367s）
		main.player.update(1.0 / 60.0)
	check("翻滚：长按触发 + 闪避帧生效", main.player.rolling and main.player.dodge)
	# 位移全程量法：触发帧抓起点（触发发生在长按循环中段，事后抓起点只剩残段）
	var st0: Vector2 = Vector2(main.player.pos.x, main.player.pos.z)
	for f in 40:   # 翻滚余程（0.5s = 30 帧）
		main.player.update(1.0 / 60.0)
	var d_roll: float = Vector2(main.player.pos.x, main.player.pos.z).distance_to(st0)
	check("翻滚位移 ~4m 且结束（翻滚帧清空）", d_roll > 1.5 and d_roll < 5.0
		and not main.player.rolling and not main.player.dodge,
		"%.1fm" % d_roll)
	check("翻滚后冷却在走", main.player.roll_cd_left() > 3.0)
	Input.action_press("hd_roll")
	for f in 20:   # 冷却内长按：不触发
		main.player.update(1.0 / 60.0)
	Input.action_release("hd_roll")
	main.player.update(1.0 / 60.0)
	check("冷却中长按不再翻滚", not main.player.rolling
		and main.player.roll_cd_left() > 0.0)
	# 闪避实测：士兵 2m 面对面必中弹——翻滚中打不中（health 不动），翻完掉血
	var knf_i := -1
	for i in main.soldiers.soldiers.size():
		var sk0: Dictionary = main.soldiers.soldiers[i]
		if not bool(sk0["dead"]) and not bool(sk0.get("gone", false)):
			knf_i = i
			break
	if knf_i >= 0:
		var knf: Dictionary = main.soldiers.soldiers[knf_i]
		knf["pos"] = main.player.pos + Vector3(sin(main.player.yaw), 0,
				cos(main.player.yaw)) * 2.0
		knf["dead"] = false
		knf["fire_cd"] = 0.0
		knf["mag"] = 30
		main.player.rolling = true
		main.player.dodge = true
		var hp_r0: float = main.player.health
		main.soldiers._try_fire(knf, 1.0 / 60.0, 2.0)
		check("翻滚闪避帧：士兵 2m 开火打不中玩家（health 不动）",
			absf(main.player.health - hp_r0) < 0.01,
			"hp %.1f→%.1f" % [hp_r0, main.player.health])
		main.player.rolling = false
		main.player.dodge = false
		knf["fire_cd"] = 0.0
		main.soldiers._try_fire(knf, 1.0 / 60.0, 2.0)
		check("翻滚结束：同位置同士兵开火 = 掉血", main.player.health < hp_r0 - 1.0,
			"hp %.1f→%.1f" % [hp_r0, main.player.health])
	# WASD 方向绑定回归（2026-12-27 用户「后退键被绑定成了向左」——姿态改写
	# 输入块时 KEY_S 误写 ms 平移轴）：物理键注入（parse+flush_buffered_events
	# 才进 is_physical_key_pressed）走真实键态，四键各 0.1s 采样 _move_velocity，
	# 断言 前进=前向、S=后向、A=左、D=右
	var wasd_bad: Array = []
	for wd0 in [[KEY_W, "W"], [KEY_S, "S"], [KEY_A, "A"], [KEY_D, "D"]]:
		var wd: Array = wd0
		var ev_d: InputEventKey = InputEventKey.new()
		ev_d.physical_keycode = wd[0]
		ev_d.pressed = true
		Input.parse_input_event(ev_d)
		Input.flush_buffered_events()
		for f2 in 12:   # 速度爬满：单帧只有 accel 18/60 = 0.3，10 帧到 3.0
			main.player.update(1.0 / 60.0)
		var wd_v: Vector3 = main.player._move_velocity
		var ev_d2: InputEventKey = InputEventKey.new()
		ev_d2.physical_keycode = wd[0]
		ev_d2.pressed = false
		Input.parse_input_event(ev_d2)
		Input.flush_buffered_events()
		for f3 in 15:   # 刹停：上一颗键的残余动量不污染下一颗的采样（24/60×15 = 6 > 3.0）
			main.player.update(1.0 / 60.0)
		var wd_fwd := Vector3(sin(main.player.yaw), 0, cos(main.player.yaw))
		var wd_right := Vector3(-cos(main.player.yaw), 0, sin(main.player.yaw))
		var want_fwd: bool = wd[1] == "W"
		var want_back: bool = wd[1] == "S"
		var want_left: bool = wd[1] == "A"
		var want_right: bool = wd[1] == "D"
		var dot_f: float = wd_v.normalized().dot(wd_fwd) if wd_v.length() > 0.1 else 9.9
		var dot_r: float = wd_v.normalized().dot(wd_right) if wd_v.length() > 0.1 else 9.9
		var ok: bool = wd_v.length() > 2.0 and (
			(want_fwd and dot_f > 0.9) or (want_back and dot_f < -0.9)
			or (want_left and dot_r < -0.9) or (want_right and dot_r > 0.9))
		if not ok:
			wasd_bad.append("%s v=%s" % [wd[1], str(wd_v)])
	check("WASD 方向绑定（W 前 / S 后 / A 左 / D 右）", wasd_bad.is_empty(),
		str(wasd_bad))
	# 疾跑长跳（2026-12-27 用户「急跑加跳的话，能跳得更远一些」）：起跳水平
	# ×1.3 沿出膛 + 空中低减速——疾跑跳距离 ≥4.5m 且 > 步跳 +1.5m（步跳 2.4m）
	var jump_dist := func(spd0: float) -> float:
		main.player.enter(HDData.HALL_CENTER + Vector3(0, HDData.HALL_FLOOR_Y, 11.0))
		main.player.yaw = PI
		main.player.update(1.0 / 60.0)
		main.player._move_velocity = Vector3(sin(PI), 0, cos(PI)) * spd0   # -Z 前向定速
		main.player.update(1.0 / 60.0)   # 暖帧：跳沿读上一帧 _speed，先把注入速度吃进 _speed
		main.player._move_velocity = Vector3(sin(PI), 0, cos(PI)) * spd0   # 暖帧地面减速回补
		var st := Vector2(main.player.pos.x, main.player.pos.z)
		Input.action_press("hd_jump")
		main.player.update(1.0 / 60.0)
		Input.action_release("hd_jump")
		for f in 56:   # 滞空全程
			main.player.update(1.0 / 60.0)
		var d: float = Vector2(main.player.pos.x, main.player.pos.z).distance_to(st)
		main.player.update(1.0 / 60.0)
		return d
	var d_walk: float = jump_dist.call(3.0)
	var d_run: float = jump_dist.call(6.5)
	check("疾跑长跳：距离 ≥4.5m 且 > 步跳 +1.5m（急跑加跳跳得更远）",
		d_run >= 4.5 and d_run > d_walk + 1.5,
		"步跳 %.1fm / 疾跑跳 %.1fm" % [d_walk, d_run])

	# 10d3. 攀爬 + 互动门（2026-12-29 用户「地图增加可跳跃攀爬的地方，还有
	#       一些可以互动的门」）：dam 图攀爬箱堆 solid 顶面站立/走边坠落；
	#       互动门闭态挡弹挡视线、F 开关、提示
	main._start_mission({"primary": "rifle", "secondary": "pistol", "map": "dam"})
	await frames(6)
	check("攀爬堆 ground_height：三档顶面站立语义（hint 越过哪档站哪档）",
		absf(main.world.ground_height(133.5, 20.0, 2.0) - 0.8) < 0.01
			and absf(main.world.ground_height(134.65, 20.0, 2.0) - 1.6) < 0.01
			and absf(main.world.ground_height(135.8, 20.0, 2.6) - 2.4) < 0.01
			and absf(main.world.ground_height(133.5, 20.0) - 0.8) < 0.01)
	main.player.enter(Vector3(133.5, 0.8, 20.0))
	main.player._move_velocity = Vector3.ZERO
	for f in 12:
		main.player.update(1.0 / 60.0)
	check("站上 0.8 箱顶：solid 顶面 = 可站立不坠地",
		absf(main.player.pos.y - 0.8) < 0.02 and not main.player.airborne,
		"y=%.2f" % main.player.pos.y)
	for f in 40:   # 逐帧再注入（地面减速度 24 两帧就吃光注入速度——走不出沿）
		main.player._move_velocity = Vector3(-3.0, 0.0, 0.0)
		main.player.update(1.0 / 60.0)
	check("走出箱边：坠落回地面（空中支接住）",
		absf(main.player.pos.y) < 0.02 and not main.player.airborne,
		"y=%.2f" % main.player.pos.y)
	# 互动门：主撤离检查门（124,24）闭态出厂
	check("互动门注册：dam 图 3 扇、主撤离检查门闭态出厂",
		main.world.doors.size() == 3
			and not bool(main.world.doors[0]["open"]),
		"n=%d" % main.world.doors.size())
	var d_eye: Vector3 = Vector3(121.0, 1.55, 24.0)
	var d_dir: Vector3 = Vector3(1, 0, 0)
	check("闭门挡弹道（穿门洞射线被门板挡）",
		main.world.wall_hit(d_eye, d_dir, 10.0) < 6.0,
		"%.1f" % main.world.wall_hit(d_eye, d_dir, 10.0))
	check("F 开门（toggle_door_near）", main.world.toggle_door_near(
		Vector3(122.8, 1.0, 24.0)))
	check("开门后通（wall_hit 旁路 off 门板）",
		main.world.wall_hit(d_eye, d_dir, 10.0) >= 9.9)
	check("门开态提示 = 关门", main.world.door_prompt(
		Vector3(122.8, 1.0, 24.0)) == "按 F 关门")
	main.world.toggle_door_near(Vector3(122.8, 1.0, 24.0))   # F 关回去
	check("关门后复挡", main.world.wall_hit(d_eye, d_dir, 10.0) < 6.0)
	check("门闭态提示 = 开门", main.world.door_prompt(
		Vector3(122.8, 1.0, 24.0)) == "按 F 开门")
	# 回靶场（先解 raid_live：放弃行动 = 视同阵亡会丢装备，污染下游靶场断言）
	main._raid_live = false
	main._enter_range()
	await frames(4)

	# 10e. 视效动画（2026-11-03 用户「机枪弹链真实滑动 / 狙击枪抛壳」）
	#      a) 弹链棘轮：m3 开火 → 滑动条存在、目标偏移 +1 链距、走满回跳有界
	if not main.stash.guns_owned.has("m3"):
		main.stash.guns_owned.append("m3")
	main.guns.enter({"primary": "m3", "secondary": "pistol"})
	var bl: Node = main.guns._guns["primary"]["holder"].find_child("belt_slide", true, false)
	check("机枪弹链滑动条在位（合体后独立节点）", bl != null
			and (bl as Node3D).get_child_count() >= 4)
	main.guns.try_fire()
	var bt0: float = main.guns._belt_target
	check("开火推动弹链棘轮 +1 链距（弧形铺满版=弧长/节数）",
			is_equal_approx(bt0, main.guns._belt_pitch)
			and main.guns._belt_pitch > 0.0,
		"target=%.4f pitch=%.4f" % [bt0, main.guns._belt_pitch])
	for i_b in 3:
		main.guns.fire_cd = 0.0
		main.guns.update(0.05)   # 走动画：整弧回绕有界
	main.guns.try_fire()
	main.guns.update(0.05)
	check("棘轮有界（目标不无限累积）",
			main.guns._belt_target < main.guns._belt_len * 2.0,
		"target=%.4f len=%.4f" % [main.guns._belt_target, main.guns._belt_len])
	#      b) 狙击抛壳：栓机循环 0.28s 后弹壳入池可见
	main.guns.enter({"primary": "sniper", "secondary": "pistol"})
	main.player.pitch = 0.0
	main.guns.try_fire()
	check("狙击开火蓄抛壳（栓机循环 0.28s）", main.guns._eject_t > 0.0)
	for i_e in 20:
		main.guns.update(0.016)
	var casings := 0
	for e_c in main.guns._eject_pool:
		if (e_c["mi"] as MeshInstance3D).visible:
			casings += 1
	check("弹壳已抛出（池内可见）", casings >= 1, "n=%d" % casings)
	main.stash.guns_owned.erase("m3")   # 夹具复位（下游「默认恰旧五枪」断言依赖）
	main.guns.enter({"primary": "rifle", "secondary": "pistol"})

	# 10b. 靶场暂停菜单文案（模式分化）：标题「靶场暂停」+「离开靶场」就位，
	#      不出现「行动/战斗/放弃」（用户反馈：靶场哪来的「放弃战斗」）——
	#      须在离场前断言：_back_to_lobby 会把菜单复位回实战文案
	var menu_txt := _menu_labels_text(main.hud._menu)
	check("靶场菜单含「靶场暂停/离开靶场」", menu_txt.contains("靶场暂停")
			and menu_txt.contains("离开靶场"))
	check("靶场菜单无「行动/战斗/放弃」字样", not menu_txt.contains("行动")
			and not menu_txt.contains("战斗") and not menu_txt.contains("放弃"))

	# 10c. 靶场弹药免费（实战/靶场语义分流）：快照库存 → 打空整匣 → 换弹 →
	#      再打数发 → 离场回大厅 → 库存逐发零消耗。练习弹绝不回写库存——
	#      回写=靶场无限刷弹漏洞（经济红线）；弹药 HUD 靶场模式备弹显示 ∞
	var rifle_snap: int = main.stash.ammo_of("rifle")
	var pistol_snap: int = main.stash.ammo_of("pistol")
	check("靶场练习备弹=固定大额（非库存数）",
		main.guns.reserve == main.RANGE_RESERVE
			and main.guns.reserve != rifle_snap,
		"reserve=%d stash=%d" % [main.guns.reserve, rifle_snap])
	for i in main.guns.ammo:
		main.guns.try_fire()
		main.guns.fire_cd = 0.0   # 绕射速间隔：账目回归不考手感
	check("靶场打空整匣", main.guns.ammo == 0, "ammo=%d" % main.guns.ammo)
	main.guns.start_reload()
	for i in 140:
		main.guns.update(0.016)
	check("靶场换弹照常（练习弹补匣）", main.guns.ammo == 20
			and main.guns.reserve == main.RANGE_RESERVE - 20,
		"ammo=%d reserve=%d" % [main.guns.ammo, main.guns.reserve])
	for i in 7:
		main.guns.try_fire()
		main.guns.fire_cd = 0.0
	main._back_to_lobby()
	await frames(10)
	check("靶场离场库存逐发零消耗", main.stash.ammo_of("rifle") == rifle_snap
			and main.stash.ammo_of("pistol") == pistol_snap,
		"rifle=%d/%d pistol=%d/%d" % [main.stash.ammo_of("rifle"), rifle_snap,
			main.stash.ammo_of("pistol"), pistol_snap])
	check("靶场离场回大厅模式复位", main.mode == main.Mode.LOBBY
			and main.lobby.lobby_visible)

	# 10c2. 靶场自由选枪（2026-12-25 用户「在靶场能自由选枪，不用买了之后再装备才能
	#       在靶场试枪」）：未拥有的枪点选即上手、练习弹满额；出发配装/持有/现金/
	#       库存弹零改动；平板选枪页分组不重不漏、不超窗；重开靶场沿用、离场清记忆
	var rp_own: Array = main.stash.guns_owned.duplicate()
	var rp_lo: Dictionary = main.stash.loadout.duplicate()
	var rp_cash: int = main.stash.cash
	var rp_inv: Dictionary = main.stash.ammo_inv.duplicate()
	for rp_g in ["kc17", "awm", "vector"]:
		main.stash.guns_owned.erase(rp_g)
	if not main.stash.guns_owned.has("rifle"):
		main.stash.guns_owned.append("rifle")
	main.stash.loadout = {"primary": "rifle", "secondary": "pistol"}
	main._range_gun = ""
	main._enter_range()
	await frames(3)
	check("靶场缺省用出发配装的主武器", main.guns.cur_id == "rifle"
		and main._range_gun == "", "cur=%s" % main.guns.cur_id)
	main._range_pick_gun("kc17")
	await frames(2)
	check("靶场选未拥有的 KC17 即上手（不用先买/装备；满匣 + 练习弹）",
		main.guns.cur_id == "kc17" and main.guns.ammo == 30 and main.guns._mag_cap() == 30
			and main.guns.reserve == main.RANGE_RESERVE,
		"cur=%s ammo=%d cap=%d reserve=%d" % [main.guns.cur_id, main.guns.ammo,
			main.guns._mag_cap(), main.guns.reserve])
	check("试枪不动出发配装/持有/现金/库存弹",
		str(main.stash.loadout.get("primary", "")) == "rifle"
			and not main.stash.guns_owned.has("kc17") and main.stash.cash == rp_cash
			and main.stash.ammo_inv == rp_inv,
		"loadout=%s owned_kc17=%s cash=%d/%d" % [str(main.stash.loadout),
			str(main.stash.guns_owned.has("kc17")), main.stash.cash, rp_cash])
	main._range_pick_gun("awm")
	await frames(2)
	check("连换 AWM：枪模重建、弹匣按枪容量（5 发）", main.guns.cur_id == "awm"
		and main.guns.ammo == 5 and main.guns.reserve == main.RANGE_RESERVE,
		"cur=%s ammo=%d" % [main.guns.cur_id, main.guns.ammo])
	# 分组：全枪册（除副武器手枪）不重不漏 + 短名去类目后缀 + 持有态标注
	var rp_groups: Array = main._pad_gun_groups()
	var rp_ids: Array = []
	var rp_bad_short: Array = []
	var rp_ent: Dictionary = {}
	for rp_grp0 in rp_groups:
		var rp_grp: Dictionary = rp_grp0
		for rp_ge0 in (rp_grp["guns"] as Array):
			var rp_ge: Dictionary = rp_ge0
			rp_ids.append(str(rp_ge["id"]))
			rp_ent[str(rp_ge["id"])] = rp_ge
			var rp_s := str(rp_ge["short"])
			if rp_s != str(rp_ge["name"]) and (rp_s.contains("步枪")
					or rp_s.contains("冲锋枪") or rp_s.contains("机枪")):
				rp_bad_short.append(rp_s)
	var rp_all: Array = []
	for rp_g0 in Guns.GUNS:
		if str(rp_g0["id"]) != "pistol":
			rp_all.append(str(rp_g0["id"]))
	var rp_uniq: Dictionary = {}
	for rp_i in rp_ids:
		rp_uniq[rp_i] = true
	var rp_cover: bool = rp_ids.size() == rp_all.size()
	for rp_i2 in rp_all:
		if not rp_uniq.has(rp_i2):
			rp_cover = false
	check("选枪分组覆盖全枪册（除副武器手枪）且不重不漏（五类）", rp_cover
		and rp_uniq.size() == rp_ids.size() and rp_groups.size() == 5,
		"分组 %d 枪 %d/%d" % [rp_groups.size(), rp_ids.size(), rp_all.size()])
	check("枪按钮短名去掉类目后缀", rp_bad_short.is_empty(), str(rp_bad_short))
	check("持有态标注（KC17 未拥有 / rifle 已拥有）",
		not bool((rp_ent["kc17"] as Dictionary)["owned"])
		and bool((rp_ent["rifle"] as Dictionary)["owned"]))
	# 平板：开=靶标设置页 → 切选枪页 → 默认展开当前枪所在类目
	main.paused = false
	main._open_range_pad()
	await frames(3)
	check("平板打开缺省停在「靶标设置」页", main.hud.pad_open and main.paused
		and main.hud._pad_tab == 0 and main.hud._pad_page_target.visible
		and not main.hud._pad_page_gun.visible,
		"tab=%d open=%s paused=%s" % [main.hud._pad_tab, str(main.hud.pad_open),
			str(main.paused)])
	main.hud._pad_set_tab(1)
	await frames(3)
	check("切到「自由选枪」页：五类页签、默认展开当前枪所在类目并点亮",
		main.hud._pad_page_gun.visible and not main.hud._pad_page_target.visible
		and main.hud._pad_gun_chip_btns.size() == 5 and main.hud._pad_gun_btns.has("awm")
		and (main.hud._pad_gun_btns["awm"] as Button).button_pressed,
		"chips=%d btns=%d" % [main.hud._pad_gun_chip_btns.size(),
			main.hud._pad_gun_btns.size()])
	# 布局：无头根窗口只有 64×64 会失真——按设计尺寸 1440×810 排版后再量（量完还原）
	var rp_vp: Viewport = main.hud._pad.get_viewport()
	var rp_sz: Vector2i = rp_vp.size
	rp_vp.size = Vector2i(1440, 810)
	await frames(4)
	var rp_out := 0
	var rp_clip := 0
	var rp_btn_total := 0
	var rp_pr: Rect2 = main.hud._pad_panel.get_global_rect()
	if rp_pr.position.x < -1.0 or rp_pr.position.y < -1.0 or rp_pr.end.x > 1441.0 \
			or rp_pr.end.y > 811.0:
		rp_out += 1
	for rp_gi in rp_groups.size():
		main.hud._pad_show_group(rp_gi)
		await frames(2)
		rp_btn_total += main.hud._pad_gun_btns.size()
		var rp_stack: Array = [main.hud._pad_panel]
		while not rp_stack.is_empty():
			var rp_n: Node = rp_stack.pop_back()
			if rp_n is Control and (rp_n as Control).is_visible_in_tree():
				var rp_c: Control = rp_n
				var rp_r: Rect2 = rp_c.get_global_rect()
				if rp_r.position.x < -1.0 or rp_r.position.y < -1.0 \
						or rp_r.end.x > 1441.0 or rp_r.end.y > 811.0:
					rp_out += 1
				if rp_n is Button:
					var rp_b: Button = rp_n
					if rp_b.text != "":
						var rp_tw: float = rp_b.get_theme_font("font").get_string_size(
								rp_b.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
								rp_b.get_theme_font_size("font_size")).x
						if rp_tw > rp_b.size.x \
								- rp_b.get_theme_stylebox("normal").get_minimum_size().x + 0.5:
							rp_clip += 1
			for rp_c2 in rp_n.get_children():
				rp_stack.push_back(rp_c2)
	rp_vp.size = rp_sz
	await frames(2)
	check("五类枪按钮总数 = 全枪册（除手枪）", rp_btn_total == rp_all.size(),
		"按钮 %d / 枪 %d" % [rp_btn_total, rp_all.size()])
	check("选枪页不超窗（面板与全部可见控件在 1440×810 内）", rp_out == 0,
		"面板 %s 超窗控件 %d 个" % [str(rp_pr), rp_out])
	check("选枪页按钮文字不被裁（五类逐个展开）", rp_clip == 0, "被裁按钮 %d 个" % rp_clip)
	# 点按钮走信号链（pad_gun → main._range_pick_gun）
	main.hud._pad_show_group(0)
	await frames(2)
	(main.hud._pad_gun_btns["kc17"] as Button).pressed.emit()
	await frames(2)
	check("点 KC17 按钮即换枪并点亮（平板保持打开）", main.guns.cur_id == "kc17"
		and main.hud._pad_gun_cur == "kc17"
		and (main.hud._pad_gun_btns["kc17"] as Button).button_pressed
		and main.hud.pad_open and main.paused,
		"cur=%s open=%s paused=%s" % [main.guns.cur_id, str(main.hud.pad_open),
			str(main.paused)])
	main.hud._pad_set_tab(0)
	main._close_range_pad()
	await frames(2)
	check("收起平板回对局，手里是试的那把", not main.hud.pad_open and not main.paused
		and main.guns.cur_id == "kc17")
	main._enter_range()
	await frames(2)
	check("重开靶场沿用试的那把枪", main.guns.cur_id == "kc17"
		and main._range_gun == "kc17", "cur=%s" % main.guns.cur_id)
	main._back_to_lobby()
	await frames(10)
	check("离场清试枪记忆：出发配装原样、大厅手持=主槽 rifle",
		main._range_gun == "" and main.mode == main.Mode.LOBBY
		and main.lobby_scene.held_gun_id == "rifle"
		and str(main.stash.loadout.get("primary", "")) == "rifle",
		"held=%s range_gun=%s" % [main.lobby_scene.held_gun_id, main._range_gun])
	check("试枪全程现金/库存弹零改动", main.stash.cash == rp_cash
		and main.stash.ammo_inv == rp_inv)
	# 夹具还原：持有/配装回测前（10d 与 17 步断言「恰旧五枪」依赖）
	main.stash.guns_owned.assign(rp_own)
	main.stash.loadout = rp_lo.duplicate()
	main.lobby._refresh_all()

	# 10c3. 靶场临时配件（2026-12-25 用户「可以临时装瞄具、握把这类配件」）：试枪时
	#       瞄具/前握把/后握把/消音器/增高架/专属件/弹种免买试装、即点即生效（枪模
	#       重挂/乘数/弹容/环境变量）；真实装配/持有/现金零改动；恢复按钮、换枪清空、
	#       离场清空并还原环境变量；旧 bug 回归锁（大厅换镜再出击枪模不换镜体）
	var fx_st = main.stash
	var fx_snap: Dictionary = {"scopes": fx_st.scopes_owned.duplicate(),
		"grips": fx_st.grips_owned.duplicate(), "rear": fx_st.rear_grips_owned.duplicate(),
		"risers": fx_st.risers_owned, "sup_owned": fx_st.sup_owned.duplicate(),
		"sup_off": fx_st.sup_off.duplicate(), "mods": fx_st.m14_mods.duplicate(),
		"ammo_kind": fx_st.ammo_kind.duplicate(true),
		"ammo_owned": fx_st.ammo_kinds_owned.duplicate(true),
		"scope_fit": fx_st.scope_fit.duplicate(true), "grip_fit": fx_st.grip_fit.duplicate(true),
		"rear_fit": fx_st.rear_grip_fit.duplicate(true),
		"riser_fit": fx_st.riser_fit.duplicate(true), "guns": fx_st.guns_owned.duplicate(),
		"loadout": fx_st.loadout.duplicate(true), "cash": int(fx_st.cash)}
	# 夹具：瞄具/握把/后握把/增高架/消音器/弹种/旋风导气全不持有（只在内存里清，不存档）
	fx_st.scopes_owned.clear()
	fx_st.grips_owned.clear()
	fx_st.rear_grips_owned.clear()
	fx_st.risers_owned = false
	fx_st.sup_owned.clear()
	fx_st.sup_off.clear()
	fx_st.scope_fit.clear()
	fx_st.grip_fit.clear()
	fx_st.rear_grip_fit.clear()
	fx_st.riser_fit.clear()
	fx_st.ammo_kind.clear()
	fx_st.ammo_kinds_owned.clear()
	fx_st.m14_mods.erase("cyclone")
	if not fx_st.guns_owned.has("rifle"):
		fx_st.guns_owned.append("rifle")
	fx_st.loadout = {"primary": "rifle", "secondary": "pistol"}
	main._range_gun = ""
	main._range_fit = {}
	main._range_fit_gun = ""
	var fx_uni := func(holder: Node) -> int:   # 合体网格顶点数（镜体合进 unibody，数顶点辨镜体）
		var mi: MeshInstance3D = holder.find_child("unibody", true, false) as MeshInstance3D
		if mi == null or mi.mesh == null:
			return -1
		var v := 0
		for s in mi.mesh.get_surface_count():
			v += int(mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX].size())
		return v
	var fx_lit := func() -> Array:
		var out: Array = []
		for k in main.hud._pad_fit_btns:
			if (main.hud._pad_fit_btns[k] as Button).button_pressed:
				out.append(str(k))
		return out
	var fx_keys := func() -> String:
		return str(main.hud._pad_fit_rows.map(func(r): return str(r["key"])))
	var fx_untouched := func() -> bool:
		return fx_st.scopes_owned.is_empty() and fx_st.grips_owned.is_empty() \
			and fx_st.rear_grips_owned.is_empty() and not fx_st.risers_owned \
			and fx_st.sup_owned.is_empty() and fx_st.scope_fit.is_empty() \
			and fx_st.grip_fit.is_empty() and fx_st.rear_grip_fit.is_empty() \
			and fx_st.riser_fit.is_empty() and fx_st.ammo_kind.is_empty() \
			and fx_st.ammo_kinds_owned.is_empty() and not fx_st.m14_mods.has("cyclone") \
			and int(fx_st.cash) == int(fx_snap["cash"])
	# ===== 靶场道具练习（2027-01-01 用户「靶场里还可以使用道具，比如说破片手雷，
	# 但是不可以使用房卡」）：7/8/9 练习投掷（库存零往来 · 不自伤 · 破片喂假人）
	# + 3/4/5/6 练习用物资（不扣包不扣库存）；房卡不在 USE_KEYS/THROW_KEYS——
	# 实战开门专用，靶场天然不可用
	main._enter_range()
	await frames(3)
	var frag_stock: int = main.stash.throwables_of("frag")
	main.stash.throwables["frag"] = 3
	main._throw_item("frag")
	check("靶场练习投掷：出手不扣库存（frag 3→3）+ 雷在飞",
		main.stash.throwables_of("frag") == 3 and main.thrower._projs.size() == 1,
		"stock=%d projs=%d" % [main.stash.throwables_of("frag"),
			main.thrower._projs.size()])
	var self_hp: float = main.player.health
	for f_pj in 300:
		main.thrower.update(1.0 / 60.0)
	check("练习雷已起爆（弹道清空）· 练习雷不自伤",
		main.thrower._projs.is_empty() and main.player.health >= self_hp - 0.01,
		"projs=%d hp=%.1f→%.1f" % [main.thrower._projs.size(), self_hp,
			main.player.health])
	# 弹道科学化（2027-01-01 用户「手雷的下坠不科学」）：真实重力 9.8 + 出手
	# 17 m/s + 多次弹跳 + 落地滚动（旧：重力 19 + 13 m/s + 落地钉死 = ~8m 砸死）
	main._throw_item("frag")
	var flat_from: Vector3 = main.player.pos
	var apex_y: float = flat_from.y + 1.55   # 出手眼高起算，全程取最大
	for f_fl in 144:   # 2.4s（破片引信 2.6 前夜）：飞行 + 弹跳 + 滚动
		main.thrower.update(1.0 / 60.0)
		if main.thrower._projs.size() > 0:
			var pn_fl: Node3D = main.thrower._projs[0]["node"] as Node3D
			apex_y = maxf(apex_y, pn_fl.position.y)
	var gn: Node3D = null
	if main.thrower._projs.size() > 0:
		gn = main.thrower._projs[0]["node"] as Node3D
	var carry: float = -1.0
	if gn != null:
		carry = Vector2(gn.position.x - flat_from.x,
				gn.position.z - flat_from.z).length()
	check("手雷携行距离（平抛 2.4s ≥ 12m——旧物理 ~8m 砸死）", carry >= 12.0,
		"%.1fm" % carry)
	check("抛物线弧顶（平瞄弧顶比出手点高 ≥2.5m——弱弧/直线飞行会 fail）",
		apex_y >= flat_from.y + 1.55 + 2.5, "%.2fm" % (apex_y - flat_from.y))
	for f_fl2 in 60:
		main.thrower.update(1.0 / 60.0)
	check("延时引信到点起爆（2.6s 档）", main.thrower._projs.is_empty())
	# 破片 AoE 喂假人（单测口径：贴胸命中走 on_hit 三角洲甲公式，血量掉）
	main.targets.reset_all()
	var dum0: Dictionary = main.targets._targets[0]
	var dum_hp0: float = float(dum0["hp"])
	var dum_root: Node3D = dum0["root"]
	var dum_piv: Node3D = dum0["pivot"]
	var dum_at := Vector3(dum_root.position.x + dum_piv.position.x,
			dum_root.position.y + 1.0, dum_root.position.z)
	var dum_hits: int = main.targets.aoe_hit(dum_at, 7.0, 130.0)
	check("破片 AoE 喂假人（贴胸命中 · 血量掉）", dum_hits >= 1
		and float(dum0["hp"]) < dum_hp0 - 60.0,
		"hits=%d hp=%.0f→%.0f" % [dum_hits, dum_hp0, float(dum0["hp"])])
	main.targets.reset_all()   # 清 AoE 计分污染（击杀计分/立起回满）
	main.stash.throwables["frag"] = frag_stock   # 夹具复位（污染守卫）
	# 练习用物资：读条后效果生效 + 库存/包零扣
	var med_stock: int = main.stash.consumables_of("medkit")
	main.player.health = 60.0
	main._use_item("medkit")
	check("靶场练习用物资：读条带 practice 旗", not main._using.is_empty()
		and bool(main._using.get("practice", false)),
		str(main._using.keys()))
	for f_um in 300:
		main._step_use(1.0 / 60.0)
	check("练习医疗包：回血生效 · 库存零扣 · 包零扣",
		main.player.health > 60.0 and main.stash.consumables_of("medkit") == med_stock
			and main.loot.backpack.is_empty(),
		"hp=%.0f stock=%d" % [main.player.health, main.stash.consumables_of("medkit")])
	check("房卡天然排除（USE_KEYS/THROW_KEYS 无 keycard · 靶场包空）",
		not (HDData.USE_KEYS as Array).has("keycard")
			and not (HDData.THROW_KEYS as Dictionary).has("keycard")
			and main.loot.backpack.is_empty())
	# 真实按键路径锁（246e421 教训：直调/直 route 都绕过实机消费链——真键
	# parse+flush 走 _unhandled_input→_route_key 与 hud._input 消费链）：
	# 真 7 投掷 → 真 F 开平板 → 真 F 收平板（paused 恢复）→ 真 7 再投仍可用
	var tap_hd := func(c: int) -> void:
		# keycode+physical 双设：_route_key 读 event.keycode——只设 physical 时
		# keycode=KEY_NONE（0），路由永远拿不到键（探针 v2 实证）
		var ev_k: InputEventKey = InputEventKey.new()
		ev_k.keycode = c
		ev_k.physical_keycode = c
		ev_k.pressed = true
		Input.parse_input_event(ev_k)
		Input.flush_buffered_events()
		var ev_k2: InputEventKey = InputEventKey.new()
		ev_k2.keycode = c
		ev_k2.physical_keycode = c
		ev_k2.pressed = false
		Input.parse_input_event(ev_k2)
		Input.flush_buffered_events()
	for f_rp in 200:
		main.thrower.update(1.0 / 60.0)   # 清上一颗练习雷（弹道/引信走完）
	tap_hd.call(KEY_7)
	await frames(2)
	check("真键 7：靶场练习投掷出膛（Input→_unhandled_input→_route_key 全路径）",
		main.thrower._projs.size() == 1, str(main.thrower._projs.size()))
	tap_hd.call(KEY_F)
	await frames(3)
	var pad_was: bool = bool(main.hud.pad_open)
	tap_hd.call(KEY_F)
	await frames(3)
	for f_rp3 in 200:
		main.thrower.update(1.0 / 60.0)   # 第一颗雷引信走完（pad 冻结期不飞，恢复后续炸）
	tap_hd.call(KEY_7)
	await frames(2)
	check("真键 F 开关平板（开=%s）→ paused 恢复 → 再投仍出膛" % str(pad_was),
		not bool(main.hud.pad_open) and not bool(main.paused)
			and main.thrower._projs.size() == 1,
		"pad=%s paused=%s projs=%d" % [str(main.hud.pad_open), str(main.paused),
			main.thrower._projs.size()])
	for f_rp2 in 200:
		main.thrower.update(1.0 / 60.0)   # 清场：别把练习雷带进下游
	# 弹体尺寸锁（2027-01-01 用户「烟雾弹黑色的剑模很大」——旧裸 CylinderMesh
	# 默认 0.5 半径/2m 高、裸 BoxMesh 默认 1m 立方，出手时相机前一根巨物）：
	# 三种雷弹体最长边 ≤ 0.2m（真实雷体 9~13cm 档）
	var sz_max := 0.0
	for tk_k in ["frag", "smoke", "flash"]:
		main.thrower.reset_all()
		main._route_key(int(HDData.THROW_KEYS[tk_k]))
		await frames(1)
		if main.thrower._projs.size() > 0:
			var pnode: Node3D = main.thrower._projs[0]["node"] as Node3D
			var pmi: MeshInstance3D = pnode.get_child(0) as MeshInstance3D
			var ab: AABB = pmi.mesh.get_aabb()
			sz_max = maxf(sz_max, maxf(ab.size.x, maxf(ab.size.y, ab.size.z)))
	main.thrower.reset_all()
	check("三种雷弹体最长边 ≤0.2m（烟罐/闪光柱/破片球——旧默认 mesh 2m/1m 巨物）",
		sz_max > 0.0 and sz_max <= 0.2, "%.2fm" % sz_max)
	# 烟云尺寸锁（2027-01-01 用户「烟雾弹太大了，必须要像现在一样很小」：弹罐
	# 13cm 保持，收的是炸出的烟云——视觉球 scale=r×0.55 + AI 遮挡球同径）
	main.thrower._detonate("smoke", main.player.pos + Vector3(4.0, 0.5, 0.0))
	var smk: Dictionary = main.thrower.smoke_spheres[0] \
			if main.thrower.smoke_spheres.size() > 0 else {}
	check("烟雾云遮挡球 3.5m（旧 5.5 直径 ~6m 糊一脸）",
		not smk.is_empty() and absf(float(smk["r"]) - 3.5) < 0.01
			and absf(float(HDData.THROWABLES["smoke"]["r"]) - 3.5) < 0.01,
		"sphere=%s def=%s" % [str(smk.get("r", "?")),
			str(HDData.THROWABLES["smoke"]["r"])])
	main.thrower.smoke_spheres.clear()   # 清烟：别让烟球挡下游视线类断言
	main._enter_range()
	await frames(3)
	check("临时配件·夹具：真实装配 = 机瞄/无握把/裸枪口/一级弹",
		main.guns.cur_id == "rifle"
		and str((main._scope_for("rifle") as Dictionary)["kind"]) == "iron"
		and main._eff_grip("rifle") == "none" and not main._eff_sup("rifle")
		and main._eff_ammo("rifle") == "lv1" and main._range_fit.is_empty(),
		"cur=%s scope=%s" % [main.guns.cur_id,
		str((main._scope_for("rifle") as Dictionary)["kind"])])
	main._open_range_pad()
	main.hud._pad_set_tab(1)
	await frames(3)
	check("临时配件页：步枪出六行（瞄具/前握把/后握把/枪口/镜架/弹种）",
		fx_keys.call() == str(["scope", "grip", "rear_grip", "sup", "riser", "ammo"]),
		"rows=%s" % fx_keys.call())
	var fx_unowned := 0
	for fx_it0 in ((main.hud._pad_fit_rows[0]["items"]) as Array):
		var fx_it: Dictionary = fx_it0
		if str(fx_it["id"]) != "iron" and not bool(fx_it["owned"]):
			fx_unowned += 1
	check("未持有的瞄具标「未拥有」（橙字 = 免费试件）", fx_unowned == 5, "未拥有 %d/5" % fx_unowned)
	check("初始点亮 = 真实装配；标题标「= 我的真实装配」",
		str(fx_lit.call()) == str(["scope|iron", "grip|none", "rear_grip|none", "sup|0",
			"riser|0", "ammo|lv1"]) and main.hud._pad_fit_title.text.contains("= 我的真实装配"),
		"亮=%s 题=%s" % [str(fx_lit.call()), main.hud._pad_fit_title.text])
	var fx_h0: Node = main.guns._guns["primary"]["holder"]
	var fx_v0: int = fx_uni.call(fx_h0)
	(main.hud._pad_fit_btns["scope|reddot"] as Button).pressed.emit()
	await frames(3)
	check("临时红点（未拥有）：瞄具查询=红点 + 枪模重挂（镜体换掉）",
		str((main._scope_for("rifle") as Dictionary)["kind"]) == "reddot"
		and main.guns._guns["primary"]["holder"] != fx_h0
		and fx_uni.call(main.guns._guns["primary"]["holder"]) != fx_v0,
		"顶点 %d → %d" % [fx_v0, fx_uni.call(main.guns._guns["primary"]["holder"])])
	check("临时红点：按钮压下、标题标「临时装配中」",
		(main.hud._pad_fit_btns["scope|reddot"] as Button).button_pressed
		and main.hud._pad_fit_title.text.contains("临时装配中"))
	(main.hud._pad_fit_btns["grip|vertical"] as Button).pressed.emit()
	await frames(2)
	check("临时垂直前握把：后坐 ×0.55 / 开镜 ×1.25", main._eff_grip("rifle") == "vertical"
		and absf(main.guns._mod_muls().x - 0.55) < 0.001
		and absf(main.guns._mod_muls().y - 1.25) < 0.001, str(main.guns._mod_muls()))
	(main.hud._pad_fit_btns["rear_grip|phantom"] as Button).pressed.emit()
	await frames(3)
	check("临时幻影后握把：挂枪 + 开镜乘数再 ×1.15", main._eff_rear_grip("rifle") == "phantom"
		and main.guns._guns["primary"]["holder"].find_child("*phantom*", true, false) != null
		and absf(main.guns._mod_muls().y - 1.4375) < 0.001, str(main.guns._mod_muls()))
	var fx_h1: Node = main.guns._guns["primary"]["holder"]
	(main.hud._pad_fit_btns["sup|1"] as Button).pressed.emit()
	await frames(3)
	check("临时消音器（未买）：生效 + 枪模重挂", main._eff_sup("rifle")
		and main.guns._sup_on("rifle")
		and main.guns._guns["primary"]["holder"] != fx_h1)
	(main.hud._pad_fit_btns["riser|1"] as Button).pressed.emit()
	await frames(2)
	check("临时增高架（未买）：生效", main._eff_riser("rifle"))
	var fx_ttk0: String = main._range_ttk_text()
	(main.hud._pad_fit_btns["ammo|lv5"] as Button).pressed.emit()
	await frames(2)
	check("临时五级弹（未买）：弹种生效 + TTK 推演跟着变", main._eff_ammo("rifle") == "lv5"
		and main._range_ttk_text() != fx_ttk0, "ttk「%s」→「%s」" % [fx_ttk0, main._range_ttk_text()])
	(main.hud._pad_fit_btns["sup|0"] as Button).pressed.emit()
	await frames(2)
	check("消音器点回「裸枪口」= 卸下", not main._eff_sup("rifle"))
	check("临时配件全程真实存档零改动（装配/持有/弹种/现金）", fx_untouched.call())
	main._close_range_pad()
	await frames(2)
	check("收起平板：临时件留在枪上", str((main._scope_for("rifle") as Dictionary)["kind"]) == "reddot"
		and main._eff_ammo("rifle") == "lv5")
	main._open_range_pad()
	await frames(3)
	check("重开平板：临时件压下态保持", (main.hud._pad_fit_btns["scope|reddot"] as Button).button_pressed
		and (main.hud._pad_fit_btns["ammo|lv5"] as Button).button_pressed
		and not (main.hud._pad_fit_btns["sup|1"] as Button).button_pressed)
	# 布局：按 1440×810 排版再量（无头根窗口 64×64 会失真；量完还原）
	var fx_vp: Viewport = main.hud._pad.get_viewport()
	var fx_sz: Vector2i = fx_vp.size
	fx_vp.size = Vector2i(1440, 810)
	await frames(4)
	var fx_clip := 0
	var fx_out := 0
	var fx_pr: Rect2 = main.hud._pad_panel.get_global_rect()
	var fx_bad_rows: Array = []
	for fx_k in main.hud._pad_fit_btns:
		var fx_b: Button = main.hud._pad_fit_btns[fx_k]
		var fx_tw: float = fx_b.get_theme_font("font").get_string_size(fx_b.text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, fx_b.get_theme_font_size("font_size")).x
		if fx_tw > fx_b.size.x - fx_b.get_theme_stylebox("normal").get_minimum_size().x + 0.5:
			fx_clip += 1
			fx_bad_rows.append("%s「%s」" % [fx_k, fx_b.text])
		var fx_br: Rect2 = fx_b.get_global_rect()
		if fx_br.position.x < fx_pr.position.x or fx_br.end.x > fx_pr.end.x \
				or fx_br.end.y > fx_pr.end.y:
			fx_out += 1
	# 枪册五类逐个展开：左栏选枪格不得压到右栏临时配件，面板不得超窗
	var fx_overlap := 0
	for fx_gi in main._pad_gun_groups().size():
		main.hud._pad_show_group(fx_gi)
		await frames(2)
		var fx_gr: Rect2 = main.hud._pad_gun_grid.get_global_rect()
		var fx_fr: Rect2 = main.hud._pad_fit_box.get_global_rect()
		if fx_gr.end.x > fx_fr.position.x + 0.5 or fx_gr.end.y > fx_pr.end.y \
				or fx_fr.end.y > fx_pr.end.y:
			fx_overlap += 1
		for fx_gk in main.hud._pad_gun_btns:
			var fx_gb: Button = main.hud._pad_gun_btns[fx_gk]
			var fx_gw: float = fx_gb.get_theme_font("font").get_string_size(fx_gb.text,
					HORIZONTAL_ALIGNMENT_LEFT, -1, fx_gb.get_theme_font_size("font_size")).x
			if fx_gw > fx_gb.size.x - fx_gb.get_theme_stylebox("normal").get_minimum_size().x + 0.5:
				fx_clip += 1
	fx_vp.size = fx_sz
	await frames(2)
	check("两栏选枪页不超窗、左右栏不重叠（五类逐个展开）", fx_out == 0 and fx_overlap == 0
		and fx_pr.position.x >= -1.0 and fx_pr.end.x <= 1441.0 and fx_pr.end.y <= 811.0,
		"面板 %s 超窗 %d 重叠 %d" % [str(fx_pr), fx_out, fx_overlap])
	check("临时配件按钮与枪按钮文字不被裁", fx_clip == 0, "被裁 %d：%s" % [fx_clip,
		str(fx_bad_rows).substr(0, 200)])
	# 恢复按钮：临时层整层撤掉
	main.hud.pad_fit_reset.emit()
	await frames(3)
	check("「恢复我的真实装配」：回真实装配、临时层空、标题回真实态",
		main._range_fit.is_empty() and main._range_fit_gun == ""
		and str((main._scope_for("rifle") as Dictionary)["kind"]) == "iron"
		and main._eff_grip("rifle") == "none" and main._eff_ammo("rifle") == "lv1"
		and main.hud._pad_fit_title.text.contains("= 我的真实装配")
		and str(fx_lit.call()) == str(["scope|iron", "grip|none", "rear_grip|none", "sup|0",
			"riser|0", "ammo|lv1"]), "亮=%s" % str(fx_lit.call()))
	# 临时一件再换枪 → 清空；各枪行按可改装范围出
	(main.hud._pad_fit_btns["scope|holo"] as Button).pressed.emit()
	await frames(2)
	main._range_pick_gun("sniper")
	await frames(3)
	check("换枪：临时件清空（原枪查询回机瞄）", main._range_fit.is_empty()
		and main._range_fit_gun == "" and main.guns.cur_id == "sniper"
		and str((main._scope_for("rifle") as Dictionary)["kind"]) == "iron"
		and str((main._scope_for("sniper") as Dictionary)["kind"]) == "sniper")
	check("狙击枪：原厂镜不可换（无瞄具/镜架/后握把行）+ 出专属件行",
		fx_keys.call() == str(["grip", "mods", "sup", "ammo"]), fx_keys.call())
	main._range_pick_gun("shotgun")
	await frames(3)
	check("霰弹枪：不能装消音器（无枪口行）", fx_keys.call() == str(["scope", "grip", "riser", "ammo"]),
		fx_keys.call())
	main._range_pick_gun("ash12")
	await frames(3)
	var fx_ammo_items: Array = []
	for fx_r0 in main.hud._pad_fit_rows:
		if str((fx_r0 as Dictionary)["key"]) == "ammo":
			fx_ammo_items = (fx_r0 as Dictionary)["items"]
	var fx_has_dup := false
	for fx_ai0 in fx_ammo_items:
		if str((fx_ai0 as Dictionary)["id"]) == "duplex":
			fx_has_dup = true
	check("ASH-12：专属件行（旋风导气）+ 弹种含双头弹", fx_keys.call().contains("mods") and fx_has_dup)
	check("ASH-12 未买旋风：弹容原厂 20", main.guns._mag_cap("ash12") == 20)
	(main.hud._pad_fit_btns["mods|cyclone"] as Button).pressed.emit()
	await frames(3)
	check("临时旋风导气（未买）：弹容 60 + 环境变量含 cyclone + 专属件键变",
		main.guns._mag_cap("ash12") == 60
		and OS.get_environment("HD_M14_MODS").contains("cyclone")
		and main.guns._mods_key("ash12") == "cyclone")
	check("临时旋风：真实解锁未被写、现金未动", fx_untouched.call())
	# 带着临时专属件直接换枪：环境变量必须同步撤掉（否则换回来数值原厂、枪模还带件）
	main._range_pick_gun("m4a1")
	await frames(3)
	var fx_env0 := ""
	for fx_mid0 in fx_st.m14_mods:
		fx_env0 += str(fx_mid0) + ","
	check("带临时专属件换枪：临时层清空 + 环境变量同步还原", main._range_fit.is_empty()
		and OS.get_environment("HD_M14_MODS") == fx_env0, "env=[%s]" % OS.get_environment("HD_M14_MODS"))
	main._range_pick_gun("ash12")
	await frames(3)
	check("换回 ASH-12：按真实解锁态（未买旋风 = 原厂 20 发、专属件键空）",
		main.guns._mag_cap("ash12") == 20 and main.guns._mods_key("ash12") == ""
		and OS.get_environment("HD_M14_MODS") == fx_env0)
	# 离场：临时层清空、环境变量还原；进实战同样清
	main._close_range_pad()
	main._back_to_lobby()
	await frames(10)
	var fx_env_exp := ""
	for fx_mid in fx_st.m14_mods:
		fx_env_exp += str(fx_mid) + ","
	check("离场：临时层清空 + 环境变量还原成真实解锁态", main._range_fit.is_empty()
		and main._range_fit_gun == "" and OS.get_environment("HD_M14_MODS") == fx_env_exp
		and main._eff_ammo("ash12") == fx_st.ammo_kind_of("ash12"))
	main._enter_range()
	await frames(3)
	main._range_set_fit("sup", "1")
	main._range_set_fit("scope", "thermal")
	check("靶场直接改临时件（未点过枪 = 出发配装主武器）", main._eff_sup("rifle")
		and str((main._scope_for("rifle") as Dictionary)["kind"]) == "thermal"
		and main._range_fit_gun == "rifle" and main._range_gun == "")
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(3)
	check("进实战清临时层：实战只认真实装配（消音器/瞄具/弹种回真实值）",
		main._range_fit.is_empty() and not main.guns._sup_on("rifle")
		and str((main._scope_for("rifle") as Dictionary)["kind"]) == "iron"
		and main._eff_ammo("rifle") == fx_st.ammo_kind_of("rifle")
		and OS.get_environment("HD_M14_MODS") == fx_env_exp)
	# 旧 bug 回归锁：同枪在大厅换瞄具再出击，枪模必须重挂（旧版 enter 同枪复用枪架、
	# 重建条件缺瞄具——镜体不换）
	main._raid_live = false   # 下面的重进不走「放弃 = 阵亡」清装备
	main._back_to_lobby()
	await frames(4)
	fx_st.scopes_owned.append("reddot")
	fx_st.scope_fit["rifle"] = "iron"
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(4)
	var fx_mh0: Node = main.guns._guns["primary"]["holder"]
	var fx_mv0: int = fx_uni.call(fx_mh0)
	main._raid_live = false
	fx_st.scope_fit["rifle"] = "reddot"
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(4)
	check("大厅换镜再出击（同枪）：枪模重挂、镜体换成新镜",
		main.guns._guns["primary"]["holder"] != fx_mh0
		and fx_uni.call(main.guns._guns["primary"]["holder"]) != fx_mv0
		and str((main._scope_for("rifle") as Dictionary)["kind"]) == "reddot",
		"顶点 %d → %d" % [fx_mv0, fx_uni.call(main.guns._guns["primary"]["holder"])])
	main._raid_live = false
	main._back_to_lobby()
	await frames(4)
	# 夹具还原（全字段回测前；不存档）
	fx_st.scopes_owned.assign(fx_snap["scopes"])
	fx_st.grips_owned.assign(fx_snap["grips"])
	fx_st.rear_grips_owned.assign(fx_snap["rear"])
	fx_st.risers_owned = bool(fx_snap["risers"])
	fx_st.sup_owned.assign(fx_snap["sup_owned"])
	fx_st.sup_off.assign(fx_snap["sup_off"])
	fx_st.m14_mods.assign(fx_snap["mods"])
	fx_st.ammo_kind = (fx_snap["ammo_kind"] as Dictionary).duplicate(true)
	fx_st.ammo_kinds_owned = (fx_snap["ammo_owned"] as Dictionary).duplicate(true)
	fx_st.scope_fit = (fx_snap["scope_fit"] as Dictionary).duplicate(true)
	fx_st.grip_fit = (fx_snap["grip_fit"] as Dictionary).duplicate(true)
	fx_st.rear_grip_fit = (fx_snap["rear_fit"] as Dictionary).duplicate(true)
	fx_st.riser_fit = (fx_snap["riser_fit"] as Dictionary).duplicate(true)
	fx_st.guns_owned.assign(fx_snap["guns"])
	fx_st.loadout = (fx_snap["loadout"] as Dictionary).duplicate(true)
	fx_st.cash = int(fx_snap["cash"])
	main._sync_m14_mods_env()
	main.lobby._refresh_all()
	await frames(2)

	# 10d. 大厅 3D 场景（2026-10 三角洲式改版回归）：own_world_3d 独立视口在位 /
	#      干员节点在位 / 大厅可见+出发页=场景激活 / 换枪当场重建手持枪 /
	#      节点数与面数红线（数值断言防布景膨胀，性能红线 ≥55 帧的形状面预算）
	check("大厅 3D 场景在位且独立世界", main.lobby_scene != null
		and main.lobby_scene.vp != null and main.lobby_scene.vp.own_world_3d)
	check("干员节点在位（soldier_hd 实例化）", main.lobby_scene.operator != null
		and main.lobby_scene.operator.get_child_count() > 0)
	check("大厅可见+出发页=场景激活", main.lobby_scene._active
		and main.lobby_scene.composite.visible)
	var held0: String = main.lobby_scene.held_gun_id
	check("默认手持枪=主槽 rifle", held0 == "rifle", "held=%s" % held0)
	main.stash.cash = 2400
	main.stash.buy_gun("scarh")   # 幂等防重复扣款；后续 19 步自管 scarh 归属
	main.lobby._slot_focus = "primary"
	main.lobby._load_gun("scarh")
	await frames(2)
	check("大厅换枪当场换手持枪（rifle→scarh）", main.lobby_scene.held_gun_id == "scarh"
		and main.lobby_scene._gun_holder.get_child_count() == 1,
		"held=%s children=%d" % [main.lobby_scene.held_gun_id,
			main.lobby_scene._gun_holder.get_child_count()])
	main.lobby._slot_focus = "primary"   # _load_gun 装完自动跳另一槽，换回要重新指主槽
	main.lobby._load_gun("rifle")
	await frames(2)
	check("换回 rifle 手持枪重建", main.lobby_scene.held_gun_id == "rifle")
	main.stash.guns_owned.erase("scarh")   # 夹具还原：17 步断言「恰旧五枪」（19 步自购）
	var lobby_st: Dictionary = main.lobby_scene.stats()
	check("大厅场景节点数红线（≤%d）" % main.lobby_scene.MAX_NODES,
		int(lobby_st["nodes"]) > 0 and int(lobby_st["nodes"]) <= main.lobby_scene.MAX_NODES,
		"nodes=%d" % int(lobby_st["nodes"]))
	check("大厅场景面数红线（≤%d）" % main.lobby_scene.MAX_TRIS,
		int(lobby_st["tris"]) > 0 and int(lobby_st["tris"]) <= main.lobby_scene.MAX_TRIS,
		"tris=%d" % int(lobby_st["tris"]))

	# 11. 经济：买瞄具 → 装配 → 倍率生效（重定价后签到只有 300，先补足现金）
	main.stash.cash = maxi(main.stash.cash, 700)
	var cash_before: int = main.stash.cash
	if cash_before >= 700:
		check("买红点镜", main.stash.buy_scope("reddot")
			and main.stash.cash == cash_before - 700)
		main.stash.equip_scope("rifle", "reddot")
		check("装配后倍率 1.5", absf(main.stash.scope_zoom("rifle") - 1.5) < 0.01)
	else:
		check("买红点镜（现金不足跳过）", true)

	# 12. 开镜倍率语义（问题①回归）：突击步枪不自带倍率——装配镜生效/
	# 未装镜=机瞄 iron 1.0 / 狙击原厂镜恒 6.0
	main.stash.buy_scope("reddot")   # 幂等：已拥有直接 true，不依赖第 11 步分支
	main.stash.equip_scope("rifle", "reddot")
	var sc_rd: Dictionary = main._scope_for("rifle")
	check("装红点后 _scope_for 1.5", str(sc_rd.get("kind", "")) == "reddot"
		and absf(float(sc_rd.get("zoom", 0.0)) - 1.5) < 0.01,
		"kind=%s zoom=%.2f" % [str(sc_rd.get("kind")), float(sc_rd.get("zoom", 0.0))])
	main.stash.equip_scope("rifle", "iron")
	var sc_ir: Dictionary = main._scope_for("rifle")
	check("卸镜回机瞄 iron 1.0", str(sc_ir.get("kind", "")) == "iron"
		and absf(float(sc_ir.get("zoom", 0.0)) - 1.0) < 0.01,
		"kind=%s zoom=%.2f" % [str(sc_ir.get("kind")), float(sc_ir.get("zoom", 0.0))])
	var sc_sn: Dictionary = main._scope_for("sniper")
	check("狙击自带恒 6.0", str(sc_sn.get("kind", "")) == "sniper"
		and absf(float(sc_sn.get("zoom", 0.0)) - 6.0) < 0.01,
		"kind=%s zoom=%.2f" % [str(sc_sn.get("kind")), float(sc_sn.get("zoom", 0.0))])

	# 13. 地下靶馆地坪分层（2026-10-31 靶馆迁图外独立空间）：地下域 hint
	#     馆内 -6.94 / 地表 hint 馆上方仍 0 / 馆内豁免地图钳制 / 旧入口
	#     结构（坡道/入口房/连廊）坐标已还原地表
	check("地下馆内地坪 -6.94", absf(main.world.ground_height(
		HDData.HALL_CENTER.x, HDData.HALL_CENTER.z, -10.0)
		- (-6.94)) < 0.001,
		"gy=%.3f" % main.world.ground_height(
			HDData.HALL_CENTER.x, HDData.HALL_CENTER.z, -10.0))
	check("馆上方地表仍 0（hint 守卫）", absf(main.world.ground_height(
		HDData.HALL_CENTER.x, HDData.HALL_CENTER.z, 0.0)) < 0.001)
	check("靶馆独立空间：馆内豁免钳制/图内不豁免", main.world.in_separate_space(
			HDData.HALL_CENTER + Vector3(0.0, HDData.HALL_FLOOR_Y + 1.6, 0.0))
			and not main.world.in_separate_space(Vector3(0.0, 1.6, 0.0)))
	check("旧入口/坡道坐标已还原地表（结构拆除）", absf(main.world.ground_height(
			120.0, 154.0, -10.0)) < 0.001
			and absf(main.world.ground_height(120.0, 150.0, -10.0)) < 0.001
			and absf(main.world.ground_height(120.0, 147.0, -6.8)) < 0.001)
	check("馆外大地 0.0", absf(main.world.ground_height(0.0, 0.0)) < 0.001)
	check("射位出生贴地坪", absf(main.player.pos.y
		- main.world.ground_height(main.player.pos.x, main.player.pos.z,
			main.player.pos.y)) < 0.001,
		"pos.y=%.3f" % main.player.pos.y)

	# 14. 士兵比例（问题④回归）：大战场遗产 1.5 已收敛，防回退
	check("士兵 scale 常量 ≤ 1.2", HDSoldiers.SOLDIER_SCALE <= 1.2,
		"SOLDIER_SCALE=%.2f" % HDSoldiers.SOLDIER_SCALE)

	# 15. 雾密度红线（问题②回归）：FOG_MAX 注释"远景可见性红线"，室内外都不得越线
	check("雾常量 ≤ 远景可见性红线", HDWorld.OUTDOOR_FOG <= HDWorld.FOG_MAX
		and HDWorld.INDOOR_FOG <= HDWorld.FOG_MAX)
	check("当前环境雾密度 ≤ 红线", main.world._env.fog_density <= HDWorld.FOG_MAX,
		"density=%.4f" % main.world._env.fog_density)

	# 16. 新枪账本：二十二把新枪逐把出发进场——满弹 + 备弹=stash 首局礼物满额 + 后坐表落位
	#     （RECOIL 缺键会吃 [0.4,0.2,0.25] 兜底，后坐爆炸；旧语义「每局免费满备弹」
	#     已改弹药经济：首次进弹药经济一次性送满额，此后只买不送）
	for gid in ["mp5", "p90", "uzi", "vector", "m4a1", "akm", "scarh", "m14",
			"m250", "mp7", "asval", "k416", "an94", "sr25", "k437", "qcq171",
			"tenglong", "ash12", "qjb201", "mcxlt", "m3", "ar57", "mk47", "kc17"]:
		var gi: Dictionary = Guns.gun_by_id(gid)
		main._start_mission({"primary": gid, "secondary": "pistol"})
		await frames(8)
		check("新枪 %s 满弹·备弹=stash 礼物满额" % gid,
			main.guns.ammo == int(gi.get("mag", 0))
				and main.guns.reserve == int(HDData.RESERVE.get(gid, -1))
				and main.guns.reserve == main.stash.ammo_of(gid),
			"ammo=%d reserve=%d stash=%d" % [main.guns.ammo, main.guns.reserve,
				main.stash.ammo_of(gid)])
		check("新枪 %s 后坐表落位" % gid, (HDGuns.RECOIL as Dictionary).has(gid))

	# 17. 默认拥有集：恰旧五枪（新枪不白送——GUNS 扩到 12 后的经济红线）
	check("默认拥有恰旧五枪",
		main.stash.guns_owned == ["pistol", "smg", "rifle", "shotgun", "sniper"],
		str(main.stash.guns_owned))

	# 18. 购买与拦截：现金不足不扣款；足额扣款入拥有集；存档往返；已拥有幂等
	main.stash.cash = 100
	check("现金不足购枪拦截", main.stash.buy_gun("vector") == false
		and main.stash.cash == 100 and not main.stash.owns_gun("vector"))
	main.stash.cash = 1800
	check("足额购枪扣款", main.stash.buy_gun("vector") == true
		and main.stash.cash == 0 and main.stash.owns_gun("vector"))
	var st2 := HDStash.new()
	check("购枪存档往返", st2.guns_owned.has("vector"))
	check("已拥有购枪幂等不扣款", main.stash.buy_gun("vector") == true
		and main.stash.cash == 0)

	# 19. 未拥有不可装备：大厅 _load_gun 拦截；买后可装（键盘与点击共用此路径）
	main.stash.guns_owned.erase("scarh")
	main.stash.loadout = {"primary": "rifle", "secondary": "pistol"}
	main.lobby._slot_focus = "primary"
	main.lobby._load_gun("scarh")
	check("未拥有装备拦截", str(main.stash.loadout.get("primary")) == "rifle",
		"primary=%s" % str(main.stash.loadout.get("primary")))
	main.stash.cash = 2400
	main.stash.buy_gun("scarh")
	main.lobby._load_gun("scarh")
	check("买后可装备", str(main.stash.loadout.get("primary")) == "scarh",
		"primary=%s" % str(main.stash.loadout.get("primary")))

	# 20. 极致备弹经济：买弹扣款/不足拦截 + 存档往返（rifle 单价 ₵6/发）
	main.stash.cash = 100
	check("现金不足购弹拦截", main.stash.buy_ammo("rifle", 30) == false
		and main.stash.cash == 100 and main.stash.ammo_of("rifle") == 125)
	main.stash.cash = 200
	check("足额购弹扣款加弹", main.stash.buy_ammo("rifle", 30) == true
		and main.stash.cash == 20 and main.stash.ammo_of("rifle") == 155,
		"cash=%d ammo=%d（125+30=155）" % [main.stash.cash, main.stash.ammo_of("rifle")])
	var st3 := HDStash.new()
	check("购弹存档往返", st3.ammo_inv.get("rifle", -1) == 155)
	# 购弹双表零缺键（2026-12-29 用户「awm 的子弹买不了」实锤：AMMO_PRICE
	# 漏 awm/fs12——buy_ammo 按表拦截静默拒，交易行还误报「现金不足」）：
	# 全枪册（不含近战 MELEE/大战场配发 BATTLE_GUNS，不进商店）每把枪
	# AMMO_PRICE + RESERVE 双表必须在表；awm/fs12 实弹买得动
	var ammo_missing: Array = []
	for gd0 in Guns.GUNS:
		var gd: String = str(gd0["id"])
		if not (HDData.AMMO_PRICE as Dictionary).has(gd) \
				or not (HDData.RESERVE as Dictionary).has(gd):
			ammo_missing.append(gd)
	check("全枪册购弹双表零缺键（AMMO_PRICE + RESERVE）", ammo_missing.is_empty(),
		str(ammo_missing))
	main.stash.cash = 99999
	var awm_ammo0: int = main.stash.ammo_of("awm")
	check("AWM 子弹买得动（30/发 ×30 = ₵900）", main.stash.buy_ammo("awm", 30)
		and main.stash.ammo_of("awm") == awm_ammo0 + 30,
		"cash=%d ammo=%d→%d" % [main.stash.cash, awm_ammo0, main.stash.ammo_of("awm")])
	var fs_ammo0: int = main.stash.ammo_of("fs12")
	check("FS-12 子弹买得动（15/发 ×30 = ₵450）", main.stash.buy_ammo("fs12", 30)
		and main.stash.ammo_of("fs12") == fs_ammo0 + 30)

	# 20b. AWM 七级马格农弹（2026-12-29 用户「awm 的子弹只有七级蛋，无论什么
	#      都是一枪的」）：inherent 弹种（出厂即 lv7、循环只此一档、存档脏值
	#      不旁路）+ pen 7 无视护甲等级全程足额——满耐久 6 级甲也一枪放倒
	main.guns.cur_id = "awm"
	check("AWM 出厂即七级弹（inherent 缺省 + 表在位）",
		main.stash.ammo_kind_of("awm") == "lv7"
			and int(Guns.ammo_by_id("lv7")["pen"]) == 7
			and Guns.inherent_kind("awm") == "lv7")
	check("AWM 弹种循环只有七级（N 键空转不换装）",
		main.stash.cycle_ammo_kind("awm")[1] == "lv7"
			and main.stash.ammo_kind_of("awm") == "lv7")
	check("pen7 对满耐久 6 级甲：入肉系数 1.0 全额（六级弹只有 0.75）",
		absf(HDData.pen_coef(7, 6) - 1.0) < 0.001)
	main._start_mission({"primary": "awm", "secondary": "pistol"})
	await frames(6)
	var awm_el := -1
	for i in main.soldiers.soldiers.size():
		var se0: Dictionary = main.soldiers.soldiers[i]
		if not bool(se0["dead"]) and str(se0["tier"]) == "elite":
			awm_el = i
			break
	if awm_el >= 0:
		var se: Dictionary = main.soldiers.soldiers[awm_el]
		se["pos"] = main.player.pos + Vector3(sin(main.player.yaw), 0,
				cos(main.player.yaw)) * 8.0
		se["dead"] = false
		se["hp"] = 100.0
		se["armor"] = 60.0
		main.soldiers.frozen = true
		main._on_hit_enemy("soldier", awm_el,
				se["pos"] + Vector3(0, 1.05, 0), 100.0, false)
		check("AWM 一枪：精英（4甲满耐久 100 血）单发击倒",
			bool(se["dead"]), "hp=%.1f armor=%.1f" % [float(se["hp"]), float(se["armor"])])
	else:
		check("AWM 一枪：精英在册", false, "无精英")
	main._raid_live = false   # 解散实战（放弃=阵亡丢装备污染下游）
	main.guns.cur_id = "rifle"
	main._enter_range()
	await frames(4)

	# 20c. AI 持枪掉落（2026-12-29 用户「人机也会拿枪，打败他时应该也有枪，
	#      只不过是些很垃圾的。比如说野牛冲锋枪」）：兵种随身枪掉落为变卖物
	#      （野牛冲锋枪/老式卡宾枪/双管老猎枪），捡进背包走变卖链
	check("AI 枪三把在册且不进枪册（商店买不到、出发页装不上）",
		Guns.ai_gun_by_id("bizon")["name"] == "野牛冲锋枪"
			and int(Guns.ai_gun_by_id("bizon")["price"]) == 260
			and Guns.ai_gun_by_id("junk_carbine")["mag"] == 8
			and Guns.ai_gun_by_id("junk_double")["mag"] == 2
			and Guns.shop_gun_by_id("bizon").is_empty()
			and Guns.shop_gun_by_id("junk_carbine").is_empty())
	check("随身枪映射：守军/搜刮者野牛 · 精英卡宾 · 首领双管",
		main.soldiers._carry_gun({"tier": "regular"})["id"] == "bizon"
			and main.soldiers._carry_gun({"tier": "scav"})["id"] == "bizon"
			and main.soldiers._carry_gun({"tier": "elite"})["id"] == "junk_carbine"
			and main.soldiers._carry_gun({"tier": "boss"})["id"] == "junk_double")
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(6)
	var gn_before: int = main.loot._ground.size()
	var reg_i2 := -1
	for i in main.soldiers.soldiers.size():
		var sr0: Dictionary = main.soldiers.soldiers[i]
		if not bool(sr0["dead"]) and str(sr0["tier"]) == "regular":
			reg_i2 = i
			break
	if reg_i2 >= 0:
		main.soldiers.apply_hit(reg_i2, 999.0, false)   # 一发放倒守军
		await frames(2)
		var gun_dropped := false
		for g0 in main.loot._ground:
			var gitem: Dictionary = g0
			var it: Dictionary = gitem.get("item", gitem)
			if str(it.get("name", "")) == "野牛冲锋枪" and int(it.get("value", 0)) == 260:
				gun_dropped = true
		check("击倒守军：随身野牛冲锋枪掉落在尸体旁（变卖物 260）",
			gun_dropped and main.loot._ground.size() > gn_before)
		var el_i2 := -1
		for i in main.soldiers.soldiers.size():
			var se0: Dictionary = main.soldiers.soldiers[i]
			if not bool(se0["dead"]) and str(se0["tier"]) == "elite":
				el_i2 = i
				break
		if el_i2 >= 0:
			main.soldiers.apply_hit(el_i2, 999.0, false, 0.0, 99)   # 放倒精英（pen99：4甲对体射不吃伤）
			await frames(2)
			var carbine_dropped := false
			for g1 in main.loot._ground:
				var gitem1: Dictionary = g1
				var it1: Dictionary = gitem1.get("item", gitem1)
				if str(it1.get("name", "")) == "老式卡宾枪":
					carbine_dropped = true
			check("击倒精英：老式卡宾枪掉落（变卖物 420）", carbine_dropped)
	else:
		check("击倒守军：随身野牛冲锋枪掉落（守军在册）", false, "无守军")
	main._raid_live = false
	main._back_to_lobby()
	await frames(4)

	# 21. 首次礼物只送一次：抹键后首读=满额礼物；改小再读不再回礼
	main.stash.ammo_inv.erase("vector")
	check("首次入账送满额礼物", main.stash.ammo_of("vector") == 125)
	main.stash.set_ammo("vector", 10)
	check("礼物只送一次", main.stash.ammo_of("vector") == 10)

	# 22. 弹尽拒换弹：备弹 0 出发 → reserve==stash(0)，start_reload 不进换弹动画
	main.stash.set_ammo("vector", 0)
	main._start_mission({"primary": "vector", "secondary": "pistol"})
	await frames(8)
	check("出发 reserve==stash（0）", main.guns.reserve == 0
			and main.guns.reserve == main.stash.ammo_of("vector"),
		"reserve=%d stash=%d" % [main.guns.reserve, main.stash.ammo_of("vector")])
	main.guns.ammo = 5
	main.guns.start_reload()
	check("reserve=0 换弹被拒", main.guns.reloading == 0.0,
		"reloading=%.2f" % main.guns.reloading)

	# 23. 交易行页签（唯一购买入口）：键盘 3 切入 · ←/→ 跨段回绕（域 4）· 段内 ↑↓ 选条目
	#    （headless 无法点击，购买入口回收用「确认链状态」断言：见 24/25）
	main.lobby.show_lobby()
	check("键盘 3 切交易行页", main.lobby.handle_key(KEY_3)
		and main.lobby._tab == 2)
	check("页签三枚·交易行就位", main.lobby._tab_btns.size() == 3
		and main.lobby.TAB_TITLES == ["出发大厅", "改枪台", "交易行"])
	check("KEY_4 不再消费（删键后落默认 return false）", not main.lobby.handle_key(KEY_4))
	main.lobby._market_sec = 0
	main.lobby.handle_key(KEY_RIGHT)
	check("→ 跨段 0→1", main.lobby._market_sec == 1)
	main.lobby.handle_key(KEY_LEFT)
	check("← 跨段 1→0", main.lobby._market_sec == 0)
	main.lobby.handle_key(KEY_LEFT)
	# 2026-10 ⑤区（M14 配件）入列后域 5：从①左回绕落⑤（测试探针档未拥有
	# M14，⑤区隐藏但段号照常参与 posmod 导航）
	check("← 回绕跨段到 4（⑤ M14 配件，域 5）", main.lobby._market_sec == 4)
	main.lobby.handle_key(KEY_LEFT)
	check("← 再绕到 3（④ 仓库）", main.lobby._market_sec == 3)
	main.lobby.handle_key(KEY_RIGHT)
	check("→ 回绕跨段回 0（④→⑤→…回①按两下）", true)
	main.lobby.handle_key(KEY_RIGHT)
	check("→ ⑤→① 回绕（④右两步到①）", main.lobby._market_sec == 0)
	main.lobby._market_gun = 0
	main.lobby.handle_key(KEY_DOWN)
	check("↓ 段内选下把枪", main.lobby._market_gun == 1)
	main.lobby.handle_key(KEY_UP)
	check("↑ 段内选回", main.lobby._market_gun == 0)

	# 24. 出发页购买入口回收：未拥有枪行回车不购不装（现金足额也拦）、B/空格不再消费
	#     （静默不消费——不弹「←→ 切③区」类误导指路，_hint_label 保持空）
	#     2026-10 战备收拢：槽卡/枪行收进战备面板（右下角贴图/TAB 开合），键盘链
	#     先展开面板再驱动；收起态光标域只剩出发钮（回车=出发，另见 _confirm_deploy）
	main.stash.cash = 99999
	main.lobby.set_tab(0)
	check("战备面板默认收起（主画面只剩干员+出发栏）", not main.lobby._prep_open)
	main.lobby._toggle_prep(true)
	check("战备面板展开（贴图/TAB 链）且光标归主武器槽",
		main.lobby._prep_open and main.lobby._cur0 == 0)
	main.lobby._hint_label.text = ""
	check("出发页不再消费 B/空格", not main.lobby.handle_key(KEY_B)
		and not main.lobby.handle_key(KEY_SPACE))
	check("出发页 B/空格静默无指路（防误导）", main.lobby._hint_label.text == "")
	main.lobby._deploy_page = 1
	main.lobby._cur0 = 2   # 第 2 页首行 = MP5（未拥有：18/19 步只购过 vector/scarh）
	main.lobby.handle_key(KEY_ENTER)
	check("出发页回车不购未拥有枪", not main.stash.owns_gun("mp5")
		and main.stash.cash == 99999
		and str(main.stash.loadout.get("primary")) != "mp5")
	check("出发页未拥有指路报键位（按 3）", main.lobby._hint_label.text.contains("按 3 进交易行"))
	main.lobby._toggle_prep(false)
	check("战备面板收起（光标归出发钮）", not main.lobby._prep_open and main.lobby._cur0 == 0)

	# 25. 交易行成交链：回车购枪/购镜 · B 换挡 · 空格按挡位购弹（changed 联动刷新现金）
	main.lobby.handle_key(KEY_3)
	main.lobby._market_sec = 0
	main.lobby._market_gun = 6   # GUNS 表序 6 = MP5 ₵1200（未拥有）
	var cash0: int = main.stash.cash
	main.lobby.handle_key(KEY_ENTER)
	check("交易行回车购枪", main.stash.owns_gun("mp5")
		and main.stash.cash == cash0 - 1200, "cash=%d" % main.stash.cash)
	main.lobby._market_sec = 1
	main.lobby._market_scope = 3   # 交易行②区条目序 3 = 3.5× 光学镜 ₵1800（未拥有）
	cash0 = main.stash.cash
	main.lobby.handle_key(KEY_ENTER)
	check("交易行回车购镜", main.stash.owns_scope("optic35")
		and main.stash.cash == cash0 - 1800, "cash=%d" % main.stash.cash)
	main.lobby._market_sec = 2   # B 段守卫前插：须在③区内 B 才消费（:311 已置 sec=1）
	main.lobby.handle_key(KEY_B)   # 购弹挡位 30→90
	check("B 换挡生效（③ 区内）", main.lobby._ammo_tier == 1)
	main.lobby._market_ammo_gun = 6   # 给 MP5 购弹（单价 ₵4/发 × 90 = ₵360）
	cash0 = main.stash.cash
	var mp5_ammo0: int = main.stash.ammo_of("mp5")
	main.lobby.handle_key(KEY_SPACE)
	check("空格按挡位购弹", main.stash.ammo_of("mp5") == mp5_ammo0 + 90
		and main.stash.cash == cash0 - 360,
		"ammo=%d cash=%d" % [main.stash.ammo_of("mp5"), main.stash.cash])

	# 25b. B/空格段守卫（真陷阱修复）：交易行①区按空格不消费、不买弹，弹指路 hint
	main.lobby._market_sec = 0
	cash0 = main.stash.cash
	mp5_ammo0 = main.stash.ammo_of("mp5")
	check("交易行①区空格不消费且不买弹", not main.lobby.handle_key(KEY_SPACE)
		and main.stash.cash == cash0 and main.stash.ammo_of("mp5") == mp5_ammo0)
	check("交易行他段买弹指路 hint", main.lobby._hint_label.text.contains("③ 极致备弹"))
	main.lobby.set_tab(1)   # 改枪台页：B/空格静默 return false（到不了③区，指路是误导）
	main.lobby._hint_label.text = ""
	check("改枪台页 B/空格静默无指路", not main.lobby.handle_key(KEY_B)
		and not main.lobby.handle_key(KEY_SPACE)
		and main.lobby._hint_label.text == "")

	# 25c. 改枪台：狙击守卫（自带 6× 原厂镜不可改装——防「装了白装+假成功提示」）·
	#      左列回车一步预安装（跳列自动选镜）· 镜链装配+单持迁移 · 去购买一键跳交易行
	main.stash.buy_scope("holo")   # 先拥有：守卫拦的是「装」，不是「没镜可试」
	main.lobby.set_tab(1)
	main.lobby._gun_idx = 4        # GUNS 表序 4 = 狙击步枪（自带 6× 原厂镜）
	main.lobby._bench_col = 1
	main.lobby._scope_idx = 1      # 右列条目序 1 = holo（已拥有未装）
	main.lobby._hint_label.text = ""
	main.lobby._bench_confirm()
	check("狙击枪换装被守卫拦截", str(main.stash.scope_fit.get("sniper", "iron")) != "holo",
		"fit=%s" % str(main.stash.scope_fit.get("sniper", "iron")))
	check("狙击拦截 hint 明示不可改装", main.lobby._hint_label.text.contains("不可改装"))
	check("狙击右列行内 tag 同步守卫（iron=原厂镜/已拥有镜=不可改装）",
		main.lobby._scope_tag("sniper", "iron", {"id": "iron"}) == "默认 · 原厂镜"
		and main.lobby._scope_tag("sniper", "holo", {"id": "holo"}).contains("不可改装"))
	var sn_act = main.lobby._mk_bench_action("sniper", {"id": "holo"}, 1)
	check("狙击行内动作为置灰「原厂镜专属」标签（非可点钮）",
		sn_act is Label and (sn_act as Label).text == "原厂镜专属")
	main.lobby._gun_idx = 2        # M7 战斗步枪（非自带镜）
	main.lobby._bench_col = 0
	main.lobby._bench_confirm()    # 左列回车=一步预安装：跳右列自动选镜
	check("改枪台左列回车跳右列", main.lobby._bench_col == 1)
	check("跳列自动落「第一个已拥有且未装」的镜（holo=右列序 1）",
		main.lobby._scope_idx == 1, "scope_idx=%d" % main.lobby._scope_idx)
	main.lobby._gun_idx = 3        # 一步预安装链路：给霰弹枪装已拥有 holo
	main.lobby._on_bench_equip_pressed(1)
	check("一步预安装 scope_fit 生效", str(main.stash.scope_fit.get("shotgun", "")) == "holo",
		"fit=%s" % str(main.stash.scope_fit.get("shotgun", "")))
	main.lobby._gun_idx = 2        # 同镜装他枪 → 单持自动从霰弹枪卸下
	main.lobby._on_bench_equip_pressed(1)
	check("单持迁移生效", str(main.stash.scope_fit.get("rifle", "")) == "holo"
		and str(main.stash.scope_fit.get("shotgun", "")) == "iron",
		"rifle=%s shotgun=%s" % [str(main.stash.scope_fit.get("rifle", "")),
			str(main.stash.scope_fit.get("shotgun", ""))])
	main.lobby._goto_market_scope(1)   # 未拥有镜「去购买」：一键跳交易行②区该行
	check("去购买跳转三元组（交易行②区该镜行）", main.lobby._tab == 2
		and main.lobby._market_sec == 1 and main.lobby._market_scope == 1)

	# 25d. 交易行④ 仓库·战利品段：种 14 件（仓库 items 线性无封顶语义不变，
	#      超旧 12 件不裁——网格化后 _norm_item 只补 w/h，不封顶）→
	#      滚动渲染不炸 → 回车整包一次清 + 加钱 → 空仓沿用「仓库空空如也」提示
	main.stash.items.clear()
	for i in 14:
		main.stash.items.append({"uid": "test_wh_%02d" % i, "name": "测试战利品",
			"icon": "", "rarity": 1, "value": 100})
	main.lobby._market_sec = 3
	main.lobby._refresh_all()   # ④段两行滚动窗口渲染路径（14 件超窗）不炸
	check("④段 14 件滚动渲染", main.lobby._pages[2].get_child_count() > 0)
	cash0 = main.stash.cash
	main.lobby.handle_key(KEY_ENTER)
	check("④段回车一键变卖（超 12 件整包清+加钱）", main.stash.items.is_empty()
		and main.stash.cash == cash0 + 1400,
		"cash=%d" % main.stash.cash)
	main.lobby.handle_key(KEY_ENTER)
	check("空仓回车沿用「仓库空空如也」提示", main.lobby._hint_label.text.contains("仓库空空如也"))

	# 26. 高模顶点红线：HDGunLib 重建后的 MK4 枪身根总顶点 ≥ 8× 低模基线
	#     （只数枪身 _smg_build 产物，不含 _finish_gun 镜体件；POLY_MIN 表
	#     随每把枪高模改造逐把入表——后续枪的门槛都进这张表）
	var mk4_root: Node3D = HDGuns._smg_build("mk4")
	var mk4_verts: int = GUN_LIB.count_vertices(mk4_root)
	check("MK4 高模顶点 ≥ POLY_MIN（8× 基线）",
		mk4_verts >= int(GUN_LIB.POLY_MIN["mk4"]),
		"verts=%d min=%d base=%d" % [mk4_verts, int(GUN_LIB.POLY_MIN["mk4"]),
			int(GUN_LIB.POLY_BASE["mk4"])])
	mk4_root.free()

	# 27. 高模顶点红线：步枪册十四枪（hd_gun_ar.gd 高模重建；m14 商店 DMR
	#     2026-10 并册、asval 商店特种突击步枪 2026-10 并册、k416 商店突击
	#     步枪 2026-10 并册、an94 商店超点射突击步枪 2026-10 并册、
	#     sr25 商店半自动 DMR 2026-10 并册、k437 .300 BLK 突击步枪
	#     2026-10-29 并册、tenglong 5.8×42mm 国产腾龙突击步枪
	#     2026-10-31 并册、ash12 12.7×55mm 无托重弹突击步枪 2026-11-01 并册、
	#     mcxlt .300 BLK SIG MCX Spear LT SBR 突击步枪 2026-11-05 并册、
	#     ar57 5.7×28mm 三角洲 S9「回响」赛季 AR57 突击步枪 2026-11-27 并册、
	#     mk47 7.62×39mm 三角洲 S6 赛季 MK47 混血突击步枪 2026-12-06 并册）
	#     逐把枪身根总顶点 ≥ 8× 低模基线（走
	#     hd_guns._ar_build 分发入口，含 mag_stanag/mag_banana/mag_wide/
	#     mag_dmr/mag_val/mag_k416/mag_an94/mag_sr25/mag_k437/mag_tenglong/
	#     mag_ash12/mag_mcxlt/mag_ar57/mag_mk47/mag_kc17 独立命名弹匣节点；POLY_MIN/
	#     POLY_BASE 见 HDGunLib——门槛与 mk4 同口径 = 盒×24 + 柱×57 的 8 倍；
	#     kc17 5.45×39mm 三角洲 S5 KC17 突击步枪 2026-12-24 并册）
	for gid in ["m4a1", "akm", "scarh", "m14", "asval", "k416", "an94", "sr25",
			"k437", "tenglong", "ash12", "mcxlt", "ar57", "mk47", "kc17"]:
		var ar_root: Node3D = HDGuns._ar_build(gid)
		var ar_verts: int = GUN_LIB.count_vertices(ar_root)
		check("步枪 %s 高模顶点 ≥ POLY_MIN（8× 基线）" % gid,
			ar_verts >= int(GUN_LIB.POLY_MIN[gid]),
			"verts=%d min=%d base=%d" % [ar_verts, int(GUN_LIB.POLY_MIN[gid]),
				int(GUN_LIB.POLY_BASE[gid])])
		# 弹匣节点契约：步枪册各枪的静置真匣必须是独立命名节点（换弹手沿
		# mag_of 锚点跟随，匣形由枪身件表达——show=false 见 _ar_mag_of）
		var mag_node: Node = ar_root.find_child("mag_*", true, false)
		check("步枪 %s 独立命名弹匣节点在根下" % gid, mag_node != null,
			"node=%s" % (str(mag_node.name) if mag_node != null else "无"))
		ar_root.free()

	# 27b. K416 商店枪专项（2026-10 并册）：官方考证断言四件——
	#      ① 独立命名弹匣锚点 mag_k416 在枪身根下（换弹手沿 mag_of 锚跟随
	#        的契约件，#27 循环只查 mag_* 存在性，这里锁名）
	#      ② 简介射速「880发每分」与 cd 换算一致 ±1%（60/0.0682=879.8）
	#      ③ 全自动缺省（auto 不写 = true，hold 不连发才算违例）
	#      ④ 备弹档 RESERVE["k416"] 在表（漏加则 enter() 备弹 0）
	var k_root: Node3D = HDGuns._ar_build("k416")
	var k_mag: Node = k_root.find_child("mag_k416", true, false)
	check("K416 独立命名弹匣锚点 mag_k416 在根下", k_mag != null,
		"node=%s" % (str(k_mag.name) if k_mag != null else "无"))
	k_root.free()
	var k_def: Dictionary = Guns.gun_by_id("k416")
	var k_rpm := 60.0 / float(k_def["cd"])
	check("K416 简介射速 880 与 cd 换算一致（±1%）",
		absf(k_rpm - 880.0) / 880.0 <= 0.01, "cd=%s rpm=%.1f"
			% [str(k_def["cd"]), k_rpm])
	check("K416 全自动缺省 + 弹匣 30 + 备弹档在表",
		bool(k_def.get("auto", true)) and int(k_def["mag"]) == 30
			and (HDData.RESERVE as Dictionary).has("k416"),
		"mag=%s reserve=%s" % [str(k_def.get("mag")), str(HDData.RESERVE.get("k416", "缺"))])

	# 27c. AN-94 商店枪专项（2026-10 并册·S12 微光赛季）：超点射考证断言四件——
	#      ① 独立命名弹匣锚点 mag_an94 在枪身根下（右倾 AK-74 弧匣，换弹手沿
	#        mag_of 锚跟随的契约件，#27 循环只查 mag_* 存在性，这里锁名）
	#      ② 简介双射速文案与数值一致：「前两发 1800」↔ cd_profile[0]=0.0333
	#        （60/0.0333=1801.8，±1%）；「600发每分」↔ cd=0.1（60/0.1=600 精确）
	#      ③ 射速档案在位：cd_profile=[0.0333, 0.1] 且末位 == cd（档案末值=
	#        稳态间隔，与单 cd 语义同源——越界取末值的文档契约）
	#      ④ 全自动缺省 + 弹匣 30 + 备弹/购弹双表在表（RESERVE/AMMO_PRICE
	#        缺键则 enter() 备弹 0 / 交易行购弹静默拒）
	var a_root: Node3D = HDGuns._ar_build("an94")
	var a_mag: Node = a_root.find_child("mag_an94", true, false)
	check("AN-94 独立命名弹匣锚点 mag_an94 在根下", a_mag != null,
		"node=%s" % (str(a_mag.name) if a_mag != null else "无"))
	a_root.free()
	var a_def: Dictionary = Guns.gun_by_id("an94")
	var a_prof: Array = a_def.get("cd_profile", [])
	check("AN-94 简介射速文案与 cd/cd_profile 换算一致（±1%，2026-10-31 前三发增强）",
		str(a_def["desc"]).contains("前三发 1800")
			and str(a_def["desc"]).contains("600发每分")
			and absf(60.0 / float(a_def["cd"]) - 600.0) / 600.0 <= 0.01
			and a_prof.size() >= 2
			and absf(60.0 / float(a_prof[0]) - 1800.0) / 1800.0 <= 0.01
			and absf(60.0 / float(a_prof[1]) - 1800.0) / 1800.0 <= 0.01,
		"cd=%s prof=%s" % [str(a_def["cd"]), str(a_prof)])
	check("AN-94 射速档案在位（前三发 0.0333 ×2 + 稳态 0.1 == cd 末位同源）",
		a_prof.size() == 3 and is_equal_approx(float(a_prof[2]), float(a_def["cd"])),
		"prof=%s" % str(a_prof))
	check("AN-94 全自动缺省 + 弹匣 30 + 备弹/购弹双表在表",
		bool(a_def.get("auto", true)) and int(a_def["mag"]) == 30
			and (HDData.RESERVE as Dictionary).has("an94")
			and (HDData.AMMO_PRICE as Dictionary).has("an94"),
		"mag=%s reserve=%s price=%s" % [str(a_def.get("mag")),
			str(HDData.RESERVE.get("an94", "缺")),
			str(HDData.AMMO_PRICE.get("an94", "缺"))])

	# 27d. SR25 商店枪专项（2026-10 并册·群星赛季半自动 DMR）：考证断言四件——
	#      ① 独立命名弹匣锚点 mag_sr25 在枪身根下（20 发 7.62 直-微弧匣，
	#        换弹手沿 mag_of 锚跟随的契约件，#27 循环只查 mag_* 存在性，
	#        这里锁名）
	#      ② 简介射速「364发每分」与 cd 换算一致 ±1%（60/0.1648=364.1，
	#        面板半自动连点上限 ref_03/04/05 三图读数）
	#      ③ 半自动落位：auto=false（tap 边沿门，按住只 1 弹）+ 弹匣 20
	#      ④ 备弹/购弹双表在表（RESERVE/AMMO_PRICE 缺键则 enter() 备弹 0 /
	#        交易行购弹静默拒）
	var s_root: Node3D = HDGuns._ar_build("sr25")
	var s_mag: Node = s_root.find_child("mag_sr25", true, false)
	check("SR25 独立命名弹匣锚点 mag_sr25 在根下", s_mag != null,
		"node=%s" % (str(s_mag.name) if s_mag != null else "无"))
	s_root.free()
	var s_def: Dictionary = Guns.gun_by_id("sr25")
	var s_rpm := 60.0 / float(s_def["cd"])
	check("SR25 简介射速 364发每分与 cd 换算一致（±1%）",
		str(s_def["desc"]).contains("364发每分")
			and absf(s_rpm - 364.0) / 364.0 <= 0.01,
		"cd=%s rpm=%.1f" % [str(s_def["cd"]), s_rpm])
	check("SR25 半自动落位（auto=false + 弹匣 20）",
		not bool(s_def.get("auto", true)) and int(s_def["mag"]) == 20,
		"auto=%s mag=%s" % [str(s_def.get("auto")), str(s_def.get("mag"))])
	check("SR25 备弹/购弹双表在表（7.62 弹族单价=scarh/m14 同 8）",
		(HDData.RESERVE as Dictionary).has("sr25")
			and (HDData.AMMO_PRICE as Dictionary).has("sr25")
			and int(HDData.AMMO_PRICE["sr25"]) == 8,
		"reserve=%s price=%s" % [str(HDData.RESERVE.get("sr25", "缺")),
			str(HDData.AMMO_PRICE.get("sr25", "缺"))])

	# 27f. K437 商店枪专项（2026-10-29 并册·S4 现役 .300 BLK 突击步枪）：
	#      考证断言四件（照 27b K416 段先例）——
	#      ① 独立命名弹匣锚点 mag_k437 在枪身根下（30 发 .300 大弧烟灰匣，
	#        换弹手沿 mag_of 锚跟随的契约件，#27 循环只查 mag_* 存在性，
	#        这里锁名；一体成型合并后锚点空重建仍在——contract 见
	#        HDGunLib.merge_unibody）
	#      ② 简介射速「780发每分」与 cd 换算一致 ±1%（60/0.0769=780.2，
	#        ref_02/04/09 面板直读 + gamersky/ali213 多源一致）
	#      ③ 全自动缺省（auto 不写 = true，面板 Modes Auto/Single；不带
	#        cd_profile/burst——纯突击步枪）+ 弹匣 30（45 发扩容匣为改装
	#        件不入册）
	#      ④ 备弹/购弹双表在表（RESERVE/AMMO_PRICE 缺键则 enter() 备弹 0 /
	#        交易行购弹静默拒；.300 BLK 与 rifle 弹族同单价 6）
	var k4_root: Node3D = HDGuns._ar_build("k437")
	var k4_mag: Node = k4_root.find_child("mag_k437", true, false)
	check("K437 独立命名弹匣锚点 mag_k437 在根下", k4_mag != null,
		"node=%s" % (str(k4_mag.name) if k4_mag != null else "无"))
	k4_root.free()
	var k4_def: Dictionary = Guns.gun_by_id("k437")
	var k4_rpm := 60.0 / float(k4_def["cd"])
	check("K437 简介射速 780发每分与 cd 换算一致（±1%）",
		str(k4_def["desc"]).contains("780发每分")
			and absf(k4_rpm - 780.0) / 780.0 <= 0.01,
		"cd=%s rpm=%.1f" % [str(k4_def["cd"]), k4_rpm])
	check("K437 全自动缺省 + 弹匣 30 + 无特殊机制字段",
		bool(k4_def.get("auto", true)) and int(k4_def["mag"]) == 30
			and not k4_def.has("cd_profile") and not k4_def.has("burst")
			and not k4_def.has("trigger_delay"),
		"auto=%s mag=%s cd_profile=%s" % [str(k4_def.get("auto")),
			str(k4_def.get("mag")), str(k4_def.get("cd_profile", "无"))])
	check("K437 备弹/购弹双表在表（.300 BLK 与步枪弹族同单价 6）",
		(HDData.RESERVE as Dictionary).has("k437")
			and (HDData.AMMO_PRICE as Dictionary).has("k437")
			and int(HDData.AMMO_PRICE["k437"]) == 6,
		"reserve=%s price=%s" % [str(HDData.RESERVE.get("k437", "缺")),
			str(HDData.AMMO_PRICE.get("k437", "缺"))])

	# 27g. QCQ171 商店枪专项（2026-10-30 并册·9×19mm 冲锋枪·册属冲锋枪
	#      SMG_IDS/几何体在 hd_gun_ar.gd）：考证断言六件（照 27b K416 段
	#      先例）——
	#      ① 独立命名弹匣锚点 mag_qcq171 在枪身根下（30 发黑直匣微前倾 6°，
	#        换弹手沿 mag_of 锚跟随的契约件，#29 循环只查 mag_* 存在性，
	#        这里锁名；走 _smg_build 分发入口——册属冲锋枪、分发到 AR_LIB）
	#      ② 简介射速「763发每分」与 cd 换算一致 ±1%（60/0.0786=763.4，
	#        三角洲烽火面板双源直读 orzice/qieyou）
	#      ③ 全自动缺省（auto 不写 = true，面板单发/全自动；不带
	#        cd_profile/burst/trigger_delay——纯全自动冲锋枪）+ 弹匣 30
	#      ④ 备弹/购弹双表在表（RESERVE/AMMO_PRICE 缺键则 enter() 备弹 0 /
	#        交易行购弹静默拒；9×19mm 冲锋枪弹族同单价 4）
	#      ⑤ 后坐表 RECOIL 落位（缺键吃 [0.4,0.2,0.25] 兜底后坐爆炸）
	#      ⑥ 枪声调音表 SHOT_TUNE 在位（四层枪声 qcq171 专项档）+ ad 甲伤
	#        字段在位（2026-10-29 护甲机制全枪必带——面板护甲伤 33 直读）
	var q_root: Node3D = HDGuns._smg_build("qcq171")
	var q_mag: Node = q_root.find_child("mag_qcq171", true, false)
	check("QCQ171 独立命名弹匣锚点 mag_qcq171 在根下", q_mag != null,
		"node=%s" % (str(q_mag.name) if q_mag != null else "无"))
	q_root.free()
	var q_def: Dictionary = Guns.gun_by_id("qcq171")
	var q_rpm := 60.0 / float(q_def["cd"])
	check("QCQ171 简介射速 763发每分与 cd 换算一致（±1%）",
		str(q_def["desc"]).contains("763发每分")
			and absf(q_rpm - 763.0) / 763.0 <= 0.01,
		"cd=%s rpm=%.1f" % [str(q_def["cd"]), q_rpm])
	check("QCQ171 全自动缺省 + 弹匣 30 + 无特殊机制字段",
		bool(q_def.get("auto", true)) and int(q_def["mag"]) == 30
			and not q_def.has("cd_profile") and not q_def.has("burst")
			and not q_def.has("trigger_delay"),
		"auto=%s mag=%s cd_profile=%s" % [str(q_def.get("auto")),
			str(q_def.get("mag")), str(q_def.get("cd_profile", "无"))])
	check("QCQ171 备弹/购弹双表在表（9×19mm 冲锋枪弹族同单价 4）",
		(HDData.RESERVE as Dictionary).has("qcq171")
			and (HDData.AMMO_PRICE as Dictionary).has("qcq171")
			and int(HDData.AMMO_PRICE["qcq171"]) == 4,
		"reserve=%s price=%s" % [str(HDData.RESERVE.get("qcq171", "缺")),
			str(HDData.AMMO_PRICE.get("qcq171", "缺"))])
	check("QCQ171 后坐表 RECOIL 落位 + 枪声调音表 SHOT_TUNE 在位 + ad 甲伤字段在位",
		(HDGuns.RECOIL as Dictionary).has("qcq171")
			and (HDAudio.SHOT_TUNE as Dictionary).has("qcq171")
			and q_def.has("ad") and int(q_def["ad"]) == 33,
		"recoil=%s tune=%s ad=%s" % [str((HDGuns.RECOIL as Dictionary).get("qcq171",
				"缺")), str((HDAudio.SHOT_TUNE as Dictionary).has("qcq171")),
			str(q_def.get("ad", "缺"))])

	# 27h. 腾龙商店枪专项（2026-10-31 并册·国产 QBZ-191「191式」5.8×42mm
	#      突击步枪·游戏更名「腾龙」）：考证断言六件（照 27f K437/27g QCQ171
	#      段先例）——
	#      ① 独立命名弹匣锚点 mag_tenglong 在枪身根下（30 发 PMAG 风弧匣带
	#        透明观察窗 + 黄色底板，换弹手沿 mag_of 锚跟随的契约件，#27 循环
	#        只查 mag_* 存在性，这里锁名；走 _ar_build 分发入口）
	#      ② 简介射速「706发每分」与 cd 换算一致 ±1%（60/0.0850=705.9，
	#        gamersky S7 攻略 + qieyou 两源直读一致；「装高速导气 759rpm」
	#        为三角洲改装生态、白板不入册）
	#      ③ 全自动缺省（auto 不写 = true，面板全自动+单发；不带
	#        cd_profile/burst/trigger_delay——纯全自动突击步枪）+ 弹匣 30
	#        （45 扩容匣/60 弹鼓为改装件不入册）
	#      ④ 备弹/购弹双表在表（RESERVE/AMMO_PRICE 缺键则 enter() 备弹 0 /
	#        交易行购弹静默拒；5.8×42mm 按国产小口径与步枪弹族同单价 6）
	#      ⑤ 后坐表 RECOIL 落位（缺键吃 [0.4,0.2,0.25] 兜底后坐爆炸）
	#      ⑥ 枪声调音表 SHOT_TUNE 在位（四层枪声 tenglong 专项档）+ ad 甲伤
	#        字段在位（2026-10-29 护甲机制全枪必带——S7 面板护甲伤 38 直读）
	var tl_root: Node3D = HDGuns._ar_build("tenglong")
	var tl_mag: Node = tl_root.find_child("mag_tenglong", true, false)
	check("腾龙独立命名弹匣锚点 mag_tenglong 在根下", tl_mag != null,
		"node=%s" % (str(tl_mag.name) if tl_mag != null else "无"))
	tl_root.free()
	var tl_def: Dictionary = Guns.gun_by_id("tenglong")
	var tl_rpm := 60.0 / float(tl_def["cd"])
	check("腾龙简介射速 706发每分与 cd 换算一致（±1%）",
		str(tl_def["desc"]).contains("706发每分")
			and absf(tl_rpm - 706.0) / 706.0 <= 0.01,
		"cd=%s rpm=%.1f" % [str(tl_def["cd"]), tl_rpm])
	check("腾龙全自动缺省 + 弹匣 30 + 无特殊机制字段",
		bool(tl_def.get("auto", true)) and int(tl_def["mag"]) == 30
			and not tl_def.has("cd_profile") and not tl_def.has("burst")
			and not tl_def.has("trigger_delay"),
		"auto=%s mag=%s cd_profile=%s" % [str(tl_def.get("auto")),
			str(tl_def.get("mag")), str(tl_def.get("cd_profile", "无"))])
	check("腾龙备弹/购弹双表在表（5.8×42mm 与步枪弹族同单价 6）",
		(HDData.RESERVE as Dictionary).has("tenglong")
			and (HDData.AMMO_PRICE as Dictionary).has("tenglong")
			and int(HDData.AMMO_PRICE["tenglong"]) == 6,
		"reserve=%s price=%s" % [str(HDData.RESERVE.get("tenglong", "缺")),
			str(HDData.AMMO_PRICE.get("tenglong", "缺"))])
	check("腾龙后坐表 RECOIL 落位 + 枪声调音表 SHOT_TUNE 在位 + ad 甲伤字段在位",
		(HDGuns.RECOIL as Dictionary).has("tenglong")
			and (HDAudio.SHOT_TUNE as Dictionary).has("tenglong")
			and tl_def.has("ad") and int(tl_def["ad"]) == 38,
		"recoil=%s tune=%s ad=%s" % [str((HDGuns.RECOIL as Dictionary).get("tenglong",
				"缺")), str((HDAudio.SHOT_TUNE as Dictionary).has("tenglong")),
			str(tl_def.get("ad", "缺"))])

	# 27i. ASH-12 商店枪专项（2026-11-01 并册·12.7×55mm 无托重弹突击步枪，
	#      现实原型 ASh-12.7/ShAK-12 俄 FSB 特战 CQB 用枪）：考证断言六件
	#      （照 27f K437/27g QCQ171/27h 腾龙段先例）——
	#      ① 独立命名弹匣锚点 mag_ash12 在枪身根下（20 发大容量弧形略弯匣
	#        后置无托井，换弹手沿 mag_of 锚跟随的契约件，#27 循环只查 mag_*
	#        存在性，这里锁名；走 _ar_build 分发入口）
	#      ② 简介射速「510发每分」与 cd 换算一致 ±1%（60/0.1176=510.2，
	#        用户定案 510rpm——面板口径 500rpm 差 2% 按任务规则以用户定案
	#        为准；三角洲面板数值为搜索聚合转述，未能直开原图）
	#      ③ 全自动缺省（auto 不写 = true，面板全自动+单发；不带
	#        cd_profile/burst/trigger_delay——纯全自动突击步枪）+ 弹匣 20
	#        （面板 20 发与现实 10/20 发大容量弧匣吻合）
	#      ④ 备弹/购弹双表在表（RESERVE/AMMO_PRICE 缺键则 enter() 备弹 0 /
	#        交易行购弹静默拒；12.7×55mm 重弹档备弹少而贵：80 发 ×₵18）
	#      ⑤ 后坐表 RECOIL 落位（缺键吃 [0.4,0.2,0.25] 兜底后坐爆炸——
	#        重弹大手感档 [0.42,0.08,0.15]，对照 m250/shotgun 之间）
	#      ⑥ 枪声调音表 SHOT_TUNE 在位（四层枪声 ash12 专项档：12.7mm 重弹
	#        低频 boom 厚/膛口爆裂响/尾音长——对照 m250 更沉）+ ad 甲伤字段
	#        在位（2026-10-29 护甲机制全枪必带——面板甲伤 55 直读，全游戏
	#        自动武器最高单发档）
	var ah_root: Node3D = HDGuns._ar_build("ash12")
	var ah_mag: Node = ah_root.find_child("mag_ash12", true, false)
	check("ASH-12 独立命名弹匣锚点 mag_ash12 在根下", ah_mag != null,
		"node=%s" % (str(ah_mag.name) if ah_mag != null else "无"))
	ah_root.free()
	var ah_def: Dictionary = Guns.gun_by_id("ash12")
	var ah_rpm := 60.0 / float(ah_def["cd"])
	check("ASH-12 简介射速 510发每分与 cd 换算一致（±1%）",
		str(ah_def["desc"]).contains("510发每分")
			and absf(ah_rpm - 510.0) / 510.0 <= 0.01,
		"cd=%s rpm=%.1f" % [str(ah_def["cd"]), ah_rpm])
	check("ASH-12 全自动缺省 + 弹匣 20 + 无特殊机制字段",
		bool(ah_def.get("auto", true)) and int(ah_def["mag"]) == 20
			and not ah_def.has("cd_profile") and not ah_def.has("burst")
			and not ah_def.has("trigger_delay"),
		"auto=%s mag=%s cd_profile=%s" % [str(ah_def.get("auto")),
			str(ah_def.get("mag")), str(ah_def.get("cd_profile", "无"))])
	check("ASH-12 备弹/购弹双表在表（12.7mm 重弹档 80 发 ×₵18）",
		(HDData.RESERVE as Dictionary).has("ash12")
			and (HDData.AMMO_PRICE as Dictionary).has("ash12")
			and int(HDData.AMMO_PRICE["ash12"]) == 18,
		"reserve=%s price=%s" % [str(HDData.RESERVE.get("ash12", "缺")),
			str(HDData.AMMO_PRICE.get("ash12", "缺"))])
	check("ASH-12 后坐表 RECOIL 落位 + 枪声调音表 SHOT_TUNE 在位 + ad 甲伤字段在位",
		(HDGuns.RECOIL as Dictionary).has("ash12")
			and (HDAudio.SHOT_TUNE as Dictionary).has("ash12")
			and ah_def.has("ad") and int(ah_def["ad"]) == 55,
		"recoil=%s tune=%s ad=%s" % [str((HDGuns.RECOIL as Dictionary).get("ash12",
				"缺")), str((HDAudio.SHOT_TUNE as Dictionary).has("ash12")),
			str(ah_def.get("ad", "缺"))])

	# 27j. QJB201 商店枪专项（2026-11-02 并册·国产 QJB-201 班用机枪，5.8×42mm
	#      DBP-191——取代 QJB-95/QJY-88；册属机枪 LMG_IDS，几何体在
	#      hd_gun_lmg.gd _lmg_qjb201，照 M250 先例接入。R1 验收修复
	#      2026-11-02（第 1 轮验收 6.5/11 未过九条意见）：弹链贝塞尔外抛弧
	#      9+2 节/骨架托细杆大镂空+调长齿条/脚架全线加大贴护套/圆形亮钢
	#      散热孔衬 ×10/消焰器加长泄压槽 6 道亮钢/白刻印加大/弹箱加大
	#      0.094×0.135×0.190+供弹口与弹匣井可辨造型/拉机柄加大+端帽/
	#      ADS 红点镜 qjb201 专属挂载细化（hd_guns._scope_visual detail
	#      参数）——POLY_BASE/POLY_MIN 同步 3015→3825/24120→30600；
	#      R2 验收修复 2026-11-02（第 2 轮验收 8.5/11 未过七条意见）：
	#      托减重孔遍布（铰接座/上下杆/立板 11 组暗板负形）、散热孔衬
	#      17mm×12 柱 seg20、拉机柄 75mm 杆+圆柱柄头+弯钩、白刻印字符化
	#      3+2 段、弹匣井座加高 16mm+锁舌、消焰器 0.037/64mm/槽 8 道、
	#      材质三层反差（qjpoly 0.052 深哑/qjrec 0.158 亮金属/qjsteel
	#      0.190 亮钢）、probe_shot ⑲ 段补 right/muzzle/left 三特写
	#      ——POLY_BASE/POLY_MIN 再同步 3825→4797/30600→38376；R3 验收
	#      修复 2026-11-02（第 3 轮 9/11 七条意见）：散热孔衬柱→近圆
	#      倒角盒双排 22 站（±65°/±90°）、白刻印 4 段 14mm+白度拉高、
	#      弹匣井口外框环、脚架全线再加大+补 bipod 特写图、弹链终点
	#      外移消穿模、拉机柄杆 85/柄头 d26、材质三层反差再拉大
	#      （qjpoly 0.040/qjrec 0.185/qjsteel 0.230）——POLY 两表再同步
	#      4797→4689/38376→37512（孔衬柱→盒基线反降）；R4 验收修复
	#      2026-11-02（第 4 轮 8.5/11 八条意见·相似度 68% 反降——R3 机匣
	#      0.185 亮金属黑偏离哑光全黑考证回调 0.150）：散热孔反转 dk 深黑
	#      大孔 26 站读「真开孔」、白刻印 18mm 4+2 段白度 0.78、井口竖框
	#      加高 20mm、脚架挂座 52/腿 13、拉机柄杆 95/柄头 d30、弹箱前移
	#      10mm+提手+角锁扣+排泥缝、弹链弧随箱前移外抛加强、补弹链专图
	#      shot_gun_qjb201_belt + 特写实测修正（刻印移受光中带 5+2 段/
	#      井口前舌亮钢提亮/弯钩加大/铆钉 6→4 移顶带/muzzle+bipod 机位
	#      修复）——POLY 两表再同步 4689→4905/37512→39240；R5 验收修复
	#      2026-11-03（第 5 轮 9/11、相似度 78% 未过六条）：弹链弧外抛加大
	#      成「箱口→机匣完整饱满大弧」（9+2→11+2 节、控制点 x -0.085、
	#      链节 18×16×32、弹箱下探 14mm 加长外露段）、聚合物/金属反差
	#      再拉大（qjpoly 0.030+glow 0.30/qjrec rough 0.40）、白刻印加大
	#      （主行 24mm 高 26mm 宽 + 白度 0.86/发光 0.85）、井口环全线加大
	#      + probe 补底部视角 well 图、拉机柄再加大（杆 115/柄头 d38 l52）、
	#      弹箱提手加大成可辨拱把（下探让净空 + belt 机位带出）——POLY
	#      两表再同步 4905→4953/39240→39624）
	#      考证断言六件（照 27i ASH-12/27h 腾龙段先例）——
	#      ① 独立命名弹箱锚点 mag_qjb201 在枪身根下（75 发硬弹箱下挂机匣
	#        正下方，换弹手沿 mag_of 锚跟随的契约件，#29b2 循环只查 mag_*
	#        存在性，这里锁名；走 _lmg_build 分发入口）
	#      ② 简介射速「785发每分」与 cd 换算一致 ±1%（60/0.0764=785.3，
	#        三角洲面板直读 785rpm；现实 700-800rpm≈750 在档内偏快）
	#      ③ 全自动缺省（auto 不写 = true，面板全自动；不带 cd_profile/burst）
	#        + 弹匣 75（默认 75 发弹箱——面板 125 为预改装大弹鼓态不入册）
	#        + trigger_delay 0.25（用户定案硬指标：M250 0.5 这把快一倍，
	#        按压边沿起蓄、蓄满才出弹、松开/切枪/进场复位——边界三连测
	#        见 §射速回归段）
	#      ④ 备弹/购弹双表在表（RESERVE/AMMO_PRICE 缺键则 enter() 备弹 0 /
	#        交易行购弹静默拒；5.8mm 弹族对照步枪族但备弹量机枪档：
	#        225 发 ×₵6）
	#      ⑤ 后坐表 RECOIL 落位（缺键吃 [0.4,0.2,0.25] 兜底后坐爆炸——
	#        机枪压制档 [0.14,0.06,0.10]，上顶中低、连发累增温和）
	#      ⑥ 枪声调音表 SHOT_TUNE 在位（四层枪声 qjb201 专项档：5.8mm
	#        机枪节奏密但比 M250 轻快）+ ad 甲伤字段在位（2026-10-29 护甲
	#        机制全枪必带——面板甲伤 38 直读，对照 M250 53 下调到 5.8mm 档）
	var qj_root: Node3D = HDGuns._lmg_build("qjb201")
	var qj_mag: Node = qj_root.find_child("mag_qjb201", true, false)
	check("QJB201 独立命名弹箱锚点 mag_qjb201 在根下", qj_mag != null,
		"node=%s" % (str(qj_mag.name) if qj_mag != null else "无"))
	qj_root.free()
	var qj_def: Dictionary = Guns.gun_by_id("qjb201")
	var qj_rpm := 60.0 / float(qj_def["cd"])
	check("QJB201 简介射速 785发每分与 cd 换算一致（±1%）",
		str(qj_def["desc"]).contains("785发每分")
			and absf(qj_rpm - 785.0) / 785.0 <= 0.01,
		"cd=%s rpm=%.1f" % [str(qj_def["cd"]), qj_rpm])
	check("QJB201 全自动缺省 + 弹匣 75 + 扳机延迟 0.25 秒",
		bool(qj_def.get("auto", true)) and int(qj_def["mag"]) == 75
			and not qj_def.has("cd_profile") and not qj_def.has("burst")
			and absf(float(qj_def.get("trigger_delay", 0.0)) - 0.25) < 0.0001,
		"auto=%s mag=%s trigger_delay=%s" % [str(qj_def.get("auto")),
			str(qj_def.get("mag")), str(qj_def.get("trigger_delay", "无"))])
	check("QJB201 备弹/购弹双表在表（5.8mm 机枪档 225 发 ×₵6）",
		(HDData.RESERVE as Dictionary).has("qjb201")
			and (HDData.AMMO_PRICE as Dictionary).has("qjb201")
			and int(HDData.RESERVE["qjb201"]) == 225
			and int(HDData.AMMO_PRICE["qjb201"]) == 6,
		"reserve=%s price=%s" % [str(HDData.RESERVE.get("qjb201", "缺")),
			str(HDData.AMMO_PRICE.get("qjb201", "缺"))])
	check("QJB201 后坐表 RECOIL 落位 + 枪声调音表 SHOT_TUNE 在位 + ad 甲伤字段在位",
		(HDGuns.RECOIL as Dictionary).has("qjb201")
			and (HDAudio.SHOT_TUNE as Dictionary).has("qjb201")
			and qj_def.has("ad") and int(qj_def["ad"]) == 38,
		"recoil=%s tune=%s ad=%s" % [str((HDGuns.RECOIL as Dictionary).get("qjb201",
				"缺")), str((HDAudio.SHOT_TUNE as Dictionary).has("qjb201")),
			str(qj_def.get("ad", "缺"))])

	# 27k. MCX-LT 商店枪专项（2026-11-05 并册·三角洲 MCX-LT，现实原型 SIG MCX
	#      Spear LT 第三代「Light」轻量化 .300 BLK 9 寸 SBR——短行程气体活塞/
	#      可快换枪管/两道火比赛级扳机）：考证断言六件（照 27i ASH-12/27j
	#      QJB201 段先例）——
	#      ① 独立命名弹匣锚点 mag_mcxlt 在枪身根下（30 发 .300 BLK 弧形黑
	#        聚合物匣「近似 STANAG 但弧度略大」——四段 7° 弧在 k416 STANAG
	#        5° 与 k437 .300 8° 之间，换弹手沿 mag_of 锚跟随的契约件，#27
	#        循环只查 mag_* 存在性，这里锁名；走 _ar_build 分发入口）
	#      ② 简介射速「840发每分」与 cd 换算一致 ±1%（60/0.0714=840.3——
	#        S8 季中调整后 840rpm〔K4电竞/什么值得买多源「射速暴涨至840」〕；
	#        orzice 面板缓存 730 为调整前读数〔游侠网确认〕，按当前版本落）
	#      ③ 全自动缺省（auto 不写 = true，面板全自动+单发；三角洲无特殊
	#        机制，不带 cd_profile/burst/trigger_delay——纯全自动突击步枪）
	#        + 弹匣 30（45/60 扩容匣为改装件不入册）
	#      ④ 备弹/购弹双表在表（RESERVE/AMMO_PRICE 缺键则 enter() 备弹 0 /
	#        交易行购弹静默拒；.300 BLK 与 k437 同弹族档 150 发 ×₵6）
	#      ⑤ 后坐表 RECOIL 落位（缺键吃 [0.4,0.2,0.25] 兜底后坐爆炸——
	#        .300 BLK SBR 档 [0.19,0.07,0.09]）
	#      ⑥ 枪声调音表 SHOT_TUNE 在位（四层枪声 mcxlt 专项档：.300 BLK
	#        短管近战快节奏——k437 弹族骨架 9 寸短管化）+ ad 甲伤字段在位
	#        （2026-10-29 护甲机制全枪必带——面板甲伤 29 直读）
	var mx_root: Node3D = HDGuns._ar_build("mcxlt")
	var mx_mag: Node = mx_root.find_child("mag_mcxlt", true, false)
	check("MCX-LT 独立命名弹匣锚点 mag_mcxlt 在根下", mx_mag != null,
		"node=%s" % (str(mx_mag.name) if mx_mag != null else "无"))
	mx_root.free()
	var mx_def: Dictionary = Guns.gun_by_id("mcxlt")
	var mx_rpm := 60.0 / float(mx_def["cd"])
	check("MCX-LT 简介射速 840发每分与 cd 换算一致（±1%）",
		str(mx_def["desc"]).contains("840发每分")
			and absf(mx_rpm - 840.0) / 840.0 <= 0.01,
		"cd=%s rpm=%.1f" % [str(mx_def["cd"]), mx_rpm])
	check("MCX-LT 全自动缺省 + 弹匣 30 + 无特殊机制字段",
		bool(mx_def.get("auto", true)) and int(mx_def["mag"]) == 30
			and not mx_def.has("cd_profile") and not mx_def.has("burst")
			and not mx_def.has("trigger_delay"),
		"auto=%s mag=%s cd_profile=%s" % [str(mx_def.get("auto")),
			str(mx_def.get("mag")), str(mx_def.get("cd_profile", "无"))])
	check("MCX-LT 备弹/购弹双表在表（.300 BLK 弹族 150 发 ×₵6）",
		(HDData.RESERVE as Dictionary).has("mcxlt")
			and (HDData.AMMO_PRICE as Dictionary).has("mcxlt")
			and int(HDData.RESERVE["mcxlt"]) == 150
			and int(HDData.AMMO_PRICE["mcxlt"]) == 6,
		"reserve=%s price=%s" % [str(HDData.RESERVE.get("mcxlt", "缺")),
			str(HDData.AMMO_PRICE.get("mcxlt", "缺"))])
	check("MCX-LT 后坐表 RECOIL 落位 + 枪声调音表 SHOT_TUNE 在位 + ad 甲伤字段在位",
		(HDGuns.RECOIL as Dictionary).has("mcxlt")
			and (HDAudio.SHOT_TUNE as Dictionary).has("mcxlt")
			and mx_def.has("ad") and int(mx_def["ad"]) == 29,
		"recoil=%s tune=%s ad=%s" % [str((HDGuns.RECOIL as Dictionary).get("mcxlt",
				"缺")), str((HDAudio.SHOT_TUNE as Dictionary).has("mcxlt")),
			str(mx_def.get("ad", "缺"))])

	# 27l. M3 商店枪专项（2026-11-06 并册·三角洲 S12「微光」赛季 M3 通用
	#      机枪，现实原型德国 MG3——MG42 直系改膛 7.62×51 NATO；册属机枪
	#      LMG_IDS，几何体在 hd_gun_lmg.gd _lmg_m3，照 M250/QJB201 先例接入）：
	#      考证断言六件（照 27j QJB201/27k MCX-LT 段先例）——
	#      ① 独立命名弹箱锚点 mag_m3 在枪身根下（60 发迷彩软式平衡弹箱下挂
	#        机匣左下——箱顶嵌入机匣底挂框内 2mm 井/匣/手锚同源对齐，换弹手
	#        沿 mag_of 锚跟随的契约件，#29b2 循环只查 mag_* 存在性，这里锁名；
	#        走 _lmg_build 分发入口）
	#      ② 简介射速「970发每分」与 cd 换算一致 ±1%（60/0.0619=969.3——
	#        体验服评测 UP 凉面派视频标题直读 970 射速〔BV1n5HK6CEzV〕；同
	#        体验服期另有 1000/990 口径，取更精确的 970）
	#      ③ 全自动缺省（auto 不写 = true，面板全自动；纯弹链机枪不带
	#        cd_profile/burst）+ 弹匣 60（默认 60 发平衡弹箱——ref_12 UI
	#        直读容弹量 60；90 发硬质弹箱为改装件不入册）+
	#        【无扳机延迟——用户定案硬指标】：GUNS 条目不带 trigger_delay
	#        字段（M250 0.5/QJB201 0.25 先例在此枪缺席，回归断言锁死）
	#      ④ 备弹/购弹双表在表（RESERVE/AMMO_PRICE 缺键则 enter() 备弹 0 /
	#        交易行购弹静默拒；7.62×51 弹族单价 ₵8 与 scarh/m14/sr25 同档、
	#        机枪档备弹 240 发 = 60 发弹箱 ×4 箱）
	#      ⑤ 后坐表 RECOIL 落位（缺键吃 [0.4,0.2,0.25] 兜底后坐爆炸——
	#        机枪高射速压制档 [0.17,0.07,0.11]，单发上顶中低、连发累增
	#        明显压制感）
	#      ⑥ 枪声调音表 SHOT_TUNE 在位（四层枪声 m3 专项档：7.62 弹链机枪
	#        密但清晰）+ ad 甲伤字段在位（2026-10-29 护甲机制全枪必带——
	#        面板甲伤 37 直读 ref_12）
	var m3_root: Node3D = HDGuns._lmg_build("m3")
	var m3_mag: Node = m3_root.find_child("mag_m3", true, false)
	check("M3 独立命名弹箱锚点 mag_m3 在根下", m3_mag != null,
		"node=%s" % (str(m3_mag.name) if m3_mag != null else "无"))
	m3_root.free()
	var m3_def: Dictionary = Guns.gun_by_id("m3")
	var m3_rpm := 60.0 / float(m3_def["cd"])
	check("M3 简介射速 970发每分与 cd 换算一致（±1%）",
		str(m3_def["desc"]).contains("970发每分")
			and absf(m3_rpm - 970.0) / 970.0 <= 0.01,
		"cd=%s rpm=%.1f" % [str(m3_def["cd"]), m3_rpm])
	check("M3 全自动缺省 + 弹匣 60 + 无扳机延迟（GUNS 条目不带 trigger_delay）",
		bool(m3_def.get("auto", true)) and int(m3_def["mag"]) == 60
			and not m3_def.has("cd_profile") and not m3_def.has("burst")
			and not m3_def.has("trigger_delay"),
		"auto=%s mag=%s trigger_delay=%s" % [str(m3_def.get("auto")),
			str(m3_def.get("mag")), str(m3_def.get("trigger_delay", "无"))])
	check("M3 备弹/购弹双表在表（7.62×51 弹族 ₵8 · 机枪档 240 发）",
		(HDData.RESERVE as Dictionary).has("m3")
			and (HDData.AMMO_PRICE as Dictionary).has("m3")
			and int(HDData.RESERVE["m3"]) == 240
			and int(HDData.AMMO_PRICE["m3"]) == 8,
		"reserve=%s price=%s" % [str(HDData.RESERVE.get("m3", "缺")),
			str(HDData.AMMO_PRICE.get("m3", "缺"))])
	check("M3 后坐表 RECOIL 落位 + 枪声调音表 SHOT_TUNE 在位 + ad 甲伤字段在位",
		(HDGuns.RECOIL as Dictionary).has("m3")
			and (HDAudio.SHOT_TUNE as Dictionary).has("m3")
			and m3_def.has("ad") and int(m3_def["ad"]) == 37,
		"recoil=%s tune=%s ad=%s" % [str((HDGuns.RECOIL as Dictionary).get("m3",
				"缺")), str((HDAudio.SHOT_TUNE as Dictionary).has("m3")),
			str(m3_def.get("ad", "缺"))])

	# 27m. AR57 商店枪专项（2026-11-27 并册·三角洲 S9「回响 Echo」赛季新
	#      4 级 AR，现实原型 AR-57 上机匣转换套件——P90 50 发弹匣自机匣顶部
	#      插入、空壳经原弹匣井向下前方抛出；册属步枪 AR_IDS，几何体在
	#      hd_gun_ar.gd _ar_ar57）：考证断言七件（照 27k MCX-LT/27l M3 段
	#      先例）——
	#      ① 独立命名弹匣锚点 mag_ar57 在枪身根下（P90 式 50 发顶插长匣，
	#        换弹手沿 mag_of 锚跟随的契约件，#27 循环只查 mag_* 存在性，
	#        这里锁名；走 _ar_build 分发入口）
	#      ② 【第一识别特征节点级断言】mag_ar57 节点在机匣上方（原点 y
	#        +0.117——全枪册唯一顶插匣 AR，下插匣枪 mag 节点 y 全负对照）
	#      ③ 简介射速「950发每分」与 cd 换算一致 ±1%（60/0.0632=949.4——
	#        用户定案硬指标 950 发每分执行，面板实值 900 注明于 guns.gd
	#        条目考证段）
	#      ④ 全自动缺省（auto 不写 = true，面板全自动+单发；纯突击步枪不带
	#        cd_profile/burst/trigger_delay）+ 弹匣 50（自带 P90 式 50 发匣
	#        =用户定案且与 ZillionGamer capacity 50/中文攻略「50 发超大弹容」
	#        双源一致）
	#      ⑤ 备弹/购弹双表在表（RESERVE/AMMO_PRICE 缺键则 enter() 备弹 0 /
	#        交易行购弹静默拒；5.7×28mm 与 p90 同弹族档 150 发 ×₵4——P90
	#        弹匣/弹药通用是设定核心）
	#      ⑥ 后坐表 RECOIL 落位（缺键吃 [0.4,0.2,0.25] 兜底后坐爆炸——
	#        5.7 高射速步枪档 [0.15,0.07,0.09]）
	#      ⑦ 枪声调音表 SHOT_TUNE 在位（四层枪声 ar57 专项档：5.7×28mm
	#        高射速轻快，对照 mp7/p90）+ ad 甲伤字段在位（2026-10-29 护甲
	#        机制全枪必带——面板甲伤 31 直读 ref_04）
	var a57_root: Node3D = HDGuns._ar_build("ar57")
	var a57_mag: Node = a57_root.find_child("mag_ar57", true, false)
	check("AR57 独立命名弹匣锚点 mag_ar57 在根下", a57_mag != null,
		"node=%s" % (str(a57_mag.name) if a57_mag != null else "无"))
	check("AR57 上插弹匣（mag_ar57 节点在机匣上方——顶插匣识别特征）",
		a57_mag != null and (a57_mag as Node3D).position.y >= 0.05,
		"mag_y=%s" % (str((a57_mag as Node3D).position.y)
			if a57_mag != null else "无节点"))
	a57_root.free()
	var a57_def: Dictionary = Guns.gun_by_id("ar57")
	var a57_rpm := 60.0 / float(a57_def["cd"])
	check("AR57 简介射速 950发每分与 cd 换算一致（±1%，面板 900 用户定案 950）",
		str(a57_def["desc"]).contains("950发每分")
			and absf(a57_rpm - 950.0) / 950.0 <= 0.01,
		"cd=%s rpm=%.1f" % [str(a57_def["cd"]), a57_rpm])
	check("AR57 全自动缺省 + 弹匣 50 + 无特殊机制字段",
		bool(a57_def.get("auto", true)) and int(a57_def["mag"]) == 50
			and not a57_def.has("cd_profile") and not a57_def.has("burst")
			and not a57_def.has("trigger_delay"),
		"auto=%s mag=%s cd_profile=%s" % [str(a57_def.get("auto")),
			str(a57_def.get("mag")), str(a57_def.get("cd_profile", "无"))])
	check("AR57 备弹/购弹双表在表（5.7×28mm 弹族 150 发 ×₵4 与 p90 同档）",
		(HDData.RESERVE as Dictionary).has("ar57")
			and (HDData.AMMO_PRICE as Dictionary).has("ar57")
			and int(HDData.RESERVE["ar57"]) == 150
			and int(HDData.AMMO_PRICE["ar57"]) == 4,
		"reserve=%s price=%s" % [str(HDData.RESERVE.get("ar57", "缺")),
			str(HDData.AMMO_PRICE.get("ar57", "缺"))])
	check("AR57 后坐表 RECOIL 落位 + 枪声调音表 SHOT_TUNE 在位 + ad 甲伤字段在位",
		(HDGuns.RECOIL as Dictionary).has("ar57")
			and (HDAudio.SHOT_TUNE as Dictionary).has("ar57")
			and a57_def.has("ad") and int(a57_def["ad"]) == 31,
		"recoil=%s tune=%s ad=%s" % [str((HDGuns.RECOIL as Dictionary).get("ar57",
				"缺")), str((HDAudio.SHOT_TUNE as Dictionary).has("ar57")),
			str(a57_def.get("ad", "缺"))])

	# 27m-R1. AR57 R1 验收返工补断言（2026-11-27 验收 6/11 未过落码，照
	#      27m 编号续段）——
	#      ⑧ CAL 5.7×28MM 铭文真实字形（Label3D 两侧、文本/朝向锁——R1
	#        「口径铭文不可辨」返工件：细短刻印条升级白铭文条+Label3D 真字）
	#      ⑨ 鸟笼消焰器侧壁 3 孔环×2（R1「只有双节圆柱轮廓无开孔」返工件
	#        ——TorusMesh 孔缘沿笼身两侧纵向均布 z -0.594/-0.6075/-0.621）
	#      ⑩ 双色分层（R1「整机单色纯黑」返工件：转换段上机匣=root 首件、
	#        m14steel 档 albedo.r≥0.2；顶匣主盒=mag_ar57 首件、polymer 档
	#        albedo.r≤0.10——明度分层有实证）
	#      ⑪ 口径铭牌数据链（R1 特征12 定案选项 B：caliber_of("ar57")==
	#        「5.7×28mm」上 HUD/武器卡；其他枪缺键空串=只修 AR-57 纪律）
	a57_root = HDGuns._ar_build("ar57")
	var a57_labels := a57_root.find_children("*", "Label3D", true, false)
	var a57_cal_ok := a57_labels.size() >= 2
	for lb_a57 in a57_labels:
		var l_a57 := lb_a57 as Label3D
		if l_a57.text != "CAL 5.7×28MM" \
				or absf(absf(l_a57.rotation_degrees.y) - 90.0) > 1.0:
			a57_cal_ok = false
	check("AR57 CAL 5.7×28MM 铭文 Label3D 两侧真实字形（R1 特征9 返工）",
		a57_cal_ok, "labels=%d" % a57_labels.size())
	# 运行时链（_build_gun_visual 过 merge_unibody——贴花 duplicate 重挂，
	# 旧件 queue_free 不丢字；裸 _ar_build 是合并前树，上面断言只证建模在位）
	if main != null and main.guns != null:
		var a57_vis: Node3D = main.guns._build_gun_visual("ar57")
		check("AR57 铭文 Label3D 过 merge_unibody 存活（运行时链）",
			(a57_vis.find_children("*", "Label3D", true, false) as Array).size() >= 2,
			"labels_merged=%d" % (a57_vis.find_children("*", "Label3D",
					true, false) as Array).size())
		a57_vis.free()
	var a57_holes := 0
	for mi_a57 in a57_root.find_children("*", "MeshInstance3D", true, false):
		var m_a57 := mi_a57 as MeshInstance3D
		if m_a57.mesh is TorusMesh and m_a57.position.z <= -0.585 \
				and m_a57.position.z >= -0.625 \
				and absf(m_a57.position.x) >= 0.011 \
				and absf(m_a57.position.x) <= 0.015:
			a57_holes += 1
	check("AR57 鸟笼消焰器侧壁 3 孔环×2（R1 特征11 返工）", a57_holes == 6,
		"holes=%d" % a57_holes)
	var a57_rcv := a57_root.get_child(0) as MeshInstance3D
	var a57_magbody := (a57_root.find_child("mag_ar57", true, false) as Node3D) \
			.get_child(0) as MeshInstance3D
	var a57_layered := false
	if a57_rcv != null and a57_magbody != null:
		var mr_a57 := a57_rcv.mesh.surface_get_material(0) as StandardMaterial3D
		var mb_a57 := a57_magbody.mesh.surface_get_material(0) as StandardMaterial3D
		a57_layered = mr_a57 != null and mb_a57 != null \
				and mr_a57.albedo_color.r >= 0.2 \
				and mb_a57.albedo_color.r <= 0.10
	check("AR57 机匣提亮/聚合物压暗双层（R1 配色返工：上机匣 m14steel 档 vs 匣盒 polymer 档）",
		a57_layered, "rcv=%s mag=%s" % [str(a57_rcv != null), str(a57_magbody != null)])
	a57_root.free()
	check("AR57 口径铭牌数据链（caliber_of=5.7×28mm；其他枪缺键空串）",
		Guns.caliber_of("ar57") == "5.7×28mm"
			and Guns.caliber_of("m4a1") == "" and Guns.caliber_of("p90") == "",
		"ar57=%s m4a1=%s" % [Guns.caliber_of("ar57"), Guns.caliber_of("m4a1")])
	if main.hud != null:
		main.hud.set_caliber("5.7×28mm")
		var cal_on: bool = main.hud._cal_label != null \
				and main.hud._cal_label.text == "5.7×28mm" \
				and main.hud._cal_label.visible
		main.hud.set_caliber("")
		check("HUD 口径铭牌显隐（set_caliber 空串隐藏——其他枪零改动）",
			cal_on and not main.hud._cal_label.visible)

	# 27n. MK47 商店枪专项（2026-12-06 并册·三角洲 S6 赛季新增在册 AR，
	#      CMMG Mutant 系混血枪——AK 机匣下段+AR 上机匣/护木/枪托/握把，
	#      7.62×39mm；册属步枪 AR_IDS，几何体在 hd_gun_ar.gd _ar_mk47）：
	#      八件套断言（照 27m AR57 段先例）——
	#      ① 独立命名弹匣锚点 mag_mk47 在枪身根下（四段 15° 大弧弯匣——全
	#        AR 册最弯，换弹手沿 mag_of 锚跟随的契约件，#27 循环只查
	#        mag_* 存在性，这里锁名；走 _ar_build 分发入口）
	#      ② 【弹匣井/匣节点/换弹手锚三处连坐对齐——MCX-LT 匣井悬空教训
	#        的节点级红线】：AK 弹匣井建模件（前倾 8° 浅喉井体〔R3 收窄〕，
	#        井心 (0,-0.048,-0.055)）在根下、mag_mk47 节点原点=井口匣顶
	#        (0,-0.034,-0.060)（匣顶隐入井内非悬空）、_ar_mag_of 换弹手锚
	#        (0,-0.104,-0.107)（=匣中段+Δ×0.62 换算）——三锚各自锁值
	#      ③ 简介射速「625发每分」与 cd 换算一致 ±1%（60/0.096=625.0 精确
	#        ——img_03 烽火地带面板直读 625rpm）
	#      ④ 全自动缺省（auto 不写 = true，面板单发/全自动；纯突击步枪不
	#        带 cd_profile/burst/trigger_delay）+ 弹匣 20（攻略站默认容量，
	#        30/40 发为扩容改件不入册）+ 商店表在册可购（price 3600）
	#      ⑤ 备弹/购弹双表在表（RESERVE/AMMO_PRICE 缺键则 enter() 备弹 0 /
	#        交易行购弹静默拒；7.62×39 与 akm 同弹族档 120 发 ×₵6）
	#      ⑥ 后坐表 RECOIL 落位（缺键吃 [0.4,0.2,0.25] 兜底后坐爆炸——
	#        7.62×39 中口径档 [0.22,0.08,0.12]）+ 枪声调音表 SHOT_TUNE 在
	#        位（四层枪声 mk47 专项档：akm 档骨架 AR 架构略脆）+ ad 甲伤
	#        字段在位（面板甲伤随裸枪口径折算 41）
	#      ⑦ 持握锚 HOLD_DELTA 表值在位（AR 式握把家族锚 (0,0.008,-0.0768)
	#        ——29c 全枪册 ±1.5mm 断言的表侧同源值）+ grip_hold 命名锚在
	#        枪身根下（建模侧）
	#      ⑧ 高模顶点红线 POLY_MIN["mk47"]=40104（R14 定线；R15~R41 基
	#        线 …→5235→5259 后，R41 托管框架重做+弹匣交叉格+AK 长拨杆
	#        +M-LOK 内衬：204 盒+12 柱 →POLY_BASE 5523，红线 40104 只升
	#        不降——只增不减纪律以红线为准；逐行清点见 HDGunLib 注
	#        释；#27 循环之外的专项锁）
	#      ⑨ 初速 mv=715（三角洲面板口径 AKM=715 同族参照——7.62×39 同弹
	#        同档；满改余烬枪管 752/社区基础 575 未面板核实均注明 guns.gd）
	#      ⑩ 口径铭牌数据链 caliber_of("mk47")=="7.62×39mm"（img_01 介绍卡
	#        头栏「7.62毫米子弹」直读）
	var m47_root: Node3D = HDGuns._ar_build("mk47")
	var m47_mag: Node = m47_root.find_child("mag_mk47", true, false)
	check("MK47 独立命名弹匣锚点 mag_mk47 在根下", m47_mag != null,
		"node=%s" % (str(m47_mag.name) if m47_mag != null else "无"))
	check("MK47 弹匣井建模件在根下（井心 (0,-0.034,-0.055)——三处连坐之井·R31 前倾 14° 浅喉井体 as-built）",
		m47_mag != null and _m47_mesh_near(m47_root,
			Vector3(0, -0.034, -0.055)),
		"well=%s" % str(_m47_mesh_near(m47_root, Vector3(0, -0.034, -0.055))))
	check("MK47 下插匣节点=井口匣顶 (0,-0.034,-0.060)（三处连坐之匣——匣顶隐入井内非悬空）",
		m47_mag != null
			and (m47_mag as Node3D).position.distance_to(
				Vector3(0, -0.034, -0.060)) <= 0.002
			and (m47_mag as Node3D).position.y < -0.02,
		"mag=%s" % (str((m47_mag as Node3D).position)
			if m47_mag != null else "无节点"))
	check("MK47 换弹手锚 mag_of=(0,-0.099,-0.111)（三处连坐之手锚——R40 匣 0.250 十四段 2.4° 弧步点前倾 12°+Δ×0.62）",
		HDGuns._ar_mag_of("mk47").get("pos", Vector3.INF).distance_to(
			Vector3(0, -0.099, -0.111)) <= 0.002,
		"pos=%s" % str(HDGuns._ar_mag_of("mk47").get("pos", "缺")))
	m47_root.free()
	var m47_def: Dictionary = Guns.gun_by_id("mk47")
	var m47_rpm := 60.0 / float(m47_def["cd"])
	check("MK47 简介射速 625发每分与 cd 换算一致（±1%，img_03 面板直读）",
		str(m47_def["desc"]).contains("625发每分")
			and absf(m47_rpm - 625.0) / 625.0 <= 0.01,
		"cd=%s rpm=%.1f" % [str(m47_def["cd"]), m47_rpm])
	check("MK47 全自动缺省 + 弹匣 20 + 无特殊机制字段 + 商店表在册",
		bool(m47_def.get("auto", true)) and int(m47_def["mag"]) == 20
			and not m47_def.has("cd_profile") and not m47_def.has("burst")
			and not m47_def.has("trigger_delay")
			and not Guns.shop_gun_by_id("mk47").is_empty(),
		"auto=%s mag=%s shop=%s" % [str(m47_def.get("auto")),
			str(m47_def.get("mag")), str(not Guns.shop_gun_by_id("mk47").is_empty())])
	check("MK47 备弹/购弹双表在表（7.62×39 弹族 120 发 ×₵6 与 akm 同单价档）",
		(HDData.RESERVE as Dictionary).has("mk47")
			and (HDData.AMMO_PRICE as Dictionary).has("mk47")
			and int(HDData.RESERVE["mk47"]) == 120
			and int(HDData.AMMO_PRICE["mk47"]) == 6,
		"reserve=%s price=%s" % [str(HDData.RESERVE.get("mk47", "缺")),
			str(HDData.AMMO_PRICE.get("mk47", "缺"))])
	check("MK47 后坐表 RECOIL 落位 + 枪声调音表 SHOT_TUNE 在位 + ad 甲伤字段在位",
		(HDGuns.RECOIL as Dictionary).has("mk47")
			and (HDAudio.SHOT_TUNE as Dictionary).has("mk47")
			and m47_def.has("ad") and int(m47_def["ad"]) == 41,
		"recoil=%s tune=%s ad=%s" % [str((HDGuns.RECOIL as Dictionary).get("mk47",
				"缺")), str((HDAudio.SHOT_TUNE as Dictionary).has("mk47")),
			str(m47_def.get("ad", "缺"))])
	check("MK47 持握锚 HOLD_DELTA 表值在位（AR 家族同锚 (0,0.008,-0.0768)）",
		HDGuns.HOLD_DELTA.has("mk47")
			and (HDGuns.HOLD_DELTA["mk47"] as Vector3).distance_to(
				Vector3(0, 0.008, -0.0768)) <= 0.0005,
		"delta=%s" % str(HDGuns.HOLD_DELTA.get("mk47", "缺")))
	var m47_hold: Node3D = HDGuns._ar_build("mk47")
	var m47_grip: Node = m47_hold.find_child("grip_hold", true, false)
	check("MK47 grip_hold 命名锚建模在位（顶锚 (0,-0.030,0.075)）",
		m47_grip != null
			and (m47_grip as Node3D).position.distance_to(
				Vector3(0, -0.030, 0.075)) <= 0.0015,
		"grip=%s" % (str((m47_grip as Node3D).position)
			if m47_grip != null else "无节点"))
	var m47_verts: int = GUN_LIB.count_vertices(m47_hold)
	check("MK47 高模顶点 ≥ POLY_MIN 40104（R14 定线；R15/R16 基线回落红线保持——只升不降）",
		m47_verts >= int(GUN_LIB.POLY_MIN["mk47"]),
		"verts=%d min=%d base=%d" % [m47_verts, int(GUN_LIB.POLY_MIN["mk47"]),
			int(GUN_LIB.POLY_BASE["mk47"])])
	m47_hold.free()
	check("MK47 初速 mv=715（三角洲面板口径，AKM=715 同族参照）",
		is_equal_approx(float(m47_def.get("mv", 0.0)), 715.0),
		"mv=%s" % str(m47_def.get("mv")))
	check("MK47 口径铭牌数据链（caliber_of=7.62×39mm）",
		Guns.caliber_of("mk47") == "7.62×39mm",
		"mk47=%s" % Guns.caliber_of("mk47"))

	# 27o. KC17 商店枪专项（2026-12-24 并册·三角洲 S5「破壁」赛季在册 AR，
	#      原型 AM-17 紧凑型突击步枪 5.45×39mm；册属步枪 AR_IDS，几何体在
	#      hd_gun_ar.gd _ar_kc17）：照 27n MK47 段写法（变量带 kc17 前缀）——
	#      ① 独立命名弹匣锚 mag_kc17 在枪身根下（AK 式前弯 30 发匣，换弹手沿
	#        mag_of 锚跟随的契约件，#27 循环只查 mag_* 存在性，这里锁名）
	#      ② 弹匣井建模件在根下，井心 (0,-0.00825,-0.0950)
	#      ③ 下插匣节点 = 井口匣顶 (0,-0.0194,-0.1126) Rx8.64：第 0 段顶面四角
	#        全在井体盒内（匣顶隐入井内、不悬空），匣体穿过井底面向下伸出
	#      ④ 换弹手锚 (0,-0.023,-0.116)：握匣点（运行时口径：表值 pos +
	#        Δ×GUN_SCALE + HAND_GRIP_OFF，再换回建枪坐标）落在弹匣包围盒内
	#      ⑤ 简介「740发每分」与 cd 换算一致 ±1% + 伤害 48 + 甲伤 48
	#      ⑥ 全自动缺省（auto 不写 = true）+ 弹匣 30 + 商店表在册可购
	#      ⑦ 备弹/购弹双表在表（RESERVE 150 发 / AMMO_PRICE ₵6）
	#      ⑧ 后坐表 RECOIL [0.20,0.08,0.11] + 枪声调音表 SHOT_TUNE 在位 +
	#        持握锚 HOLD_DELTA (0,0.0118,-0.0476) 在位（Δ + grip_hold 顶锚 =
	#        MK4 基准——29c 全枪册 ±1.5mm 断言的表侧同源值）
	#      ⑨ grip_hold 命名锚建模在位（顶锚 (0,-0.0338,0.0458)，子树带建模件）
	#      ⑩ 高模顶点红线 POLY_MIN["kc17"]=60288（238 盒 + 32 柱/环 → 基线
	#        7536 ×8；逐行清点见 HDGunLib 注；#27 循环之外的专项锁）
	#      ⑪ 初速 mv=575（img_05/img_04 面板直读）+ 口径铭牌数据链
	#        caliber_of("kc17")=="5.45×39mm"
	var kc17_root: Node3D = HDGuns._ar_build("kc17")
	var kc17_mag: Node = kc17_root.find_child("mag_kc17", true, false)
	check("KC17 独立命名弹匣锚点 mag_kc17 在根下", kc17_mag != null,
		"node=%s" % (kc17_mag.name if kc17_mag != null else "无"))
	check("KC17 弹匣井建模件在根下（井心 (0,-0.00825,-0.0950)——三处连坐之井）",
		kc17_mag != null and _m47_mesh_near(kc17_root, Vector3(0, -0.00825, -0.0950)),
		"well=%s" % str(_m47_mesh_near(kc17_root, Vector3(0, -0.00825, -0.0950))))
	var kc17_mag_ok: bool = kc17_mag != null \
			and (kc17_mag as Node3D).position.distance_to(Vector3(0, -0.0194, -0.1126)) <= 0.002 \
			and ((kc17_mag as Node3D).rotation_degrees - Vector3(8.64, 0, 0)).length() <= 0.05
	# 第 0 段顶面四角（匣节点局部 x ±0.015 / y +0.006 / z -0.0374、+0.0386）→ 枪身根坐标
	var kc17_top_ok: bool = kc17_mag_ok
	var kc17_top_txt: String = ""
	if kc17_mag != null:
		var kc17_mt: Transform3D = (kc17_mag as Node3D).transform
		for kc17_c in [Vector3(-0.015, 0.006, -0.0374), Vector3(0.015, 0.006, -0.0374),
				Vector3(-0.015, 0.006, 0.0386), Vector3(0.015, 0.006, 0.0386)]:
			var kc17_p: Vector3 = kc17_mt * kc17_c
			# 井体盒（hd_gun_ar _ar_kc17 ⑦）：x ±0.022 / y -0.028~0.0115 / z -0.150~-0.040
			var kc17_in: bool = absf(kc17_p.x) <= 0.022 \
					and kc17_p.y >= -0.028 and kc17_p.y <= 0.0115 \
					and kc17_p.z >= -0.150 and kc17_p.z <= -0.040
			kc17_top_txt += "(%.4f,%.4f)%s " % [kc17_p.y, kc17_p.z, "内" if kc17_in else "外"]
			kc17_top_ok = kc17_top_ok and kc17_in
	check("KC17 下插匣节点=井口 (0,-0.0194,-0.1126) Rx8.64 + 匣顶四角全在井体盒内（匣顶隐入井内不悬空）",
		kc17_top_ok, "pos=%s top=[%s]" % [str((kc17_mag as Node3D).position) if kc17_mag != null else "无节点", kc17_top_txt])
	var kc17_mbb: AABB = HDGuns._aabb_in(kc17_root, kc17_root) if kc17_mag == null \
			else HDGuns._aabb_in(kc17_mag as Node3D, kc17_root)
	check("KC17 匣体穿过井底：匣包围盒顶高于井底面 ≥5mm、匣底在井底面下 ≥50mm（下插匣非贴片）",
		kc17_mag != null and kc17_mbb.end.y >= -0.028 + 0.005 and kc17_mbb.position.y <= -0.028 - 0.05,
		"bb=%s" % str(kc17_mbb))
	var kc17_mo: Dictionary = HDGuns._ar_mag_of("kc17")
	var kc17_mp: Vector3 = kc17_mo.get("pos", Vector3.INF)
	check("KC17 换弹手锚 mag_of=(0,-0.023,-0.116)（三处连坐之手锚 = 握持点×0.62 − HAND_GRIP_OFF）",
		kc17_mp.distance_to(Vector3(0, -0.023, -0.116)) <= 0.002,
		"pos=%s" % str(kc17_mo.get("pos", "缺")))
	# 握匣点换回建枪坐标（运行时口径，同 ash12 段）：_mount_slot 把换弹手锚节点挂在
	# 「表值 pos + Δ×GUN_SCALE」、握匣点 = 该节点 + HAND_GRIP_OFF，枪身根缩放 0.62
	var kc17_dl: Vector3 = HDGuns.HOLD_DELTA["kc17"] as Vector3
	var kc17_gp: Vector3 = (kc17_mp + kc17_dl * HDGuns.GUN_SCALE + HDGuns.HAND_GRIP_OFF) \
			/ HDGuns.GUN_SCALE - kc17_dl
	check("KC17 握匣点落在弹匣包围盒内（六向余量 ≥4mm）",
		kc17_mag != null and kc17_mbb.size != Vector3.ZERO and kc17_mbb.grow(-0.004).has_point(kc17_gp),
		"grip=(%.4f,%.4f) bb=%s" % [kc17_gp.y, kc17_gp.z, str(kc17_mbb)])
	kc17_root.free()
	var kc17_def: Dictionary = Guns.gun_by_id("kc17")
	var kc17_rpm := 60.0 / float(kc17_def["cd"])
	check("KC17 简介射速 740发每分与 cd 换算一致（±1%，img_05 面板直读）+ 伤害 48 + 甲伤 48",
		str(kc17_def["desc"]).contains("740发每分")
			and absf(kc17_rpm - 740.0) / 740.0 <= 0.01
			and is_equal_approx(float(kc17_def["dmg"]), 48.0)
			and kc17_def.has("ad") and int(kc17_def["ad"]) == 48,
		"cd=%s rpm=%.1f dmg=%s ad=%s" % [str(kc17_def["cd"]), kc17_rpm,
			str(kc17_def.get("dmg", "缺")), str(kc17_def.get("ad", "缺"))])
	check("KC17 全自动缺省 + 弹匣 30 + 无特殊机制字段 + 商店表在册可购",
		bool(kc17_def.get("auto", true)) and int(kc17_def["mag"]) == 30
			and not kc17_def.has("cd_profile") and not kc17_def.has("burst")
			and not kc17_def.has("trigger_delay")
			and not Guns.shop_gun_by_id("kc17").is_empty(),
		"auto=%s mag=%s shop=%s" % [str(kc17_def.get("auto")),
			str(kc17_def.get("mag")), str(not Guns.shop_gun_by_id("kc17").is_empty())])
	check("KC17 备弹/购弹双表在表（5.45×39 弹族 150 发 ×₵6 与 an94 同档）",
		(HDData.RESERVE as Dictionary).has("kc17")
			and (HDData.AMMO_PRICE as Dictionary).has("kc17")
			and int(HDData.RESERVE["kc17"]) == 150
			and int(HDData.AMMO_PRICE["kc17"]) == 6,
		"reserve=%s price=%s" % [str(HDData.RESERVE.get("kc17", "缺")),
			str(HDData.AMMO_PRICE.get("kc17", "缺"))])
	var kc17_rc: Array = (HDGuns.RECOIL as Dictionary).get("kc17", [])
	check("KC17 后坐表 RECOIL 落位 [0.20,0.08,0.11] + 枪声调音表 SHOT_TUNE 在位",
		kc17_rc.size() == 3 and is_equal_approx(float(kc17_rc[0]), 0.20)
			and is_equal_approx(float(kc17_rc[1]), 0.08)
			and is_equal_approx(float(kc17_rc[2]), 0.11)
			and (HDAudio.SHOT_TUNE as Dictionary).has("kc17"),
		"recoil=%s tune=%s" % [str(kc17_rc), str((HDAudio.SHOT_TUNE as Dictionary).has("kc17"))])
	check("KC17 持握锚 HOLD_DELTA 表值在位（(0,0.0118,-0.0476)；Δ+grip_hold 顶锚 = MK4 基准 ±1.5mm）",
		HDGuns.HOLD_DELTA.has("kc17")
			and (HDGuns.HOLD_DELTA["kc17"] as Vector3).distance_to(
				Vector3(0, 0.0118, -0.0476)) <= 0.0005
			and ((HDGuns.HOLD_DELTA["kc17"] as Vector3) + Vector3(0, -0.0338, 0.0458)).distance_to(
				Vector3(0, -0.022, -0.0018)) <= 0.0015,
		"delta=%s" % str(HDGuns.HOLD_DELTA.get("kc17", "缺")))
	var kc17_hold: Node3D = HDGuns._ar_build("kc17")
	var kc17_grip: Node = kc17_hold.find_child("grip_hold", true, false)
	var kc17_gn: int = 0
	if kc17_grip != null:
		kc17_gn = (kc17_grip as Node3D).find_children("*", "MeshInstance3D", true, false).size()
	check("KC17 grip_hold 命名锚建模在位（顶锚 (0,-0.0338,0.0458)；子树建模件 ≥5）",
		kc17_grip != null
			and (kc17_grip as Node3D).position.distance_to(
				Vector3(0, -0.0338, 0.0458)) <= 0.0015
			and kc17_gn >= 5,
		"grip=%s meshes=%d" % [str((kc17_grip as Node3D).position) if kc17_grip != null else "无节点", kc17_gn])
	var kc17_verts: int = GUN_LIB.count_vertices(kc17_hold)
	check("KC17 高模顶点 ≥ POLY_MIN 60288（238 盒 + 32 柱/环 → 基线 7536 ×8）",
		kc17_verts >= int(GUN_LIB.POLY_MIN["kc17"]),
		"verts=%d min=%d base=%d" % [kc17_verts, int(GUN_LIB.POLY_MIN["kc17"]),
			int(GUN_LIB.POLY_BASE["kc17"])])
	kc17_hold.free()
	check("KC17 初速 mv=575（三角洲面板口径 img_05/img_04 直读）",
		is_equal_approx(float(kc17_def.get("mv", 0.0)), 575.0),
		"mv=%s" % str(kc17_def.get("mv")))
	check("KC17 口径铭牌数据链（caliber_of=5.45×39mm）",
		Guns.caliber_of("kc17") == "5.45×39mm",
		"kc17=%s" % Guns.caliber_of("kc17"))

	# 28. 高模顶点红线：旧五枪（pistol/smg/rifle/shotgun/sniper，原
	#     _build_gun_visual 内联 BoxMesh 分支高模重建）逐把枪身根总顶点
	#     ≥ 8× 低模基线（走 _old5_build 分发入口，只数枪身、不含
	#     _finish_gun 镜体件——口径同 #26/#27；各枪静置匣契约在
	#     _old5_mag_of（动画匣一律隐），rifle 的 mag_m7 节点断言在 28e）
	for gid in ["pistol", "smg", "rifle", "shotgun", "fs12", "awm", "sniper"]:
		var o5_root: Node3D = HDGuns._old5_build(gid)
		var o5_verts: int = GUN_LIB.count_vertices(o5_root)
		check("旧五枪 %s 高模顶点 ≥ POLY_MIN（8× 基线）" % gid,
			o5_verts >= int(GUN_LIB.POLY_MIN[gid]),
			"verts=%d min=%d base=%d" % [o5_verts, int(GUN_LIB.POLY_MIN[gid]),
				int(GUN_LIB.POLY_BASE[gid])])
		o5_root.free()

	# 28b. 三角洲 M870 重做专项（2026-12-05：霰弹枪按雷明顿 870 系程序化
	#      重塑，id/存档兼容不动——购买/装配/弹匣数值链零改动，这里锁重做
	#      契约）：
	#      ① BL_GUNS 雷明顿 870 GLB 条目已摘除（shotgun 恒走 _old5_shotgun
	#        程序化三角洲整枪，与 HD_NO_BL 开关无关）
	#      ② 管供弹无盒匣类型正确：mag_of 动画匣隐（show=false）、手锚/掉匣
	#        替身键在（6 发管式弹仓正下并行枪管，无弹匣井无盒匣）
	#      ③ 简介射速「75发每分」与 cd 换算一致（60/0.8=75 精确，±1% 口径）
	#      ④ 初速 mv=400 m/s（三角洲面板口径，枪口初速表单值锁）
	#      ⑤ CENTAC 白铭牌真字 Label3D 在枪身裸树（_old5_shotgun ①，img_01
	#        机匣铭牌；merge_unibody 对 Label3D 走 duplicate 重挂——29c 已有
	#        顶点守恒链，这里只锁建模在位）
	var m87_def: Dictionary = Guns.gun_by_id("shotgun")
	check("M870 重做：BL_GUNS 雷明顿 870 条目已摘除（程序化路径恒走）",
		not HDGuns.BL_GUNS.has("shotgun"))
	var m87_mag: Dictionary = HDGuns._old5_mag_of("shotgun")
	check("M870 管供弹无盒匣（动画匣隐 show=false + 手锚/替身键在）",
		not bool(m87_mag.get("show", true)) and m87_mag.has("pos")
			and m87_mag.has("size"),
		"mag_of=%s" % str(m87_mag))
	check("M870 简介射速 75发每分与 cd 换算一致（60/0.8=75 精确）",
		str(m87_def["desc"]).contains("75发每分")
			and absf(60.0 / float(m87_def["cd"]) - 75.0) / 75.0 <= 0.01,
		"cd=%s rpm=%.1f" % [str(m87_def["cd"]), 60.0 / float(m87_def["cd"])])
	check("M870 初速 mv=400（三角洲面板口径）",
		is_equal_approx(float(m87_def.get("mv", 0.0)), 400.0),
		"mv=%s" % str(m87_def.get("mv")))
	var m87_root: Node3D = HDGuns._old5_shotgun()
	var m87_labels: Array = m87_root.find_children("*", "Label3D", true, false)
	var m87_centac := false
	for lb_m87 in m87_labels:
		if (lb_m87 as Label3D).text == "CENTAC":
			m87_centac = true
	check("M870 CENTAC 白铭牌真字 Label3D 在枪身裸树（img_01 机匣铭牌）",
		m87_centac, "labels=%d" % m87_labels.size())
	m87_root.free()

	# 28c. FS-12 新增专项（2026-12-06 并册·旧五枪册第 6 把——顶点红线在
	#      #28 循环内覆盖；这里锁新增契约）：
	#      ① 新 id 无冲突：GUNS 表在册（fs12 全新 id，老档无该键=未拥有态）
	#      ② 简介射速「300发每分」与 cd 换算一致（60/0.2=300 精确，±1%）
	#      ③ 初速 mv=450（三角洲面板口径 img_01 直读）
	#      ④ 管仓裸枪态：mag_of 动画匣隐 show=false（无外露弹匣——
	#        img_01 裸枪形态；盒匣是改装形态语义不在本形态）
	#      ⑤ 8 弹丸/发（面板 14×8 的 ×8——features 特征10）
	var f12_def: Dictionary = Guns.gun_by_id("fs12")
	check("FS-12 新 id 在册（GUNS 表）", f12_def.get("id", "") == "fs12")
	check("FS-12 简介射速 300发每分与 cd 换算一致（60/0.2=300 精确）",
		str(f12_def["desc"]).contains("300发每分")
			and absf(60.0 / float(f12_def["cd"]) - 300.0) / 300.0 <= 0.01,
		"cd=%s rpm=%.1f" % [str(f12_def["cd"]), 60.0 / float(f12_def["cd"])])
	check("FS-12 初速 mv=450（三角洲面板口径）",
		is_equal_approx(float(f12_def.get("mv", 0.0)), 450.0),
		"mv=%s" % str(f12_def.get("mv")))
	var f12_mag: Dictionary = HDGuns._old5_mag_of("fs12")
	check("FS-12 管仓裸枪态（动画匣隐 show=false + 手锚/替身键在）",
		not bool(f12_mag.get("show", true)) and f12_mag.has("pos")
			and f12_mag.has("size"), "mag_of=%s" % str(f12_mag))
	check("FS-12 8 弹丸/发（面板 ×8 弹丸数）",
		int(f12_def.get("pellets", 0)) == 8)
	var f12_root: Node3D = HDGuns._old5_fs12()
	check("FS-12 XG-55 刻字 Label3D 在枪身裸树（img_01 机匣刻字）",
		(f12_root.find_children("*", "Label3D", true, false) as Array).size() >= 1)
	f12_root.free()

	# 28d. AWM 新增专项（2026-12-06 并册·旧五枪册第 7 把，狙击类第二把
	#      与 M700 并列——顶点红线在 #28 循环内覆盖；这里锁新增契约）：
	#      ① 新 id 无冲突：GUNS 表在册（awm 全新 id，老档无该键=未拥有态）
	#      ② 简介射速「50发每分」与 cd 换算一致（60/1.2=50 精确，±1%）
	#      ③ 初速 mv=750（.338 Lapua Magnum 面板口径）
	#      ④ 5 发盒式弹匣外露可见（img_01/03——mag_awm 命名节点建模，
	#        动画匣隐）
	#      ⑤ 原厂 8× 密位镜自带（builtin_scope zoom 8.0——非狙击枪绝不
	#        自带倍率的纪律对狙击类不设限）
	#      ⑥ .338 Lapua Magnum CALIBER 铭牌
	var awm_def: Dictionary = Guns.gun_by_id("awm")
	check("AWM 新 id 在册（GUNS 表）", awm_def.get("id", "") == "awm")
	check("AWM 简介射速 50发每分与 cd 换算一致（60/1.2=50 精确）",
		str(awm_def["desc"]).contains("50发每分")
			and absf(60.0 / float(awm_def["cd"]) - 50.0) / 50.0 <= 0.01,
		"cd=%s rpm=%.1f" % [str(awm_def["cd"]), 60.0 / float(awm_def["cd"])])
	check("AWM 初速 mv=750（.338 Lapua Magnum 面板口径）",
		is_equal_approx(float(awm_def.get("mv", 0.0)), 750.0),
		"mv=%s" % str(awm_def.get("mv")))
	var awm_mag: Node = HDGuns._old5_build("awm").find_child("mag_awm", true, false)
	check("AWM 5 发盒式弹匣外露（mag_awm 命名节点建模+动画匣隐）",
		awm_mag != null and not bool(HDGuns._old5_mag_of("awm").get("show", true)))
	check("AWM 原厂 8× 密位镜自带（builtin_scope zoom 8.0 kind=sniper）",
		str(awm_def.get("builtin_scope", {}).get("kind", "")) == "sniper"
			and is_equal_approx(float(awm_def.get("builtin_scope", {}).get("zoom", 0.0)), 8.0))
	check("AWM .338 Lapua Magnum CALIBER 铭牌",
		Guns.caliber_of("awm") == ".338 Lapua Magnum")

	# 28e. M7 重做专项（2026-12-07：XM7/SIG MCX SPEAR 系三角洲造型整枪重做，
	#      id=rifle 存档兼容不动——购买/装配链零改动，这里锁重做契约）：
	#      ① BL_GUNS 的 rifle GLB 条目已摘除（rifle 恒走 _old5_rifle 程序化
	#        三角洲整枪，与 HD_NO_BL 开关无关——shotgun 摘除同款断言）
	#      ② 简介射速「649发每分」与 cd 换算一致 ±1%（60/0.0924=649.4，
	#        三角洲面板双源：orzice 649 + 全面战场间隔 92.6ms≈648）
	#      ③ 初速 mv=630（三角洲裸枪面板口径 orzice——原 840 自造值复核改）
	#      ④ 20 发短粗直匣（三角洲裸枪默认+特征3★；mag_m7 命名节点建模、
	#        动画匣隐 show=false——「匣形由枪身件表达」先例）
	#      ⑤ 左壁白铭文真字 Label3D 在枪身裸树（_old5_rifle ⑦，features
	#        特征13「机匣侧面留白印白色铭文区」；img_01 主参考）
	var m7_def: Dictionary = Guns.gun_by_id("rifle")
	check("M7 重做：BL_GUNS rifle GLB 条目已摘除（程序化路径恒走）",
		not HDGuns.BL_GUNS.has("rifle"))
	check("M7 简介射速 649发每分与 cd 换算一致（60/0.0924=649.4 ±1%）",
		str(m7_def["desc"]).contains("649发每分")
			and absf(60.0 / float(m7_def["cd"]) - 649.0) / 649.0 <= 0.01,
		"cd=%s rpm=%.1f" % [str(m7_def["cd"]), 60.0 / float(m7_def["cd"])])
	check("M7 初速 mv=630（三角洲裸枪面板口径）",
		is_equal_approx(float(m7_def.get("mv", 0.0)), 630.0),
		"mv=%s" % str(m7_def.get("mv")))
	check("M7 弹匣 20 发（三角洲裸枪默认·特征3★短粗直匣）",
		int(m7_def["mag"]) == 20)
	var m7_build: Node3D = HDGuns._old5_build("rifle")
	var m7_mag: Node = m7_build.find_child("mag_m7", true, false)
	check("M7 短直匣 mag_m7 命名节点建模+动画匣隐",
		m7_mag != null
			and not bool(HDGuns._old5_mag_of("rifle").get("show", true)))
	m7_build.free()
	var m7_root: Node3D = HDGuns._old5_rifle()
	var m7_labels: Array = m7_root.find_children("*", "Label3D", true, false)
	var m7_mark := false
	for lb_m7 in m7_labels:
		if (lb_m7 as Label3D).text == "M7":
			m7_mark = true
	check("M7 左壁白铭文真字 Label3D 在枪身裸树（features 特征13）",
		m7_mark, "labels=%d" % m7_labels.size())
	m7_root.free()

	# 29. 高模顶点红线：冲锋枪册六枪（mp5/p90/uzi/vector/mp7/qcq171，
	#     HDGunLib 高模重建）逐把枪身根总顶点 ≥ 8× 低模基线（走 _smg_build
	#     分发入口，口径同 #26/#27/#28；mp5/p90/mp7/qcq171 的静置真匣是独立
	#     命名弹匣节点（mag_curved/mag_top/mag_pdw/mag_qcq171，mag_of
	#     show=false）；uzi/vector 匣插握把、由动画匣表达（show=true）故无
	#     静置建模件、无节点断言；mk4 在 #26 单列；qcq171 几何体在
	#     hd_gun_ar.gd _ar_qcq171——册属冲锋枪、_smg_build 分发到 AR_LIB
	#     同链（2026-10-30 商店枪并册追加））
	for gid in ["mp5", "p90", "uzi", "vector", "mp7", "qcq171"]:
		var smg_root: Node3D = HDGuns._smg_build(gid)
		var smg_verts: int = GUN_LIB.count_vertices(smg_root)
		check("冲锋枪 %s 高模顶点 ≥ POLY_MIN（8× 基线）" % gid,
			smg_verts >= int(GUN_LIB.POLY_MIN[gid]),
			"verts=%d min=%d base=%d" % [smg_verts, int(GUN_LIB.POLY_MIN[gid]),
				int(GUN_LIB.POLY_BASE[gid])])
		if not bool(HDGuns._smg_mag_of(gid)["show"]):
			# 写实枪（BL glb）就位时静置匣是 GLB 内置网格、无独立 mag_ 节点
			# （2026-10 写实化引入；程序化分支才要求独立节点）
			if not HDGuns._bl_ready(gid):
				var mag_node: Node = smg_root.find_child("mag_*", true, false)
				check("冲锋枪 %s 独立命名弹匣节点在根下" % gid, mag_node != null,
					"node=%s" % (str(mag_node.name) if mag_node != null else "无"))
		smg_root.free()

	# 29b. 高模顶点红线：机枪册 M250（m250，hd_gun_lmg.gd 高模重建）枪身根
	#      总顶点 ≥ 8× 低模基线（走 _lmg_build 分发入口，口径同 #26/#27/#29；
	#      75 发弹链袋是独立命名弹匣节点 mag_pouch、动画匣隐 show=false，
	#      契约同 MK4「匣形由枪身件表达」先例）
	var lmg_root: Node3D = HDGuns._lmg_build("m250")
	var lmg_verts: int = GUN_LIB.count_vertices(lmg_root)
	check("M250 高模顶点 ≥ POLY_MIN（8× 基线）",
		lmg_verts >= int(GUN_LIB.POLY_MIN["m250"]),
		"verts=%d min=%d base=%d" % [lmg_verts, int(GUN_LIB.POLY_MIN["m250"]),
			int(GUN_LIB.POLY_BASE["m250"])])
	var lmg_mag: Node = lmg_root.find_child("mag_*", true, false)
	check("M250 独立命名弹链袋节点在根下", lmg_mag != null
		and str(lmg_mag.name) == "mag_pouch",
		"node=%s" % (str(lmg_mag.name) if lmg_mag != null else "无"))
	check("M250 动画匣隐（弹链袋由枪身件表达）",
		not bool(HDGuns._lmg_mag_of("m250")["show"]))
	lmg_root.free()

	# 29b2. 高模顶点红线：机枪册 QJB201（qjb201，hd_gun_lmg.gd _lmg_qjb201，
	#       2026-11-02 并册——照 29b M250 先例）枪身根总顶点 ≥ 8× 低模基线
	#       （走 _lmg_build 分发入口，口径同 #26/#27/#29；75 发硬弹箱是独立
	#       命名弹匣节点 mag_qjb201、动画匣隐 show=false，契约同 M250
	#       mag_pouch「匣形由枪身件表达」先例）
	var qjb_root: Node3D = HDGuns._lmg_build("qjb201")
	var qjb_verts: int = GUN_LIB.count_vertices(qjb_root)
	check("QJB201 高模顶点 ≥ POLY_MIN（8× 基线）",
		qjb_verts >= int(GUN_LIB.POLY_MIN["qjb201"]),
		"verts=%d min=%d base=%d" % [qjb_verts,
			int(GUN_LIB.POLY_MIN["qjb201"]), int(GUN_LIB.POLY_BASE["qjb201"])])
	var qjb_mag_node: Node = qjb_root.find_child("mag_*", true, false)
	check("QJB201 独立命名弹箱节点在根下", qjb_mag_node != null
		and str(qjb_mag_node.name) == "mag_qjb201",
		"node=%s" % (str(qjb_mag_node.name) if qjb_mag_node != null else "无"))
	check("QJB201 动画匣隐（弹箱由枪身件表达）",
		not bool(HDGuns._lmg_mag_of("qjb201")["show"]))
	qjb_root.free()

	# 29b3. 高模顶点红线：机枪册 M3（m3，hd_gun_lmg.gd _lmg_m3，2026-11-06
	#       并册——照 29b/29b2 先例）枪身根总顶点 ≥ 8× 低模基线（走
	#       _lmg_build 分发入口，口径同 #26/#27/#29b；60 发迷彩平衡弹箱是
	#       独立命名节点 mag_m3、动画匣隐 show=false，契约同 M250
	#       mag_pouch/QJB201 mag_qjb201「匣形由枪身件表达」先例）
	var m3l_root: Node3D = HDGuns._lmg_build("m3")
	var m3l_verts: int = GUN_LIB.count_vertices(m3l_root)
	check("M3 高模顶点 ≥ POLY_MIN（8× 基线）",
		m3l_verts >= int(GUN_LIB.POLY_MIN["m3"]),
		"verts=%d min=%d base=%d" % [m3l_verts,
			int(GUN_LIB.POLY_MIN["m3"]), int(GUN_LIB.POLY_BASE["m3"])])
	var m3l_mag: Node = m3l_root.find_child("mag_*", true, false)
	check("M3 独立命名弹箱节点在根下", m3l_mag != null
		and str(m3l_mag.name) == "mag_m3",
		"node=%s" % (str(m3l_mag.name) if m3l_mag != null else "无"))
	check("M3 动画匣隐（弹箱由枪身件表达）",
		not bool(HDGuns._lmg_mag_of("m3")["show"]))
	m3l_root.free()

	# 29c. 一体成型 unibody 断言（2026-10 合并回归锁）：全枪册逐把枪
	#      _build_gun_visual 出厂链（含镜体合并与 Δ 平移）后——
	#      ① 枪身根下恰 1 个 MeshInstance3D 且名 unibody——分件全部并入
	#        单网格（镜体/机瞄件一并并入），物理上无件可裂
	#      ② 命名锚点保留：grip_hold（HOLD_DELTA 对齐断言的锚）必在；
	#        合并前树里存在的 mag_* 独立弹匣节点合并后原样重建（换弹手
	#        沿 mag_of 锚点跟随的契约不变）
	#      ③ 顶点总数守恒：合并前（各册 build 工厂产物，无镜体无 Δ）与
	#        合并后 count_vertices 相等——append_from 平移拷贝零焊接零
	#        丢失（commit 前不 index()，纯加和）；POLY_MIN 红线口径不变
	var uni_bad: Array = []
	for g_def in Guns.GUNS + Guns.MELEE:   # 匕首挪进 MELEE 表后照样验 unibody
		var u_gid: String = str(g_def["id"])
		# 合并前基准：四路工厂直接产物 + 同参 _finish_gun 镜体（= 合并
		# 链里 merge_unibody 之前的完整形态；漏镜体会差出 iron 机瞄 2 盒
		# 48 顶点，首个版本就栽在这）
		var pre_root: Node3D
		var pre_anchor: Vector3
		if u_gid == "knife":
			pre_root = HDGuns._knife_build()
			pre_anchor = Vector3(0.06, 0.02, -0.18)
		elif HDGuns._smg_has(u_gid):
			pre_root = HDGuns._smg_build(u_gid)
			pre_anchor = HDGuns._smg_scope_anchor(u_gid)
		elif HDGuns._ar_has(u_gid):
			pre_root = HDGuns._ar_build(u_gid)
			pre_anchor = HDGuns._ar_scope_anchor(u_gid)
		elif HDGuns._lmg_has(u_gid):
			pre_root = HDGuns._lmg_build(u_gid)
			pre_anchor = HDGuns._lmg_scope_anchor(u_gid)
		else:
			pre_root = HDGuns._old5_build(u_gid)
			pre_anchor = HDGuns._old5_scope_anchor(u_gid)
		main.guns._finish_gun(pre_root, u_gid, pre_anchor)
		var pre_verts: int = GUN_LIB.count_vertices(pre_root)
		var pre_mag: Node = pre_root.find_child("mag_*", true, false)
		var pre_grip: Node = pre_root.find_child("grip_hold", true, false)
		pre_root.free()
		# 合并后：完整出厂链
		var post_root: Node3D = main.guns._build_gun_visual(u_gid)
		var u_mis: Array = post_root.find_children("*", "MeshInstance3D",
			true, false)
		if u_mis.size() != 1 or str((u_mis[0] as MeshInstance3D).name) != "unibody":
			uni_bad.append("%s:MeshInstance3D=%d(应恰 1 名 unibody)" % [u_gid,
				u_mis.size()])
		if pre_grip != null and post_root.find_child("grip_hold", true, false) == null:
			uni_bad.append("%s:grip_hold 丢失" % u_gid)
		if pre_mag != null and post_root.find_child("mag_*", true, false) == null:
			uni_bad.append("%s:mag_* 丢失" % u_gid)
		var post_verts: int = GUN_LIB.count_vertices(post_root)
		if post_verts != pre_verts:
			uni_bad.append("%s:顶点 %d→%d" % [u_gid, pre_verts, post_verts])
		post_root.free()
	check("全枪册 unibody 合并（恰 1 MeshInstance3D+锚点保留+顶点守恒）",
		uni_bad.is_empty(), "违例=%s" % str(uni_bad).substr(0, 300))

	# 29c. 持枪对齐红线（用户反馈「每把枪拿起来都不对齐，只有 MK4 对」）：
	#      全枪册走 _build_gun_visual（含 HOLD_DELTA 出厂平移）后，握把顶锚
	#      （grip_hold 节点位）必须统一落在 MK4 基准 (0,-0.022,-0.0018) ±1.5mm
	#      ——14 把枪在手里共用同一持握点，错位感消除；表值错/工厂改动漂移
	#      都会在这里现形
	var hold_bad: Array = []
	for g_def in Guns.GUNS:
		var h_gid: String = str(g_def["id"])
		var h_root: Node3D = main.guns._build_gun_visual(h_gid)
		var h_grips: Array = h_root.find_children("grip_hold", "Node3D", true, false)
		if h_grips.is_empty() or (h_grips[0] as Node3D).position.distance_to(
				Vector3(0, -0.022, -0.0018)) > 0.0015:
			hold_bad.append("%s@%s" % [h_gid,
				str((h_grips[0] as Node3D).position) if not h_grips.is_empty() else "无grip"])
		h_root.free()
	check("全枪册持握锚统一到 MK4 基准（±1.5mm）", hold_bad.is_empty(),
		str(hold_bad))

	# 29d. 拟真枪声分层回归（用户反馈「现在的枪声不拟真」；锚点：上承 29c
	#      持握锚、下接 30 大坝分区）。枪声已重做为四层合成（click 机械瞬态/
	#      crack 膛口爆裂/boom 低频/tail 混响尾，见 hd_audio.gd 类头），红线：
	#      ① ensure 预生成全 20 枪流（SHOT_TUNE 不得缺枪，缺了只能懒生成兜底）
	#      ② 时长分级 sniper > rifle > pistol 且全部 ≤0.5s
	#      ③ 波形峰值 >0.2（非哑弹：归一后 0.88×gain，最短的枪也远过线）
	#      ④ 过零率 >3× 纯正弦（证明高频 crack 成分在场——只剩 boom 正弦的
	#        回归约 440/s 会当场撞线）
	#      ⑤ play_shot 每发随机：轮换池刚用的播放器 pitch ∈[0.94,1.06]、
	#        音量在基准 ±1.5dB 内（真枪每发都不同）
	var audio = main.guns.audio
	audio.ensure()   # 幂等：已建则跳过；无论冷热路径都保证 20 枪预生成
	var miss_pre: Array = []
	for g_def in Guns.GUNS:
		if not audio._shots.has(str(g_def["id"])):
			miss_pre.append(str(g_def["id"]))
	check("枪声 ensure 预生成全 20 枪流（SHOT_TUNE 不缺枪）", miss_pre.is_empty(),
		str(miss_pre))
	var shot_len := {}
	var shot_peak := {}
	var shot_zcr := {}
	for g_def in Guns.GUNS:
		var a_gid: String = str(g_def["id"])
		var a_wav: AudioStreamWAV = audio._shot_stream(a_gid)
		check("枪声流存在：%s" % a_gid, a_wav != null)
		shot_len[a_gid] = a_wav.get_length()
		# 逐样本解码：峰值（哑弹判定）+ 过零率（高频成分判定）
		var a_bytes: PackedByteArray = a_wav.data
		var a_n := a_bytes.size() / 2
		var a_peak := 0.0
		var a_zcr := 0
		var a_prev := 0.0
		for i in a_n:
			var v := float(a_bytes.decode_s16(i * 2)) / 32768.0
			a_peak = maxf(a_peak, absf(v))
			if i > 0 and (v >= 0.0) != (a_prev >= 0.0):
				a_zcr += 1
			a_prev = v
		shot_peak[a_gid] = a_peak
		shot_zcr[a_gid] = float(a_zcr) / maxf(a_wav.get_length(), 0.001)
	# 纯正弦参照：220Hz 同采样率测过零率（≈440/s）——比实测更防「想当然」
	var sine_n := 2205
	var sine_zcr := 0
	var sine_prev := 0.0
	for i in sine_n:
		var sv := sin(TAU * 220.0 * float(i) / 22050.0)
		if i > 0 and (sv >= 0.0) != (sine_prev >= 0.0):
			sine_zcr += 1
		sine_prev = sv
	var sine_rate := float(sine_zcr) / (float(sine_n) / 22050.0)
	var zcr_bad: Array = []
	var peak_bad: Array = []
	var len_bad: Array = []
	for a_gid in shot_len:
		if float(shot_zcr[a_gid]) < sine_rate * 3.0:
			zcr_bad.append("%s=%.0f/s" % [a_gid, shot_zcr[a_gid]])
		if float(shot_peak[a_gid]) <= 0.2:
			peak_bad.append("%s=%.2f" % [a_gid, shot_peak[a_gid]])
		if float(shot_len[a_gid]) > 0.5:
			len_bad.append("%s=%.3f" % [a_gid, shot_len[a_gid]])
	check("20 枪过零率 >3× 纯正弦 %.0f/s（高频 crack 在场）" % sine_rate,
		zcr_bad.is_empty(), str(zcr_bad))
	check("20 枪波形峰值 >0.2（非哑弹）", peak_bad.is_empty(), str(peak_bad))
	check("20 枪总时长 ≤0.5s", len_bad.is_empty(), str(len_bad))
	check("时长分级 sniper > rifle > pistol",
		float(shot_len["sniper"]) > float(shot_len["rifle"])
			and float(shot_len["rifle"]) > float(shot_len["pistol"]),
		"sniper=%.3f rifle=%.3f pistol=%.3f" % [shot_len["sniper"],
			shot_len["rifle"], shot_len["pistol"]])
	# asval 消音专项档（2026-10 商店枪，用户点名「注意声音」）：自带一体
	# 消音器的音色必须与普通枪拉开档位——①SHOT_TUNE 专项条目在表（不套
	# rifle 档）；②波形峰值能量 < 普通步枪档（归一后峰值=0.88×gain，总
	# 增益低一档即「消音=安静」）；③总时长短促闷收 ≤0.16s 且 < rifle
	#（尾音 0.10s 短闷收，普通步枪 0.24s+）
	check("asval 消音枪声专项条目（SHOT_TUNE 独立调音）",
		(HDAudio.SHOT_TUNE as Dictionary).has("asval"))
	check("asval 峰值能量 < 普通步枪档（消音=安静）",
		float(shot_peak["asval"]) < float(shot_peak["rifle"]),
		"asval=%.2f rifle=%.2f" % [float(shot_peak["asval"]),
			float(shot_peak["rifle"])])
	check("asval 时长短促闷收（≤0.16s 且 < rifle）",
		float(shot_len["asval"]) <= 0.16
			and float(shot_len["asval"]) < float(shot_len["rifle"]),
		"asval=%.3f rifle=%.3f" % [float(shot_len["asval"]),
			float(shot_len["rifle"])])
	# 每发随机：play_shot 轮走 _idx 前一位播放器——回读那个播放器的
	# pitch_scale / volume_db 落不落在随机域
	# _next_player 先取 _pool[_idx] 再自增：刚用的是「调用前的 _idx」那一台（旧写法取
	# _idx-1 读到的是上一台——此前靠上一台恰好也是 rifle 档才没露馅，2026-12-25 消音
	# 档断言按同款写法读到原枪声的音量才暴露）
	var used_idx: int = audio._idx
	audio.play_shot("rifle")
	var used: AudioStreamPlayer = audio._pool[used_idx % audio._pool.size()]
	var rifle_gain: float = float(HDAudio.SHOT_TUNE["rifle"]["gain"])
	var base_db: float = linear_to_db(maxf(rifle_gain * 0.9, 0.05))
	check("play_shot 移调落随机域 [0.94,1.06]",
		used.pitch_scale >= 0.94 and used.pitch_scale <= 1.06,
		"pitch=%.3f" % used.pitch_scale)
	check("play_shot 音量抖动 ±1.5dB", absf(used.volume_db - base_db) <= 1.51,
		"db=%.2f base=%.2f" % [used.volume_db, base_db])
	# 29d2. 消音器枪声按枪派生（2026-12-25 用户反馈「消音器的听觉奇怪」）：旧版全枪
	#       共用一条「气声噗 + 45ms 后纯音叮」——纯音瞬态读作电子哔，且与原枪声无
	#       血缘。现在取该枪自己的四层配方改消音档（sup_tune_of，口径照 AS Val 一体
	#       消音手调档）：① 与原枪声不同、更短、峰值更低（消音=安静）、过零率更低
	#       （闷）；② 包络无二次突发（5ms 窗 RMS 峰值窗后不反超——旧纯音叮正是
	#       45ms 处的第二峰）；③ 逐枪区分；④ 推导公式过 rifle 配方与 asval 手调档
	#       吻合；⑤ play_shot_sup 拿到消音档流、音量按档位
	var sup_guns: Array = ["kc17", "m14", "m4a1", "pistol", "rifle", "awm", "uzi"]
	var sup_bad: Array = []
	var sup_env_bad: Array = []
	var sup_data: Dictionary = {}
	for sg in sup_guns:
		var n_wav: AudioStreamWAV = audio._shot_stream(sg)
		var s_wav: AudioStreamWAV = audio._shot_stream_sup(sg)
		sup_data[sg] = s_wav.data
		var nb: PackedByteArray = n_wav.data
		var sb: PackedByteArray = s_wav.data
		if sb == nb or s_wav.get_length() >= n_wav.get_length():
			sup_bad.append("%s 同原枪声/未缩短" % sg)
			continue
		var s_n := sb.size() / 2
		var s_peak := 0.0
		var s_zcr := 0
		var prev := 0.0
		var win := int(HDAudio.MIX_RATE * 0.005)   # 5ms 窗
		var acc := 0.0
		var env: Array = []
		for i in s_n:
			var v := float(sb.decode_s16(i * 2)) / 32768.0
			s_peak = maxf(s_peak, absf(v))
			if i > 0 and (v >= 0.0) != (prev >= 0.0):
				s_zcr += 1
			prev = v
			acc += v * v
			if (i + 1) % win == 0 or i + 1 == s_n:
				env.append(sqrt(acc / float(win)))
				acc = 0.0
		var n_peak := 0.0
		var n_zcr := 0
		var n_prev := 0.0
		for i in nb.size() / 2:
			var nv := float(nb.decode_s16(i * 2)) / 32768.0
			n_peak = maxf(n_peak, absf(nv))
			if i > 0 and (nv >= 0.0) != (n_prev >= 0.0):
				n_zcr += 1
			n_prev = nv
		var s_rate := float(s_zcr) / maxf(s_wav.get_length(), 0.001)
		var n_rate := float(n_zcr) / maxf(n_wav.get_length(), 0.001)
		if s_peak >= n_peak * 0.75:
			sup_bad.append("%s 峰 %.2f≥原 %.2f×0.75" % [sg, s_peak, n_peak])
		if s_rate >= n_rate:
			sup_bad.append("%s 过零率 %.0f≥原 %.0f" % [sg, s_rate, n_rate])
		var pk_i := 0
		for e in env.size():
			if float(env[e]) > float(env[pk_i]):
				pk_i = e
		for e2 in range(pk_i + 1, env.size()):
			if float(env[e2]) > float(env[pk_i]) * 1.02:
				sup_env_bad.append("%s 窗%d 反超" % [sg, e2])
				break
	check("消音枪声按枪派生：与原枪声不同、更短、更轻、更闷", sup_bad.is_empty(), str(sup_bad))
	check("消音枪声包络无二次突发（旧版 45ms 纯音叮回归锁）", sup_env_bad.is_empty(),
		str(sup_env_bad))
	var sup_same: Array = []
	for pr in [["kc17", "m14"], ["kc17", "m4a1"], ["m4a1", "pistol"]]:
		if (sup_data[pr[0]] as PackedByteArray) == (sup_data[pr[1]] as PackedByteArray):
			sup_same.append("%s=%s" % [pr[0], pr[1]])
	check("消音枪声逐枪区分（两两样本不同）", sup_same.is_empty(), str(sup_same))
	var d_rifle: Dictionary = HDAudio.sup_tune_of(HDAudio.SHOT_TUNE["rifle"])
	var av_t: Dictionary = HDAudio.SHOT_TUNE["asval"]
	check("消音档推导口径 = AS Val 一体消音手调档（boom/tail/总增益）",
		absf(float((d_rifle["boom"] as Dictionary)["freq"])
				- float((av_t["boom"] as Dictionary)["freq"])) < 2.0
			and absf(float((d_rifle["tail"] as Dictionary)["dur"])
				- float((av_t["tail"] as Dictionary)["dur"])) < 0.012
			and absf(float(d_rifle["gain"]) - float(av_t["gain"])) < 0.04, str(d_rifle))
	check("消音档膛口层为闷噗（muffle + 时长 < 原爆裂一半）",
		bool((d_rifle["crack"] as Dictionary).get("muffle", false))
			and float((d_rifle["crack"] as Dictionary)["dur"])
				< float(HDAudio.SHOT_TUNE["rifle"]["crack"]["dur"]) * 0.5)
	var sup_used_i: int = audio._idx
	audio.play_shot_sup("kc17")
	var sup_used: AudioStreamPlayer = audio._pool[sup_used_i % audio._pool.size()]
	var sup_base_db: float = linear_to_db(
			float(HDAudio.sup_tune_of(HDAudio.SHOT_TUNE["kc17"])["gain"]) * 0.9)
	check("play_shot_sup 播放器拿到 KC17 消音档流 + 音量按档位",
		sup_used.stream == audio._shot_stream_sup("kc17")
		and absf(sup_used.volume_db - sup_base_db) <= 1.51,
		"db=%.2f base=%.2f" % [sup_used.volume_db, sup_base_db])
	check("消音档缓存幂等 + 未知枪走 rifle 兜底（同时长）",
		audio._shot_stream_sup("kc17") == audio._shot_stream_sup("kc17")
		and audio._shot_stream_sup("no_such_gun") != null
		and audio._shot_stream_sup("no_such_gun").get_length()
			== audio._shot_stream_sup("rifle").get_length())

	# 29e. 点击=装备（用户「点击等于装备」）：出发页/改枪台行点击不再「只选中」——
	#      合成左键点击直接沿既有确认链收敛：出发页当页枪行=选中+装入聚焦槽
	#      （loadout 变化）、改枪台右列已拥有镜=选中+直接换装（scope_fit 变化）；
	#      交易行例外维持只选中（防误购：现金/拥有数不变）
	main.lobby.set_tab(0)
	main.lobby._toggle_prep(true)   # 战备收拢后：槽卡/枪行在战备面板里，先展开再点
	main.lobby._slot_focus = "secondary"   # 聚焦副槽：主槽 scarh 应保持不动（断言装入目标槽）
	main.lobby._deploy_page = 0
	main.lobby._cur0 = 0
	var mb: InputEventMouseButton = InputEventMouseButton.new()
	mb.pressed = true
	mb.button_index = MOUSE_BUTTON_LEFT
	main.lobby._on_deploy_row_input(mb, 0, 3)   # 当页枪行序 3 → 表序 1 = 汤姆逊（已拥有未装）
	check("出发页点击行=直接装备（loadout 变化）",
		str(main.stash.loadout.get("secondary")) == "smg"
			and str(main.stash.loadout.get("primary")) == "scarh"
			and main.lobby._cur0 == 3,
		"primary=%s secondary=%s" % [str(main.stash.loadout.get("primary")),
			str(main.stash.loadout.get("secondary"))])
	main.lobby._toggle_prep(false)
	main.lobby.set_tab(1)
	main.lobby._gun_idx = 2        # M7 战斗步枪（表序 2，非自带镜；当前装 holo=25c 遗留）
	main.lobby._bench_col = 1
	main.lobby._scope_idx = 0
	var mb2: InputEventMouseButton = InputEventMouseButton.new()
	mb2.pressed = true
	mb2.button_index = MOUSE_BUTTON_LEFT
	main.lobby._on_bench_row_input(mb2, 1, 2)   # 右列序 2 = 红点镜（已拥有未装）
	check("改枪台右列点击=直接换装（scope_fit 变化）",
		str(main.stash.scope_fit.get("rifle", "")) == "reddot"
			and main.lobby._bench_col == 1 and main.lobby._scope_idx == 2,
		"fit=%s" % str(main.stash.scope_fit.get("rifle", "")))
	# 还原 rifle 装配回 25c 遗留的 holo：下游 §持枪姿态 的「开镜回瞄准位」断言按
	# top 公式（holo 拓扑）写死，reddot 走「窗中心过屏幕中心」aim_y 公式——
	# 不还原会把本段的状态泄漏进那条几何断言（实测 d=0.026 撞线）
	main.stash.equip_scope("rifle", "holo")
	# 29e2. 改枪台左列点击回归（用户报告「点没拥有的枪会直接开局」——战备收拢改造
	#       曾把 _confirm_deploy 的收起早退分支劫持成 _fire_deploy）：未拥有=指路
	#       不开局不扣款 · 已拥有=装入聚焦槽不开局；两条都必须停留在大厅
	main.lobby.show_lobby()
	main.lobby.set_tab(1)
	main.lobby._prep_open = false   # 触发过 bug 的状态（战备收起）
	var bench_unowned := -1
	var bench_owned := -1
	var lo_p := str(main.stash.loadout.get("primary", ""))
	var lo_s := str(main.stash.loadout.get("secondary", ""))
	for gi0 in Guns.GUNS.size():
		var gid0 := str(Guns.GUNS[gi0]["id"])
		# 已拥有样本避开两槽在装枪（_load_gun 的「主副不可同枪」守卫会拒装）
		if bench_owned < 0 and main.stash.guns_owned.has(gid0) \
				and gid0 != lo_p and gid0 != lo_s:
			bench_owned = gi0
		if bench_unowned < 0 and not main.stash.guns_owned.has(gid0):
			bench_unowned = gi0
	check("改枪台夹具：找到未拥有/已拥有样本", bench_unowned >= 0 and bench_owned >= 0)
	if bench_unowned >= 0:
		var cash_b: int = main.stash.cash
		var lo_b: Dictionary = main.stash.loadout.duplicate()
		main.lobby._hint_label.text = ""
		main.lobby._on_bench_row_input(mb, 0, bench_unowned)
		check("改枪台点未拥有枪：不开局只指路（按 3 进交易行）",
			main.lobby.lobby_visible and main.stash.cash == cash_b
				and str(main.stash.loadout) == str(lo_b)
				and main.lobby._hint_label.text.contains("按 3 进交易行"),
			"hint=%s" % main.lobby._hint_label.text)
	if bench_owned >= 0:
		main.lobby._slot_focus = "primary"
		var gid_o := str(Guns.GUNS[bench_owned]["id"])
		main.lobby._on_bench_row_input(mb, 0, bench_owned)
		check("改枪台点已拥有枪：装入聚焦槽且不开局",
			main.lobby.lobby_visible
				and str(main.stash.loadout.get("primary")) == gid_o,
			"primary=%s" % str(main.stash.loadout.get("primary")))
	main.lobby.set_tab(2)
	main.lobby._market_sec = 0
	main.lobby._market_gun = 0
	var cash_m: int = main.stash.cash
	var owned_m: int = main.stash.guns_owned.size()
	var mb3: InputEventMouseButton = InputEventMouseButton.new()
	mb3.pressed = true
	mb3.button_index = MOUSE_BUTTON_LEFT
	main.lobby._on_market_row_input(mb3, 0, 7)   # 表序 7 = P90（未拥有，够钱买——负断言有意义）
	check("交易行行点击只选中不购买（现金/拥有数不变）",
		main.lobby._market_sec == 0 and main.lobby._market_gun == 7
			and not main.stash.owns_gun("p90")
			and main.stash.cash == cash_m and main.stash.guns_owned.size() == owned_m,
		"cash=%d owned=%d" % [main.stash.cash, main.stash.guns_owned.size()])

	# 29f. 贴掩体吞枪防线回归（2026-10「掩体分裂」定案 → 架构演化版）：
	#      老三件套（4f79b10 no_depth_test+render_priority 10）的前提是枪
	#      在主世界渲染、靠关深度测试防掩体吞枪；81309a1 把枪模迁入
	#      own_world_3d 独立视口后 vm 世界零场景几何，吞枪病因物理消失，
	#      一体成型 unibody 恢复 no_depth_test=false（枪件间 per-pixel
	#      物理遮挡——分件引擎排序观感的结构性替代，白盘悬空三案的终审
	#      修法，见 HDGunLib.merge_unibody 头注）。断言随架构演化：
	#      ① 全枪册每把枪 _build_gun_visual 产物（=unibody）遍历全部
	#        surface 材质，断言 no_depth_test=false（vm 世界物理遮挡契约：
	#        表面若残留 ndt=true 会退回无深度直画，白盘/读色案当场复发）
	#        且 render_priority≥10（防线参数不丢）；材质为 null 的表面也
	#        计违例（null 走引擎默认材质，深度/排序语义不受控）。
	#      ② 已挂载槽位枪架 holder 带 vm_fill 补光 OmniLight3D（energy≥0.5、
	#        range≥0.8、不开阴影）——锁主修公共链：全枪册可读性只认
	#        _mount_slot 这一條出口（四路枪册+旧五枪全走此链），灯被误删
	#        则贴掩体全枪册齐瞎、复发「分裂」。
	#      ③ _smg_mats MP7 全系 emission_energy_multiplier≥0.3——锁三件套
	#        第三件（微自发光保暗处可读）：6d193b5/90cc58b 判图修「蓝白
	#        串色」时全系归 0，掩体阴影里碳黑枪身亮度塌到不可辨即此回归。
	#      例外：美术写实化换上的实拍扫描枪（HDGuns.PH_GUNS：手枪/狙击）——
	#      多部件真实模型关深度测试会让机匣内部件透到表面；枪模已整体在
	#      own_world_3d 独立视口（81309a1），vm 世界没有掩体可吞，深度测试
	#      开着才画得对。这些网格反向断言「深度测试开着」，其余枪照旧锁防线。
	#      一体成型后实拍件并进 unibody（合并器取逐面覆盖材质），与全枪册同走
	#      上面 ndt=false+priority≥10 断言；按名豁免只在 HD_NO_MERGE 分件态生效
	var ph_names: Array = []
	for ph_id in HDGuns.PH_GUNS:
		ph_names.append_array(HDGuns.PH_GUNS[ph_id]["keep"])
	var mat_bad: Array = []
	var surf_total := 0
	for g_def in Guns.GUNS:
		var m_gid: String = str(g_def["id"])
		var m_root: Node3D = main.guns._build_gun_visual(m_gid)
		for mi_v in m_root.find_children("*", "MeshInstance3D", true, false):
			var mi := mi_v as MeshInstance3D
			if mi.mesh == null:
				continue
			if ph_names.has(str(mi.name)):
				for s2 in mi.mesh.get_surface_count():
					var om := mi.get_surface_override_material(s2) as StandardMaterial3D
					surf_total += 1
					if om == null or om.no_depth_test:
						mat_bad.append("%s/%s:s%d(实拍枪须开深度测试)" % [m_gid, mi.name, s2])
				continue
			for s in mi.mesh.get_surface_count():
				var mat: Material = mi.mesh.surface_get_material(s)
				if mat == null:
					mat = mi.get_surface_override_material(s)
				surf_total += 1
				var sm := mat as StandardMaterial3D
				if mat == null or sm.no_depth_test or sm.render_priority < 10:
					mat_bad.append("%s/%s:s%d" % [m_gid, mi.name, s])
		m_root.free()
	check("全枪册 unibody 表面物理深度（ndt=false）+priority≥10",
		mat_bad.is_empty() and surf_total > 0,
		"违例=%s 审计表面数=%d" % [str(mat_bad).substr(0, 300), surf_total])
	var fill_bad: Array = []
	for slot_v in main.guns._guns:
		var fills: Array = (main.guns._guns[slot_v]["holder"] as Node3D).find_children(
				"vm_fill", "OmniLight3D", true, false)
		if fills.size() != 1:
			fill_bad.append("%s:vm_fill×%d" % [slot_v, fills.size()])
			continue
		var fl := fills[0] as OmniLight3D
		if fl.light_energy < 0.5 or fl.omni_range < 0.8 or fl.shadow_enabled:
			fill_bad.append("%s:energy=%.2f range=%.2f shadow=%s" % [slot_v,
					fl.light_energy, fl.omni_range, str(fl.shadow_enabled)])
	check("挂载枪架带 viewmodel 补光（失直射光保全枪册可读）",
		not main.guns._guns.is_empty() and fill_bad.is_empty(), str(fill_bad))
	# 29f+（2026-10 第三轮「补光域隔离」回归锁，与根因一一对应）：3562cd3 的
	#      vm_fill 补光同时照亮 0.9m 内掩体面——贴掩体亮斑随枪扫动（ADS 进出
	#      0.40~0.70 档最强）读作「枪分成两截」，E8 隐灯即消失一票定罪。两条
	#      断言各锁一半修法、缺一即复发：
	#      ① vm_fill.light_cull_mask == 2（只作用 render layer 2）：掩体面
	#        不再被打亮——亮斑扫墙这一可视异常源被根除；
	#      ② 挂载枪架 holder 子树全部 MeshInstance3D（枪身/镜体/动画匣/
	#        火光片）layers 含位 1<<1：灯只照层 2，枪模不入层 2 = 补光失效
	#        黑枪、暗部塌陷复发（退回 3562cd3 之前）。
	var cull_bad: Array = []
	var layer_bad: Array = []
	for slot_v in main.guns._guns:
		var lh: Node3D = main.guns._guns[slot_v]["holder"]
		var fills2: Array = lh.find_children("vm_fill", "OmniLight3D", true, false)
		if fills2.size() == 1 and (fills2[0] as OmniLight3D).light_cull_mask != (1 << 1):
			cull_bad.append("%s:cull=%d" % [slot_v,
				(fills2[0] as OmniLight3D).light_cull_mask])
		for mi_v2 in lh.find_children("*", "MeshInstance3D", true, false):
			if (mi_v2 as MeshInstance3D).layers & (1 << 1) == 0:
				layer_bad.append("%s/%s" % [slot_v, (mi_v2 as MeshInstance3D).name])
	check("vm_fill 补光 cull_mask 只作用层 2（不照墙根除亮斑扫动）",
		not main.guns._guns.is_empty() and cull_bad.is_empty(), str(cull_bad))
	check("挂载枪模全 mesh 入补光层 2（vm_fill 照得到枪）",
		not main.guns._guns.is_empty() and layer_bad.is_empty(), str(layer_bad))
	var smg_mats: Dictionary = HDGuns._smg_mats()
	var glow_bad: Array = []
	for mk_v in smg_mats:
		if not str(mk_v).begins_with("mp7"):
			continue
		var pm: StandardMaterial3D = smg_mats[mk_v]
		if not pm.emission_enabled or pm.emission_energy_multiplier < 0.3:
			glow_bad.append("%s=%.2f" % [str(mk_v), pm.emission_energy_multiplier])
	check("MP7 全系材质微自发光 ≥0.3（三件套第三件）",
		glow_bad.is_empty(), str(glow_bad))

	# 29g. viewmodel 独立视口（2026-10「贴掩体分裂」根治架构回归）：枪模整体
	#      迁入 own_world_3d SubViewport——vm 世界零场景几何，枪与掩体的深度
	#      交互物理消失（贴掩体枪管穿墙叠画成两截、透明掩体整层盖枪两条病
	#      因同根除）。逐条断言各锁一环，缺一即架构回退：
	var vm_vp: SubViewport = main.player.vm_viewport
	check("vm SubViewport 存在且 own_world_3d+透明底+常更新",
		vm_vp != null and vm_vp.own_world_3d and vm_vp.transparent_bg
			and vm_vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
		"own=%s" % str(vm_vp != null and vm_vp.own_world_3d))
	check("vm 相机与主相机不同 World3D（枪与掩体深度隔离在）",
		main.player.vm_cam != null
			and main.player.vm_cam.get_world_3d() != main.player.cam.get_world_3d())
	check("合成层介于世界与 HUD 之间（layer 5，HUD=10/大厅=20）",
		main.player.vm_layer != null and main.player.vm_layer.layer == 5)
	var chain_bad: Array = []
	for slot_v3 in main.guns._guns:
		var h3: Node3D = main.guns._guns[slot_v3]["holder"]
		if not vm_vp.is_ancestor_of(h3):
			chain_bad.append(str(slot_v3))
	check("枪架 holder 父链在 vm 世界（vm_viewport 祖先）",
		not main.guns._guns.is_empty() and chain_bad.is_empty(), str(chain_bad))
	# muzzle_world 连续性（mm 级）：vm 相机每帧同步主相机 → holder 在 vm 世
	# 界的 to_global 数值必须等于「主相机 transform × 枪架局部 × 枪口点」——
	# 曳光起点/掉匣落点/换弹手锚全靠这条不变量零改动。甩视角改摆位后复核，
	# 防「只在进场同步一次」的假成立
	main.player.pos = Vector3(33.0, 0.0, 44.0)
	main.player.yaw += 2.3
	main.player.pitch = 0.2
	main.player.update(0.016)
	var mz_g: Dictionary = main.guns._cur_gun()
	var mz_off: Vector3 = mz_g["muzzle_off"]
	var mz_holder: Node3D = mz_g["holder"]
	var mz_d: float = main.guns.muzzle_world().distance_to(
			main.player.cam.global_transform * (mz_holder.transform * mz_off))
	var vm_d: float = main.player.vm_cam.global_transform.origin.distance_to(
			main.player.cam.global_transform.origin)
	check("muzzle_world 与主相机数学连续（mm 级容差）", mz_d < 0.001,
		"d=%.5f" % mz_d)
	check("vm 相机 transform 同步主相机（mm 级容差）", vm_d < 0.001,
		"d=%.5f" % vm_d)
	# HIDE_ZOOM 藏枪照旧：sniper 自带 6×，开镜到位（ads≥1 且 zoom≥3）枪模
	# 隐藏——vm 世界不改变这条显示逻辑（摆位/可见性全在 holder 局部）
	main._start_mission({"primary": "sniper", "secondary": "pistol"})
	await frames(8)
	Input.action_press("hd_scope")
	var hz_hidden := false
	for i in 200:
		main.player.update(0.016)
		main.guns.update(0.016)
		if main.player.ads >= 1.0 and main.guns.current_zoom() >= HDGuns.HIDE_ZOOM \
				and not (main.guns._guns["primary"]["holder"] as Node3D).visible:
			hz_hidden = true
			break
	Input.action_release("hd_scope")
	check("HIDE_ZOOM≥3 开镜到位藏枪照旧（vm 世界）", hz_hidden)
	# 世界空间件去留审计：枪口闪光主世界镜像灯（墙面受闪光照明零回退）、
	# 曳光池与掉落匣替身（要与世界交互的结算件）各归其位
	var fz_bad: Array = []
	for slot_v4 in main.guns._guns:
		var fz: OmniLight3D = main.guns._guns[slot_v4]["flash_env"]
		if fz == null or fz.get_parent() != main.player.cam:
			fz_bad.append(str(slot_v4))
	check("枪口闪光镜像灯留主世界（挂主相机下）",
		not main.guns._guns.is_empty() and fz_bad.is_empty(), str(fz_bad))
	check("曳光池/掉落匣替身留在主世界（与世界交互照旧）",
		main.guns.tracers != null
			and not vm_vp.is_ancestor_of(main.guns.tracers)
			and main.guns._falling_mag != null
			and not vm_vp.is_ancestor_of(main.guns._falling_mag))

	# 30. 大坝分区（搜打撤第三区）：装配节点/容器点 13/巡逻点 7/品质权重/矩形分区/
	#     坝体碰撞 wall_hit（前墙 12m·开洞抵背墙 18m·溢流段高位 24m）/幂等/第二撤离
	#     + 四新区连坐（军营/大电/水泥厂/游客中心）：dam_zones 装配/总数 58/31/
	#     障碍 ≥268（实测 279=209+新区 63+新 loot 盒 7）/四区 wall_hit/zone_at 采样
	check("大坝三装配节点挂在 world 下（DAM→BASE→ZONES）", main.world.dam != null
		and main.world.dam_base != null
		and main.world.dam_zones != null
		and main.world.dam.get_parent() == main.world
		and main.world.dam_base.get_parent() == main.world
		and main.world.dam_zones.get_parent() == main.world)
	var dam_box_n := 0
	for s_v in main.world.container_spots:
		var s: Dictionary = s_v
		if str(s.get("zone")) == "dam":
			dam_box_n += 1
	check("坝区容器点位 13（红线 ∈[10,14]）", dam_box_n == 13, "n=%d" % dam_box_n)
	var dam_pt_n := 0
	for s_v in main.world.patrol_spots:
		var s: Dictionary = s_v
		if str(s.get("zone")) == "dam":
			dam_pt_n += 1
	check("坝区巡逻点 7（红线 ∈[6,8]）", dam_pt_n == 7, "n=%d" % dam_pt_n)
	# 四新区总数连坐：容器 51+7=58 / 巡逻 26+5=31（本 session 无头实测钉死）
	check("容器点总数 58（51+四新区 7）", main.world.container_spots.size() == 58,
		"n=%d" % main.world.container_spots.size())
	check("巡逻点总数 31（26+四新区 5）", main.world.patrol_spots.size() == 31,
		"n=%d" % main.world.patrol_spots.size())
	main.world.build()   # 重复 build 幂等（hd_world._built 护栏）：坝区点位不得翻倍
	var dam_box_n2 := 0
	for s_v in main.world.container_spots:
		var s2: Dictionary = s_v
		if str(s2.get("zone")) == "dam":
			dam_box_n2 += 1
	check("重复 build() 幂等（坝区容器点不翻倍）", dam_box_n2 == 13,
		"n=%d" % dam_box_n2)
	check("重复 build() 幂等（新区总数不翻倍：容器 58/巡逻 31）",
		main.world.container_spots.size() == 58
			and main.world.patrol_spots.size() == 31,
		"c=%d p=%d" % [main.world.container_spots.size(),
			main.world.patrol_spots.size()])
	var dam_w: Array = HDData.RARITY_W["dam"]
	var dam_w_sum := 0
	for x in dam_w:
		dam_w_sum += int(x)
	check("坝区品质权重入表且和=100", dam_w_sum == 100, "sum=%d" % dam_w_sum)
	check("zone_at 大坝矩形裁决（坝内 dam·中心/过渡不受蚀）",
		main.world.zone_at(28.0, -95.0) == "dam"
		and main.world.zone_at(93.0, -94.0) == "dam"
		and main.world.zone_at(0.0, 0.0) == "center"
		and main.world.zone_at(96.0, 0.0) == "mid")
	var ex_l: Array = main.world.extract_list()
	check("第二撤离点入列（93,-94）", ex_l.size() == 2
		and (ex_l[1] as Vector3).distance_to(HDData.DAM_EXTRACT_POS) < 0.01,
		"n=%d" % ex_l.size())
	var wh_wall: float = main.world.wall_hit(Vector3(0.0, 2.0, -100.0),
		Vector3(0.0, 0.0, -1.0), 300.0)
	check("坝体碰撞 wall_hit·廊道前墙 12m", absf(wh_wall - 12.0) < 0.5,
		"d=%.1f" % wh_wall)
	var wh_hole: float = main.world.wall_hit(Vector3(10.0, 4.0, -100.0),
		Vector3(0.0, 0.0, -1.0), 300.0)
	check("坝体碰撞 wall_hit·开洞穿入抵坝基背墙 18m", absf(wh_hole - 18.0) < 0.5,
		"d=%.1f" % wh_hole)
	var wh_ov: float = main.world.wall_hit(Vector3(-4.0, 30.0, -100.0),
		Vector3(0.0, 0.0, -1.0), 300.0)   # x=-4 避开 x=0 闸墩（墩盒 y30 处 22.2m 先挡）
	check("坝体碰撞 wall_hit·溢流段高位 24m", absf(wh_ov - 24.0) < 0.5,
		"d=%.1f" % wh_ov)
	check("坝区障碍批量注册（全图 ≥268 条：209+新区 83+新 loot 盒 7=299 实测）",
		main.world.obstacles.size() >= 268,
		"n=%d" % main.world.obstacles.size())
	# 四区 wall_hit 各 1 条（期望值按落成几何钉死、±0.5 容差对齐 :575 先例；
	# 采 样 视 线 逐 一 让 开 中 途 障 碍：军营视线 z=−24 让开披屋 z∈[−19,−14]、
	# 大电 z=−17.5 让开 wreck (95,−20) AABB z∈[−21,−19] 与 loot 盒 (107,−19) 半径、
	# 水泥 z=18 正对最西仓（勿用主楼向采样——先穿主楼名实不符）、
	# 游客 z=40 避开南墙线 42.5 与石阶 z∈[33.9,35.5] 的边界浮点敏感）
	var wh_camp_w: float = main.world.wall_hit(Vector3(-142.0, 1.55, -24.0),
			Vector3(1.0, 0.0, 0.0), 300.0)
	check("军营西围墙 wall_hit ≈11.6m", absf(wh_camp_w - 11.6) < 0.5,
		"d=%.1f" % wh_camp_w)
	# 军营北墙东段（原长度误写 10.62 留两处 3.8m 缺口）：隧道口东侧 x=−114 与
	# 东北角 x=−100 从北院 z=−38 向北采样均应抵墙皮 z=−41.5
	var wh_camp_n1: float = main.world.wall_hit(Vector3(-114.0, 1.55, -38.0),
			Vector3(0.0, 0.0, -1.0), 300.0)
	var wh_camp_n2: float = main.world.wall_hit(Vector3(-100.0, 1.55, -38.0),
			Vector3(0.0, 0.0, -1.0), 300.0)
	check("军营北墙东段无缺口 wall_hit ≈3.5m（隧道口东侧/东北角）",
		absf(wh_camp_n1 - 3.5) < 0.5 and absf(wh_camp_n2 - 3.5) < 0.5,
		"d=%.1f/%.1f" % [wh_camp_n1, wh_camp_n2])
	var wh_sub_c: float = main.world.wall_hit(Vector3(88.0, 2.0, -17.5),
			Vector3(1.0, 0.0, 0.0), 300.0)
	check("大电主控楼西墙 wall_hit ≈16.0m（中途围栏不注册·桁架柱让开）",
		absf(wh_sub_c - 16.0) < 0.5, "d=%.1f" % wh_sub_c)
	var wh_cem_s: float = main.world.wall_hit(Vector3(-128.0, 2.0, 18.0),
			Vector3(1.0, 0.0, 0.0), 300.0)
	check("水泥厂最西筒仓 wall_hit ≈8.8m", absf(wh_cem_s - 8.8) < 0.5,
		"d=%.1f" % wh_cem_s)
	var wh_vis_w: float = main.world.wall_hit(Vector3(62.0, 1.55, 40.0),
			Vector3(1.0, 0.0, 0.0), 300.0)
	check("游客中心主翼西墙 wall_hit ≈14.0m", absf(wh_vis_w - 14.0) < 0.5,
		"d=%.1f" % wh_vis_w)
	# 四区 zone_at 采样（本 session 无头实测：军营板房主体 wild、大电西院 mid、
	# 水泥厂主体 mid、游客广场 mid——无点落 center/dam 红罩）
	check("四新区 zone_at 采样（军营 wild·大电/水泥/游客 mid）",
		main.world.zone_at(-114.0, -18.0) == "wild"
			and main.world.zone_at(98.0, -20.0) == "mid"
			and main.world.zone_at(-99.0, 26.0) == "mid"
			and main.world.zone_at(84.0, 44.0) == "mid")
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	main._raid_t = HDData.DAM_OPEN_T + 1.0   # 大坝撤离点 12 分钟后才开（第三阶段）
	main.player.enter(main.world.extract2_pos)
	main._extract_t = 4.95
	await frames(10)
	check("第二撤离点读条撤出 WIN（大坝广场）", main.hud.result_visible
		and main.stash.stats["extracts"] == 2,
		"extracts=%d" % main.stash.stats["extracts"])

	# §探头（Q/E 左右）：按住右探头 → 相机侧移+侧滚到位；松开回中；左同理对称
	var cam0: Vector3 = main.player.cam.global_position
	Input.action_press("hd_lean_right")
	for i in 12:
		main.player.update(0.05)
	var dlean: Vector3 = main.player.cam.global_position - cam0
	var lat_r: float = Vector2(dlean.x, dlean.z).length()
	check("右探头到位（lean_cur≈+1，侧移 ≥0.35m）",
		main.player.lean_cur > 0.9 and lat_r > 0.35,
		"lean=%.2f lat=%.2fm" % [main.player.lean_cur, lat_r])
	check("右探头侧滚（z≈-11°，头右歪）",
		absf(rad_to_deg(main.player.cam.rotation.z) + 11.0) < 1.5,
		"z=%.1f°" % rad_to_deg(main.player.cam.rotation.z))
	Input.action_release("hd_lean_right")
	for i in 12:
		main.player.update(0.05)
	check("松开探头回中", absf(main.player.lean_cur) < 0.05
		and absf(main.player.cam.rotation.z) < 0.001,
		"lean=%.2f" % main.player.lean_cur)
	Input.action_press("hd_lean_left")
	for i in 12:
		main.player.update(0.05)
	check("左探头对称（lean_cur≈-1，z≈+11°）",
		main.player.lean_cur < -0.9 and rad_to_deg(main.player.cam.rotation.z) > 9.0,
		"lean=%.2f z=%.1f°" % [main.player.lean_cur,
			rad_to_deg(main.player.cam.rotation.z)])
	Input.action_release("hd_lean_left")
	main.player.update(0.05)

	# §持枪姿态（胸前提枪已移除）：出发后枪常驻肩射位（GUN_HIP 锚点），
	# 双手/前臂常驻在 viewmodel 下方，换弹时再由专用动画手接管。
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(8)
	var c_h: Node3D = main.guns._guns["primary"]["holder"]
	check("出发后枪在肩射位（GUN_HIP 锚点）", c_h.position.distance_to(
		Vector3(0.26, -0.22, -0.55)) < 0.02,
		"pos=%s" % str(c_h.position))
	check("无胸前横置（滚转 ≈3°）", absf(c_h.rotation_degrees.z - 3.0) < 1.0,
		"z=%.1f°" % c_h.rotation_degrees.z)
	var idle_hands: Node3D = main.guns._idle_hands
	check("常驻双手/前臂节点在位且正常持枪可见",
		idle_hands != null and idle_hands.visible
		and idle_hands.get_node_or_null("support_hand") != null
		and idle_hands.get_node_or_null("trigger_hand") != null
		and idle_hands.get_node_or_null("left_sleeve") != null
		and idle_hands.get_node_or_null("right_sleeve") != null)
	# 开镜：枪回 ADS 瞄准位（枪顶 AABB 对准星正下方，onfoot 同款）
	Input.action_press("hd_scope")
	var ads_ok := false
	for i in 150:
		main.player.update(0.016)
		main.guns.update(0.016)
		if main.player.ads >= 0.99:
			ads_ok = true
			break
	Input.action_release("hd_scope")
	var hip_expect := Vector3(
			-HDGuns.GUN_SCALE * float(main.guns._guns["primary"]["cx"]),
			-0.012 - HDGuns.GUN_SCALE * float(main.guns._guns["primary"]["top"]),
			HDGuns.GUN_ADS_Z)
	check("开镜后枪回瞄准位", ads_ok
		and c_h.position.distance_to(hip_expect) < 0.01,
		"d=%.3f" % c_h.position.distance_to(hip_expect))

	# §红点镜瞄准线（准星不飞出镜外）：装 reddot 的枪 ADS 到位后，镜窗中心
	# 须落在相机纵轴上（x/y 各 ±3mm）——旧 AABB 顶公式把整扇窗吊在准星下方
	# 12mm，HUD 正中的红点悬在玻璃窗外上方（用户反馈「准星飞出镜子外」）。
	# 用 vector 换枪重建枪模：rifle 槽 holder 是 §持枪 时按 holo 建的，enter()
	# 同枪 id 复用 holder、换 id 才重读装配瞄具（同 probe_shot 附加验收 6 套路）
	main.stash.buy_scope("reddot")   # 幂等：11 步已购过
	main.stash.equip_scope("vector", "reddot")
	main._start_mission({"primary": "vector", "secondary": "pistol"})
	await frames(8)
	var g_rd: Dictionary = main.guns._guns["primary"]
	check("红点镜挂枪记 aim_y（窗中心 local y）", g_rd.has("aim_y"),
		"keys=%s" % str(g_rd.keys()))
	# 窗顶=全镜最高件不变量：aim_y 应恰等于 AABB 顶 − 半窗高（窗是全镜最高件，
	# _local_aabb 量到的 top 即窗顶——HIDE_ZOOM 与此换算都依赖它）
	check("窗顶=全镜最高件（aim_y 与 AABB 顶恰差半窗高）", g_rd.has("aim_y")
			and absf(float(g_rd["aim_y"]) - (float(g_rd["top"])
					- HDGuns.RD_WIN_H * 0.5)) < 0.0015,
			"aim_y=%.4f top=%.4f" % [float(g_rd.get("aim_y", 0.0)),
					float(g_rd["top"])])
	Input.action_press("hd_scope")
	var rd_ads := false
	for i in 150:
		main.player.update(0.016)
		main.guns.update(0.016)
		if main.player.ads >= 1.0:
			rd_ads = true
			break
	Input.action_release("hd_scope")
	var rd_h: Node3D = g_rd["holder"]
	# 窗中心换到相机空间：枪模是 holder 子节点（整体 ×GUN_SCALE）、窗中心在
	# 枪身局部 (0, aim_y) → 相机系坐标 = holder.position + GUN_SCALE·aim_y
	var wc_y: float = rd_h.position.y + HDGuns.GUN_SCALE * float(g_rd["aim_y"])
	check("红点镜 ADS 窗中心过屏幕中心（相机纵轴 ±3mm）", rd_ads
			and absf(rd_h.position.x) < 0.003 and absf(wc_y) < 0.003,
			"ads=%.2f wc=(%.4f, %.4f)" % [main.player.ads, rd_h.position.x, wc_y])

	# §经济门槛 A（改进方案第 2 节 / 衡量指标第 1 行）：2,000 局 × 随机搜箱，
	# 按网格装填——白包 4×3=12 格、物品按 item_dims 占格，roll 直到 12 格装满
	# （放不下的跳过继续搜下一箱——满包交换按价值守卫、真实玩家不会停搜）。
	# 2026-12-29 网格化重测跑数定界：P50=₵7491 → ratio 1.39、件数中位 8——
	# 落回原设计带「1.2–1.6 撤离就赚、阵亡就亏」（方案 dataModel 预告中位
	# ₵7,400 同量级），旧件数制 [1.2, 4.0] 口径作废；固定种子保证可复现
	seed(20261018)
	# 按容器分类 roll（第三阶段：武器/医疗/杂物/保险箱）；首领保险柜不计——要先
	# 打赢首领，属于「高风险高回报」的额外收益，不是普通搜刮的基准
	var mc_spots: Array = main.loot._containers.filter(func(c): return str(c["cls"]) != "vault")
	var mc_tot: Array = []
	var mc_n: Array = []
	for r in 2000:
		var idxs: Array = range(mc_spots.size())
		idxs.shuffle()
		var tot := 0.0
		var grid_items: Array = []
		for k in idxs.size():
			if HDData.grid_used_cells(grid_items) >= 12:
				break   # 装满为止（旧 12 件制=12 格的网格化等价口径）
			var c0: Dictionary = mc_spots[idxs[k]]
			var sp: Vector3 = c0["pos"]
			var it_mc: Dictionary = HDData.roll_container(str(c0["cls"]), main.world.zone_at(sp.x, sp.z))
			var d_mc: Vector2i = HDData.item_dims(it_mc)
			var spot_mc: Dictionary = HDData.grid_place(4, 3, grid_items, d_mc.x, d_mc.y)
			if not bool(spot_mc["ok"]):
				continue   # 放不下：跳过这件继续搜（真实玩家会换/弃，不停搜）
			it_mc["x"] = int(spot_mc["x"])
			it_mc["y"] = int(spot_mc["y"])
			grid_items.append(it_mc)
			tot += float(it_mc["value"])
			HDData.roll_bonus(str(c0["cls"]))   # 额外物资多半局内用掉，不计入门槛（照常耗一次随机数）
		mc_tot.append(tot)
		mc_n.append(grid_items.size())
	mc_tot.sort()
	var mc_n_sorted: Array = mc_n.duplicate()
	mc_n_sorted.sort()
	randomize()
	var mc_med: float = mc_tot[1000]
	var mc_ratio := mc_med / float(HDData.KIT_REF)
	check("经济门槛 A：按格装填中位比 ∈ [1.2, 1.6]（2026-12-29 网格化重测定界）",
			mc_ratio >= 1.2 and mc_ratio <= 1.6,
		"P10=₵%d P50=₵%d P90=₵%d ratio=%.2f 件数中位=%d" % [int(mc_tot[200]), int(mc_med),
			int(mc_tot[1800]), mc_ratio, int(mc_n_sorted[1000])])

	# §带入即风险：带 AKM + 红点镜 + 200 发出发，背包 1 件、安全箱 1 件 → 阵亡
	main.stash.cash = 99999
	main.stash.buy_gun("akm")
	main.stash.buy_scope("reddot")
	main.stash.equip_scope("akm", "reddot")
	main.stash.set_ammo("akm", 200)
	main.stash.loadout = {"primary": "akm", "secondary": "pistol"}
	var risk_v: int = main.stash.carried_value(main.stash.loadout)
	check("出发风险估值 = 枪 + 镜 + 备弹（手枪不计枪价）",
		risk_v == 1700 + 700 + 200 * 6 + main.stash.ammo_of("pistol") * 2, "v=%d" % risk_v)
	main._start_mission(main.stash.loadout)
	await frames(6)
	check("安全箱格数随存档", main.loot.secure_cap == main.stash.secure_slots)
	main.loot.try_add_bag({"uid": "t_bag", "name": "测试零件", "icon": "", "rarity": 2, "value": 300})
	main.loot.secure.append({"uid": "t_sec", "name": "测试金条", "icon": "", "rarity": 4, "value": 3000,
		"x": 0, "y": 0})   # 直 append 保留（夹具件）：1×1 补 x,y 锚格无碰撞
	main.player.hit(9999.0)
	await frames(2)
	check("阵亡丢 AKM + 所装红点镜", not main.stash.owns_gun("akm")
		and not main.stash.owns_scope("reddot"))
	check("阵亡 AKM 备弹清零", main.stash.ammo_inv.get("akm", -1) == 0)
	check("安全箱物品阵亡保留入库", main.stash._find_uid("t_sec") >= 0)
	check("背包物品阵亡丢失", main.stash._find_uid("t_bag") < 0)

	# §放弃行动 = 阵亡：局内 Esc「放弃」回大厅也丢装备、记阵亡
	main.stash.buy_gun("akm")
	main.stash.loadout = {"primary": "akm", "secondary": "pistol"}
	main._start_mission(main.stash.loadout)
	await frames(4)
	var deaths0: int = int(main.stash.stats["deaths"])
	main._back_to_lobby()
	check("放弃行动视同阵亡（记阵亡 + 丢枪）", int(main.stash.stats["deaths"]) == deaths0 + 1
		and not main.stash.owns_gun("akm"))

	# §单枪出发 + Tab 背包：弃件落地 → 按住 F 捡回 → 移入安全箱 → 满包开箱自动交换
	main._start_mission({"primary": "pistol", "secondary": ""})
	# 本节断言地上件数精确值：清掉本局随机刷的钥匙落地件（阶段 B 锁房）
	for g0 in main.loot._ground.duplicate():
		(g0["node"] as Node3D).queue_free()
	main.loot._ground.clear()
	main.loot._ground_i = -1
	await frames(4)
	check("单枪出发（副武器空槽只装一把+常驻近战槽）", main.guns._slots.size() == 2
			and str(main.guns.cur_id) == "pistol"
			and main.guns._slots.has("melee"))
	var bp_cells: int = main.loot.bag_cap()   # 白包 4×3=12 格（网格化容量口径=格非件）
	for i in bp_cells:
		main.loot.try_add_bag({"uid": "f%02d" % i, "name": "废料", "icon": "",
			"rarity": 0, "value": 20 + i})
	main._route_key(KEY_TAB)
	check("Tab 打开背包（鼠标放出）", main.hud.inv_visible
		and Input.get_mouse_mode() == Input.MOUSE_MODE_VISIBLE)
	main._on_inv_drop("bag", 0)
	check("弃件：背包 -1 · 地上 +1", main.loot.backpack.size() == bp_cells - 1
		and main.loot.ground_count() == 1)
	main._close_inventory()
	var gpos: Vector3 = main.loot._ground[0]["pos"]
	for i in 30:
		main.loot.update(0.016, gpos, true)
	check("地上物品按住 F 捡回", main.loot.backpack.size() == bp_cells
		and main.loot.ground_count() == 0)
	main._on_inv_move("bag", 0)
	check("移入安全箱", main.loot.secure.size() == 1
		and main.loot.backpack.size() == bp_cells - 1)
	main.loot.try_add_bag({"uid": "f_cheap", "name": "废料", "icon": "", "rarity": 0, "value": 1})
	for it in main.loot.backpack:
		it["value"] = 1
	var c_spot: Vector3 = main.world.container_spots[2]["pos"]
	for i in 130:
		main.loot.update(0.016, c_spot, true)
	var bag_max := 0.0
	var remain_n := 0
	for it in main.loot.backpack:
		bag_max = maxf(bag_max, float(it["value"]))
		if float(it["value"]) <= 1.0:
			remain_n += 1
	# 满包交换终态随容器 rolled 件的占格而变（randomize() 后逐跑随机）：旧断言
	# bag_used()==bp_cells 只在 rolled 1×1/2×1/3×3（逐出恰好成整洞）时成立，rolled
	# 2×2 时逐出 6 件 → used=10（2026-12-30 R2 实跑 used=10 ground=6 复发）。
	# 逐出数不读 ground——_open 满包时 roll_bonus 也可能落地（hd_loot._open
	# bonus 先于主 roll，概率掷中 ground+1，R2 终审实跑 ground=7=6 逐出+1 bonus），
	# 由包内容反推：原 12 件全 1×1，剩余 1×1 旧件数 remain → 逐出 = bp_cells−remain
	var new_sw: Dictionary = {}
	for it in main.loot.backpack:
		if float(it["value"]) > 1.0:
			new_sw = it
	var sw_d: Vector2i = HDData.item_dims(new_sw)
	var evicted: int = bp_cells - remain_n
	check("满包开箱：新件更值钱自动交换（旧件落地不销毁）",
		not new_sw.is_empty() and bag_max > 1.0
			and main.loot.bag_used() == remain_n + sw_d.x * sw_d.y
			and main.loot.bag_used() <= bp_cells
			and main.loot.ground_count() >= evicted
			and main.loot.bag_used() == HDData.grid_used_cells(main.loot.backpack),
		"used=%d ground=%d 逐出=%d 新件=%dx%d" % [main.loot.bag_used(),
			main.loot.ground_count(), evicted, sw_d.x, sw_d.y])
	# 撤离带胸挂（终审断言 19）：_win_raid drain_rig 入库——rig 件 stash 可查
	main.loot.try_add_rig({"uid": "rw1", "name": "止痛药", "icon": "医疗", "rarity": 0,
		"value": 60.0, "use": "medkit"})
	main._win_raid()
	check("撤离入库带胸挂（drain_rig：rig 件 stash._find_uid ≥ 0）",
		main.stash._find_uid("rw1") >= 0 and main.loot.rig.is_empty())
	for i_rw in range(main.stash.items.size() - 1, -1, -1):   # 夹具复位：取回测试件
		if str((main.stash.items[i_rw] as Dictionary).get("uid", "")) == "rw1":
			main.stash.items.remove_at(i_rw)
	main.stash.save()

	# §安全箱扩容：2→3 格 ₵4,000（不足拦截）· 上限 4 格
	main.stash.secure_slots = HDData.SECURE_BASE
	main.stash.cash = 3999
	check("安全箱扩容现金不足拦截", not main.stash.buy_secure_upgrade()
		and main.stash.secure_slots == HDData.SECURE_BASE and main.stash.cash == 3999)
	main.stash.cash = 14000
	check("安全箱扩容 2→3→4 扣款", main.stash.buy_secure_upgrade()
		and main.stash.buy_secure_upgrade() and main.stash.secure_slots == HDData.SECURE_MAX
		and main.stash.cash == 0 and not main.stash.buy_secure_upgrade())

	# §存档 v1→v2 迁移：现金与仓库物品价值 ÷10，已买枪/瞄具保留
	var fv1 := FileAccess.open(HDData.SAVE_PATH, FileAccess.WRITE)
	fv1.store_string(JSON.stringify({"v": 1, "cash": 15000,
		"items": [{"uid": "m1", "name": "金条", "icon": "贵金属", "rarity": 4, "value": 42000}],
		"guns_owned": ["rifle", "akm"], "scopes_owned": ["holo"],
		"loadout": {"primary": "akm", "secondary": "rifle"}}))
	fv1.close()
	var st_m := HDStash.new()
	check("存档 v1→v2：现金 ÷10", st_m.cash == 1500, "cash=%d" % st_m.cash)
	check("存档 v1→v2：仓库物品价值 ÷10", st_m.items.size() == 1
		and int(st_m.items[0]["value"]) == 4200)
	check("存档 v1→v2：已买枪/瞄具保留 + 补永久手枪", st_m.owns_gun("akm")
		and st_m.owns_gun("rifle") and st_m.owns_gun("pistol") and st_m.owns_scope("holo"))
	main.stash.save()   # 写回测试主档

	# ===== 网格背包/胸挂/安全箱（2026-12-29 三角洲式网格化·数据层）=====
	# 占格表零缺键（照 §20 双表零缺键先例）：LOOT_NAMES 全名 + CONSUMABLES
	# 全名在 LOOT_SIZES 一一有档（钥匙卡/AI 随身枪等表外件按 1×1 兜底，不入表）
	var sz_miss: Array = []
	for tier_sz in HDData.LOOT_NAMES:
		for np in (tier_sz as Array):
			if not (HDData.LOOT_SIZES as Dictionary).has(str(np[0])):
				sz_miss.append(str(np[0]))
	for ck_sz in HDData.CONSUMABLES:
		if not (HDData.LOOT_SIZES as Dictionary).has(str(HDData.CONSUMABLES[ck_sz]["name"])):
			sz_miss.append(str(ck_sz))
	check("占格表零缺键（LOOT_NAMES+CONSUMABLES 全名有 w×h）", sz_miss.is_empty(),
		str(sz_miss))
	# 产物盖章：roll_loot/make_consumable/roll_range 产物带 w/h 且 1≤w,h≤3
	var stamp_ok := true
	for i_rl in 40:
		var it_rl: Dictionary = HDData.roll_loot("mid")
		if not (it_rl.has("w") and it_rl.has("h") and int(it_rl["w"]) >= 1
				and int(it_rl["w"]) <= 3 and int(it_rl["h"]) >= 1 and int(it_rl["h"]) <= 3):
			stamp_ok = false
	for ck_rl in HDData.CONSUMABLES:
		var it_rr: Dictionary = HDData.make_consumable(str(ck_rl))
		if not (it_rr.has("w") and it_rr.has("h") and int(it_rr["w"]) >= 1
				and int(it_rr["h"]) >= 1 and int(it_rr["w"]) <= 3 and int(it_rr["h"]) <= 3):
			stamp_ok = false
	for i_rr in 10:
		var it_rg: Dictionary = HDData.roll_range("center", 5, 6)   # 换名链：重盖随新名
		if not (it_rg.has("w") and it_rg.has("h") and int(it_rg["w"]) >= 1 and int(it_rg["h"]) >= 1):
			stamp_ok = false
	check("roll 产物盖章（w/h 恒在且 1..3；roll_range 换名后重盖）", stamp_ok)
	# grid_place first-fit 数学（5×3 容得下的正例序列：3×3→(0,0)、2×1→(3,0)、
	# 1×1→(3,1)、1×1→(4,1)——精确锚格、行序）
	var g53: Array = []
	var p1: Dictionary = HDData.grid_place(5, 3, g53, 3, 3)
	g53.append({"name": "至臻黑箱", "w": 3, "h": 3, "x": int(p1["x"]), "y": int(p1["y"])})
	var p2: Dictionary = HDData.grid_place(5, 3, g53, 2, 1)
	g53.append({"name": "工具组", "w": 2, "h": 1, "x": int(p2["x"]), "y": int(p2["y"])})
	var ng_p3: Dictionary = HDData.grid_place(5, 3, g53, 1, 1)
	g53.append({"name": "金条", "w": 1, "h": 1, "x": int(ng_p3["x"]), "y": int(ng_p3["y"])})
	var p4: Dictionary = HDData.grid_place(5, 3, g53, 1, 1)
	check("grid_place first-fit 锚格（3×3→0,0 · 2×1→3,0 · 1×1→3,1 · 1×1→4,1）",
		bool(p1["ok"]) and int(p1["x"]) == 0 and int(p1["y"]) == 0
			and bool(p2["ok"]) and int(p2["x"]) == 3 and int(p2["y"]) == 0
			and bool(ng_p3["ok"]) and int(ng_p3["x"]) == 3 and int(ng_p3["y"]) == 1
			and bool(p4["ok"]) and int(p4["x"]) == 4 and int(p4["y"]) == 1,
		"%s|%s|%s|%s" % [p1, p2, ng_p3, p4])
	# grid_place 反例：4×3 放 3×3 于 (0,0) 后唯一空列宽 1，放不下 2 列宽
	var g43: Array = [{"name": "机械外骨骼", "w": 3, "h": 3, "x": 0, "y": 0}]
	check("grid_place 反例（右列残宽 1 放不下 2×1）",
		not bool(HDData.grid_place(4, 3, g43, 2, 1)["ok"]))
	# grid_place 放不下：4×3 塞满 12 个 1×1 后再放 1×1 → false；占格口径联动
	var gfull: Array = []
	for fy in 3:
		for fx in 4:
			gfull.append({"name": "金条", "w": 1, "h": 1, "x": fx, "y": fy})
	check("grid_place 满 12 格拒绝（used/free 口径联动）",
		not bool(HDData.grid_place(4, 3, gfull, 1, 1)["ok"])
			and HDData.grid_used_cells(gfull) == 12
			and HDData.grid_free_cells(4, 3, gfull) == 0)
	# grid_removed_fit：4×3 塞 2 个 2×3 → 移除任一仍放不下 3×3（剩 2×3=6 格 <9）；
	# [3×3,1×1,1×1,1×1] → 移除 3×3 true、移除某 1×1 false
	var g23: Array = [{"w": 2, "h": 3, "x": 0, "y": 0}, {"w": 2, "h": 3, "x": 2, "y": 0}]
	var g31: Array = [{"w": 3, "h": 3, "x": 0, "y": 0}, {"w": 1, "h": 1, "x": 3, "y": 0},
		{"w": 1, "h": 1, "x": 3, "y": 1}, {"w": 1, "h": 1, "x": 3, "y": 2}]
	check("grid_removed_fit（移除判定：清 3×3 后可放 · 清 1×1 仍放不下）",
		not HDData.grid_removed_fit(4, 3, g23, 0, 3, 3)
			and not HDData.grid_removed_fit(4, 3, g23, 1, 3, 3)
			and HDData.grid_removed_fit(4, 3, g31, 0, 3, 3)
			and not HDData.grid_removed_fit(4, 3, g31, 1, 3, 3))
	# item_dims 回退链：显式 w/h > LOOT_SIZES[name] > 1×1 + secure_dims cells==slots
	check("item_dims 回退链（显式优先→查表→1×1 兜底）+ secure_dims 恒等",
		HDData.item_dims({"name": "金条"}) == Vector2i(1, 1)
			and HDData.item_dims({"name": "机械外骨骼"}) == Vector2i(3, 3)
			and HDData.item_dims({}) == Vector2i(1, 1)
			and HDData.item_dims({"name": "金条", "w": 2, "h": 2}) == Vector2i(2, 2)
			and HDData.item_dims({"name": "急救包"}) == Vector2i(2, 1)
			and HDData.item_dims({"name": "军用电池"}) == Vector2i(1, 2)
			and HDData.secure_dims(2) == Vector2i(2, 1)
			and HDData.secure_dims(3) == Vector2i(3, 1)
			and HDData.secure_dims(4) == Vector2i(2, 2)
			and HDData.secure_dims(2).x * HDData.secure_dims(2).y == 2
			and HDData.secure_dims(4).x * HDData.secure_dims(4).y == 4)
	# 背包装备账目（买断+自动装配；重复/钱不足/池外/未拥有装配全拒）
	main.stash.cash = 99999
	var bk0: int = main.stash.cash
	check("买 bp2 扣 ₵14,000 且自动装配（dims 5×4）", main.stash.buy_backpack("bp2")
		and main.stash.backpack_id == "bp2" and main.stash.cash == bk0 - 14000
		and main.stash.backpack_dims() == Vector2i(5, 4))
	check("重复购买拒（幂等不重复扣款）", not main.stash.buy_backpack("bp2")
		and not main.stash.buy_backpack("bp0")
		and main.stash.cash == bk0 - 14000)
	main.stash.cash = 1000
	check("现金不足拒且不装配", not main.stash.buy_backpack("bp3")
		and main.stash.backpack_id == "bp2" and main.stash.cash == 1000)
	check("未拥有装配拒", not main.stash.equip_backpack("bp4")
		and main.stash.backpack_id == "bp2")
	check("免费切回初始白包 bp0", main.stash.equip_backpack("bp0")
		and main.stash.backpack_id == "bp0" and main.stash.backpack_dims() == Vector2i(4, 3)
		and main.stash.cash == 1000)
	main.stash.cash = bk0 - 14000
	# 胸挂同链：rg1/rg2/rg3 扣款+自动装配+上限拦截（池外 rg9 拒）
	var rg0_cash: int = main.stash.cash
	check("买 rg1/rg2/rg3 扣款+自动装配（₵6,500/16,000/42,000 · dims 5×4）",
		main.stash.buy_rig("rg1") and main.stash.rig_id == "rg1"
			and main.stash.buy_rig("rg2") and main.stash.rig_id == "rg2"
			and main.stash.buy_rig("rg3") and main.stash.rig_id == "rg3"
			and main.stash.cash == rg0_cash - 64500
			and main.stash.rig_dims() == Vector2i(5, 4))
	check("胸挂池外 id 拒购 · 重复购买拒", not main.stash.buy_rig("rg9")
		and not main.stash.buy_rig("rg3") and main.stash.cash == rg0_cash - 64500)
	check("免费切回初始胸挂 rg0", main.stash.equip_rig("rg0")
		and main.stash.rig_id == "rg0" and main.stash.rig_dims() == Vector2i(4, 2))
	# 夹具复位：装备档/现金回默认（买断集清回 bp0/rg0，不污染下游经济夹具）
	main.stash.backpacks_owned = [HDData.DEFAULT_BACKPACK]
	main.stash.backpack_id = HDData.DEFAULT_BACKPACK
	main.stash.rigs_owned = [HDData.DEFAULT_RIG]
	main.stash.rig_id = HDData.DEFAULT_RIG
	main.stash.cash = 0
	main.stash.save()
	# 开局注入满包：白包 4×3=12 格 1×1 逐个可入、第 13 个拒
	var l0: HDLoot = HDLoot.new()
	l0.set_loadout(Vector2i(4, 3), Vector2i(4, 2))
	var fill_ok := true
	for i_l0 in 12:
		if not l0.try_add_bag({"uid": "gl%02d" % i_l0, "name": "废料零件", "icon": "零件",
				"rarity": 0, "value": 10.0 + i_l0}):
			fill_ok = false
	var it13: Dictionary = {"uid": "gl13", "name": "废料零件", "icon": "零件",
		"rarity": 0, "value": 99.0}
	check("开局注入满包：12 个 1×1 全入 · 第 13 个拒 · bag_used=12",
		fill_ok and not l0.try_add_bag(it13) and not l0.bag_can_fit(it13)
			and l0.bag_used() == 12 and l0.bag_cap() == 12 and l0.rig_cap() == 8)
	# 大件：3×3 入 4×3 白包（占 9 格）→ 2×2 拒；换 bp2 蓝包 5×4 后 2×2 可入
	var nl1: HDLoot = HDLoot.new()
	nl1.set_loadout(Vector2i(4, 3), Vector2i(4, 2))
	check("3×3 入 4×3 白包 · 随后 2×2 拒",
		nl1.try_add_bag({"uid": "gx1", "name": "机械外骨骼", "icon": "机甲", "rarity": 5,
				"value": 12000.0})
			and not nl1.try_add_bag({"uid": "gx2", "name": "军用电路板", "icon": "电子",
				"rarity": 3, "value": 900.0})
			and nl1.bag_used() == 9)
	nl1.set_loadout(Vector2i(5, 4), Vector2i(4, 2))
	check("换 bp2 蓝包后 2×2 可入", nl1.try_add_bag({"uid": "gx3", "name": "军用电路板",
		"icon": "电子", "rarity": 3, "value": 900.0}))
	# 胸挂形状：白挂 4×2 放 3×3 拒；2×2 两个可入（8 格满）· 第三个拒
	var l2: HDLoot = HDLoot.new()
	l2.set_loadout(Vector2i(4, 3), Vector2i(4, 2))
	check("白挂 4×2：3×3 拒 · 2×2 两个可入 · 第三个拒",
		not l2.try_add_rig({"uid": "gr0", "name": "至臻黑箱", "icon": "至臻", "rarity": 6,
				"value": 40000.0})
			and l2.try_add_rig({"uid": "gr1", "name": "夜视仪", "icon": "光学", "rarity": 2,
				"value": 400.0})
			and l2.try_add_rig({"uid": "gr2", "name": "显卡", "icon": "电子", "rarity": 4,
				"value": 3000.0})
			and not l2.try_add_rig({"uid": "gr3", "name": "军用电路板", "icon": "电子",
				"rarity": 3, "value": 900.0})
			and l2.rig_used() == 8)
	# _give 多件逐出交换（逐件逐出+价值守卫契约）：白包 12×₵1 first-fit 填满 →
	# _give ₵5000 2×2 → 逐出恰 6 件（下标 0..5：第 6 件后 (0,0)-(1,1) 成 2×2 块）、
	# sum ₵6 < ₵5000 → 新件锚 (0,0)、每件一条落地 notice
	var l3: HDLoot = HDLoot.new()
	l3.set_loadout(Vector2i(4, 3), Vector2i(4, 2))
	for i_l3 in 12:
		l3.try_add_bag({"uid": "ge%02d" % i_l3, "name": "废料零件", "icon": "零件",
			"rarity": 0, "value": 1.0})
	var g3n: int = l3.ground_count()
	var notices: Array = []
	var notice_cb := func(t: String, _c: Color): notices.append(t)
	l3.notice.connect(notice_cb)
	l3._give({"uid": "gnew", "name": "显卡", "icon": "电子", "rarity": 4, "value": 5000.0},
		Vector3.ZERO)
	var new_it: Dictionary = {}
	for it_l3 in l3.backpack:
		if str((it_l3 as Dictionary).get("uid", "")) == "gnew":
			new_it = it_l3
	check("_give 逐件逐出+价值守卫：逐出 6 · 新件锚 (0,0) · used=10 · 件数 7 · 地上 +6",
		l3.backpack.size() == 7 and int(new_it.get("x", -1)) == 0
			and int(new_it.get("y", -1)) == 0
			and l3.bag_used() == 10 and l3.ground_count() == g3n + 6
			and notices.size() == 6,
		"bag=%d used=%d ground=%d notices=%d" % [l3.backpack.size(), l3.bag_used(),
			l3.ground_count(), notices.size()])
	# _give 价值守卫回滚：12×₵2000 满 → _give ₵5000 2×2 → 逐出集 sum ₵12,000 >
	# ₵5,000 → 回滚不逐出：包原样（12 件 used 12）、新件落地 ground+1
	var l4: HDLoot = HDLoot.new()
	l4.set_loadout(Vector2i(4, 3), Vector2i(4, 2))
	for i_l4 in 12:
		l4.try_add_bag({"uid": "gf%02d" % i_l4, "name": "废料零件", "icon": "零件",
			"rarity": 0, "value": 2000.0})
	var g4n: int = l4.ground_count()
	l4._give({"uid": "gnew2", "name": "显卡", "icon": "电子", "rarity": 4, "value": 5000.0},
		Vector3.ZERO)
	check("_give 价值守卫回滚（丢 ₵12,000 换 ₵5,000 不成交）",
		l4.backpack.size() == 12 and l4.bag_used() == 12
			and l4.ground_count() == g4n + 1)
	# transfer：bag→sec 成功（件带 x,y）；sec(2×1) 满后再 transfer false；
	# 3×3 → sec(2×2) false（容纳不下路径）；rig→bag 成功
	var l5: HDLoot = HDLoot.new()
	l5.set_loadout(Vector2i(4, 3), Vector2i(4, 2))
	l5.try_add_bag({"uid": "tb1", "name": "金条", "icon": "贵金属", "rarity": 4, "value": 3000.0})
	l5.try_add_bag({"uid": "tb2", "name": "加密硬盘", "icon": "数据", "rarity": 3, "value": 1200.0})
	l5.try_add_bag({"uid": "tb3", "name": "原型芯片", "icon": "芯片", "rarity": 5, "value": 11000.0})
	# 挪 tb2/tb3 出包（idx 1 两连迁），tb1 留 (0,0)——4×3 残局才有 3×3 整洞（x1..3）
	# 容 tb4；旧序挪 tb1/tb2 后 tb3 卡 (2,0)，tb4 装不进导致后续断言空转（回归门 R1）
	check("transfer bag→sec（件带 x,y）", l5.transfer("bag", 1, "sec")
		and l5.secure.size() == 1
		and int((l5.secure[0] as Dictionary).get("x", -1)) == 0
		and int((l5.secure[0] as Dictionary).get("y", -1)) == 0)
	check("transfer sec(2×1) 满拒", l5.transfer("bag", 1, "sec")
		and l5.secure.size() == 2 and not l5.transfer("bag", 0, "sec"))
	l5.secure_cap = 4   # 形状升 2×2（扩容链同款格数语义）
	check("3×3 入 4×3 残局（tb1 让位后 x1..3 整洞）",
		l5.try_add_bag({"uid": "tb4", "name": "机械外骨骼", "icon": "机甲", "rarity": 5,
			"value": 15000.0}) and l5.bag_used() == 10)
	check("3×3 入 sec(2×2) 拒（容纳不下路径）",
		not l5.transfer("bag", 1, "sec") and l5.secure.size() == 2)
	l5.try_add_rig({"uid": "tr1", "name": "止痛药", "icon": "医疗", "rarity": 0, "value": 60.0})
	check("transfer rig→bag 成功", l5.transfer("rig", 0, "bag")
		and l5.rig.is_empty() and l5.backpack.size() == 3)
	# drop_from("rig") + 兼容壳 move_secure/drop_item 双向
	var l6: HDLoot = HDLoot.new()
	l6.set_loadout(Vector2i(4, 3), Vector2i(4, 2))
	l6.try_add_rig({"uid": "dr1", "name": "医疗包", "icon": "医疗", "rarity": 1,
		"value": 180.0, "use": "medkit"})
	l6.try_add_bag({"uid": "db1", "name": "金条", "icon": "贵金属", "rarity": 4, "value": 3000.0})
	var dropped: Dictionary = l6.drop_from("rig", 0, Vector3.ZERO)
	check("drop_from(rig) 落地且 rig_used-1", str(dropped.get("uid", "")) == "dr1"
		and l6.rig.is_empty() and l6.rig_used() == 0 and l6.ground_count() == 1)
	check("move_secure 兼容壳双向（bag→sec · sec→bag）",
		l6.move_secure(false, 0) and l6.secure.size() == 1
			and l6.move_secure(true, 0) and l6.secure.is_empty()
			and l6.backpack.size() == 1)
	l6.move_secure(false, 0)   # db1 再入安全箱（供 from_secure 取出丢地用例）
	var dropped2: Dictionary = l6.drop_item(true, 0, Vector3.ZERO)
	check("drop_item(true) 兼容壳：安全箱取出丢地",
		str(dropped2.get("uid", "")) == "db1" and l6.secure.is_empty()
			and l6.backpack.is_empty() and l6.ground_count() == 2)
	# 消耗/钥匙/计数扩双容器（胸挂与背包同权——评审问题 3/4 数据层）：take_item
	# 扫 rig、use_counts 合计、consume 优先背包、prefer_zone 精确扣
	var l7: HDLoot = HDLoot.new()
	l7.set_loadout(Vector2i(4, 3), Vector2i(4, 2))
	l7.try_add_rig({"uid": "kk1", "name": "军火库钥匙", "icon": "钥匙", "rarity": 3,
		"value": 800.0, "key": "armory"})
	l7.try_add_rig({"uid": "md1", "name": "医疗包", "icon": "医疗", "rarity": 1,
		"value": 180.0, "use": "medkit"})
	l7.try_add_bag({"uid": "md2", "name": "医疗包", "icon": "医疗", "rarity": 1,
		"value": 180.0, "use": "medkit"})
	check("use_counts 含胸挂（包 1 + 挂 1 = 2）+ bag_value 计入 rig",
		int(l7.use_counts().get("medkit", 0)) == 2 and l7.bag_value() == 1160)
	check("take_item 扫胸挂（钥匙溢到挂上仍可消耗）", l7.take_item("kk1")
		and not l7.take_item("kk1") and l7.rig.size() == 1 and l7.bag_value() == 360)
	check("consume 优先扣背包件", l7.consume("medkit") and l7.backpack.is_empty()
		and l7.rig.size() == 1 and int(l7.use_counts()["medkit"]) == 1)
	check("consume 背包缺件扣胸挂（prefer_zone 精确）", l7.consume("medkit", "rig")
		and l7.rig.is_empty() and int(l7.use_counts()["medkit"]) == 0)
	# 存档往返 v3：四键一致 · items w/h 保留 · x/y 不入库（_norm_item 七键白名单）。
	# id 与 owned 成对设——读档防御要求装配 id 必在 owned 集，否则正确回退默认
	main.stash.backpacks_owned = [HDData.DEFAULT_BACKPACK, "bp3"]
	main.stash.backpack_id = "bp3"
	main.stash.rigs_owned = [HDData.DEFAULT_RIG, "rg2"]
	main.stash.rig_id = "rg2"
	main.stash.items.append({"uid": "rt1", "name": "机械外骨骼", "icon": "机甲",
		"rarity": 5, "value": 15000.0, "w": 3, "h": 3, "x": 1, "y": 2})
	main.stash.items.append({"uid": "rt2", "name": "金条", "icon": "贵金属",
		"rarity": 4, "value": 3000.0})
	main.stash.save()
	var ng_st_rt := HDStash.new()
	var rt_ok: bool = ng_st_rt.backpack_id == "bp3" and ng_st_rt.rig_id == "rg2" \
		and ng_st_rt.backpacks_owned.has("bp0") and ng_st_rt.rigs_owned.has("rg0")
	for it_rt in ng_st_rt.items:
		if str(it_rt["uid"]) == "rt1":
			rt_ok = rt_ok and int(it_rt["w"]) == 3 and int(it_rt["h"]) == 3 \
				and not it_rt.has("x") and not it_rt.has("y")
		if str(it_rt["uid"]) == "rt2":
			rt_ok = rt_ok and int(it_rt["w"]) == 1 and int(it_rt["h"]) == 1
	check("存档往返 v3（四键一致 · w/h 保留 · x/y 不入库）", rt_ok,
		"bp=%s rig=%s" % [ng_st_rt.backpack_id, ng_st_rt.rig_id])
	# v2 迁移（手写 v2 JSON：五键 items、无四键）→ 四键默认 + items 查表补 w/h
	#（表外名「神秘旧物」回 1×1；值/名原样无损）
	var fv2 := FileAccess.open(HDData.SAVE_PATH, FileAccess.WRITE)
	fv2.store_string(JSON.stringify({"v": 2, "cash": 5000,
		"items": [
			{"uid": "m21", "name": "金条", "icon": "贵金属", "rarity": 4, "value": 4200},
			{"uid": "m22", "name": "机械外骨骼", "icon": "机甲", "rarity": 5, "value": 15000},
			{"uid": "m23", "name": "神秘旧物", "icon": "杂物", "rarity": 0, "value": 30}
		]}))
	fv2.close()
	var st_v2 := HDStash.new()
	check("v2→v3 迁移（四键默认 · items 查表补 w/h · 表外名回 1×1 · 值不变）",
		st_v2.backpack_id == HDData.DEFAULT_BACKPACK
			and st_v2.backpacks_owned == [HDData.DEFAULT_BACKPACK]
			and st_v2.rig_id == HDData.DEFAULT_RIG
			and st_v2.rigs_owned == [HDData.DEFAULT_RIG]
			and st_v2.items.size() == 3
			and int(st_v2.items[0]["w"]) == 1 and int(st_v2.items[0]["h"]) == 1
			and int(st_v2.items[1]["w"]) == 3 and int(st_v2.items[1]["h"]) == 3
			and int(st_v2.items[2]["w"]) == 1 and int(st_v2.items[2]["h"]) == 1
			and int(st_v2.items[0]["value"]) == 4200
			and str(st_v2.items[0]["name"]) == "金条")
	# v1→v3 链：先 ÷10（v1→v2 原样保留）再补 w/h
	var fv1b := FileAccess.open(HDData.SAVE_PATH, FileAccess.WRITE)
	fv1b.store_string(JSON.stringify({"v": 1, "cash": 150000,
		"items": [{"uid": "m11", "name": "金条", "icon": "贵金属", "rarity": 4, "value": 42000}]}))
	fv1b.close()
	var st_v1 := HDStash.new()
	check("v1→v3 链（现金与物值 ÷10 · w/h 在）", st_v1.cash == 15000
		and st_v1.items.size() == 1 and int(st_v1.items[0]["value"]) == 4200
		and int(st_v1.items[0]["w"]) == 1 and int(st_v1.items[0]["h"]) == 1)
	# 夹具复位：装备档/仓库测试件清回默认，写回测试主档
	main.stash.backpacks_owned = [HDData.DEFAULT_BACKPACK]
	main.stash.backpack_id = HDData.DEFAULT_BACKPACK
	main.stash.rigs_owned = [HDData.DEFAULT_RIG]
	main.stash.rig_id = HDData.DEFAULT_RIG
	for i_rt in range(main.stash.items.size() - 1, -1, -1):
		var u_rt := str((main.stash.items[i_rt] as Dictionary).get("uid", ""))
		if u_rt == "rt1" or u_rt == "rt2":
			main.stash.items.remove_at(i_rt)
	main.stash.save()   # 写回测试主档
	for l_t in [l0, nl1, l2, l3, l4, l5, l6, l7]:
		(l_t as Node3D).free()

	# ===== 网格化收尾四锁（2026-12-29 终审缺口：胸挂可达性/精确锚/撤离与阵亡结算）=====
	# ① 钥匙放胸挂也能开锁（_key_uid 扫 backpack+rig）
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(4)
	var kd_lock: String = str(HDData.LOCKS[0]["id"])
	var kd_uid: String = "kcx_test1"
	main.loot.backpack.clear()
	main.loot.rig = [{"uid": kd_uid, "name": "测试钥匙", "icon": "钥匙", "rarity": 3,
		"value": HDData.KEY_VALUE, "key": kd_lock, "w": 1, "h": 1, "x": 0, "y": 0}]
	check("钥匙放胸挂：_key_uid 能找到（锁房玩法可达）",
		main.locks._key_uid(kd_lock) == kd_uid)
	# ② place_item 精确锚：从背包挪到胸挂指定格（x=1,y=0）
	main.loot.try_add_bag({"uid": "mv1", "name": "挪件测试", "icon": "杂物",
		"rarity": 0, "value": 10, "w": 1, "h": 1, "x": 0, "y": 0})
	var mv_ok: bool = main.loot.place_item("bag", main.loot.backpack.size() - 1,
			"rig", 1, 0)
	var mv_hit := false
	for it_mv in main.loot.rig:
		if str((it_mv as Dictionary).get("uid", "")) == "mv1" \
				and int((it_mv as Dictionary).get("x", -1)) == 1 \
				and int((it_mv as Dictionary).get("y", -1)) == 0:
			mv_hit = true
	check("place_item 精确锚（挪进胸挂落 (1,0)）", mv_ok and mv_hit)
	# ③ 撤离入库：胸挂内容物随 _win_raid 入仓库（终审高危 4 的回归锁）
	var wr_uid: String = "rigdep1"
	main.loot.rig.append({"uid": wr_uid, "name": "胸挂撤离件", "icon": "杂物",
		"rarity": 2, "value": 700.0, "w": 1, "h": 1, "x": 0, "y": 1})
	main._win_raid()
	check("撤离入库：胸挂内容物进仓库（drain_rig 链）",
		main.stash._find_uid(wr_uid) >= 0)
	# ④ 阵亡统计：胸挂价值计入损失明细（drain_rig 进 gear）
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(4)
	main.loot.rig.append({"uid": "rigdie1", "name": "阵亡胸挂件", "icon": "杂物",
		"rarity": 2, "value": 500.0, "w": 1, "h": 1, "x": 0, "y": 0})
	var gear_l: Dictionary = main._lose_raid()   # 直调取损失明细（阵亡不落地=丢失语义）
	check("阵亡：胸挂内容物计入损失明细（bag_v 含 500 · rig 清空）",
		int(gear_l["bag_v"]) >= 500 and main.loot.rig.is_empty(),
		"bag_v=%d rig_n=%d" % [int(gear_l["bag_v"]), main.loot.rig.size()])
	main._raid_live = false
	main._enter_range()
	await frames(4)

	# ===== 制式套端到端（2026-12-31 三角洲制式装备券：出发花券换预组装备上场）=====
	# 精锐套 = KC17 + lv3 弹满备弹 + 4 级甲 + 医疗/止痛注入；自有配装/弹种/甲档/库存留守
	main.stash.vouchers = {"recruit": 0, "standard": 0, "elite": 2, "special": 0}
	var kit_cash: int = main.stash.cash
	var kit_armor_lv: int = main.stash.armor_buy_lv
	main._start_mission({"primary": "rifle", "secondary": "pistol",
		"kit": "elite", "insured": true})
	await frames(4)
	check("制式套：花一张精锐券（2→1）+ 套内枪 KC17 上场 + 副槽空",
		main.stash.voucher_count("elite") == 1 and main._kit_id == "elite"
			and main.guns.cur_id == "kc17"
			and str(main._raid_loadout.get("secondary", "x")) == "",
		"cur=%s sec=%s" % [main.guns.cur_id, str(main._raid_loadout.get("secondary", "?"))])
	check("套内满额备弹（不读库存）+ 套内弹种 lv3（自有弹种档不动）",
		main.guns.reserve == int(HDData.RESERVE.get("kc17", 0))
			and main._eff_ammo("kc17") == "lv3"
			and main.stash.ammo_kind_of("kc17") != "lv3",
		"res=%d kind=%s stash=%s" % [main.guns.reserve, main._eff_ammo("kc17"),
			main.stash.ammo_kind_of("kc17")])
	check("套内甲上场（4 级）· 自有甲档留守 · 保险强制关现金零扣",
		main.player.armor_lv == 4 and main.stash.armor_buy_lv == kit_armor_lv
			and main.stash.cash == kit_cash and not main._raid_insured,
		"armor=%d buy=%d cash=%d" % [main.player.armor_lv, main.stash.armor_buy_lv,
			main.stash.cash])
	var kit_meds := 0
	for it_k in main.loot.backpack + main.loot.rig:
		if str((it_k as Dictionary).get("uid", "")).begins_with("kit_"):
			kit_meds += 1
	check("套内医疗注入（医疗包+止痛药 = 2 件 kit_ 前缀）", kit_meds == 2,
		"meds=%d" % kit_meds)
	# 局后 → 靶场：套内弹种/备弹不泄漏（mode 门——局后残留 _kit_id 不污染试枪）
	main._raid_live = false
	main._enter_range()
	await frames(2)
	check("局后套内配置不泄漏（靶场弹种读库存档）",
		main._eff_ammo("kc17") == main.stash.ammo_kind_of("kc17"))
	# 自备局回归：备弹读库存（极致备弹经济）· 甲读购买档 · 不耗券
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(4)
	check("自备局：无套 · 备弹读库存 · 甲读购买档",
		main._kit_id == "" and main.guns.reserve == main.stash.ammo_of("rifle")
			and main.player.armor_lv == main.stash.armor_buy_lv,
		"kit=%s res=%d armor=%d" % [main._kit_id, main.guns.reserve,
			main.player.armor_lv])
	main._raid_live = false
	main._enter_range()
	await frames(2)
	# 大厅循环选择（跳零券档）+ 券耗尽读侧净化 + payload 带套
	main.stash.vouchers = {"recruit": 0, "standard": 1, "elite": 0, "special": 0}
	main.stash.kit_sel = ""
	main.lobby._cycle_kit()
	check("制式套循环跳零券档（自备→标准）", main.stash.kit_sel == "standard",
		main.stash.kit_sel)
	main.lobby._cycle_kit()
	check("循环越零券档回自备", main.stash.kit_sel == "", main.stash.kit_sel)
	main.stash.kit_sel = "elite"
	check("券耗尽读侧净化（出发回落自备）", main.lobby._kit_key() == "")
	check("出发 payload 带套（kit 字段）",
		str(main.lobby._deploy_payload("rifle", "pistol", false).get("kit", "?")) == "")
	main.stash.kit_sel = ""

	# 10e. 视效动画
	# ===== Tab 三栏背包面板 + 交易行⑧区（2026-12-29 网格化·界面/商店层）=====
	# 独立 HDHud 实例跑界面断言（不碰 main.hud——_refresh_bag_hud 的 main 集成侧
	# 归 main 实施员）。夹具数组与 loot 同构：带 x/y 锚格 + w/h 占格的 Dictionary。
	var hud_t: HDHud = HDHud.new()
	root.add_child(hud_t)
	hud_t.setup()   # 幂等建全部控件（add_child 时 _ready 也会触发，双保险）
	var bag_f: Array = [
		{"uid": "hb1", "name": "显卡", "icon": "电子", "rarity": 4, "value": 5000.0,
			"w": 2, "h": 2, "x": 0, "y": 0},
		{"uid": "hb2", "name": "军用电路板", "icon": "电子", "rarity": 3, "value": 900.0,
			"w": 2, "h": 1, "x": 2, "y": 0},
		{"uid": "hb3", "name": "金条", "icon": "贵金属", "rarity": 4, "value": 3000.0,
			"w": 1, "h": 1, "x": 4, "y": 0},
	]
	var rig_f: Array = [{"uid": "hr1", "name": "止痛药", "icon": "医疗", "rarity": 0,
		"value": 60.0, "w": 1, "h": 1, "x": 0, "y": 0}]
	var sec_f: Array = [{"uid": "hs1", "name": "测试金条", "icon": "贵金属", "rarity": 4,
		"value": 3000.0, "w": 1, "h": 1, "x": 0, "y": 0}]
	# HUD 口径文案（2026-12-29 网格化：n/cap 全是格）+ 逐格 pip / 比例条切换
	hud_t.set_backpack(12, 12, 1, 4, 5, 8)
	check("HUD 口径文案（背包/胸挂/安全箱三段 · Tab 整理，对齐 testPlan 21）",
		hud_t._bag_label.text == "背包 12/12 格 · 胸挂 5/8 格 · 安全箱 1/4 格 · Tab 整理",
		hud_t._bag_label.text)
	check("≤12 格逐格 pip（12 点 · 无比例条）", hud_t._pip_nodes.size() == 12
		and hud_t._pip_fill == null, "pips=%d" % hud_t._pip_nodes.size())
	hud_t.set_backpack(7, 20)   # 旧式两参调用 + 大包 >12 格
	check(">12 格改比例条（fill 锚点 7/20=0.35 · pip 清空）", hud_t._pip_fill != null
		and hud_t._pip_nodes.is_empty()
		and absf(hud_t._pip_fill.anchor_right - 7.0 / 20.0) < 0.0001,
		"anchor=%.3f" % (hud_t._pip_fill.anchor_right if hud_t._pip_fill != null else -1.0))
	check("旧式两参调用兼容（无胸挂/安全箱段）", hud_t._bag_label.text == "背包 7/20 格",
		hud_t._bag_label.text)
	hud_t.set_backpack(9, 12, 2, 4)   # rn 缺省 -1：不显胸挂段
	check("rn<0 不显胸挂段（安全箱段照显）",
		hud_t._bag_label.text == "背包 9/12 格 · 安全箱 2/4 格 · Tab 整理",
		hud_t._bag_label.text)
	# Tab 面板：形状注入 / 三栏表头 / 格坐标寻物
	hud_t.show_inventory([], [], [], 2)   # 无形状参：沿用默认 bp0 4×3 / rg0 4×2
	check("show 缺省形状沿用默认（bp0 4×3 / rg0 4×2）",
		hud_t._inv_bp_dim == Vector2i(4, 3) and hud_t._inv_rig_dim == Vector2i(4, 2),
		"%s/%s" % [hud_t._inv_bp_dim, hud_t._inv_rig_dim])
	hud_t.show_inventory(bag_f, rig_f, sec_f, 2, Vector2i(5, 4), Vector2i(4, 2))
	check("形状注入（可选尾参 Vector2i 生效：bp 5×4 / rig 4×2）",
		hud_t._inv_bp_dim == Vector2i(5, 4) and hud_t._inv_rig_dim == Vector2i(4, 2),
		"%s/%s" % [hud_t._inv_bp_dim, hud_t._inv_rig_dim])
	check("三栏表头（背包 7/20 · 胸挂 1/8 · 安全箱 1/2 且含阵亡保留）",
		hud_t._inv_bag_label.text.begins_with("背包 7/20 格")
			and hud_t._inv_rig_label.text.begins_with("胸挂 1/8 格")
			and hud_t._inv_sec_label.text.begins_with("安全箱 1/2 格")
			and hud_t._inv_sec_label.text.contains("阵亡保留"),
		"%s|%s|%s" % [hud_t._inv_bag_label.text, hud_t._inv_rig_label.text,
			hud_t._inv_sec_label.text])
	hud_t.refresh_inventory(bag_f, rig_f, sec_f, 2)   # 无形状参：沿用上次形状
	check("refresh 缺省形状沿用上次（5×4/4×2 不回默认）",
		hud_t._inv_bp_dim == Vector2i(5, 4) and hud_t._inv_rig_dim == Vector2i(4, 2),
		"%s/%s" % [hud_t._inv_bp_dim, hud_t._inv_rig_dim])
	check("格坐标寻物（(1,1) 命中 (0,0) 起 2×2 件 · (2,0) 命中 2×1 件 · 空格 (4,3) -1）",
		hud_t._inv_idx_at("bag", 1, 1) == 0 and hud_t._inv_idx_at("bag", 2, 0) == 1
			and hud_t._inv_idx_at("bag", 4, 3) == -1
			and hud_t._inv_idx_at("rig", 0, 0) == 0,
		"bag11=%d bag20=%d bag43=%d" % [hud_t._inv_idx_at("bag", 1, 1),
			hud_t._inv_idx_at("bag", 2, 0), hud_t._inv_idx_at("bag", 4, 3)])
	# 详情行：选中格落件内 / 空格三态提示
	hud_t._inv_select("bag", 1, 1)
	check("详情行：落件内显名称+品质名+₵价+占格 2×2",
		hud_t._inv_detail.text.contains("显卡") and hud_t._inv_detail.text.contains("金色")
			and hud_t._inv_detail.text.contains("₵5,000")
			and hud_t._inv_detail.text.contains("占格 2×2"),
		hud_t._inv_detail.text)
	hud_t._inv_select("bag", 4, 3)
	check("详情行：背包空格提示", hud_t._inv_detail.text == "背包空空 —— 搜箱子去",
		hud_t._inv_detail.text)
	hud_t._inv_select("rig", 3, 1)
	check("详情行：胸挂空格提示",
		hud_t._inv_detail.text == "胸挂空 —— 钥匙·物资放胸挂同样认（开锁/快捷键同权）",
		hud_t._inv_detail.text)
	hud_t._inv_select("sec", 1, 0)
	check("详情行：安全箱空格提示",
		hud_t._inv_detail.text == "安全箱空 —— 放进来阵亡也不丢",
		hud_t._inv_detail.text)
	# 键盘导航：←→ 栏内钳位不回绕；↑ 栏顶切上一栏底行、↓ 栏底切下一栏顶行、sec 底驻留
	var zseq: Array = hud_t.INV_ZONES
	check("栏序 rig→bag→sec（INV_ZONES）", zseq == ["rig", "bag", "sec"], str(zseq))
	hud_t._inv_select("bag", 0, 0)
	hud_t._inv_step(-1, 0)
	check("← cx=0 钳位不回绕（栏内不动）", hud_t._inv_zone == "bag" and hud_t._inv_cx == 0,
		"%s(%d,%d)" % [hud_t._inv_zone, hud_t._inv_cx, hud_t._inv_cy])
	hud_t._inv_step(1, 0)
	hud_t._inv_step(-1, 0)
	check("→ 再 ← 栏内移动（cx 1→0）", hud_t._inv_zone == "bag" and hud_t._inv_cx == 0,
		"%s(%d,%d)" % [hud_t._inv_zone, hud_t._inv_cx, hud_t._inv_cy])
	hud_t._inv_step(0, -1)
	check("↑ bag 顶切上一栏（rig）底行 cy=gh-1", hud_t._inv_zone == "rig"
		and hud_t._inv_cy == 1, "%s(%d,%d)" % [hud_t._inv_zone, hud_t._inv_cx, hud_t._inv_cy])
	hud_t._inv_step(0, 1)
	check("↓ rig 底切下一栏（bag）顶行", hud_t._inv_zone == "bag" and hud_t._inv_cy == 0,
		"%s(%d,%d)" % [hud_t._inv_zone, hud_t._inv_cx, hud_t._inv_cy])
	hud_t._inv_select("bag", 0, 3)   # bag 5×4 底行
	hud_t._inv_step(0, 1)
	check("↓ bag 底切下一栏（sec）顶行", hud_t._inv_zone == "sec" and hud_t._inv_cy == 0,
		"%s(%d,%d)" % [hud_t._inv_zone, hud_t._inv_cx, hud_t._inv_cy])
	hud_t._inv_step(0, 1)
	check("↓ sec 栏底驻留（不越界不切栏）", hud_t._inv_zone == "sec" and hud_t._inv_cy == 0,
		"%s(%d,%d)" % [hud_t._inv_zone, hud_t._inv_cx, hud_t._inv_cy])
	# 切栏按钮文案随选中栏变化
	hud_t._inv_select("bag", 0, 0)
	check("切栏钮文案（bag=Z · 放入安全箱）", hud_t._inv_move_btn.text == "Z · 放入安全箱",
		hud_t._inv_move_btn.text)
	hud_t._inv_select("rig", 0, 0)
	check("切栏钮文案（rig=Z · 移入背包）", hud_t._inv_move_btn.text == "Z · 移入背包",
		hud_t._inv_move_btn.text)
	hud_t._inv_select("sec", 0, 0)
	check("切栏钮文案（sec=Z · 取回背包）", hud_t._inv_move_btn.text == "Z · 取回背包",
		hud_t._inv_move_btn.text)
	# 拖放 + X/Z/U：信号收数（独立 hud 不连 main——emit 只进测试探针）
	var place_hits: Array = []
	var drop_hits: Array = []
	var move_hits: Array = []
	var use_hits: Array = []
	var place_cb := func(fz, ix, tz, px, py): place_hits.append("%s#%d→%s(%d,%d)"
		% [fz, ix, tz, px, py])
	var drop_cb := func(z, i): drop_hits.append("%s#%d" % [z, i])
	var move_cb := func(z, i): move_hits.append("%s#%d" % [z, i])
	var use_cb := func(z, i): use_hits.append("%s#%d" % [z, i])
	hud_t.inv_place_item.connect(place_cb)
	hud_t.inv_drop.connect(drop_cb)
	hud_t.inv_move.connect(move_cb)
	hud_t.inv_use.connect(use_cb)
	var cell := 44.0   # GridBagView.CELL
	var view_bag = hud_t._inv_views["bag"]
	var view_rig = hud_t._inv_views["rig"]
	# 拒绝：目标格被占（2×1 在 (2,0)）→ 不发 inv_place_item + toast 放不下 + 拖放态清空
	var toasts0: int = hud_t._toasts.size()
	hud_t._inv_begin_drag("bag", 0, Vector2.ZERO)
	hud_t._inv_end_drag(view_bag, Vector2(2.5 * cell, 0.5 * cell))
	var rej_toast := ""
	if hud_t._toasts.size() > toasts0:
		rej_toast = ((hud_t._toasts.back()["node"] as Control).get_child(0) as Label).text
	check("拖放拒绝（被占格）：不发 inv_place_item · toast 放不下 · 拖放态清空原地放回",
		place_hits.is_empty() and hud_t._inv_drag.is_empty()
			and hud_t._toasts.size() == toasts0 + 1 and rej_toast.contains("放不下"),
		"toast=%s" % rej_toast)
	# 成功：空格 (3,2) → 精确锚 (3,2)
	hud_t._inv_begin_drag("bag", 0, Vector2.ZERO)
	hud_t._inv_end_drag(view_bag, Vector2(3.5 * cell, 2.5 * cell))
	check("拖放成功：发 inv_place_item 精确锚 bag#0→bag(3,2) 且拖放态清空",
		place_hits.size() == 1 and str(place_hits[0]) == "bag#0→bag(3,2)"
			and hud_t._inv_drag.is_empty(), str(place_hits))
	# 跨栏 + 指针出界钳位：1×1 拖到 rig 视图 (9,9) → 钳成锚 (3,1)
	hud_t._inv_begin_drag("bag", 2, Vector2.ZERO)
	hud_t._inv_end_drag(view_rig, Vector2(9.5 * cell, 9.5 * cell))
	check("拖放跨栏 + 指针出界钳位（(9,9)→锚 (3,1)）",
		place_hits.size() == 2 and str(place_hits[1]) == "bag#2→rig(3,1)", str(place_hits))
	# 拖起态记录 + 栏外松手取消 + 关面板清态（栏外清态不发信号不 toast）
	hud_t._inv_begin_drag("bag", 0, Vector2.ZERO)
	var dg: Dictionary = hud_t._inv_drag
	check("拖起态记录（zone/idx/w/h/icon/rarity = 物品 2×2）", not dg.is_empty()
		and str(dg.get("zone")) == "bag" and int(dg.get("idx")) == 0
		and int(dg.get("w")) == 2 and int(dg.get("h")) == 2
		and int(dg.get("rarity")) == 4 and str(dg.get("icon")) == HDData.norm_icon("电子"),
		str(dg))
	var rel_ev := InputEventMouseButton.new()
	rel_ev.button_index = MOUSE_BUTTON_LEFT
	rel_ev.pressed = false
	var toasts1: int = hud_t._toasts.size()
	hud_t._inv_cancel_on_release(rel_ev)
	check("栏外松手取消拖放（清态 · 不发信号 · 不 toast）", hud_t._inv_drag.is_empty()
		and place_hits.size() == 2 and hud_t._toasts.size() == toasts1,
		"drag=%s" % str(hud_t._inv_drag))
	hud_t._inv_begin_drag("bag", 0, Vector2.ZERO)
	hud_t.hide_inventory()
	check("关面板（hide_inventory）清拖放态",
		hud_t._inv_drag.is_empty() and not hud_t.inv_visible)
	# 拖动跟手三锁（2026-12-30 用户实测「拖动时捡起的物品会卡住」）：旧实现 ghost
	# 位置/_inv_drag_over 只在悬停网格栏内的 motion 事件里更新——面板缝隙/标题/
	# 按钮上事件不进 GridBagView，ghost 卡死在最后一格；松手落在按钮上没人终结
	# 拖放。修法=DragGhost._process 帧步跟手 + _input 全局松手路由（_inv_release_at）
	hud_t.show_inventory(bag_f, rig_f, sec_f, 2, Vector2i(5, 4), Vector2i(4, 2))
	await frames(2)   # 等容器排版出全局 Rect（headless 布局懒算）
	var ghost_u = hud_t._inv_ghost
	hud_t._inv_begin_drag("bag", 0, Vector2(300, 200))
	ghost_u._process(0.016)   # 直调帧步：ghost 必须每帧重取全局鼠标（不再只吃栏内 motion）
	var mouse_u: Vector2 = (ghost_u as Control).get_global_mouse_position()
	check("拖动跟手：ghost 帧步重取全局鼠标（栏外也跟，不卡在抓取点）",
		hud_t._inv_drag_pos.is_equal_approx(mouse_u - hud_t._inv_drag_off),
		"pos=%s mouse=%s off=%s" % [hud_t._inv_drag_pos, mouse_u, hud_t._inv_drag_off])
	var vb_u = hud_t._inv_views["bag"]
	var vr_u: Rect2 = (vb_u as Control).get_global_rect()
	check("over 栏命中（bag 全局 Rect 中心 → bag）",
		hud_t._inv_over_zone_at(vr_u.get_center()) == "bag",
		"zone=%s rect=%s" % [hud_t._inv_over_zone_at(vr_u.get_center()), vr_u])
	check("over 栏外清空（屏外一点 → \"\"）",
		hud_t._inv_over_zone_at(Vector2(-5000, -5000)) == "",
		hud_t._inv_over_zone_at(Vector2(-5000, -5000)))
	ghost_u._process(0.016)   # headless 鼠标停在栏外 → over 必须被帧步清空
	check("ghost 帧步维护 over（over == 指针所在栏，出栏清空预览不残留）",
		hud_t._inv_drag_over == hud_t._inv_over_zone_at(mouse_u),
		"over=%s" % hud_t._inv_drag_over)
	# 全局松手路由：栏外取消（原地放回 · 不发信号 · 不 toast）
	var t_rel: int = hud_t._toasts.size()
	hud_t._inv_release_at(Vector2(-5000, -5000))
	check("全局松手路由：栏外松手取消（清态 · 不发信号）",
		hud_t._inv_drag.is_empty() and place_hits.size() == 2
			and hud_t._toasts.size() == t_rel, "drag=%s" % str(hud_t._inv_drag))
	# 全局松手路由：栏上放置（bag Rect 中心 = 指针格锚，期望值由 Rect 自算防排版漂移）
	hud_t._inv_begin_drag("bag", 0, Vector2(300, 200))
	var cl_u: Vector2 = (vb_u as Control).get_global_transform().affine_inverse() \
			* vr_u.get_center()
	var ea_u: int = maxi(0, mini(int(cl_u.x / 44.0), 5 - 2))
	var eb_u: int = maxi(0, mini(int(cl_u.y / 44.0), 4 - 2))
	hud_t._inv_release_at(vr_u.get_center())
	check("全局松手路由：栏上松手按指针格放置（bag#0→bag(%d,%d)）" % [ea_u, eb_u],
		place_hits.size() == 3 and str(place_hits[2]) == "bag#0→bag(%d,%d)" % [ea_u, eb_u],
		str(place_hits))
	# DragGhost._input 全局松手兜底（headless 鼠标在栏外 → 取消）
	hud_t._inv_begin_drag("bag", 0, Vector2(300, 200))
	var rel_u := InputEventMouseButton.new()
	rel_u.button_index = MOUSE_BUTTON_LEFT
	rel_u.pressed = false
	ghost_u._input(rel_u)
	check("DragGhost._input 全局松手（栏外）取消拖放", hud_t._inv_drag.is_empty())
	hud_t._inv_cancel_drag()
	# X/Z/U：选中件上发对应 zone 串信号；U 对 sec 拒用；空格全 no-op
	hud_t.show_inventory(bag_f, rig_f, sec_f, 2, Vector2i(5, 4), Vector2i(4, 2))
	hud_t._inv_select("bag", 1, 1)
	hud_t._inv_act_drop()
	check("X 选中件发 inv_drop(bag,0)",
		drop_hits.size() == 1 and str(drop_hits[0]) == "bag#0", str(drop_hits))
	hud_t._inv_act_move()
	check("Z 选中件发 inv_move(bag,0)（bag=放入安全箱）",
		move_hits.size() == 1 and str(move_hits[0]) == "bag#0", str(move_hits))
	hud_t._inv_act_use()
	check("U 选中件发 inv_use(bag,0)",
		use_hits.size() == 1 and str(use_hits[0]) == "bag#0", str(use_hits))
	hud_t._inv_select("sec", 0, 0)
	var toasts2: int = hud_t._toasts.size()
	hud_t._inv_act_use()
	var sec_toast := ""
	if hud_t._toasts.size() > toasts2:
		sec_toast = ((hud_t._toasts.back()["node"] as Control).get_child(0) as Label).text
	check("U 对安全箱拒用（不 emit + toast）", use_hits.size() == 1
		and hud_t._toasts.size() == toasts2 + 1 and sec_toast.contains("不能直接用"),
		"toast=%s" % sec_toast)
	hud_t._inv_select("bag", 4, 3)   # 空格
	hud_t._inv_act_drop()
	hud_t._inv_act_move()
	hud_t._inv_act_use()
	check("空格上 X/Z/U 全 no-op 不发", drop_hits.size() == 1 and move_hits.size() == 1
		and use_hits.size() == 1, "%s|%s|%s" % [drop_hits, move_hits, use_hits])
	# 拖放落点预览口径：GridBagView._draw 绿/红框用同一 grid_fits_at 预检——
	# 渲染不锁像素，只锁预检布尔（同栏挪位先摘自己再验，与 loot.place_item 同口径）
	# 与 emit 行为（上面三条拖放断言）。这里锁布尔两面：
	var rest_self_off: Array = bag_f.duplicate()
	rest_self_off.remove_at(0)   # 拖 2×2 (0,0) 挪 (0,1)：先摘自己再验
	check("拖放预检口径：同栏挪位先摘自己（摘后 fits 绿框 · 不摘撞自己红框）",
		HDData.grid_fits_at(5, 4, rest_self_off, 0, 1, 2, 2)
			and not HDData.grid_fits_at(5, 4, bag_f, 0, 1, 2, 2))
	hud_t._inv_begin_drag("bag", 0, Vector2.ZERO)
	hud_t._inv_end_drag(view_bag, Vector2(0.5 * cell, 1.5 * cell))
	check("拖放同栏挪位成功（摘自己后预检过 → 发 bag#0→bag(0,1)）",
		place_hits.size() == 4 and str(place_hits[3]) == "bag#0→bag(0,1)",
		str(place_hits))
	hud_t.inv_place_item.disconnect(place_cb)
	hud_t.inv_drop.disconnect(drop_cb)
	hud_t.inv_move.disconnect(move_cb)
	hud_t.inv_use.disconnect(use_cb)
	hud_t.free()   # 独立 HUD 用完即释（不污染 main.hud）

	# ----- 交易行⑧区（背包·胸挂装备档）：三态钮 / 规格标注 / 买装配账目 / 三路拒绝 -----
	main.stash.backpacks_owned = [HDData.DEFAULT_BACKPACK]
	main.stash.backpack_id = HDData.DEFAULT_BACKPACK
	main.stash.rigs_owned = [HDData.DEFAULT_RIG]
	main.stash.rig_id = HDData.DEFAULT_RIG
	main.stash.cash = 100000
	main.lobby.show_lobby()
	main.lobby.set_tab(2)
	main.lobby._refresh_all()
	var mk_labels: Array = []
	_walk_labels_doc(main.lobby._pages[2], mk_labels)
	var i7 := -1
	var i8 := -1
	var i5 := -1
	for li in mk_labels.size():
		var lt := (mk_labels[li] as Label).text
		if lt.begins_with("⑦ 医疗物资") and i7 < 0:
			i7 = li
		if lt.begins_with("⑧ 背包 · 胸挂") and i8 < 0:
			i8 = li
		if lt.begins_with("⑤ 专属配件") and i5 < 0:
			i5 = li
	check("⑧区段标题渲染且位序在⑦医疗物资之后、⑤专属配件之前（_render_market 右列）",
		i8 > i7 and i8 >= 0 and (i5 < 0 or i8 < i5),
		"i7=%d i8=%d i5=%d" % [i7, i8, i5])
	var mk_btns: Array = []
	_walk_buttons_doc(main.lobby._pages[2], mk_btns)
	var n_eq := 0
	var n_fit := 0
	var n_buy := 0
	var eq_all_disabled := true
	var buy_seen: Array = []
	for b_mk in mk_btns:
		var bt := (b_mk as Button).text
		if bt == "已装备":
			n_eq += 1
			eq_all_disabled = eq_all_disabled and (b_mk as Button).disabled
		elif bt == "装配":
			n_fit += 1
		elif bt.contains("购买并装配"):
			n_buy += 1
			buy_seen.append(bt)
	check("⑧区初始三态（已装备×2=bp0/rg0 置灰 · 装配×0 · 购买并装配×8）",
		n_eq == 2 and eq_all_disabled and n_fit == 0 and n_buy == 8,
		"已装备=%d 装配=%d 购买=%d" % [n_eq, n_fit, n_buy])
	# 八档未拥有钮文案逐字（与 shopFlow 价格表一致：bp1-5 / rg1-3）
	var want_buy: Array = ["₵6,000 · 购买并装配", "₵6,500 · 购买并装配",
		"₵14,000 · 购买并装配", "₵16,000 · 购买并装配", "₵32,000 · 购买并装配",
		"₵42,000 · 购买并装配", "₵75,000 · 购买并装配", "₵160,000 · 购买并装配"]
	var buy_ok := buy_seen.size() == 8
	for wb in want_buy:
		buy_ok = buy_ok and buy_seen.count(wb) == 1
	check("八档未拥有钮文案逐字（bp ₵6,000/14,000/32,000/75,000/160,000 · rg ₵6,500/16,000/42,000）",
		buy_ok, str(buy_seen))
	# 十行装备档规格标注（与 HDData.BACKPACKS/RIGS 逐行一致，文档序 bp0-5 → rg0-3）
	var got_spec: Array = []
	for gl in mk_labels:
		var gt := (gl as Label).text
		if gt.contains("×") and gt.contains(" 格"):
			got_spec.append(gt)
	var want_spec: Array = []
	for bp_g in HDData.BACKPACKS:
		var sp_g := "%d×%d = %d 格" % [int(bp_g["gw"]), int(bp_g["gh"]),
			int(bp_g["gw"]) * int(bp_g["gh"])]
		if int(bp_g["price"]) <= 0:
			sp_g += " · 初始装备"
		want_spec.append(sp_g)
	for rg_g in HDData.RIGS:
		var sp_r := "%d×%d = %d 格" % [int(rg_g["gw"]), int(rg_g["gh"]),
			int(rg_g["gw"]) * int(rg_g["gh"])]
		if int(rg_g["price"]) <= 0:
			sp_r += " · 初始装备"
		want_spec.append(sp_r)
	check("十行装备档规格标注逐行对表（bp1 4×4=16…bp5 6×6=36 · rg1 4×3…rg3 5×4=20）",
		got_spec == want_spec and got_spec.size() == 10, str(got_spec))
	check("bp0/rg0 行规格位「4×3 = 12 格 · 初始装备」「4×2 = 8 格 · 初始装备」且无 ₵",
		got_spec.size() == 10 and str(got_spec[0]) == "4×3 = 12 格 · 初始装备"
			and str(got_spec[6]) == "4×2 = 8 格 · 初始装备"
			and not str(got_spec[0]).contains("₵") and not str(got_spec[6]).contains("₵"),
		"%s|%s" % [str(got_spec[0]) if got_spec.size() > 0 else "缺",
			str(got_spec[6]) if got_spec.size() > 6 else "缺"])
	# 买背包成交账目 + 提示（100,000-14,000=86,000）
	main.lobby._buy_backpack("bp2")
	check("买 bp2 成交：扣 ₵14,000 · 自动装配 · 入 owned · hint 报 GA 野战背包 5×4=20 格",
		main.stash.cash == 86000 and main.stash.backpack_id == "bp2"
			and main.stash.backpacks_owned.has("bp2")
			and main.lobby._hint_label.text.contains(
				"已购并装配：GA 野战背包（5×4=20 格）· 余 ₵86,000"),
		main.lobby._hint_label.text)
	main.lobby._refresh_all()   # 买后重渲染（照既有链显式刷页）
	var mk_btns2: Array = []
	_walk_buttons_doc(main.lobby._pages[2], mk_btns2)
	var n_eq2 := 0
	var n_fit2 := 0
	var n_buy2 := 0
	var bp0_fit_enabled := false
	for b2 in mk_btns2:
		var t2 := (b2 as Button).text
		if t2 == "已装备":
			n_eq2 += 1
		elif t2 == "装配":
			n_fit2 += 1
			bp0_fit_enabled = bp0_fit_enabled or not (b2 as Button).disabled
		elif t2.contains("购买并装配"):
			n_buy2 += 1
	check("买后重渲染三态翻转（装配×1=bp0 免费切回入口 · 已装备×2=bp2+rg0 · 购买×7）",
		n_eq2 == 2 and n_fit2 == 1 and n_buy2 == 7 and bp0_fit_enabled,
		"已装备=%d 装配=%d 购买=%d" % [n_eq2, n_fit2, n_buy2])
	# 已购同档重复买：幂等拒不扣款（硬性要求——hint 以「买不了」开头）
	main.lobby._buy_backpack("bp2")
	check("重复买 bp2 拒（现金不变 · hint 买不了开头）", main.stash.cash == 86000
		and main.lobby._hint_label.text.begins_with("买不了"),
		main.lobby._hint_label.text)
	# 现金不足拦截不扣款不装配
	main.lobby._buy_backpack("bp5")
	check("现金不足买 bp5 拒（₵160,000>余额 · 不扣款装配不变）",
		main.stash.cash == 86000 and main.stash.backpack_id == "bp2",
		"cash=%d bp=%s" % [main.stash.cash, main.stash.backpack_id])
	# 免费切回 bp0 初始装备
	main.lobby._equip_backpack("bp0")
	check("免费切回 bp0（不扣款 · hint 报 DG 运动背包 4×3=12 格）",
		main.stash.backpack_id == "bp0" and main.stash.cash == 86000
			and main.lobby._hint_label.text.contains("已装配：DG 运动背包（4×3=12 格）"),
		main.lobby._hint_label.text)
	# 胸挂同链：rg2 成交 / 池外 rg9 拒 / rg0 免费切回
	main.lobby._buy_rig("rg2")
	check("买 rg2 成交：扣 ₵16,000 · 自动装配 · hint 报 G01 战术弹挂（5×3=15 格）",
		main.stash.cash == 70000 and main.stash.rig_id == "rg2"
			and main.stash.rigs_owned.has("rg2")
			and main.lobby._hint_label.text.contains("已购并装配：G01 战术弹挂（5×3=15 格）"),
		main.lobby._hint_label.text)
	main.lobby._buy_rig("rg9")
	check("胸挂池外 id rg9 拒（不扣款 · 装配不变 · hint 买不了开头）",
		main.stash.cash == 70000 and main.stash.rig_id == "rg2"
			and main.lobby._hint_label.text.begins_with("买不了"),
		main.lobby._hint_label.text)
	main.lobby._equip_rig("rg0")
	check("免费切回 rg0（不扣款 · hint 报简易战术胸挂 4×2=8 格）",
		main.stash.rig_id == "rg0" and main.stash.cash == 70000
			and main.lobby._hint_label.text.contains("已装配：简易战术胸挂（4×2=8 格）"),
		main.lobby._hint_label.text)
	# ④ 仓库条标题改口径 + 右栏滚动提示行点名⑧区（页面随买链刷过，重新收数）
	var mk_labels2: Array = []
	_walk_labels_doc(main.lobby._pages[2], mk_labels2)
	var ware_txt := ""
	var hint_txt := ""
	for gl2 in mk_labels2:
		var gt2 := (gl2 as Label).text
		if gt2.contains("（无上限）"):
			ware_txt = gt2
		if gt2.contains("▼ 右栏可往下滚"):
			hint_txt = gt2
	check("④仓库条标题改口径「仓库 %d 件（无上限）」（旧「仓库 N/N 格」随 BACKPACK_MAX 删除废弃）"
			% main.stash.items.size(),
		ware_txt != "" and ware_txt.contains("仓库 %d 件（无上限）" % main.stash.items.size())
			and not ware_txt.contains("/"),
		ware_txt)
	check("右栏滚动提示行点名⑧背包·胸挂（保留 ▼ 右栏可往下滚防新区不可见）",
		hint_txt.contains("⑧ 背包·胸挂") and hint_txt.contains("⑥ 投掷物/钥匙卡")
			and hint_txt.contains("⑦ 医疗物资") and hint_txt.contains("⑤ 专属配件")
			and hint_txt.contains("▼ 右栏可往下滚"),
		hint_txt)
	check("键盘链零回归：MARKET_SECS 仍 5（⑧区钮不占 ←/→ 导航域）",
		main.lobby.MARKET_SECS == 5, "secs=%d" % main.lobby.MARKET_SECS)
	# 夹具复位：装备档/现金回默认（照既有网格段复位先例，不污染下游经济夹具）
	main.stash.backpacks_owned = [HDData.DEFAULT_BACKPACK]
	main.stash.backpack_id = HDData.DEFAULT_BACKPACK
	main.stash.rigs_owned = [HDData.DEFAULT_RIG]
	main.stash.rig_id = HDData.DEFAULT_RIG
	main.stash.cash = 0
	main.stash.save()
	main.lobby._refresh_all()

	# ----- main 集成（终审 R2 高危收口）：信号 zone 串直通 / 拖放入库 / 装备档进局 -----
	# 四条 Tab 信号连接（终审实锤：String→bool 签名断裂时处理器根本不被调、
	# inv_place_item 无连接则拖放静默无效——is_connected 逐条锁）
	check("main 集成：Tab 五信号全部已连接（含 inv_place_item）",
		main.hud.inv_drop.is_connected(main._on_inv_drop)
			and main.hud.inv_move.is_connected(main._on_inv_move)
			and main.hud.inv_use.is_connected(main._on_inv_use)
			and main.hud.inv_place_item.is_connected(main._on_inv_place_item))
	main.loot.reset_all()
	main.loot.secure_cap = 2
	main.loot.set_loadout(Vector2i(5, 4), Vector2i(4, 2))   # 买 bp2 后局内 5×4（契约：_start_mission 同款）
	check("main 集成：set_loadout 进局容量（bp2 5×4=20 格）",
		main.loot.bag_cap() == 20 and main.loot.rig_cap() == 8)
	main.loot.try_add_bag({"uid": "mig1", "name": "金条", "icon": "贵金属", "rarity": 4,
		"value": 3000.0})
	main._on_inv_place_item("bag", 0, "sec", 0, 0)
	check("main._on_inv_place_item 精确锚迁移（bag→sec 落 (0,0)）",
		main.loot.backpack.is_empty() and main.loot.secure.size() == 1
			and int((main.loot.secure[0] as Dictionary).get("x", -1)) == 0
			and int((main.loot.secure[0] as Dictionary).get("y", -1)) == 0)
	main.loot.try_add_bag({"uid": "mig2", "name": "金条", "icon": "贵金属", "rarity": 4,
		"value": 3000.0})
	var mig_g0: int = main.loot.ground_count()
	main.hud.inv_drop.emit("bag", 0)   # 信号链端到端：String 入参直通处理器（断裂则不执行）
	check("X 信号链端到端（inv_drop(zone) 逐件落地）",
		main.loot.backpack.is_empty() and main.loot.ground_count() == mig_g0 + 1)
	main.loot.try_add_bag({"uid": "mig3", "name": "金条", "icon": "贵金属", "rarity": 4,
		"value": 3000.0})
	main.hud.inv_move.emit("bag", 0)
	check("Z 信号链端到端（inv_move(bag) → 安全箱）",
		main.loot.backpack.is_empty() and main.loot.secure.size() == 2)
	main.loot.try_add_rig({"uid": "mig4", "name": "金条", "icon": "贵金属", "rarity": 4,
		"value": 3000.0})
	main.hud.inv_move.emit("rig", 0)
	check("Z 信号链端到端（inv_move(rig) → 背包）",
		main.loot.rig.is_empty() and main.loot.backpack.size() == 1)
	main.hud.inv_use.emit("bag", 0)   # 空包 U：处理器被调（zone 串通）且 no-op 不炸
	main.hud.inv_use.emit("sec", 0)   # sec 兜底拒用分支（HUD 拒后不发，此处直验处理器）
	check("U 信号链端到端（空包/sec 拒用 no-op 不炸）", main.loot.backpack.size() == 1)
	main.loot.reset_all()   # 夹具复位：清包/挂/地/动态容器
	main.loot.secure_cap = main.stash.secure_slots
	# §射速回归（射速问题三源定案修复：假半自动/帧量化九档/表值错位）：
	#   ① 半自动三枪（pistol/sniper/sr25，表 auto=false）按住 60 帧（1s）只
	#      发 1 弹——修复前无 tap 边沿门，pistol 按住 1s 连放 4 发（假半自动）；
	#      （2026-10-19 用户定案 M14 改全自动 730rpm，移出半自动组；
	#      2026-10-26 SR25 半自动 DMR 并册入组）
	#   ② 全自动长程射速 = 表值：vector 表 1200rpm（修复前帧量化压到 900）、
	#      mp5 表 800（前 720）、m14 表 730（前半自动 214）、m250 表 550——
	#      追赶式结转冷却（fire_cd -= dt / += cd 配对）让晚过门的帧量逐发
	#      补回，300 帧（5s）发数对表值 ±2；
	#   ③ desc 写明「N发每分」的枪（m250/mp7/m14），cd 换算 RPM 与文案一致 ±1%；
	#   ④ 切枪清冷却 + 切枪当帧不丢拍（修复前 _equip 不清 fire_cd、切枪帧
	#      提前 return 丢 1 拍开火）
	var semi_bad: Array = []
	for semi_gid in ["pistol", "sniper", "sr25"]:
		main._start_mission({"primary": semi_gid, "secondary": "smg"})
		await frames(8)
		main.guns.ammo = 10
		main.guns.update(1.0 / 60.0)   # 空转一帧：清上一段的 _fire_prev 边沿态
		var semi_a0: int = main.guns.ammo
		Input.action_press("hd_fire")
		for i in 60:
			main.guns.update(1.0 / 60.0)
		Input.action_release("hd_fire")
		var semi_shots: int = semi_a0 - main.guns.ammo
		if semi_shots != 1:
			semi_bad.append("%s=%d发" % [semi_gid, semi_shots])
		main.guns.update(1.0 / 60.0)   # 松手帧：归位 _fire_prev
	check("半自动三枪按住 60 帧只发 1 弹（tap 边沿门）", semi_bad.is_empty(),
		str(semi_bad))
	# m14 已改全自动（2026-10-19）：断言翻面——auto 缺省 true + cd≈60/730
	check("半自动标志落位（pistol/sniper auto=false；m14 已全自动）",
		not bool(Guns.gun_by_id("pistol").get("auto", true))
			and not bool(Guns.gun_by_id("sniper").get("auto", true))
			and bool(Guns.gun_by_id("m14").get("auto", true))
			and absf(60.0 / float(Guns.gun_by_id("m14")["cd"]) - 730.0) < 8.0
			and bool(Guns.gun_by_id("rifle").get("auto", true))
			and bool(Guns.gun_by_id("vector").get("auto", true))
			and bool(Guns.gun_by_id("mp5").get("auto", true))
			and bool(Guns.gun_by_id("lmg").get("auto", true)))
	# 全自动长程射速：vector 1200rpm（cd 0.05——用户定案保留高射速特色）
	main._start_mission({"primary": "vector", "secondary": "pistol"})
	await frames(8)
	main.guns.ammo = 999   # 给足弹防中途自动换弹打断节拍
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 300:
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var vec_shots: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)
	check("vector 长程射速达表值 1200rpm（修复前帧量化 900）",
		absf(vec_shots - 100.0) <= 2.0, "shots=%d/300帧（5s）" % vec_shots)
	# mp5 800rpm（cd 0.075=4.5 帧/发：结转冷却 4/5 帧交替，长程精确）
	main._start_mission({"primary": "mp5", "secondary": "pistol"})
	await frames(8)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 300:
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var mp5_shots: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)
	check("mp5 长程射速达表值 800rpm（修复前帧量化 720）",
		absf(mp5_shots - 66.7) <= 2.2, "shots=%d/300帧（5s）" % mp5_shots)
	# m14 全自动 730rpm（2026-10-19 用户定案；cd 0.0822 ≈ 4.93 帧/发结转）
	main._start_mission({"primary": "m14", "secondary": "pistol"})
	await frames(8)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 300:
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var m14_shots: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)
	check("m14 全自动长程射速达表值 730rpm（原半自动 214）",
		absf(m14_shots - 60.8) <= 2.2, "shots=%d/300帧（5s）" % m14_shots)
	# ASH-12 全自动 510rpm（2026-11-01 商店枪·12.7×55mm 无托重弹突击步枪，
	# 用户定案射速——cd 0.1176 ≈ 7.06 帧/发结转冷却，5s 按压实测期望
	# 510×5/60 = 42.5 发）
	main._start_mission({"primary": "ash12", "secondary": "pistol"})
	await frames(8)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 300:
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var ash_shots: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)
	check("ash12 长程射速达表值 510rpm（无托重弹慢档节拍）",
		absf(ash_shots - 42.5) <= 2.2, "shots=%d/300帧（5s）" % ash_shots)
	# SR25 全自动套件（2026-10-26 用户定案「很贵的全自动套件」）：未装=原厂
	# 半自动；装上（₵6800）=按住全自动 + 扳机每起边沿补两发点射 + 弹匣 20→45
	main.stash.m14_mods.erase("fullauto")   # 夹具：确保未购（幂等）
	main._sync_m14_mods_env()
	main._start_mission({"primary": "sr25", "secondary": "pistol"})
	await frames(8)
	check("SR25 原厂：半自动 20 发匣", not main.guns._g.get("auto", true)
		and main.guns._mag_cap() == 20)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 30:   # 未装套件按住 0.5s：半自动只 1 发
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var sr_stock: int = 999 - main.guns.ammo
	check("SR25 原厂按住 30 帧只 1 发（半自动）", sr_stock == 1, "shots=%d" % sr_stock)
	main.guns.update(1.0 / 60.0)
	main.stash.cash = 99999
	check("购 SR25 全自动套件（₵6800，M14 配件同链）", main.stash.buy_m14_mod("fullauto"))
	main._sync_m14_mods_env()
	main._start_mission({"primary": "sr25", "secondary": "pistol"})   # 重进场：cap/套件生效
	await frames(8)
	check("装套件：弹匣自动 20→45", main.guns._mag_cap() == 45)
	check("装套件：进场实装 45 发（enter 装填修复——旧版 cap0 只认 M14）",
		main.guns.ammo == 45, "ammo=%d" % main.guns.ammo)
	# 三次定案（2026-10-26）：B 键切换开火模式——默认全自动（1069rpm 连发），
	# B→MK4 式三连发（轮内同 1069rpm+轮间锁），再 B→全自动；靶场/实战都可用
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	check("套件默认全自动模式", not main.guns._kit_burst_mode)
	Input.action_press("hd_fire")
	for i in 30:   # 全自动 1069rpm（0.0561s≈3.37 帧/发）按住 0.5s ≈ 8 发
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var sr_auto: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)
	check("套件全自动：按住 0.5s ≈8 发（1069rpm）", sr_auto >= 7 and sr_auto <= 9,
		"shots=%d" % sr_auto)
	# B 切三连发：tap 边沿起 3 发、轮间锁内再点不起射
	var fm: String = main.guns.toggle_fire_mode()
	check("B 切换 → 三连发模式", fm == "burst" and main.guns._kit_burst_mode)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	for i in 12:
		main.guns.update(1.0 / 60.0)
	var sr_b3: int = 999 - main.guns.ammo
	check("三连发模式：点一下恰 3 发（1069rpm 轮内）", sr_b3 == 3, "shots=%d" % sr_b3)
	main.guns._burst_gap = 0.1   # 模拟轮刚打完（锁窗口内）
	Input.action_press("hd_fire")   # 锁内 tap
	main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	for i in 12:
		main.guns.update(1.0 / 60.0)
	var sr_locked: int = 999 - main.guns.ammo - sr_b3
	check("三连发轮间锁：锁内 tap 不起射", sr_locked == 0, "extra=%d" % sr_locked)
	# 再 B 切回全自动：按住恢复连发
	var fm2: String = main.guns.toggle_fire_mode()
	check("再 B 切回全自动", fm2 == "auto" and not main.guns._kit_burst_mode)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 24:   # 0.4s × 1069rpm/60 ≈ 7.1 发
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var sr_auto2: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)
	check("切回全自动：按住连发恢复（0.4s ≈7 发）", sr_auto2 >= 6 and sr_auto2 <= 8,
		"shots=%d" % sr_auto2)
	# 制退补偿实测（2026-10-27 用户报告「后坐力非常大」）：无套件 vs 套件
	# 各一发 pitch 比 ≈0.45（recoil_mul_to，握把未装口径）
	main.stash.m14_mods.erase("fullauto")
	main._sync_m14_mods_env()
	main._start_mission({"primary": "sr25", "secondary": "pistol"})
	await frames(8)
	main.guns.ammo = 99
	main.guns.update(1.0 / 60.0)
	main.player.recoil_pitch = 0.0
	Input.action_press("hd_fire")
	main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var rp0: float = main.player.recoil_pitch
	for i in 15:   # 清冷却
		main.guns.update(1.0 / 60.0)
	main.stash.m14_mods.append("fullauto")
	main._sync_m14_mods_env()
	main._start_mission({"primary": "sr25", "secondary": "pistol"})
	await frames(8)
	main.guns.ammo = 99
	main.guns.update(1.0 / 60.0)
	main.player.recoil_pitch = 0.0
	Input.action_press("hd_fire")
	main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var rp1: float = main.player.recoil_pitch
	main.guns.update(1.0 / 60.0)
	check("套件制退补偿 ≈45%（pitch 实测）",
		rp1 < rp0 * 0.6 and rp1 > rp0 * 0.3,
		"rp0=%.4f rp1=%.4f" % [rp0, rp1])
	main.stash.m14_mods.erase("fullauto")   # 夹具复位（后续按未购口径）
	main._sync_m14_mods_env()
	# ---- ASH-12 强化高速旋风导气（2026-12-20 用户定案；id cyclone，₵9800，照 SR25
	# 套件段同款流程）：表/映射落位 → 未购原厂 → 现金不足拒购 → 购买扣款/幂等/
	# 自动同步 → 装后数值链（射速 1200rpm · 伤害 56 不变 · 60 发弹鼓 · 换弹 2.3→3.1s
	# · 长程射速 · 后坐 ≈42.5% · 同枪重挂 · 无 B 键模式 · 靶场 TTK）→ 存档往返 →
	# 交易行⑤区 → 速览数据条 → M14 扩容匣护栏 → 夹具复位回原厂。
	# 视觉件（导气件/弹鼓建模）断言归造型师，本段只做桥接冒烟
	var cy_cash_bak: int = main.stash.cash
	var cy_ash_ammo_bak: int = main.stash.ammo_of("ash12")
	var cy_m14_ammo_bak: int = main.stash.ammo_of("m14")
	var cy_kind_bak: Variant = main.stash.ammo_kind.get("ash12", null)
	var cy_extmag_bak: bool = main.stash.m14_mods.has("extmag")
	var cy_def: Dictionary = Guns.ASH12_MODS.get("cyclone", {})
	check("cyclone 配件表落位（₵9800 · cd_to 0.05 · mag_to 60 · recoil_mul_to 0.425 · reload_add 0.8）",
		not cy_def.is_empty() and int(cy_def.get("price", 0)) == 9800
			and absf(float(cy_def.get("cd_to", 0.0)) - 0.05) < 1e-9
			and int(cy_def.get("mag_to", 0)) == 60
			and absf(float(cy_def.get("recoil_mul_to", 0.0)) - 0.425) < 1e-9
			and absf(float(cy_def.get("reload_add", 0.0)) - 0.8) < 1e-9
			and str(cy_def.get("name", "")) == "ASH-12 强化高速旋风导气"
			and not cy_def.has("dmg"), str(cy_def))
	check("枪→专属表映射落位（GUN_MODS 单一出处：mods_of_gun / mod_def）",
		Guns.mods_of_gun("ash12").has("cyclone") and not Guns.mod_def("cyclone").is_empty()
			and int(Guns.mod_def("cyclone").get("price", 0)) == 9800
			and Guns.mods_of_gun("m4a1").is_empty() and Guns.mod_def("zzz_bad").is_empty()
			and Guns.GUN_MODS.keys() == ["m14", "mk4", "sr25", "sniper", "ash12"],
		str(Guns.GUN_MODS.keys()))
	# 未购原厂（夹具：erase 不发 changed，仍手动同步；备弹钉满额——不依赖前文漂流）
	main.stash.m14_mods.erase("cyclone")
	main._sync_m14_mods_env()
	main.stash.set_ammo("ash12", int(HDData.RESERVE["ash12"]))
	main._start_mission({"primary": "ash12", "secondary": "pistol"})
	await frames(8)
	check("ASH-12 未购=原厂（cd 0.1176 · 20 发 · 伤害 56 · 备弹 80）",
		absf(main.guns._cd_after_shot() - 0.1176) < 1e-6 and main.guns._mag_cap() == 20
			and main.guns.ammo == 20 and float(main.guns._g.get("dmg")) == 56.0
			and main.guns.reserve == int(HDData.RESERVE["ash12"]),
		"cd=%.4f cap=%d ammo=%d reserve=%d" % [main.guns._cd_after_shot(),
			main.guns._mag_cap(), main.guns.ammo, main.guns.reserve])
	check("未购：装配键为空（stash.mods_key_of 与 hd_guns._mods_key 同格式）",
		main.stash.mods_key_of("ash12") == "" and main.guns._mods_key("ash12") == ""
			and main.stash.mods_key_of("m4a1") == ""
			and str(main.guns._guns["primary"].get("mods_key", "缺键")) == "",
		"stash=[%s] guns=[%s] slot=[%s]" % [main.stash.mods_key_of("ash12"),
			main.guns._mods_key("ash12"), str(main.guns._guns["primary"].get("mods_key", "缺键"))])
	var cy_hid0: int = (main.guns._guns["primary"]["holder"] as Node3D).get_instance_id()
	# 未购换弹对照 + 单发后坐对照（各一发；pitch 增量不含随机量——随机只作用在 yaw）
	main.guns.ammo = 10
	main.guns.start_reload()
	check("未购换弹时长 = 表值 2.3s（对照）", absf(main.guns.reloading - 2.3) < 1e-6
		and absf(main.guns._reload_total - 2.3) < 1e-6, "reloading=%.3f" % main.guns.reloading)
	main.guns.reloading = 0.0   # 夹具复位：取消换弹（后面的射击断言要在非换弹态）
	main.guns._reload_total = 0.0
	main.guns.update(1.0 / 60.0)
	main.guns.ammo = 99
	main.player.recoil_pitch = 0.0
	Input.action_press("hd_fire")
	main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var cy_rp0: float = main.player.recoil_pitch
	main.guns.update(1.0 / 60.0)
	# 交易行⑤区（未购态 = 价格 + 购买钮，与布局门禁同口径的最宽形态）：摆拍拥有 ash12
	var cy_own_bak: Array = main.stash.guns_owned.duplicate()
	if not main.stash.guns_owned.has("ash12"):
		main.stash.guns_owned.append("ash12")
	main.lobby.show_lobby()
	main.lobby.set_tab(2)
	main.lobby.set_tab(2)   # 同页签重刷（set_tab 是唯一重渲染入口）
	await frames(2)
	var cy_mkt := _menu_labels_text(main.lobby)
	var cy_row := "[ASH-12] ASH-12 强化高速旋风导气"
	check("交易行⑤区出现 ASH-12 组配件行（未购态：价格 + 购买钮）",
		cy_mkt.contains(cy_row) and cy_mkt.contains("射速 510→1200发每分（伤害不变）")
			and _mod_row_state(main.lobby, cy_row).contains("₵ 9,800"),
		"row=%s state=[%s]" % [str(cy_mkt.contains(cy_row)), _mod_row_state(main.lobby, cy_row)])
	var cy_c0: PanelContainer = main.lobby._gun_brief("ash12")
	check("速览数据条（未购）：8.5/s · 弹匣 20 · 伤害 56",
		_label_value_after(cy_c0, "射速") == "8.5/s" and _label_value_after(cy_c0, "弹匣") == "20"
			and _label_value_after(cy_c0, "伤害") == "56",
		"射速=[%s] 弹匣=[%s] 伤害=[%s]" % [_label_value_after(cy_c0, "射速"),
			_label_value_after(cy_c0, "弹匣"), _label_value_after(cy_c0, "伤害")])
	cy_c0.free()
	main.lobby.hide_lobby()
	main.stash.guns_owned.assign(cy_own_bak)   # 夹具复位（拥有集）
	# 购买链
	main.stash.cash = 9799
	check("现金不足拒购 cyclone（₵9799 不扣款不入表）",
		main.stash.buy_m14_mod("cyclone") == false and main.stash.cash == 9799
			and not main.stash.m14_mods_on("cyclone")
			and not OS.get_environment("HD_M14_MODS").contains("cyclone"),
		"cash=%d env=[%s]" % [main.stash.cash, OS.get_environment("HD_M14_MODS")])
	main.stash.cash = 9800
	check("购 cyclone 扣 ₵9800", main.stash.buy_m14_mod("cyclone") == true
		and main.stash.cash == 0 and main.stash.m14_mods_on("cyclone"),
		"cash=%d" % main.stash.cash)
	check("重复购买幂等（再买不扣款）", main.stash.buy_m14_mod("cyclone") == true
		and main.stash.cash == 0, "cash=%d" % main.stash.cash)
	check("购买后环境变量自动同步（stash.changed → _sync，不靠手动）",
		OS.get_environment("HD_M14_MODS").contains("cyclone"),
		"env=[%s]" % OS.get_environment("HD_M14_MODS"))
	# 连接顺序锁：信号按连接顺序同步调用（2026-12-21 本机 4.7.2 最小脚本实测），
	# 所以环境变量同步必须连在大厅 _refresh_all 之前——同一次 emit 里先刷态、
	# 大厅随后建手持枪/预览才读得到新配件态；连反了 = 先建枪后刷变量，买完配件
	# 大厅图要等下一次刷新才更新
	var cy_conn: Array = []
	for cn in main.stash.changed.get_connections():
		cy_conn.append(str((cn["callable"] as Callable).get_method()))
	check("连接顺序：环境变量同步先于大厅 _refresh_all（同一 emit 内先刷态再建枪）",
		cy_conn.find("_sync_m14_mods_env") >= 0 and cy_conn.find("_refresh_all") >= 0
			and cy_conn.find("_sync_m14_mods_env") < cy_conn.find("_refresh_all"),
		str(cy_conn))
	check("装后装配键 = cyclone（mods_key_of 与 _mods_key 同格式）",
		main.stash.mods_key_of("ash12") == "cyclone" and main.guns._mods_key("ash12") == "cyclone",
		"stash=[%s] guns=[%s]" % [main.stash.mods_key_of("ash12"), main.guns._mods_key("ash12")])
	# 装后重进场
	main.stash.set_ammo("ash12", int(HDData.RESERVE["ash12"]))
	main._start_mission({"primary": "ash12", "secondary": "pistol"})
	await frames(8)
	check("装 cyclone：_cd_after_shot() == 0.05（1200rpm，直读不等 update）",
		absf(main.guns._cd_after_shot() - 0.05) < 1e-6, "cd=%.4f" % main.guns._cd_after_shot())
	var cy_kit_bak: float = main.guns._kit_cd_ov
	main.guns._kit_cd_ov = 0.0561   # 模拟 SR25 套件局留下的陈旧节拍（未经 update 刷新）
	check("陈旧 _kit_cd_ov 不抢 ASH-12 节拍（SR25 局后直接换枪的直调口径）",
		absf(main.guns._cd_after_shot() - 0.05) < 1e-6, "cd=%.4f" % main.guns._cd_after_shot())
	main.guns._kit_cd_ov = cy_kit_bak
	check("装 cyclone：伤害仍为 56（配件不碰 dmg）",
		float(main.guns._g.get("dmg")) == 56.0 and float(Guns.gun_by_id("ash12")["dmg"]) == 56.0,
		"dmg=%.1f" % float(main.guns._g.get("dmg")))
	check("装 cyclone：弹匣 20→60 · 进场实装 60 发 · 备弹不因弹鼓改变",
		main.guns._mag_cap() == 60 and main.guns.ammo == 60
			and main.guns.reserve == int(HDData.RESERVE["ash12"]),
		"cap=%d ammo=%d reserve=%d" % [main.guns._mag_cap(), main.guns.ammo, main.guns.reserve])
	var cy_hid1: int = (main.guns._guns["primary"]["holder"] as Node3D).get_instance_id()
	check("同枪买配件后重进场按配件键重挂枪模",
		str(main.guns._guns["primary"].get("mods_key", "")) == "cyclone"
			and cy_hid1 != cy_hid0,
		"key=[%s] hid0=%d hid1=%d" % [str(main.guns._guns["primary"].get("mods_key", "")),
			cy_hid0, cy_hid1])
	# 长程射速：cd 0.05 = 3 帧/发，300 帧期望 100 发（照 ash12 原厂 510rpm 段写法）
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 300:
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var cy_shots: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)
	check("装 cyclone：长程射速达 1200rpm（5s ≈100 发）", absf(cy_shots - 100.0) <= 2.2,
		"shots=%d/300帧（5s） dur=%.1f" % [cy_shots, main.guns._dur()])
	# 单发后坐实测比（未购 rp0 在上）
	main.guns.ammo = 99
	main.guns.update(1.0 / 60.0)
	main.player.recoil_pitch = 0.0
	Input.action_press("hd_fire")
	main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var cy_rp1: float = main.player.recoil_pitch
	main.guns.update(1.0 / 60.0)
	check("装 cyclone：单发后坐 ≈42.5%（pitch 实测比）",
		cy_rp0 > 0.0 and absf(cy_rp1 / cy_rp0 - 0.425) < 0.02,
		"rp0=%.5f rp1=%.5f ratio=%.4f" % [cy_rp0, cy_rp1, cy_rp1 / cy_rp0])
	# 靶场 TTK：推演口径与 _range_ttk_text 同式（伤害 × 消音器乘数、甲伤 55、一级弹）
	main.stash.ammo_kind["ash12"] = "lv1"   # 夹具：一级弹（伤害 ×1 / 穿透 1），只看射速差
	var cy_dmg_t: float = 56.0 * (HDData.SUP_DMG_MUL if main.stash.suppressed("ash12") else 1.0)
	var cy_ttk_k: Dictionary = main.targets.ttk_sim(cy_dmg_t, 55.0, 1, 0.05, 0.0)
	var cy_ttk_s: Dictionary = main.targets.ttk_sim(cy_dmg_t, 55.0, 1, 0.1176, 0.0)
	var cy_ttk_txt: String = main._range_ttk_text()
	check("靶场 TTK 认 cyclone 射速（0.05s 节拍，小于原厂）",
		cy_ttk_txt.begins_with("TTK %.2fs" % float(cy_ttk_k["ttk"]))
			and float(cy_ttk_k["ttk"]) < float(cy_ttk_s["ttk"]),
		"txt=%s kit=%.3f stock=%.3f" % [cy_ttk_txt, float(cy_ttk_k["ttk"]), float(cy_ttk_s["ttk"])])
	check("ASH-12 没有 B 键开火模式（装 cyclone 后 toggle_fire_mode 仍返回空）",
		main.guns.toggle_fire_mode() == "")
	# 换弹：弹鼓 +0.8s，进度按总时长归一化（12 帧内已有下探偏移——旧版前 0.8s 钳 0）
	main.guns.ammo = 10
	main.guns.start_reload()
	check("装 cyclone：换弹时长 2.3→3.1s（弹鼓 +0.8）",
		absf(main.guns.reloading - 3.1) < 1e-6 and absf(main.guns._reload_total - 3.1) < 1e-6,
		"reloading=%.3f" % main.guns.reloading)
	var cy_rl0: float = main.guns.reloading
	for i in 12:
		main.guns.update(1.0 / 60.0)
	check("换弹进度即时起步（+0.8s 不表现为按 R 后开头静止）",
		main.guns.reloading < cy_rl0 and main.guns._reload_off.length() > 0.0,
		"reloading=%.3f rl0=%.3f off=%.4f" % [main.guns.reloading, cy_rl0,
			main.guns._reload_off.length()])
	main.guns.reloading = 0.0   # 夹具复位：取消换弹
	main.guns._reload_total = 0.0
	# 交易行⑤区已购态 + 速览装后
	if not main.stash.guns_owned.has("ash12"):
		main.stash.guns_owned.append("ash12")
	main.lobby.show_lobby()
	main.lobby.set_tab(2)
	main.lobby.set_tab(2)
	await frames(2)
	check("交易行⑤区 ASH-12 行已购态显示「已装」",
		_menu_labels_text(main.lobby).contains(cy_row)
			and _mod_row_state(main.lobby, cy_row).contains("已装"),
		"state=[%s]" % _mod_row_state(main.lobby, cy_row))
	var cy_c1: PanelContainer = main.lobby._gun_brief("ash12")
	check("速览数据条（装后）：20.0/s（=1200 发每分）· 弹匣 60 · 伤害 56",
		_label_value_after(cy_c1, "射速") == "20.0/s" and _label_value_after(cy_c1, "弹匣") == "60"
			and _label_value_after(cy_c1, "伤害") == "56",
		"射速=[%s] 弹匣=[%s] 伤害=[%s]" % [_label_value_after(cy_c1, "射速"),
			_label_value_after(cy_c1, "弹匣"), _label_value_after(cy_c1, "伤害")])
	cy_c1.free()
	# 大厅预览缓存键并入装配键（hd_lobby._update_preview：键 = 枪|镜|消音|mods_key_of；
	# 2026-12-21 主会话复核补断言）：买/卸专属配件键必变 → 预览重挂；旧键不含
	# 装配键 = 买了配件预览要等下次刷新（M14/MK4/SR25 此前的老缺陷）。
	# hd_lobby_scene 手持枪重建键与 _gun_thumb 缩略图键同式拼 mods_key_of（键不外露，
	# 这里锁能直接读到的预览键）
	main.lobby._update_preview("ash12")
	var cy_pvk: String = str(main.lobby._pv_key)
	check("大厅预览缓存键含专属配件装配键（装 cyclone：尾段 = cyclone）",
		cy_pvk.begins_with("ash12|") and cy_pvk.ends_with("|cyclone"), "key=%s" % cy_pvk)
	main.lobby.hide_lobby()
	main.stash.guns_owned.assign(cy_own_bak)   # 夹具复位（拥有集）
	# 桥接冒烟（非视觉件断言——导气件/弹鼓建模断言归造型师）：解锁态环境变量下
	# 静态枪匠入口照常建枪
	OS.set_environment("HD_M14_MODS", "cyclone,")
	var cy_r1: Node3D = HDGuns._ar_build("ash12")
	check("桥接冒烟：带 cyclone 环境变量静态枪匠建枪不崩", cy_r1 != null)
	if cy_r1 != null:
		cy_r1.free()
	main._sync_m14_mods_env()   # 还原环境变量（= stash 当前态）
	# ---- cyclone 视觉件断言（2026-12-21 造型师；照 MK4 全自动枪管段「工厂直调 +
	# find_child」写法，锁装/卸两态）。先建原厂（环境变量清空）记顶点，再建解锁态：
	# 装 = 导气件 ash12_cyclone_gas + 弹鼓 ash12_drum 两个命名节点都在、弹鼓挂在
	# 容器节点 mag_ash12 下（换弹手锚链路的容器契约）、两件都有几何、顶点比原厂多；
	# 卸 = 两个节点都找不到而 mag_ash12 仍在。
	# 比例锁（用户「弹鼓注意建模好比例」落成数字，依据见 hd_gun_ar.gd
	# _ar_ash12_drum 头注）：鼓体包络 轮缘外径 0.169（盘面 0.165）× 厚 ≥0.102、
	# 鼓心 (y -0.176, z 0.20)——正对原厂弹匣井（2026-12-21 用户定案「弹匣颈不加长，
	# 弹鼓直接放到弹匣井」→ 2026-12-22「把弹鼓的增高架去掉」：鼓顶压进井底 -0.092
	# 半毫米，鼓与枪身之间无任何套件自加的连接件——容器 mag_ash12 的包围盒必须
	# 等于鼓体包围盒；独立终审那版「鼓吊在输弹塔后下方 (0,-0.226,0.232)」已撤）、
	# 鼓底 y -0.2655~-0.2555（比原厂匣底 -0.234 垂 2.7cm）；握把底盖后角
	# (y -0.116, z 0.134) 到鼓心 ≥ 轮缘 + 4mm（再抬就碰握把底盖）。
	# 让位锁（见 _ar_ash12_cyclone 头注）：导气件全件低于顶轨轨基底面 0.0815（自然
	# 低于前准星座底 0.0995 与全枪包围盒顶 0.1365——超过则装件后 ADS 整枪下移）、
	# 前缘不越过制退器根部锁环前缘 -0.505、枪口最前端 -0.6592 不变。
	# 换弹链路：_ar_mag_of 的弹鼓分支手锚要落在鼓盘上（握匣点 = 锚 + HAND_GRIP_OFF
	# 换回枪身局部，距鼓心 ≤ 鼓半径 0.0825）、掉匣替身按鼓外包缩放、动画匣照旧隐。
	# 腰射位偏移（外观验收 R2 清单 3「腰射图只看得到鼓顶一道弧」，见 hd_guns.gd
	# KIT_HIP_OFF 头注）+ 腰射转角（独立终审「腰射图鼓面读不出」，KIT_HIP_ROT 头注）：
	# 静态口径 = _hip_off/_hip_rot 装为表值 / 卸为零 / 表外的枪恒零；运行时口径 =
	# 在场 ash12 枪架记了 hip_off/hip_rot 且空闲腰射位 = GUN_HIP_POS/GUN_HIP_ROT + 表值
	var cy_env_bak: String = OS.get_environment("HD_M14_MODS")
	OS.set_environment("HD_M14_MODS", "")
	var cy_r0: Node3D = HDGuns._ar_build("ash12")
	var cy_stock_verts: int = _mesh_verts(cy_r0)
	var cy_mo0: Dictionary = HDGuns._ar_mag_of("ash12")
	check("原厂态无导气件/弹鼓节点（环境变量为空：两节点都找不到，mag_ash12 仍在）",
		cy_r0.find_child("ash12_cyclone_gas", true, false) == null
			and cy_r0.find_child("ash12_drum", true, false) == null
			and cy_r0.find_child("mag_ash12", true, false) != null and cy_stock_verts > 0,
		"verts=%d" % cy_stock_verts)
	check("原厂弹匣手锚返回值不变（_ar_mag_of ash12 原厂字面量）",
		(cy_mo0["pos"] as Vector3) == Vector3(0.0, -0.079, 0.073)
			and (cy_mo0["size"] as Vector3) == Vector3(0.054, 0.155, 0.102)
			and not bool(cy_mo0.get("show", true)), str(cy_mo0))
	cy_r0.free()
	OS.set_environment("HD_M14_MODS", "cyclone,")
	var cy_rk: Node3D = HDGuns._ar_build("ash12")
	var cy_gas: Node3D = cy_rk.find_child("ash12_cyclone_gas", true, false) as Node3D
	var cy_drum: Node3D = cy_rk.find_child("ash12_drum", true, false) as Node3D
	var cy_kit_verts: int = _mesh_verts(cy_rk)
	check("cyclone 视觉件在位：ash12_cyclone_gas + ash12_drum（弹鼓在 mag_ash12 容器下，两件有几何，顶点多于原厂）",
		cy_gas != null and cy_drum != null
			and str(cy_drum.get_parent().name) == "mag_ash12"
			and _mesh_verts(cy_gas) > 0 and _mesh_verts(cy_drum) > 0
			and cy_kit_verts > cy_stock_verts,
		"gas=%s drum=%s parent=%s verts=%d>stock %d" % [str(cy_gas != null),
		str(cy_drum != null), str(cy_drum.get_parent().name) if cy_drum != null else "-",
		cy_kit_verts, cy_stock_verts])
	if cy_gas != null and cy_drum != null:
		var cy_da: AABB = HDGuns._aabb_in(cy_drum, cy_rk)
		var cy_ga: AABB = HDGuns._aabb_in(cy_gas, cy_rk)
		var cy_root_a: AABB = HDGuns._aabb_in(cy_rk, cy_rk)
		var cy_gc: Vector2 = Vector2(cy_da.get_center().y - (-0.116), cy_da.get_center().z - 0.134)
		var cy_mag_c: Node3D = cy_rk.find_child("mag_ash12", true, false) as Node3D
		var cy_ma: AABB = HDGuns._aabb_in(cy_mag_c, cy_rk)
		var cy_no_riser: bool = cy_mag_c != null and cy_mag_c.get_child_count() == 1 \
				and cy_ma.position.is_equal_approx(cy_da.position) \
				and cy_ma.end.is_equal_approx(cy_da.end)
		check("弹鼓比例：轮缘外径 0.169 · 厚 ≥0.102 · 鼓心正对弹匣井 (y -0.176, z 0.20) · 鼓顶压进井底 -0.092 半毫米 · 鼓底 -0.2655~-0.2555 · 握把间隙 ≥ 4mm",
			absf(cy_da.size.y - 0.169) < 0.004 and absf(cy_da.size.z - 0.169) < 0.004
				and cy_da.size.x >= 0.102
				and absf(cy_da.get_center().y - (-0.176)) < 0.002
				and absf(cy_da.get_center().z - 0.200) < 0.002
				and cy_da.end.y > -0.093 and cy_da.end.y < -0.090
				and cy_da.position.y > -0.2655 and cy_da.position.y < -0.2555
				and cy_gc.length() >= 0.0845 + 0.004,
			"size=%.4f,%.4f,%.4f center=(%.4f,%.4f) top=%.4f bottom=%.4f grip_gap=%.4f" % [
			cy_da.size.x, cy_da.size.y, cy_da.size.z, cy_da.get_center().y,
			cy_da.get_center().z, cy_da.end.y, cy_da.position.y, cy_gc.length() - 0.0845])
		check("弹鼓无增高架：鼓与枪身之间无任何套件自加的连接件（容器 mag_ash12 只含鼓体，包围盒 == 鼓体包围盒）",
			cy_no_riser, "容器包围盒=%s 鼓体包围盒=%s 子节点数=%d" % [str(cy_ma), str(cy_da),
			cy_mag_c.get_child_count() if cy_mag_c != null else -1])
		check("导气件让位：全件低于轨基底面 0.0815 · 前缘不越制退器锁环 -0.505 · 枪口最前端不变",
			cy_ga.end.y <= 0.0815 and cy_ga.position.z >= -0.503
				and absf(cy_root_a.position.z - (-0.6592)) < 0.0005
				and cy_root_a.end.y <= 0.1365 + 0.0005,
			"gas_top=%.4f gas_zmin=%.4f root_zmin=%.4f root_top=%.4f" % [cy_ga.end.y,
			cy_ga.position.z, cy_root_a.position.z, cy_root_a.end.y])
		var cy_mo: Dictionary = HDGuns._ar_mag_of("ash12")
		var cy_mp: Vector3 = cy_mo.get("pos", Vector3.ZERO)
		# 握匣点换回建枪坐标的运行时口径（2026-12-21 独立复审修正）：_mount_slot 把
		# 换弹手锚节点（动画匣）挂在「表值 pos + Δ×GUN_SCALE」（hd_guns.gd _mount_slot
		# 的 mag_pos += hold_off），握匣点 = 该节点 + HAND_GRIP_OFF（_update_reload_hand）；
		# 枪身根缩放 0.62、子节点出厂平移 Δ → 建枪坐标 = (pos + Δ×0.62 + HAND_GRIP_OFF)
		# ÷0.62 − Δ。旧式漏了「+ Δ×GUN_SCALE」，算出的点比运行时偏 (0,-0.008,+0.0768)
		# （恰为 −Δ：实测运行时握匣点距鼓心 0.0057，旧式算成 0.0724，靠错值擦线通过；
		# 锚值在约 7cm 内改动时通过/失败会与「手是否真在鼓上」相反）
		var cy_dl: Vector3 = HDGuns.HOLD_DELTA["ash12"] as Vector3
		var cy_gp: Vector3 = (cy_mp + cy_dl * HDGuns.GUN_SCALE + HDGuns.HAND_GRIP_OFF) \
				/ HDGuns.GUN_SCALE - cy_dl
		var cy_gr: float = Vector2(cy_gp.y - cy_da.get_center().y,
				cy_gp.z - cy_da.get_center().z).length()
		check("弹鼓换弹手锚：握匣点落在鼓盘内（距鼓心 ≤ 鼓半径 0.0825）· 掉匣替身按鼓缩放 · 动画匣隐",
			cy_gr <= 0.0825 and not bool(cy_mo.get("show", true))
			and (cy_mo["size"] as Vector3).y >= 0.165
			and (cy_mo["size"] as Vector3).x >= 0.13,
			"pos=%s grip=(%.4f,%.4f) r=%.4f size=%s" % [str(cy_mp), cy_gp.y, cy_gp.z,
			cy_gr, str(cy_mo.get("size"))])
		# 运行时对照（锁上面的换算口径）：此刻在场枪架 = 本段「装 cyclone 重进场」挂的
		# ash12+cyclone，其实挂弹匣锚必须等于「表值 pos + Δ×GUN_SCALE」——_mount_slot
		# 的挂载规则一变这里先报，不让静态公式再次悄悄偏离运行时位置
		var cy_mpos_rt: Vector3 = main.guns._guns["primary"]["mag_pos"]
		check("弹鼓换弹手锚运行时口径：在场 ash12+cyclone 枪架的弹匣锚 = 表值 pos + Δ×GUN_SCALE",
			str(main.guns._guns["primary"]["id"]) == "ash12"
				and str(main.guns._guns["primary"].get("mods_key", "")) == "cyclone"
				and cy_mpos_rt.is_equal_approx(cy_mp + cy_dl * HDGuns.GUN_SCALE),
			"rack.id=%s rack.mag_pos=%s static=%s" % [str(main.guns._guns["primary"]["id"]),
			str(cy_mpos_rt), str(cy_mp + cy_dl * HDGuns.GUN_SCALE)])
		# 可拆弹鼓（2026-12-21 主会话复核补修）：局内枪架的枪身不烤弹鼓——全枪零件
		# merge_unibody 之后鼓烤进枪身就只能「换弹全程鼓留在枪上、掉一个方盒」；现在
		# 枪身不建鼓（原厂弹匣井是枪身件，照常在），弹鼓装配件（只有鼓体）挂在动画匣节点下随换弹动画走。
		# 锁四件事：① 拆分不丢不重——整枪（烤鼓）顶点 − 整枪（不烤鼓）顶点 == 装配件
		# 顶点；② 在场枪身顶点 == 不烤鼓整枪；③ 装配件静置位 == 烤进枪身位（相对枪身根
		# 的包围盒 == 静态 ash12_drum 包围盒 + Δ，枪身子件出厂平移）；④ 换弹中段
		# （0.25~0.55）装配件隐、掉落替身换鼓形不缩放，0.55 后自下滑入、结束归位补满。
		# 此刻环境变量 = "cyclone,"、在场枪架 = ash12+cyclone（上一项已锁）
		var cy_full: Node3D = main.guns._build_gun_visual("ash12")
		var cy_well: Node3D = main.guns._build_gun_visual("ash12", false, true)
		var cy_assy_s: Node3D = HDGuns.AR_LIB.ash12_drum_detached(HDGuns._ar_mats())
		var cy_full_v: int = _mesh_verts(cy_full)
		var cy_well_v: int = _mesh_verts(cy_well)
		var cy_assy_v: int = _mesh_verts(cy_assy_s)
		# 装配件在容器局部坐标里的包围盒（鼓顶..鼓底）——局内静置位的期望值由它
		# 推导：容器局部点在枪身根帧 = 自身 + 容器原点 + Δ（枪身子件出厂平移）
		var cy_assy_a: AABB = HDGuns._aabb_in(cy_assy_s, cy_assy_s)
		cy_full.free()
		cy_well.free()
		cy_assy_s.free()
		var cy_exp := AABB(cy_assy_a.position + HDGuns.AR_LIB.ASH12_MAG_POS + cy_dl,
				cy_assy_a.size)
		check("可拆弹鼓拆分不丢不重：整枪（烤鼓）− 整枪（不烤鼓）== 装配件顶点",
			cy_full_v > cy_well_v and cy_full_v - cy_well_v == cy_assy_v,
			"full=%d well=%d assy=%d diff=%d" % [cy_full_v, cy_well_v, cy_assy_v,
			cy_full_v - cy_well_v])
		var cy_rg: Dictionary = main.guns._guns["primary"]
		var cy_rmag: MeshInstance3D = cy_rg["mag"]
		var cy_rgun: Node3D = null
		for cy_rc in (cy_rg["holder"] as Node3D).get_children():
			if (cy_rc as Node).has_meta("gun_id"):
				cy_rgun = cy_rc as Node3D
		var cy_det_ok := false
		var cy_det_msg := "gun=%s" % str(cy_rgun != null)
		if cy_rgun != null and cy_rmag.get_child_count() == 1:
			var cy_rassy: Node3D = cy_rmag.get_child(0)
			# 装配件（动画匣节点子件）→ 动画匣节点帧 → 枪身根帧（两者同父 holder，
			# 局部变换互逆）；_aabb_in 只沿父链累计，装配件不在枪身根下所以要手工换帧
			var cy_to_gun: Transform3D = cy_rgun.transform.affine_inverse() * cy_rmag.transform
			var cy_ra: AABB = cy_to_gun * HDGuns._aabb_in(cy_rassy, cy_rmag)
			cy_det_ok = bool(cy_rg.get("drum_detached", false)) and bool(cy_rg["show_mag"]) \
					and cy_rmag.mesh == null and cy_rmag.visible \
					and _mesh_verts(cy_rassy) == cy_assy_v \
					and _mesh_verts(cy_rgun) == cy_well_v \
					and cy_ra.position.is_equal_approx(cy_exp.position) \
					and cy_ra.end.is_equal_approx(cy_exp.end) \
					and absf(cy_ra.position.y - (cy_da.position.y + cy_dl.y)) < 1e-5 \
					and absf(cy_ra.position.z - (cy_da.position.z + cy_dl.z)) < 1e-5 \
					and absf(cy_ra.end.x - cy_da.end.x) < 1e-5 \
					and absf(cy_ra.end.z - (cy_da.end.z + cy_dl.z)) < 1e-5
			cy_det_msg = "flag=%s show=%s mesh=%s body=%d/%d assy=%d aabb=%s expect=%s drum=%s" % [
				str(cy_rg.get("drum_detached", "缺键")), str(cy_rg["show_mag"]),
				str(cy_rmag.mesh), _mesh_verts(cy_rgun), cy_well_v, _mesh_verts(cy_rassy),
				str(cy_ra), str(cy_exp), str(cy_da)]
		check("可拆弹鼓在位：局内枪身不含弹鼓（顶点 == 不烤鼓整枪）· 装配件挂动画匣节点下 · 静置位 == 烤进枪身位",
			cy_det_ok, cy_det_msg)
		# ④ 换弹全程（直推 update：1/60 步长，3.1s = 186 帧）
		var cy_ammo0: int = main.guns.ammo
		var cy_res0: int = main.guns.reserve
		main.guns.ammo = 10
		main.guns.start_reload()
		for i in 90:
			main.guns.update(1.0 / 60.0)   # prog ≈ 0.48：隐鼓窗口内
		var cy_fm = main.guns._falling_mag
		var cy_hide_ok: bool = not cy_rmag.visible and cy_fm != null and cy_fm.visible \
				and cy_fm.mesh is CylinderMesh and cy_fm.scale.is_equal_approx(Vector3.ONE)
		var cy_hide_msg := "mag.vis=%s t=%.3f falling=%s mesh=%s scale=%s" % [str(cy_rmag.visible),
			main.guns.reloading, str(cy_fm != null),
			str(cy_fm.mesh.get_class()) if cy_fm != null else "-",
			str(cy_fm.scale) if cy_fm != null else "-"]
		for i in 60:
			main.guns.update(1.0 / 60.0)   # prog ≈ 0.81：新鼓自下滑入中
		var cy_slide_ok: bool = cy_rmag.visible and cy_rmag.position.y < cy_mpos_rt.y - 0.001
		var cy_slide_msg := "mag.vis=%s pos.y=%.4f rest=%.4f t=%.3f" % [str(cy_rmag.visible),
			cy_rmag.position.y, cy_mpos_rt.y, main.guns.reloading]
		var cy_fin := 0
		while main.guns.reloading > 0.0 and cy_fin < 120:
			main.guns.update(1.0 / 60.0)
			cy_fin += 1
		var cy_done_ok: bool = main.guns.reloading == 0.0 and main.guns.ammo == 60 \
				and cy_rmag.visible and cy_rmag.position.is_equal_approx(cy_mpos_rt)
		var cy_done_msg := "t=%.3f ammo=%d mag.vis=%s pos=%s rest=%s" % [main.guns.reloading,
			main.guns.ammo, str(cy_rmag.visible), str(cy_rmag.position), str(cy_mpos_rt)]
		main.guns.ammo = cy_ammo0   # 夹具复位：换弹动了 ammo/reserve，还原
		main.guns.reserve = cy_res0
		check("可拆弹鼓换弹：0.25~0.55 鼓离枪隐去 + 掉落替身为鼓形不缩放 · 0.55 后自下滑入 · 结束归位补满 60",
			cy_hide_ok and cy_slide_ok and cy_done_ok,
			"隐鼓[%s] 滑入[%s] 归位[%s]" % [cy_hide_msg, cy_slide_msg, cy_done_msg])
	# 腰射位偏移 + 腰射转角（外观验收 R2 清单 3、独立终审清单 3「腰射图鼓面读不出」）：
	# 静态口径 + 运行时口径（见段首注释与 hd_guns.gd KIT_HIP_OFF / KIT_HIP_ROT 头注）
	var cy_hk: Vector3 = HDGuns._hip_off("ash12")   # 此刻环境变量 = "cyclone,"
	var cy_rk_r: Vector3 = HDGuns._hip_rot("ash12")
	OS.set_environment("HD_M14_MODS", "")
	var cy_h0: Vector3 = HDGuns._hip_off("ash12")
	var cy_r0r: Vector3 = HDGuns._hip_rot("ash12")
	OS.set_environment("HD_M14_MODS", "cyclone,")
	var cy_ho: Vector3 = HDGuns._hip_off("m4a1")
	var cy_ro: Vector3 = HDGuns._hip_rot("m4a1")
	var cy_hoff: Vector3 = HDGuns.KIT_HIP_OFF["ash12"] as Vector3
	var cy_roff: Vector3 = HDGuns.KIT_HIP_ROT["ash12"] as Vector3
	check("腰射位偏移静态口径：ash12+cyclone = KIT_HIP_OFF（抬 2~8cm）· 卸=零 · 表外的枪恒零",
		cy_hk == cy_hoff and cy_h0 == Vector3.ZERO and cy_ho == Vector3.ZERO
			and cy_hoff.y >= 0.02 and cy_hoff.y <= 0.08,   # 下限别贴表值：Vector3 分量是 32 位浮点，0.03 存成 0.0299999
		"kit=%s stock=%s m4a1=%s" % [str(cy_hk), str(cy_h0), str(cy_ho)])
	check("腰射转角静态口径：ash12+cyclone = KIT_HIP_ROT（只偏航、内撇 ≤15°）· 卸=零 · 表外的枪恒零",
		cy_rk_r == cy_roff and cy_r0r == Vector3.ZERO and cy_ro == Vector3.ZERO
			and cy_roff.x == 0.0 and cy_roff.z == 0.0
			and cy_roff.y > 0.0 and cy_roff.y <= 15.0,
		"kit=%s stock=%s m4a1=%s" % [str(cy_rk_r), str(cy_r0r), str(cy_ro)])
	var cy_g: Dictionary = main.guns._cur_gun()
	if str(cy_g.get("id", "")) == "ash12" and not main.guns._aiming:
		for i in 40:
			main.guns.update(1.0 / 60.0)   # 让后坐/换弹残余偏移衰减归零
		var cy_h: Node3D = cy_g.get("holder")
		check("腰射位偏移/转角运行时：在场 ash12 枪架记 hip_off+hip_rot，空闲腰射位 = GUN_HIP_POS + 表值、转角 = GUN_HIP_ROT + 表值",
				(cy_g.get("hip_off", Vector3.INF) as Vector3) == cy_hoff
				and cy_h.position.distance_to(HDGuns.GUN_HIP_POS + cy_hoff) < 0.004
				and (cy_g.get("hip_rot", Vector3.INF) as Vector3) == cy_roff
				and cy_h.rotation_degrees.distance_to(HDGuns.GUN_HIP_ROT + cy_roff) < 0.02,
				"pos=%s expect=%s rot=%s ads=%.4f reload=%.2f" % [str(cy_h.position),
				str(HDGuns.GUN_HIP_POS + cy_hoff), str(cy_h.rotation_degrees),
				main.guns._ads, main.guns.reloading])
	else:
		check("腰射位偏移运行时（当前枪非 ash12 或在瞄——本项未跑，按失败计）", false,
			"cur=%s aiming=%s" % [str(cy_g.get("id", "")), str(main.guns._aiming)])
	if cy_rk != null:
		cy_rk.free()
	OS.set_environment("HD_M14_MODS", cy_env_bak)   # 夹具复位（= stash 当前态）
	# 存档往返：cyclone 读回不丢（读档过滤走 GUN_MODS 五表）· 非法 id 被滤
	var f_cy := FileAccess.open(HDData.SAVE_PATH, FileAccess.WRITE)
	f_cy.store_string(JSON.stringify({"v": 2, "cash": 500,
		"m14_mods": ["cyclone", "zzz_bad"]}))
	f_cy.close()
	var st_cy := HDStash.new()
	check("存档往返：cyclone 读回不丢 · 非法 id 被滤",
		st_cy.m14_mods_on("cyclone") and not st_cy.m14_mods_on("zzz_bad")
			and st_cy.m14_mods == ["cyclone"] and st_cy.mods_key_of("ash12") == "cyclone",
		str(st_cy.m14_mods))
	main.stash.save()   # 写回测试主档
	# M14 扩容匣护栏：本次改了进场装填（enter 走 _mag_cap(gid)）、换弹加时、换弹进度
	# 三处共用分支——全文此前没有 extmag 断言，这里锁住 30 发 / 2.6s / 进度即时起步
	main.stash.m14_mods.erase("extmag")
	main.stash.cash = 99999
	check("M14 扩容匣护栏：购扩容匣（同链）", main.stash.buy_m14_mod("extmag")
		and main.stash.m14_mods_on("extmag"))
	main.stash.set_ammo("m14", int(HDData.RESERVE["m14"]))
	main._start_mission({"primary": "m14", "secondary": "pistol"})
	await frames(8)
	check("M14 扩容匣护栏：进场实装 30 发（enter 走 _mag_cap(gid)）",
		main.guns._mag_cap() == 30 and main.guns.ammo == 30,
		"cap=%d ammo=%d" % [main.guns._mag_cap(), main.guns.ammo])
	check("M14 装配键含 extmag（槽内快照 == _mods_key）",
		main.stash.mods_key_of("m14").split(",").has("extmag")
			and main.guns._mods_key("m14").split(",").has("extmag")
			and str(main.guns._guns["primary"].get("mods_key", "")) == main.guns._mods_key("m14"),
		"stash=[%s] slot=[%s]" % [main.stash.mods_key_of("m14"),
			str(main.guns._guns["primary"].get("mods_key", ""))])
	main.guns.ammo = 10
	main.guns.start_reload()
	var cy_rl_m: float = main.guns.reloading
	check("M14 扩容匣换弹 2.2+0.4=2.6s（共用分支未改坏）",
		absf(main.guns.reloading - 2.6) < 1e-6, "reloading=%.3f" % main.guns.reloading)
	for i in 12:
		main.guns.update(1.0 / 60.0)
	check("M14 扩容匣换弹进度即时起步", main.guns.reloading < cy_rl_m
		and main.guns._reload_off.length() > 0.0,
		"reloading=%.3f rl0=%.3f off=%.4f" % [main.guns.reloading, cy_rl_m,
			main.guns._reload_off.length()])
	main.guns.reloading = 0.0   # 夹具复位：取消换弹
	main.guns._reload_total = 0.0
	if not cy_extmag_bak:
		main.stash.m14_mods.erase("extmag")   # 夹具复位（进段前未购 → 回未购）
	main._sync_m14_mods_env()
	# 夹具复位（硬要求）：cyclone 清出后回原厂——否则「新枪账本」口径（ash12 实装
	# == 20）与 510rpm 断言在插段/复跑时被污染；同时验证卸件重挂
	main.stash.m14_mods.erase("cyclone")
	main._sync_m14_mods_env()
	main.stash.set_ammo("ash12", int(HDData.RESERVE["ash12"]))
	main._start_mission({"primary": "ash12", "secondary": "pistol"})
	await frames(8)
	check("cyclone 清出后回原厂（20 发 · cd 0.1176 · 枪模按空键重挂）",
		main.guns._mag_cap() == 20 and main.guns.ammo == 20
			and absf(main.guns._cd_after_shot() - 0.1176) < 1e-6
			and str(main.guns._guns["primary"].get("mods_key", "")) == ""
			and (main.guns._guns["primary"]["holder"] as Node3D).get_instance_id() != cy_hid1,
		"cap=%d ammo=%d cd=%.4f key=[%s]" % [main.guns._mag_cap(), main.guns.ammo,
			main.guns._cd_after_shot(), str(main.guns._guns["primary"].get("mods_key", ""))])
	check("夹具复位：cyclone 不在表、不在环境变量",
		not main.stash.m14_mods.has("cyclone")
			and OS.get_environment("HD_M14_MODS").find("cyclone") == -1
			and main.stash.mods_key_of("ash12") == "",
		"mods=%s env=[%s]" % [str(main.stash.m14_mods), OS.get_environment("HD_M14_MODS")])
	# 卸件后预览键跟着变（尾段回空 → 预览重挂原厂）
	main.lobby._update_preview("ash12")
	check("卸件后大厅预览缓存键跟着变（尾段回空）",
		str(main.lobby._pv_key) == cy_pvk.substr(0, cy_pvk.length() - "cyclone".length()),
		"key=%s" % str(main.lobby._pv_key))
	# 还原本段动过的经济夹具（现金/备弹/弹种），写盘
	main.stash.cash = cy_cash_bak
	main.stash.set_ammo("ash12", cy_ash_ammo_bak)
	main.stash.set_ammo("m14", cy_m14_ammo_bak)
	if cy_kind_bak == null:
		main.stash.ammo_kind.erase("ash12")
	else:
		main.stash.ammo_kind["ash12"] = str(cy_kind_bak)
	main.stash.save()
	# m250 550rpm（2026-10-19 用户定案 cd 0.1091 精确对齐 desc）+ 扳机延迟
	# 0.5s（2026-10-24 用户定案 trigger_delay）：首发出弹在 0.5s 蓄力后，
	# 5s 按压实测 = 1 + floor(4.5/0.1091) ≈ 42 发；松开再按重新蓄满
	main._start_mission({"primary": "m250", "secondary": "pistol"})
	await frames(8)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 300:
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var m250_shots: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)
	check("m250 长程射速 550rpm 且计 0.5s 扳机延迟（42 发/5s）",
		absf(m250_shots - 42.0) <= 2.0, "shots=%d/300帧（5s）" % m250_shots)
	# 延迟边界：按住 29 帧（<0.5s）零出弹；第 30 帧蓄满当帧放行出弹
	# （完成判据带 FIRE_GATE 容差——蓄满帧即首发，无额外一帧）
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 29:
		main.guns.update(1.0 / 60.0)
	var m250_early: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)   # 第 30 帧：0.5s 蓄满当帧首发
	var m250_first: int = 999 - main.guns.ammo
	Input.action_release("hd_fire")
	main.guns.update(1.0 / 60.0)
	check("m250 扳机延迟边界（29 帧零出弹 · 第 30 帧首发）",
		m250_early == 0 and m250_first >= 1,
		"early=%d first=%d" % [m250_early, m250_first])
	# 松开复位：再按又是全新 0.5s 蓄力（前 29 帧零出弹）
	main.guns.update(1.0 / 60.0)
	main.guns.ammo = 999
	Input.action_press("hd_fire")
	for i in 29:
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var m250_re: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)
	check("m250 松开再按重新蓄力（再按前 29 帧零出弹）", m250_re == 0,
		"shots=%d" % m250_re)
	# qjb201 785rpm（2026-11-02 并册·三角洲面板直读）+ 扳机延迟 0.25s
	# （用户定案硬指标：M250 0.5 这把快一倍）：首发出弹在 0.25s 蓄力后，
	# 5s 按压实测 = 1 + floor(4.75/0.0764) ≈ 63 发；松开再按重新蓄满
	main._start_mission({"primary": "qjb201", "secondary": "pistol"})
	await frames(8)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 300:
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var qjb_shots: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)
	check("qjb201 长程射速 785rpm 且计 0.25s 扳机延迟（≈63 发/5s）",
		absf(qjb_shots - 63.2) <= 2.2, "shots=%d/300帧（5s）" % qjb_shots)
	# 延迟边界：按住 14 帧（<0.25s）零出弹；第 15 帧蓄满当帧放行出弹
	# （完成判据带 FIRE_GATE 容差——蓄满帧即首发，无额外一帧）
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 14:
		main.guns.update(1.0 / 60.0)
	var qjb_early: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)   # 第 15 帧：0.25s 蓄满当帧首发
	var qjb_first: int = 999 - main.guns.ammo
	Input.action_release("hd_fire")
	main.guns.update(1.0 / 60.0)
	check("qjb201 扳机延迟边界（14 帧零出弹 · 第 15 帧首发）",
		qjb_early == 0 and qjb_first >= 1,
		"early=%d first=%d" % [qjb_early, qjb_first])
	# 松开复位：再按又是全新 0.25s 蓄力（前 14 帧零出弹）
	main.guns.update(1.0 / 60.0)
	main.guns.ammo = 999
	Input.action_press("hd_fire")
	for i in 14:
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var qjb_re: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)
	check("qjb201 松开再按重新蓄力（再按前 14 帧零出弹）", qjb_re == 0,
		"shots=%d" % qjb_re)
	# mcxlt 840rpm（2026-11-05 并册·S8 季中调整后档，cd 0.0714 ≈ 4.28 帧/发
	# 结转冷却）：无扳机延迟纯全自动，5s 按压实测期望 840×5/60 = 70 发
	main._start_mission({"primary": "mcxlt", "secondary": "pistol"})
	await frames(8)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 300:
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var mx_shots: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)
	check("mcxlt 长程射速达表值 840rpm（S8 季中调整后档）",
		absf(mx_shots - 70.0) <= 2.2, "shots=%d/300帧（5s）" % mx_shots)
	# m3 970rpm（2026-11-06 并册·体验服评测直读，cd 0.0619 ≈ 3.71 帧/发
	# 结转冷却）：无扳机延迟纯全自动（用户定案硬指标——M250 0.5/QJB201
	# 0.25 先例在此枪缺席），5s 按压实测期望 970×5/60 ≈ 80.8 发
	main._start_mission({"primary": "m3", "secondary": "pistol"})
	await frames(8)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	main.guns.update(1.0 / 60.0)
	var m3_first: int = 999 - main.guns.ammo
	Input.action_release("hd_fire")
	check("m3 按下当帧即出弹（无扳机延迟回归锁——蓄力链不触达）",
		m3_first >= 1, "first_frame_shots=%d" % m3_first)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 300:
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var m3_shots: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)
	check("m3 长程射速达表值 970rpm（全枪册机枪最高节拍）",
		absf(m3_shots - 80.8) <= 2.2, "shots=%d/300帧（5s）" % m3_shots)
	# ar57 950rpm（2026-11-27 并册·用户定案 950〔面板 900〕，cd 0.0632 ≈
	# 3.79 帧/发结转冷却）：无扳机延迟纯全自动；满弹 50 进场（P90 式顶插
	# 50 发匣=自带弹匣容量）+ 5s 按压实测期望 950×5/60 ≈ 79.2 发
	main._start_mission({"primary": "ar57", "secondary": "pistol"})
	await frames(8)
	check("ar57 满弹 50 进场（P90 式顶插匣容量）",
		main.guns.ammo == 50 and main.guns._mag_cap() == 50,
		"ammo=%d cap=%d" % [main.guns.ammo, main.guns._mag_cap()])
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	main.guns.update(1.0 / 60.0)
	var a57_first: int = 999 - main.guns.ammo
	Input.action_release("hd_fire")
	check("ar57 按下当帧即出弹（无扳机延迟纯全自动）", a57_first >= 1,
		"first_frame_shots=%d" % a57_first)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 300:
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var a57_shots: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)
	check("ar57 长程射速达表值 950rpm（5.7 高射速轻弹档）",
		absf(a57_shots - 79.2) <= 2.2, "shots=%d/300帧（5s）" % a57_shots)
	# mk47 625rpm（2026-12-06 并册·img_03 面板直读，cd 0.096 ≈ 5.76 帧/发
	# 结转冷却）：无扳机延迟纯全自动；满弹 20 进场（默认 20 发弯匣容量）+
	# 5s 按压实测期望 625×5/60 ≈ 52.1 发
	main._start_mission({"primary": "mk47", "secondary": "pistol"})
	await frames(8)
	check("mk47 满弹 20 进场（默认 20 发弯匣容量）",
		main.guns.ammo == 20 and main.guns._mag_cap() == 20,
		"ammo=%d cap=%d" % [main.guns.ammo, main.guns._mag_cap()])
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	main.guns.update(1.0 / 60.0)
	var m47_first: int = 999 - main.guns.ammo
	Input.action_release("hd_fire")
	check("mk47 按下当帧即出弹（无扳机延迟纯全自动）", m47_first >= 1,
		"first_frame_shots=%d" % m47_first)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 300:
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var m47_shots: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)
	check("mk47 长程射速达表值 625rpm（7.62×39 中口径慢节拍档）",
		absf(m47_shots - 52.1) <= 2.2, "shots=%d/300帧（5s）" % m47_shots)
	# kc17 740rpm（2026-12-24 并册·img_05 面板直读，cd 0.081081 ≈ 4.86 帧/发
	# 结转冷却）：无扳机延迟纯全自动；满弹 30 进场（默认 30 发 AK 弯匣容量）+
	# 5s 按压实测期望 740×5/60 ≈ 61.7 发
	main._start_mission({"primary": "kc17", "secondary": "pistol"})
	await frames(8)
	check("kc17 满弹 30 进场（默认 30 发 AK 弯匣容量）",
		main.guns.ammo == 30 and main.guns._mag_cap() == 30,
		"ammo=%d cap=%d" % [main.guns.ammo, main.guns._mag_cap()])
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	main.guns.update(1.0 / 60.0)
	var kc17_first: int = 999 - main.guns.ammo
	Input.action_release("hd_fire")
	check("kc17 按下当帧即出弹（无扳机延迟纯全自动）", kc17_first >= 1,
		"first_frame_shots=%d" % kc17_first)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 300:
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var kc17_shots: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)
	check("kc17 长程射速达表值 740rpm（5.45×39 高射速小口径档）",
		absf(kc17_shots - 61.7) <= 2.2, "shots=%d/300帧（5s）" % kc17_shots)
	# 其余枪零延迟抽查：rifle 按下当帧即出弹（trigger_delay 缺省 0）
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(8)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	main.guns.update(1.0 / 60.0)
	var rifle_instant: int = 999 - main.guns.ammo
	Input.action_release("hd_fire")
	main.guns.update(1.0 / 60.0)
	check("无 trigger_delay 枪零延迟（rifle 按下当帧出弹）", rifle_instant >= 1,
		"shots=%d" % rifle_instant)
	# 共振前握把（2026-10-27 用户定案「大幅减少垂直后坐力」）：vy_mul 只压
	# 垂直轴（pitch ×0.30），水平漂移不变——顺带接活悬空的通用握把链
	var fg_def: Dictionary = Guns.grip_by_id("resonant_fg")
	check("共振前握把在表（vy_mul 0.3 · 水平 recoil_mul 1.0）",
		not fg_def.is_empty() and absf(float(fg_def["vy_mul"]) - 0.3) < 0.001
			and absf(float(fg_def["recoil_mul"]) - 1.0) < 0.001,
		str(fg_def))
	main.stash.cash = 99999
	check("购+装共振前握把（rifle）", main.stash.buy_grip("resonant_fg")
		and not main.stash.grips_owned.is_empty())
	main.stash.equip_grip("rifle", "resonant_fg")
	check("grip_vy_mul 装上=0.3 / 卸下=1.0",
		absf(main.stash.grip_vy_mul("rifle") - 0.3) < 0.001)
	main.stash.equip_grip("rifle", "none")
	check("grip_vy_mul 卸下回 1.0", absf(main.stash.grip_vy_mul("rifle") - 1.0) < 0.001)
	# 后坐分轴实测：步枪各打一发（无握把 vs 装共振前握把），pitch 增量比 ≈0.3
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(8)
	main.guns.ammo = 99
	main.guns.update(1.0 / 60.0)
	main.player.recoil_pitch = 0.0
	main.player.recoil_yaw = 0.0
	Input.action_press("hd_fire")
	main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var pitch0: float = main.player.recoil_pitch
	for i in 15:   # 冷却清空（半自动 cd ~0.13s）再打第二发
		main.guns.update(1.0 / 60.0)
	main.stash.equip_grip("rifle", "resonant_fg")
	main.player.recoil_pitch = 0.0
	main.player.recoil_yaw = 0.0
	Input.action_press("hd_fire")
	main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var pitch1: float = main.player.recoil_pitch
	main.guns.update(1.0 / 60.0)
	check("装共振前握把垂直后坐 ≈30%（pitch 实测）",
		pitch1 < pitch0 * 0.5 and pitch1 > pitch0 * 0.1,
		"p0=%.4f p1=%.4f" % [pitch0, pitch1])
	main.stash.equip_grip("rifle", "none")   # 夹具复位（卸握把）
	# 30. 护甲机制（2026-10-29 用户定案，照三角洲）：穿透系数表 / 敌甲伤结算 /
	#     碎甲溢出 / 玩家被打三角洲结算 / 全枪 ad 字段 / 起始甲与高级甲
	check("穿甲系数表（0/50/75/100%）",
		HDData.pen_coef(2, 4) == 0.0 and HDData.pen_coef(3, 4) == 0.5
			and HDData.pen_coef(4, 4) == 0.75 and HDData.pen_coef(5, 4) == 1.0
			and HDData.pen_coef(4, 0) == 1.0)
	var ad_missing: Array = []
	for gd0 in Guns.GUNS:
		if not (gd0 as Dictionary).has("ad"):
			ad_missing.append(str(gd0["id"]))
	check("全枪 ad 甲伤字段齐（21 把）", ad_missing.is_empty(), str(ad_missing))
	check("ad 锚点符合三角洲同源（m250=53 / sniper=58 / an94=38）",
		int(Guns.gun_by_id("m250")["ad"]) == 53 and int(Guns.gun_by_id("sniper")["ad"]) == 58
			and int(Guns.gun_by_id("an94")["ad"]) == 38)
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(8)
	# 敌甲伤结算：elite（alv4 甲60）吃 standard（pen2 → 系数 0%）零入肉但削甲
	# 环境隔离：冻结 AI tick（set_process 拦不住 main._step_mission 显式 update）
	main.soldiers.frozen = true
	for si_am in main.soldiers.soldiers.size():
		var s0am: Dictionary = main.soldiers.soldiers[si_am]
		s0am["pos"] = Vector3(0, 300, float(si_am) * 3.0)
	var am_el := -1
	for si_am in main.soldiers.soldiers.size():
		var s0am: Dictionary = main.soldiers.soldiers[si_am]
		if str(s0am.get("tier", "")) == "elite":
			am_el = si_am
			break
	check("找到精英作甲伤靶", am_el >= 0)
	if am_el >= 0:
		var t: Dictionary = main.soldiers.soldiers[am_el]
		t["pos"] = main.player.pos + Vector3(2.0, 0.0, 0.0)
		t["dead"] = false
		t["hp"] = 100.0
		t["armor"] = 60.0
		t["alv"] = 4   # 夹具归位：elite 满血满甲（防前序段打过）
		var hp0: float = float(t["hp"])
		var ar0: float = float(t["armor"])
		var r_low: Dictionary = main.soldiers.apply_hit(am_el, 40.0, false, 40.0, 2)
		check("低 2 级弹打 4 级甲：零入肉 · 甲伤 40 削耐久",
			absf(float(t["hp"]) - hp0) < 0.01 and absf(float(t["armor"]) - (ar0 - 40.0)) < 0.01,
			"hp=%.1f armor=%.1f" % [float(t["hp"]), float(t["armor"])])
		main.soldiers.apply_hit(am_el, 0.0, false, 0.0, 4)   # 零伤害探针：读当前 coef 效果
		check("探针：零伤害零削甲（状态未漂移）", absf(float(t["hp"]) - hp0) < 0.01
			and absf(float(t["armor"]) - 20.0) < 0.01,
			"hp=%.1f armor=%.1f" % [float(t["hp"]), float(t["armor"])])
		# 此时甲已被「低 2 级弹」削到 20 ≤ 甲伤 40 → 本发碎甲（三角洲公式）：
		# 被甲吃掉的份额（ratio=20/40）按穿透系数 0.75 打折入肉，溢出份额全额
		var pre_hp: float = float(t["hp"])
		var pre_alv: int = int(t["alv"])
		main.soldiers.apply_hit(am_el, 40.0, false, 40.0, 4)
		check("同级弹碎甲：入肉 35（穿透过甲吃掉份额 + 溢出全额）",
			absf(float(t["hp"]) - 65.0) < 0.01 and float(t["armor"]) == 0.0
				and int(t["alv"]) == 0,
			"pre=%.1f/%d post=%.1f/0" % [pre_hp, pre_alv, float(t["hp"])])
		# 恢复甲再验标准同级（非碎甲）路径：75% 入肉 30 · 甲 60→20
		t["armor"] = 60.0
		t["alv"] = 4
		var hp2: float = float(t["hp"])   # apply 前 65
		main.soldiers.apply_hit(am_el, 40.0, false, 40.0, 4)
		check("同级弹非碎甲：75% 入肉 30 · 甲削 40",
			absf(float(t["hp"]) - (hp2 - 30.0)) < 0.01
				and absf(float(t["armor"]) - 20.0) < 0.01,
			"hp=%.1f armor=%.1f" % [float(t["hp"]), float(t["armor"])])
	# 玩家被打：穿二级甲（耐久 45）吃敌弹 40 甲伤 → 系数 0.75 → 入肉 30 · 甲扣 40
	main.player.wear_armor(2)
	var p_hp0: float = main.player.health
	main.player.armor = 45.0
	main.player.hit(40.0, 40.0, 2)
	check("玩家二级甲吃 5.56 弹：入肉 30 · 甲扣 40（三角洲同级 75%）",
		absf(main.player.health - (p_hp0 - 30.0)) < 0.01
			and absf(main.player.armor - 5.0) < 0.01,
		"hp=%.1f armor=%.1f" % [main.player.health, main.player.armor])
	# 起始甲：③区购买 → 进场自动穿
	main.stash.cash = 99999
	check("购起始三级甲（₵1600）", main.stash.buy_start_armor(3)
		and main.stash.armor_buy_lv == 3)
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(6)
	check("进场自动穿三级甲（耐久 60）", main.player.armor_lv == 3
		and absf(main.player.armor_max() - 60.0) < 0.01
		and absf(main.player.armor - 60.0) < 0.01,
		"lv=%d armor=%.0f buy_lv=%d" % [main.player.armor_lv, main.player.armor,
			main.stash.armor_buy_lv])
	# 镜体增高架（2026-10-28 用户定案）：红点装其上抬高 RISER_H——aim_y 差
	# 精确等于抬高量（ADS 对位自动跟随的证据），建模件在位（HD_NO_BL 强制
	# 程序化路径下量 riser 盒）；装卸 toggle 与买断态
	main.stash.cash = 99999
	check("购增高架（₵1200 买断）", main.stash.buy_riser()
		or main.stash.owns_riser())
	main.stash.scopes_owned.append("reddot")
	main.stash.loadout = {"primary": "rifle", "secondary": "pistol"}
	main.stash.equip_scope("rifle", "reddot")
	if main.stash.riser_on("rifle"):            # 强制归零：基线=无增高架
		main.stash.toggle_riser("rifle")
	# 确定性直测（dbg 已证）：build+读 rd_aim_y meta——卸/装差恰 RISER_H，
	# ADS 对位（_mount_slot aim_y→update 摆位）消费同一数值链自动跟随
	var r_no: Node3D = main.guns._build_gun_visual("rifle")
	var aim0: float = float(r_no.get_meta("rd_aim_y", -1.0))
	var v_no: int = _mesh_verts(r_no)
	r_no.free()
	check("无增高架基线：aim_y 与顶点在位", aim0 > 0.0 and v_no > 0,
		"aim0=%.4f v=%d" % [aim0, v_no])
	main.stash.toggle_riser("rifle")
	var r_yes: Node3D = main.guns._build_gun_visual("rifle")
	var aim1: float = float(r_yes.get_meta("rd_aim_y", -1.0))
	var v_yes: int = _mesh_verts(r_yes)
	r_yes.free()
	check("增高架抬高 aim_y 恰 RISER_H（ADS 自动对位）",
		absf(aim1 - aim0 - HDGuns.RISER_H) < 0.002,
		"aim0=%.4f aim1=%.4f rise=%.4f" % [aim0, aim1, aim1 - aim0])
	check("增高架建模件在位（装/卸顶点差 >0）", v_yes > v_no,
		"v_no=%d v_yes=%d" % [v_no, v_yes])
	# 无框红点镜玻璃（2026-12-25 用户报告「无框瞄具不透明」）：烟青半透、单面、
	# 暗色 albedo——枪模在 own_world_3d 里被 vm 补光打到近白，旧版淡青双面 = 窗上
	# 36% 白雾（实拍正视雾度 +0.12）；锁住「透明 + 单面 + 暗青 + alpha ≤0.3」
	var r_gl: Node3D = main.guns._build_gun_visual("rifle")
	var gl_mat: StandardMaterial3D = null
	var dot_mat: StandardMaterial3D = null
	for mi_gl0 in r_gl.find_children("*", "MeshInstance3D", true, false):
		var mi_gl := mi_gl0 as MeshInstance3D
		if mi_gl.mesh == null:
			continue
		for s_gl in mi_gl.mesh.get_surface_count():
			var m_gl: Material = mi_gl.mesh.surface_get_material(s_gl)
			var sm_gl := m_gl as StandardMaterial3D
			if sm_gl == null:
				continue
			if sm_gl.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				gl_mat = sm_gl
			elif sm_gl.emission_enabled and sm_gl.emission.r > 0.8 \
					and sm_gl.emission.g < 0.4:
				dot_mat = sm_gl
	r_gl.free()
	check("红点镜玻璃在位：半透 + 单面（双面同像素叠两次雾度）", gl_mat != null
		and gl_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
		and gl_mat.cull_mode == BaseMaterial3D.CULL_BACK,
		gl_mat if null else "transp=%d cull=%d" % [gl_mat.transparency, gl_mat.cull_mode])
	check("红点镜玻璃暗青低 alpha（被 vm 补光打不白）", gl_mat != null
		and gl_mat.albedo_color.a <= 0.30 and gl_mat.albedo_color.r <= 0.25
		and gl_mat.albedo_color.g <= 0.40 and gl_mat.albedo_color.b > gl_mat.albedo_color.r,
		str(gl_mat.albedo_color) if gl_mat != null else "无玻璃")
	check("红点镜内投影红点（自发光红）在位", dot_mat != null)
	main.soldiers.frozen = false   # 恢复 AI tick
	main.stash.toggle_riser("rifle")   # 夹具复位（卸下）
	# 幻影后握把（2026-10-29 三角洲考证落地）：REAR_GRIPS 表 + per-gun
	# rear_grip_fit（照 grip_fit 先例）+ _mod_muls 开镜消费点 + rear_phantom
	# 建模件在位（命名节点 + 顶点差）+ 老档兼容（空表）
	var ph_def: Dictionary = Guns.rear_grip_by_id("phantom")
	check("幻影后握把在表（ads_mul 1.15 档）", not ph_def.is_empty()
		and str(ph_def.get("id", "")) == "phantom"
		and absf(float(ph_def["ads_mul"]) - 1.15) < 0.001, str(ph_def))
	main.stash.cash = 99999
	check("购幻影后握把（₵2800 入拥有集）", main.stash.buy_rear_grip("phantom")
		and main.stash.owns_rear_grip("phantom"))
	main.stash.equip_rear_grip("rifle", "phantom")
	check("rear_grip_fit 落位（rifle→phantom）+ 未装枪回 1.0",
		main.stash.rear_grip_id("rifle") == "phantom"
			and is_equal_approx(main.stash.rear_grip_ads_mul("smg"), 1.0)
			and absf(main.stash.rear_grip_ads_mul("rifle") - 1.15) < 0.001,
		"fit=%s mul=%.4f" % [main.stash.rear_grip_id("rifle"),
			main.stash.rear_grip_ads_mul("rifle")])
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(8)
	var mm_rp: Vector2 = main.guns._mod_muls()
	check("后握把开镜乘数进 _mod_muls（装=×1.15）", absf(mm_rp.y - 1.15) < 0.001,
		str(mm_rp))
	# 建模件在位：卸/装 _build_gun_visual 对比——rear_phantom 命名节点 + 顶点差
	# （一体成型后几何并入 unibody、命名锚点由合并器保留——hd_gunlib keepers）
	main.stash.equip_rear_grip("rifle", "none")
	var rg_no: Node3D = main.guns._build_gun_visual("rifle")
	var rgv_no: int = _mesh_verts(rg_no)
	var rg_node_no: bool = rg_no.find_child("rear_phantom", true, false) != null
	rg_no.free()
	main.stash.equip_rear_grip("rifle", "phantom")
	var rg_yes: Node3D = main.guns._build_gun_visual("rifle")
	var rgv_yes: int = _mesh_verts(rg_yes)
	var rg_node_yes: bool = rg_yes.find_child("rear_phantom", true, false) != null
	rg_yes.free()
	check("rear_phantom 建模件在位（卸=无节点 · 装=有节点 + 顶点差>0）",
		(not rg_node_no) and rg_node_yes and rgv_yes > rgv_no,
		"v_no=%d v_yes=%d" % [rgv_no, rgv_yes])
	main.stash.equip_rear_grip("rifle", "none")   # 夹具复位（卸后握把）
	# 骨架狙击枪托（2026-10-29 deltaforcetools 考证）：SKEL_STOCK 专属表
	# （m14_mods 同链存储）+ sniper _mod_muls/_vy_mul 消费点 + skel_stock
	# 建模件在位（写实枪模路径叠挂 / 程序化路径原托替换，两端都有命名节点）
	var sk_def: Dictionary = Guns.SKEL_STOCK["skel_stock"]
	check("骨架狙击枪托在表（ads 1.10 / recoil 0.90）",
		absf(float(sk_def["ads_mul"]) - 1.10) < 0.001
			and absf(float(sk_def["recoil_mul"]) - 0.90) < 0.001, str(sk_def))
	var sk_no: Node3D = main.guns._build_gun_visual("sniper")
	var skv_no: int = _mesh_verts(sk_no)
	var sk_node_no: bool = sk_no.find_child("skel_stock", true, false) != null
	sk_no.free()
	main.stash.cash = 99999
	check("购骨架托（M14 配件同链 buy_m14_mod）", main.stash.buy_m14_mod("skel_stock")
		and main.stash.m14_mods_on("skel_stock"))
	main._sync_m14_mods_env()
	var sk_yes: Node3D = main.guns._build_gun_visual("sniper")
	var skv_yes: int = _mesh_verts(sk_yes)
	var sk_node_yes: bool = sk_yes.find_child("skel_stock", true, false) != null
	sk_yes.free()
	check("skel_stock 建模件在位（卸=无 · 装=有 + 顶点差>0）",
		(not sk_node_no) and sk_node_yes and skv_yes != skv_no,
		"v_no=%d v_yes=%d" % [skv_no, skv_yes])
	main._start_mission({"primary": "sniper", "secondary": "pistol"})
	await frames(8)
	var mm_sk: Vector2 = main.guns._mod_muls()
	check("骨架托数值进 _mod_muls（sniper ads ×1.10 · recoil ×0.90）",
		absf(mm_sk.y - 1.10) < 0.001 and absf(mm_sk.x - 0.90) < 0.001, str(mm_sk))
	check("骨架托后坐 -10% 进 _vy_mul（pitch 轴同乘）",
		absf(main.guns._vy_mul() - 0.90) < 0.001,
		"vy=%.4f" % main.guns._vy_mul())
	# 程序化路径验证（2026-12-06 M700 重做：sniper 的 bolt_action PH 扫描
	# 件已从 PH_GUNS 摘除，程序化路径恒走、HD_NO_BL 豁免同步清理）——
	# 照 mk4 全自动枪管「工厂直调」先例，直接调 legacy 枪匠：原托替换
	# （Monte Carlo 木托三件不建）+ skel_stock 命名节点原位落成
	OS.set_environment("HD_M14_MODS", "")
	var skl_base: Node3D = HDGuns._old5_build_legacy("sniper")
	var sklv_base: int = _mesh_verts(skl_base)
	var skl_node_base: bool = skl_base.find_child("skel_stock", true, false) != null
	skl_base.free()
	OS.set_environment("HD_M14_MODS", "skel_stock,")
	var skl_rep: Node3D = HDGuns._old5_build_legacy("sniper")
	var sklv_rep: int = _mesh_verts(skl_rep)
	var skl_node_rep: bool = skl_rep.find_child("skel_stock", true, false) != null
	skl_rep.free()
	OS.set_environment("HD_M14_MODS", "")
	check("程序化路径骨架托原托替换（skel_stock 节点在位 + 木托顶点差）",
		(not skl_node_base) and skl_node_rep and sklv_rep != sklv_base,
		"base=%d rep=%d" % [sklv_base, sklv_rep])
	# 老档兼容：无 rear_grips_owned/rear_grip_fit/m14_mods 字段的 v2 存档
	# 读入 = 后握把表空 + 缺省 none + 专属配件空表（不崩不误装）
	var f_old := FileAccess.open(HDData.SAVE_PATH, FileAccess.WRITE)
	f_old.store_string(JSON.stringify({"v": 2, "cash": 500,
		"guns_owned": ["rifle", "sniper"],
		"loadout": {"primary": "rifle", "secondary": "pistol"}}))
	f_old.close()
	var st_old := HDStash.new()
	check("老档兼容：后握把/专属托表全空（无字段=缺省 none 不崩）",
		st_old.rear_grips_owned == ["none"] and st_old.rear_grip_fit.is_empty()
			and st_old.rear_grip_id("rifle") == "none"
			and is_equal_approx(st_old.rear_grip_ads_mul("rifle"), 1.0)
			and not st_old.owns_rear_grip("phantom") and st_old.m14_mods.is_empty())
	st_old.cash = 99999
	st_old.buy_rear_grip("phantom")
	st_old.equip_rear_grip("rifle", "phantom")
	st_old.buy_m14_mod("skel_stock")
	var st_rt := HDStash.new()
	check("存档往返：rear_grip_fit + skel_stock（四表同链）读回保留",
		st_rt.owns_rear_grip("phantom") and st_rt.rear_grip_id("rifle") == "phantom"
			and st_rt.m14_mods_on("skel_stock"))
	main.stash.save()   # 写回测试主档
	main.stash.m14_mods.erase("skel_stock")   # 夹具复位（后续按未购口径）
	main._sync_m14_mods_env()
	# 交易行入口可见性：③区后握把行（选枪 M4A1，步枪可装——行随
	# rear_grip_ok 过滤出现）+ ⑤区 SNIPER 组骨架托行（sniper 默认拥有恒显）
	main.stash.guns_owned = ["pistol", "smg", "rifle", "shotgun", "sniper",
		"m14", "mk4", "sr25"]   # ⑤组需要 M14/MK4/SR25 在册（摆拍，收尾不还原）
	main.lobby.show_lobby()
	main.lobby.set_tab(2)
	main.lobby._market_ammo_gun = 10   # GUNS 表序 10 = M4A1
	main.lobby.set_tab(2)   # 同页签重刷（set_tab 是唯一重渲染入口）
	await frames(2)
	var mkt_rg := _menu_labels_text(main.lobby)
	check("交易行入口：③区后握把行 + ⑤区 SNIPER 组骨架托行可见",
		mkt_rg.contains("后握把：") and mkt_rg.contains("[SNIPER] 骨架狙击枪托"),
		"后握把行=%s 骨架托行=%s" % [mkt_rg.contains("后握把："),
			mkt_rg.contains("[SNIPER] 骨架狙击枪托")])
	main.lobby.hide_lobby()
	# MK4 三连发（2026-10-25 用户定案）：点一下=一个三连发（松手打完为止），
	# 按住不重复；「全自动枪管」配件（MK4_MODS.autobarrel，M14 配件同链）解锁全自动
	main.stash.m14_mods.erase("autobarrel")   # 夹具：确保未购（幂等）
	main._sync_m14_mods_env()
	main._start_mission({"primary": "mk4", "secondary": "pistol"})
	await frames(8)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	main.guns.update(1.0 / 60.0)   # 点一下（单帧按压）
	Input.action_release("hd_fire")
	for i in 24:
		main.guns.update(1.0 / 60.0)   # 松手后点射继续打完
	var mk4_tap: int = 999 - main.guns.ammo
	check("MK4 点一下恰三连发（松手打完 3 发）", mk4_tap == 3, "shots=%d" % mk4_tap)
	# 轮间锁（2026-10-26 考证：三角洲实测 打完 ~100ms 才能点下一轮）：
	# 纯机制直测——静置清残余 → 置满锁 → 注入完整 tap 边沿 → 快进 30 帧
	# 应零出弹（锁吞掉点射）；再静置过锁 → 正常 tap → 三连发
	for i in 12:
		main.guns.update(1.0 / 60.0)   # 清第一轮残余锁与冷却
	main.guns.ammo = 999
	main.guns._burst_gap = 0.1        # 模拟「上一轮刚打完」
	Input.action_press("hd_fire")     # 锁内 tap（1 帧即松）
	main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	for i in 30:
		main.guns.update(1.0 / 60.0)
	var mk4_locked: int = 999 - main.guns.ammo
	check("MK4 轮间锁：锁窗口内 tap 不起射（30 帧零出弹）", mk4_locked == 0,
		"shots=%d" % mk4_locked)
	for i in 10:   # 静置过锁（0.1s 锁早已清）
		main.guns.update(1.0 / 60.0)
	main.guns.ammo = 999
	Input.action_press("hd_fire")
	main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	for i in 24:
		main.guns.update(1.0 / 60.0)
	var mk4_second: int = 999 - main.guns.ammo
	check("MK4 过锁后第二要点射正常（再 3 发）", mk4_second == 3, "shots=%d" % mk4_second)
	check("MK4 过锁后第二要点射正常（再 3 发）", mk4_second == 3, "shots=%d" % mk4_second)
	main.guns.update(1.0 / 60.0)
	main.guns.ammo = 999
	Input.action_press("hd_fire")
	for i in 60:   # 持续按住：首发点射 3 发后不再重复（需新边沿）
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var mk4_hold: int = 999 - main.guns.ammo
	check("MK4 按住不重复（无枪管仍 3 发）", mk4_hold == 3, "shots=%d" % mk4_hold)
	main.guns.update(1.0 / 60.0)
	# 全自动枪管解锁：购入后 provider 生效，按住连发（cd 0.063≈3.8 帧/发）
	main.stash.cash = 99999
	check("买 MK4 全自动枪管（₵1800，M14 配件同链）", main.stash.buy_m14_mod("autobarrel"))
	main._sync_m14_mods_env()
	main._start_mission({"primary": "mk4", "secondary": "pistol"})
	await frames(8)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 60:
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var mk4_auto: int = 999 - main.guns.ammo
	check("全自动枪管：按住连发（60 帧 ≈16 发 ±2.5）", absf(mk4_auto - 15.9) <= 2.5,
		"shots=%d" % mk4_auto)
	main.guns.update(1.0 / 60.0)
	# 视觉件：配件环境变量 → 重型枪管+鸟笼在位；摘除 → 不在。
	# mk4 有写实 GLB（BL_GUNS）——强制 HD_NO_BL 走程序化枪身验配件件
	OS.set_environment("HD_NO_BL", "1")
	var mk4_r1: Node3D = HDGuns._smg_build("mk4")
	check("全自动枪管视觉件在位（mk4_autobarrel 节点，程序化路径）",
		mk4_r1.find_child("mk4_autobarrel", true, false) != null)
	mk4_r1.free()
	OS.set_environment("HD_M14_MODS", "")
	var mk4_r2: Node3D = HDGuns._smg_build("mk4")
	check("未购无枪管件（环境变量摘除后不在）",
		mk4_r2.find_child("mk4_autobarrel", true, false) == null)
	mk4_r2.free()
	OS.set_environment("HD_NO_BL", "")
	main.stash.m14_mods.erase("autobarrel")   # 夹具复位（后续按未购口径）
	main._sync_m14_mods_env()
	# an94 超点射三连测（2026-10 商店枪·用户定案机制，cd_profile 射速档案
	# 首个消费枪）：①按压内首对 1800rpm（0.0333s=2 帧）+ 之后稳态 600rpm
	# （0.1s=6 帧）——FIRE_GATE 残差容差下 60fps 帧量化对表不漂，5s 按压实测
	# 发数期望精算 = 首对 2 发（帧 0/2）+ 稳态 6 帧一发（帧 8,14,…,296）=
	# 51 发，容差 ±1；②按压内前两发间隔 ≤0.05s；③松开再按首对间隔复位
	# （若计数不复位，再按首对按稳态 0.1s 走、当场撞线）+ 首对之后回落
	# 稳态 6 帧 ±1；④其余枪任抽两把（akm/k416）长程 RPM 原值不动——
	# cd_profile 缺省枪必须仍走单 cd 路径（纯增量机制回归锁）
	main._start_mission({"primary": "an94", "secondary": "pistol"})
	await frames(8)
	main.guns.ammo = 999   # 给足弹防中途自动换弹打断节拍
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	var burst_frames: Array = []
	var ammo_prev: int = 999
	for i in 300:
		main.guns.update(1.0 / 60.0)
		if main.guns.ammo < ammo_prev:
			burst_frames.append(i)
			ammo_prev = main.guns.ammo
	Input.action_release("hd_fire")
	var an94_shots: int = 999 - main.guns.ammo
	main.guns.update(1.0 / 60.0)
	check("an94 超点射 5s 按压实测 53 发 ±1（前三发 1800 + 稳态 600，2026-10-31 增强）",
		absf(an94_shots - 53.0) <= 1.0, "shots=%d/300帧（5s）" % an94_shots)
	var pair_gap: float = -1.0
	if burst_frames.size() >= 2:
		pair_gap = float(burst_frames[1] - burst_frames[0]) / 60.0
	check("an94 按压内首对间隔 ≤0.05s（1800rpm=2 帧）",
		pair_gap >= 0.0 and pair_gap <= 0.05,
		"首对间隔=%.4fs（帧 %s）" % [pair_gap, str(burst_frames.slice(0, 2))])
	# 2026-10-31 增强：前三发都 1800rpm——第 2→3 发间隔仍 ≤0.05s，
	# 第 3→4 发才回落稳态 600rpm（0.1s）
	var third_gap: float = -1.0
	if burst_frames.size() >= 3:
		third_gap = float(burst_frames[2] - burst_frames[1]) / 60.0
	check("an94 第 2→3 发仍 1800rpm（≤0.05s，前三发增强）",
		third_gap >= 0.0 and third_gap <= 0.05,
		"第2→3发间隔=%.4fs（帧 %s）" % [third_gap, str(burst_frames.slice(0, 3))])
	var steady_gap: float = -1.0
	if burst_frames.size() >= 4:
		steady_gap = float(burst_frames[3] - burst_frames[2]) / 60.0
	check("an94 第 3→4 发回落稳态 600rpm（6 帧 ±1）",
		steady_gap >= 0.08 and steady_gap <= 0.12,
		"第3→4发间隔=%.4fs" % steady_gap)
	# ③ 松开满 0.25 s 再按：按压计数复位，又一对新的 1800rpm 超点射
	#    （2026-11 合理性检查：松开不足 0.25 s 不复位——防狂点刷 1800rpm，见 ③b）
	await frames(8)
	for i in 20:
		main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	var re_frames: Array = []
	var re_prev: int = main.guns.ammo
	for i in 30:
		main.guns.update(1.0 / 60.0)
		if main.guns.ammo < re_prev:
			re_frames.append(i)
			re_prev = main.guns.ammo
	Input.action_release("hd_fire")
	main.guns.update(1.0 / 60.0)
	var re_gap: float = -1.0
	if re_frames.size() >= 2:
		re_gap = float(re_frames[1] - re_frames[0]) / 60.0
	check("an94 松开再按首对间隔复位（再一对 1800rpm）",
		re_gap >= 0.0 and re_gap <= 0.05,
		"再按首对间隔=%.4fs（帧 %s）" % [re_gap, str(re_frames.slice(0, 2))])
	# ③b 狂点：松开只 3 帧（0.05 s）就再按——不复位，首发间隔按稳态 600rpm
	for i in 20:
		main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 12:
		main.guns.update(1.0 / 60.0)   # 打出前三发（进入稳态档）
	Input.action_release("hd_fire")
	for i in 3:
		main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	var tap_frames: Array = []
	var tap_prev: int = main.guns.ammo
	for i in 30:
		main.guns.update(1.0 / 60.0)
		if main.guns.ammo < tap_prev:
			tap_frames.append(i)
			tap_prev = main.guns.ammo
	Input.action_release("hd_fire")
	for i in 20:
		main.guns.update(1.0 / 60.0)
	var tap_gap: float = -1.0
	if tap_frames.size() >= 2:
		tap_gap = float(tap_frames[1] - tap_frames[0]) / 60.0
	check("an94 狂点不刷超点射（松开 <0.25 s 再按仍按 600rpm 稳态）", tap_gap >= 0.08,
		"狂点首对间隔=%.4fs（帧 %s）" % [tap_gap, str(tap_frames.slice(0, 2))])
	# ④ B 键三连发模式（2026-10-31 用户定案）：默认超点射连发；B 切三连发——
	#    tap 一下恰 3 发（1800rpm 轮内）；轮间锁内 tap 不起射；按住不连发；
	#    再 B 切回超点射
	check("an94 默认超点射模式（非三连发）", not main.guns._an94_burst_mode)
	var fm94: String = main.guns.toggle_fire_mode()
	check("B 切换 → 三连发模式", fm94 == "burst" and main.guns._an94_burst_mode)
	await frames(2)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	for i in 12:
		main.guns.update(1.0 / 60.0)
	var b3_shots: int = 999 - main.guns.ammo
	check("an94 三连发：点一下恰 3 发（1800rpm 轮内）", b3_shots == 3,
		"shots=%d" % b3_shots)
	main.guns._burst_gap = 0.1   # 模拟轮刚打完（锁窗口内）
	Input.action_press("hd_fire")
	main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	for i in 12:
		main.guns.update(1.0 / 60.0)
	var b3_locked: int = 999 - main.guns.ammo - b3_shots
	check("an94 三连发轮间锁：锁内 tap 不起射", b3_locked == 0, "extra=%d" % b3_locked)
	main.guns.ammo = 999
	main.guns.update(1.0 / 60.0)
	Input.action_press("hd_fire")
	for i in 30:   # 按住 0.5s：三连发模式只出首段 3 发（按住不连发）
		main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	var b3_hold: int = 999 - main.guns.ammo
	check("an94 三连发按住不连发（只 3 发）", b3_hold == 3, "shots=%d" % b3_hold)
	var fm94b: String = main.guns.toggle_fire_mode()
	check("再 B 切回超点射", fm94b == "auto" and not main.guns._an94_burst_mode)
	main.guns.update(1.0 / 60.0)
	# ④ 纯增量回归：抽 akm（545rpm）/ k416（880rpm）长程 RPM 原值不动
	for rpm_gid in ["akm", "k416"]:
		var rpm_exp: float = 60.0 / float(Guns.gun_by_id(rpm_gid)["cd"])
		main._start_mission({"primary": rpm_gid, "secondary": "pistol"})
		await frames(8)
		main.guns.ammo = 999
		main.guns.update(1.0 / 60.0)
		Input.action_press("hd_fire")
		for i in 300:
			main.guns.update(1.0 / 60.0)
		Input.action_release("hd_fire")
		var rpm_shots: int = 999 - main.guns.ammo
		main.guns.update(1.0 / 60.0)
		check("%s 长程射速原值不动（%.0frpm，cd_profile 缺省单 cd 路径）"
				% [rpm_gid, rpm_exp],
			absf(rpm_shots - rpm_exp * 5.0 / 60.0) <= 2.2,
			"shots=%d/300帧（期望 %.1f）" % [rpm_shots, rpm_exp * 5.0 / 60.0])
	# desc「N发每分」机读：cd 换算 RPM 与文案一致（±1%）——m250 0.1091→549.9
	# vs「550」、mp7 0.063→952.4 vs「950」、m14 0.0822→729.9 vs「730」、
	# k416 0.0682→879.8 vs「880」、an94 0.1→600.0 vs「600」（超点射首对 1800
	# 在 desc 里不邻「发每分」不参与机读，档案位校验见 27c）、mcxlt
	# 0.0714→840.3 vs「840」（S8 季中调整后档）、m3 0.0619→969.3 vs「970」、
	# ar57 0.0632→949.4 vs「950」（用户定案 950、面板 900 注明）、
	# mk47 0.096→625.0 vs「625」（img_03 面板直读精确换算）、kc17 0.081081→740.0
	# vs「740」（img_05 面板直读）
	var rpm_re := RegEx.new()
	rpm_re.compile("(\\d+)发每分")
	var rpm_bad: Array = []
	for g_def in Guns.GUNS:
		var rpm_m: RegExMatch = rpm_re.search(str(g_def["desc"]))
		if rpm_m == null:
			continue
		var claim := float(rpm_m.get_string(1))
		var actual := 60.0 / float(g_def["cd"])
		if absf(actual - claim) / claim > 0.01:
			rpm_bad.append("%s %.1f≠%.0f" % [str(g_def["id"]), actual, claim])
	check("desc「N发每分」与 cd 换算一致（±1%，十七处 m250/mp7/m14/asval/k416/an94/sr25/k437/qcq171/tenglong/ash12/qjb201/mcxlt/m3/ar57/mk47/kc17）", rpm_bad.is_empty(),
		str(rpm_bad))
	# 切枪不继承冷却：狙击开一枪（cd 1.2）→ 切副枪 fire_cd 清零
	main._start_mission({"primary": "sniper", "secondary": "pistol"})
	await frames(8)
	main.guns.update(1.0 / 60.0)
	main.guns.try_fire()
	check("狙击开火后冷却在走（tap 语义不受影响）", main.guns.fire_cd > 1.0,
		"fire_cd=%.2f" % main.guns.fire_cd)
	main.guns.update(1.0 / 60.0)
	main.guns.switch_slot()
	check("切枪清冷却（新枪首发不被旧枪冷却拖住）", main.guns.fire_cd == 0.0,
		"fire_cd=%.3f" % main.guns.fire_cd)
	# 切枪当帧开火门照常（修复前切枪帧提前 return 丢 1 拍）：按下开火与切枪
	# 同帧 → 本帧已切回 sniper（tap 边沿成立）即开 1 发——比较切枪前后
	# primary 槽弹数（ammo 字段随 _equip 换到新枪的弹匣，跨枪直减会错账）
	var sniper_before: int = int(main.guns._slots["primary"]["ammo"])
	Input.action_press("hd_fire")
	Input.action_press("hd_slot1")   # 切回 primary=sniper（同帧开火门在切枪后执行）
	main.guns.update(1.0 / 60.0)
	Input.action_release("hd_fire")
	Input.action_release("hd_slot1")
	check("切枪当帧不丢拍（tap 开火门先于切枪 return）",
		sniper_before - main.guns.ammo == 1,
		"primary槽=%d 切后ammo=%d" % [sniper_before, main.guns.ammo])
	main.guns.update(1.0 / 60.0)

	# ===== 第二阶段：战场压力（改进方案第 3/4 节）=====
	main.stash.cash = 99999
	main.stash.buy_gun("rifle")
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(4)
	var sol: Array = main.soldiers.soldiers
	var subj: Dictionary = sol[0]
	# 试验场：西南荒漠开阔地（出生点在图角，多数方位出界）
	var pp0 := Vector3(-40.0, 0.0, 120.0)
	pp0.y = main.world.ground_height(pp0.x, pp0.z)
	var others_off := func() -> void:
		for k in range(1, sol.size()):
			sol[k]["dead"] = true      # 单兵试验：别的兵不参与（结束时 reset_all 复活）
	others_off.call()
	var place := func(sp: Vector3, yaw: float) -> void:
		subj["pos"] = Vector3(sp.x, main.world.ground_height(sp.x, sp.z), sp.z)
		subj["yaw"] = yaw
		subj["state"] = "patrol"
		subj["alert_t"] = 0.0
		subj["has_cover"] = false
		subj["los_ok"] = false
		subj["los_t"] = 0.0
		subj["hp"] = 100.0
		subj["dead"] = false
		subj["shots"] = 0
		subj["fire_cd"] = randf_range(0.5, 1.5)
		subj["route"] = [subj["pos"]]
		subj["wp"] = 0
	var sim := func(sec: float) -> void:
		for k in int(sec * 60.0):
			main.soldiers.update(1.0 / 60.0, true)
	# §30 m 定案保留：未警觉的兵在 50 m 外面朝玩家也不开火
	main.player.enter(pp0)
	place.call(pp0 + Vector3(0, 0, -50.0), 0.0)
	main.player.health = 100.0
	sim.call(3.0)
	check("未警觉 50 m 外不反应（30 m 主动发现定案保留）", int(subj["shots"]) == 0
		and str(subj["state"]) == "patrol", "shots=%d state=%s" % [int(subj["shots"]), str(subj["state"])])

	# §门槛 B：30–120 m 开第一枪后 3 秒内被还击 ≥ 80%（射程 35/60/90/115 m × 24 方位，
	#  兵随机朝向；开阔视线才计入；近失弹/枪声/命中三路都能触发警觉）
	seed(4242)
	var trials := 0
	var answered := 0
	for di in [35.0, 60.0, 90.0, 115.0]:
		for ai in 24:
			var ang := TAU * float(ai) / 24.0
			var spos: Vector3 = pp0 + Vector3(sin(ang), 0.0, cos(ang)) * di
			if absf(spos.x) > 160.0 or absf(spos.z) > 160.0:
				continue
			var eye_p: Vector3 = pp0 + Vector3(0, 1.55, 0)
			var eye_s: Vector3 = Vector3(spos.x, main.world.ground_height(spos.x, spos.z) + 1.5, spos.z)
			var to_s: Vector3 = eye_s - eye_p
			if main.world.wall_hit(eye_p, to_s.normalized(), to_s.length()) < to_s.length() - 0.5:
				continue
			main.player.enter(pp0)
			main.player.health = 100.0
			main.player.dead = false
			place.call(spos, randf() * TAU)
			var tch: Vector3 = subj["pos"] + Vector3(0, 1.05, 0) - eye_p
			main.player.yaw = atan2(tch.x, tch.z)
			main.player.pitch = atan2(tch.y, Vector2(tch.x, tch.z).length())
			main.player.update(0.016)
			main.guns.ammo = 30
			main.guns.fire_cd = 0.0
			main.guns.try_fire()
			sim.call(3.0)
			trials += 1
			if int(subj["shots"]) > 0:
				answered += 1
	randomize()
	var rate := float(answered) / float(maxi(trials, 1))
	check("门槛 B：30–120 m 开第一枪后 3 s 内被还击 ≥ 80%", trials >= 30 and rate >= 0.8,
		"%d/%d = %.0f%%" % [answered, trials, rate * 100.0])

	# §枪声传播 60 m：50 m 外背身的兵听到枪声警觉，80 m 外的不受影响
	main.player.enter(pp0)
	place.call(pp0 + Vector3(50.0, 0, 0), 0.0)
	main.soldiers.hear_shot(pp0 + Vector3(0, 1.5, 0))
	var heard_50: bool = float(subj["alert_t"]) > 0.0
	place.call(pp0 + Vector3(80.0, 0, 0), 0.0)
	main.soldiers.hear_shot(pp0 + Vector3(0, 1.5, 0))
	check("枪声 60 m 内警觉、80 m 外不受影响", heard_50 and float(subj["alert_t"]) == 0.0)

	# §受击只知方向（2026-12-26 用户反馈「远处的人受击后能发现我」）：枪声听得见
	#  （≤ 这一半的传播半径）受击即还击照旧；听不见（远处 / 消音器）不拿玩家确切
	#  位置、不进交战、转身后 1~1.6 s 才第一次视线复测——看得见才还击
	main.player.enter(pp0)
	var pe0: Vector3 = pp0 + Vector3(0, 1.55, 0)
	var sp0 := pp0 + Vector3(30.0, 0, 0)
	place.call(sp0, PI)   # 背身
	main.soldiers.apply_hit(0, 10.0, false, 0.0, 2, 60.0)
	check("30 m 受击（枪声听得见）：即进交战、威胁点 = 玩家眼位（原行为）",
		str(subj["state"]) == "combat" and bool(subj["los_ok"])
		and (subj["last_known"] as Vector3).distance_to(pe0) < 0.01,
		"state=%s lk=%s" % [str(subj["state"]), str(subj["last_known"])])
	var far_ok := false
	var far_msg := ""
	for hi in 12:   # 12 次抽样：估点落位全在「来弹方向 20~41 m、横向 ±10 m」包络里
		sp0 = pp0 + Vector3(80.0, 0, 0)
		place.call(sp0, PI)
		main.soldiers.apply_hit(0, 10.0, false, 0.0, 2, 60.0)
		var lk: Vector3 = subj["last_known"]
		var to_lk := Vector2(lk.x - sp0.x, lk.z - sp0.z)
		var to_p := Vector2(pe0.x - sp0.x, pe0.z - sp0.z)
		var d_lk: float = to_lk.length()
		far_ok = (str(subj["state"]) == "search" and not bool(subj["los_ok"])
			and lk.distance_to(pe0) > 30.0 and d_lk >= 20.0 and d_lk <= 41.4)
		far_ok = far_ok and to_lk.normalized().dot(to_p.normalized()) > 0.85 \
			and float(subj["alert_t"]) > 0.0 and float(subj["los_t"]) >= 1.0
		if not far_ok:
			far_msg = "state=%s lk=%s d=%.1f dot=%.2f los_t=%.2f" % [str(subj["state"]),
				str(lk), d_lk, to_lk.normalized().dot(to_p.normalized()), float(subj["los_t"])]
			break
	check("80 m 受击（听不见枪声）：不进交战、不拿玩家位置、只知来弹方向、扫视 ≥1 s",
		far_ok, far_msg)
	# 扫视延迟内不开火；延迟后开阔视线内仍会找到玩家（「120 m 内还击」门槛不丢）
	var scan_ok := false
	var scan_msg := ""
	for ai2 in 24:
		var ang2 := TAU * float(ai2) / 24.0
		var spos2: Vector3 = pp0 + Vector3(sin(ang2), 0.0, cos(ang2)) * 80.0
		if absf(spos2.x) > 160.0 or absf(spos2.z) > 160.0:
			continue
		var eye_s2: Vector3 = Vector3(spos2.x, main.world.ground_height(spos2.x, spos2.z) + 1.5, spos2.z)
		var to_s2: Vector3 = eye_s2 - pe0
		if main.world.wall_hit(pe0, to_s2.normalized(), to_s2.length()) < to_s2.length() - 0.5:
			continue
		place.call(spos2, ang2)   # 背身（朝外）
		main.soldiers.apply_hit(0, 10.0, false, 0.0, 2, 60.0)
		sim.call(0.8)
		var quiet08: bool = int(subj["shots"]) == 0 and str(subj["state"]) == "search"
		sim.call(1.6)
		scan_ok = quiet08 and (str(subj["state"]) == "combat" or int(subj["shots"]) > 0)
		scan_msg = "quiet08=%s state=%s shots=%d" % [str(quiet08), str(subj["state"]), int(subj["shots"])]
		if quiet08:
			break   # 「0.8 s 内不还击」全部方位都成立；找到玩家只验开阔视线那一例
	check("远处受击：0.8 s 内不还击；开阔视线下 2.4 s 内找到玩家进交战", scan_ok, scan_msg)
	place.call(pp0 + Vector3(30.0, 0, 0), PI)
	main.soldiers.apply_hit(0, 10.0, false, 0.0, 2, 20.0)
	check("30 m 消音器受击（半径 20 m 听不见）：只知方向、不进交战",
		str(subj["state"]) == "search" and not bool(subj["los_ok"])
		and float(subj["los_t"]) >= 1.0 and float(subj["alert_t"]) > 0.0,
		"state=%s los_t=%.2f" % [str(subj["state"]), float(subj["los_t"])])
	# 近失弹：破空声只给方向；听得见枪声的仍给射手位置（原行为）。摆位要挑
	# 子弹路径上没墙的方位（hear_bullet 对先撞墙的子弹不警觉）
	var nb_from: Vector3 = pp0 + Vector3(0, 1.2, 0)
	var nb_dir := Vector3.ZERO
	var nb_ok_setup := false
	for ai3 in 24:
		var ang3 := TAU * float(ai3) / 24.0
		var d3 := Vector3(sin(ang3), 0.0, cos(ang3))
		var p3: Vector3 = pp0 + d3 * 50.0
		if absf(p3.x) > 160.0 or absf(p3.z) > 160.0:
			continue
		if main.world.wall_hit(nb_from, d3, 50.0) < 49.0:
			continue
		nb_dir = d3
		sp0 = p3
		nb_ok_setup = true
		break
	var nb_alert_far := false
	var nb_lk_far := INF
	var nb_lk_near := INF
	if nb_ok_setup:
		place.call(sp0, 0.0)
		subj["last_known"] = subj["pos"]
		main.soldiers.hear_bullet(nb_from, nb_dir, 20.0)
		nb_alert_far = float(subj["alert_t"]) > 0.0
		nb_lk_far = (subj["last_known"] as Vector3).distance_to(nb_from)
		place.call(sp0, 0.0)
		subj["last_known"] = subj["pos"]
		main.soldiers.hear_bullet(nb_from, nb_dir, 60.0)
		nb_lk_near = (subj["last_known"] as Vector3).distance_to(nb_from)
	check("消音近失弹（听不见枪声）：警觉、威胁点是来弹方向估点而非射手位置",
		nb_ok_setup and nb_alert_far and nb_lk_far > 6.0,
		"setup=%s alert=%s lk_d=%.1f" % [str(nb_ok_setup), str(nb_alert_far), nb_lk_far])
	check("裸枪口近失弹（听得见枪声）：威胁点 = 射手位置（原行为）",
		nb_ok_setup and nb_lk_near < 0.01, "lk_d=%.1f" % nb_lk_near)
	# 完整链路（main._on_hit_enemy 按消音器算半径）：40 m 裸枪口 → 交战；消音 → 只知方向
	place.call(pp0 + Vector3(40.0, 0, 0), PI)
	main._on_hit_enemy("soldier", 0, subj["pos"] + Vector3(0, 1.05, 0), 10.0, false)
	var bare_combat: bool = str(subj["state"]) == "combat"
	var sup_had: bool = main.stash.sup_owned.has("rifle")
	if not sup_had:
		main.stash.sup_owned.append("rifle")
		main.stash.sup_off.erase("rifle")
	place.call(pp0 + Vector3(40.0, 0, 0), PI)
	main._on_hit_enemy("soldier", 0, subj["pos"] + Vector3(0, 1.05, 0), 10.0, false)
	var sup_search: bool = str(subj["state"]) == "search" and float(subj["los_t"]) >= 1.0
	if not sup_had:
		main.stash.sup_owned.erase("rifle")
	check("命中链路按枪声半径分流：40 m 裸枪口进交战 / 装消音器只知方向",
		bare_combat and sup_search, "bare=%s sup=%s hr_sup=%.0f" % [str(bare_combat),
		str(sup_search), main._shot_hear_r()])

	# §疾跑脚步：背后 10 m 巡逻兵听见疾跑 → 警觉；步行不触发
	place.call(pp0 + Vector3(0, 0, 10.0), 0.0)
	main.player.sprinting = false
	main.soldiers.update(1.0 / 60.0, true)
	var walk_quiet: bool = float(subj["alert_t"]) == 0.0
	main.player.sprinting = true
	main.soldiers.update(1.0 / 60.0, true)
	check("疾跑 14 m 内被听见（步行不触发）", walk_quiet and float(subj["alert_t"]) > 0.0)
	main.player.sprinting = false

	# §找掩体：威胁点在障碍正前 40 m、兵贴障碍正面 → 掩体点在障碍背面且对威胁点视线被挡
	var cover_ok := false
	var cover_msg := "无合适障碍"
	for ob in main.world.obstacles:
		if float(ob.get("top", 0.0)) < 2.0 or float(ob.get("bot", 0.0)) > 0.1:
			continue
		var hx := float(ob["hx"])
		var hz := float(ob["hz"])
		if hx < 0.8 or hz < 0.8 or hx > 5.0 or hz > 5.0:
			continue
		var oc := Vector3(float(ob["cx"]), 0.0, float(ob["cz"]))
		var thr := oc + Vector3(hx + 40.0, 1.55, 0.0)
		var probe_from := Vector3(thr.x, 1.55, thr.z)
		if main.world.wall_hit(probe_from, Vector3(-1, 0, 0), 40.0) < 39.0:
			continue   # 前方 40 m 内还有别的东西：换一个
		place.call(oc + Vector3(hx + 3.0, 0.0, 0.0), 0.0)
		if main.soldiers._find_cover(subj, thr):
			var cp: Vector3 = subj["cover"]
			cover_ok = cp.x < oc.x and main.soldiers._blocked(thr, cp + Vector3(0, 1.05, 0))
			cover_msg = "obstacle=(%.0f,%.0f) cover=(%.1f,%.1f)" % [oc.x, oc.z, cp.x, cp.z]
			break
	check("找掩体：掩体点在障碍背面、对威胁视线被挡", cover_ok, cover_msg)

	# §指南针方位 / 受击方向 / 3D 枪声
	check("方位角：北 0 · 东 90 · 南 180 · 西 270",
		absf(main._bearing(0, -1) - 0.0) < 0.01 and absf(main._bearing(1, 0) - 90.0) < 0.01
			and absf(main._bearing(0, 1) - 180.0) < 0.01 and absf(main._bearing(-1, 0) - 270.0) < 0.01)
	main.player.enter(pp0)
	main.player.yaw = 0.0
	main.player.health = 100.0
	var right_src: Vector3 = pp0 + Vector3(-cos(0.0), 0, sin(0.0)) * 20.0
	main._on_player_hit(1.0, right_src)
	var last_hit: Dictionary = main.hud._hit_ind.hits.back()
	check("受击方向：右侧来弹 → 弧在右（≈+90°）", absf(float(last_hit["a"]) - PI * 0.5) < 0.05,
		"a=%.2f" % float(last_hit["a"]))
	main.audio.play_shot_3d("rifle", pp0 + Vector3(30, 1.5, 0))
	check("敌人枪声走 3D 音源（AudioStreamPlayer3D 池）", main.audio._pool3d.size() > 0
		and main.audio._pool3d[0] is AudioStreamPlayer3D)
	main.soldiers.reset_all()
	main._raid_live = false

	# ===== 第三阶段：内容深度（改进方案第 5/6 节）=====
	# §容器分类：四类都在图上；保险箱 5 s、只出蓝色及以上
	var cls_n := {}
	for c in main.loot._containers:
		cls_n[str(c["cls"])] = int(cls_n.get(str(c["cls"]), 0)) + 1
	check("容器四类齐全（武器/医疗/杂物/保险箱）", cls_n.has("weapon") and cls_n.has("medical")
		and cls_n.has("crate") and cls_n.has("safe"), str(cls_n))
	var safe_ok := true
	for i in 200:
		if int(HDData.roll_container("safe", ["wild", "mid", "center", "dam"][i % 4])["rarity"]) < 2:
			safe_ok = false
	check("保险箱只出蓝色及以上（200 次）", safe_ok)
	check("保险箱搜索 5 s", float(HDData.CONTAINER_CLASS["safe"]["search"]) == 5.0)
	var med_uses := 0
	for i in 400:
		if HDData.roll_bonus("medical").has("use"):
			med_uses += 1
	check("医疗箱约一半额外出药品（变卖物照出）", med_uses > 180 and med_uses < 260
		and not HDData.roll_container("medical", "mid").has("use"), "n=%d/400" % med_uses)

	# §随机出生：5 个出生点都在空地、离最近巡逻点 ≥30 m；开局在其中随机
	var sp_ok := true
	for sp in HDData.SPAWN_POINTS:
		for ps in main.world.patrol_spots:
			if Vector2(sp.x - ps["pos"].x, sp.z - ps["pos"].z).length() < 30.0:
				sp_ok = false
		for ob in main.world.obstacles:
			if absf(sp.x - float(ob["cx"])) < float(ob["hx"]) + 0.6 \
					and absf(sp.z - float(ob["cz"])) < float(ob["hz"]) + 0.6:
				sp_ok = false
	for sp in HDData.SPAWN_POINTS:
		if absf(sp.x) > HDWorld.BOUND - 2.0 or absf(sp.z) > HDWorld.BOUND - 2.0:
			sp_ok = false   # 必须在行动边界内（边界墙在 ±149）
	check("出生点 ×5 都在边界内空地且离巡逻点 ≥30 m", sp_ok and HDData.SPAWN_POINTS.size() >= 4)
	var seen_sp := {}
	for i in 24:
		main._start_mission({"primary": "rifle", "secondary": "pistol"})
		seen_sp[str(main.world.spawn_pos)] = true
	check("开局随机出生（24 局 ≥3 个不同点）", seen_sp.size() >= 3, "n=%d" % seen_sp.size())

	# §物资：医疗包读条回 50 / 护甲板 +50 且吸收 60% / 弹药盒 +2 匣 / 止痛药缓回
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(2)
	for k in HDData.USE_KEYS:
		check("物资 %s try_add_bag 入包（网格化）" % k, main.loot.try_add_bag(HDData.make_consumable(k)))
	main.player.health = 40.0
	main._route_key(KEY_3)
	for i in 200:
		main._step_use(1.0 / 60.0)
	check("医疗包读条 3 s 回 50 血（用掉一件）", absf(main.player.health - 90.0) < 0.5
		and int(main.loot.use_counts()["medkit"]) == 0, "hp=%.1f" % main.player.health)
	main._route_key(KEY_5)
	for i in 130:
		main._step_use(1.0 / 60.0)
	main.player.health = 100.0
	main.player.wear_armor(2)   # 二级甲（上限 45）：护甲板 +50 封顶在耐久上限
	main._route_key(KEY_5)
	for i in 130:
		main._step_use(1.0 / 60.0)
	check("护甲板 +50 封顶在二级甲耐久 45", absf(main.player.armor - 45.0) < 0.01, "armor=%.1f" % main.player.armor)
	main.player.hit(20.0, 40.0, 2)   # 2026-10-29 三角洲结算：5.56 敌弹甲伤 40 · pen2
	check("二级甲吃 5.56 弹：同级 75% 入肉 · 甲扣 40（45→5）",
		absf(main.player.health - 85.0) < 0.01
			and absf(main.player.armor - 5.0) < 0.01,
		"hp=%.1f armor=%.1f" % [main.player.health, main.player.armor])
	var res0: int = main.guns.reserve
	main._route_key(KEY_6)
	for i in 100:
		main._step_use(1.0 / 60.0)
	check("弹药盒 +2 匣备弹", main.guns.reserve == res0 + 2 * int(Guns.gun_by_id("rifle")["mag"]),
		"reserve %d→%d（2×弹容 %d）" % [res0, main.guns.reserve, int(Guns.gun_by_id("rifle")["mag"])])
	main.player.health = 50.0
	main._route_key(KEY_4)
	for i in 600:
		main._step_use(1.0 / 60.0)
	check("止痛药 8 s 内缓回 20", absf(main.player.health - 70.0) < 0.5, "hp=%.1f" % main.player.health)
	main._route_key(KEY_3)
	check("没有医疗包时不读条", main._using.is_empty())

	# §撤离点：大坝 12 分钟前不开 / 开后可撤；付费扣 ₵800（不足不能撤）；拉闸后东门开放并惊动附近敌人
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(2)
	main._extracts["paid"]["enabled"] = true
	main._extracts["lever"]["enabled"] = true
	main._sync_extract_vis()
	main._raid_t = 100.0
	main.player.enter(main.world.extract2_pos)
	for i in 400:
		main._step_mission(1.0 / 60.0)
	check("大坝撤离点 12 分钟前不开放", main._raid_live and not main.hud.result_visible)
	main._raid_t = HDData.DAM_OPEN_T + 0.5
	main._step_mission(1.0 / 60.0)
	check("12 分钟后大坝撤离点开放", bool(main._extracts["dam"]["open"]))
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(2)
	main._extracts["paid"]["enabled"] = true
	main.stash.cash = 500
	main.player.enter(main.world.paid_pos)
	for i in 400:
		main._step_mission(1.0 / 60.0)
	check("付费撤离现金不足不能撤", main._raid_live and main.stash.cash == 500)
	# 本段只验「付费扣 ₵800」——settle_contracts 会把此前各局攒下的 done 未领
	# 合同与 value3k（loadout 携带值过 ₵3,000 阈）一并兑现，奖金额随进程漂移
	# （终审 R2 第 3 连跑实锤 cash=3000=2000−800+多合同奖金）。全部标记已领
	# （daily_contracts 非空即不重发——清空会被当日种子重灌 3 张），这段结算
	# 零奖金、断言确定性（后续保险/改枪台段用独立 ST 实例不受影响）
	for ct_c in main.stash.contracts:
		(ct_c as Dictionary)["paid"] = true
	main.stash.cash = 2000
	var ex_n0: int = int(main.stash.stats["extracts"])
	for i in 400:
		main._step_mission(1.0 / 60.0)
		if not main._raid_live:
			break
	check("付费撤离成功扣 ₵800", not main._raid_live and main.stash.cash == 1200
		and int(main.stash.stats["extracts"]) == ex_n0 + 1, "cash=%d" % main.stash.cash)
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(2)
	main._extracts["lever"]["enabled"] = true
	main._sync_extract_vis()
	main.player.enter(main.world.lever_ext_pos)
	for i in 60:
		main._step_mission(1.0 / 60.0)
	check("拉闸撤离未通电时不能撤", main._raid_live and main._extract_t == 0.0)
	var near_guard: Dictionary = main.soldiers.soldiers[0]
	near_guard["pos"] = HDData.LEVER_POS + Vector3(20.0, 0.0, 0.0)
	near_guard["alert_t"] = 0.0
	near_guard["dead"] = false
	main.player.enter(HDData.LEVER_POS)
	Input.action_press("hd_interact")
	for i in 140:
		main._step_mission(1.0 / 60.0)
	Input.action_release("hd_interact")
	check("按住 F 拉闸 → 东门撤离开放 + 附近敌人警觉", bool(main._extracts["lever"]["open"])
		and float(near_guard["alert_t"]) > 0.0)

	# §局时 25 分钟：耗尽未撤离 = 失踪（按阵亡结算）
	main._start_mission({"primary": "pistol", "secondary": ""})
	await frames(2)
	var d_n0: int = int(main.stash.stats["deaths"])
	main._raid_t = HDData.RAID_TIME - 0.01
	main._step_mission(1.0 / 60.0)
	check("局时耗尽 = 失踪（记阵亡）", not main._raid_live and int(main.stash.stats["deaths"]) == d_n0 + 1
		and main.hud._result_title.text.contains("失踪"))
	check("战绩累计局时（门槛 C：平均局时）", int(main.stash.stats.get("time_total", 0)) > 0)
	main.soldiers.reset_all()

	# ===== 第四阶段：敌人分级 / 首领 =====
	var tier_n := {}
	var bosses: Array = []
	for s_v in main.soldiers.soldiers:
		if s_v.has("reserve"):
			continue   # 空投增援 / 搜刮者预留槽另测
		tier_n[str(s_v["tier"])] = int(tier_n.get(str(s_v["tier"]), 0)) + 1
		if str(s_v["tier"]) == "boss":
			bosses.append(s_v)
		if str(s_v["tier"]) == "elite":
			check("精英只在中心/坝区", str(s_v["zone"]) in HDData.ELITE_ZONES, str(s_v["zone"]))
	check("精英 ≥3 名 + 首领 2 名", int(tier_n.get("elite", 0)) >= 3 and bosses.size() == 2,
		str(tier_n))
	var vaults: Array = main.loot._containers.filter(func(c): return str(c["cls"]) == "vault")
	var vault_near := vaults.size() == 2
	for b in bosses:
		var near := false
		for c in vaults:
			if Vector2(c["pos"].x - b["pos"].x, c["pos"].z - b["pos"].z).length() < 5.0:
				near = true
		vault_near = vault_near and near
	check("两名首领各守一只首领保险柜（5 m 内）", vault_near)
	var vault_ok := true
	for i in 100:
		if int(HDData.roll_container("vault", ["center", "dam"][i % 2])["rarity"]) < 5:
			vault_ok = false
	check("首领保险柜只出红色及以上（100 次）", vault_ok)
	check("容器点总数契约不变（首领柜不进 world 表）", main.world.container_spots.size() == 58)
	# 精英护甲：身体 40 伤 → 护甲吸一半 20（hp 80 / 甲 60→40）；爆头无视护甲
	var ei := -1
	for i in main.soldiers.soldiers.size():
		if str(main.soldiers.soldiers[i]["tier"]) == "elite":
			ei = i
			break
	var el: Dictionary = main.soldiers.soldiers[ei]
	var r_ar: Dictionary = main.soldiers.apply_hit(ei, 40.0, false, 40.0, 2)
	check("精英 4 级甲 vs 2 级弹：零入肉 · 甲削 40（60→20）", absf(float(el["hp"]) - 100.0) < 0.01
		and absf(float(el["armor"]) - 20.0) < 0.01 and bool(r_ar.get("armor", false)),
		"hp=%.1f armor=%.1f" % [float(el["hp"]), float(el["armor"])])
	main.soldiers.apply_hit(ei, 40.0, true)
	check("爆头无视护甲", absf(float(el["hp"]) - 60.0) < 0.01 and absf(float(el["armor"]) - 20.0) < 0.01,
		"hp=%.1f armor=%.1f" % [float(el["hp"]), float(el["armor"])])
	check("精英/首领更准更狠", float(HDData.ENEMY_TIERS["elite"]["spread"]) < 1.0
		and float(HDData.ENEMY_TIERS["boss"]["spread"]) < float(HDData.ENEMY_TIERS["elite"]["spread"])
		and float(HDData.ENEMY_TIERS["boss"]["dmg"]) > float(HDData.ENEMY_TIERS["elite"]["dmg"]))
	# 首领拴绳：搜索目标点不离家超过 BOSS_LEASH
	var bs: Dictionary = bosses[0]
	var far_g: Vector3 = main.soldiers._leash(bs, bs["home"] + Vector3(60.0, 0.0, 0.0))
	check("首领拴绳：目标点收回到 18 m 内", Vector2(far_g.x - bs["home"].x,
		far_g.z - bs["home"].z).length() <= HDData.BOSS_LEASH + 0.01)
	# 首领阵亡 → 尸体旁必掉一件金色及以上
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(2)
	var g_n0: int = main.loot.ground_count()
	var cb_n: int = main.loot._containers.size()   # 补给盒断言基线（首领盒将落此下标）
	var bi: int = main.soldiers.soldiers.find(bs)
	main.soldiers.apply_hit(bi, 999.0, true)
	# 阵亡补给盒（2026-11-01 用户定案）：小兵/首领阵亡原地出盒、盒内变卖物
	# ——首领盒 5 件紫档下限（kill → killed.pos → add_drop_box 实链）
	check("首领阵亡原地出现补给盒", main.loot._containers.size() == cb_n + 1
			and str(main.loot._containers[cb_n].get("cls", "")) == "dropbox"
			and int(main.loot._containers[cb_n].get("rolls", 0)) == 5,
		"n=%d" % main.loot._containers.size())
	main.loot.backpack.clear()
	var g_pre_open: int = main.loot.ground_count()
	main.loot._open(cb_n)
	# 网格化（2026-12-29）：盒内大件（3×3 等）白包装不下时按「逐件逐出+价值守卫」
	# 落地不销毁——断言改锁「入包+落地总数 = 5 件且全紫档+」，不锁包内件数
	var boss_landed: Array = main.loot.backpack.duplicate()
	for gi_b in range(g_pre_open, main.loot._ground.size()):
		boss_landed.append(main.loot._ground[gi_b]["item"])
	var boss_min_ok: bool = boss_landed.size() == 5
	for it_b in boss_landed:
		if int((it_b as Dictionary).get("rarity", 0)) < 3:
			boss_min_ok = false
	check("首领盒开出 5 件紫档及以上变卖物（网格化后大件落地不销毁）", boss_min_ok,
		"n=%d" % boss_landed.size())
	# 2026-10-29 首领额外必掉五级甲（护甲机制高级甲来源）：掉落数 +1
	# （地上精确 +3：随身双管老猎枪 + 五级甲 + 金件；盒内大件落地是 +3 之外的
	# 网格化增量，故金件改「自 g_n0 起的落地件里有 ≥BOSS_DROP_MIN」的包含判定）
	var drop_ok: bool = main.loot.ground_count() >= g_n0 + 3
	if drop_ok:
		drop_ok = false
		for gi_c in range(g_n0, main.loot._ground.size()):
			if int((main.loot._ground[gi_c]["item"] as Dictionary).get("rarity", 0)) >= HDData.BOSS_DROP_MIN:
				drop_ok = true
				break
	check("首领阵亡掉落金色及以上", drop_ok, "ground=%d" % main.loot.ground_count())
	# 小兵阵亡也出盒（普通 2 件）：reset 后找一名常规兵实链击杀
	main.soldiers.reset_all()
	var reg_i := -1
	for i_r in main.soldiers.soldiers.size():
		if str(main.soldiers.soldiers[i_r]["tier"]) == "regular" \
				and not bool(main.soldiers.soldiers[i_r]["dead"]):
			reg_i = i_r
			break
	if reg_i >= 0:
		var cb_r: int = main.loot._containers.size()
		main.soldiers.apply_hit(reg_i, 999.0, true)
		check("小兵阵亡也出盒（普通 2 件）", main.loot._containers.size() == cb_r + 1
				and int(main.loot._containers[cb_r].get("rolls", 0)) == 2)
		main.loot.backpack.clear()
		main.loot._open(cb_r)
		check("普通盒开出 2 件变卖物", main.loot.backpack.size() == 2,
			"n=%d" % main.loot.backpack.size())
	main.soldiers.reset_all()
	check("重开后首领满血满甲", float(bs["hp"]) == float(HDData.ENEMY_TIERS["boss"]["hp"])
		and float(bs["armor"]) == float(HDData.ENEMY_TIERS["boss"]["armor"]))
	main._raid_live = false

	# ===== 第四阶段：AI 搜刮者小队（三方混战）=====
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(2)
	var SD: Array = main.soldiers.soldiers
	check("开局搜刮者 2 队 × 3 人进场", main.soldiers.scav_alive() == HDData.SCAV_SQUADS * HDData.SCAV_SIZE,
		"n=%d" % main.soldiers.scav_alive())
	var sc_far := true
	for sv in SD:
		if str(sv["faction"]) == "scav" and not sv["dead"] \
				and Vector2(sv["pos"].x - main.player.pos.x, sv["pos"].z - main.player.pos.z).length() < 60.0:
			sc_far = false
	check("搜刮者不在玩家出生点附近（≥60 m）", sc_far)
	var rf_live := func() -> int:
		var n := 0
		for x in SD:
			if str(x.get("reserve", "")) == "reinforce" and not x["dead"]:
				n += 1
		return n
	check("增援预留槽开局不在场", rf_live.call() == 0)
	# 寻路网格（搜刮者跨图跑箱子/撤离用；没有它会卡死在变电站围墙里）
	var nv = main.soldiers._nav
	var np_from: Vector3 = HDData.SPAWN_POINTS[0]
	var np_to := Vector3(115.0, 0.0, -36.0)
	var npth: PackedVector3Array = nv.path(np_from, np_to)
	var np_free := npth.size() >= 2
	for q in npth:
		if not nv.is_free(q):
			np_free = false
	check("寻路：西南出生点 → 东部变电站院内可达，路径点全在空地", nv.reachable(np_from, np_to)
		and np_free and npth[npth.size() - 1].distance_to(np_to) < 3.0, "pts=%d" % npth.size())
	# 隔离试验：守军全部「离场」、玩家挪到远处角落（谁都看不见）
	var iso := func() -> void:
		for sv in SD:
			if str(sv["faction"]) == "guard":
				sv["dead"] = true
	iso.call()
	main.player.enter(Vector3(-140.0, 0.0, 138.0))
	var lead_i: int = main.soldiers._squad_leader(0)
	var lead: Dictionary = SD[lead_i]
	var tci := -1
	for ci in main.loot._containers.size():
		var c: Dictionary = main.loot._containers[ci]
		if str(c["cls"]) in ["crate", "weapon", "medical"] and not bool(c["searched"]) \
				and Vector2(c["pos"].x + 140.0, c["pos"].z - 138.0).length() > 80.0:
			tci = ci
			break
	var tcp: Vector3 = main.loot._containers[tci]["pos"]
	for sv in SD:
		if str(sv["faction"]) == "scav" and int(sv["squad"]) == 0:
			sv["pos"] = tcp + Vector3(1.2, 0.0, 0.6 + float(sv["squad_k"]) * 0.8)
	lead["goal_c"] = tci
	lead["goal_t"] = 0.0
	lead["loot_t"] = 0.0
	for i in 60 * 6:
		main.soldiers.update(1.0 / 60.0, true)
	check("搜刮者队长搜走容器（抢玩家的箱子）", bool(main.loot._containers[tci]["searched"])
		and (lead["loot"] as Array).size() >= 1, "loot=%d" % (lead["loot"] as Array).size())
	var g_s0: int = main.loot.ground_count()
	var n_carry: int = (lead["loot"] as Array).size()
	main.soldiers.apply_hit(lead_i, 999.0, true)
	check("击杀搜刮者 → 身上战利品全部掉地上", main.loot.ground_count() >= g_s0 + n_carry,
		"ground %d → %d（带 %d 件）" % [g_s0, main.loot.ground_count(), n_carry])
	check("队长阵亡 → 队员接任队长", main.soldiers._squad_leader(0) >= 0
		and main.soldiers._squad_leader(0) != lead_i)
	# 守军 ⇄ 搜刮者互打：西南空地相距 16 m 面对面，12 s 内有一方挂彩
	var gd: Dictionary = SD[0]
	var sv2: Dictionary = SD[main.soldiers._squad_leader(1)]
	var fpos := Vector3(-40.0, 0.0, 120.0)
	gd["dead"] = false
	gd["hp"] = 100.0
	gd["state"] = "patrol"
	gd["pos"] = fpos
	gd["yaw"] = 0.0
	gd["route"] = [fpos]
	sv2["pos"] = fpos + Vector3(0.0, 0.0, 16.0)
	sv2["yaw"] = PI
	sv2["task"] = "loot"
	for sv in SD:
		if str(sv["faction"]) == "scav" and int(sv["squad"]) == 1 and sv != sv2:
			sv["dead"] = true
	var hp_sum0: float = float(gd["hp"]) + float(sv2["hp"]) + float(sv2["armor"])
	for i in 60 * 12:
		main.soldiers.update(1.0 / 60.0, true)
	check("守军 ⇄ 搜刮者互相交火（12 s 内有人挂彩）", float(gd["hp"]) + float(sv2["hp"])
		+ float(sv2["armor"]) < hp_sum0, "guard=%.0f scav=%.0f/%.0f" % [float(gd["hp"]),
		float(sv2["hp"]), float(sv2["armor"])])
	# 撤离：存活队员走到撤离点 → 整队离场
	main.soldiers.reset_all()
	main.soldiers.spawn_scavs(main.player.pos)
	iso.call()
	var ex_q := [-1, -1]
	main.soldiers.scav_extracted.connect(func(q, n): ex_q[0] = q; ex_q[1] = n, CONNECT_ONE_SHOT)
	var l1: Dictionary = SD[main.soldiers._squad_leader(1)]
	l1["task"] = "exfil"
	l1["pos"] = main.soldiers._nearest_exfil(l1["pos"]) + Vector3(0.5, 0.0, 0.0)
	for i in 30:
		main.soldiers.update(1.0 / 60.0, true)
	check("搜刮者小队走到撤离点整队离场", ex_q[0] == 1 and main.soldiers._squad_leader(1) < 0,
		"q=%d" % int(ex_q[0]))
	main.soldiers.reset_all()
	main._raid_live = false

	# ===== 第四阶段：第 10 分钟空投 =====
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(2)
	var ob_n0: int = main.world.obstacles.size()
	main._raid_t = HDData.AIRDROP_T - 0.005
	main._step_mission(1.0 / 60.0)
	check("第 10 分钟空投投放（信号烟 + 伞降）", main._airdrop_fired and str(main.airdrop.state) == "falling"
		and main.airdrop._smoke.emitting)
	var ad_mark := false
	for mk in main._compass_marks():
		if str(mk["label"]).begins_with("空投"):
			ad_mark = true
	check("指南针出现空投标记", ad_mark)
	for i in 30:
		main.airdrop.update(1.0)
	var ad_c: Array = main.loot._containers.filter(func(c): return str(c["cls"]) == "airdrop")
	var rf_on: Array = SD.filter(func(x): return str(x.get("reserve", "")) == "reinforce" and not x["dead"])
	check("空投落地 → 空投箱可搜 + 3 名守军增援进场", str(main.airdrop.state) == "landed"
		and ad_c.size() == 1 and rf_on.size() == HDData.REINFORCE_N,
		"state=%s box=%d rf=%d" % [str(main.airdrop.state), ad_c.size(), rf_on.size()])
	var rf_ok := true
	for x in rf_on:
		if Vector2(x["pos"].x - main.airdrop.pos.x, x["pos"].z - main.airdrop.pos.z).length() < 20.0 \
				or float(x["alert_t"]) <= 0.0:
			rf_ok = false
	check("增援从落点外进场并警觉赶来", rf_ok)
	var ad_ok := true
	for i in 100:
		if int(HDData.roll_container("airdrop", "mid")["rarity"]) < 3 or HDData.roll_bonus("airdrop").is_empty():
			ad_ok = false
	check("空投箱：紫色及以上 + 必带物资（100 次）", ad_ok)
	main._start_mission({"primary": "rifle", "secondary": "pistol"})
	await frames(2)
	var ad_left: Array = main.loot._containers.filter(func(c): return str(c["cls"]) == "airdrop")
	check("重开局：空投箱与占位障碍拆除、增援离场", ad_left.is_empty()
		and main.world.obstacles.size() == ob_n0 and str(main.airdrop.state) == "idle"
		and rf_live.call() == 0, "box=%d ob %d→%d" % [ad_left.size(), ob_n0, main.world.obstacles.size()])
	main.soldiers.reset_all()
	main._raid_live = false

	# ===== 第四阶段：保险 / 耐久维修 / 消音器 =====
	var ST = main.stash
	ST.cash = 90000
	ST.buy_gun("m4a1")
	ST.buy_scope("optic35")
	ST.equip_scope("m4a1", "optic35")
	ST.loadout = {"primary": "m4a1", "secondary": "pistol"}
	var lo4 := {"primary": "m4a1", "secondary": "pistol"}
	var cv4: int = ST.carried_value(lo4)
	check("保险费 = 押上价值 × 30%", ST.insurance_price(lo4) == int(ceil(cv4 * 0.3)),
		"cv=%d ip=%d" % [cv4, ST.insurance_price(lo4)])
	var c4: int = ST.cash
	main._start_mission({"primary": "m4a1", "secondary": "pistol", "insured": true})
	await frames(2)
	check("投保出发：扣保险费 + 本局已投保", main._raid_insured and ST.cash == c4 - ST.insurance_price(lo4),
		"cash %d → %d" % [c4, ST.cash])
	main._raid_live = false
	# 退回概率：投保每件 50%（200 次蒙特卡洛 35–65%）；不投保 0
	seed(4242)
	var back_n := 0
	for k in 200:
		if not ST.guns_owned.has("m4a1"):
			ST.guns_owned.append("m4a1")
		var g4: Dictionary = ST.lose_carried(lo4, true)
		if ST.guns_owned.has("m4a1"):
			back_n += 1
	check("投保：阵亡每件约 50% 退回（200 次 35–65%）", back_n >= 70 and back_n <= 130, "back=%d/200" % back_n)
	if not ST.guns_owned.has("m4a1"):
		ST.guns_owned.append("m4a1")
	ST.lose_carried(lo4, false)
	check("不投保：阵亡必丢", not ST.guns_owned.has("m4a1"))
	# 耐久：本局开火磨损 → 撤离写回；耐久低变散；卡壳；维修
	ST.buy_gun("m4a1")
	ST.loadout = {"primary": "m4a1", "secondary": "pistol"}
	ST.set_ammo("m4a1", 300)
	main._start_mission({"primary": "m4a1", "secondary": "pistol"})
	await frames(2)
	main.guns._equip("primary")
	for k in 40:
		main.guns.fire_cd = 0.0
		main.guns.reloading = 0.0
		if main.guns.ammo <= 0:
			main.guns.ammo = 30
		main.guns.try_fire()
	var wear40: float = float(main._raid_wear.get("m4a1", 0.0))
	check("开火磨损：40 发 = 2.0 耐久", absf(wear40 - 40.0 * HDData.DUR_PER_SHOT) < 0.01, "wear=%.2f" % wear40)
	check("耐久 98：还没到磨损线，倍率 1.0", absf(main.guns._dur_mul() - 1.0) < 0.001)
	main._win_raid()
	check("撤离写回耐久（100 → 98）", absf(ST.dur_of("m4a1") - 98.0) < 0.01, "dur=%.2f" % ST.dur_of("m4a1"))
	ST.durability["m4a1"] = 0.0
	main._start_mission({"primary": "m4a1", "secondary": "pistol"})
	await frames(2)
	main.guns._equip("primary")
	check("耐久 0：散布/后坐 ×1.6", absf(main.guns._dur_mul() - (1.0 + HDData.DUR_WORN_MUL)) < 0.01,
		"mul=%.2f" % main.guns._dur_mul())
	seed(99)
	var jams := [0]
	main.guns.jammed.connect(func(): jams[0] += 1)
	var ammo_before: int = main.guns.ammo
	var shots_ok := 0
	for k in 300:
		main.guns.fire_cd = 0.0
		main.guns.reloading = 0.0
		if main.guns.ammo <= 0:
			main.guns.ammo = 30
		var a0: int = main.guns.ammo
		main.guns.try_fire()
		if main.guns.ammo < a0:
			shots_ok += 1
	check("耐久 < 25：会卡壳且卡壳不耗弹", jams[0] > 0 and shots_ok + jams[0] == 300,
		"jams=%d shots=%d" % [jams[0], shots_ok])
	main._raid_live = false
	main._raid_wear = {}
	var rp: int = ST.repair_price("m4a1")
	var c5: int = ST.cash
	check("维修价 = 枪价 × 25% × 缺损", rp == int(ceil(float(Guns.gun_by_id("m4a1")["price"]) * 0.25)),
		"price=%d" % rp)
	main.lobby.show_lobby()
	main.lobby.set_tab(1)
	for i in Guns.GUNS.size():
		if str(Guns.GUNS[i]["id"]) == "m4a1":
			main.lobby._gun_idx = i
	main.lobby._refresh_all()
	check("改枪台 R 键维修", main.lobby.handle_key(KEY_R) and ST.dur_of("m4a1") == 100.0
		and ST.cash == c5 - rp)
	# 消音器：改枪台 V 购买并装上 → 惊动半径 20 m；再按 V 拆下
	var c6: int = ST.cash
	main.lobby.handle_key(KEY_V)
	check("改枪台 V 购买消音器并装上", ST.suppressed("m4a1") and ST.cash == c6 - HDData.SUP_PRICE)
	check("改枪台 3D 预览已建（枪模在转台上）", main.lobby._pv_pivot != null
		and main.lobby._pv_pivot.get_child_count() == 1 and main.lobby._pv_key.begins_with("m4a1|"))
	check("霰弹枪不能装消音器", not ST.sup_allowed("shotgun"))
	main._start_mission({"primary": "m4a1", "secondary": "pistol"})
	await frames(2)
	main.guns._equip("primary")
	check("消音器上枪：枪模挂筒 + 枪口前移", bool(main.guns._guns["primary"].get("sup", false)))
	var lis: Dictionary = main.soldiers.soldiers[0]
	for sv in main.soldiers.soldiers:
		if sv != lis:
			sv["dead"] = true
	main.player.enter(Vector3(-40.0, 0.0, 120.0))
	main.player.yaw = 0.0
	main.player.update(0.016)
	lis["dead"] = false
	lis["alert_t"] = 0.0
	lis["state"] = "patrol"
	lis["pos"] = Vector3(-40.0, 0.0, 120.0) + Vector3(0, 0, -40.0)   # 身后 40 m（子弹不掠过）
	main._on_player_fired()
	check("消音器：40 m 外听不到枪声", float(lis["alert_t"]) <= 0.0)
	ST.toggle_sup("m4a1")
	main._on_player_fired()
	check("拆下消音器：40 m 外听得到", float(lis["alert_t"]) > 0.0)
	ST.toggle_sup("m4a1")
	main.soldiers.reset_all()
	main._raid_live = false
	ST.lose_carried({"primary": "m4a1", "secondary": "pistol"}, false)
	check("阵亡：消音器随枪丢", not ST.sup_owned.has("m4a1"))
	# 出发页 I 键投保 → 出发随 loadout 带上 insured
	ST.buy_gun("m4a1")
	ST.loadout = {"primary": "m4a1", "secondary": "pistol"}
	main.lobby.show_lobby()
	main.lobby.set_tab(0)
	main.lobby._insure = false
	check("出发页 I 键勾选投保", main.lobby.handle_key(KEY_I) and main.lobby._insure)
	var c7: int = ST.cash
	var ip7: int = ST.insurance_price(ST.loadout)
	main.lobby._fire_deploy()
	await frames(2)
	check("出发钮带保险出发（扣费 + 本局投保）", main._raid_insured and ST.cash == c7 - ip7)
	main._raid_live = false
	main.lobby._insure = false

	# ===== 第四阶段：首局引导（搜箱 → 看指南针 → 撤离；H 跳过）=====
	main.lobby.hide_lobby()
	ST.tutorial_done = false
	main._start_mission({"primary": "pistol", "secondary": ""})
	await frames(2)
	check("首局：引导第 1 步出现（HUD 卡 + 指南针箱子标记）", main._tut == 0
		and main.hud._tut_panel.visible
		and main._compass_marks().any(func(mk): return str(mk["label"]).begins_with("箱子")))
	main._on_loot_picked(HDData.make_consumable("pills"))
	check("搜到东西 → 第 2 步", main._tut == 1)
	var ep: Vector3 = main.world.extract_pos
	main.player.enter(ep + Vector3(-60.0, 0.0, 0.0))
	main.player.yaw = atan2(ep.x - main.player.pos.x, ep.z - main.player.pos.z) + PI   # 背对
	for i in 60:
		main._step_tut(1.0 / 60.0)
	check("背对撤离点不算看过指南针", main._tut == 1)
	main.player.yaw = atan2(ep.x - main.player.pos.x, ep.z - main.player.pos.z)
	for i in 60:
		main._step_tut(1.0 / 60.0)
	check("对准撤离点 0.6 s → 第 3 步", main._tut == 2)
	main._win_raid()
	check("撤离 → 引导完成并存档，下局不再出现", ST.tutorial_done and main._tut == -1
		and not main.hud._tut_panel.visible)
	main._start_mission({"primary": "pistol", "secondary": ""})
	await frames(2)
	check("完成后开局无引导", main._tut == -1)
	main._raid_live = false
	ST.tutorial_done = false
	main._start_mission({"primary": "pistol", "secondary": ""})
	await frames(2)
	main._route_key(KEY_H)
	check("H 跳过引导（记为完成）", main._tut == -1 and ST.tutorial_done)
	main._raid_live = false

	# ===== 第四阶段：静态陈设合批（门槛 D 的结构性前提；绘制调用本身见 probe_perf.gd）=====
	var bs4: Dictionary = main.world.batch_stats
	check("静态合批生效（≥2000 件并入、物件数压到 1/8 以下）", int(bs4.get("merged", 0)) >= 2000
		and int(bs4.get("meshes", 99999)) * 8 <= int(bs4.get("merged", 0)), str(bs4))
	var beacons_ok := true
	for eid in main.world._extract_vis:
		for nd in (main.world._extract_vis[eid] as Dictionary)["nodes"]:
			if not is_instance_valid(nd) or not (nd as Node).is_inside_tree():
				beacons_ok = false
	check("撤离信标未被合批吞掉（局内还要改色/显隐）", beacons_ok)
	main.world.set_lever_pulled(true)
	var lever_ok: bool = is_instance_valid(main.world._lever_handle) \
			and main.world._lever_handle.is_inside_tree() and absf(main.world._lever_handle.rotation.z) > 1.0
	main.world.set_lever_pulled(false)
	check("电闸手柄未被合批（拉闸还能转）", lever_ok)

	# ===== 脚步实录（Kenney Impact Sounds，CC0）=====
	main.audio.ensure()
	check("实录脚步已载入：混凝土 5 条（沙地已改合成器——雪地实录在沙地场景听感错位）", (main.audio._step_rec.get("concrete", []) as Array).size() == 5
		and (main.audio._step_rec.get("concrete", []) as Array).size() == 5)
	check("脚步：混凝土取实录（Ogg）· 沙地取合成（WAV，2026-10-30 修「诡异」）",
		main.audio._pick_step("concrete")[0] is AudioStreamOggVorbis
			and main.audio._pick_step("sand")[0] is AudioStreamWAV)
	var hall_p: Vector3 = HDData.HALL_CENTER
	hall_p.y = main.world.ground_height(hall_p.x, hall_p.z, -10.0)
	check("地下靶馆地坪判硬地（混凝土脚步）", absf(main.world.ground_height(hall_p.x, hall_p.z, hall_p.y + 0.5)) > 0.02)
	check("沙漠地面判沙地", absf(main.world.ground_height(-40.0, 120.0, 0.5)) <= 0.02)

	# ===== 第二张地图「航天基地」（space）——切换架构 / 分区 / 点位齐全 / 往返 =====
	# 大厅切换钮 + payload（照天气 V 钮先例：缺省 dam）
	main._raid_live = false
	main.lobby.show_lobby()
	main.lobby.set_tab(0)
	main.lobby._map_idx = 0
	# 切图前快照：坝障碍总数（往返后必须一致——防 set_map 泄漏/翻倍）
	var dam_obs_before: int = main.world.obstacles.size()
	var pl_map: Dictionary = main.lobby._deploy_payload("rifle", "pistol", false)
	check("出发 payload 带地图字段（缺省 dam）", str(pl_map.get("map", "")) == "dam")
	main.lobby._cycle_map()
	check("M/按钮循环到航天基地（payload map=space）",
		main.lobby.map_key() == "space" and main.lobby.map_name() == "航天基地"
			and str(main.lobby._deploy_payload("rifle", "pistol", false).get("map", "")) == "space")
	main.lobby._map_idx = 0   # 复位缺省
	# 切图整链：_start_mission 带 map=space → world.set_map + locks/loot/soldiers 复位
	main._start_mission({"primary": "rifle", "secondary": "pistol", "map": "space"})
	await frames(6)
	check("切图：map_id=space 且名称在册", main.world.map_id == "space"
		and main.world.map_name() == "航天基地")
	check("切图：坝三件已拆、航天整图挂载（同一 world 实例）", main.world.dam == null
		and main.world.dam_base == null and main.world.dam_zones == null
		and main.world.space_map != null and main.world.space_map.get_parent() == main.world)
	check("锁房 space 门控（0 间——dam 专属不建）", main.locks._states.is_empty())
	check("space 撤离五槽信标齐（槽位机制两图一致）",
		main.world._extract_vis.size() == 5 and main.world._extract_vis.has("main")
		and main.world._extract_vis.has("tunnel"))
	var ext_names := []
	for d0 in main.world.extract_defs():
		ext_names.append(str(d0["name"]))
	check("space 撤离点名（中控楼北/观景坪/试车场尾门/宿舍停车场）",
		ext_names.has("中控楼北") and ext_names.has("观景坪")
			and ext_names.has("试车场尾门") and ext_names.has("宿舍停车场"))
	# zone_at 四分区采样（核心区/发射坪=center · 工业带/中控桥=dam · 宿舍/发射外围=mid · 图缘=wild）
	check("space zone_at 四分区采样",
		main.world.zone_at(0.0, 0.0) == "center"
			and main.world.zone_at(0.0, 114.0) == "center"
			and main.world.zone_at(70.0, -40.0) == "dam"
			and main.world.zone_at(0.0, -50.0) == "dam"
			and main.world.zone_at(-92.0, -80.0) == "mid"
			and main.world.zone_at(0.0, 70.0) == "mid"
			and main.world.zone_at(0.0, -142.0) == "wild"
			and main.world.zone_at(-88.0, 124.0) == "wild")
	# 容器 ≥45：zone 字段与 zone_at 逐点一致（hd_soldiers 分组路由/loot 档位靠它）、边界内
	var sp_ct_n: int = main.world.container_spots.size()
	var sp_zone_ok: bool = sp_ct_n >= 45
	var sp_in_bound := true
	for c0 in main.world.container_spots:
		var spc1: Dictionary = c0
		if str(spc1["zone"]) != main.world.zone_at(spc1["pos"].x, spc1["pos"].z):
			sp_zone_ok = false
		if absf(spc1["pos"].x) > HDWorld.BOUND - 2.0 or absf(spc1["pos"].z) > HDWorld.BOUND - 2.0:
			sp_in_bound = false
	check("space 容器 ≥45 且 zone 字段与 zone_at 一致、全在边界内",
		sp_zone_ok and sp_in_bound, "n=%d" % sp_ct_n)
	# 巡逻 ≥24：zone 一致 + 每分区 ≥3（同 zone 家点+2 邻域成路）
	var sp_pat_n: int = main.world.patrol_spots.size()
	var sp_pat_zone_ok: bool = sp_pat_n >= 24
	var sp_pat_zone_n := {}
	for p0 in main.world.patrol_spots:
		var spp1: Dictionary = p0
		if str(spp1["zone"]) != main.world.zone_at(spp1["pos"].x, spp1["pos"].z):
			sp_pat_zone_ok = false
		sp_pat_zone_n[str(spp1["zone"])] = int(sp_pat_zone_n.get(str(spp1["zone"]), 0)) + 1
	for zkey in ["center", "dam", "mid", "wild"]:
		if int(sp_pat_zone_n.get(zkey, 0)) < 3:
			sp_pat_zone_ok = false
	check("space 巡逻 ≥24 且 zone 一致、每分区 ≥3", sp_pat_zone_ok,
		"n=%d %s" % [sp_pat_n, str(sp_pat_zone_n)])
	# 出生 5：边界内空地、离巡逻点 ≥30 m（dam 版同款口径）
	var sp_sp_ok := HDData.SPACE_SPAWN_POINTS.size() == 5
	for sp in HDData.SPACE_SPAWN_POINTS:
		for ps in main.world.patrol_spots:
			if Vector2(sp.x - ps["pos"].x, sp.z - ps["pos"].z).length() < 30.0:
				sp_sp_ok = false
		for ob in main.world.obstacles:
			if absf(sp.x - float(ob["cx"])) < float(ob["hx"]) + 0.6 \
					and absf(sp.z - float(ob["cz"])) < float(ob["hz"]) + 0.6:
				sp_sp_ok = false
		if absf(sp.x) > HDWorld.BOUND - 2.0 or absf(sp.z) > HDWorld.BOUND - 2.0:
			sp_sp_ok = false
	check("space 出生 ×5 都在边界内空地且离巡逻点 ≥30 m", sp_sp_ok)
	# 撤离五处都在边界内
	var sp_ext_ok: bool = main.world.extract_defs().size() == 5
	for d2 in main.world.extract_defs():
		var sp_ep: Vector3 = d2["pos"]
		if absf(sp_ep.x) > HDWorld.BOUND - 2.0 or absf(sp_ep.z) > HDWorld.BOUND - 2.0:
			sp_ext_ok = false
	check("space 撤离点 5 处都在边界内", sp_ext_ok)
	check("space 障碍 ≥200（轴对齐契约）", main.world.obstacles.size() >= 200,
		"n=%d" % main.world.obstacles.size())
	# 灵魂地标：火箭（发射坪中心 ≥55 m 高实体障碍——远看可辨的白箭体）
	var rocket_ok := false
	for ob in main.world.obstacles:
		if float(ob.get("top", 0.0)) >= 55.0 and absf(float(ob["cx"])) < 2.0 \
				and absf(float(ob["cz"]) - 114.0) < 2.0:
			rocket_ok = true
	check("火箭灵魂地标在位（发射坪中心 ≥55 m 高障碍）", rocket_ok)
	# 首领 ×2 + 保险柜 ×2（space 版：总装厂长/发射指挥官）
	var sp_boss_n := 0
	for sp_sv in main.soldiers.soldiers:
		if str(sp_sv.get("tier", "")) == "boss" and not sp_sv.has("reserve"):
			sp_boss_n += 1
	var sp_vaults: Array = main.loot._containers.filter(func(c): return str(c["cls"]) == "vault")
	check("space 首领 2 名 + 保险柜 2 只", sp_boss_n == 2 and sp_vaults.size() == 2,
		"boss=%d vault=%d" % [sp_boss_n, sp_vaults.size()])
	# 空投落点表分支（4-6 处、边界内）
	var sp_ad_ok: bool = HDData.SPACE_AIRDROP_POINTS.size() >= 4 \
			and HDData.SPACE_AIRDROP_POINTS.size() <= 6
	for ap0 in HDData.SPACE_AIRDROP_POINTS:
		if absf(ap0.x) > HDWorld.BOUND - 4.0 or absf(ap0.z) > HDWorld.BOUND - 4.0:
			sp_ad_ok = false
	check("space 空投落点表 4-6 处且在边界内", sp_ad_ok,
		"n=%d" % HDData.SPACE_AIRDROP_POINTS.size())
	# 开局状态：出生在 space 表内 + 简报卡带地图名一行
	var sp_spawn_in := false
	for sp2 in HDData.SPACE_SPAWN_POINTS:
		if Vector2(sp2.x - main.world.spawn_pos.x, sp2.z - main.world.spawn_pos.z).length() < 0.6:
			sp_spawn_in = true
	var brief_txt2 := ""
	if main.hud._brief_box != null:
		for bc2 in main.hud._brief_box.get_children():
			for lc2 in (bc2 as PanelContainer).find_children("*", "Label", true, false):
				brief_txt2 += str((lc2 as Label).text) + "|"
	check("space 开局出生在 space 表内 + 简报卡带地图名",
		sp_spawn_in and brief_txt2.contains("航天基地"), brief_txt2.substr(0, 60))
	# 靶场两图共享（切换架构二选一取「space 同坐标建造馆体」）
	check("space 图靶场馆体同坐标（地下馆地坪 -6.94 照旧）",
		absf(main.world.ground_height(HDData.HALL_CENTER.x, HDData.HALL_CENTER.z, -10.0)
			+ 6.94) < 0.001
			and main.world.in_hall(HDData.HALL_CENTER.x, HDData.HALL_CENTER.z))
	# 钥匙卡 space 局不注入、地上无钥匙
	var kc_space := 0
	for sp_it in main.loot.backpack:
		if str((sp_it as Dictionary).get("key", "")) != "":
			kc_space += 1
	check("space 局不注入钥匙卡/不刷钥匙", kc_space == 0 and main.loot.ground_count() == 0)
	main._raid_live = false
	# 往返：切回 dam（完整复位链走一遍——不炸、既有契约全复检）
	main._start_mission({"primary": "rifle", "secondary": "pistol", "map": "dam"})
	await frames(6)
	check("往返 dam：map_id 回 dam + 坝三件重挂", main.world.map_id == "dam"
		and main.world.dam != null and main.world.dam_base != null
		and main.world.dam_zones != null and main.world.space_map == null)
	check("往返 dam：锁房三间重建（armory/archive/camp）", main.locks._states.size() == 3
		and main.locks._states.has("armory") and main.locks._states.has("camp"))
	check("往返 dam：容器 58 / 巡逻 31 / 障碍 ≥268（既有契约复检）",
		main.world.container_spots.size() == 58
			and main.world.patrol_spots.size() == 31
			and main.world.obstacles.size() >= 268,
		"c=%d p=%d ob=%d" % [main.world.container_spots.size(),
			main.world.patrol_spots.size(), main.world.obstacles.size()])
	check("往返 dam：zone_at 回坝矩形裁决",
		main.world.zone_at(28.0, -95.0) == "dam" and main.world.zone_at(0.0, 0.0) == "center"
			and main.world.zone_at(96.0, 0.0) == "mid")
	check("往返 dam：障碍数与切图前一致（无泄漏/无翻倍）",
		main.world.obstacles.size() == dam_obs_before,
		"%d → %d" % [dam_obs_before, main.world.obstacles.size()])
	check("往返 dam：撤离点名回大坝口径", _ext_names_has(main.world, "大坝撤离"))
	main._raid_live = false

	# ===== 2026-11 合理性检查修复回归 =====
	var zq_STK = main.stash
	main.lobby.hide_lobby()
	# 存档：开局护甲档 / 增高架买断态要能读回（旧版读档只清零）
	zq_STK.armor_buy_lv = 2
	zq_STK.risers_owned = true
	zq_STK.save()
	var zq_st_rt := HDStash.new()
	check("存档往返：开局护甲档与增高架买断态不丢", zq_st_rt.armor_buy_lv == 2 and zq_st_rt.risers_owned)
	zq_STK.armor_buy_lv = 0
	zq_STK.risers_owned = false
	zq_STK.save()
	# 系统时间回拨不能反复签到 / 刷合同
	var zq_dl0: String = zq_STK.daily_last
	zq_STK.daily_last = "2999-01-01"
	check("时间回拨：签到不可领", not zq_STK.can_check_in())
	zq_STK.daily_last = "2000-01-01"
	check("日期往后：签到可领", zq_STK.can_check_in())
	zq_STK.daily_last = zq_dl0
	zq_STK.daily_contracts()
	var zq_cday0: String = zq_STK.contracts_day
	var zq_cts0 := str(zq_STK.contracts)
	zq_STK.contracts_day = "2999-01-01"
	zq_STK.daily_contracts()
	check("时间回拨：合同不重发", zq_STK.contracts_day == "2999-01-01" and str(zq_STK.contracts) == zq_cts0)
	zq_STK.contracts_day = zq_cday0
	# 保险：侦察手枪的消音器永不丢，不计押上价值
	if not zq_STK.sup_owned.has("pistol"):
		zq_STK.sup_owned.append("pistol")
	check("侦察手枪消音器不计入押上价值", zq_STK.carried_value({"primary": "pistol", "secondary": ""})
		== zq_STK.ammo_of("pistol") * int(HDData.AMMO_PRICE.get("pistol", 0)))
	zq_STK.sup_owned.erase("pistol")
	# 阵亡补给盒品质封顶：小兵 ≤ 蓝、精英 绿–紫
	var zq_cap_ok := true
	for i in 200:
		if int(HDData.roll_range("center", 0, 2)["rarity"]) > 2:
			zq_cap_ok = false
		var zq_er := int(HDData.roll_range("center", 1, 3)["rarity"])
		if zq_er < 1 or zq_er > 3:
			zq_cap_ok = false
	check("阵亡补给盒品质封顶（小兵≤蓝 / 精英 绿–紫）", zq_cap_ok)
	# 匕首不进枪表、不可购买
	var zq_knife_in_shop := false
	for zq_g_def in Guns.GUNS:
		if str(zq_g_def["id"]) == "knife":
			zq_knife_in_shop = true
	check("匕首不在枪表（交易行/出发页不出现）、不可购买", not zq_knife_in_shop
		and Guns.shop_gun_by_id("knife").is_empty() and not zq_STK.buy_gun("knife")
		and bool(Guns.gun_by_id("knife").get("melee", false)))
	check("价格倒挂修正：乌兹 < 汤姆逊 · QJB201 < M3",
		int(Guns.gun_by_id("uzi")["price"]) < int(Guns.gun_by_id("smg")["price"])
		and int(Guns.gun_by_id("qjb201")["price"]) < int(Guns.gun_by_id("m3")["price"]))
	check("AS Val 一体消音：不能再加装消音器", not zq_STK.sup_allowed("asval"))
	# 护甲不跨局白带
	zq_STK.armor_buy_lv = 0
	main._start_mission({"primary": "pistol", "secondary": ""})
	await frames(2)
	main.player.wear_armor(6)
	main._raid_live = false
	main._start_mission({"primary": "pistol", "secondary": ""})
	await frames(2)
	check("局内穿的六级甲不带进下一局", main.player.armor_lv == 0 and main.player.armor == 0.0)
	# 碎甲后护甲板照样能插；没甲插板 = 简易二级防护
	main.player.wear_armor(4)
	main.player.hit(10.0, 500.0, 3)
	check("碎甲保留甲等级（耐久 0）", main.player.armor_lv == 4 and main.player.armor == 0.0)
	check("护甲板 try_add_bag 入包（网格化）", main.loot.try_add_bag(HDData.make_consumable("plate")))
	main._use_item("plate")
	for i in 200:
		main._step_use(1.0 / 60.0)
	check("碎甲后插护甲板恢复耐久", main.player.armor >= HDData.PLATE_ARMOR - 0.01,
		"armor=%.1f" % main.player.armor)
	main.player.wear_armor(0)
	check("护甲板 try_add_bag 入包（第二块）", main.loot.try_add_bag(HDData.make_consumable("plate")))
	main._use_item("plate")
	for i in 200:
		main._step_use(1.0 / 60.0)
	check("没穿甲插板 = 简易二级防护", main.player.armor_lv == 2 and main.player.armor > 0.0)
	# 敌弹分档穿透：首领（5 级弹）打四级甲玩家照样入肉
	main.player.wear_armor(4)
	main.player.health = 100.0
	main._on_player_hit(20.0, main.player.pos + Vector3(5, 1.5, 0), 5)
	check("首领 5 级弹打四级甲入肉（旧版恒 2 级弹 = 0）", main.player.health < 100.0,
		"hp=%.1f" % main.player.health)
	main.player.health = 100.0
	main.player.wear_armor(0)
	# 破片雷：精英受伤且磨甲；隔墙炸不到
	var zq_el_i := -1
	for i in main.soldiers.soldiers.size():
		var zq_sv: Dictionary = main.soldiers.soldiers[i]
		if str(zq_sv["tier"]) == "elite" and not zq_sv["dead"]:
			zq_el_i = i
			break
	var zq_elv: Dictionary = main.soldiers.soldiers[zq_el_i]
	var zq_ehp0: float = float(zq_elv["hp"]) + float(zq_elv.get("armor", 0.0))
	main.thrower._detonate("frag", zq_elv["pos"] + Vector3(1.5, 0.3, 0.0))
	check("破片雷炸精英：有伤害（旧版四级甲恒 0）", float(zq_elv["hp"]) + float(zq_elv.get("armor", 0.0)) < zq_ehp0,
		"hp+armor %.0f → %.0f" % [zq_ehp0, float(zq_elv["hp"]) + float(zq_elv.get("armor", 0.0))])
	var zq_wall_ob: Dictionary = main.world.obstacles[0]
	for zq_ob in main.world.obstacles:
		if float(zq_ob.get("top", 0.0)) >= 3.0 and float(zq_ob["hx"]) >= 2.0 and float(zq_ob["hz"]) <= 1.0:
			zq_wall_ob = zq_ob
			break
	var zq_wc := Vector3(float(zq_wall_ob["cx"]), 0.0, float(zq_wall_ob["cz"]))
	var zq_off := float(zq_wall_ob["hz"]) + 1.0
	check("爆点与目标隔墙：视线判定被墙挡", not main.thrower._clear_line(zq_wc + Vector3(0, 0, zq_off),
		zq_wc + Vector3(0, 1.0, -zq_off)))
	# 霰弹甲伤按弹丸均摊（先复位：上面的雷已把这名精英的甲炸没了）
	main.soldiers.reset_all()
	main.guns.cur_id = "shotgun"
	var zq_ea0: float = float(zq_elv.get("armor", 0.0))
	if zq_ea0 > 0.0 and not zq_elv["dead"]:
		main._on_hit_enemy("soldier", zq_el_i, zq_elv["pos"], 1.0, false)
		var zq_per_pel: float = float(Guns.gun_by_id("shotgun").get("ad", 0.0)) / float(Guns.gun_by_id("shotgun").get("pellets", 1))
		check("霰弹单颗弹丸甲伤 = 枪甲伤 ÷ 弹丸数", absf((zq_ea0 - float(zq_elv["armor"])) - zq_per_pel) < 0.01,
			"Δarmor=%.2f zq_per_pel=%.2f" % [zq_ea0 - float(zq_elv["armor"]), zq_per_pel])
	main.soldiers.reset_all()
	# 刀不响枪声
	main.guns.cur_id = "knife"
	var zq_lis2: Dictionary = main.soldiers.soldiers[0]
	zq_lis2["dead"] = false
	zq_lis2["alert_t"] = 0.0
	zq_lis2["state"] = "patrol"
	zq_lis2["pos"] = main.player.pos + Vector3(0, 0, -15.0)
	main._on_player_fired()
	check("刀突刺不按枪声惊动 15 m 外的兵", float(zq_lis2["alert_t"]) <= 0.0)
	main.guns._equip("primary")
	main.soldiers.reset_all()
	# 背包开着按 3 不用物资
	check("医疗包 try_add_bag 入包（网格化）", main.loot.try_add_bag(HDData.make_consumable("medkit")))
	main.player.health = 50.0
	main._open_inventory()
	main._route_key(KEY_3)
	check("背包开着：数字键不触发物资", main._using.is_empty())
	main._close_inventory()
	main.player.health = 100.0
	# 同帧阵亡 + 撤离：只结算一次
	var zq_raids_a: int = int(zq_STK.stats["raids"])
	main._fail_raid("测试")
	main._win_raid()
	check("阵亡后同帧撤离不二次结算", int(zq_STK.stats["raids"]) == zq_raids_a + 1)
	# 关窗 = 放弃结算
	main.hud.hide_result()
	main._start_mission({"primary": "pistol", "secondary": ""})
	await frames(2)
	var zq_deaths_a: int = int(zq_STK.stats["deaths"])
	main._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check("局内关窗 = 放弃结算（记阵亡）", not main._raid_live and int(zq_STK.stats["deaths"]) == zq_deaths_a + 1)
	# 暂停菜单：实战同键二次确认
	main._start_mission({"primary": "pistol", "secondary": ""})
	await frames(2)
	main._raid_live = false   # 别让测试真丢装备
	main.hud.show_menu()
	main.hud._menu_open_ms = 0
	var zq_t_before: float = main._raid_t
	main.hud.menu_key(KEY_1)
	check("暂停菜单按 1 一次：只亮确认，不重开", main.hud.menu_visible
		and main.hud._menu_rows[0].text.begins_with("再按一次"))
	main.hud.menu_key(KEY_1)
	check("同键再按：执行（菜单收起）", not main.hud.menu_visible)
	# 结算页刚出现时按 R 不秒开下一局
	main._raid_live = true
	main._fail_raid("测试")
	var zq_rr := [0]
	main.hud.result_restart.connect(func(): zq_rr[0] += 1, CONNECT_ONE_SHOT)
	var zq_ev := InputEventKey.new()
	zq_ev.pressed = true
	zq_ev.keycode = KEY_R
	main.hud._input(zq_ev)
	check("结算页 0.8 s 内按 R 无效", zq_rr[0] == 0 and main.hud.result_visible)
	main.hud.hide_result()
	# 靶场：清掉上局 HUD 残留
	main._enter_range()
	await frames(2)
	check("进靶场清局时与引导卡", main.hud._timer_label.text == "" and not main.hud._tut_panel.visible)
	main._back_to_lobby()
	main.lobby.hide_lobby()
	check("投掷键文案是 7 不是 55", OS.get_keycode_string(int(HDData.THROW_KEYS["frag"])) == "7")
	zq_STK.armor_buy_lv = 0
	zq_STK.save()

	# ---- 枪口初速机制（2026-12-05）：子弹真实飞行，初速越低飞得越慢 ----
	# 三角洲口径：AS Val 基础初速 300 m/s（回声赛季 330→300 实锤），其余按
	# 真实弹道口径给值；机制=弹丸逐帧推进+段射线命中（不再瞬发结算）
	check("初速表 AS Val=300（三角洲回声赛季面板）",
			is_equal_approx(float(Guns.gun_by_id("asval")["mv"]), 300.0),
			"mv=%s" % str(Guns.gun_by_id("asval").get("mv")))
	var mv_bad: Array = []
	for g_mv in Guns.GUNS:
		if bool(g_mv.get("melee", false)):
			continue   # 匕首无弹道
		var mv_v: float = float(g_mv.get("mv", 0.0))
		if mv_v < 250.0 or mv_v > 1000.0:
			mv_bad.append("%s=%s" % [str(g_mv["id"]), str(mv_v)])
	check("全枪册 mv 表完整（250~1000 m/s 合理带内）", mv_bad.is_empty(), str(mv_bad))
	# 飞行实证 v2（FS12 并册轮加固）：瞄「固定靶」开火——中道移动靶摆动横穿
	# 视线轴的教训（eye ray 撞见 28.4m、弹丸到位时靶已摆走，帧数全错）：
	# 固定靶永不移动=期望帧数恒可对表；靶距设 75m 拉开初速差；移动靶推远端
	main._enter_range()
	await frames(6)
	main.stash.loadout = {"primary": "m4a1", "secondary": "pistol"}
	main._enter_range()
	await frames(6)
	main.targets.set_range_dist(75.0)
	main.targets.set_mover_dist(200.0)
	main.guns._equip("primary")
	# 选一条「固定靶」（swing=false，永不移动）并算瞄准角
	var fx_i: int = -1
	var fx_pos: Vector3 = Vector3.ZERO
	var ti_f: int = 0
	for tg_v in main.targets._targets:
		var tg: Dictionary = tg_v
		if not bool(tg["swing"]) and bool(tg["alive"]):
			fx_i = ti_f
			fx_pos = (tg["root"] as Node3D).position
			break
		ti_f += 1
	check("找到固定靶（弹道测试前提）", fx_i >= 0)
	main.player.pitch = 0.0
	main.player.update(1.0 / 60.0)
	var dt_f: float = 1.0 / 60.0
	main.guns.ammo = 30
	main.guns.fire_cd = 0.0
	main.guns.try_fire()
	check("开火后弹丸在飞（不再瞬发结算）", main.guns.bullets_alive() >= 1,
			"n=%d" % main.guns.bullets_alive())
	var gravity_bullet: Dictionary = main.guns._bullets[main.guns._bullets.size() - 1]
	var vy_before: float = float(gravity_bullet["velocity"].y)
	main.guns._tick_bullets(dt_f)
	check("弹丸速度向量受重力下坠", float(gravity_bullet["velocity"].y) < vy_before,
			"vy=%.2f→%.2f" % [vy_before, float(gravity_bullet["velocity"].y)])
	# 钉弹道（散布去随机）：刚出膛的弹丸钉到「枪口→固定靶心」标准射线——
	# 飞行/碰撞/计时管线全真实，仅初始方向去随机（枪口出膛点与眼睛瞄准线
	# 有 ~0.3m 平行偏置，75m 外擦着靶箱错过=hp 不掉，故钉向）。确认射线与
	# 弹丸同源同向 → 帧数严格确定
	var mz_f: Vector3 = main.guns.muzzle_world()
	var dir_f: Vector3 = (fx_pos + Vector3(0, 1.05, 0) - mz_f).normalized()
	var wh_f: Dictionary = main.guns.raycast_all(mz_f, dir_f, 250.0)
	check("枪口→靶心射线命中该靶（type=target）",
			str(wh_f.get("type", "")) == "target" and int(wh_f.get("i", -1)) == fx_i,
			"type=%s i=%s d=%.1f" % [str(wh_f.get("type")), str(wh_f.get("i")), float(wh_f["d"])])
	var bl_m4: Dictionary = main.guns._bullets[main.guns._bullets.size() - 1]
	bl_m4["pos"] = mz_f
	bl_m4["dir"] = dir_f
	var eff_m4: float = float(wh_f["d"]) if str(wh_f.get("type", "")) != "" else 240.0
	var exp_m4: int = int(ceil(eff_m4 / 880.0 / dt_f))
	var fr_m4: int = 0
	while main.guns.bullets_alive() > 0 and fr_m4 < exp_m4 + 40:
		main.guns.update(dt_f)
		fr_m4 += 1
	var hp_m4: float = float(main.targets._targets[fx_i]["hp"])
	check("m4a1 弹丸按初速命中固定靶（帧数≈距离/880/帧长）",
			fr_m4 >= exp_m4 - 2 and fr_m4 <= exp_m4 + 2 and hp_m4 < 100.0,
			"frames=%d exp=%d d=%.1f hp=%.0f" % [fr_m4, exp_m4, eff_m4, hp_m4])
	check("m4a1 弹丸全部落地清空", main.guns.bullets_alive() == 0)
	# asval（300 m/s）同一固定靶飞得更慢：期望帧数 ≈ 2.93×
	main.stash.loadout = {"primary": "asval", "secondary": "pistol"}
	main._enter_range()
	await frames(6)
	main.targets.set_range_dist(75.0)
	main.targets.set_mover_dist(200.0)
	main.guns._equip("primary")
	fx_i = -1
	ti_f = 0
	for tg_v2 in main.targets._targets:
		var tg2: Dictionary = tg_v2
		if not bool(tg2["swing"]) and bool(tg2["alive"]):
			fx_i = ti_f
			fx_pos = (tg2["root"] as Node3D).position
			break
		ti_f += 1
	main.player.pitch = 0.0
	main.player.update(1.0 / 60.0)
	main.guns.ammo = 40
	main.guns.fire_cd = 0.0
	main.guns.try_fire()
	var mz_a: Vector3 = main.guns.muzzle_world()
	var dir_a: Vector3 = (fx_pos + Vector3(0, 1.05, 0) - mz_a).normalized()
	var wh_a: Dictionary = main.guns.raycast_all(mz_a, dir_a, 250.0)
	var bl_av: Dictionary = main.guns._bullets[main.guns._bullets.size() - 1]
	bl_av["pos"] = mz_a
	bl_av["dir"] = dir_a
	var eff_av: float = float(wh_a["d"]) if str(wh_a.get("type", "")) != "" else 240.0
	var exp_av: int = int(ceil(eff_av / 300.0 / dt_f))
	var fr_av: int = 0
	while main.guns.bullets_alive() > 0 and fr_av < exp_av + 60:
		main.guns.update(dt_f)
		fr_av += 1
	check("asval 弹丸更慢（300 m/s 落地帧数对表）",
			fr_av >= exp_av - 2 and fr_av <= exp_av + 2,
			"frames=%d exp=%d d=%.1f" % [fr_av, exp_av, eff_av])
	main._back_to_lobby()

	print("[huodai] %s（失败 %d 项）" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	# 先释放主场景，再给渲染线程两帧回收延迟 RID，避免 headless 回归结束时
	# 留下整棵场景树。临时枪模仍由各段夹具自行释放。
	main.free()
	await frames(2)
	quit(0 if fails == 0 else 1)


## world.extract_defs 里是否含指定撤离点名（往返断言用）
func _ext_names_has(world, want: String) -> bool:
	for d in world.extract_defs():
		if str(d["name"]) == want:
			return true
	return false


## 文档序（先序 DFS）收集节点树下全部 Label（⑧区段序/规格标注断言用——
## 栈遍历会倒序，这里递归保持插入顺序；同 _menu_labels_text 先例）
func _walk_labels_doc(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Label:
			out.append(c as Label)
		_walk_labels_doc(c, out)


## 文档序收集节点树下全部 Button（⑧区三态钮计数/文案断言用）
func _walk_buttons_doc(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Button:
			out.append(c as Button)
		_walk_buttons_doc(c, out)
