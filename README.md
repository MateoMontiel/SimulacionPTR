# Simulador de Tráfico 3D (Godot 4.7)

Simulación 3D de una intersección con semáforo. La lógica de tránsito es la de la versión original
(modelo IDM, cambio de carril, giros, peatones, ambulancias con prioridad, choques, estadísticas y
reportes); lo que cambia respecto de la versión 2D es la representación: ahora es un mundo 3D con
modelos, luces y sombras reales, y cuatro cámaras.

> La versión 2D anterior sigue en el historial de git (commit `916afb0`).

## Cómo abrirla

Abrir esta carpeta con Godot 4.7 y ejecutar (`F5`). La escena principal es `main.tscn`.

## Controles

| Tecla | Acción |
|---|---|
| `Espacio` | pausar / reanudar |
| `H` | HUD completo → solo estadísticas → sin HUD |
| `G` | mostrar / ocultar gráficos |
| `E` | exportar reporte (CSV + JSON) |
| `C` | provocar un choque (distrae al conductor más expuesto) |
| `A` | llamar una ambulancia |
| `N` | modo noche |
| `R` | reiniciar |
| `Esc` | volver al menú |
| `V` | cambiar de cámara (`1` a `4` para elegirla) |
| `Tab` | seguir al siguiente vehículo |
| `F` | centrar la cámara |

### Mouse

| Acción | Efecto |
|---|---|
| Rueda | zoom |
| Botón derecho + arrastrar | girar la cámara |
| Botón central (o `Mayús` + derecho) + arrastrar | mover la cámara |
| Clic sobre un vehículo | seguirlo |

### Cámaras

1. **Orbital**: gira alrededor de la intersección.
2. **Cenital**: vista desde arriba, como en la versión 2D.
3. **Siguiendo**: persigue al vehículo elegido (un anillo amarillo lo marca).
4. **Conductor**: primera persona, desde el asiento. Con el botón derecho se mira alrededor.

También se pueden cambiar desde el panel de controles.

## Qué hay en el mundo 3D

- Calles con textura y marcas viales (sendas, líneas de parada, divisiones de carril, flechas de giro).
- Cuadras con edificios de distintas alturas, azoteas con equipos, un parque con estanque y árboles.
- Vehículos modelados por tipo (auto, camión, colectivo, ambulancia) con luces de freno, intermitentes
  y faros; la ambulancia tiene balizas y una onda de sirena.
- Peatones que caminan por las sendas, semáforos con cabezales orientados al tránsito.
- Sol con sombras. De noche hay luna, farolas, faros de los vehículos y ventanas encendidas.
- Con lluvia: cielo cubierto, niebla, gotas, asfalto mojado con reflejos, charcos y salpicaduras.

## Configuración

Todos los parámetros están en `config.json`. Si falta el archivo o una clave tiene un tipo inválido,
se usa el valor por defecto y se avisa por la consola. La escala del mundo 3D sale de
`escala_px_por_metro` (15 px = 1 m): un auto mide unos 3,5 m y un carril 4 m.

## Estructura

```
main.tscn / scripts/main.gd   escena principal: arma todo, teclado y mouse
scripts/ajustes.gd            configuración global (lee config.json)
scripts/entorno.gd            geometría de la intersección (carriles, líneas de parada, sendas)
scripts/vista3d.gd            conversión de coordenadas lógicas (px, plano) al mundo 3D (metros)
scripts/simulacion.gd         estado y reglas de la simulación (se prueba sin ventana)
scripts/vehiculo.gd           conducción (IDM, cambio de carril, giros, ambulancia, choques) y su nodo 3D
scripts/peaton.gd, gestor_peatones.gd, semaforo.gd, choques.gd, estadisticas.gd   lógica
--- 3D ---
scripts/constructor3d.gd      arma mallas con cajas, troncos, cilindros y esferas (color por vértice)
scripts/modelos_vehiculo.gd   modelos de los vehículos
scripts/mundo.gd              calles, veredas, edificios, parque, farolas, charcos
scripts/semaforos_vista.gd    semáforos 3D
scripts/efectos.gd            salpicaduras y humo (MultiMesh)
scripts/ambiente.gd           cielo, sol, niebla y lluvia (día / noche / lluvia)
scripts/camara_rig.gd         las cuatro cámaras
--- Interfaz 2D encima del 3D ---
scripts/hud.gd, grafico.gd, menu.gd
```

La lógica trabaja en el plano con coordenadas en píxeles (igual que antes) y se traduce al mundo 3D
sólo al dibujar; por eso las pruebas de la lógica no necesitan ventana.

## Pruebas

Se ejecutan sin ventana (reemplazar `godot` por la ruta del ejecutable, preferentemente la versión
`_console`):

```
godot --headless --path . --script res://tests/test_logica.gd     # 13 pruebas de la lógica
godot --headless --path . --script res://tests/test_ui.gd         # menú, botones, teclas, cámaras, exportación
godot --headless --path . --script res://tests/diag.gd -- estrecha seco 11 18000 24
```

El último imprime un diagnóstico de 5 minutos simulados (flujo, giros, choques, esperas) para
`<avenida> <clima> <semilla> <cuadros> <autos>`.

### Rendimiento

```
godot --path . --script res://tests/medir_fps.gd -- <avenida> <clima> <noche 0|1> <autos> <segundos> [variantes]
```

Mide los cuadros por segundo sin límite de sincronización vertical. Las variantes (`sin_sombras`,
`sin_msaa`, `sin_focos`, `sin_glow`, `sin_niebla`, `sin_sim`) apagan de a una las partes costosas
para ver cuál limita. En una GPU integrada AMD: ~75 FPS de día, ~58 de noche y ~43 en el peor caso
(avenida ancha, lluvia, noche, 50 autos).

Si en otra computadora anda lento, bajar la calidad en `project.godot`
(`anti_aliasing/quality/msaa_3d`, `lights_and_shadows/directional_shadow/size`) o apagar las sombras.

## Modo captura

Para generar imágenes sin usar la interfaz:

```
godot --path . -- --captura=ruta.png --cuadros=1800 --clima=lluvia --noche --camara=seguir --vehiculo=3
```

Opciones: `--captura= --cuadros= --clima= --avenida= --noche --semilla= --hud=0|1|2 --grafico=0..3
--autos= --menu --camara=orbital|cenital|seguir|conductor --vehiculo= --yaw= --pitch= --dist= --foco=x,z`.

## Reportes

Se guardan en la carpeta `reportes/` del proyecto (si se ejecuta desde el editor) o en la carpeta de
datos de usuario (si está exportado). Se generan al presionar `E`, al reiniciar, al volver al menú y
al cerrar, siempre que la simulación haya durado al menos 10 s.
