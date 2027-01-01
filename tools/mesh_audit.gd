extends SceneTree
## 网格审计：统计 MeshInstance3D 数量与三角面大头（headless 可跑）。

func _init() -> void:
	var alley = load("res://scenes/alley3d/alley.tscn").instantiate()
	alley.is_android = true
	root.add_child(alley)
	await process_frame
	await process_frame
	var by_mesh := {}
	var total_inst := 0
	var total_tris := 0
	var stack: Array = [alley]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			total_inst += 1
			var tris := 0
			for s in mi.mesh.get_surface_count():
				var arr := mi.mesh.surface_get_arrays(s)
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
				if idx.size() > 0:
					tris += idx.size() / 3
				else:
					var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
					tris += verts.size() / 3
			total_tris += tris
			var key := mi.mesh.resource_path
			if key == "":
				key = mi.mesh.get_class() + ":" + str(mi.mesh.get_instance_id())
				# 程序化网格按尺寸归类太细，统一记类名+面数
				key = mi.mesh.get_class() + " tris=" + str(tris)
			if not by_mesh.has(key):
				by_mesh[key] = [0, 0]
			by_mesh[key][0] += 1
			by_mesh[key][1] += tris
	print("AUDIT instances=", total_inst, " total_tris=", total_tris)
	var keys := by_mesh.keys()
	keys.sort_custom(func(a, b): return by_mesh[a][1] > by_mesh[b][1])
	for k in keys.slice(0, 25):
		print("AUDIT ", by_mesh[k][1], " tris x", by_mesh[k][0], "  ", k)
	quit()
