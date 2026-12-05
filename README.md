# Acid-Trip

A vertical 2D (`360×640`) multiplayer fruit racing game built with **Godot 4** (GDScript, MIT license) and an authoritative **Node.js + TypeScript + WebSockets (`ws`)** server.

## Features

- **8 playable characters:** 5 Lemon variants, Grape, Orange, and Pummel (6-frame spritesheets + track progress icons).
- **Online Multiplayer (WebSockets):**
  - Live room browser and configurable room creation (name, distance `250`/`500`/`1000`, optional password, 2 to 6 players).
  - Lobby with **Ready** status, host start button, and **automatic host migration** if the room creator disconnects.
  - Synchronized `3-2-1` countdown, server-side anti-spam protection, and full podium with real finish times.
  - Cold-start server wake-up handling via `GET /health` for free-tier cloud deployments.
- **Practice vs Bots (Offline):** Pick your character, race distance, number of bots (1–5), and difficulty (`Easy`, `Normal`, `Hard`) to play without a server.
- **Built for Mobile, Web, and Desktop:**
  - **Multi-touch** controls normalized to screen height (swipe downward alternating fingers to accelerate).
  - Desktop support with mouse drag or `Space` / `Down Arrow` keys.
  - **Options** screen with editable server URL (`ws://` or `wss://`), music volume, and player profile persisted locally.
  - Ready-to-deploy **HTML5 / WebAssembly** export and Render Blueprint (`render.yaml`).

## Repository Structure

```text
Acid-Trip/
├── server/              # Node.js + TypeScript + ws + Vitest authoritative server
│   ├── src/
│   │   ├── index.ts            # Entry point (PORT=8080, dual-stack IPv4/IPv6)
│   │   ├── server.ts           # HTTP (/health + CORS) + WebSocketServer + heartbeat
│   │   ├── roomManager.ts      # Rooms, lobby, countdown, race state, and podium
│   │   ├── antiSpam.ts         # Step rate limiter (token bucket)
│   │   └── types.ts            # Shared JSON protocol and constants
│   └── tests/                  # Unit and WebSocket integration tests
├── godot/               # Godot 4.3+ project (GL Compatibility, pixel art 360x640)
│   ├── project.godot
│   ├── export_presets.cfg      # Single-threaded Web export preset
│   ├── web_shell/              # Custom HTML5 loader shell
│   ├── assets/                 # Sprites, pixel fonts (LVDCGO_ES.TTF), OGG music, shader, theme
│   ├── scenes/                 # main_menu, options, practice_setup, server_list, lobby, city_stage, results
│   └── scripts/                # Autoloads (GameState, NetworkClient), Runner, and scene scripts
├── web/                 # Exported Godot Web build published by Render Static Site
├── scripts/             # Automation scripts (export-web.ps1, build-font.py)
├── render.yaml          # Render Blueprint (WebSocket server + Static Site)
├── AGENTS.md            # Technical guide and conventions for development and coding agents
└── README.md
```

---

## 1. Run the Server (`server/`)

Requires **Node.js 20+**.

```bash
cd server
npm install
npm run dev
```

By default, the server listens on port `8080` in **dual-stack mode (IPv4 + IPv6)** and exposes a health endpoint at `http://127.0.0.1:8080/health`.

Optional environment variables:
- `PORT`: HTTP/WS port (default `8080`).
- `HOST`: Specific network interface to bind (if omitted, listens on IPv4 + IPv6 so `127.0.0.1`, `localhost`, and local Wi-Fi clients can connect).

### Typecheck, Build, and Test

```bash
cd server
npm run typecheck
npm run build
npm test
npm start
```

---

## 2. Run the Game in Godot (`godot/`)

1. Install **Godot 4.3+** (tested on Godot 4.7.2, standard GDScript edition).
2. Open Godot → **Import** → select `godot/project.godot`.
3. Press **F5** to play:
   - **Offline:** open **Practice vs Bots**.
   - **Local multiplayer:** start `server/` (`npm run dev`), confirm the URL in **Options** is `ws://127.0.0.1:8080`, and launch 2 instances from Godot (*Debug → Customize Run Instances → 2*).

---

## 3. Web Export and Cloud Deployment (Render)

### Export the Web Client Locally (Windows)

Make sure Godot export templates are installed and `godot_console` is available in your `PATH`, then run:

```powershell
.\scripts\export-web.ps1
```

This exports the single-threaded WebAssembly client into `web/` and writes a local default `web/config.js`.

### Deploy with Render Blueprint

The included `render.yaml` defines two services:
- **`acid-trip-server`**: Node.js WebSocket server (`rootDir: server`, health check at `/health`).
- **`acid-trip-web`**: Static Site serving `web/`, automatically generating `web/config.js` with `wss://` and `https://.../health` pointing to `acid-trip-server`.

---

## 4. Play on Mobile and Export to Android

### Play Over Local Wi-Fi
1. Start the server on your PC (`npm run dev` in `server/`).
2. Find your PC's local IP address (e.g., `192.168.1.25`) and allow port `8080` through the firewall.
3. On your phone, open **Options** and set the server URL to `ws://192.168.1.25:8080`.
4. For public internet deployments (Render, Railway, Fly.io, or a VPS with Nginx/Caddy), always use `wss://your-domain`.

### Export an Android APK / AAB in Godot 4
1. In Godot: **Editor → Manage Export Templates** and download templates matching your Godot version.
2. Configure the **Android SDK** and OpenJDK in **Editor → Editor Settings → Export → Android**.
3. Open **Project → Export → Add → Android**, enable `arm64-v8a` and the `INTERNET` permission, and export your `.apk` or `.aab`.
