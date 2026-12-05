import crypto from "node:crypto";
import http from "node:http";
import type { AddressInfo } from "node:net";
import { WebSocketServer, WebSocket } from "ws";
import { RoomManager, type RoomManagerOptions } from "./roomManager.js";
import type { ClientMessage, ServerMessage } from "./types.js";

export interface AcidTripServerOptions {
  port?: number;
  host?: string;
  heartbeatIntervalMs?: number;
  roomManager?: RoomManagerOptions;
}

export interface AcidTripServerHandle {
  httpServer: http.Server;
  wss: WebSocketServer;
  roomManager: RoomManager;
  port: number;
  close: () => Promise<void>;
}

interface AliveWebSocket extends WebSocket {
  isAlive?: boolean;
}

export async function createAcidTripServer(
  options: AcidTripServerOptions = {}
): Promise<AcidTripServerHandle> {
  const port = options.port ?? Number(process.env.PORT ?? 8080);
  const host = options.host ?? process.env.HOST;
  const heartbeatIntervalMs = options.heartbeatIntervalMs ?? 30_000;
  const startedAt = Date.now();

  const sockets = new Map<string, AliveWebSocket>();

  const sendToClient = (clientId: string, message: ServerMessage): void => {
    const ws = sockets.get(clientId);
    if (!ws || ws.readyState !== WebSocket.OPEN) return;
    ws.send(JSON.stringify(message));
  };

  const roomManager = new RoomManager(sendToClient, options.roomManager);

  const httpServer = http.createServer((req, res) => {
    const urlPath = (req.url ?? "/").split("?")[0];

    if (urlPath === "/health") {
      const corsHeaders = {
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Methods": "GET, HEAD, OPTIONS",
        "Access-Control-Allow-Headers": "Content-Type",
        "Cache-Control": "no-store",
      };

      if (req.method === "OPTIONS") {
        res.writeHead(204, corsHeaders);
        res.end();
        return;
      }

      if (req.method === "GET" || req.method === "HEAD") {
        const stats = roomManager.getStats();
        const body = JSON.stringify({
          status: "ok",
          service: "acid-trip-server",
          uptimeSeconds: Math.floor((Date.now() - startedAt) / 1000),
          ...stats,
        });
        res.writeHead(200, {
          ...corsHeaders,
          "Content-Type": "application/json; charset=utf-8",
        });
        res.end(req.method === "HEAD" ? undefined : body);
        return;
      }
    }

    res.writeHead(404, { "Content-Type": "application/json; charset=utf-8" });
    res.end(JSON.stringify({ error: "Not Found" }));
  });

  const wss = new WebSocketServer({ server: httpServer });

  wss.on("connection", (ws: AliveWebSocket) => {
    ws.isAlive = true;
    ws.on("pong", () => {
      ws.isAlive = true;
    });

    // Register socket before connectClient sends initial welcome/rooms messages.
    const clientId = crypto.randomUUID();
    sockets.set(clientId, ws);
    roomManager.connectClient(clientId);

    ws.on("message", (rawData) => {
      const text = typeof rawData === "string" ? rawData : rawData.toString("utf-8");
      if (text.length > 16_384) {
        sendToClient(clientId, {
          type: "error",
          payload: { code: "PAYLOAD_TOO_LARGE", message: "Mensaje demasiado grande." },
        });
        return;
      }

      let parsed: unknown;
      try {
        parsed = JSON.parse(text);
      } catch {
        sendToClient(clientId, {
          type: "error",
          payload: { code: "INVALID_JSON", message: "Formato JSON inválido." },
        });
        return;
      }

      if (!parsed || typeof parsed !== "object" || typeof (parsed as { type?: unknown }).type !== "string") {
        sendToClient(clientId, {
          type: "error",
          payload: { code: "INVALID_MESSAGE", message: "Falta el campo type." },
        });
        return;
      }

      roomManager.handleMessage(clientId, parsed as ClientMessage);
    });

    ws.on("close", () => {
      sockets.delete(clientId);
      roomManager.disconnectClient(clientId);
    });

    ws.on("error", () => {
      sockets.delete(clientId);
      roomManager.disconnectClient(clientId);
    });
  });

  const heartbeatTimer = setInterval(() => {
    for (const [id, ws] of sockets.entries()) {
      if (ws.isAlive === false) {
        sockets.delete(id);
        roomManager.disconnectClient(id);
        ws.terminate();
        continue;
      }
      ws.isAlive = false;
      ws.ping();
    }
  }, heartbeatIntervalMs);

  await new Promise<void>((resolve, reject) => {
    httpServer.once("error", reject);
    const onListen = () => {
      httpServer.off("error", reject);
      resolve();
    };
    if (host) {
      httpServer.listen(port, host, onListen);
    } else {
      httpServer.listen(port, onListen);
    }
  });

  const address = httpServer.address() as AddressInfo;
  const boundPort = address.port;

  const close = async (): Promise<void> => {
    clearInterval(heartbeatTimer);
    roomManager.dispose();
    for (const ws of sockets.values()) {
      ws.terminate();
    }
    sockets.clear();
    await new Promise<void>((resolve) => wss.close(() => resolve()));
    await new Promise<void>((resolve) => httpServer.close(() => resolve()));
  };

  return {
    httpServer,
    wss,
    roomManager,
    port: boundPort,
    close,
  };
}
