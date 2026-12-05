import { afterEach, describe, expect, it } from "vitest";
import WebSocket from "ws";
import { createAcidTripServer, type AcidTripServerHandle } from "../src/server.js";
import type { ServerMessage } from "../src/types.js";

class TestWsClient {
  private readonly ws: WebSocket;
  private readonly queue: ServerMessage[] = [];
  private readonly waiters: Array<(msg: ServerMessage) => void> = [];

  private constructor(ws: WebSocket) {
    this.ws = ws;
    ws.on("message", (raw) => {
      const parsed = JSON.parse(raw.toString("utf-8")) as ServerMessage;
      const waiter = this.waiters.shift();
      if (waiter) {
        waiter(parsed);
      } else {
        this.queue.push(parsed);
      }
    });
  }

  static async connect(url: string): Promise<TestWsClient> {
    const ws = new WebSocket(url);
    const client = new TestWsClient(ws);
    await new Promise<void>((resolve, reject) => {
      ws.once("open", () => resolve());
      ws.once("error", reject);
    });
    return client;
  }

  send(data: unknown): void {
    this.ws.send(JSON.stringify(data));
  }

  async nextOfType<T extends ServerMessage["type"]>(
    type: T,
    timeoutMs = 3000
  ): Promise<Extract<ServerMessage, { type: T }>> {
    const deadline = Date.now() + timeoutMs;
    while (Date.now() < deadline) {
      const idx = this.queue.findIndex((m) => m.type === type);
      if (idx !== -1) {
        return this.queue.splice(idx, 1)[0] as Extract<ServerMessage, { type: T }>;
      }
      const remaining = Math.max(10, deadline - Date.now());
      const msg = await new Promise<ServerMessage>((resolve, reject) => {
        const timer = setTimeout(() => reject(new Error(`Timeout waiting for ${type}`)), remaining);
        this.waiters.push((m) => {
          clearTimeout(timer);
          resolve(m);
        });
      });
      if (msg.type === type) {
        return msg as Extract<ServerMessage, { type: T }>;
      }
      this.queue.push(msg);
    }
    throw new Error(`Timeout waiting for ${type}`);
  }

  close(): void {
    this.ws.close();
  }
}

describe("WebSocket server integration", () => {
  let server: AcidTripServerHandle | null = null;

  afterEach(async () => {
    if (server) {
      await server.close();
      server = null;
    }
  });

  it("serves /health and runs a 2-player WebSocket race end-to-end", async () => {
    server = await createAcidTripServer({
      port: 0,
      host: "127.0.0.1",
      roomManager: {
        countdownSeconds: 1,
        countdownTickMs: 30,
        finishGraceMs: 100,
        stepLimiter: { maxStepsPerSecond: 1000, maxBurst: 200, maxAmountPerMessage: 50 },
      },
    });

    const healthRes = await fetch(`http://127.0.0.1:${server.port}/health`);
    expect(healthRes.status).toBe(200);
    expect(healthRes.headers.get("access-control-allow-origin")).toBe("*");
    const healthJson = (await healthRes.json()) as { status: string; clients: number };
    expect(healthJson.status).toBe("ok");

    const preflightRes = await fetch(`http://127.0.0.1:${server.port}/health`, { method: "OPTIONS" });
    expect(preflightRes.status).toBe(204);
    expect(preflightRes.headers.get("access-control-allow-origin")).toBe("*");

    const wsUrl = `ws://127.0.0.1:${server.port}`;
    const c1 = await TestWsClient.connect(wsUrl);
    const c2 = await TestWsClient.connect(wsUrl);

    const w1 = await c1.nextOfType("welcome");
    const w2 = await c2.nextOfType("welcome");
    expect(w1.payload.clientId).not.toBe(w2.payload.clientId);

    c1.send({ type: "hello", payload: { name: "Jugador1", character: "orange" } });
    c2.send({ type: "hello", payload: { name: "Jugador2", character: "lemon_3" } });

    c1.send({ type: "create_room", payload: { name: "Sala WS", distance: 100 } });
    const joined1 = await c1.nextOfType("room_joined");
    const roomId = joined1.payload.room.id;

    c2.send({ type: "join_room", payload: { roomId } });
    await c2.nextOfType("room_joined");

    c2.send({ type: "set_ready", payload: { ready: true } });
    await c1.nextOfType("room_updated");

    c1.send({ type: "start_race" });
    await c1.nextOfType("countdown");
    await c1.nextOfType("race_started");
    await c2.nextOfType("race_started");

    c1.send({ type: "step", payload: { amount: 50 } });
    c1.send({ type: "step", payload: { amount: 50 } });

    const finished = await c1.nextOfType("race_finished");
    expect(finished.payload.rankings[0].id).toBe(w1.payload.clientId);
    expect(finished.payload.rankings[0].finished).toBe(true);

    c1.close();
    c2.close();
  });
});
