extends RefCounted
## Фабрика персонажа платформы. Стиль «БОБЫ»: капсульное тело, круглая голова
## с визором-глазом. Просто, узнаваемо, не как кубики в Minecraft и не как
## лего в Roblox. Используется игроком и ботами.

const SKIN := Color(0.93, 0.85, 0.68)


static func build(root: Node3D, color: Color) -> Dictionary:
	var parts := {}

	var torso := MeshInstance3D.new()
	var tm := CapsuleMesh.new()
	tm.radius = 0.34
	tm.height = 1.15
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = color
	tmat.roughness = 0.6
	tm.material = tmat
	torso.mesh = tm
	torso.position.y = 0.95
	root.add_child(torso)
	parts["torso"] = torso

	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.31
	hm.height = 0.62
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = SKIN
	hmat.roughness = 0.5
	hm.material = hmat
	head.mesh = hm
	head.position.y = 1.74
	root.add_child(head)
	parts["head"] = head

	# визор: тёмная полоса + светящийся зрачок
	var visor := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(0.42, 0.13, 0.08)
	var vmat := StandardMaterial3D.new()
	vmat.albedo_color = Color(0.1, 0.11, 0.14)
	vmat.roughness = 0.2
	vm.material = vmat
	visor.mesh = vm
	visor.position = Vector3(0, 1.78, -0.26)
	root.add_child(visor)
	parts["visor"] = visor

	var eye := MeshInstance3D.new()
	var em := BoxMesh.new()
	em.size = Vector3(0.12, 0.06, 0.03)
	var emat := StandardMaterial3D.new()
	emat.albedo_color = Color(0.4, 0.9, 1.0)
	emat.emission_enabled = true
	emat.emission = Color(0.4, 0.9, 1.0)
	emat.emission_energy_multiplier = 1.6
	em.material = emat
	eye.mesh = em
	eye.position = Vector3(0.03, 1.78, -0.3)
	root.add_child(eye)
	parts["eye"] = eye

	# ручки-капсулы на пивотах (для анимации)
	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(0.42 * side, 1.32, 0)
		root.add_child(arm)
		var am := MeshInstance3D.new()
		var armsh := CapsuleMesh.new()
		armsh.radius = 0.12
		armsh.height = 0.55
		var amat := StandardMaterial3D.new()
		amat.albedo_color = SKIN
		armsh.material = amat
		am.mesh = armsh
		am.position.y = -0.26
		arm.add_child(am)
		parts["left_arm" if side < 0 else "right_arm"] = arm

	# ножки-капсулы
	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(0.16 * side, 0.62, 0)
		root.add_child(leg)
		var lm := MeshInstance3D.new()
		var lsh := CapsuleMesh.new()
		lsh.radius = 0.14
		lsh.height = 0.6
		var lmat := StandardMaterial3D.new()
		lmat.albedo_color = color.lerp(Color.BLACK, 0.35)
		lsh.material = lmat
		lm.mesh = lsh
		lm.position.y = -0.3
		leg.add_child(lm)
		parts["left_leg" if side < 0 else "right_leg"] = leg

	return parts


static func nick_label(text: String, color := Color(0.95, 0.9, 0.78)) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position.y = 2.3
	l.font_size = 34
	l.pixel_size = 0.01
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = color
	l.outline_size = 10
	return l


## Шмот из магазина/студии: шляпы, плащи, очки. worn: {слот: id}, colors: {id: цвет}.
static func apply_cosmetics(model: Node3D, worn: Dictionary, colors: Dictionary) -> void:
	for c in model.get_children():
		if c.name.begins_with("cos_"):
			c.queue_free()

	var hat := str(worn.get("hat", ""))
	if hat != "" and colors.has(hat):
		var hc: Color = colors[hat]
		var top := Node3D.new()
		top.name = "cos_hat"
		model.add_child(top)
		if hat == "hat_crown":
			for i in 5:
				var spike := MeshInstance3D.new()
				var sm := BoxMesh.new()
				sm.size = Vector3(0.09, 0.22, 0.09)
				var smat := StandardMaterial3D.new()
				smat.albedo_color = hc
				smat.emission_enabled = true
				smat.emission = hc
				smat.emission_energy_multiplier = 0.5
				sm.material = smat
				spike.mesh = sm
				var a := TAU * i / 5.0
				spike.position = Vector3(cos(a) * 0.22, 2.18, sin(a) * 0.22)
				top.add_child(spike)
			var ring := MeshInstance3D.new()
			var rm := CylinderMesh.new()
			rm.top_radius = 0.24
			rm.bottom_radius = 0.24
			rm.height = 0.14
			var rmat := StandardMaterial3D.new()
			rmat.albedo_color = hc
			rmat.emission_enabled = true
			rmat.emission = hc
			rmat.emission_energy_multiplier = 0.5
			rm.material = rmat
			ring.mesh = rm
			ring.position.y = 2.05
			top.add_child(ring)
		elif hat == "hat_wizard":
			var cone := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.02
			cm.bottom_radius = 0.32
			cm.height = 0.6
			var cmat := StandardMaterial3D.new()
			cmat.albedo_color = hc
			cm.material = cmat
			cone.mesh = cm
			cone.position.y = 2.3
			top.add_child(cone)
			_brim(top, Color(0.9, 0.85, 0.7))
		elif hat == "hat_cap":
			_brim(top, hc)
			var dome := MeshInstance3D.new()
			var dmm := SphereMesh.new()
			dmm.radius = 0.3
			dmm.height = 0.42
			var dmat := StandardMaterial3D.new()
			dmat.albedo_color = hc
			dmm.material = dmat
			dome.mesh = dmm
			dome.position.y = 2.05
			top.add_child(dome)
		else:  # hat_top и любые кастомные шляпы
			_brim(top, hc)
			_brim_box(top, hc)

	var cape := str(worn.get("cape", ""))
	if cape != "" and colors.has(cape):
		var cc: Color = colors[cape]
		var cape_m := MeshInstance3D.new()
		cape_m.name = "cos_cape"
		var cm2 := BoxMesh.new()
		cm2.size = Vector3(0.62, 0.85, 0.05)
		var cmat2 := StandardMaterial3D.new()
		cmat2.albedo_color = cc
		cm2.material = cmat2
		cape_m.mesh = cm2
		cape_m.position = Vector3(0, 1.2, 0.24)
		model.add_child(cape_m)

	var glasses := str(worn.get("glasses", ""))
	if glasses != "" and colors.has(glasses):
		var gc: Color = colors[glasses]
		var g := Node3D.new()
		g.name = "cos_glasses"
		model.add_child(g)
		if glasses == "glasses_ninja":
			_vis_box(g, Vector3(0.44, 0.2, 0.06), Vector3(0, 1.66, -0.27), gc, 0.0)
		else:
			_vis_box(g, Vector3(0.4, 0.09, 0.05), Vector3(0, 1.79, -0.31), gc, 1.2)
			_vis_box(g, Vector3(0.05, 0.05, 0.05), Vector3(0, 1.79, -0.34), Color.WHITE, 1.5)


static func _brim(top: Node3D, c: Color) -> void:
	var b := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.66, 0.05, 0.66)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	bm.material = mat
	b.mesh = bm
	b.position.y = 2.06
	top.add_child(b)


static func _brim_box(top: Node3D, c: Color) -> void:
	var b := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.4, 0.42, 0.4)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	bm.material = mat
	b.mesh = bm
	b.position.y = 2.28
	top.add_child(b)


static func _vis_box(parent: Node3D, size: Vector3, pos: Vector3, c: Color, emissive: float) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	if emissive > 0.0:
		mat.emission_enabled = true
		mat.emission = c
		mat.emission_energy_multiplier = emissive
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)
