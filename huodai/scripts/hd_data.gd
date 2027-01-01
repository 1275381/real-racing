class_name HDData
## 烽火地带（Godot 版）共享数据契约 —— 全模块只读这一份表
## 数值移植自网页版 js/fps（loot.js 品质表 / gunsData 弹药储备 / lobby 签到），
## 枪械与瞄具表不在此处：直接用 guns.gd 的 class_name Guns（GUNS/SCOPES/gun_by_id）。

## 七档品质：id 即数组下标 0..6；weight 为荒野/中心两套权重的键。
## 2026-10 经济重定价（改进方案第 2 节，用户定案「战利品除以 10、枪价不动」）：
## 价值整体 ÷10——中位一局战利品 ≈ 中档出发装备（KIT_REF）的 1.2–1.6 倍，
## 撤离就赚、阵亡就亏（回归 test_huodai 2,000 局蒙特卡洛断言此比值）
const RARITY := [
	{"id": 0, "name": "白色", "color": Color(0.85, 0.85, 0.85), "vmin": 20.0, "vmax": 50.0},
	{"id": 1, "name": "绿色", "color": Color(0.35, 0.82, 0.43), "vmin": 80.0, "vmax": 150.0},
	{"id": 2, "name": "蓝色", "color": Color(0.23, 0.63, 1.0), "vmin": 250.0, "vmax": 500.0},
	{"id": 3, "name": "紫色", "color": Color(0.66, 0.42, 1.0), "vmin": 800.0, "vmax": 1500.0},
	{"id": 4, "name": "金色", "color": Color(1.0, 0.79, 0.3), "vmin": 2500.0, "vmax": 6000.0},
	{"id": 5, "name": "红色", "color": Color(1.0, 0.35, 0.25), "vmin": 10000.0, "vmax": 18000.0},
	{"id": 6, "name": "至臻", "color": Color(0.35, 1.0, 0.85), "vmin": 30000.0, "vmax": 50000.0},
]

## 分区开箱品质权重（荒野穷、中心富；dam 坝区介于 mid/center）：[白,绿,蓝,紫,金,红,彩]
## dam 权重和=100（roll_rarity 按和取模，hd_data.gd roll_rarity 消费；
## zone 名由 HDWorld.zone_at 大坝矩形分支给出，两处缺一即静默回退 mid）
## 2026-11-27 用户「容器爆率太低」整体上移：白/绿压缩，紫+以上翻倍档
## （紫+占比 wild 3%→11% / mid 12%→28% / center 34%→48% / dam 24%→38%；
##  各表和=100——回归 2645 断言锁）
const RARITY_W := {
	"wild": [40, 32, 17, 8, 3, 0, 0],
	"mid": [24, 26, 22, 16, 8, 3, 1],
	"center": [10, 18, 24, 22, 16, 7, 3],
	"dam": [18, 22, 22, 18, 12, 5, 3],
}

## UI 中文字体链：Godot 默认字体缺大量中文字形（乱码方框根因），改用系统字体兜底；
## 不用 "PingFang SC"——Godot 把它解析到 PingFang.ttc 首个字面（PingFang HK，繁体），
## 缺 杀(U+6740) 等简体独有字（「击杀」成方框，回归⑤），且 font_names 只取首个命中、
## 不向链后位逐字回退；macOS 首位 Hiragino Sans GB（杀/击/撤/亡 全有），Windows 命中微软雅黑
## （链序与 godot/scripts/ui_font.gd 同源，两路统一）
const UI_FONT_NAMES := [
	"Hiragino Sans GB", "Heiti SC", "STHeiti",                        # macOS
	"Microsoft YaHei UI", "Microsoft YaHei", "SimHei", "SimSun",      # Windows
	"Noto Sans CJK SC", "Source Han Sans SC", "WenQuanYi Micro Hei",  # Linux
	"sans-serif",
]
## 逐字回退（Font.fallbacks，主字体缺该字形才查）：补 ₵(U+20B5) 等符号——
## Hiragino/STHeiti/PingFang 全系都无 ₵（现金/签到/结算到处在用），由 Helvetica 供给
const UI_FONT_FALLBACK := ["Helvetica"]
const UI_FONT_SIZE := 14          # 未显式指定字号的控件兜底字号（设计基准 1440×810）

## 各档变卖物例表（两字中文徽标 + 名称池，roll 时随机取名）；
## 徽标不用 emoji：Godot 默认字体无 emoji 字形（渲染成方框），中文字徽标必可渲
const LOOT_NAMES := [
	[["绷带", "医疗"], ["润滑油罐", "物资"], ["废料零件", "零件"], ["旧手表", "钟表"]],
	[["止痛药", "医疗"], ["战术护目镜", "装具"], ["工具组", "工具"], ["罐头食品", "食品"]],
	[["精密零件", "零件"], ["急救包", "医疗"], ["军用电池", "电源"], ["夜视仪", "光学"]],
	[["军用电路板", "电子"], ["防弹插板", "防具"], ["加密硬盘", "数据"], ["狙击镜片", "光学"]],
	[["金条", "贵金属"], ["名贵腕表", "钟表"], ["显卡", "电子"], ["机密文件", "机密"]],
	[["机械外骨骼", "机甲"], ["原型芯片", "芯片"], ["卫星通讯机", "通讯"]],
	[["至臻黑箱", "至臻"], ["龙标藏品", "藏品"]],
]

## 旧档 emoji 图标 → 中文徽标映射（修复前存档里残留的 emoji 读档时一并归一化）
const LEGACY_ICONS := {
	"🩹": "医疗", "🛢": "物资", "🔩": "零件", "⌚": "钟表", "📦": "杂物",
	"💊": "医疗", "🥽": "装具", "🧰": "工具", "🥫": "食品", "⚙": "零件",
	"🔋": "电源", "👓": "光学", "📡": "电子", "🛡": "防具", "💾": "数据",
	"🔭": "光学", "🪙": "贵金属", "🎰": "电子", "🗂": "机密",
	"🦾": "机甲", "💠": "芯片", "📶": "通讯", "🏆": "至臻", "🐉": "藏品",
}
const ICON_DEFAULT := "杂物"      # 空/未知图标兜底徽标

## 每把枪的备弹（弹匣外储备；pistol/smg/shotgun/sniper 对齐网页版实测值；
## 2026-10 扩充七枪——漏加则 enter() 备弹 0、大厅速览也显 0）
const RESERVE := {
	"pistol": 60, "smg": 175, "rifle": 150, "shotgun": 30, "sniper": 25,
	"uzi": 175, "mp5": 150, "p90": 150, "vector": 125, "mk4": 150,
	"akm": 150, "m4a1": 150, "scarh": 100, "m250": 200, "mp7": 150,
	"m14": 80,   # 2026-10 商店枪 M14：DMR 备弹少（20 发匣 ×4 匣）
	"asval": 160,   # 2026-10 商店枪 AS Val：40 发长匣 ×4 匣（漏加则 enter() 备弹 0）
	"k416": 150,   # 2026-10 商店枪 K416：30 发 STANAG 匣 ×5 匣（同 5.56 步枪档；漏加则 enter() 备弹 0）
	"an94": 150,   # 2026-10 商店枪 AN-94：30 发 AK-74 弧匣 ×5 匣（同 5.45/5.56 步枪
			# 档；漏加则 enter() 备弹 0、大厅速览也显 0）
	"sr25": 80,   # 2026-10 商店枪 SR25：20 发 7.62 直-微弧匣 ×4 匣（DMR 备弹少，
			# m14 同档；漏加则 enter() 备弹 0、大厅速览也显 0）
	"k437": 150,   # 2026-10-29 商店枪 K437：30 发 .300 BLK 大弧匣 ×5 匣（同 5.56
			# 步枪档 k416；漏加则 enter() 备弹 0、大厅速览也显 0）
	"qcq171": 150,   # 2026-10-30 商店枪 QCQ171：30 发 9×19mm 黑直匣 ×5 匣（9mm
			# 冲锋枪档 mp5/mp7/mk4 同值；漏加则 enter() 备弹 0、大厅速览也显 0）
	"tenglong": 150,   # 2026-10-31 商店枪腾龙：30 发 5.8×42mm PMAG 风弧匣 ×5 匣
			# （5.8 国产小口径按 5.56 步枪档 k416/an94/k437 同值；漏加则
			# enter() 备弹 0、大厅速览也显 0）
	"ash12": 80,   # 2026-11-01 商店枪 ASH-12：20 发 12.7×55mm 大弧匣 ×4 匣
			# （12.7mm 重弹档备弹少而贵——大口径直筒弹同狙击档 m14 80/sr25 80；
			# 漏加则 enter() 备弹 0、大厅速览也显 0）
	"qjb201": 225,   # 2026-11-02 商店枪 QJB201：75 发 5.8×42mm 弹箱 ×3 箱
			# （5.8mm 弹族对照步枪族但备弹量机枪档——m250 200 同容量档再+1 箱；
			# 漏加则 enter() 备弹 0、大厅速览也显 0）
	"mcxlt": 150,   # 2026-11-05 商店枪 MCX-LT：30 发 .300 BLK 弧形匣 ×5 匣
			# （.300 BLK 弹族与 k437 150 同值；漏加则 enter() 备弹 0、
			# 大厅速览也显 0）
	"m3": 240,   # 2026-11-06 商店枪 M3：60 发 7.62×51mm 平衡弹箱 ×4 箱
			# （机枪弹药档——m250 200/qjb201 225 同为弹容×3~4 件量级；
			# 漏加则 enter() 备弹 0、大厅速览也显 0）
	"ar57": 150,   # 2026-11-27 商店枪 AR57：50 发 5.7×28mm P90 式顶插匣 ×3 匣
			# （5.7×28mm 弹族与 p90 150 同值同档——P90 弹匣/弹药通用是设定
			# 核心；漏加则 enter() 备弹 0、大厅速览也显 0）
	"fs12": 30,   # 2026-12-06 商店枪 FS-12：6 发管仓 12 号霰弹与 shotgun 30
			# 同档（编排方裁定 A 授权追加；漏加则 enter() 备弹 0、
			# 大厅速览也显 0）
	"awm": 25,   # 2026-12-06 商店枪 AWM：5 发 .338 Lapua Magnum 盒匣 ×5
			# （狙击惯例对表 sniper 25 档——编排方裁定 A 授权追加；
			# 漏加则 enter() 备弹 0、大厅速览也显 0）
	"mk47": 120,   # 2026-12-06 商店枪 MK47：20 发 7.62×39mm 大弧弯匣 ×6 匣
			# （步枪档备弹——弹容 20 比 30 发匣步枪少 1/3，匣数 +1 补齐到
			# 步枪档量级 120；漏加则 enter() 备弹 0、大厅速览也显 0）
	"kc17": 150,   # 2026-12-24 商店枪 KC17：30 发 5.45×39mm AK 弯匣 ×5 匣
			# （同 30 发匣步枪档 an94/k416/akm 150；漏加则 enter() 备弹 0、
			# 大厅速览也显 0）
}

## ---- 极致备弹经济（2026-10）：备弹不再每局免费回满，改为按发购买、局终回收 ----
## 「极致备弹要自己买，买多少就用多少」：出发（行动/靶场）按 stash 库存装填，
## 局终（撤离/死亡/放弃回大厅）把剩余备弹写回库存——弹药不属于战利品，死亡也不掉。
## 首次入账礼物：每把枪第一次进弹药经济（库存缺键）一次性赠送满额备弹
## （满额 = RESERVE 该枪值，老档缺字段同按此规则初始化）——老玩家平滑过渡，
## 赠送后正常买卖、只送一次（实现见 hd_stash.ammo_of）。
const AMMO_NAME := "极致备弹"
const AMMO_COLOR := Color(1.0, 0.79, 0.3)   # 金色标识（与品质金色同值，弹药=硬通货的视效统一）
## 单价（₵/发，按枪定价：手枪贱 · 冲锋枪轻弹 · 步枪中价 · 霰弹/狙击一发一钱）；
## m250 缺键则交易行③区购弹静默拒（buy_ammo 按表拦截）——与 rifle 同 6.8mm
## 弹族单价
const AMMO_PRICE := {
	"pistol": 2, "smg": 4, "mp5": 4, "p90": 4, "uzi": 4, "mk4": 4, "vector": 5,
	"rifle": 6, "m4a1": 6, "akm": 6, "scarh": 8, "shotgun": 15, "sniper": 30,
	"m250": 6, "mp7": 4,
	"m14": 8,   # 2026-10 商店枪 M14：7.62×51 与 scarh 同弹族单价——缺键则交易
				# 行③区购弹静默拒（buy_ammo 按表拦截），买枪无弹的经济漏洞
	"asval": 8,   # 2026-10 商店枪 AS Val：9×39 亚音速特种弹与 7.62 NATO 同单价档
				# （scarh/m14=8）——缺键则交易行③区购弹静默拒，买枪无弹的经济漏洞
	"k416": 6,   # 2026-10 商店枪 K416：5.56×45mm 与 rifle/m4a1 同弹族单价——
				# 缺键则交易行③区购弹静默拒（buy_ammo 按表拦截），买枪无弹的经济漏洞
	"an94": 6,   # 2026-10 商店枪 AN-94：5.45×39mm 与 rifle/m4a1/akm/k416 同步枪
				# 弹族单价档（三角洲 5.45×39 BS 弹药 4,780 哈夫币为局内弹药价、
				# 与本表哈夫币口径不同，按既有弹族档对齐）——缺键则交易行③区
				# 购弹静默拒（buy_ammo 按表拦截），买枪无弹的经济漏洞
	"sr25": 8,   # 2026-10 商店枪 SR25：7.62×51mm 与 scarh/m14 同弹族单价——
				# 缺键则交易行③区购弹静默拒（buy_ammo 按表拦截），买枪无弹
				# 的经济漏洞
	"k437": 6,   # 2026-10-29 商店枪 K437：.300 BLK 步枪弹族与 rifle/m4a1/k416
				# 同单价档（三角洲「.300BLK 子弹单价低」是那侧经济卖点，本表
				# 按既有步枪弹族档对齐）——缺键则交易行③区购弹静默拒
				# （buy_ammo 按表拦截），买枪无弹的经济漏洞
	"qcq171": 4,   # 2026-10-30 商店枪 QCQ171：9×19mm 冲锋枪弹族与 smg/mp5/
			# p90/uzi/mk4/mp7 同单价档——缺键则交易行③区购弹静默拒
			# （buy_ammo 按表拦截），买枪无弹的经济漏洞
	"tenglong": 6,   # 2026-10-31 商店枪腾龙：5.8×42mm 国产小口径与 rifle/m4a1/
			# k416/an94/k437 同步枪弹族单价档——缺键则交易行③区购弹静默拒
			# （buy_ammo 按表拦截），买枪无弹的经济漏洞
	"ash12": 18,   # 2026-11-01 商店枪 ASH-12：12.7×55mm STs-130 重弹档——口径
			# 仅次狙击（sniper 30），大口径直筒弹比步枪族（6-8）贵一档多、
			# 比栓动狙击便宜（20 发匣消耗频次高）——缺键则交易行③区购弹
			# 静默拒（buy_ammo 按表拦截），买枪无弹的经济漏洞
	"qjb201": 6,   # 2026-11-02 商店枪 QJB201：5.8×42mm DBP-191 弹族与 rifle/
			# m4a1/tenglong（5.8 国产小口径）同步枪弹族单价档——机枪弹药经济
			# 靠 RESERVE 机枪档量（225 发）承载、单价不另抬档（任务定案口径）；
			# 缺键则交易行③区购弹静默拒（buy_ammo 按表拦截），买枪无弹的
			# 经济漏洞
	"mcxlt": 6,   # 2026-11-05 商店枪 MCX-LT：.300 BLK 弹族与 k437 同单价档
			# （三角洲「.300BLK 子弹单价低」是那侧经济卖点，本表按既有步枪
			# 弹族档对齐，k437 同法）——缺键则交易行③区购弹静默拒
			# （buy_ammo 按表拦截），买枪无弹的经济漏洞
	"m3": 8,   # 2026-11-06 商店枪 M3：7.62×51mm NATO 弹族与 scarh/m14/sr25
			# 同单价档（弹族单价规则：口径族定价——m250 6.8 对齐 rifle 6、
			# 本枪 7.62 对齐 scarh/m14 8；机枪弹药经济靠 RESERVE 机枪档量
			# 240 发承载、单价不另抬档，qjb201 同法注记）——缺键则交易行
			# ③区购弹静默拒（buy_ammo 按表拦截），买枪无弹的经济漏洞
	"ar57": 4,   # 2026-11-27 商店枪 AR57：5.7×28mm 弹族与 p90 同单价档
			# （P90 弹匣/弹药通用是设定核心，弹族单价按口径族对齐 p90=4；
			# 缺键则交易行③区购弹静默拒（buy_ammo 按表拦截），买枪无弹
			# 的经济漏洞）
	"mk47": 6,   # 2026-12-06 商店枪 MK47：7.62×39mm 弹族与 akm 同单价档
			# （弹族单价规则：口径族定价——同弹同档 akm=6；缺键则交易行
			# ③区购弹静默拒（buy_ammo 按表拦截），买枪无弹的经济漏洞）
	"kc17": 6,   # 2026-12-24 商店枪 KC17：5.45×39mm 弹族与 an94 同单价档
			# （弹族单价规则：口径族定价——同弹同档 an94=6；缺键则交易行
			# ③区购弹静默拒（buy_ammo 按表拦截），买枪无弹的经济漏洞）
	"awm": 30,   # 2026-12-28 商店枪 AWM：.338 Lapua Magnum 与栓动狙击档
			# sniper 同单价档（弹族单价规则：口径族定价——两把都是栓动
			# 狙击马格农弹，同弹同档 sniper=30；缺键则交易行③区购弹
			# 静默拒（buy_ammo 按表拦截），买枪无弹的经济漏洞——
			# 2026-12-29 用户「awm 的子弹买不了」实锤，AWM 上册起就漏）
	"fs12": 15,   # 2026-12-28 商店枪 FS-12：12 号口径霰弹与 shotgun 同单价档
			# （弹族单价规则：口径族定价——同弹同档 shotgun=15；缺键则
			# 交易行③区购弹静默拒（buy_ammo 按表拦截），买枪无弹的
			# 经济漏洞）
}
## 大厅购买挡位（发数；B 键循环），总价 = 挡位 × 单价
const AMMO_TIERS := [30, 90, 300]

const DAILY_REWARD := 300    # 每日签到金额（₵；经济重定价后 1500→300，否则一天白送一把枪）

## ---- 三角洲式网格背包（2026-12-29 网格化改造，替代旧「件数上限 12」）----
## 物品占格 w×h（roll 产物统一 stamp_dims 盖章；容器内已摆放件另带 x/y 容器
## 本地坐标，入库 _norm_item 剥掉）。规格查表序：显式 w/h > LOOT_SIZES[name]
## > 1×1——钥匙卡/AI 随身枪等表外件一律 1×1。本期不做旋转（R 键留 P2）
const LOOT_SIZES := {
	# 白档全 1×1（变卖物 LOOT_NAMES[0]）
	"绷带": [1, 1], "润滑油罐": [1, 1], "废料零件": [1, 1], "旧手表": [1, 1],
	# 绿档
	"止痛药": [1, 1], "战术护目镜": [1, 1], "工具组": [2, 1], "罐头食品": [1, 1],
	# 蓝档
	"精密零件": [1, 1], "急救包": [2, 1], "军用电池": [1, 2], "夜视仪": [2, 2],
	# 紫档
	"军用电路板": [2, 2], "防弹插板": [1, 2], "加密硬盘": [1, 1], "狙击镜片": [1, 1],
	# 金档
	"金条": [1, 1], "名贵腕表": [1, 1], "显卡": [2, 2], "机密文件": [1, 2],
	# 红档
	"机械外骨骼": [3, 3], "原型芯片": [1, 1], "卫星通讯机": [2, 3],
	# 至臻档
	"至臻黑箱": [3, 3], "龙标藏品": [1, 1],
	# 局内物资 CONSUMABLES（止痛药与绿档变卖物同名同规格 1×1，一处两池共用）
	"医疗包": [1, 2], "护甲板": [1, 1], "弹药盒": [1, 1],
	"四级甲": [2, 2], "五级甲": [2, 2], "六级甲": [2, 2],
}
## 背包装备 6 档（交易行⑧区唯一购买入口；买断永久、阵亡不丢本体照 risers_owned
## 先例，只丢内容物；bp0 初始自带——4×3=12 格与旧「12 件上限」逐件 1×1 顺序
## 摆放严格等价，旧档无损迁移）。gw×gh=网格；price ₵（0=初始装备非卖）
const BACKPACKS := [
	{"id": "bp0", "name": "DG 运动背包", "gw": 4, "gh": 3, "price": 0},
	{"id": "bp1", "name": "轻型户外背包", "gw": 4, "gh": 4, "price": 6000},
	{"id": "bp2", "name": "GA 野战背包", "gw": 5, "gh": 4, "price": 14000},
	{"id": "bp3", "name": "战术登山包 D2", "gw": 4, "gh": 6, "price": 32000},
	{"id": "bp4", "name": "GT5 野战背包", "gw": 5, "gh": 6, "price": 75000},
	{"id": "bp5", "name": "重型登山包", "gw": 6, "gh": 6, "price": 160000},
]
## 胸挂 4 档（副容器：与背包分栏并列互不嵌套；rg0 初始自带 4×2=8 格——白挂
## 高 2 天然放不下 3×3/2×3 大件，买大挂是多格大件的第二收容位）
const RIGS := [
	{"id": "rg0", "name": "简易战术胸挂", "gw": 4, "gh": 2, "price": 0},
	{"id": "rg1", "name": "D3 通用战术胸挂", "gw": 4, "gh": 3, "price": 6500},
	{"id": "rg2", "name": "G01 战术弹挂", "gw": 5, "gh": 3, "price": 16000},
	{"id": "rg3", "name": "DRC 先进侦察胸挂", "gw": 5, "gh": 4, "price": 42000},
]
const DEFAULT_BACKPACK := "bp0"
const DEFAULT_RIG := "rg0"

## 背包装备档查表（池外 id 回 bp0——初始装备恒在，玩家不可能锁死无包状态）
static func backpack_by_id(id: String) -> Dictionary:
	for bp in BACKPACKS:
		if str((bp as Dictionary)["id"]) == id:
			return bp
	return BACKPACKS[0]


## 胸挂装备档查表（池外回 rg0，同 backpack_by_id）
static func rig_by_id(id: String) -> Dictionary:
	for rg in RIGS:
		if str((rg as Dictionary)["id"]) == id:
			return rg
	return RIGS[0]

## ---- 带入即风险（2026-10 改进方案第 1 节，用户定案「阵亡丢失随身装备」）----
## 出发时主副武器、其所装瞄具、所带备弹 = 局内装备：撤离带回，阵亡/放弃全丢；
## 侦察手枪永久（免费、不会丢），保证输光也能再出发；安全箱里的物品阵亡保留
const PERMANENT_GUN := "pistol"
const SECURE_BASE := 2                       # 安全箱初始格数
const SECURE_UP_PRICE := [4000, 10000]       # 扩容价：2→3 格 / 3→4 格（₵）
const SECURE_MAX := SECURE_BASE + 2          # 安全箱上限 4 格

## 安全箱格数 → 网格形状（cells==slots 恒等：2×1=2 / 3×1=3 / 2×2=4）。
## 格数扩容链（secure_up_price/buy_secure_upgrade）语义原封不动，只添形状
static func secure_dims(slots: int) -> Vector2i:
	if slots <= 2:
		return Vector2i(2, 1)
	if slots == 3:
		return Vector2i(3, 1)
	return Vector2i(2, 2)
## 中档出发装备参考价（M4A1 1,800 + 3.5× 光学镜 1,800 + 300 发 ×₵6）：
## 经济门槛 A = 中位局战利品 ÷ KIT_REF 落在 1.2–1.6
const KIT_REF := 5400
# static var（2026-10-27 定案）：测试/探针 _initialize 首行重定向到独立档
# （huodai_save_test/probe.json）——真实档结构性零接触。旧版 const + 测试
# 「删真实档→跑完写回测试态」直接毁实机进度（用户报告实锤，教训入册）
static var SAVE_PATH := "user://huodai_save.json"

## ---- 第三阶段：内容深度（2026-10 改进方案第 5/6 节）----
const RAID_TIME := 1500.0                       # 局时 25 分钟；超时未撤离 = 失踪（视同阵亡）
const DAM_OPEN_T := 720.0                       # 大坝撤离点 12 分钟后开放
const PAID_EXTRACT_POS := Vector3(-140.0, 0.0, -90.0)   # 西缘付费撤离（买通司机；行动边界 ±148 内）
const PAID_PRICE := 800                         # 付费撤离：撤离成功时从现金扣（不足不能用）
const LEVER_EXTRACT_POS := Vector3(135.0, 0.0, -10.0)   # 变电站东门拉闸撤离
const LEVER_POS := Vector3(124.6, 0.0, -19.0)   # 电闸：变电站主控楼内东墙
const LEVER_HOLD := 2.0                         # 按住 F 拉闸秒数
const LEVER_ALERT_R := 80.0                     # 拉闸动静惊动半径
## 每局启用概率（主撤离常开、大坝定时开；付费/拉闸按概率出现 → 每局撤离点组合不同）
const EXTRACT_ODDS := {"paid": 0.6, "lever": 0.6}
## 随机出生点（行动边界 ±148 内的四周空地 5 处，离最近巡逻点 ≥30 m，开局不会贴脸；
## 北缘是大坝坝体，不放出生点）
const SPAWN_POINTS := [Vector3(-138.0, 0.0, 138.0), Vector3(10.0, 0.0, 140.0),
	Vector3(140.0, 0.0, 95.0), Vector3(140.0, 0.0, -60.0), Vector3(-140.0, 0.0, -30.0)]

## ---- 合同系统（2026-10「更好玩」阶段 A）：局外目标层 ----
## 每日按日期种子发 3 张（CONTRACT_DAILY=3），撤离成功结算发奖金；阵亡不清进度
## （完成即锁定 paid，撤离时一并发放）。类型五类：
##   kill_boss 击杀首领 / kill 击杀 N 名敌人 / safe 搜 N 个保险箱 /
##   zone 在指定分区搜 N 个容器（zone=world.zone_at 值：center/dam/mid/wild）/
##   value 单局撤离带出战利品 ≥₵n（撤离时按包价值判定）
## 难度分档（easy/med/hard）只影响奖金档位，文案里不带档位词（玩家读任务不读档）
const CONTRACT_DAILY := 3
const CONTRACT_POOL := [
	{"id": "boss1", "type": "kill_boss", "n": 1, "diff": "hard", "reward": 2600,
		"title": "斩首行动", "desc": "击杀 1 名首领（每张图 2 名）"},
	{"id": "kill5", "type": "kill", "n": 5, "diff": "easy", "reward": 900,
		"title": "清场", "desc": "击杀 5 名敌人"},
	{"id": "kill12", "type": "kill", "n": 12, "diff": "med", "reward": 1800,
		"title": "大开杀戒", "desc": "击杀 12 名敌人"},
	{"id": "safe2", "type": "safe", "n": 2, "diff": "med", "reward": 1400,
		"title": "开锁匠", "desc": "搜索 2 个保险箱"},
	{"id": "safe4", "type": "safe", "n": 4, "diff": "hard", "reward": 2400,
		"title": "保险大盗", "desc": "搜索 4 个保险箱"},
	{"id": "zcenter", "type": "zone", "zone": "center", "n": 3, "diff": "hard", "reward": 2200,
		"title": "中心渗透", "desc": "在中心危险区搜索 3 个容器"},
	{"id": "zdam", "type": "zone", "zone": "dam", "n": 4, "diff": "med", "reward": 1500,
		"title": "坝区勘察", "desc": "在大坝带（航天基地为北部控制区）搜索 4 个容器"},
	{"id": "zmid", "type": "zone", "zone": "mid", "n": 4, "diff": "easy", "reward": 1000,
		"title": "过渡带扫荡", "desc": "在过渡带搜索 4 个容器"},
	{"id": "zwild", "type": "zone", "zone": "wild", "n": 4, "diff": "easy", "reward": 1000,
		"title": "荒野拾荒", "desc": "在荒野搜索 4 个容器"},
	{"id": "value6k", "type": "value", "n": 6000, "diff": "med", "reward": 1600,
		"title": "满载而归", "desc": "单局撤离带出战利品价值 ≥ ₵6,000"},
	{"id": "value15k", "type": "value", "n": 15000, "diff": "hard", "reward": 3000,
		"title": "豪取一台车", "desc": "单局撤离带出战利品价值 ≥ ₵15,000"},
	{"id": "value3k", "type": "value", "n": 3000, "diff": "easy", "reward": 800,
		"title": "小有收获", "desc": "单局撤离带出战利品价值 ≥ ₵3,000"},
]

## ---- 制式套（2026-12-31 用户「制式套规则看三角洲行动……从合同中获取」）----
## 三角洲「制式装备券」规则移植：新兵/标准/精锐/特种四档预组套（枪+弹种+甲+
## 医疗一次配齐）。出发花一张券 = 本局免钱借装：套内枪满备弹上场，自有配装/
## 现金/库存零动；阵亡套内装备蒸发（从未入仓），撤离套内枪归还系统不入枪册
## （租借制——否则每张合同白送一把枪，枪械经济崩）。券源 = 合同结算按难度
## 发放：easy→新兵 / med→标准 / hard→精锐 / 击杀首领合同→特种（特种唯一
## 来源）；每日合同 3 张 → 至多 3 券/日（三角洲同款每日节奏）
const OUTFIT_KITS := [
	{"id": "recruit", "name": "新兵制式套", "gun": "mk4", "ammo": "lv1", "armor": 1,
		"meds": {"pills": 1}, "desc": "MK4 · 1级弹 · 1级甲 · 止痛药×1"},
	{"id": "standard", "name": "标准制式套", "gun": "akm", "ammo": "lv2", "armor": 3,
		"meds": {"medkit": 1}, "desc": "AKM · 2级弹 · 3级甲 · 医疗包×1"},
	{"id": "elite", "name": "精锐制式套", "gun": "kc17", "ammo": "lv3", "armor": 4,
		"meds": {"medkit": 1, "pills": 1}, "desc": "KC17 · 3级弹 · 4级甲 · 医疗包+止痛药"},
	{"id": "special", "name": "特种制式套", "gun": "asval", "ammo": "lv4", "armor": 5,
		"meds": {"medkit": 2, "pills": 1}, "desc": "AS Val 消音 · 4级弹 · 5级甲 · 医疗包×2+止痛药"},
]

## 制式套定义查表（id → 条目；无则空字典）
static func kit_by_id(kid: String) -> Dictionary:
	for k in OUTFIT_KITS:
		if str(k["id"]) == kid:
			return k
	return {}

## ---- 钥匙锁房（2026-10「更好玩」阶段 B）----
## 三间上锁小屋（军火库=西仓库旁 / 档案室=游客中心门厅西 / 武器室=军营内院），
## 钥匙不进商店——每局 60% 概率在随机容器点位旁刷一把（拾取进背包，紫档 ₵800
## 可带走变卖），开锁消耗；房内容器开锁后才生成（不隔墙搜索）。door_facing =
## 门朝向（"E"/"W"/"S"），房 4×4m、门宽 1.6；containers = 开锁后生成
## [cls, 相对房心偏移(x,z)]
const TUNNEL_EXTRACT_POS := Vector3(-118.0, 0.0, -40.6)   # 军营北隧道口（常开撤离）
const LOCKS := [
	{"id": "armory", "room": "军火库", "key": "军火库钥匙", "cx": -43.0, "cz": -47.0,
		"door_facing": "E",
		"containers": [["safe", -0.8, -0.8], ["weapon", -0.8, 0.8]]},
	{"id": "archive", "room": "档案室", "key": "档案室钥匙", "cx": 73.5, "cz": 37.75,
		"door_facing": "W",
		"containers": [["safe", 0.8, -0.8], ["medical", 0.8, 0.8]]},
	{"id": "camp", "room": "军营武器室", "key": "军营钥匙", "cx": -103.0, "cz": -37.5,
		"door_facing": "S",
		"containers": [["safe", -0.8, 0.8], ["weapon", -0.8, -0.8]]},
]
const KEY_SPAWN_P := 0.6           # 每局每把钥匙的刷新概率
const KEY_VALUE := 800             # 钥匙价值（紫档可带走变卖）
const KEY_PRICE := 1500            # 商店钥匙售价（>变卖价 800：买了不用就是亏）
const KEY_STOCK_MAX := 2           # 每种钥匙库存上限（交易行购买；开局自动入包）
const LOCK_PROMPT_R := 3.4         # 门交互半径（距房心——门外站定距房心 ≈3m）

## ---- 昼夜/天气局变体（「更好玩」阶段 C）----
## 出发前 V 键选（缺省晴朗）：夜晚敌人视距 30→18m（夜战潜入）、雨天枪声警觉
## 60→36m（雨幕掩声）+ 雨粒子、浓雾全员视距 30→20m；夜/雾/雨战利品有品质
## 上浮（风险换回报——roll_loot 按 luck 概率 +1 档）。multiplier 语义：
## sun/amb/fog = 乘 OUTDOOR_* 常量；sight = 乘 HDSoldiers.VIEW_DIST；
## hear = 乘枪声传播半径；sun_rot_x 可选（太阳俯角覆写）
static var variant := "clear"
const RAID_VARIANTS := {
	"clear": {"name": "晴朗", "sun": 1.0, "amb": 1.0, "fog": 1.0,
		"sight": 1.0, "hear": 1.0, "luck": 0.0, "rain": false},
	"night": {"name": "夜晚", "sun": 0.16, "amb": 0.3, "fog": 1.5,
		"sight": 0.6, "hear": 1.0, "luck": 0.12, "rain": false,
		"sun_color": Color(0.55, 0.65, 1.0), "sun_rot_x": -14.0},
	"rain": {"name": "雨天", "sun": 0.5, "amb": 0.75, "fog": 2.4,
		"sight": 0.85, "hear": 0.6, "luck": 0.08, "rain": true,
		"sun_color": Color(0.7, 0.72, 0.78)},
	"fog": {"name": "浓雾", "sun": 0.65, "amb": 0.82, "fog": 6.0,
		"sight": 0.66, "hear": 1.0, "luck": 0.12, "rain": false,
		"sun_color": Color(0.85, 0.85, 0.88)},
}


## 当前变体参数读取（缺省晴朗：字段缺失/未知变体都回落 1.0/0.0 安全值）
static func v_f(key: String, fallback: float) -> float:
	var def: Dictionary = RAID_VARIANTS.get(variant, {})
	return float(def.get(key, fallback))


static func variant_name() -> String:
	return str(RAID_VARIANTS.get(variant, {}).get("name", "晴朗"))


## ---- 投掷物（「更好玩」阶段 D）：交易行③区购买 → 局内 7/8/9 键投掷 ----
## max = 单件携带上限（库存制：买了常驻，局内消耗、阵亡不丢——与极致备弹同经济观）
const THROWABLES := {
	"frag": {"name": "破片雷", "price": 600, "max": 3, "r": 7.0, "dmg": 130.0,
		"fuse": 0.9},
	# smoke r：烟雾云半径（视觉球 scale = r×0.55 + AI 遮挡球同径）——5.5 旧值
	# 视觉直径 ~6m 糊一脸（2027-01-01 用户「烟雾弹太大了」收 3.5，弹罐 13cm 不动）
	"smoke": {"name": "烟雾弹", "price": 300, "max": 2, "r": 3.5, "cloud_t": 12.0},
	"flash": {"name": "闪光弹", "price": 400, "max": 2, "r": 9.0, "blind_t": 2.5},
}
const THROW_KEYS := {"frag": KEY_7, "smoke": KEY_8, "flash": KEY_9}

## 局内物资：占背包格；局内按 3/4/5/6（或 Tab 背包「使用」）用掉；撤离带回按价值变卖
const CONSUMABLES := {
	"medkit": {"name": "医疗包", "icon": "医疗", "rarity": 1, "value": 180, "use_t": 3.0},
	"pills": {"name": "止痛药", "icon": "医疗", "rarity": 0, "value": 60, "use_t": 1.2},
	"plate": {"name": "护甲板", "icon": "防具", "rarity": 2, "value": 260, "use_t": 2.0},
	"ammo": {"name": "弹药盒", "icon": "弹药", "rarity": 0, "value": 90, "use_t": 1.5},
	# 高级护甲（2026-10-29 护甲机制）：使用=穿上（player.wear_armor）——
	# 4/5/6 级只从局内出（容器额外物资/精英/首领掉落）；1-3 级走交易行起始甲
	"armor4": {"name": "四级甲", "icon": "防具", "rarity": 4, "value": 3200, "use_t": 2.0},
	"armor5": {"name": "五级甲", "icon": "防具", "rarity": 5, "value": 6800, "use_t": 2.0},
	"armor6": {"name": "六级甲", "icon": "防具", "rarity": 6, "value": 12000, "use_t": 2.0},
}
const USE_KEYS := ["medkit", "pills", "plate", "ammo"]   # 键 3/4/5/6 依次对应
## 交易行医疗物资（2026-12-20 用户「为什么不能在交易行买血包/止痛」）：
## 购买价 ≈ 变卖价 2×；开局注入背包（带入即风险——钥匙卡同通道）；
## 库存上限每种 4（烂大街的止痛药贵到 120 也别囤一箱）
const CONSUMABLE_BUY := {"medkit": 360, "pills": 120, "plate": 520, "ammo": 180}
const CONSUMABLE_STOCK_MAX := 4
const MEDKIT_HEAL := 50.0          # 医疗包：读条 3 s 后回 50
const PILLS_HEAL := 20.0           # 止痛药：8 s 内缓回 20
const PILLS_TIME := 8.0
const PLATE_ARMOR := 50.0          # 护甲板：+50 护甲（上限 100）
const ARMOR_MAX := 100.0   # 旧常数（护甲板恢复参照；上限现随护甲等级走）
## ---- 护甲等级（2026-10-29 用户定案，照三角洲 1-6 级）----
## 护甲=装备物（CONSUMABLES armor2..armor6，Tab/数字键穿上）：穿上后
## player.armor 上限=该级耐久、armor_lv=等级。被击结算走穿透系数表
## （PEN_COEF：弹等级 vs 甲等级差 → 入肉倍率，三角洲实测 0/50/75/100%）+
## 甲伤（GUNS.ad）削甲；碎甲溢出按剩余比例 100% 入肉（三角洲公式简化版）
const ARMOR_CLASSES := {
	1: {"name": "一级甲", "dur": 30.0, "color": Color(0.75, 0.75, 0.75)},
	2: {"name": "二级甲", "dur": 45.0, "color": Color(0.5, 0.85, 0.5)},
	3: {"name": "三级甲", "dur": 60.0, "color": Color(0.4, 0.6, 1.0)},
	4: {"name": "四级甲", "dur": 80.0, "color": Color(0.75, 0.5, 1.0)},
	5: {"name": "五级甲", "dur": 100.0, "color": Color(1.0, 0.8, 0.35)},
	6: {"name": "六级甲", "dur": 130.0, "color": Color(1.0, 0.45, 0.3)},
}
## 穿透系数：弹等级 - 甲等级 → 入肉倍率（≥+2 与无甲部位 = 100%）
const PEN_COEF := {"-2": 0.0, "-1": 0.5, "0": 0.75, "1": 1.0, "2": 1.0}


## 穿透系数查表（pen=弹等级，alv=甲等级；alv<=0 = 无甲全额）
static func pen_coef(pen: int, alv: int) -> float:
	if alv <= 0:
		return 1.0
	var d := clampi(pen - alv, -2, 2)
	return float(PEN_COEF[str(d)])
const ARMOR_ABSORB := 0.6          # 护甲吸收 60% 伤害（吸多少扣多少护甲）
const AMMO_BOX_MAGS := 2           # 弹药盒：当前枪 +2 匣备弹

## 容器分类（改进方案第 5 节）：每个容器照旧出一件变卖物（保险箱搜 5 s、只出蓝色
## 及以上），另按 use_p 概率**额外**再出一件物资——武器箱多出弹药盒/护甲板、医疗箱
## 多出药品。物资是额外掉落、不顶替变卖物：经济门槛 A 不被稀释，背包也更快塞满，
## 逼出「用掉还是扔掉」的取舍
const CONTAINER_CLASS := {
	"weapon": {"name": "武器箱", "search": 1.8, "use_p": 0.45, "pool": [["ammo", 55], ["plate", 35], ["armor4", 10]]},
	"medical": {"name": "医疗箱", "search": 1.8, "use_p": 0.55, "pool": [["medkit", 45], ["pills", 55]]},
	"crate": {"name": "杂物箱", "search": 1.8, "use_p": 0.15,
		"pool": [["medkit", 24], ["pills", 24], ["plate", 22], ["ammo", 24], ["armor4", 6]]},
	"safe": {"name": "保险箱", "search": 5.0, "use_p": 0.0, "pool": [], "min_rarity": 2},
	# 首领保险柜（第四阶段）：首领守着，搜 6 s、只出红色及以上
	"vault": {"name": "首领保险柜", "search": 6.0, "use_p": 0.0, "pool": [], "min_rarity": 5},
	# 空投箱：搜 4 s、紫色及以上 + 必带一件护甲板/医疗包/弹药盒
	"airdrop": {"name": "空投箱", "search": 4.0, "use_p": 1.0, "min_rarity": 3,
		"pool": [["plate", 40], ["medkit", 40], ["ammo", 20]]},
	# 阵亡补给盒（2026-11-01 用户定案：小兵/首领阵亡原地出盒内含变卖物）：
	# 件数 rolls 与品质下限 min_r 由士兵档位注入（普通/搜刮 2 件、精英 3 绿+、
	# 首领 5 紫+）；搜 2 s
	"dropbox": {"name": "阵亡补给盒", "search": 2.0, "use_p": 0.0, "pool": [], "min_rarity": 0},
}

## ---- 第四阶段：敌人分级（改进方案第 3 节「普通兵、精英、首领」）----
## hp 生命；armor 护甲（身体中弹先吸 ENEMY_ARMOR_ABSORB，爆头无视护甲）；
## spread 散布倍率（越小越准）；dmg 伤害倍率；pause 射击间歇倍率；react 首发反应倍率
const ENEMY_TIERS := {
	# alv = 甲等级（2026-10-29 护甲机制）：玩家弹 pen 与之差查 PEN_COEF
	# pen = 该档敌人子弹的穿透等级（2026-11 合理性检查：旧版全员固定 2 级弹——玩家穿
	# 四级甲以上在甲碎之前入肉系数恒 0，插板续甲 = 对 AI 近乎无敌）
	"regular": {"name": "士兵", "hp": 100.0, "armor": 0.0, "alv": 0, "spread": 1.0, "dmg": 1.0, "pause": 1.0, "react": 1.0, "pen": 3},
	"elite": {"name": "精英", "hp": 100.0, "armor": 60.0, "alv": 4, "spread": 0.65, "dmg": 1.2, "pause": 0.8, "react": 0.7, "pen": 4},
	"boss": {"name": "首领", "hp": 260.0, "armor": 100.0, "alv": 5, "spread": 0.5, "dmg": 1.5, "pause": 0.65, "react": 0.5, "pen": 5},
	"scav": {"name": "搜刮者", "hp": 120.0, "armor": 40.0, "alv": 2, "spread": 0.8, "dmg": 1.1, "pause": 0.85, "react": 0.8, "pen": 3},
}
const ENEMY_ARMOR_ABSORB := 0.5   # 旧常数（保留兼容；新结算走 PEN_COEF+甲伤）
const ENEMY_GUN_AD := 40.0        # 敌方枪械甲伤（打玩家甲的削甲量，三角洲 5.56 档）
const ENEMY_GUN_PEN := 2          # 敌方弹穿透等级（普通弹）
const ELITE_ZONES := ["center", "dam"]   # 精英只在高价值区：同区巡逻点每 3 名第 2 名是精英
const ELITE_EVERY := 3
## 首领 ×2：守在首领保险柜旁（中心核心巷道 / 大坝坝底），不巡逻，搜索也不离家远；
## 阵亡必掉一件金色及以上
const BOSSES := [
	{"id": "center", "name": "军火商", "pos": Vector3(4.5, 0.0, -11.0), "vault": Vector3(2.0, 0.0, -10.0), "zone": "center"},
	{"id": "dam", "name": "坝区指挥官", "pos": Vector3(-17.0, 0.0, -104.0), "vault": Vector3(-20.0, 0.0, -104.0), "zone": "dam"},
]
const BOSS_LEASH := 18.0          # 首领离家上限（米）：追出这么远就回守
const BOSS_DROP_MIN := 4          # 首领掉落品质下限（金色）

## ---- AI 搜刮者小队（用户勾选「在单机里模拟其他玩家的压力」）----
## 2 支 × 3 人，开局从玩家以外的出生点进图：队长挑最近的未搜容器去搜（抢玩家的箱子），
## 队员跟随；搜够件数或到 18 分钟就去最近的撤离点撤走（带走战利品）。
## 三方混战：守军 ⇄ 搜刮者 ⇄ 玩家互相敌对；搜刮者阵亡掉落身上全部战利品
const SCAV_SQUADS := 2
const SCAV_SIZE := 3
const SCAV_PICKS := [3, 5]        # 每队搜够这么多件就撤（减员到只剩 1 人且有货也撤）
const SCAV_EXFIL_T := 1080.0      # 18 分钟后不管搜没搜够都撤
const SCAV_SEARCH_T := 3.5        # 搜一个箱子要站多久（保险箱 ×2）
const SCAV_STUCK_T := 25.0        # 一个箱子走了这么久还没到 = 卡路，换下一个
const NPC_DMG_MUL := 2.5          # 守军/搜刮者互射伤害倍率（否则互殴要打一分钟）

## ---- 局内事件：空投（改进方案第 6 节「第 10 分钟空投：烟雾信号 + 附近敌人增援」）----
const AIRDROP_T := 600.0
const AIRDROP_H := 80.0           # 投放高度（米）
const AIRDROP_FALL := 4.5         # 伞降速度（米/秒）→ 约 18 s 落地
## 落点候选（过渡区空地，探针实测四周 5 m 无障碍；每局随机一处）
const AIRDROP_POINTS := [Vector3(73.0, 0.0, 61.0), Vector3(-73.0, 0.0, 61.0),
	Vector3(-73.0, 0.0, -61.0), Vector3(73.0, 0.0, -61.0), Vector3(16.0, 0.0, 94.0),
	Vector3(-90.0, 0.0, -32.0)]
const REINFORCE_N := 3            # 空投增援人数（2 普通 + 1 精英）
const REINFORCE_DIST := 38.0      # 增援从落点外这么远处进场
const AIRDROP_ALERT_R := 70.0     # 落点这么远内的守军会赶过去
## 各分区容器分类权重（保险箱只放高价值区；荒野没有）
const CLASS_W := {
	"center": [["safe", 20], ["weapon", 25], ["medical", 20], ["crate", 35]],
	"dam": [["safe", 20], ["weapon", 25], ["medical", 20], ["crate", 35]],
	"mid": [["safe", 6], ["weapon", 25], ["medical", 25], ["crate", 44]],
	"wild": [["weapon", 20], ["medical", 25], ["crate", 55]],
}

## ---- 第四阶段：持续消耗（改进方案第 1/2/3 节：保险、枪械耐久维修、消音器）----
## 保险：出发前付所带装备价值的 30%；阵亡时每件（枪/镜/消音器/备弹）各按 50% 概率退回
const INSURE_RATE := 0.3
const INSURE_RETURN := 0.5
## 耐久：每发 -0.05（约 2,000 发打坏）；低于 60 散布/后坐逐步变大（0 时 ×1.6）；
## 低于 25 每发 4% 卡壳（0.9 s 打不响）。改枪台维修：满修 = 枪价 × 25%
const DUR_PER_SHOT := 0.05
const DUR_WORN := 60.0
const DUR_WORN_MUL := 0.6
const JAM_DUR := 25.0
const JAM_P := 0.04
const JAM_TIME := 0.9
const REPAIR_RATE := 0.25
const REPAIR_BASE_MIN := 400      # 枪价低于此（侦察手枪免费）按此价算维修费
## 消音器：按枪购买、可拆装；开枪惊动半径 60 → 20 m，代价伤害 ×0.92；霰弹枪不能装
const SUP_PRICE := 1200
const SUP_HEAR_R := 20.0
const SUP_DMG_MUL := 0.92
const SUP_BLOCK := ["shotgun", "asval"]   # 霰弹枪装不上；AS Val 自带一体消音器（再装一个只会白挨 ×0.92 伤害）

## ---- 第二张地图：航天基地（space；与零号大坝并存、出发可选、互不连通）----
## 方位沿用攻略罗盘语言换算到本工程坐标（北 = -Z 中控楼方向、南 = +Z 发射区、
## 东 = +X 工业带、西 = -X 水渠荒野）；数值为游戏坐标（BOUND ±148 内）。
## 出生 5 处全在图缘荒野（wild 投放带），离最近巡逻点 ≥30m（space 段回归钉死）
const SPACE_SPAWN_POINTS := [Vector3(0.0, 0.0, -142.0), Vector3(-138.0, 0.0, -110.0),
	Vector3(128.0, 0.0, -70.0), Vector3(-128.0, 0.0, 96.0), Vector3(136.0, 0.0, 100.0)]
## 空投落点候选（过渡区空地，避建筑/水道/管廊；每局随机一处）
const SPACE_AIRDROP_POINTS := [Vector3(44.0, 0.0, 44.0), Vector3(-40.0, 0.0, 58.0),
	Vector3(16.0, 0.0, 78.0), Vector3(-48.0, 0.0, -96.0), Vector3(46.0, 0.0, -70.0)]
## 首领 ×2（space 版）：总装厂长守主厂房保险柜（dam 带）· 发射指挥官守
## 发射坪保险柜（发射坪按高价值区落 center 分区）
const SPACE_BOSSES := [
	{"id": "plant", "name": "总装厂长", "pos": Vector3(88.0, 0.0, -40.0),
		"vault": Vector3(85.0, 0.0, -42.0), "zone": "dam"},
	{"id": "pad", "name": "发射指挥官", "pos": Vector3(12.0, 0.0, 110.0),
		"vault": Vector3(10.0, 0.0, 112.0), "zone": "center"},
]
## 撤离五处（槽位复用既有 extract 机制：main 常开 / dam 槽=12:00 定时 / paid 付费 /
## lever 拉闸 / tunnel 槽=常开第二点）——原型是直升机坪/丢包/事件撤离，
## 机制简化复用既有三型（切换架构见 hd_world.set_map）
const SPACE_EXTRACT_MAIN := Vector3(0.0, 0.0, -97.0)      # ①中控楼北门（出生侧常开）
const SPACE_EXTRACT_TIMED := Vector3(-46.0, 0.0, 114.0)   # ④火箭观景坪（12:00 后开放）
const SPACE_EXTRACT_PAID := Vector3(138.0, 0.0, 112.0)    # 绝密通道（东南角·付费）
const SPACE_EXTRACT_LEVER := Vector3(100.0, 0.0, 90.0)    # ③试车场尾门（拉闸后开放）
const SPACE_LEVER_POS := Vector3(70.0, 0.0, 66.0)         # 电闸：试车场中控室内
const SPACE_EXTRACT_DORM := Vector3(-117.0, 0.0, -75.0)   # ②宿舍停车场西门（常开）
## 地图显示名（大厅切换钮/开局简报/结算用）
const MAP_NAMES := {"dam": "零号大坝", "space": "航天基地"}

## 地图与分区（340m 见方；中心危险区半径 80m）
const MAP_HALF := 170.0
const DANGER_R := 80.0
const HALL_FLOOR_Y := -6.94             # 地下馆地坪（hd_world.HALL_FLOOR_Y 同源——hd_targets 假人落地用）
const HALL_CENTER := Vector3(1100.0, 0.0, 1100.0)   # 地下靶馆馆心（2026-10-31 用户定案「独立空间，不与任何地图连在一起」：馆体埋深 -6.94 挪出 ±170 图界与 300 大地之外，地表入口房/坡道/连廊全拆，进出只走大厅传送。2026-12-26 由 (600,600) 再挪 (1100,1100)：600,600 离图角 (170,170) 才 470m < 相机 far 600——大坝图高处能望见馆体外貌；挪后最近 ~1160m 全在远平面外，两图都看不见馆、馆内也看不见图）
## CQB 室内近战房（2026-12-26 用户「后面专门还有一个小房间，里面也有几个小人」）：
## 靶馆 +Z 后区东侧（相对馆心：x 7.6..12.4 / z 1.6..13.4，西墙居中门洞 2m 朝
## 射击线）——hd_world 按此建墙/顶/灯，hd_targets 在房内放 3 个面朝门口的假人
const CQB_X0 := 7.6
const CQB_X1 := 12.4
const CQB_Z0 := 1.6
const CQB_Z1 := 13.4
const CQB_DOOR_C := 6.0    # 门洞中心 z（相对馆心）
const CQB_DOOR_W := 2.0    # 门洞宽
const EXTRACT_POS := Vector3(128.0, 0.0, 24.0)    # 主撤离点
const DAM_EXTRACT_POS := Vector3(93.0, 0.0, -94.0)   # 第二撤离点（大坝撤离广场，与主撤离直线 122m）
const EXTRACT_R := 3.0                            # 撤离判定半径
const EXTRACT_HOLD := 5.0                         # 撤离读条秒数

## 按分区权重 roll 品质档（0..6）
static func roll_rarity(zone: String) -> int:
	var w: Array = RARITY_W.get(zone, RARITY_W["mid"])
	var total := 0
	for x in w:
		total += int(x)
	var r := randi() % total
	for i in w.size():
		r -= int(w[i])
		if r < 0:
			return i
	return 0

## 开箱 roll 一件变卖物：{uid,name,rarity,value,icon,w,h}（w/h 由 stamp_dims 按名盖章）
static func roll_loot(zone: String) -> Dictionary:
	var rid := roll_rarity(zone)
	# 天气局运气（阶段 C）：夜/雨/雾按 luck 概率品质 +1 档（风险换回报；晴朗 0）
	if randf() < v_f("luck", 0.0):
		rid = mini(rid + 1, RARITY.size() - 1)
	var tier: Array = LOOT_NAMES[rid]
	var pick: Array = tier[randi() % tier.size()]
	var rar: Dictionary = RARITY[rid]
	var value := randf_range(float(rar["vmin"]), float(rar["vmax"]))
	value = float(int(value))   # 整数取整（重定价后白色 20–50，按 10 取整只剩 4 个值）
	return stamp_dims({
		"uid": "%d_%d" % [Time.get_ticks_msec(), randi() % 1000000],
		"name": String(pick[0]), "icon": String(pick[1]),
		"rarity": rid, "value": value,
	})


## 加权表 [[key, w], ...] 按 rng（缺省全局随机）取一个 key
static func pick_weighted(table: Array, rng: RandomNumberGenerator = null) -> String:
	var total := 0
	for e in table:
		total += int(e[1])
	if total <= 0:
		return str(table[0][0]) if not table.is_empty() else ""
	var r := (rng.randi() if rng != null else randi()) % total
	for e in table:
		r -= int(e[1])
		if r < 0:
			return str(e[0])
	return str(table[0][0])


## 局内物资实物：{uid,name,icon,rarity,value,use,w,h}
static func make_consumable(kind: String) -> Dictionary:
	var c: Dictionary = CONSUMABLES.get(kind, CONSUMABLES["medkit"])
	return stamp_dims({
		"uid": "%d_%d" % [Time.get_ticks_msec(), randi() % 1000000],
		"name": str(c["name"]), "icon": str(c["icon"]), "rarity": int(c["rarity"]),
		"value": float(c["value"]), "use": kind,
	})


## 容器额外物资：按 use_p 掷一件（没掷中返回 {}）
static func roll_bonus(cls: String) -> Dictionary:
	var cc: Dictionary = CONTAINER_CLASS.get(cls, CONTAINER_CLASS["crate"])
	if (cc["pool"] as Array).is_empty() or randf() >= float(cc["use_p"]):
		return {}
	return make_consumable(pick_weighted(cc["pool"]))


## 按容器分类开箱的变卖物：保险箱品质下限蓝色，其余同分区 roll_loot
static func roll_container(cls: String, zone: String) -> Dictionary:
	var cc: Dictionary = CONTAINER_CLASS.get(cls, CONTAINER_CLASS["crate"])
	return roll_min(zone, int(cc.get("min_rarity", 0)))


## 品质下限 roll：分区权重里低于 min_r 的档位清零后重新归一（保险箱/首领掉落）
static func roll_min(zone: String, min_r: int) -> Dictionary:
	return roll_range(zone, min_r, 6)


## 品质区间 roll：分区权重里 [min_r, max_r] 之外的档位清零后重新归一
## （阵亡补给盒按敌人档位封顶：小兵一个盒子不能顶一整套装备）
static func roll_range(zone: String, min_r: int, max_r: int) -> Dictionary:
	if min_r <= 0 and max_r >= 6:
		return roll_loot(zone)
	var w: Array = (RARITY_W.get(zone, RARITY_W["mid"]) as Array).duplicate()
	for i in w.size():
		if i < min_r or i > max_r:
			w[i] = 0
	var total := 0
	for x in w:
		total += int(x)
	var rid := clampi(min_r, 0, 6)
	if total > 0:
		var r := randi() % total
		for i in w.size():
			r -= int(w[i])
			if r < 0:
				rid = i
				break
	var it := roll_loot(zone)
	var tier: Array = LOOT_NAMES[rid]
	var pick: Array = tier[randi() % tier.size()]
	var rar: Dictionary = RARITY[rid]
	it["rarity"] = rid
	it["name"] = String(pick[0])
	it["icon"] = String(pick[1])
	it["value"] = float(int(randf_range(float(rar["vmin"]), float(rar["vmax"]))))
	return stamp_dims(it)   # 换名后重盖：占格随新名走（roll_loot 初 roll 的 w/h 是旧名的）


## 图标归一化：空 → 默认徽标；旧档 emoji → 中文徽标；其余原样放行（已是徽标文字）
static func norm_icon(icon: String) -> String:
	var ic := icon.strip_edges()
	if ic == "":
		return ICON_DEFAULT
	return String(LEGACY_ICONS.get(ic, ic))


## ---- 占格数学（纯静态；三角洲式网格的唯一出处，hd_loot/hd_hud/迁移共用）----
## items 里每件为带 x/y（容器本地坐标）+ w/h 的 Dictionary；缺 x/y 的散件按
## (0,0) 计占格（保守不重叠——正常链路 try_add_*/transfer/place_item 恒盖章）

## 物品占格：显式 w/h > LOOT_SIZES[name] > 1×1（键值容错 int()，最小钳 1）
static func item_dims(it: Dictionary) -> Vector2i:
	if it.has("w") and it.has("h"):
		return Vector2i(maxi(1, int(it["w"])), maxi(1, int(it["h"])))
	var sz: Variant = LOOT_SIZES.get(str(it.get("name", "")), null)
	if sz != null:
		return Vector2i(maxi(1, int((sz as Array)[0])), maxi(1, int((sz as Array)[1])))
	return Vector2i(1, 1)


## roll 产物盖章：按名字查 LOOT_SIZES 写入 w/h 并返回原字典（链式）。
## 覆盖写——roll_range 换名后重盖，占格随新名走；表外名（钥匙/AI 随身枪）1×1
static func stamp_dims(it: Dictionary) -> Dictionary:
	var sz: Variant = LOOT_SIZES.get(str(it.get("name", "")), null)
	if sz != null:
		it["w"] = maxi(1, int((sz as Array)[0]))
		it["h"] = maxi(1, int((sz as Array)[1]))
	else:
		it["w"] = 1
		it["h"] = 1
	return it


## (x,y) 锚格摆 w×h 是否可行（越界 + 与 items 已摆放件矩形求交）
static func grid_fits_at(gw: int, gh: int, items: Array, x: int, y: int, w: int, h: int) -> bool:
	if x < 0 or y < 0 or x + w > gw or y + h > gh:
		return false
	for it in items:
		if typeof(it) != TYPE_DICTIONARY:
			continue
		var d := item_dims(it)
		var ix := maxi(0, int((it as Dictionary).get("x", 0)))
		var iy := maxi(0, int((it as Dictionary).get("y", 0)))
		if x < ix + d.x and ix < x + w and y < iy + d.y and iy < y + h:
			return false
	return true


## first-fit 找锚格（自上而下自左而右）→ {ok, x, y}；ok=false 时 x/y=-1
static func grid_place(gw: int, gh: int, items: Array, w: int, h: int) -> Dictionary:
	for y in maxi(0, gh - h + 1):
		for x in maxi(0, gw - w + 1):
			if grid_fits_at(gw, gh, items, x, y, w, h):
				return {"ok": true, "x": x, "y": y}
	return {"ok": false, "x": -1, "y": -1}


## w×h 还能否放进 items 占据后的余格
static func grid_can_fit(gw: int, gh: int, items: Array, w: int, h: int) -> bool:
	return bool(grid_place(gw, gh, items, w, h)["ok"])


## 移除 skip_idx 一件后 w×h 是否放得下（Tab 整理/拖放预检）
static func grid_removed_fit(gw: int, gh: int, items: Array, skip_idx: int, w: int, h: int) -> bool:
	var rest: Array = []
	for i in items.size():
		if i != skip_idx:
			rest.append(items[i])
	return grid_can_fit(gw, gh, rest, w, h)


## 已占格数（Σ 每件 w×h；非字典项跳过）
static func grid_used_cells(items: Array) -> int:
	var n := 0
	for it in items:
		if typeof(it) != TYPE_DICTIONARY:
			continue
		var d := item_dims(it)
		n += d.x * d.y
	return n


## 空余格数
static func grid_free_cells(gw: int, gh: int, items: Array) -> int:
	return maxi(0, gw * gh - grid_used_cells(items))


## 大厅/HUD 共用 UI 主题：中文字体链设为 default_font（default_font_size 一并给出），
## 挂到各自 UI 根 Control 的 theme 上，全部 Label/Button 继承；
## fallbacks 挂逐字回退链，主字体缺 ₵ 等符号字形时按序补
static func ui_theme() -> Theme:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(UI_FONT_NAMES)
	var fb := SystemFont.new()
	fb.font_names = PackedStringArray(UI_FONT_FALLBACK)
	var fbs: Array[Font] = [fb]
	sf.fallbacks = fbs
	var th := Theme.new()
	th.default_font = sf
	th.default_font_size = UI_FONT_SIZE
	return th
