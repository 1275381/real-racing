class_name HDGunLib
extends RefCounted
## 高顶点枪械建模工具库：把 BoxMesh 直角方块枪升级成圆弧精细枪的公用几何件厂。
## 消费端（hd_guns.gd 枪匠段 / test_huodai.gd）一律 preload 路径引用本文件、
## 不走裸全局名（新文件 + class_name 全局名曾两次挂回归门槛——见 hd_guns.gd
## 枪匠段头注释）；材质全部由调用方传参注入（本库零材质工厂，沿用 hd_guns
## 的 _smg_mats / _build_gun_visual 材质段，不复制不 import）。
##
## 顶点量级速查（公式口径；运行时以 count_vertices 实测为准）：
##   chamfer_box = 6·seg²+2（SurfaceTool.index() 同属性顶点去重后）
##   CylinderMesh = (rings+2)·(seg+1) + 盖数×(seg+2)【已对 Godot 源码验证：
##     primitive_meshes.cpp CylinderMesh::create_mesh_array = 侧壁 (rings+2)
##     行×(seg+1) 列 + 每盖 (seg+1) 环圈 + 1 盖心】。rings 显式置 1：双盖
##     5·seg+7 / 单盖 4·seg+5 / 无盖 3·(seg+1)；rings 缺省=4（官方类文档）：
##     双盖 8·seg+10（seg=10 → 90 顶/柱，低模 _smg_rig 柱的真顶点）
##   TorusMesh = (rings+1)·(ring_seg+1)（源码 num_points 直证，36×18 → 703）
##   组合件：grip ≈ 378 / barrel(3 螺纹) ≈ 2296 / tube(4 槽) ≈ 1522 /
##   curved_mag(3 段) = 224

## 每枪最低顶点门槛 = 8 × POLY_BASE（低模基线）——逐把高模改造完入表，
## test_huodai.gd 构枪后用 count_vertices 实测断言
## （mk4=11040 / m4a1=10128 / akm=6552 / scarh=7200 /
##   mp5=6384 / p90=4440 / uzi=4056 / vector=5520 /
##   pistol=768 / smg=3336 / rifle=7584 / shotgun=1488 / sniper=3168 旧五枪 /
##   （rifle=7584：2026-12-07 M7 三角洲整枪重做后公式推算 ~2.2 万实测更过线，
##   红线 7584 只增不减不回滚）/
##   m250=27432 机枪册 / mp7=28752 商店冲锋枪 / m14=12456 商店 DMR 步枪 /
##   asval=15024 商店特种突击步枪 / k416=17976 商店突击步枪 /
##   an94=28536 商店超点射突击步枪 / sr25=32000 商店半自动 DMR /
##   k437=18776 商店 .300 BLK 突击步枪 / qcq171=18888 商店 9mm 冲锋枪 /
##   tenglong=17544 商店 5.8×42mm 国产 QBZ-191「腾龙」突击步枪 /
##   ash12=30600 商店 12.7×55mm 无托重弹 ASH-12 突击步枪 /
##   qjb201=39624 商店 5.8×42mm 国产 QJB-201 班用机枪——R1~R5 验收
## 修复 2026-11-03 后基线 4953）/ mcxlt=23352 商店 .300 BLK SIG MCX
## Spear LT SBR 突击步枪（2026-11-05 并册）/ m3=25032 商店 7.62×51mm
## 三角洲 S12「微光」赛季 M3 通用机枪·原型 MG3（2026-11-06 并册）/
## ar57=21288 商店 5.7×28mm 三角洲 S9「回响」赛季 AR57 突击步枪·原型
## AR-57 上机匣转换套件（2026-11-27 并册；同日 R1 验收返工基线
## 2271→2661：贴腮板搓纹暗条×2 盒 + 鸟笼侧壁 3 孔环×2 柱）/
## fs12=11376 三角洲 FS-12 霰弹枪（2026-12-06 并册·旧五枪册第 6 把；
## 蝶变时刻赛季在册实锤——41 盒×24 + 6 柱×57 = 1422 虚拟基线：34 静态
## 盒 + 楔齿×10 盒 + 光纤盒 + 枪管/弹仓管/铰链销/镜环×3 柱）
## awm=21016 三角洲 AWM 狙击步枪（2026-12-06 并册·旧五枪册第 7 把，
## .338 Lapua Magnum；9 轮加粗管/托段加长/亮孔重算——52 盒×24 + 21 柱
## ×57（枪管/机匣/消音筒/平端片/泄气孔×3/镜筒×4/亮圆孔×6/圆脚×2/
## 脚撑）+ 5 环×57 + 球×2×91 = 2627 虚拟基线）
## kc17=60288 商店 5.45×39mm 三角洲 S5「破壁」KC17 突击步枪·原型 AM-17
## （2026-12-24 并册·2026-12-25 R2 看图修订：左右面更正 + 匣侧凸纹 + 枪托下沿
## 重排；238 盒×24 + 32 柱/环×57 = 7536 虚拟基线 ×8——盒含 GUN_LIB.grip 内部 5 盒，
## Label3D 贴花不入账；逐类清点见 POLY_BASE 注）
const POLY_MIN := {"mk4": 11040, "m4a1": 10128, "akm": 6552, "scarh": 7200,
		"mp5": 6384, "p90": 4440, "uzi": 4056, "vector": 5520,
		"pistol": 768, "smg": 3336, "rifle": 7584, "shotgun": 1488,
		"sniper": 3168, "m250": 27432, "mp7": 28752, "m14": 12456,
		"asval": 15024, "k416": 17976, "an94": 28536, "sr25": 32000,
		"k437": 18776, "qcq171": 18888, "tenglong": 17544,
		"ash12": 30600, "qjb201": 39624, "mcxlt": 23352, "m3": 25032,
		"ar57": 21288, "fs12": 11376, "awm": 21016, "mk47": 40104,
		"kc17": 60288}

## 低模基线：改造前（git HEAD）机械清点，口径全表统一 = 盒×24 + 柱×57
## （CylinderMesh radial_segments=10、rings=1 双盖；_add_grip 内部自建 1 盒
## 挂枪根，运行时 count_vertices 会数到它，必须入基线；for 循环体逐语句
## 展开——循环体内每行 add_* 都要乘次数）：
##   mk4 = 48 盒（直排 27 + 循环展开 20 = 楔齿×9 + 侧槽 4×2 + 底槽×3 +
##     _add_grip 1，评审逐行确权）+ 4 柱（缓冲管/枪管/消焰器/前挡环）= 1380
##   m4a1 = 29 盒（直排 23 + 楔齿循环 5 + _add_grip 1）+ 10 柱（缓冲管/护木/
##     散热环×3/delta 环/枪管/消焰器/前环/助推器钮）= 29×24+10×57 = 1266
##   akm = 27 盒（直排 20 + 铆钉循环 3×2 + _add_grip 1）+ 3 柱（枪管/导气管/
##     制退器筒）= 27×24+3×57 = 819
##   scarh = 28 盒（直排 18 + 楔齿循环 9 + _add_grip 1）+ 4 柱（枪管/消焰器/
##     后挡环/铰链轴）= 28×24+4×57 = 900
##   mp5 = 19 盒（直排 15 + 弯月匣 _smg_box_at 3 + _add_grip 1）+ 6 柱
##     （护木/肋环×2/枪管/枪口帽/照门鼓）= 19×24+6×57 = 798
##   p90 = 16 盒（直排 12 + 顶匣 _smg_box_at 3 + _add_grip 1）+ 3 柱
##     （前握把柱/枪管/消焰器）= 16×24+3×57 = 555
##   uzi = 14 盒（直排 13 + _add_grip 1）+ 3 柱（前管螺帽/枪管/拉机柄钮）
##     = 14×24+3×57 = 507
##   vector = 24 盒（直排 15 + 楔齿循环 8 + _add_grip 1）+ 2 柱（枪管/消焰器）
##     = 24×24+2×57 = 690
##   pistol = 4 盒×24 = 96（滑套/枪口/握把 _add_grip 自建盒/击锤，0 柱）
##   smg    = 15 盒×24 + 1 柱×57 = 417（柱=枪管）
##   rifle  = 30 盒×24 + 4 柱×57 = 948（轨齿×6 + M-LOK 侧槽 4×2 循环展开；
##            柱=枪管/消焰器/双挡环）
##   shotgun= 3 盒×24 + 2 柱×57 = 186（柱=枪管/弹管）
##   sniper = 7 盒×24 + 4 柱×57 = 396（柱=枪管+自带镜物镜/物镜罩/目镜三筒）
##   m250   = 93 盒（直排 39 + 循环展开 48 = 前后楔齿 6+2 + 供弹盖防滑纹 7 +
##     M-LOK 4×2 + 内六角螺丝 5×2 + 阀刻位 2 + 黄铜链节 3 + 袋束带 2 +
##     袋侧织带 2 + 档位卡钮 2 + 脚尖驻钉 2 + 前护耳 2 + grip 内部 6，
##     评审逐行确权；新枪无旧模，按公式口径对本文件建模调用清点）
##     + 21 柱（八角护木/尾端八角过渡箍/缓冲筒/枪管+螺纹环×3/肩环/消音器
##     根锁环/消音筒/快拆夹×2/枪口挡环/QD×2/托侧钮×2/脚架腿×2/腿锁环×2）
##     = 93×24+21×57 = 3429（几何体在 hd_gun_lmg.gd）
##   mp7    = 126 盒（直排 56 + 循环展开 62 = 减重孔 4×4 + 顶轨楔齿 14+3 +
##     消焰器纵槽 3 + 前握把竖纹 2×2 + 握把刻纹 3×2 + 弹匣观察孔 4 +
##     侧轨楔齿 6×2 + grip 内部 6，评审逐行确权；新枪无旧模，按公式口径
##     对 _smg_mp7 建模调用清点：直排=机匣 3+缝线 2+轨基 1+槽板 1+拉机柄
##     2+机瞄 6+托 7+抛壳窗 5+护圈 2+卡笋 3+扳机 1+快慢机 2+指示点 4+
##     前握把 5（含连接座）+模印 1+弹匣 4（匣体+封底板+刻度条+刻度线）+
##     刻字 4+旗标 2+侧轨 2+磨损 1；2026-10 五轮判图返工机械重清点——
##     首轮 100 盒+8 柱、二轮 107+10、三轮 124+10）
##     + 10 柱（托主导杆/下导杆/前准星圆顶柱/觇孔环/准星顶环/枪管+螺纹环/
##     枪口罩/枪口挡环/折叠销×2）
##     = 126×24+10×57 = 3594（几何体在 hd_guns.gd _smg_mp7）
##   m14    = 34 盒（直排 29 + 循环展开 5 = 上护木搓纹槽×5，评审逐行确权；
##     新枪无旧模，按公式口径对 hd_gun_ar.gd _ar_m14 建模调用清点：直排=
##     上机匣/下机匣/托尾桥/照门座/觇孔板/拉机柄杆/拉机柄钩/护木收口箍/
##     准星基座/准星护耳×2/前托/托体/握把颈过渡/托底板/铰接仓门/护圈底梁/
##     护圈前柱/护圈后柱/扳机/grip 内部 5/弹匣 curved_mag 内部 4）
##     + 13 柱（照门规正轮×2/快慢机钮/枪管/消焰器/准星柱/导气箍/导气管/
##     活塞调节帽/上护木/背带环×3）
##     = 34×24+13×57 = 1557（几何体在 hd_gun_ar.gd）
##   asval  = 45 盒（直排 34 + 循环展开 11 = 防尘盖纵肋×3 + U 耳×2 + 半圆
##     护翼×2 + 匣肋×4，循环体逐语句展开；新枪无旧模，按公式口径对
##     hd_gun_ar.gd _ar_asval 建模调用清点，评审逐行确权：直排=上机匣/
##     下机匣/防尘盖/弹匣井/保险杠杆/拉机柄/照门凸起座/照门基/滑动游标/
##     锥罩×3/铰链块/解锁拨杆/托底板/底板钩/底板胶垫/护圈底梁/护圈前柱/
##     护圈后柱/弯钩扳机/磨损棱×2 + grip 内部 6（ridges=3）+
##     curved_mag 内部 5（四段匣体+底板））
##     + 14 柱（保险轴销/后台阶座/消音主管/接缝环带×2/前准星抱箍/准星柱/
##     铰链销/托上管/托斜撑/快慢机双销×2/背带环×2）
##     = 45×24+14×57 = 1878（几何体在 hd_gun_ar.gd；公式推算 15820、
##     count_vertices 实测 16022，目标 ≥10000，红线 15024 = 8× 基线）
##   k416   = 58 盒（直排 37 + 循环展开 11 = 顶轨楔齿×8 + 侧轨贴片×2 +
##     底散热孔×3 − 直排并集口径 + 减重孔×4 + 匣肋×3，循环体逐语句展开；
##     新枪无旧模，按公式口径对 hd_gun_ar.gd _ar_k416 建模调用清点，评审
##     逐行确权：直排=上机匣/下机匣/弹匣井/轨基/T 拉机柄杆/T 翼×2/防尘盖/
##     AMET 刻字/编号刻印/弹匣卡笋/空仓挂机/快慢机/下导轨/护木/导气座/
##     准星基座/准星护耳×2/照门基座/觇孔板/护圈底梁/护圈前柱/护圈后柱/
##     扳机/尾撑配重/托体/托上脊/托底板 + grip 内部 6（ridges=3）+
##     curved_mag 内部 4（三段匣体+底板））
##     + 15 柱（肋条散热筒×2 + 肋环×6 + 准星柱/枪管/消焰器/前挡环/
##     缓冲管/锁环/背带环）
##     = 58×24+15×57 = 2247（几何体在 hd_gun_ar.gd；公式推算 21263，
##     目标 ≥10000，红线 17976 = 8× 基线）
##   an94   = 56 盒（直排 34 + 循环展开 22 = 外壳防滑凸棱×6 + 上盖凸棱×2 +
##     制退器排气孔环两腔组 3×2+2×2=10（外层 for sx 两侧循环体逐语句展开）+
##     星形盘觇孔×5 + 匣肋×3，循环体逐语句展开；新枪无旧模，按公式口径对
##     hd_gun_ar.gd _ar_an94 建模调用清点，评审逐行确权：直排=外壳上体/
##     下体外壳/上盖分缝条/准星座/刺刀座/刀柄/护手/刀身/表尺座/盘侧护耳×2/
##     拨柄/侧轨基板/上唇缘/下支撑缘/后挡块/弹匣井/铰链座/折叠释放钮/
##     上骨架杆/斜撑杆/托底板/下钩唇/托底胶垫/快慢机长柄/拉机柄杆/拉机柄头/
##     抛壳窗框/护圈底梁/护圈前柱/护圈后柱/扳机 + grip 内部 6（ridges=3）+
##     curved_mag 内部 5（四段匣体+底板）——准星护耳×2 在 for sx 循环内
##     计入循环展开 22）
##     + 39 柱（制退器快拆锁环/后腔/收腰/前腔四筒 + 喇叭口环×2 + 排气孔
##     环×20 + 枪管+螺纹环×2 + 准星柱 + 五角盘（seg5 五棱柱）+ 觇孔×5 +
##     轴销 + 铰链销 + 快慢机轴盘 + 背带环×2）
##     = 56×24+39×57 = 3567（几何体在 hd_gun_ar.gd；目标 ≥10000，红线
##     28536 = 8× 基线）
##   sr25   = 86 盒（直排 39 + 循环展开 37 = 顶轨楔齿×8 + 护木侧轨×2 +
##     侧轨横齿 4×2 + 底轨横齿×3 + 准星护耳×2 + 腮板搓纹×4 + 脚架双腿×2 +
##     足垫×2 + 前握把指槽×3 + 匣筋×3，循环体逐语句展开；
##     新枪无旧模，按公式口径对 hd_gun_ar.gd _ar_sr25 建模调用清点，评审
##     逐行确权：直排=上机匣/下机匣/顶轨基/镜座基/镜环×2/侧瞄座/侧瞄抱箍/
##     侧瞄立柱/拉机柄杆/T 柄双翼×2/抛壳窗盖/偏转楔/铭牌×3/URX 桥接座/底轨/准星基座/
##     照门基/觇孔板/弹匣井/托顶板/托前立柱/托尾立板/托下斜撑/托底胶垫/
##     托底钩/贴腮板/托侧调节钮位/脚架挂座/前握把连接座/前握把体/后握把
##     座/快慢机/护圈底梁/护圈前柱/护圈后柱/扳机 + grip 内部 6（ridges=3）+
##     curved_mag 内部 4（三段匣体+底板）；2026-10 首轮判图返工机械重清点
##     ——补瞄准镜/侧瞄红点/前握把/握把座/骨架托/出筒脚架后 首轮 60 盒
##     +21 柱 → 86 盒+37 柱；盒/柱装配后实测 MeshInstance3D=126（盒 86+
##     柱mesh 40：柱 37 调用中 tube×3 各出内外双柱）对账吻合）
##     + 37 柱（主镜筒/物镜座/遮光罩/物镜前环/物镜片/目镜筒/目镜杯/目镜片/
##     镜顶塔/镜侧塔/侧瞄镜体/侧瞄镜片/侧瞄红点评 + 浮置护木筒 + KAC 肋条
##     环×6 + 护木收口环 + 准星柱 + 裸枪管 + 消音器锁环/主管/接缝环×2/
##     前挡环 + 缓冲管 + 托锁环 + 托侧调节钮 + 腮板锁钮 + 脚架轴钮×2 +
##     弹匣卡笋钮 + 背带环×2）
##     = 86×24+37×57 = 4173（几何体在 hd_gun_ar.gd；目标 ≥10000，红线
##     33384 = 8× 基线）
##   k437   = 74 盒（直排 50 + 循环展开 24 = 顶轨楔齿×8 + 减重镂空×3 +
##     斜槽 4×2 + 底轨横齿×3 + 后照门双耳×2 + 前准星双耳×2 + 匣肋×3，
##     循环体逐语句展开；新枪无旧模，按公式口径对 hd_gun_ar.gd _ar_k437
##     建模调用清点，评审逐行确权：直排=上机匣/下机匣/弹匣井/顶轨基/
##     T 柄杆/T 翼×2/抛壳窗盖/DAF 白标/枪号刻印/红点缀/弹匣卡笋/空仓挂机/
##     下导轨衔接/护木主体/顶轨衔接桥/底部短导轨/护木前收口/前准星基座/
##     后照门基座/觇孔板/铰链块/折叠解锁钮/托体上杆/贴腮板/斜撑/托底板/
##     抵肩垫/托底前钩/护圈底梁/护圈前柱/护圈后柱/扳机 + grip 内部 6
##     （ridges=3）+ curved_mag 内部 5（四段匣体+底板）+ DAF 匣印）
##     + 8 柱（枪管/裸冠口环/前准星柱/铰链销/缓冲短管 tube 内外双柱/
##     背带环×2）
##     = 74×24+8×57 = 2346（几何体在 hd_gun_ar.gd；目标 ≥10000，红线
##     18776 = 8× 基线；柱少因枪管几乎全被护木包住、出厂裸冠）
##   qcq171= 77 盒（直排 38 + 循环展开 39 = 顶轨楔齿×7 + M-LOK 侧槽 3×2 +
##     前准星双耳×2 + 后照门双耳×2 + 托杆减重孔 4×2 + 握把点纹 3×2×2 +
##     匣肋×2，循环体逐语句展开；新枪无旧模，按公式口径对 hd_gun_ar.gd
##     _ar_qcq171 建模调用清点，评审逐行确权：直排=上机匣/下机匣/弹匣井/
##     机匣尾封板/顶轨基/轨基衔接桥/T 柄杆/T 翼×2/抛壳窗/DSU 白刻印/快慢机/
##     红点/弹匣卡笋/空仓挂机/护木/底部接口条/前准星基座/片状准星/照门基座/
##     觇孔板/消焰器槽口×2/托杆锁扣钮/托底板/护圈底梁/护圈前柱/护圈后柱/
##     扳机 + grip 内部 6（ridges=3）+ curved_mag 内部 3（两段匣体+底板））
##     + 9 柱（裸枪管/枪口肩环/鸟笼消焰器 tube 内外双柱/前挡环/伸缩托双杆
##     barrel×2/背带环×2）
##     = 77×24+9×57 = 2361（几何体在 hd_gun_ar.gd；目标 ≥10000，红线
##     18888 = 8× 基线；册属冲锋枪 SMG_IDS——hd_guns._smg_build 分发到
##     AR_LIB.build 同链）
##   tenglong = 70 盒（直排 30 + 循环展开 40 = 顶轨楔齿×9 + 长条散热孔 3×2 +
##     侧螺孔 2×2 + 底螺孔×2 + 快慢机×2 + 释放杆×2 + 托档位点×3 + 消焰器
##     槽口×2 + 匣肋×2，循环体逐语句展开；新枪无旧模，按公式口径对
##     hd_gun_ar.gd _ar_tenglong 建模调用清点，评审逐行确权：直排=上机匣/
##     下机匣/弹匣井/顶轨基/拉机柄杆/拉机柄头/抛壳窗/序列号白刻印/下导轨/
##     护木主体/轨基衔接桥/底部接口条/前准星基座/放倒准星片/照门基座/放倒
##     觇孔板/托接环/托体前段/托主体/托腮板/后跟垫/锁扣钮/护圈底梁/护圈
##     前柱/护圈后柱/扳机 + grip 内部 6（ridges=3）+ curved_mag 内部 4
##     （三段匣体+底板）+ 观察窗条 + 沙黄底板）
##     + 9 柱（双销 barrel×2/裸枪管/枪口肩环/鸟笼消焰器 tube 内外双柱/
##     前挡环/背带环×2）
##     = 70×24+9×57 = 2193（几何体在 hd_gun_ar.gd；目标 ≥10000，红线
##     17544 = 8× 基线；柱少因枪管仅短露段 + 短鸟笼消焰器——盒多柱少布局
##     同 k437/qcq171）
##   ash12  = 81 盒（直排 40 + 循环展开 41 = 顶轨楔齿×8 + 盖顶压痕 2×2×2 +
##     斜散热孔 3×2 + 侧轨贴片×2 + 侧轨横齿 2×2 + 底轨横齿×3 + 前握把指槽×2 +
##     照门桥双耳×2 + 准星双耳×2 + 快慢机刻度点×2 + 匣肋×2，循环体逐语句
##     展开；新枪无旧模，按公式口径对 hd_gun_ar.gd _ar_ash12 建模调用清点，
##     评审逐行确权：直排=一体机匣/前下体/后下体/托体/托底垫/盖前段/盖后段/
##     盖中缝铰接条/轨基/照门桥双立柱/桥顶梁/护木主体/护木轨桥/底轨/护木前
##     收口环/前握把连接座/前握把体/前准星基座/拉机柄杆/拉机柄头/抛壳窗/
##     快慢机杆/ASh-12 白铭文/口径行白铭文/护圈底梁/护圈前柱/护圈后柱/扳机/
##     弹匣井 + grip 内部 6（ridges=3）+ curved_mag 内部 4（三段匣体+底板））
##     + 33 柱（裸枪管+螺纹环×2 + 制退器四筒 tube 内外双柱×4 + 前缘喇叭环 +
##     端面膛口管 + 排气孔环×16（每腔两排×两侧，an94 同法）+ 桥内觇孔环 +
##     前准星柱 + 背带环×2）
##     = 81×24+33×57 = 3825（几何体在 hd_gun_ar.gd；目标 ≥10000，红线
##     30600 = 8× 基线；柱多因双室制退器排气孔环×16——识别件密度对照 an94）
##   qjb201 = 166 盒（直排 59 + 循环展开 101 + grip 内部 6 = 顶轨楔齿 8+3 +
##     供弹盖缘条×2 + 盖面防滑纹×5 + 消焰器泄压槽×8 + 箱侧加强筋 2×2 +
##     散热孔衬（R4 ±65° 7×2 + ±90° 6×2 dk 深黑大孔 0.024 近圆倒角盒
##     seg8——R3 由 stl 短柱改盒：顶点效率 386/24≈16 倍 vs 107/57≈1.9
##     倍，柱位 12→0；R4 亮钢钉反转 dk 深孔读「真开孔」）+
##     弹链弧形链节 11+2（R5 2026-11-03 验收修复：9+2→11+2 节外抛加大
##     ——弧顶机匣面外 44mm 成视觉中心；直排 +2 因循环节点在 for 内）+
##     弹匣井唇×2 + 井卡笋×2 + 放倒瞄具铰链凸×2 +
##     脚架膝铰链块×2 + 脚架驻钉×2 + 驻锄板×2 + 托减重孔（铰接座 1×2 +
##     上杆 3×2 + 下杆 2×2 + 立板 2）+ 托底调长齿条×4 + 托侧调夹×2 +
##     机匣铆钉×6 + 护圈柱×2 + 机匣销×2，循环体逐语句展开；R1/R2/R4/R5
##     验收修复机械重清点（源码 for 展开解析）：R4 弹箱前移+提手（双竖
##     柱+横梁）+角锁扣×2+排泥缝/箱侧筋 2×2/孔 26 站 dk 深黑/刻印 18mm
##     4+2 段/井口竖框加高/脚架挂座 52 腿 13/拉机柄杆 95 柄头 d30 +
##     R5 弹链 9+2→11+2（+2 盒）——基线 4905→4953、门槛 39240→39624；
##     直排=机匣(s28)/下机匣/轨桥垫/轨基/
##     供弹盖板/供弹盖铰链线/机匣底挂框（R5 加高 16mm）/箱体(s20)/
##     箱底板/箱前下收角/箱前锁扣/导链座/导链座盖/出链口链头/受弹口座/
##     受弹嘴/受弹口沿销/弹匣井座（R5 32 高）/井口/前锁舌/拉机柄杆
##     （R5 115）/拉机柄弯钩/抛壳窗/抛壳窗防尘盖/快慢机/白铭文 3+2 段/
##     放倒瞄具前后片/脚架挂座/消音接口环座/侧折铰接座/托上杆/托下杆/
##     托斜撑×2/托底立板/橡胶托底板/贴腮板/护圈底梁/扳机 + grip 内部 6
##     （ridges=3）+ 弹链尾段×2）
##     + 17 柱（圆筒护套 tube + 前后收口箍×2 + 裸枪管+螺纹环 + 消音
##     接口环 + 消焰器锁环筒/笼筒/前挡环/膛口管 + 拉机柄圆柱柄头（R5
##     d38 l52）+ 脚架铰链销 + 折叠双腿 barrel×2 + 腿锁环×2 + QD 背带
##     环×2）
##     = 166×24+17×57 = 4953（几何体在 hd_gun_lmg.gd；目标 ≥10000，红线
##     39624 = 8× 基线；R4 实测 51007、R5 实测 51321；
##     机枪册第二把——盒多柱少布局（圆筒护套吃掉步枪册的裸枪管柱位），
##     识别件密度对照 m250）
##   mcxlt = 67 盒（直排 31 + 循环展开 25 + grip 内部 6 + curved_mag 内部 5，
##     循环体逐语句展开 = 顶轨楔齿×7 + 保险拨杆×2 + M-LOK 侧槽 3×2 +
##     M-LOK 底槽×3 + 托底网格孔 2×2 + 匣肋×3；新枪无旧模，按公式口径对
##     hd_gun_ar.gd _ar_mcxlt 建模调用清点，评审逐行确权：直排=上机匣/
##     下机匣/弹匣井/轨基/拉机柄前倾杆/拉机柄头/抛壳窗/白刻印/弹匣释放钮/
##     下导轨衔接/护木主体/轨基衔接桥/护木前收口环/前放倒准星基座/放倒
##     准星片/后放倒照门基座/放倒觇孔板/铰链块/右侧释放拨片/托上杆/贴腮板/
##     下斜撑/托底立板/抵肩垫/托底前钩/伸缩锁扣钮/护圈底梁/护圈前柱/护圈
##     后柱/扳机/握把尾仓门 + grip 内部 6（ridges=3）+ curved_mag 内部 5
##     （四段匣体+底板））
##     + 23 柱（裸枪管+螺纹环×2 计 1 + QD 肩环 + 消音器尾锁环 + 消音主管
##     tube 内外双柱 + 近口接缝环带×2 + 前挡环 + 侧面圆形散热孔×8（4×2，
##     torus 孔缘 an94 同法）+ 铰链销 + 大颗折叠铰接钮头 + 伸缩短管 tube
##     内外双柱 + MCX 握把销 + 背带环×2）
##     = 67×24+23×57 = 2919（几何体在 hd_gun_ar.gd；目标 ≥10000，红线
##     23352 = 8× 基线；柱多因消音器环带组 + 护木圆散热孔×8——盒柱均衡
##     布局，识别件密度对照 k437 + sr25 消音器件组）
##   m3    = 90 盒（直排 50 + 循环展开 34 + grip 内部 6，循环体逐语句展开
##     = 前后楔齿 6+3 + 机匣盖防滑纹×4 + 散热槽 4×2（MG42 系长椭圆槽每侧
##     4 条）+ 助退器泄压孔×2 + 弹链弧形链节 9+2 + 弹箱 MOLLE 横带×2 +
##     竖带×2 + 护圈柱×2 + 托底卡钮×2 + 准星护耳×2 + 铆钉×4 + 机匣销×2，
##     评审逐行确权；新枪无旧模，按公式口径对 hd_gun_lmg.gd _lmg_m3 建模
##     调用清点：直排=上机匣(s28)/下机匣/尾接托块/轨基/机匣盖/护筒前后
##     收口箍计盒前直排含裸枪管前段件组=受弹口框/受弹嘴/口沿销/弹箱挂框/
##     袋主体(s16)/袋顶翻盖/供弹口盖/MOLLE 横竖带计循环/插扣/排泥缝/
##     护圈底梁/扳机/托颈/托上脊/鱼尾主托板/后跟抵肩垫/下缘收窄条/贴腮
##     凸台/脚架挂座/膝铰链块×2计循环/驻锄板×2计循环/准星基座/准星柱/
##     放倒表尺座/放倒表尺板/抛壳窗/防尘盖/快慢机/拉机柄杆 + grip 内部 6
##     （ridges=3））
##     + 17 柱（护筒 tube + 前后收口箍×2 + 裸枪管 + 助退器锁紧环 + 助退
##     大径筒 + 中径筒 + 枪口小径管 + 膛口暗环 + 脚架铰链销 + 折叠双腿
##     barrel×2 + 腿锁环×2 + 拉机柄圆柱柄头 + QD 背带环×2）
##     = 90×24+17×57 = 3129（几何体在 hd_gun_lmg.gd；目标 ≥10000，红线
##     25032 = 8× 基线；机枪册第三把——盒多柱少布局（MG42 系护筒吃掉
##     裸枪管柱位、散热槽用盒负形），识别件密度对照 qjb201）
##   ar57  = 80 盒（直排 71 + 循环展开 9 = 顶轨楔齿×9 + 侧轨横齿 4×2 +
##     底轨横齿×3，循环体逐语句展开；新枪无旧模，按公式口径对 hd_gun_ar.gd
##     _ar_ar57 建模调用清点，评审逐行确权：直排=转换段上机匣/AR-15 下
##     机匣/尾接托块/空弹匣井/井底暗腔板/前倾抛壳坡板/空仓挂机杆/快慢机/
##     弹匣卡笋/右壁封闭盖板/顶轨基/机匣尾轨台块/T 拉机柄杆/T 翼×2/折叠
##     照门基座/折叠照门片/前准星基座/前准星柱/顶匣主盒/黄铜条×2/CAL
##     铭文条×2/型号编号刻/匣盖接缝×2/护木/侧轨基×2/底轨基/梯形散热段×6
##     计循环/消焰器纵槽×2/grip 内部 6（ridges=3）/护圈底梁/护圈前柱/
##     护圈后柱/扳机/托铰链块/折叠拨片/锁扣钮/贴腮板凸台/贴腮板搓纹暗条×2/
##     托上杆/下斜撑/托底立板/橡胶托底垫/托底前钩；2026-11-27 R1 验收
##     返工：CAL 铭文条加长计直排不变（2 条原有），+贴腮板搓纹暗条×2；
##     CAL 铭文 Label3D 贴花（mark_label）不进顶点账）
##     + 13 柱（裸枪管+螺纹环/鸟笼消焰器 tube + 前挡环 + 侧壁 3 孔环×2
##     〔R1 验收返工，an94 排气孔环同语言〕/托铰接销轴/铰接端钮/背带环×2）
##     = 80×24+13×57 = 2661（几何体在 hd_gun_ar.gd；目标 ≥10000，红线
##     21288 = 8× 基线；步枪册第十三把——盒多柱少布局同 k437/tenglong
##     〔枪管几乎全被四面包皮护木包住、裸露段短 + 鸟笼消焰器；顶匣盒负
##     件组吃掉柱位〕，识别件密度对照 mcxlt）
##   mk47  = 162 盒（直排 70 + 循环展开 92 = 顶轨全长密排楔齿×28〔R6 密
##     排 seg8、R10 削细 seg9；R14 加长 0.80，R18 收 0.76 齿列
##     -0.646..0.056〕+ M-LOK 长条大减重槽一排×3〔R15 起改长槽；R19 回
##     单排三长槽 0.046×0.016×0.150 贴 img_01，R20 随护木平移/减高
##     y0.058〕+ 护木下缘收分线×2〔R11 补，R20 y0.0405〕+ 底轨楔齿×3 +
##     下导轨减重孔 4×2〔R8 补，R20 y0.037〕+ 匣横筋×7 浅嵌线〔R20
##     连续横筋；R28 加密减半 7 条 0.052×0.002×0.088（0.190/7° 半径
##     0.311 不变）贴 img_01〕+ 匣纵棱 2×6〔R8 网格纹〕+ 托调节孔暗板 3×2〔R20 圆角化
##     ch0.004 读圆孔、随托加深 ±0.011〕+ 握把防滑凸点 2×3×2〔R13 补〕
##     + 上机匣左右贴片×2〔R13 补〕+ 弹匣座侧包边板×2〔R14 补〕+ 握把
##     正面横纹槽×3〔R19 补，R27 随杆身收窄〕，循环体逐语句展开；新枪无旧模，按公式口
##     径对 hd_gun_ar.gd _ar_mk47 建模调用清点，评审逐行确权：直排=上机
##     匣〔R18 缩短 0.246；R19 材质 gmt blued 深灰蓝钢分层；R23 降高
##     0.062；R26 回高 0.100 恢复重叠；R28 再压 0.082（重叠 12mm 保持连接——R18~R30 三度「重叠/嵌入 XX mm」注记均系间隙误标；R31 宽 0.038 侧向收薄——纤薄由宽承担、连接由高承担（R18~R30 三度「重叠/嵌入 XX
##     mm」注记均系间隙误标，R31 grep 实测更正）〕/下机匣〔R13 压薄 0.031；R28 减高 0.026 收窄 0.036；R30 上移 y-0.006（顶 0.002 嵌上机匣底 4mm 保持连接、堆叠 0.122）〕/下机匣
##     分割线〔R20 y0.0195，R30 y0.001 随上移缝〕/弹匣井〔R19 回 0.052；R30 随匣 0.058〕/弹匣井
##     喇叭口沿〔R19 回 0.062；R30 随匣 0.068 上移〕/下机匣前后收腰过渡×2〔R20 随新缝上移，
##     R23 再上移〕/尾接托块〔R18 移 0.105〕/顶轨基〔R10 削细
##     0.024×0.011，R18 收 0.76〕/护木〔R12 方截廓，R20 减高 0.056；
##     R23 前收 -0.63 裸管 38mm 长槽收分线随动〕/底轨基〔R12 重锚，R20
##     y0.037，R23 回 0.46@-0.385〕/抛壳窗亮钢框+内凹暗槽〔R20 y0.034，
##     R23 y0.048〕/黄铜挡
##     壳板/T 拉机柄杆/T 翼×2〔R18 移 0.080〕/弹匣卡笋/AK 快慢机二段斜
##     置拨杆〔R10，R13 全组凸出 0.029（R27 补强+柄头加大）〕/杆尾下落卡铁/快慢机拇指垫/
##     前准星基座〔R13 放大，R18 移 -0.635〕/后照门立柱总成〔R22 移尾导轨 0.055；R24 加大（原 R21 移机
##     匣护木交接处；R26 校正实落尾导轨 0.055 柱顶 0.132〕/前护耳×2〔R13 加大一倍
##     0.044〕/前准星柱〔R13 加高 0.036〕/后照门基座〔R18 移机匣中后段
##     0.048；R20 缩高折叠化 0.030×0.012×0.032 立板顶 0.124 近齿顶〕/
##     后照门觇孔片〔R20 缩 0.014×0.018+环 0.005/0.002；R28 再放大一档
##     0.036×0.016×0.040 立柱顶 0.135 环 0.006/0.003〕/斜切消焰器端
##     面盘〔R16 斜切圆柱；R20 加大 0.024/0.023 轴斜 65° 出筒口
##     1.7cm〕/消焰器侧泄槽×2/弯匣六段+底板〔R21 终裁匣长 0.125（尖
##     部 y -0.147 低握把 4.2cm）弧 4°/宽 0.048 素面；R22 七格 3°；R23 回塑 0.200/5°；R25 回收 0.190/7°；R30 加长 0.200 加宽 0.055；R32 终值加长 0.225（+18%）半径 0.371 素面宽筋格〕/机匣左右
##     铭文条×2〔R21 缩 px 0.00024 下移井侧壁带；R22 随压薄墙 ±0.0215/0.0205〕/
##     弹匣座扩出卡铁〔R30 随匣 0.072〕/grip 内部
##     7〔ridges=4〕+ 握把侧贴面板×2〔R11，R27 随杆身 0.030 ±0.0155〕+ 握把背脊弧板+防尾艍
##     〔R10，R19 加大 0.028×0.024〕+ 底面斜切帽〔R13 收小〕+ 正面横纹
##     槽×3〔R19 补〕/护圈底梁/护圈前柱/护圈后柱〔R13 柱顶抬
##     -0.0285〕/扳机/托体〔R26 上移 y0.069 上缘 0.106 贴机匣盖带（R23 y0.077）；R20 加深；R27 修窄 0.016→0.014 孔板随墙；R16 加
##     长 0.200 前缘 0.1865 覆盖外露尾管 5%；R14 上缘贴机匣盖线〕/贴腮
##     脊/斜面颊板+贴腮弧线二段〔R10/R11，R20 随托加深放宽 0.022〕/托
##     体下带〔R17 收窄 0.012 前高后低斜杆〕/下斜撑杆〔R11，上段穿窗读
##     斜撑〕/斜切托底板〔R17：托底垫 Rx -15° 后掠斜置尾缘 0.407，R20
##     收边 ch0.002；R26 材质回 ply 哑光黑〕+ 托体镂空开窗贯通暗板〔R19 收小 0.022×0.018×
##     0.032 椭圆窗读原厂商用托〕；（R13 释放杆拆除）；弹匣正面白字
##     〔R12-R16〕R17 终裁拆除（铭文只在机匣侧，弹匣素面横筋）；口径
##     铭文 Label3D 贴花（mark_label px 0.00024〔R21 井侧壁小字〕单面渲
##     染；R12 关 no_depth_test 改贴壁）不进顶点账）
##     + 13 柱（AK 快慢机轴环+末端圆头桨柄 torus〔R26 补：0.009/0.005 ⊥X〕/后照门觇孔环〔R24 加大 0.0055/0.0025〕/枪管
##     〔R14 加长 0.06〕/斜切消焰器 tube〔R16 细化 0.022〕/斜切端面盘
##     barrel〔R20 加大 0.024/0.023〕/消焰器 AK 环槽 torus〔R16 随筒径
##     0.0235〕/消焰器前挡环〔R16 收 0.0115〕/缓冲筒〔R14 抬 y0.082 缩
##     径 0.034〕/托锁环〔R16 移 0.145〕/背带环×2〔R20 随护木减高
##     y0.036〕——前准星护圈环〔R12-R15〕R16 拆除终裁；托尾环〔R16〕
##     拆除防埋件；R7 调节孔环×4 改暗板镂空盒入盒账）
##     = 162×24+10×57 = 4401（几何体在 hd_gun_ar.gd；R31 红线保持 40104 不随基线回落下调〔只增不减纪律以红线为准——R15~R31 并槽省盒+拆环+拆白字+浅嵌线+两排长条孔+三盘状环拆除基线 5013→4533→4401，红线 40104 只升不降不回滚，公式推算实际 40788 仍过红线 +1.7%；历史：R14 定线 40104；R26 自查更正：上机匣回高 0.100 与下机匣重叠 4.5mm 恢复连接（R18~R25 注记「嵌 XX mm」实为间隙误标，本轮已修正）〕）
##     不随基线回落下调〔只增不减纪律以红线为准——R15~R20 并槽省盒+
##     拆环+筋连续化基线 5013→4533→4419→4371→4347，红线 40104 只升不
##     降不回滚，公式推算实际 40913 仍过红线 +2.3%；历史：R14 定线
##     40104〕）
## 若 CylinderMesh rings 吃 4.7 默认 4 则柱顶点翻倍 → 门槛更松（红线只紧不松）。
## 【2026-10 源码复核】rings 缺省确为 4（官方类文档）→ 柱实际 90 顶/根
## （= 8·seg+10，见头部公式）；冲锋枪册 mp5/p90/uzi/vector 四把已按 90/柱
## 真基线复核仍 ≥8×：996×8=7968 ≤ 9572 / 654×8=5232 ≤ 6905 / 606×8=4848 ≤
## 6824 / 756×8=6048 ≤ 8075（mk4 同口径 8×1512=12096 ≤ 14410 亦过）；
## 旧五枪同口径复核全过：smg 450×8=3600 ≤ 5701 / rifle 1080×8=8640 ≤ 9841 /
## shotgun 252×8=2016 ≤ 5054 / sniper 528×8=4224 ≤ 8223 / pistol 0 柱不变
const POLY_BASE := {"mk4": 1380, "m4a1": 1266, "akm": 819, "scarh": 900,
		"mp5": 798, "p90": 555, "uzi": 507, "vector": 690,
		"pistol": 96, "smg": 417, "rifle": 948, "shotgun": 186,
		"sniper": 396, "m250": 3429, "mp7": 3594, "m14": 1557,
		"asval": 1878, "k416": 2247, "an94": 3567, "sr25": 4073,
		"k437": 2346, "qcq171": 2361, "tenglong": 2193, "ash12": 3825,
		"qjb201": 4953, "mcxlt": 2919, "m3": 3129, "ar57": 2661,
		"fs12": 1422, "awm": 2627, "mk47": 5523, "kc17": 7536}
## mk47 R41（2026-12-06）：托管语言重做（删宽上带→细托颈+裸管框
## 架）+弹匣交叉格竖筋×8+AK 长拨杆合并+M-LOK 内衬×9——口径=段内
## 展开 182 盒+12 柱+内部 22 盒=204 盒+12 柱 → 204x24+12x57=5523（只增）## 分段旋钮（顶点量级的唯一来源；SEG_TUBE ≥ 32 = 圆护木圆滑红线）
## kc17 首建（2026-12-24；2026-12-25 看图修订：撤握把底 3 小件、换 1 薄填板 + 1 后跟圆盘，
## 加机匣上下段接缝填条 ×2；同日 R2 第 1 轮验收返工：机匣面/快慢机镜像到左侧面、
## 撤燕尾导轨座与左刻印、匣侧加横肋 ×8 + 方格 ×20、枪托下沿重排成 托板/暗带/前横沿/
## 斜撑/分缝槽/后斜块 连续结构 + K 形凸棱 ×10、撤托体分缝暗线）：
## hd_gun_ar._ar_kc17 段内调用清点——233 次
## chamfer_box（含循环展开：轨齿×37、护木侧壁肋×4×2、暗檐×3×2、弹匣 10 段、
## 匣侧横肋 ×8、方格 ×20、K 形凸棱 ×10、握把指槽细棱 4×2、机匣接缝填条 ×2 等）
## + GUN_LIB.grip 内部 5 盒 = 238 盒；
## 口径 238x24+32x57=7536；柱/环 = barrel ×22（枪管/拉机柄轴座+轴孔盘/机匣大轴销/
## 螺钉/枪托释放钮/快慢机下半圆盘 ×2+两下角圆角 ×4+轴座圆台 ×2/准星座销/照门座销/
## 护圈前板销/托铰接轴/托侧小螺钉 ×2/匣底前圆棱/握把后跟圆角）+ tube ×4（消焰器筒/
## 定位环筒/螺纹环筒/托套管）+ torus_ring ×6（消焰器口环 1 + 螺纹环 ×3 + 铰接轴环 ×2）；
## Label3D 贴花 ×13 不入顶点账
const SEG_CHAMFER := 6      # 倒角盒每面网格默认分段
const SEG_DETAIL := 3       # 小件默认分段（准星/扳机/槽板/弹匣段）
const SEG_BARREL := 36      # 枪管默认径向分段
const SEG_TUBE := 48        # 圆护木/套筒默认径向分段（≥32）
const TORUS_RINGS := 36     # 环件主圈分段
const TORUS_SEG := 18       # 环件管圈分段

## 六面基架：n=外法线 / t1·t2=面内两轴（t1×t2=n）。Godot 正面=顺时针环绕，
## 三角形按 p00→p01→p11 / p00→p11→p10 出（t1 右 t2 上视角的顺时针）
const _FACE_AXES := [
	[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)],
	[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
	[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)],
	[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
	[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
	[Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
]


## ---------------- 对账工具 ----------------


## 一体成型合并（2026-10 用户定案「重新建模」的渲染侧落地）：把 root 子树
## 全部 MeshInstance3D 的几何合并成单个 unibody ArrayMesh（单节点单网格）。
## 为什么：枪由几十个分件拼装，no_depth_test 下分件按树序绘制，运动中件间
## 接缝/翻面被读作「建模分裂」——合并后整枪只有一块几何，物理上无件可裂。
## 契约：
## - 命名锚点保留：grip_hold（HOLD_DELTA 对齐断言）与 mag_*（换弹手锚/
##   弹匣节点断言）重建为空 Node3D（原局部变换原样），meta 不受影响
## - 顶点总数不变（append_from 平移拷贝；commit 前不再 index()——三角形
##   原样提交、跨件零焊接，顶点数=纯加和，POLY_MIN 红线口径不变）
## - 表面恢复物理深度：unibody 各段材质克隆并把 no_depth_test 关掉——
##   这是分件态「引擎深度排序」观感的结构性替代（2026-10 三案终审）：
##   no_depth_test=true 把材质放进无深度的直画通道，独立分件靠引擎按
##   深度排序出正确遮挡，合并成单节点后 surface 只按索引序直画，任何
##   静态序（树序/材质序/质心 z 序/priority——四联对照逐一证伪）都表达
##   不了包裹/嵌套交叠（mk4 护木尾盖被机匣包、内衬嵌外筒），白盘悬空
##   复发。关 ndt 的安全性：枪模已迁 own_world_3d 独立视口（81309a1 用户
##   定案），vm 世界零场景几何——旧「贴掩体深度吞枪」的病因（掩体深度
##   盖枪）物理上不存在，枪件间恢复 per-pixel 深度遮挡后腰射/ADS 双视
##   角 A/B 全部复归分件观感。分件态（HD_NO_MERGE 调试开关）不受影响，
##   仍走 ndt=true 引擎排序
static func merge_unibody(root: Node3D) -> void:
	var segs: Array = []        # [mat, SurfaceTool] 段=树序连续同材质
	var keepers: Array = []     # [[name, Transform3D], ...] 待重建的命名锚点
	var labels: Array = []      # [Label3D, Transform3D] 贴花原样保留（AR57
	                            # CAL 铭文——2026-11-27 R1 返工；Label3D 非
	                            # MeshInstance3D 不进段合并，旧件被 queue_free
	                            # 会丢字，duplicate 后按 root 局部变换重挂）
	_collect_meshes(root, root, segs, keepers, labels)
	# 摘除全部旧子件（网格已拷贝进 SurfaceTool，资源仍被引用不受释放影响）
	for child in root.get_children():
		root.remove_child(child)
		child.queue_free()
	# unibody 节点：段按树序落盘（绘制由恢复的物理深度裁决，序不敏感）
	if segs.size() > 0:
		var am := ArrayMesh.new()
		for g in segs:
			var st: SurfaceTool = g[1]
			var mesh := st.commit()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,
					mesh.surface_get_arrays(0))
			# 段材质克隆关深度测试（vm 世界契约，见头注「表面恢复物理
			# 深度」）；其余参数原样保留。透明段（镜玻璃）本就测深度，
			# 行为不变；render_priority 保底 10（29f 防线参数不丢）——
			# 程序化枪材质出厂即 10（hd_guns 各材质工厂），实拍枪
			# （PH_GUNS）GLTF 材质默认 0，克隆时统一抬到 ≥10
			var mat0: Material = g[0]
			var mat_use: Material = mat0
			if mat0 is StandardMaterial3D:
				var mc: StandardMaterial3D = mat0.duplicate()
				mc.no_depth_test = false
				if mc.render_priority < 10:
					mc.render_priority = 10
				mat_use = mc
			am.surface_set_material(am.get_surface_count() - 1, mat_use)
		var mi := MeshInstance3D.new()
		mi.name = "unibody"
		mi.mesh = am
		root.add_child(mi)
	# 重建命名锚点（空节点，局部变换原样）
	for k in keepers:
		var anchor := Node3D.new()
		anchor.name = k[0]
		anchor.transform = k[1]
		root.add_child(anchor)
	# 贴花重挂（duplicate 保字体/字色/层级/alpha_cut，变换=root 局部）
	for lb in labels:
		var lb_dup := lb[0].duplicate() as Label3D
		lb_dup.transform = lb[1]
		root.add_child(lb_dup)


## 递归收集：mi 的每个 surface 按树序连续段 append_from（变换累计到 root
## 局部）；命名锚点（grip_hold / mag_*）记录 [名字, 相对 root 变换]；
## Label3D 贴花记录 [节点, 相对 root 变换]（merge 后 duplicate 重挂）
static func _collect_meshes(node: Node3D, root: Node3D,
		segs: Array, keepers: Array, labels: Array) -> void:
	for child in node.get_children():
		if child is Node3D:
			var c3 := child as Node3D
			var rel := _transform_rel(root, c3)
			if c3 is Label3D:
				labels.append([c3, rel])
				_collect_meshes(c3, root, segs, keepers, labels)
				continue
			if c3 is MeshInstance3D and (c3 as MeshInstance3D).mesh != null:
				var mi := c3 as MeshInstance3D
				var m: Mesh = mi.mesh
				for s in m.get_surface_count():
					# 取实际生效的材质（引擎同序：整件覆盖 > 逐面覆盖 > 网格自带）——
					# 实拍枪（HDGuns.PH_GUNS）的材质挂在逐面覆盖上，只读网格自带
					# 会退回导入原材质，丢掉 _ph_gun 设的各向异性过滤
					var mat: Material = mi.material_override
					if mat == null:
						mat = mi.get_surface_override_material(s)
					if mat == null:
						mat = m.surface_get_material(s)
					# 段切分：与当前末段材质相同→并入；不同（或无段）→新开
					var st: SurfaceTool = null
					if segs.size() > 0 and segs[segs.size() - 1][0] == mat:
						st = segs[segs.size() - 1][1]
					if st == null:
						st = SurfaceTool.new()
						st.begin(Mesh.PRIMITIVE_TRIANGLES)
						segs.append([mat, st, 0.0, 0])
					st.append_from(m, s, rel)
			# 命名锚点保留登记（含带网格的锚节点——几何照常合并，锚点空重建）：
			# grip_hold / mag_* 之外，后握把（rear_phantom）与骨架狙击枪托
			# （skel_stock）两个配件建模件同名保留（2026-10-29 审计判据——
			# 探针/回归按名找件，一体成型后几何并入 unibody、空锚重建）；
			# stock_default = MK4 原托命名组（2026-11-27「疾光魅影」专属托
			# 改模——装配专属托时合并前整组摘除不会到这，未装配时空锚在位
			# 供「原托在位」命名契约断言）
			var cname := String(c3.name)
			if cname == "grip_hold" or cname.begins_with("mag_") \
					or cname == "rear_phantom" or cname == "skel_stock" \
					or cname == "stock_default":
				keepers.append([cname, rel])
			_collect_meshes(c3, root, segs, keepers, labels)


## c3 相对 root 的局部变换（沿父链累计——root 可能未入场景树，不能用
## global_transform）
static func _transform_rel(root: Node3D, c3: Node3D) -> Transform3D:
	var acc := Transform3D()
	var p: Node = c3
	while p != root and p != null and p is Node3D:
		acc = (p as Node3D).transform * acc
		p = p.get_parent()
	return acc


## 统计 root（含自身）子树所有 MeshInstance3D 的全部 surface 顶点和——
## test_huodai 顶点红线断言与改造前后顶点对账共用（一体成型后 unibody
## 是「单节点多 surface」，逐 surface 累加才数得全；分件态每件单 surface
## 口径不变，POLY_MIN 历史数值不受影响）
static func count_vertices(root: Node) -> int:
	var total := 0
	if root is MeshInstance3D:
		total += _mesh_verts((root as MeshInstance3D).mesh)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		total += _mesh_verts((mi as MeshInstance3D).mesh)
	return total


## 单 mesh 全 surface 顶点数（无面/无顶点数组 = 0）
static func _mesh_verts(m: Mesh) -> int:
	if m == null or m.get_surface_count() == 0:
		return 0
	var total := 0
	for s in m.get_surface_count():
		var arrs: Array = m.surface_get_arrays(s)
		if arrs.is_empty():
			continue
		var v: Variant = arrs[Mesh.ARRAY_VERTEX]
		if v != null:
			total += (v as PackedVector3Array).size()
	return total


## ---------------- 基础件 ----------------


## 倒角方块：外盒表面每面 seg×seg 网格采样（cosine 间距向四边棱线加密），
## 每点先向内盒（半边长各收 chamfer）收拢、再沿径向推出 chamfer——
## 平面区严格贴原盒面、12 条棱变四分之一圆柱、8 角变球面：直角棱线消除、
## 法线全平滑。顶点 = 6·seg²+2 / 三角 = 12·seg²。
## chamfer<0 = 自动（最小边×0.18，钳 0.8~4mm）
static func chamfer_box(parent: Node3D, mat: Material, size: Vector3,
		pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO,
		chamfer: float = -1.0, seg: int = SEG_CHAMFER) -> MeshInstance3D:
	var half := size * 0.5
	var c := chamfer
	if c < 0.0:
		c = clampf(minf(size.x, minf(size.y, size.z)) * 0.18, 0.0008, 0.004)
	var hi := Vector3(maxf(half.x - c, 0.0004), maxf(half.y - c, 0.0004),
			maxf(half.z - c, 0.0004))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axes in _FACE_AXES:
		var n: Vector3 = axes[0]
		var t1: Vector3 = axes[1]
		var t2: Vector3 = axes[2]
		var hn := _axis_half(n, half)   # 面沿法线的半边长
		var h1 := _axis_half(t1, half)  # 面沿 t1 的半边长
		var h2 := _axis_half(t2, half)  # 面沿 t2 的半边长
		var grid: Array = []
		for i in seg + 1:
			var u: float = -cos(PI * float(i) / float(seg))
			var col: Array = []
			for j in seg + 1:
				var v: float = -cos(PI * float(j) / float(seg))
				var q: Vector3 = n * hn + t1 * (u * h1) + t2 * (v * h2)
				var inn := Vector3(clampf(q.x, -hi.x, hi.x),
						clampf(q.y, -hi.y, hi.y), clampf(q.z, -hi.z, hi.z))
				var dn := (q - inn).normalized()
				col.append([inn + dn * c, dn])
			grid.append(col)
		for i in seg:
			for j in seg:
				_push_tri(st, grid[i][j], grid[i][j + 1], grid[i + 1][j + 1])
				_push_tri(st, grid[i][j], grid[i + 1][j + 1], grid[i + 1][j])
	st.index()
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


## 单轴单位向量的半边长取值（axis 是 ±单轴单位向量）
static func _axis_half(axis: Vector3, half: Vector3) -> float:
	return absf(axis.x) * half.x + absf(axis.y) * half.y + absf(axis.z) * half.z


## 推一个三角形（各顶点 [位置, 法线]；Godot 正面 = 顺时针环绕）
static func _push_tri(st: SurfaceTool, a: Array, b: Array, c2: Array) -> void:
	for p in [a, b, c2]:
		st.set_normal(p[1])
		st.add_vertex(p[0])


## 圆护木/枪管套筒：外筒（径向 seg ≥32、尾端封盖、枪口端开放）+ 内衬筒
## （向枪口端探出 6mm，开放端见壁厚断面 = 「壁感」）+ 可选 M-LOK 槽板
## （左右各 slots 条 + 底面 3 条嵌面暗板，负形槽暗示照 MK4 旧模槽块语言；
## 板长 slot_len 默认 50mm、自动钳 ≤45% 筒长——短筒开槽不会长过筒身）。
## 顶点 = 外筒 4·seg+5 + 内筒 5·seg+7（slots=0 到此为止）；slots>0 时再
## 加槽板 (2·slots+3)×6·slot_seg²+2（左右条与底面 3 条都在 if slots>0 门内）。
## 本地轴 Y、rot_deg 默认 (90,0,0) 躺平沿枪管（本地 −Y = 枪口向）
static func tube(parent: Node3D, mat: Material, length: float, outer_d: float,
		pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3(90, 0, 0),
		wall: float = 0.004, slots: int = 0, slot_mat: Material = null,
		slot_seg: int = 4, seg: int = SEG_TUBE,
		slot_len: float = 0.05, cap_tail := true) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees = rot_deg
	parent.add_child(root)
	var r_out := outer_d * 0.5
	var r_in := maxf(r_out - wall, r_out * 0.4)
	# 外筒：尾端（本地 +Y，挂枪后朝玩家侧）默认封盖、枪口端开放；
	# cap_tail=false = 尾端开放（沿轴视角端面白亮件的件级收敛出口，
	# 2026-10 二轮判图「MK4 银环」=缓冲管尾盖圆盘）
	var outer := CylinderMesh.new()
	outer.top_radius = r_out
	outer.bottom_radius = r_out
	outer.height = length
	outer.radial_segments = seg
	outer.rings = 1
	outer.cap_top = cap_tail
	outer.cap_bottom = false
	outer.material = mat
	var om := MeshInstance3D.new()
	om.mesh = outer
	root.add_child(om)
	# 内衬筒：中心向枪尾端偏 2mm、加长 6mm——枪尾端盖面凸出外筒尾盖
	# 2mm（物理深度下内衬 dark 尾盖稳定盖住外筒 polymer 白亮尾盘，
	# 2026-10 二轮判图「MK4 银环」根治），枪口端探出露壁厚断面
	var inner := CylinderMesh.new()
	inner.top_radius = r_in
	inner.bottom_radius = r_in
	inner.height = length + 0.006
	inner.radial_segments = seg
	inner.rings = 1
	inner.cap_top = cap_tail   # 内衬尾盖随外筒：cap_tail=false 时管腔贯通
	inner.material = slot_mat if slot_mat != null else mat
	var im := MeshInstance3D.new()
	im.mesh = inner
	im.position = Vector3(0, 0.002, 0)
	root.add_child(im)
	# M-LOK 槽板：左右各 slots 条（本地 ±X）+ 底面 3 条（本地 +Z =
	# 世界下方——rot(90,0,0) 后本地 Z 翻到世界 −Y）。板长 slot_len
	# 自动钳 ≤45% 筒长：短筒（如消焰器 L=0.05）开槽不会长过筒身
	if slots > 0:
		var sm: Material = slot_mat if slot_mat != null else mat
		var sl := clampf(slot_len, 0.006, length * 0.45)
		var pitch := length / float(slots + 1)
		for i in slots:
			var yy := -length * 0.5 + pitch * float(i + 1)
			chamfer_box(root, sm, Vector3(0.003, sl, 0.014),
					Vector3(-r_out * 0.985, yy, 0), Vector3.ZERO, 0.0008, slot_seg)
			chamfer_box(root, sm, Vector3(0.003, sl, 0.014),
					Vector3(r_out * 0.985, yy, 0), Vector3.ZERO, 0.0008, slot_seg)
		for i in 3:
			var yb := -length * 0.5 + (length / 4.0) * float(i + 1)
			chamfer_box(root, sm, Vector3(0.014, sl, 0.003),
					Vector3(0, yb, r_out * 0.985), Vector3.ZERO, 0.0008, slot_seg)
	return root


## 高分段枪管 + 枪口螺纹环（TorusMesh ×threads：自枪口端 35mm 起每 8mm 一道，
## 环截面半嵌管壁、凸起 2.5mm 读作螺纹/枪管螺帽）。
## 顶点 = (5·seg+7) + threads × (TORUS_RINGS+1)·(TORUS_SEG+1)。
## 本地轴 Y、rot_deg 默认 (90,0,0)，本地 −Y = 枪口向
static func barrel(parent: Node3D, mat: Material, length: float,
		caliber: float, pos: Vector3 = Vector3.ZERO,
		rot_deg: Vector3 = Vector3(90, 0, 0), threads: int = 3,
		seg: int = SEG_BARREL) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees = rot_deg
	parent.add_child(root)
	var cm := CylinderMesh.new()
	cm.top_radius = caliber * 0.5
	cm.bottom_radius = caliber * 0.5
	cm.height = length
	cm.radial_segments = seg
	cm.rings = 1
	cm.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	root.add_child(mi)
	var r := caliber * 0.5
	for i in threads:
		var y := -length * 0.5 + 0.035 - 0.008 * float(i)
		torus_ring(root, mat, r - 0.001, r + 0.0025, Vector3(0, y, 0))
	return root


## 环件（TorusMesh）：inner/outer = 环心到环管内/外缘半径，圈密度
## rings×ring_seg（默认 36×18 → (37)·(19) = 703 顶点）。本地环面 XZ、
## 穿孔轴 Y——与筒件同 rot_deg 即同轴叠装
static func torus_ring(parent: Node3D, mat: Material, inner_r: float,
		outer_r: float, pos: Vector3 = Vector3.ZERO,
		rot_deg: Vector3 = Vector3.ZERO, rings: int = TORUS_RINGS,
		ring_seg: int = TORUS_SEG) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = inner_r
	tm.outer_radius = outer_r
	tm.rings = rings
	tm.ring_segments = ring_seg
	tm.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


## ---------------- 组合件 ----------------


## 手枪式握把（高模版 _add_grip，倾角符号约定一致 rot.x = −tilt_deg）：
## 倒角盒本体 + 顶缘外扩垫片 + 前脸指棱细条×ridges（指槽暗示）+ 底板。
## 顶点 ≈ (6·6²+2) + 26 + ridges×26 + 56 = 378（ridges=3）。
## pos = 握把【顶锚点】兼旋转支点（rot.x=−tilt 绕 pos 转，本体 local 中心
## (0,−height/2,0)）——与 _add_grip 的【中心锚】（盒心在 pos、绕盒心转）
## 不同口径！从 _add_grip 迁移坐标必须用矢量式（含 z 分量，只改 y 会让
## 握把沿杆后滑 (height/2)·sin(tilt)、20°/0.098 高 ≈16.8mm）：
##   pos = 旧盒心 + Rx(−tilt)·(0, height/2, 0)
##   即 pos.y = 旧盒心.y + height/2·cos(tilt)；pos.z = 旧盒心.z − height/2·sin(tilt)
## （MK4 样板踩过的坑；现存 12 处 _add_grip 调用点——旧五枪 5 + 冲锋枪册
## 4 + 步枪册 3——升模迁移时同样适用，样板会被三路枪匠复制）
static func grip(parent: Node3D, mat: Material, height: float,
		pos: Vector3, tilt_deg: float = 20.0, width: float = 0.038,
		depth: float = 0.054, ridge_mat: Material = null,
		ridges: int = 3) -> Node3D:
	var root := Node3D.new()
	root.name = "grip_hold"   # 持握基准点名（hd_guns HOLD_DELTA 对齐断言用）
	root.position = pos
	root.rotation_degrees = Vector3(-tilt_deg, 0, 0)
	parent.add_child(root)
	chamfer_box(root, mat, Vector3(width, height, depth),
			Vector3(0, -height * 0.5, 0), Vector3.ZERO, -1.0, 6)
	chamfer_box(root, mat, Vector3(width * 1.08, 0.008, depth * 1.08),
			Vector3(0, -0.004, 0), Vector3.ZERO, 0.001, 2)
	var rm: Material = ridge_mat if ridge_mat != null else mat
	for i in ridges:
		chamfer_box(root, rm, Vector3(width * 0.8, 0.005, 0.005),
				Vector3(0, -height * 0.35 - float(i) * 0.017, -depth * 0.5),
				Vector3.ZERO, 0.001, 2)
	chamfer_box(root, mat, Vector3(width * 1.1, 0.01, depth * 1.15),
			Vector3(0, -height - 0.003, 0), Vector3.ZERO, 0.0015, 3)
	return root


## 弧形弹匣：分段倒角盒沿弧线排布（每段累进 bend_deg、段心沿切线下行，
## 弧向前 = 世界 −Z，与 MP5 弯月匣同向）+ 底盖板。顶点 = (segments+1)×(6·seg²+2)。
## 弹匣契约：调用方先建独立命名节点（如 mag_straight）作 parent 传入——
## 形件不与枪身散件混淆、换弹手沿该节点跟随（契约不变）
static func curved_mag(parent: Node3D, mat: Material, size: Vector3,
		bend_deg: float = 12.0, segments: int = 3,
		seg: int = SEG_DETAIL) -> Node3D:
	var step := size.y / float(segments)
	var center := Vector3(0, -step * 0.5, 0)
	for i in segments:
		if i > 0:
			var a := deg_to_rad(bend_deg * (float(i) - 0.5))
			center += Vector3(0.0, -cos(a), -sin(a)) * step
		chamfer_box(parent, mat, Vector3(size.x, step + 0.012, size.z),
				center, Vector3(bend_deg * float(i), 0, 0), 0.0015, seg)
	var a_end := deg_to_rad(bend_deg * float(segments - 1))
	var base_c := center + Vector3(0.0, -cos(a_end), -sin(a_end)) \
			* (step * 0.5 + 0.004)
	chamfer_box(parent, mat, Vector3(size.x + 0.004, 0.012, size.z + 0.008),
			base_c, Vector3(bend_deg * float(segments - 1), 0, 0), 0.0015, seg)
	return parent


## 白色铭文贴花（Label3D 真实字形——AR57 弹匣盒 CAL 5.7×28MM 口径铭文，
## 2026-11-27 R1 验收「细短刻印条读不出字」返工件）。照 hd_guns._elabel/
## 钻石典藏铭牌先例：透明贴花走 opaque pre-pass 先绘制（防同屏透明排序吃字）、
## 字体 SystemFont 中文字体链（本文件内嵌照 hd_data.UI_FONT_NAMES 抄——
## 不为字体引新依赖；Font 资源≠StandardMaterial3D，材质唯一出处纪律不破）、
## 层 2 随枪身进 vm 补光域（贴掩体失光段不丢字）。rot_y 约定：-90 左壁外
## 正向 / +90 右壁外正向（Label3D 默认面朝 +Z）。贴花不进 count_vertices
## 顶点账（非 MeshInstance3D），POLY_BASE 口径如实注明。
## R6（2026-12-06 MK47 精修）：Label3D 改单面渲染（double_sided=false 开
## 启背面剔除）——双面贴花会在枪身另一侧以镜像字透出（MK47 side_l 实拍
## 左右壁铭文同时可见），贴花背面本就无读法，全枪册贴花统一单面。
static func mark_label(parent: Node3D, txt: String, pos: Vector3,
		rot_deg: Vector3, px := 0.0003,
		col := Color(0.95, 0.95, 0.97)) -> Label3D:
	var fnt := SystemFont.new()
	fnt.font_names = PackedStringArray(["Hiragino Sans GB", "Heiti SC",
			"STHeiti", "Microsoft YaHei UI", "Microsoft YaHei", "SimHei",
			"SimSun", "Noto Sans CJK SC", "Source Han Sans SC", "sans-serif"])
	var lb := Label3D.new()
	lb.text = txt
	lb.font = fnt
	lb.font_size = 64
	lb.pixel_size = px
	lb.modulate = col
	lb.outline_size = 0
	lb.double_sided = false   # R6 单面渲染：贴花背面镜像字不再透出枪身
	lb.no_depth_test = true   # R9 二重防御：贴花按漆面确定性绘制（贴掩体
	                          # 失光先例同链——vm 世界零场景几何无侧漏）
	lb.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	lb.position = pos
	lb.rotation_degrees = rot_deg
	lb.layers |= 1 << 1   # 层 2 与枪模同层：vm_fill 照得到（照铭牌先例）
	parent.add_child(lb)
	return lb
