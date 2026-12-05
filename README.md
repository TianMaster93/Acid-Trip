# Acid-Trip

Juego 2D vertical (`360×640`) multijugador de carreras de frutas construido con **Godot 4** (GDScript, licencia MIT) y un servidor autoritativo en **Node.js + TypeScript + WebSockets (`ws`)**.

## Características

- **8 personajes jugables:** 5 variantes de Limón, Uva, Naranja y Pomelo (spritesheets de 6 frames + íconos de progreso en pista).
- **Multijugador Online (WebSockets):**
  - Lista de salas en vivo y creación de salas configurables (nombre, distancia `250`/`500`/`1000`, contraseña opcional, 2 a 6 jugadores).
  - Lobby con estado **Listo**, botón de inicio para el anfitrión y **migración automática de host** si el creador se desconecta.
  - Cuenta regresiva `3-2-1` sincronizada, protección anti-spam en servidor y podio completo con tiempos reales.
- **Práctica vs Bots (Offline):** Elegí personaje, distancia, cantidad de bots (1–5) y dificultad (`Fácil`, `Normal`, `Difícil`) para jugar sin servidor.
- **Pensado para celular y PC:**
  - Controles táctiles **multi-touch** normalizados a la altura de pantalla (deslizá hacia abajo alternando dedos para acelerar).
  - En PC soporta arrastre con mouse o teclas `Espacio` / `Flecha Abajo`.
  - Pantalla de **Opciones** con URL del servidor editable (`ws://` o `wss://`), volumen de música y perfil persistidos localmente.

## Estructura del repositorio

```text
Acid-Trip/
├── server/          # Servidor Node.js + TypeScript + ws + Vitest
│   ├── src/
│   │   ├── index.ts        # Punto de entrada (PORT=8080, dual-stack IPv4/IPv6)
│   │   ├── server.ts       # HTTP (/health) + WebSocketServer + heartbeat
│   │   ├── roomManager.ts  # Salas, lobby, cuenta regresiva, carrera y podio
│   │   ├── antiSpam.ts     # Rate limiter (token bucket) de pasos
│   │   └── types.ts        # Protocolo JSON y constantes compartidas
│   └── tests/              # Tests unitarios e integración WebSocket
├── godot/           # Proyecto Godot 4.3+ (GL Compatibility, pixel art 360x640)
│   ├── project.godot
│   ├── assets/             # Sprites, fuente LVDCGO__.TTF, música OGG, shader y tema
│   ├── scenes/             # main_menu, options, practice_setup, server_list, lobby, city_stage, results
│   └── scripts/            # Autoloads (GameState, NetworkClient), Runner y escenas
├── AGENTS.md        # Guía técnica y convenciones para desarrollo/agentes
└── README.md
```

---

## 1. Ejecutar el servidor (`server/`)

Requiere **Node.js 20+**.

```bash
cd server
npm install
npm run dev
```

Por defecto escucha en el puerto `8080` en modo **dual-stack (IPv4 + IPv6)** y expone el endpoint de salud en `http://127.0.0.1:8080/health`.

Variables de entorno opcionales:
- `PORT`: puerto HTTP/WS (por defecto `8080`).
- `HOST`: interfaz específica de escucha (si se omite, escucha en IPv4 + IPv6 para aceptar `127.0.0.1`, `localhost` y red local Wi-Fi).

### Compilar y correr tests

```bash
cd server
npm run typecheck
npm run build
npm test
npm start
```

---

## 2. Ejecutar el juego en Godot (`godot/`)

1. Instalá **Godot 4.3+** (probado en Godot 4.7.2, edición estándar GDScript).
2. Abrí Godot → **Importar** → seleccioná `godot/project.godot`.
3. Presioná **F5** para jugar:
   - **Sin servidor:** entrá en **Práctica vs Bots**.
   - **Multijugador local:** levantá `server/` (`npm run dev`), verificá que en **Opciones** la URL sea `ws://127.0.0.1:8080` y abrí 2 instancias desde Godot (*Depurar → Personalizar instancias de ejecución → 2*).

---

## 3. Jugar en celular y exportar a Android

### Probar en red local (Wi-Fi)
1. Levantá el servidor en tu PC (`npm run dev` en `server/`).
2. Buscá la IP local de tu PC (ej. `192.168.1.25`) y permití el puerto `8080` en el firewall.
3. En el juego desde el celular, abrí **Opciones** y cambiá la URL del servidor a `ws://192.168.1.25:8080`.
4. Para desplegar en internet (Render, Railway, Fly.io o VPS con Nginx/Caddy), usá siempre `wss://tu-dominio`.

### Exportar APK / AAB en Godot 4
1. En Godot: **Editor → Administrar plantillas de exportación** y descargá las plantillas de tu versión.
2. Configurá el **Android SDK** y OpenJDK en **Editor → Configuración del editor → Exportar → Android**.
3. Andá a **Proyecto → Exportar → Añadir → Android**, activá arquitectura **arm64-v8a** y el permiso `INTERNET`, y exportá tu `.apk` o `.aab`.
