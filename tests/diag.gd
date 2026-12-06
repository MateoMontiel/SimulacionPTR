extends SceneTree
## Diagnóstico de la simulación sin ventana.
## Uso:
##   godot --headless --path . --script res://tests/diag.gd -- <avenida> <clima> <semilla> <cuadros> <autos>
## Ejemplo:
##   godot --headless --path . --script res://tests/diag.gd -- estrecha seco 11 18000 24

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var avenida: String = args[0] if args.size() > 0 else "estrecha"
	var clima: String = args[1] if args.size() > 1 else "seco"
	var semilla: int = int(args[2]) if args.size() > 2 else 11
	var cuadros: int = int(args[3]) if args.size() > 3 else 18000
	var objetivo: int = int(args[4]) if args.size() > 4 else 24

	Ajustes.cargar()
	_aplicar_geometria(avenida)
	Ajustes.clima = clima
	Ajustes.target_vehiculos = objetivo
	seed(semilla)

	var sim := Simulacion.new()
	root.add_child(sim)
	sim.reiniciar()

	var parado: Dictionary = {}
	var peor: int = 0
	var vsum := 0.0
	var vn := 0
	var ventanas: Array = []
	var previo := 0
	var t0 := Time.get_ticks_msec()
	for f in range(1, cuadros + 1):
		sim.paso()
		var vis := 0
		var vs := 0.0
		for v: Vehiculo in sim.vehiculos:
			if v.en_pantalla():
				vis += 1
				vs += v.velocidad
				if not v.chocado and v.velocidad < 0.2:
					parado[v.id] = int(parado.get(v.id, 0)) + 1
					peor = maxi(peor, parado[v.id])
				else:
					parado[v.id] = 0
			else:
				parado[v.id] = 0
		if vis > 0:
			vsum += vs / vis
			vn += 1
		if f % 600 == 0:
			var t := sim.stats.total_salidas()
			ventanas.append(t - previo)
			previo = t
	var ms := Time.get_ticks_msec() - t0

	var r := sim.stats.resumen(sim.peatones.cruzaron)
	print("[%s/%s] salidas/10s: %s" % [avenida, clima, str(ventanas)])
	print("   choques=%d giros=%s peatones=%d amb=%d espera_media=%.1fs" % [
		sim.stats.choques, str(sim.stats.giros), sim.peatones.cruzaron, sim.stats.ambulancias, sim.stats.espera_media_s()])
	print("   vel_prom=%s detenidos_prom=%s %%cong_alta=%s flujo=%s/min  vel_media_px/frame=%.2f" % [
		r["vel_prom_kmh"], r["detenidos_prom"], r["pct_tiempo_congestion_alta"], r["flujo_veh_por_min"], vsum / maxf(vn, 1)])
	print("   (peor parada: %d frames)   [%d cuadros en %.1f s = %.0f cuadros/s]" % [peor, cuadros, ms / 1000.0, cuadros * 1000.0 / maxf(ms, 1)])
	quit()


func _aplicar_geometria(txt: String) -> void:
	## "estrecha", "ancha" o "HxV[:brazos]" (por ejemplo "2x3:OEN" = T sin brazo sur).
	if "x" in txt and not (txt in ["estrecha", "ancha"]):
		var partes := txt.split(":")
		var hv := partes[0].split("x")
		Ajustes.carriles_h = clampi(int(hv[0]), 1, 4)
		Ajustes.carriles_v = clampi(int(hv[1]), 1, 4)
		var brazos: String = partes[1] if partes.size() > 1 else "ONES"
		for b in Ajustes.NOMBRES_BRAZOS:
			Ajustes.brazos[b] = b in brazos
		Ajustes.normalizar_interseccion()
	else:
		Ajustes.aplicar_preset(txt)
