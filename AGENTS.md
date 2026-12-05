# AGENTS.md — Acid-Trip

Guía técnica para agentes de código que trabajen en este repositorio.

## Resumen del proyecto

**Acid-Trip** es un juego 2D vertical (`360×640`) de carreras de frutas con multijugador online y modo offline vs bots:

- **`server/`**: Servidor autoritativo en **Node.js 20+ / TypeScript / `ws`** (ESM, `NodeNext`).
- **`godot/`**: Cliente en **Godot 4.3+** (probado en 4.7.2, `GL Compatibility`, GDScript puro, sin plugins externos).
- La rama `master` conserva la versión histórica en Unity 5; el desarrollo activo en Godot + Node.js vive en `godot-migration` (sin archivos de Unity).

---

## Arquitectura y mapa de archivos

### Servidor (`server/`)
- `src/types.ts`: Tipos compartidos, constantes (`VALID_CHARACTERS`, distancias, límites) y unión discriminada `ClientMessage` / `ServerMessage`.
- `src/antiSpam.ts`: `StepRateLimiter` (token bucket) para limitar pasos por segundo (`maxStepsPerSecond: 38`, `maxBurst: 12`, `maxAmountPerMessage: 5`).
- `src/roomManager.ts`: Máquina de estados pura de clientes y salas (`waiting` → `countdown` → `racing` → `finished`), validación de contraseñas, migración automática de anfitrión, ventana de gracia al finalizar y cálculo de podio. Desacoplada de `ws` mediante un callback `SendMessageFn`.
- `src/server.ts`: Servidor HTTP (`GET /health`) + `WebSocketServer` (`ws`) con heartbeat ping/pong. Por defecto escucha en dual-stack (IPv4 + IPv6) omitiendo `host` si `process.env.HOST` no está definido.
- `src/index.ts`: Punto de entrada (`PORT` default `8080`, `HOST` opcional).
- `tests/`: Unit tests (`roomManager.test.ts`) y test de integración WebSocket end-to-end (`websocket.integration.test.ts`) con Vitest.

### Cliente Godot (`godot/`)
- `project.godot`: Viewport `360×640`, `stretch/mode="canvas_items"`, `stretch/aspect="keep_width"`, filtro `Nearest` (pixel art), orientación `portrait`, tema global `assets/theme/acid_theme.tres`.
- `scripts/autoload/game_state.gd`: Catálogo de los **8 personajes** (`lemon_1`..`lemon_5`, `grape`, `orange`, `pummel`), recorte dinámico de spritesheets de 6 frames con `AtlasTexture`, persistencia en `user://settings.cfg` y reproductor de música en loop (`assets/audio/city_loop.ogg`).
- `scripts/autoload/network_client.gd`: Cliente nativo `WebSocketPeer` con señales tipadas. Normaliza `ws://localhost:...` a `ws://127.0.0.1:...` para evitar timeouts IPv6 en Windows.
- `scripts/game/runner.gd`: Componente `Node2D` (`class_name Runner`) para corredor local, rival online o bot.
- `scripts/scenes/`:
  - `main_menu.gd` → Menú principal (usa `menu_background_clean.png`, que ya incluye el logo verde `"Acid Trip"` arriba).
  - `options.gd` → Perfil (nombre + 8 personajes), URL del servidor WS editable y volumen de música.
  - `practice_setup.gd` → Configuración offline (distancia, 1–5 bots, dificultad `easy`/`normal`/`hard`).
  - `server_list.gd` → Lista de salas en vivo, selector rápido de personaje/nombre, modal de creación de sala y modal de contraseña.
  - `lobby.gd` → Sala de espera con botón `ESTOY LISTO` / `INICIAR CARRERA` y soporte de migración de host.
  - `city_stage.gd` → Escena de carrera con parallax infinito (`assets/shaders/uv_scroll.gdshader`), multi-touch normalizado por altura de pista, mouse/teclado (`Espacio`/`Flecha Abajo`), bots offline y reconciliación con `race_state` del servidor.
  - `results.gd` → Podio completo con tiempos y vuelta al lobby / revancha.

---

## Contrato del protocolo WebSocket (JSON)

Todos los mensajes usan `{ "type": string, "payload": object }`. **Mantener sincronizados `server/src/types.ts` y `godot/scripts/autoload/network_client.gd`.**

- **Cliente → Servidor:** `hello`, `list_rooms`, `create_room`, `join_room`, `leave_room`, `set_ready`, `start_race`, `return_to_lobby`, `step`, `ping`.
- **Servidor → Cliente:** `welcome`, `rooms_list`, `room_joined`, `room_updated`, `room_left`, `countdown`, `race_started`, `race_state`, `race_finished`, `error`, `pong`.

---

## Convenciones y trampas conocidas

1. **Tipado en GDScript (Godot 4.3–4.7):**
   - Evitar `:=` al leer propiedades de variables tipadas genéricamente (`Node2D`, `Variant`, elementos de `Dictionary`). Declarar el tipo explícito (`var x: float = ...`, `var ok: bool = ...`) para evitar errores de parseo *Cannot infer the type*.
   - Al conectar señales a autoloads (`NetworkClient`) desde escenas, desconectarlas siempre en `_exit_tree()`.
2. **Layout móvil `360×640` y fuente `LVDCGO__.TTF`:**
   - La fuente `LVDCGO__.TTF` es muy ancha (~1:1). Usar tamaños de `8` a `12` en cuerpo/botones y `15`–`18` en encabezados, junto con `clip_text = true` o `autowrap_mode = TextServer.AUTOWRAP_WORD_SMART`, para que ningún contenedor supere `360px` de ancho.
   - `menu_background_clean.png` ya tiene el título `"Acid Trip"` en los primeros ~85px; `multiplayer_lobby.png` tiene una barra metálica superior de ~60px. Respetar los márgenes superiores (`margin_top`).
   - No usar `multiplayer_lobby_2.png` como fondo genérico: tiene textos verdes dibujados en el PNG.
3. **Sincronización de velocidad y anti-spam:**
   - `MAX_SPEED` en `city_stage.gd` (`34.0` pasos/s) debe mantenerse por debajo de `maxStepsPerSecond` en `server/src/antiSpam.ts` (`38` pasos/s) para que jugadores legítimos nunca sufran throttling.
4. **Red en Windows:**
   - Dejar el servidor escuchando en dual-stack (`httpServer.listen(port)` sin `host` forzado) y preferir `127.0.0.1` como URL local por defecto en desarrollo.

---

## Comandos de verificación

### Servidor (`server/`)
```bash
cd server
npm install
npm run typecheck
npm run build
npm test
```

### Cliente Godot (`godot/`)
Validar que las 7 escenas carguen sin errores de compilación ni runtime en modo headless:
```powershell
foreach ($sc in @("main_menu","options","practice_setup","server_list","lobby","city_stage","results")) {
  godot_console --headless --path godot --quit-after 3 "res://scenes/$sc.tscn"
}
```

### Checklist antes de commitear
- `server`: `npm run typecheck`, `npm run build` y `npm test` en verde.
- `godot`: todas las rutas `res://` existentes y sin errores de parseo en `godot_console --headless`.
- No commitear `server/node_modules/`, `server/dist/` ni `godot/.godot/`. Sí se pueden commitear los `.import` y `.uid` generados por Godot 4.
