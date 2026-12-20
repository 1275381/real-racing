extends SceneTree
## 原厂枪模结构指纹探针（2026-12-20 ASH-12 强化高速旋风导气套件工作流门禁用）：
## 无配件构建指定枪，打印可见网格件数 / 顶点总数 / 根下子节点数与具名子节点 /
## 根局部 AABB——改装建模（专属配件视觉件）前后各跑一次，输出必须逐字相同
## （证明原厂分支零改动；自动命名节点的 @…@实例号 不稳定，不计）。
## headless 可跑（纯几何计数，不渲染）。
## 用法：Godot --headless --path huodai -s res://scripts/probe_stock_fp.gd -- --gun=ash12
## stdout：[fp] <gid> meshes=<n> verts=<n> children=<n> named=<a,b> aabb=<pos>|<size>

const HDGuns := preload("res://scripts/hd_guns.gd")
const GUN_LIB := preload("res://scripts/hd_gunlib.gd")


func _initialize() -> void:
	var gid := "ash12"
	for ua_v in OS.get_cmdline_user_args():
		var ua := str(ua_v)
		if ua.begins_with("--gun="):
			gid = ua.substr(6)
	OS.set_environment("HD_M14_MODS", "")   # 强制无配件（原厂分支）
	var root: Node3D = HDGuns._ar_build(gid)
	if root == null:
		print("[fp] %s BUILD_FAILED" % gid)
		quit(1)
		return
	var meshes := 0
	var total := AABB()
	var first := true
	var stack: Array = [[root, Transform3D.IDENTITY, false]]
	while not stack.is_empty():
		var top: Array = stack.pop_back()
		var node: Node = top[0]
		var xf: Transform3D = top[1]
		var hidden: bool = top[2]
		if node is Node3D:
			var n3 := node as Node3D
			if node != root:
				xf = xf * n3.transform
			if not n3.visible:
				hidden = true
		if node is MeshInstance3D and not hidden:
			var mi := node as MeshInstance3D
			if mi.mesh != null:
				meshes += 1
				var wx: AABB = xf * mi.mesh.get_aabb()
				if first:
					total = wx
					first = false
				else:
					total = total.merge(wx)
		for c in node.get_children():
			stack.append([c, xf, hidden])
	var named: Array = []
	for c in root.get_children():
		var cn := str(c.name)
		if not cn.begins_with("@"):
			named.append(cn)
	var verts: int = GUN_LIB.count_vertices(root)
	var ap: Vector3 = total.position
	var asz: Vector3 = total.size
	print("[fp] %s meshes=%d verts=%d children=%d named=%s aabb=%.4f,%.4f,%.4f|%.4f,%.4f,%.4f" % [
			gid, meshes, verts, root.get_child_count(), ",".join(named),
			ap.x, ap.y, ap.z, asz.x, asz.y, asz.z])
	quit(0)
