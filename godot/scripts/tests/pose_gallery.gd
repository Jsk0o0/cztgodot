extends SceneTree
## 动作图鉴: 把一个 ACT 模型的每个动作 (pose_N) 截一张图, 给轮回篇写剧本时挑动作用
## godot --path godot -s res://scripts/tests/pose_gallery.gd -- --bg --act=1 --dir=输出目录 [--at=0.5] [--extracted=提取目录]
## 每个动作在 at (动作长度的比例) 处截图, 存 <dir>/act<ACT>_<动作>.png; 拼图和标号用 tools 外的脚本做
func _initialize() -> void:
	var act := 1
	var dir := ""
	var at := 0.5
	var ex := ProjectSettings.globalize_path("res://").path_join("../extracted")
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--act="):
			act = int(x.substr(6))
		elif x.begins_with("--dir="):
			dir = x.substr(6)
		elif x.begins_with("--at="):
			at = float(x.substr(5))
		elif x.begins_with("--extracted="):
			ex = x.substr(12)
	if dir == "":
		printerr("用法: -s pose_gallery.gd -- --act=1 --dir=输出目录")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dir)
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ex.path_join("game/actors/act_%d.json" % act)))
	var vp := SubViewport.new()
	vp.size = Vector2i(240, 320)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	vp.transparent_bg = false
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.82, 0.8, 0.74)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 1.0
	vp.add_child(env)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.95, 2.9)
	cam.fov = 40
	vp.add_child(cam)
	cam.current = true
	var groups := {}
	var keys: Array = meta.poses.keys()
	keys.sort_custom(func(a, b): return int(a) < int(b))
	for k in keys:
		var pm: Dictionary = meta.poses[k]
		var g := int(pm.g)
		if not groups.has(g):
			var doc := GLTFDocument.new()
			var st := GLTFState.new()
			if doc.append_from_file(ex.path_join("game/actors/" + str(meta.groups[g].glb)), st) != OK:
				printerr("读不了模型组 %d" % g)
				continue
			var n := doc.generate_scene(st)
			# GLB 已换算成米 (同 glb_view_shot.gd 的镜头); 模型面朝 −Z, 转过来正面对镜头
			n.rotation_degrees.y = 180
			vp.add_child(n)
			groups[g] = n
		for gg in groups:
			groups[gg].visible = gg == g
		var node: Node3D = groups[g]
		var ap: AnimationPlayer = node.find_children("*", "AnimationPlayer", true, false).front() if not node.find_children("*", "AnimationPlayer", true, false).is_empty() else null
		var clip := str(pm.clip)
		if ap and ap.has_animation(clip):
			ap.play(clip)
			ap.seek(ap.get_animation(clip).length * at, true)
			ap.pause()
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(dir.path_join("act%d_%s.png" % [act, k]))
	print("POSE_GALLERY done act=%d n=%d" % [act, keys.size()])
	quit(0)
