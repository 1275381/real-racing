class_name HDStash
extends RefCounted
## 烽火地带 —— 经济/仓库/持久化（移植 js/fps/stash.js）
## 存档：HDData.SAVE_PATH（user://huodai_save.json，JSON + FileAccess）。
## 容错约定：文件缺失/损坏/版本不符/字段缺失 → 回默认档绝不崩；
## GDScript 无 try/catch，"try 容错" 以 FileAccess 判空 + 字段类型防御等价实现。
## 瞄具单持：同一瞄具同一时间只装一把枪，equip_scope 写入前自动从他枪卸下；
## "iron"/"" 一律视为机瞄（可多枪并存，不参与单持）。
## 契约无 set_loadout：出发页换装由大厅直接改 loadout 后 save() 并代发 changed。

signal changed

## 存档版本：3 = 2026-12-29 网格背包（新增 backpacks_owned/backpack_id/rigs_owned/
## rig_id 四键；仓库 items 逐件补占格 w/h——查 LOOT_SIZES，表外名回 1×1；x/y 是
## 容器本地摆放坐标不入库）。v2 = 2026-10 经济重定价（战利品 ÷10）。
## 迁移链：v1→v2（现金与仓库物价值 ÷10，已买的枪/瞄具/弹药/配件原样保留）
## → v2→v3（四键取默认 bp0/rg0——旧背包=线性 12 件，白包 4×3=12 格逐件 1×1
## 顺序摆放容量严格等价，无损）。其余版本不符仍回默认档
const SAVE_VERSION := 3

## 默认拥有集：恰旧五枪（新枪默认不拥有、只走现金购买）。
## GUNS 扩充后绝不能再「遍历 GUNS 全送」——那是经济白送事故点
const DEFAULT_GUNS := ["pistol", "smg", "rifle", "shotgun", "sniper"]

var cash: int = 0
var items: Array = []                 # [{uid,name,icon,rarity,value}]
var guns_owned: Array = []            # 枪械 id 列表（默认五枪全有）
var scopes_owned: Array = []          # 已购瞄具 id 列表
var scope_fit: Dictionary = {}        # gun_id -> scope_id 或 "iron"
var grips_owned: Array = []           # 已购握把/护木 id 列表（GRIPS 表，2026-10 M14 首接入）
var grip_fit: Dictionary = {}         # gun_id -> grip_id 或 "none"
var rear_grips_owned: Array = []      # 已购后握把 id 列表（REAR_GRIPS 表，2026-10-29 幻影后握把）
var rear_grip_fit: Dictionary = {}    # gun_id -> rear_grip_id 或 "none"（per-gun，照 grip_fit 先例）
var skins_owned: Array = []           # 已拥有皮肤 id/变体 id 列表（2026-11-08 MK4 极光魅影首接入）
var skin_fit: Dictionary = {}         # gun_id -> 皮肤系列 id / 变体 id / "none"
var skin_var: Dictionary = {}         # 变体 id -> {name, base, paint(html 字符串)}——抽奖随机配色，每抽唯一
var _skin_seq: int = 0                # 变体序号（名称「极光魅影 · 07」+ id 防撞，存档持久化）
var ammo_inv: Dictionary = {}         # gun_id -> 极致备弹剩余发数（缺键 = 未进弹药经济，首读送礼）
var loadout: Dictionary = {"primary": "rifle", "secondary": "pistol"}
var stats: Dictionary = {"raids": 0, "extracts": 0, "deaths": 0, "kills": 0, "time_total": 0, "contracts": 0}
var daily_last: String = ""          # 最近一次签到的日期键（YYYY-MM-DD）
var secure_slots: int = HDData.SECURE_BASE   # 安全箱格数（2 起，现金扩到 4；阵亡保留其中物品）
var durability: Dictionary = {}       # gun_id -> 耐久 0..100（缺键 = 全新 100）
var sup_owned: Array = []             # 已买消音器的枪 id（消音器按枪买，随枪丢）
var sup_off: Array = []               # 已买但拆下的枪 id（拆装免费）
var tutorial_done := false            # 首局引导已完成/跳过（老档有出击记录视为已完成）
## 合同系统（2026-10 阶段 A）：contracts_day = 发放日期键（YYYY-MM-DD，隔日重发）；
## contracts = [{id, prog, done, paid}]，def 查 HDData.CONTRACT_POOL
var contracts_day: String = ""
var contracts: Array = []
## 弹种（2026-11-01 改 1~6 级弹）：ammo_kind = gun_id → 当前弹种 id（缺省 lv1）；
## ammo_kinds_owned = gun_id → 已购弹种 id 数组（lv1 恒有；老档 standard/power/ap/incendiary id 作废归 lv1）
var ammo_kind: Dictionary = {}
var ammo_kinds_owned: Dictionary = {}
## 投掷物库存（阶段 D）：kind → 件数（买了常驻、局内消耗、阵亡不丢）
var throwables: Dictionary = {"frag": 0, "smoke": 0, "flash": 0}
## 钥匙卡库存（2026-10-24 用户定案「钥匙卡需要购买」）：lock_id → 件数；
## 开局自动注入背包（带入即风险——阵亡丢失，与局内拾取的钥匙同通道）
var keycards: Dictionary = {}
## 医疗物资库存（2026-12-20 用户「为什么不能在交易行买血包/止痛」）：
## kind → 件数；开局自动注入背包（带入即风险——钥匙卡同通道）
var consumables: Dictionary = {}
## 制式券库存（2026-12-31 用户「制式套从合同中获取」照三角洲制式装备券）：
## kit id → 张数；合同结算按难度发放，出发花一张换一套预组装备
var vouchers: Dictionary = {"recruit": 0, "standard": 0, "elite": 0, "special": 0}
## 出发页制式套选择（"" = 自备；选择持久，券耗尽时出发自动回落自备）
var kit_sel: String = ""
## 镜体增高架（2026-10-28）：gun_id → true（每枪开关；₵1200 一次买断通用），
## 装上后该枪红点/全息抬高 RISER_H（hd_guns._scope_visual riser 参数）
var riser_fit: Dictionary = {}
## 起始护甲等级（2026-10-29 护甲机制：③区购买 1-3 级，开局自动穿上；
## 4-6 级只从局内出——精英/首领掉落与容器额外物资）
var armor_buy_lv := 0
var risers_owned := false             # 增高架买断态（通用件）
## 背包/胸挂装备态（2026-12-29 网格化）：owned=买断集（阵亡不丢本体，
## 照 risers_owned 先例，只丢内容物）；id=当前装配档（开局经 loot.set_loadout
## 注入局内容器形状）。bp0/rg0 初始自带恒在 owned 里，不可能锁死无包状态
var backpacks_owned: Array = [HDData.DEFAULT_BACKPACK]
var backpack_id: String = HDData.DEFAULT_BACKPACK
var rigs_owned: Array = [HDData.DEFAULT_RIG]
var rig_id: String = HDData.DEFAULT_RIG


func _init() -> void:
	_load()


## 写 JSON 回盘（打开失败即静默放弃，不崩）
func save() -> void:
	var f := FileAccess.open(HDData.SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(_serialize()))
	f.close()


func _serialize() -> Dictionary:
	return {
		"v": SAVE_VERSION,
		"cash": cash,
		"items": items,
		"guns_owned": guns_owned,
		"scopes_owned": scopes_owned,
		"scope_fit": scope_fit,
		"grips_owned": grips_owned,
		"grip_fit": grip_fit,
		"rear_grips_owned": rear_grips_owned,
		"rear_grip_fit": rear_grip_fit,
		"skins_owned": skins_owned,
		"skin_fit": skin_fit,
		"skin_var": skin_var,
		"skin_seq": _skin_seq,
		"m14_mods": m14_mods,
		"ammo_inv": ammo_inv,
		"loadout": loadout,
		"stats": stats,
		"daily_last": daily_last,
		"contracts_day": contracts_day,
		"contracts": contracts,
		"ammo_kind": ammo_kind,
		"ammo_kinds_owned": ammo_kinds_owned,
		"throwables": throwables,
		"keycards": keycards,
		"consumables": consumables,
		"vouchers": vouchers,
		"kit_sel": kit_sel,
		"riser_fit": riser_fit,
		"armor_buy_lv": armor_buy_lv,
		"risers_owned": risers_owned,
		"backpacks_owned": backpacks_owned,
		"backpack_id": backpack_id,
		"rigs_owned": rigs_owned,
		"rig_id": rig_id,
		"secure_slots": secure_slots,
		"durability": durability,
		"sup_owned": sup_owned,
		"sup_off": sup_off,
		"tutorial_done": tutorial_done,
	}


## 读档：先铺默认档，再逐字段防御式覆盖
func _load() -> void:
	_apply_defaults()
	if not FileAccess.file_exists(HDData.SAVE_PATH):
		return
	var f := FileAccess.open(HDData.SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return                       # 损坏 → 保持默认档
	var d: Dictionary = parsed
	var ver := _to_i(d.get("v", 0))
	if ver != SAVE_VERSION and ver != 1 and ver != 2:
		wipe()                       # 版本不符 → 重置
		return
	# v1 → v2 迁移（经济重定价）：现金与仓库物品价值 ÷10，其余字段照常读
	var div := 10 if ver == 1 else 1
	cash = maxi(0, int(round(float(_to_i(d.get("cash", 0))) / float(div))))

	# 仓库变卖物（uid 去重 + 逐字段归一化）
	items = []
	var raw_items: Variant = d.get("items", null)
	if typeof(raw_items) == TYPE_ARRAY:
		for it in raw_items:
			if typeof(it) != TYPE_DICTIONARY:
				continue
			var norm := _norm_item(it)
			if str(norm["uid"]) == "" or _find_uid(str(norm["uid"])) >= 0:
				continue
			if div > 1:
				norm["value"] = maxi(1, int(round(float(norm["value"]) / float(div))))
			items.append(norm)

	# 枪械拥有（无效 id 过滤；清空回默认五枪——不再回退 GUNS 全集）
	var valid_guns: Array = []
	for g in Guns.GUNS:
		valid_guns.append(str(g["id"]))
	var owned: Array = []
	var raw_owned: Variant = d.get("guns_owned", null)
	if typeof(raw_owned) == TYPE_ARRAY:
		for id in raw_owned:
			var gid := str(id)
			if valid_guns.has(gid) and not owned.has(gid):
				owned.append(gid)
	guns_owned = owned if not owned.is_empty() else DEFAULT_GUNS.duplicate()
	if not guns_owned.has(HDData.PERMANENT_GUN):
		guns_owned.insert(0, HDData.PERMANENT_GUN)   # 侦察手枪永久拥有

	# 极致备弹库存（老档缺字段 → 空表：各枪首读按「首次礼物」规则送满额，见 ammo_of）
	ammo_inv = {}
	var raw_ammo: Variant = d.get("ammo_inv", null)
	if typeof(raw_ammo) == TYPE_DICTIONARY:
		for akey in raw_ammo.keys():
			var agid := str(akey)
			if valid_guns.has(agid):
				ammo_inv[agid] = maxi(0, _to_i(raw_ammo[akey]))

	# 瞄具拥有 / 装配（"iron"/"" 归一化为 "iron"，未知 id 丢弃）
	var valid_scopes: Array = []
	for sc in Guns.SCOPES:
		valid_scopes.append(str(sc["id"]))
	scopes_owned = []
	var raw_so: Variant = d.get("scopes_owned", null)
	if typeof(raw_so) == TYPE_ARRAY:
		for id in raw_so:
			var sid := str(id)
			if valid_scopes.has(sid) and not scopes_owned.has(sid):
				scopes_owned.append(sid)
	scope_fit = {}
	var raw_sf: Variant = d.get("scope_fit", null)
	if typeof(raw_sf) == TYPE_DICTIONARY:
		for key in raw_sf.keys():
			var gid2 := str(key)
			var sid2 := str(raw_sf[key])
			if not valid_guns.has(gid2):
				continue
			if sid2 == "" or sid2 == "iron":
				scope_fit[gid2] = "iron"
			elif valid_scopes.has(sid2):
				scope_fit[gid2] = sid2

	# 握把/护木拥有与装配（2026-10 M14 首接入；"none"/"" 归一化，未知 id 丢弃）
	var valid_grips: Array = []
	for gr in Guns.GRIPS:
		valid_grips.append(str(gr["id"]))
	grips_owned = ["none"]
	var raw_go: Variant = d.get("grips_owned", null)
	if typeof(raw_go) == TYPE_ARRAY:
		for id in raw_go:
			var gid3 := str(id)
			if valid_grips.has(gid3) and not grips_owned.has(gid3):
				grips_owned.append(gid3)
	grip_fit = {}
	var raw_gf: Variant = d.get("grip_fit", null)
	if typeof(raw_gf) == TYPE_DICTIONARY:
		for key in raw_gf.keys():
			var gk := str(key)
			var gval := str(raw_gf[key])
			if not valid_guns.has(gk):
				continue
			if gval == "" or gval == "none" or not valid_grips.has(gval):
				grip_fit[gk] = "none"
			else:
				grip_fit[gk] = gval

	# 后握把拥有与装配（2026-10-29 幻影后握把；老档无字段 = 空表，兼容）——
	# 归一化口径照握把："none"/"" 归一化、未知 id 丢弃
	var valid_rears: Array = []
	for rg in Guns.REAR_GRIPS:
		valid_rears.append(str(rg["id"]))
	rear_grips_owned = ["none"]
	var raw_rgo: Variant = d.get("rear_grips_owned", null)
	if typeof(raw_rgo) == TYPE_ARRAY:
		for id in raw_rgo:
			var rgid := str(id)
			if valid_rears.has(rgid) and not rear_grips_owned.has(rgid):
				rear_grips_owned.append(rgid)
	rear_grip_fit = {}
	var raw_rgf: Variant = d.get("rear_grip_fit", null)
	if typeof(raw_rgf) == TYPE_DICTIONARY:
		for key in raw_rgf.keys():
			var rk := str(key)
			var rval := str(raw_rgf[key])
			if not valid_guns.has(rk):
				continue
			if rval == "" or rval == "none" or not valid_rears.has(rval):
				rear_grip_fit[rk] = "none"
			else:
				rear_grip_fit[rk] = rval

	# 专属配件（合法 id 过滤——2026-10-29 校验扩到四张专属配件表：存储共用
	# m14_mods 数组（id 全局唯一），此前只滤 M14_MODS 会把已购 MK4/SR25
	# 配件在读档时静默清掉——同链存储的读档口径与 buy_m14_mod 对齐）。
	# 2026-12-21 ASH-12 旋风导气（第五张表）：表清单改为遍历 Guns.GUN_MODS
	# （枪→专属表映射的单一出处）——以后加专属表只动 guns.gd，这里不会再漏；
	# 漏改的后果 = 存档里写了配件、重启读回即丢
	m14_mods = []
	var mod_ok := {}
	for tbl in Guns.GUN_MODS.values():
		for mk in (tbl as Dictionary).keys():
			mod_ok[str(mk)] = true
	var raw_m14: Variant = d.get("m14_mods", null)
	if typeof(raw_m14) == TYPE_ARRAY:
		for id in raw_m14:
			var mid := str(id)
			if mod_ok.has(mid) and not m14_mods.has(mid):
				m14_mods.append(mid)

	# 出发配置（主副不可同枪；副武器可空——阵亡丢枪后只剩一把时）
	var lo := _to_dict(d.get("loadout", null))
	var p := str(lo.get("primary", "rifle"))
	var s := str(lo.get("secondary", "pistol"))
	if not valid_guns.has(p):
		p = "rifle"
	if s != "" and not valid_guns.has(s):
		s = "pistol"
	if p == s:
		s = "pistol" if p != "pistol" else "rifle"
	loadout = {"primary": p, "secondary": s}
	repair_loadout()
	secure_slots = clampi(_to_i(d.get("secure_slots", HDData.SECURE_BASE)),
			HDData.SECURE_BASE, HDData.SECURE_MAX)

	# 背包/胸挂装备四键（v3 新增；老档/字段缺失取默认——v2→v3 迁移即此步）。
	# id 池外回默认；owned 去重 + 保底含默认件（老玩家不可能锁死无包状态）
	backpacks_owned = _load_owned_ids(d.get("backpacks_owned", null),
			HDData.BACKPACKS, HDData.DEFAULT_BACKPACK)
	var bp_cur := str(d.get("backpack_id", HDData.DEFAULT_BACKPACK))
	backpack_id = bp_cur if backpacks_owned.has(bp_cur) \
			else HDData.DEFAULT_BACKPACK
	rigs_owned = _load_owned_ids(d.get("rigs_owned", null),
			HDData.RIGS, HDData.DEFAULT_RIG)
	var rg_cur := str(d.get("rig_id", HDData.DEFAULT_RIG))
	rig_id = rg_cur if rigs_owned.has(rg_cur) else HDData.DEFAULT_RIG

	# 战绩
	var st := _to_dict(d.get("stats", null))
	stats = {
		"raids": maxi(0, _to_i(st.get("raids", 0))),
		"extracts": maxi(0, _to_i(st.get("extracts", 0))),
		"deaths": maxi(0, _to_i(st.get("deaths", 0))),
		"kills": maxi(0, _to_i(st.get("kills", 0))),
		"time_total": maxi(0, _to_i(st.get("time_total", 0))),   # 累计局时（秒）：平均局时 = ÷ raids
		"contracts": maxi(0, _to_i(st.get("contracts", 0))),   # 合同完成数（2026-10 阶段 A）
	}
	daily_last = _to_s(d.get("daily_last", ""))

	# 合同系统（2026-10 阶段 A）：老档无字段 = 空表（首次读取时按今日种子补发）
	contracts_day = _to_s(d.get("contracts_day", ""))
	contracts = []
	var raw_ct: Variant = d.get("contracts", null)
	if typeof(raw_ct) == TYPE_ARRAY:
		var pool_ids := {}
		for pd in HDData.CONTRACT_POOL:
			pool_ids[str(pd["id"])] = pd
		for ct in raw_ct:
			if typeof(ct) != TYPE_DICTIONARY:
				continue
			var cid := _to_s(ct.get("id", ""))
			if not pool_ids.has(cid):
				continue   # 池改版后旧 id 失效 → 丢弃（次日重发）
			var defc: Dictionary = pool_ids[cid]
			contracts.append({
				"id": cid,
				"prog": clampi(_to_i(ct.get("prog", 0)), 0, _to_i(defc["n"])),
				"done": bool(ct.get("done", false)),
				"paid": bool(ct.get("paid", false)),
			})
	# 弹种 + 投掷物：老档无字段 = 缺省（lv1 / 三件 0）；老弹种 id 不在表内自动过滤
	var kind_ids := {}
	for ad in Guns.AMMO:
		kind_ids[str(ad["id"])] = true
	var raw_kinds := _to_dict(d.get("ammo_kinds_owned", null))
	for gk in raw_kinds.keys():
		var owned0: Array = []
		for k0 in (raw_kinds[gk] as Array):
			var k := str(k0)
			if kind_ids.has(k) and not owned0.has(k):
				owned0.append(k)
		if not owned0.has("lv1"):
			owned0.push_front("lv1")
		ammo_kinds_owned[str(gk)] = owned0
	var raw_kind := _to_dict(d.get("ammo_kind", null))
	for gk2 in raw_kind.keys():
		var kk := str(raw_kind[gk2])
		var owned_l: Array = ammo_kinds_owned.get(str(gk2), ["lv1"])
		var kk_only := str(Guns.ammo_by_id(kk).get("only", ""))
		if kk == "lv1" or (owned_l.has(kk) and (kk_only == "" or kk_only == str(gk2))):
			ammo_kind[str(gk2)] = kk
	# 皮肤（2026-11-08）：老档无字段 = 缺省（空）；id 校验在表 + 绑枪匹配。
	# 抽奖变体 id（2026-11-19 起 skins_owned 混存）同批接受——只认表内 id
	# 会在重启时把全部变体从拥有集里静默清掉（skin_var 留着但 owns_skin
	# 恒 false → 变体不可装配不可循环，钻石变体同中招）；先清再建（防御
	# 口径同其他字段，杜绝内存残留混入）
	var valid_skins := {}
	for sk in Guns.GUN_SKINS:
		valid_skins[str(sk["id"])] = str(sk["gun"])
	var svar_ids := {}
	var raw_svar0: Variant = d.get("skin_var", null)
	if typeof(raw_svar0) == TYPE_DICTIONARY:
		for vk0 in raw_svar0.keys():
			svar_ids[str(vk0)] = true
	skins_owned = []
	var raw_skin_o: Variant = d.get("skins_owned", null)
	if typeof(raw_skin_o) == TYPE_ARRAY:
		for s0 in raw_skin_o:
			var sid := str(s0)
			if (valid_skins.has(sid) or svar_ids.has(sid)) \
					and not skins_owned.has(sid):
				skins_owned.append(sid)
	skin_fit = {}
	# 抽奖变体库（2026-11-19 极光魅影随机流光配色）+ 变体序号——先于 skin_fit
	# 读取（fit 的变体 id 校验依赖 skin_var）
	var raw_svar: Variant = d.get("skin_var", null)
	if typeof(raw_svar) == TYPE_DICTIONARY:
		for vk in raw_svar.keys():
			var vid := str(vk)
			var vd: Variant = raw_svar[vid]
			if typeof(vd) == TYPE_DICTIONARY and skin_var_key_ok(vid, vd):
				skin_var[vid] = vd
	_skin_seq = maxi(_to_i(d.get("skin_seq", 0)), skin_var.size())
	var raw_skin_f: Variant = d.get("skin_fit", null)
	if typeof(raw_skin_f) == TYPE_DICTIONARY:
		for fk in raw_skin_f.keys():
			var fv := str(raw_skin_f[fk])
			if not valid_guns.has(fk):
				continue
			if fv == "" or fv == "none":
				skin_fit[fk] = "none"
			elif valid_skins.has(fv) and valid_skins[fv] == fk \
					and skins_owned.has(fv):
				skin_fit[fk] = fv
			elif skin_var.has(fv):
				# 抽奖变体：base=系列 id，查系列的 gun 归属（base≠枪 id——
				# 2026-11-19 存档往返 fit=none 的根因）
				var sks := Guns.skin_by_id(str(skin_var[fv].get("base", "")))
				if not sks.is_empty() and str(sks.get("gun", "")) == fk:
					skin_fit[fk] = fv
	throwables = {"frag": 0, "smoke": 0, "flash": 0}
	keycards = {}
	consumables = {}
	vouchers = {"recruit": 0, "standard": 0, "elite": 0, "special": 0}
	kit_sel = ""
	riser_fit = {}
	armor_buy_lv = 0
	risers_owned = false
	var raw_th := _to_dict(d.get("throwables", null))
	for tk in ["frag", "smoke", "flash"]:
		throwables[tk] = clampi(_to_i(raw_th.get(tk, 0)), 0,
				_to_i(HDData.THROWABLES[tk]["max"]))
	# 钥匙卡库存（老档无字段 = 全 0；id 池外丢弃）
	var lock_ids := {}
	for ld in HDData.LOCKS:
		lock_ids[str(ld["id"])] = str(ld["key"])
	var raw_kc := _to_dict(d.get("keycards", null))
	for kid in raw_kc.keys():
		if lock_ids.has(str(kid)):
			keycards[str(kid)] = clampi(_to_i(raw_kc[kid]), 0, HDData.KEY_STOCK_MAX)
	# 医疗物资库存（老档无字段 = 全 0；kind 池外丢弃，上限同购买约束）
	var raw_cs := _to_dict(d.get("consumables", null))
	for ck in raw_cs.keys():
		if HDData.CONSUMABLE_BUY.has(str(ck)):
			consumables[str(ck)] = clampi(_to_i(raw_cs[ck]), 0, HDData.CONSUMABLE_STOCK_MAX)
	# 制式券库存（2026-12-31；老档无字段 = 全 0；档外 kind 丢弃）
	var raw_vk := _to_dict(d.get("vouchers", null))
	for vk in raw_vk.keys():
		if (vouchers as Dictionary).has(str(vk)):
			vouchers[str(vk)] = maxi(0, _to_i(raw_vk[vk]))
	kit_sel = ""
	var ks_req := str(d.get("kit_sel", ""))
	if not HDData.kit_by_id(ks_req).is_empty():
		kit_sel = ks_req
	# 镜体增高架（老档无字段 = 全空；真值归一化）
	riser_fit = {}
	# 开局护甲档 / 增高架买断态：旧版这里只清零不回读——每次重开游戏都把花钱买的
	# 开局护甲（₵600/1,000/1,600）和增高架（₵1,200）丢了
	armor_buy_lv = clampi(_to_i(d.get("armor_buy_lv", 0)), 0, 3)
	risers_owned = bool(d.get("risers_owned", false))
	var raw_riser := _to_dict(d.get("riser_fit", null))
	for rk in raw_riser.keys():
		if bool(raw_riser[rk]):
			riser_fit[str(rk)] = true

	# 第四阶段：耐久（0..100，缺键=全新）/ 消音器（按枪，随枪丢）/ 首局引导
	durability = {}
	var raw_dur := _to_dict(d.get("durability", null))
	for dk in raw_dur.keys():
		if valid_guns.has(str(dk)) and guns_owned.has(str(dk)):
			durability[str(dk)] = clampf(float(raw_dur[dk]), 0.0, 100.0)
	sup_owned = []
	sup_off = []
	for key2 in ["sup_owned", "sup_off"]:
		var raw_sup: Variant = d.get(key2, null)
		if typeof(raw_sup) != TYPE_ARRAY:
			continue
		for id in raw_sup:
			var sg := str(id)
			if valid_guns.has(sg) and guns_owned.has(sg) and not (get(key2) as Array).has(sg):
				(get(key2) as Array).append(sg)
	tutorial_done = bool(d.get("tutorial_done", false)) or int(stats["raids"]) > 0


## 默认资产：恰旧五枪全有 / 现金 0 / 仓库空 / rifle+pistol
func _apply_defaults() -> void:
	cash = 0
	items = []
	guns_owned = DEFAULT_GUNS.duplicate()
	scopes_owned = []
	scope_fit = {}
	grips_owned = ["none"]
	grip_fit = {}
	rear_grips_owned = ["none"]
	rear_grip_fit = {}
	ammo_inv = {}
	loadout = {"primary": "rifle", "secondary": "pistol"}
	stats = {"raids": 0, "extracts": 0, "deaths": 0, "kills": 0, "time_total": 0, "contracts": 0}
	daily_last = ""
	contracts_day = ""
	contracts = []
	ammo_kind = {}
	ammo_kinds_owned = {}
	throwables = {"frag": 0, "smoke": 0, "flash": 0}
	keycards = {}
	consumables = {}
	vouchers = {"recruit": 0, "standard": 0, "elite": 0, "special": 0}
	kit_sel = ""
	riser_fit = {}
	armor_buy_lv = 0
	risers_owned = false
	backpacks_owned = [HDData.DEFAULT_BACKPACK]
	backpack_id = HDData.DEFAULT_BACKPACK
	rigs_owned = [HDData.DEFAULT_RIG]
	rig_id = HDData.DEFAULT_RIG
	secure_slots = HDData.SECURE_BASE
	durability = {}
	sup_owned = []
	sup_off = []
	tutorial_done = false


## 今日（自然日）尚未签到 = 可领
func can_check_in() -> bool:
	# 只认「日期往后走」：把系统时间来回拨不能反复领（ISO 日期字符串可直接比大小）
	return Time.get_date_string_from_system() > daily_last


## 领取：可领则入账记日存盘返回金额；已领返回 0
func check_in() -> int:
	if not can_check_in():
		return 0
	daily_last = Time.get_date_string_from_system()
	cash += HDData.DAILY_REWARD
	save()
	changed.emit()
	return HDData.DAILY_REWARD


# ================= 投掷物 + 弹种（2026-10 阶段 D） =================

## 当前弹种（缺省标准弹）
func ammo_kind_of(gid: String) -> String:
	var inh := Guns.inherent_kind(gid)
	if inh != "lv1":
		return inh   # inherent 弹种枪（awm 只有七级蛋）：存档脏值 lv1-6 也不旁路
	return str(ammo_kind.get(gid, "lv1"))


## N 键循环弹种：下一档未购则现场购买（钱不够 false + 提示），已购则直接换装。
## 返回 [ok, 新弹种 id]；lv1 恒可切回
func cycle_ammo_kind(gid: String) -> Array:
	var order: Array = []
	var inh := Guns.inherent_kind(gid)
	for ad in Guns.AMMO:
		# 专属弹（only 字段）只出现在指定枪的循环里（双头弹=ASH-12）
		var only := str(ad.get("only", ""))
		if only != "" and only != gid:
			continue
		# inherent 弹种枪（awm 只有七级蛋，2026-12-29 用户定案）：循环里只出
		# 专属弹——lv1-6 通用弹不进 awm 的循环（不可换装）
		if inh != "lv1" and str(ad["id"]) != inh:
			continue
		order.append(str(ad["id"]))
	var cur_i := order.find(ammo_kind_of(gid))
	var nxt: String = order[(cur_i + 1) % order.size()]
	if nxt == inh or order.size() == 1:
		ammo_kind[gid] = inh
		save()
		return [true, inh]   # inherent 枪循环空转（只有一档弹）
	var owned: Array = ammo_kinds_owned.get(gid, [inh])
	if owned.has(nxt):
		ammo_kind[gid] = nxt
		save()
		return [true, nxt]
	var price := _to_i(Guns.ammo_by_id(nxt).get("price", 0))
	if cash < price:
		return [false, nxt]
	cash -= price
	owned.append(nxt)
	ammo_kinds_owned[gid] = owned
	ammo_kind[gid] = nxt
	save()
	changed.emit()
	return [true, nxt]


## 买投掷物一件（③区按钮）：满/没钱返回 false（提示由大厅发）
func buy_throwable(kind: String) -> bool:
	var def: Dictionary = HDData.THROWABLES.get(kind, {})
	if def.is_empty():
		return false
	var n := _to_i(throwables.get(kind, 0))
	if n >= _to_i(def["max"]):
		return false
	if cash < _to_i(def["price"]):
		return false
	cash -= _to_i(def["price"])
	throwables[kind] = n + 1
	save()
	changed.emit()
	return true


func throwables_of(kind: String) -> int:
	return _to_i(throwables.get(kind, 0))


## 局内投掷消耗一件（没了 false）
func consume_throwable(kind: String) -> bool:
	var n := _to_i(throwables.get(kind, 0))
	if n <= 0:
		return false
	throwables[kind] = n - 1
	save()
	return true


## 镜体增高架（2026-10-28）：一次买断（通用件 ₵1200）→ 每枪开关装卸
const RISER_PRICE := 1200

func buy_riser() -> bool:
	if risers_owned:
		return true
	if cash < RISER_PRICE:
		return false
	cash -= RISER_PRICE
	risers_owned = true
	save()
	changed.emit()
	return true


func owns_riser() -> bool:
	return risers_owned


## 购起始护甲（③区）：lv 1-3（4-6 级只局内出），买更高档自动替换低档；
## 同级重复购买拒（已拥有）
func buy_start_armor(lv: int) -> bool:
	if lv < 1 or lv > 3 or armor_buy_lv >= lv:
		return false
	var price: int = [0, 600, 1000, 1600][lv]
	if cash < price:
		return false
	cash -= price
	armor_buy_lv = lv
	save()
	changed.emit()
	return true


func riser_on(gun_id: String) -> bool:
	return bool(riser_fit.get(gun_id, false))


func toggle_riser(gun_id: String) -> bool:
	if not risers_owned:
		return false
	if riser_on(gun_id):
		riser_fit.erase(gun_id)
	else:
		riser_fit[gun_id] = true
	save()
	changed.emit()
	return riser_on(gun_id)


## 买一把钥匙卡（2026-10-24 用户定案）：上限 KEY_STOCK_MAX / 钱 insufficient 拒
func buy_keycard(lock_id: String) -> bool:
	var key_name := ""
	for ld in HDData.LOCKS:
		if str(ld["id"]) == lock_id:
			key_name = str(ld["key"])
	if key_name == "":
		return false
	var n := _to_i(keycards.get(lock_id, 0))
	if n >= HDData.KEY_STOCK_MAX or cash < HDData.KEY_PRICE:
		return false
	cash -= HDData.KEY_PRICE
	keycards[lock_id] = n + 1
	save()
	changed.emit()
	return true


func keycards_of(lock_id: String) -> int:
	return _to_i(keycards.get(lock_id, 0))


## 医疗物资（2026-12-20 用户「为什么不能在交易行买血包/止痛」）：购买/查询
func consumables_of(kind: String) -> int:
	return _to_i(consumables.get(kind, 0))


func buy_consumable(kind: String) -> bool:
	if not HDData.CONSUMABLE_BUY.has(kind):
		return false
	var n := _to_i(consumables.get(kind, 0))
	if n >= HDData.CONSUMABLE_STOCK_MAX or cash < int(HDData.CONSUMABLE_BUY[kind]):
		return false
	cash -= int(HDData.CONSUMABLE_BUY[kind])
	consumables[kind] = n + 1
	save()
	changed.emit()
	return true


# ================= 合同系统（2026-10 阶段 A） =================

## 合同定义查表（id → HDData.CONTRACT_POOL 条目；无则空字典）
func contract_def(id: String) -> Dictionary:
	for pd in HDData.CONTRACT_POOL:
		if str(pd["id"]) == id:
			return pd
	return {}


## 今日合同（3 张，按日期种子定死——同一天多次读取/重开游戏都是同一组）。
## 隔日重发：未完成进度作废（塔科夫合同惯例），已领奖金照留现金。
## 首次读取/隔日时滚动新合同并落盘；种子 = 日期字符串哈希的确定性 LCG。
func daily_contracts() -> Array:
	var today := Time.get_date_string_from_system()
	# 系统时间往回拨（today < contracts_day）不重发：防来回拨日期刷同一组合同奖金
	if (contracts_day == today or today < contracts_day) and not contracts.is_empty():
		return contracts
	var pool: Array = HDData.CONTRACT_POOL.duplicate()
	var seed := today.hash()
	contracts = []
	for k in HDData.CONTRACT_DAILY:
		seed = 1103515245 * seed + 12345   # 经典 LCG（确定性，重开游戏不变）
		var idx := absi(seed) % pool.size()
		var defc: Dictionary = pool[idx]
		contracts.append({"id": str(defc["id"]), "prog": 0, "done": false, "paid": false})
		pool.remove_at(idx)   # 不重复发同一张
	contracts_day = today
	save()
	changed.emit()
	return contracts


## 局内事件推进合同：kind = "kill" / "kill_boss" / "safe" / "zone"（zone 另传分区名），
## n = 本次增量。完成即锁 done（阵亡不清——撤离时统一结算），进度落盘。
## 返回本次刚完成的合同定义数组（main 可即时播报「合同完成」）
func contract_add(kind: String, zone: String, n: int) -> Array:
	daily_contracts()   # 惰性补发（老档首局）
	var finished: Array = []
	var dirty := false
	for ct in contracts:
		if bool(ct["done"]):
			continue
		var defc := contract_def(str(ct["id"]))
		if defc.is_empty() or str(defc["type"]) != kind:
			continue
		if kind == "zone" and str(defc.get("zone", "")) != zone:
			continue
		var goal: int = _to_i(defc["n"])
		ct["prog"] = mini(goal, _to_i(ct["prog"]) + n)
		dirty = true
		if _to_i(ct["prog"]) >= goal:
			ct["done"] = true
			finished.append(defc)
	if dirty:
		save()
	return finished


## 撤离结算：value 类按本局带出价值一次性判定，随后所有 done 未领的一并发奖金。
## 返回发放明细 [{title, reward, voucher}]（main 播报 + 结算行）；无发放返回空数组。
## 制式券（2026-12-31）：每张刚领奖的合同按难度发一张——easy→新兵 / med→标准 /
## hard→精锐；击杀首领合同→特种（特种券唯一来源）
func settle_contracts(extract_value: int) -> Array:
	daily_contracts()
	var dirty := false
	for ct in contracts:
		if bool(ct["done"]):
			continue
		var defc := contract_def(str(ct["id"]))
		if str(defc["type"]) == "value" and extract_value >= _to_i(defc["n"]):
			ct["done"] = true
			ct["prog"] = _to_i(defc["n"])
			dirty = true
	var paid: Array = []
	for ct in contracts:
		if bool(ct["done"]) and not bool(ct["paid"]):
			var defc := contract_def(str(ct["id"]))
			var reward: int = _to_i(defc["reward"])
			cash += reward
			ct["paid"] = true
			var vk := _voucher_kind_of(str(defc["type"]), str(defc.get("diff", "med")))
			vouchers[vk] = voucher_count(vk) + 1
			paid.append({"title": str(defc["title"]), "reward": reward,
				"voucher": vk, "voucher_name": str(HDData.kit_by_id(vk).get("name", vk))})
			dirty = true
	if not paid.is_empty():
		stats["contracts"] = maxi(0, _to_i(stats.get("contracts", 0))) + paid.size()
		dirty = true
	if dirty:
		save()
		changed.emit()
	return paid


## 合同难度 → 制式券档（击杀首领合同恒特种——特种券唯一来源）
func _voucher_kind_of(ctype: String, diff: String) -> String:
	if ctype == "kill_boss":
		return "special"
	if diff == "hard":
		return "elite"
	if diff == "easy":
		return "recruit"
	return "standard"


## 制式券数量（档外 kind = 0）
func voucher_count(kind: String) -> int:
	return maxi(0, _to_i((vouchers as Dictionary).get(kind, 0)))


## 出发花券：无券 false 不动状态；扣一张存盘
func consume_voucher(kind: String) -> bool:
	if voucher_count(kind) <= 0:
		return false
	vouchers[kind] = voucher_count(kind) - 1
	save()
	changed.emit()
	return true


func owns_scope(id: String) -> bool:
	if id == "" or id == "iron":
		return true                  # 机瞄默认拥有
	return scopes_owned.has(id)


## 购买瞄具：已拥有直接 true；现金不足 false（不扣款）；买即拥有
func buy_scope(id: String) -> bool:
	if id == "" or id == "iron":
		return true
	if owns_scope(id):
		return true
	var sc := Guns.scope_by_id(id)
	if sc.is_empty():
		return false
	var price := maxi(0, _to_i(sc.get("price", 0)))
	if cash < price:
		return false
	cash -= price
	scopes_owned.append(id)
	save()
	changed.emit()
	return true


## 是否拥有该枪（枪械店 id；新枪默认不在拥有集里）
func owns_gun(id: String) -> bool:
	return guns_owned.has(id)


## 购买枪械：已拥有直接 true（幂等不重复扣款）；只在枪械店目录
## （Guns.shop_gun_by_id，不含大战场配发枪）里卖，未知 id 拒绝；
## 现金不足 false 不扣款；成交即扣款入拥有集并存盘（照 buy_scope 同款容错）
func buy_gun(id: String) -> bool:
	if guns_owned.has(id):
		return true
	var g := Guns.shop_gun_by_id(id)
	if g.is_empty():
		return false
	var price := maxi(0, _to_i(g.get("price", 0)))
	if cash < price:
		return false
	cash -= price
	guns_owned.append(id)
	save()
	changed.emit()
	return true


## ---- 极致备弹经济：库存读取（含首次礼物）/ 购买 / 局终回收 ----

## 读某枪备弹余量：缺键 = 该枪第一次进弹药经济 → 一次性赠送满额备弹
## （HDData.RESERVE 该枪值；老档缺字段同此初始化），只送一次、之后只买不送。
## 礼物立即落盘但不发 changed——渲染路径（大厅速览）会调到这里，
## 发信号会触发 _refresh_all 回流重入
func ammo_of(gun_id: String) -> int:
	if not ammo_inv.has(gun_id):
		ammo_inv[gun_id] = maxi(0, _to_i(HDData.RESERVE.get(gun_id, 0)))
		save()
	return maxi(0, _to_i(ammo_inv.get(gun_id, 0)))


## 购买极致备弹：n<=0 或不在单价表（如大战场配发枪）拒绝 false；
## 现金不足 false 不扣款；足额扣 n×单价、加弹（首买顺带入账礼物）、存盘、changed
func buy_ammo(gun_id: String, n: int) -> bool:
	if n <= 0 or not (HDData.AMMO_PRICE as Dictionary).has(gun_id):
		return false
	var total := maxi(0, _to_i(HDData.AMMO_PRICE.get(gun_id, 0))) * n
	if cash < total:
		return false
	cash -= total
	ammo_inv[gun_id] = ammo_of(gun_id) + n
	save()
	changed.emit()
	return true


## 撤离回收：把局内剩余备弹写回库存（阵亡/放弃走 lose_carried 清零，不回收）
func set_ammo(gun_id: String, n: int) -> void:
	ammo_inv[gun_id] = maxi(0, n)
	save()
	changed.emit()


## 装配（单持强制）：同瞄具自动从他枪卸下；"iron"/"" = 卸下回机瞄
func equip_scope(gun_id: String, scope_id: String) -> void:
	var sid := "iron" if scope_id == "" or scope_id == "iron" else scope_id
	if sid != "iron":
		for gid in scope_fit.keys():
			if str(gid) != gun_id and str(scope_fit[gid]) == sid:
				scope_fit[gid] = "iron"
	scope_fit[gun_id] = sid
	save()
	changed.emit()


## 开镜倍率：狙击自带 6×（GUNS builtin_scope）> 装镜 zoom > 1.0
func scope_zoom(gun_id: String) -> float:
	var g := Guns.gun_by_id(gun_id)
	if g.has("builtin_scope"):
		var bs: Dictionary = g["builtin_scope"]
		return maxf(1.0, float(bs.get("zoom", 1.0)))
	var sid := str(scope_fit.get(gun_id, "iron"))
	if sid != "iron":
		var sc := Guns.scope_by_id(sid)
		if not sc.is_empty():
			return maxf(1.0, float(sc.get("zoom", 1.0)))
	return 1.0


## 购买握把/护木（2026-10 M14 首接入：借 GRIPS 表——"none" 恒免费恒拥有）
func buy_grip(id: String) -> bool:
	if id == "" or id == "none" or owns_grip(id):
		return true
	var gr := Guns.grip_by_id(id)
	if gr.is_empty():
		return false
	var price := maxi(0, _to_i(gr.get("price", 0)))
	if cash < price:
		return false
	cash -= price
	grips_owned.append(id)
	save()
	changed.emit()
	return true


func owns_grip(id: String) -> bool:
	return id == "none" or grips_owned.has(id)


## 装配握把（与瞄具不同：握把多枪可复用，同一时间一把枪一个）——M14 装上
## 即生效：hd_guns 后坐 ×recoil_mul、ADS_SPEED ×ads_mul、护木视觉件
func equip_grip(gun_id: String, grip_id: String) -> void:
	var gid := "none" if grip_id == "" or not owns_grip(grip_id) else grip_id
	grip_fit[gun_id] = gid
	save()
	changed.emit()


func owns_skin(id: String) -> bool:
	return skins_owned.has(id)


## 购皮肤（GUN_SKINS 表价；已购恒 true 不扣款）；带 gacha_price 的皮肤
## 不可直购——必须走抽奖（roll_skin），返回 false
func buy_skin(id: String) -> bool:
	var sk := Guns.skin_by_id(id)
	if sk.is_empty():
		return false
	if sk.has("gacha_price"):
		return false
	if owns_skin(id):
		return true
	var price := maxi(0, _to_i(sk.get("price", 0)))
	if cash < price:
		return false
	cash -= price
	skins_owned.append(id)
	save()
	changed.emit()
	return true


## 装配皮肤（per-gun；none 卸下；未拥有/绑枪不匹配拒绝）。系列 id 查
## GUN_SKINS 表；变体 id（2026-11-19 抽奖库）走 skin_var base 归属校验——
## 与读档 fit 校验同口径（此前变体 id 一律静默卸皮回 none：大厅 N 换装
## 循环到变体同样中招）
func equip_skin(gun_id: String, skin_id: String) -> void:
	var sid := "none"
	if skin_id != "" and skin_id != "none" and owns_skin(skin_id):
		var sk := Guns.skin_by_id(skin_id)
		if not sk.is_empty() and str(sk.get("gun", "")) == gun_id:
			sid = skin_id
		elif skin_var.has(skin_id):
			var sks := Guns.skin_by_id(str(skin_var[skin_id].get("base", "")))
			if not sks.is_empty() and str(sks.get("gun", "")) == gun_id:
				sid = skin_id
	skin_fit[gun_id] = sid
	save()
	changed.emit()


func skin_fit_of(gun_id: String) -> String:
	return str(skin_fit.get(gun_id, "none"))


## 变体库条目校验（存档读回：结构齐 + paint 字段齐）
func skin_var_key_ok(vid: String, vd: Dictionary) -> bool:
	if not (vd.has("name") and vd.has("base") and vd.has("paint")):
		return false
	var pt: Variant = vd["paint"]
	return typeof(pt) == TYPE_DICTIONARY and pt.has("albedo") and pt.has("em")


## ---- 钻石极品变体（2026-11-20 用户定案「钻石透明材质要抽出来，不能直接
## 获得」）：抽奖概率分层——流光变体（88%）+ 钻石极品变体（12%，三角洲砖皮
## 隐藏款锚点：优品→极品→隐藏款最高稀有档、低概率无保底，666 抽实测级）。
## 钻石档 paint 带 diamond/alpha 标记（bool/float JSON 原生类型直存 skin_var，
## 序列化零改动——skin_var_key_ok 只校验 albedo/em 在位照旧放行），hd_guns
## _apply_skin_paint 走透明晶体分支、_mount_diamond 挂棱面件
const DIAMOND_ROLL_RATE := 0.12   # 钻石极品变体抽取概率（500 次抽取 8%~18% 验收带）
## 钻石晶体 albedo alpha（透明蒙皮档，高于普通极品）：0.58 的 8bit 精确
## 表示（148/255=0x94）——to_html→Color.html 存档往返无损（paint html 与
## 材质直设两侧逐位同值，重涂实色断言 is_equal_approx 才稳）。
## R1 验收提档（0.42→0.58）：壳体要读出「半透冰壳」体积感，alpha 档须让
## albedo 漫反射主导、亮背景元素（青绿台面/黄色警示条）透壳仍可辨
const DIAMOND_ALPHA := 148.0 / 255.0

## 抽奖（2026-11-19 用户「抽奖获得，每次成品颜色随机」）：扣 gacha_price →
## 概率分层生成变体（12% 钻石极品——透明冰蓝晶体 + 「钻石典藏」名；88% 随机
## 流光配色——银蓝超跑主题内随机色相/亮度/流光）→ 入库自动装配。paint 颜色
## 以 html 字符串存档（JSON 稳）；Color 在 skin_paint_of 解析返回
func roll_skin(base_id: String) -> Dictionary:
	var sk := Guns.skin_by_id(base_id)
	if sk.is_empty() or not sk.has("gacha_price"):
		return {}
	var price := maxi(0, _to_i(sk.get("gacha_price", 0)))
	if cash < price:
		return {"ok": false}
	cash -= price
	_skin_seq += 1
	var vid := base_id + "_v" + str(_skin_seq)
	var paint: Dictionary
	var vname: String
	if randf() < DIAMOND_ROLL_RATE:
		# 钻石极品变体：冰蓝晶体锚色（hue 205°±10° 冰蓝/冰白底——考证冰蓝
		# 配紫粉镀膜边缘）。R1 验收纠偏：旧档 S 0.18~0.30/V 0.90~0.98 渲染
		# 深蓝近黑——提亮到 S≤0.2 / V≥0.95 读「冰白底」；metallic 0.9→0.08
		# （高金属度杀漫反射=透壳不成立的根因，albedo 参与漫反射后亮背景
		# 元素透壳可读）；alpha 提档 DIAMOND_ALPHA=0.58。
		# R2 验收纠偏「冰白底未占主导：暗场景把壳体压成暗紫」——em 饱和再
		# 降 0.28（近白冰光）+ glow 提 0.55~0.68（壳体自发光顶住暗场景权重）
		var hd := (205.0 + randf_range(-10.0, 10.0)) / 360.0
		var ab := Color.from_hsv(hd, randf_range(0.10, 0.20),
				randf_range(0.95, 1.0))
		ab.a = DIAMOND_ALPHA
		paint = {
			"albedo": ab.to_html(true),
			"em": Color.from_hsv(hd, 0.28, 1.0).to_html(true),
			"deep": Color.from_hsv(fposmod(hd + 0.16, 1.0), 0.45, 0.60)
					.to_html(true),
			"glow": randf_range(0.55, 0.68), "metallic": 0.08, "rough": 0.06,
			"diamond": true, "alpha": DIAMOND_ALPHA,
		}
		vname = "%s · 钻石典藏 %02d" % [str(sk.get("name", base_id)), _skin_seq]
	else:
		# 随机流光变体（原路不变）
		var hue := randf() * 360.0
		var h1 := hue / 360.0
		var h2 := fposmod(hue + randf_range(-24.0, 24.0), 360.0) / 360.0
		var main := Color.from_hsv(h1, randf_range(0.28, 0.45),
				randf_range(0.58, 0.78))
		var em := Color.from_hsv(h1, 0.72, 0.95)
		var deep := Color.from_hsv(h2, randf_range(0.35, 0.5),
				randf_range(0.16, 0.28))
		vname = "%s · %02d" % [str(sk.get("name", base_id)), _skin_seq]
		paint = {
			"albedo": main.to_html(true), "em": em.to_html(true),
			"deep": deep.to_html(true), "glow": randf_range(0.55, 0.75),
			"metallic": randf_range(0.4, 0.7), "rough": randf_range(0.25, 0.4),
		}
	skin_var[vid] = {"name": vname, "base": base_id, "paint": paint}
	skins_owned.append(vid)
	skin_fit[str(sk.get("gun", ""))] = vid   # 抽到即装上（体验直给）
	save()
	changed.emit()
	return {"ok": true, "vid": vid, "name": vname}


## 该系列已拥有变体 id 列表（循环换装用，skin_fit 当前变体排首）
func skin_variants_of(gun_id: String, base_id: String) -> Array:
	var out: Array = []
	var cur := skin_fit_of(gun_id)
	if skin_var.has(cur) and str(skin_var[cur].get("base", "")) == base_id:
		out.append(cur)
	for vid in skins_owned:
		var v := str(vid)
		if v != cur and skin_var.has(v) \
				and str(skin_var[v].get("base", "")) == base_id:
			out.append(v)
	return out


## 变体显示名（fit=系列 id 时显示系列名——原型涂装兜底）
func skin_label_of(gun_id: String) -> String:
	var fit := skin_fit_of(gun_id)
	if fit == "none":
		return "原厂涂装"
	if skin_var.has(fit):
		return str(skin_var[fit].get("name", fit))
	var sk := Guns.skin_by_id(fit)
	return String(sk.get("name", fit)) if not sk.is_empty() else fit


## 当前装配皮肤是否钻石极品变体（2026-11-20：大厅皮肤行 ◆ 稀有标记 +
## main diamond_provider 同源判据——装配变体 paint.diamond 才算）
func skin_fit_is_diamond(gun_id: String) -> bool:
	var fit := skin_fit_of(gun_id)
	return skin_var.has(fit) \
			and bool((skin_var[fit].get("paint", {}) as Dictionary)
					.get("diamond", false))


## 钻石典藏铭牌文案（2026-11-20 R1 验收「★//唯一编号+成色值」考证件——
## ref_02/ref_04 砖皮身份：★//1317225 + 优品/极品档）。唯一编号=变体序号
## （名尾「钻石典藏 NN」解析），成色=dur_of（0..100 取整）。非钻石装配/
## 名尾解析失败回 ""——hd_guns _mount_diamond 空文案不挂铭牌
func diamond_plate_of(gun_id: String) -> String:
	var fit := skin_fit_of(gun_id)
	if not skin_fit_is_diamond(gun_id):
		return ""
	var nm := str((skin_var[fit].get("name", "") as String))
	var seg := nm.split("钻石典藏 ")
	var seq := 0
	if seg.size() == 2:
		seq = maxi(0, _to_i(seg[1].strip_edges()))
	# R2 验收「字号加大」：px 0.00026 下去空格紧凑排版——「★//021·成色100」
	# 全宽 ~0.128m，恰落照门座（z -0.47）与 facet_0（z -0.305）之间的侧面空档
	return "★//%03d·成色%d" % [seq, int(round(dur_of(gun_id)))]


## paint 组装：装配变体 → skin_var html 解析回 Color；fit=系列 id（旧档
## 原型涂装兜底）→ 表内固定 paint；未装 → 空
func skin_paint_of(gun_id: String) -> Dictionary:
	var fit := skin_fit_of(gun_id)
	if fit == "none" or not owns_skin(fit):
		return {}
	if skin_var.has(fit):
		var vd: Dictionary = skin_var[fit]
		var pt: Dictionary = vd.get("paint", {})
		if pt.is_empty():
			return {}
		return {
			"albedo": Color.html(str(pt["albedo"])),
			"em": Color.html(str(pt["em"])),
			"glow": float(pt.get("glow", 0.6)),
			"metallic": float(pt.get("metallic", 0.5)),
			"rough": float(pt.get("rough", 0.3)),
			"deep": Color.html(str(pt.get("deep", pt["albedo"]))),
			# 钻石极品变体标记/透明档（流光变体缺省 false/1.0——hd_guns
			# _apply_skin_paint 按此分流透明晶体分支）
			"diamond": bool(pt.get("diamond", false)),
			"alpha": float(pt.get("alpha", 1.0)),
			# 抽奖变体标记（R8 验收①2026-11-29：专属托 paint_m「仅流光变体
			# 态跟色、本体态钉官方粉白」的分流依据——skin_var 出的变体 true；
			# 表内固定 paint 兜底分支（系列本体 mk4_speed）无此键=false。
			# 加键不改既有消费方：_apply_skin_paint/_skin_key 只读各自字段）
			"variant": true,
		}
	var sk := Guns.skin_by_id(fit)
	if sk.is_empty() or str(sk.get("gun", "")) != gun_id:
		return {}
	return sk.get("paint", {})


## 当前枪握把的垂直后坐乘数（共振前握把 vy_mul 专属；无该字段 = recoil_mul，
## 未装 = 1.0）——hd_guns 后坐 pitch 轴消费。grip_id 非空 = 按该件算（2026-12-25
## 靶场临时配件：main 传试枪临时握把，不写 grip_fit）；空 = 读真实装配
func grip_vy_mul(gun_id: String, grip_id := "") -> float:
	var gid := grip_id if grip_id != "" else str(grip_fit.get(gun_id, "none"))
	if gid == "none":
		return 1.0
	var gr := Guns.grip_by_id(gid)
	if gr.is_empty():
		return 1.0
	if gr.has("vy_mul"):
		return maxf(0.0, float(gr["vy_mul"]))
	return maxf(0.0, float(gr.get("recoil_mul", 1.0)))


## 当前枪握把的 (recoil_mul, ads_mul)；未装 = (1.0, 1.0)。grip_id 口径同 grip_vy_mul
func grip_muls(gun_id: String, grip_id := "") -> Vector2:
	var gid := grip_id if grip_id != "" else str(grip_fit.get(gun_id, "none"))
	if gid == "none":
		return Vector2.ONE
	var gr := Guns.grip_by_id(gid)
	if gr.is_empty():
		return Vector2.ONE
	return Vector2(maxf(0.0, float(gr.get("recoil_mul", 1.0))),
			maxf(0.5, float(gr.get("ads_mul", 1.0))))


## ---- 后握把（2026-10-29 幻影后握把，照握把链先例）----

## 购买后握把（"none" 恒免费恒拥有；照 buy_grip 同款容错）
func buy_rear_grip(id: String) -> bool:
	if id == "" or id == "none" or owns_rear_grip(id):
		return true
	var rg := Guns.rear_grip_by_id(id)
	if rg.is_empty():
		return false
	var price := maxi(0, _to_i(rg.get("price", 0)))
	if cash < price:
		return false
	cash -= price
	rear_grips_owned.append(id)
	save()
	changed.emit()
	return true


func owns_rear_grip(id: String) -> bool:
	return id == "none" or rear_grips_owned.has(id)


## 装配后握把（per-gun，多枪可复用；未拥有/空值归一化为 "none"）
func equip_rear_grip(gun_id: String, grip_id: String) -> void:
	var gid := "none" if grip_id == "" or not owns_rear_grip(grip_id) else grip_id
	rear_grip_fit[gun_id] = gid
	save()
	changed.emit()


## 当前枪后握把 id（未装 = "none"）——hd_guns 视觉挂件与大厅行共用
func rear_grip_id(gun_id: String) -> String:
	return str(rear_grip_fit.get(gun_id, "none"))


## 当前枪后握把的开镜速度乘数；未装 = 1.0——hd_guns._mod_muls 消费
func rear_grip_ads_mul(gun_id: String) -> float:
	var gid := rear_grip_id(gun_id)
	if gid == "none":
		return 1.0
	var rg := Guns.rear_grip_by_id(gid)
	if rg.is_empty():
		return 1.0
	return maxf(0.5, float(rg.get("ads_mul", 1.0)))


## M14 专属配件（foregrip/extmag）：交易行⑤区购买，bool 解锁持久化——
## 借 m14_mods 列表存（可扩多枪专属件）；hd_guns 开火/出厂读 m14_mods_on
var m14_mods: Array = []              # 已购 M14 配件 id：["foregrip"]/["extmag"]

func buy_m14_mod(id: String) -> bool:
	if m14_mods.has(id):
		return true
	# 校验口径 = 全部专属配件表（2026-10-25 MK4 / 2026-10-26 SR25 / 2026-10-29
	# 骨架狙击枪托 / 2026-12-21 ASH-12 旋风导气并入同链）：存储共用 m14_mods
	# 数组（id 全局唯一）。2026-12-21 起逐表查链收敛为 Guns.mod_def（枪→专属表
	# 映射的单一出处）——漏改的后果 = 交易行按钮永远落到「现金不足」提示
	var md: Dictionary = Guns.mod_def(id)
	if md.is_empty():
		return false
	var price := maxi(0, _to_i(md.get("price", 0)))
	if cash < price:
		return false
	cash -= price
	m14_mods.append(id)
	save()
	changed.emit()
	return true


func m14_mods_on(id: String) -> bool:
	return m14_mods.has(id)


## 该枪已购专属配件的汇总键（2026-12-21 ASH-12 旋风导气接入时立）：Guns.mods_of_gun
## 该枪专属表里 m14_mods 已含的 id，按 id 升序、英文逗号拼接、无尾逗号；没装或
## 该枪没有专属表返回空串。用途 = 大厅三处缓存键的唯一拼键来源（改枪台预览
## _update_preview / 缩略图 _gun_thumb / 机库手持枪 sync_gear）——旧键只含瞄具与
## 消音器，买专属配件后键不变、缓存的大厅枪模图不更新。格式与 hd_guns._mods_key
## 一致（enter 重建条件用；探针对照也按这个格式）
func mods_key_of(gid: String) -> String:
	var ids: Array = []
	for mid in Guns.mods_of_gun(gid).keys():
		if m14_mods.has(str(mid)):
			ids.append(str(mid))
	ids.sort()
	return ",".join(ids)


## ---- 带入即风险（2026-10）----

## 一套出发装备的价值：主副武器价 + 其所装瞄具价 + 所带备弹（库存 × 单价）。
## 侦察手枪不计（永久）；大厅风险提示与阵亡结算共用
func carried_value(lo: Dictionary) -> int:
	var sum := 0
	for slot in ["primary", "secondary"]:
		var gid := str(lo.get(slot, ""))
		if gid == "":
			continue
		if gid != HDData.PERMANENT_GUN:
			sum += maxi(0, _to_i(Guns.gun_by_id(gid).get("price", 0)))
			var sid := str(scope_fit.get(gid, "iron"))
			if sid != "iron" and owns_scope(sid):
				sum += maxi(0, _to_i(Guns.scope_by_id(sid).get("price", 0)))
			if sup_owned.has(gid):
				sum += HDData.SUP_PRICE   # 拆下的消音器也随枪带着（随枪丢；侦察手枪永久不丢，不计）
		sum += maxi(0, _to_i(ammo_inv.get(gid, 0))) \
				* maxi(0, _to_i(HDData.AMMO_PRICE.get(gid, 0)))
	return sum


## 保险费 = 所带装备价值 × 30%（向上取整）
func insurance_price(lo: Dictionary) -> int:
	return int(ceil(float(carried_value(lo)) * HDData.INSURE_RATE))


## 阵亡/放弃：带进局的装备全部丢失——主副武器（侦察手枪除外）出拥有集、
## 其所装瞄具/消音器随枪丢、两枪所带备弹清零（置 0 不删键：缺键会被当首读再送礼）。
## insured（出发时投了保）：每件（枪/镜/消音器/备弹）各按 INSURE_RETURN 概率退回不丢。
## 返回 {"guns","scopes","sups","ammo","value", "back": [退回件名], "back_value"}；
## 丢失后修出发配置（repair_loadout），存盘发 changed
func lose_carried(lo: Dictionary, insured: bool = false) -> Dictionary:
	var out := {"guns": [], "scopes": [], "sups": 0, "ammo": 0, "value": carried_value(lo),
		"back": [], "back_value": 0}
	var keep := func() -> bool: return insured and randf() < HDData.INSURE_RETURN
	for slot in ["primary", "secondary"]:
		var gid := str(lo.get(slot, ""))
		if gid == "":
			continue
		var n_ammo := maxi(0, _to_i(ammo_inv.get(gid, 0)))
		if n_ammo > 0 and keep.call():
			(out["back"] as Array).append("备弹 %d 发" % n_ammo)
			out["back_value"] = int(out["back_value"]) + n_ammo * maxi(0, _to_i(HDData.AMMO_PRICE.get(gid, 0)))
		else:
			out["ammo"] = int(out["ammo"]) + n_ammo
			ammo_inv[gid] = 0
		if gid == HDData.PERMANENT_GUN:
			continue
		var gname := str(Guns.gun_by_id(gid).get("name", gid))
		var sid := str(scope_fit.get(gid, "iron"))
		if sid != "iron" and scopes_owned.has(sid):
			var sname := str(Guns.scope_by_id(sid).get("name", sid))
			if keep.call():
				(out["back"] as Array).append(sname)
				out["back_value"] = int(out["back_value"]) + _to_i(Guns.scope_by_id(sid).get("price", 0))
			else:
				scopes_owned.erase(sid)
				scope_fit.erase(gid)
				(out["scopes"] as Array).append(sname)
		if sup_owned.has(gid):
			if keep.call():
				(out["back"] as Array).append("%s 消音器" % gname)
				out["back_value"] = int(out["back_value"]) + HDData.SUP_PRICE
			else:
				sup_owned.erase(gid)
				sup_off.erase(gid)
				out["sups"] = int(out["sups"]) + 1
		if guns_owned.has(gid):
			if keep.call():
				(out["back"] as Array).append(gname)
				out["back_value"] = int(out["back_value"]) + _to_i(Guns.gun_by_id(gid).get("price", 0))
			else:
				guns_owned.erase(gid)
				durability.erase(gid)
				(out["guns"] as Array).append(gname)
				# 枪没了，没退回的配件也跟着没了（退回的镜/消音器留在仓库，可装别的枪）
				if scope_fit.has(gid):
					scope_fit.erase(gid)
				if sup_owned.has(gid):
					sup_owned.erase(gid)   # 消音器按枪买：枪丢了就算退回也无处可装，按价折现
					sup_off.erase(gid)
					cash += HDData.SUP_PRICE
	out["value"] = maxi(0, int(out["value"]) - int(out["back_value"]))
	repair_loadout()
	save()
	changed.emit()
	return out


## ---- 耐久 / 维修 ----

func dur_of(gid: String) -> float:
	return clampf(float(durability.get(gid, 100.0)), 0.0, 100.0)


## 局终结算磨损（开火发数 × DUR_PER_SHOT）；未拥有的枪忽略
func wear(gid: String, amount: float) -> void:
	if amount <= 0.0 or not guns_owned.has(gid):
		return
	durability[gid] = maxf(0.0, dur_of(gid) - amount)


## 满修价：缺多少修多少（枪价 × 25% × 缺损比例；最低按 REPAIR_BASE_MIN 计价）
func repair_price(gid: String) -> int:
	var base := maxi(HDData.REPAIR_BASE_MIN, _to_i(Guns.gun_by_id(gid).get("price", 0)))
	return int(ceil(float(base) * HDData.REPAIR_RATE * (100.0 - dur_of(gid)) / 100.0))


func repair(gid: String) -> bool:
	var price := repair_price(gid)
	if price <= 0 or not guns_owned.has(gid) or cash < price:
		return false
	cash -= price
	durability[gid] = 100.0
	save()
	changed.emit()
	return true


## ---- 消音器（按枪买，可拆装）----

func sup_allowed(gid: String) -> bool:
	return gid != "" and not (gid in HDData.SUP_BLOCK)


## 该枪当前装着消音器（买了且没拆）
func suppressed(gid: String) -> bool:
	return sup_owned.has(gid) and not sup_off.has(gid)


func buy_sup(gid: String) -> bool:
	if sup_owned.has(gid) or not sup_allowed(gid) or not guns_owned.has(gid) \
			or cash < HDData.SUP_PRICE:
		return false
	cash -= HDData.SUP_PRICE
	sup_owned.append(gid)
	sup_off.erase(gid)
	save()
	changed.emit()
	return true


## 拆/装（已买的才行）；返回装上后的状态
func toggle_sup(gid: String) -> bool:
	if not sup_owned.has(gid):
		return false
	if sup_off.has(gid):
		sup_off.erase(gid)
	else:
		sup_off.append(gid)
	save()
	changed.emit()
	return suppressed(gid)


## 出发配置修复：未拥有的枪从槽里清掉——主武器空则顶上副武器（再空则侦察
## 手枪），副武器允许空槽。不自动从仓库挑别的枪装上（那会让玩家没选过的枪
## 也带进局承担风险）
func repair_loadout() -> void:
	var p := str(loadout.get("primary", ""))
	var s := str(loadout.get("secondary", ""))
	if not guns_owned.has(p):
		p = ""
	if not guns_owned.has(s):
		s = ""
	if p == "":
		p = s if s != "" else HDData.PERMANENT_GUN
		s = "" if p == s else s
	if s == p:
		s = ""
	loadout = {"primary": p, "secondary": s}


## 安全箱扩容价（已满 4 格返回 0）
func secure_up_price() -> int:
	var k := secure_slots - HDData.SECURE_BASE
	if k < 0 or k >= (HDData.SECURE_UP_PRICE as Array).size():
		return 0
	return int(HDData.SECURE_UP_PRICE[k])


## 安全箱扩容一格：已满/现金不足 false 不扣款
func buy_secure_upgrade() -> bool:
	var price := secure_up_price()
	if price <= 0 or cash < price:
		return false
	cash -= price
	secure_slots += 1
	save()
	changed.emit()
	return true


## ---- 背包/胸挂装备（2026-12-29 网格化，交易行⑧区唯一购买入口）----
## 买断永久、阵亡不丢本体（照 risers_owned 先例），只丢内容物；
## 买即自动装配；装配免费（含把 bp2 切回 bp0 / rg3 切回 rg0 的免费回退路径）

## 买背包装备档：已拥有/池外 id/现金不足 → false 不扣款；成交扣款入 owned
## 并自动装配
func buy_backpack(id: String) -> bool:
	var bp := HDData.backpack_by_id(id)
	if backpacks_owned.has(str(bp["id"])):
		return false   # 已拥有幂等拒（池外 id 回 bp0=初始自带，同样落在拒里）
	var price := maxi(0, _to_i(bp["price"]))
	if cash < price:
		return false
	cash -= price
	backpacks_owned.append(str(bp["id"]))
	backpack_id = str(bp["id"])
	save()
	changed.emit()
	return true


## 装配背包（仅已拥有可装；免费切回含 bp0；已装配幂等 true）
func equip_backpack(id: String) -> bool:
	var bp := HDData.backpack_by_id(id)
	var bid := str(bp["id"])
	if not backpacks_owned.has(bid):
		return false
	if backpack_id == bid:
		return true
	backpack_id = bid
	save()
	changed.emit()
	return true


## 当前背包网格（gw,gh）——开局 main 经 loot.set_loadout 注入局内容器形状
func backpack_dims() -> Vector2i:
	var bp := HDData.backpack_by_id(backpack_id)
	return Vector2i(maxi(1, _to_i(bp["gw"])), maxi(1, _to_i(bp["gh"])))


## 买胸挂装备档（同 buy_backpack 语义）
func buy_rig(id: String) -> bool:
	var rg := HDData.rig_by_id(id)
	if rigs_owned.has(str(rg["id"])):
		return false
	var price := maxi(0, _to_i(rg["price"]))
	if cash < price:
		return false
	cash -= price
	rigs_owned.append(str(rg["id"]))
	rig_id = str(rg["id"])
	save()
	changed.emit()
	return true


## 装配胸挂（仅已拥有可装；免费切回含 rg0）
func equip_rig(id: String) -> bool:
	var rg := HDData.rig_by_id(id)
	var rid2 := str(rg["id"])
	if not rigs_owned.has(rid2):
		return false
	if rig_id == rid2:
		return true
	rig_id = rid2
	save()
	changed.emit()
	return true


## 当前胸挂网格（gw,gh）
func rig_dims() -> Vector2i:
	var rg := HDData.rig_by_id(rig_id)
	return Vector2i(maxi(1, _to_i(rg["gw"])), maxi(1, _to_i(rg["gh"])))


## owned id 列表读档防御：池内过滤 + 去重 + 保底含默认件（首位移到最前，
## 大厅 ⑧ 区列表从初始装备排起）
func _load_owned_ids(raw: Variant, pool: Array, def_id: String) -> Array:
	var pool_ids := {}
	for pd in pool:
		pool_ids[str((pd as Dictionary)["id"])] = true
	var out: Array = []
	if typeof(raw) == TYPE_ARRAY:
		for id0 in raw:
			var pid := str(id0)
			if pool_ids.has(pid) and not out.has(pid):
				out.append(pid)
	if not out.has(def_id):
		out.push_front(def_id)
	return out


## 变卖全部 items 加现金，返回总额
func sell_all() -> int:
	if items.is_empty():
		return 0
	var sum := 0
	for it in items:
		if typeof(it) == TYPE_DICTIONARY:
			sum += maxi(0, _to_i(it.get("value", 0)))
	items.clear()
	cash += sum
	save()
	changed.emit()
	return sum


## 撤离入库：整包带回（uid 去重），返回实际入库件数
func deposit(bag: Array) -> int:
	var n := 0
	for it in bag:
		if typeof(it) != TYPE_DICTIONARY:
			continue
		var norm := _norm_item(it)
		if str(norm["uid"]) == "" or _find_uid(str(norm["uid"])) >= 0:
			continue
		items.append(norm)
		n += 1
	if n > 0:
		save()
		changed.emit()
	return n


## 对局结算记战绩（撤离/阵亡/击杀/局时）——撤离率与平均局时是改进方案门槛 C
func record_raid(win: bool, kills: int, secs: float = 0.0) -> void:
	stats["time_total"] = maxi(0, _to_i(stats.get("time_total", 0))) + maxi(0, int(secs))
	stats["raids"] = maxi(0, _to_i(stats.get("raids", 0))) + 1
	if win:
		stats["extracts"] = maxi(0, _to_i(stats.get("extracts", 0))) + 1
	else:
		stats["deaths"] = maxi(0, _to_i(stats.get("deaths", 0))) + 1
	stats["kills"] = maxi(0, _to_i(stats.get("kills", 0))) + maxi(0, kills)
	save()
	changed.emit()


## 重置：回默认档并存盘
func wipe() -> void:
	_apply_defaults()
	save()
	changed.emit()


## 归一化一件变卖物：{uid,name,icon,rarity,value,w,h}——网格化（2026-12-29 v3）
## 后物品带占格 w/h（显式 w/h 优先，缺省按 HDData.item_dims 查 LOOT_SIZES，
## 表外名回 1×1）；x/y 是容器本地摆放坐标不入库（仓库 items 线性无封顶语义不变）
## icon 走 HDData.norm_icon：空 → 默认徽标；旧档 emoji → 中文徽标（默认字体无 emoji 字形）
func _norm_item(it: Dictionary) -> Dictionary:
	var uid := _to_s(it.get("uid", ""))
	var nm := _to_s(it.get("name", ""))
	var icon := _to_s(it.get("icon", ""))
	var dims := HDData.item_dims(it)
	return {
		"uid": uid,
		"name": nm if nm != "" else "战利品",
		"icon": HDData.norm_icon(icon),
		"rarity": clampi(_to_i(it.get("rarity", 0)), 0, 6),
		"value": maxi(0, _to_i(it.get("value", 0))),
		"w": dims.x,
		"h": dims.y,
	}


## 按 uid 找 items 下标（无则 -1）
func _find_uid(uid: String) -> int:
	for i in items.size():
		var it: Variant = items[i]
		if typeof(it) == TYPE_DICTIONARY and str(it.get("uid", "")) == uid:
			return i
	return -1


## ---- 存档字段防御转换（损坏值安全落回默认） ----

static func _to_i(v: Variant) -> int:
	match typeof(v):
		TYPE_INT:
			return int(v)
		TYPE_FLOAT:
			return int(round(float(v)))
		TYPE_BOOL:
			return 1 if v else 0
		TYPE_STRING:
			return int(round(float(str(v))))
	return 0


static func _to_s(v: Variant) -> String:
	match typeof(v):
		TYPE_STRING, TYPE_STRING_NAME, TYPE_INT, TYPE_FLOAT, TYPE_BOOL:
			return str(v)
	return ""


static func _to_dict(v: Variant) -> Dictionary:
	if typeof(v) == TYPE_DICTIONARY:
		return v
	return {}
