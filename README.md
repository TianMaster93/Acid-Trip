# Acid-Trip (Godot 4 + Node.js WebSockets)

Juego 2D multijugador de carreras de frutas migrado completamente a **Godot 4.3+** (GDScript, licencia MIT) con un servidor **Node.js + TypeScript + WebSockets (`ws`)**.

## Estructura del proyecto

- `server/` — Servidor multijugador en Node.js + TypeScript con `ws`:
  - Salas configurables (nombre, distancia `250`/`500`/`1000`, contraseña opcional, hasta 6 jugadores).
  - Migración automática de anfitrión si el creador sale.
  - Estado **Listo** en el lobby y cuenta regresiva `3-2-1` sincronizada.
  - Límite anti-spam por jugador (token bucket) y podio final con tiempos.
  - Endpoint HTTP `GET /health` para despliegue en la nube.
- `godot/` — Cliente en Godot 4.3+ (`GL Compatibility`, vertical `360x640`, pixel art nítido):
  - **8 personajes jugables:** 5 variantes de Limón, Uva, Naranja y Pomelo (spritesheets de 6 frames + íconos de progreso).
  - **Multijugador Online** (WebSocket nativo `WebSocketPeer`) + **Práctica vs Bots (Offline)**.
  - Controles táctiles **multi-touch** normalizados para celular (deslizar hacia abajo alternando dedos) + soporte de mouse y teclado (`Espacio` / `Flecha Abajo`) en PC.
  - Pantalla de **Opciones** con URL del servidor editable (`ws://` o `wss://`), volumen de música y perfil guardados localmente.

---

## 1. Ejecutar el servidor (`server/`)

Requiere **Node.js 20+**.

```bash
cd server
npm install
npm run dev
```

Por defecto escucha en `ws://0.0.0.0:8080` y expone `http://localhost:8080/health`. Podés cambiar el puerto con la variable de entorno `PORT`.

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

1. Instalá **Godot 4.3** (o superior, edición estándar GDScript).
2. Abrí Godot → **Importar** → seleccioná `godot/project.godot`.
3. Presioná **F5** para ejecutar:
   - Para probar sin servidor, entrá a **Práctica vs Bots**.
   - Para probar multijugador local, levantá `server/` y abrí dos instancias del juego (en Godot: *Debug → Customize Run Instances → 2*).

---

## 3. Jugar en celular y exportar a Android

### Probar en red local (Wi-Fi)
1. Levantá el servidor en tu PC (`npm run dev` en `server/`).
2. Buscá la IP local de tu PC (ej. `192.168.1.25`) y asegurate de permitir el puerto `8080` en el firewall.
3. En el juego desde el celular, abrí **Opciones y Personaje** y cambiá la URL del servidor a `ws://192.168.1.25:8080`.
4. Para producción en internet (Render, Railway, Fly.io, VPS con Nginx/Caddy), usá siempre `wss://tu-dominio`.

### Exportar APK / AAB en Godot 4
1. En Godot: **Editor → Manage Export Templates** y descargá las plantillas de tu versión.
2. Configurá el **Android SDK** y OpenJDK en **Editor → Editor Settings → Export → Android**.
3. Andá a **Project → Export → Add... → Android**, activá arquitectura **arm64-v8a** (y permiso `INTERNET` en la sección *Permissions*) y exportá el `.apk` o `.aab`.
