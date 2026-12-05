import { describe, expect, it } from "vitest";
import { StepRateLimiter } from "../src/antiSpam.js";
import { RoomManager } from "../src/roomManager.js";
import type { ServerMessage } from "../src/types.js";

function createTestHarness() {
  const sent = new Map<string, ServerMessage[]>();
  let fakeNow = 1_000_000;

  const manager = new RoomManager(
    (clientId, message) => {
      const list = sent.get(clientId) ?? [];
      list.push(message);
      sent.set(clientId, list);
    },
    {
      countdownSeconds: 0,
      finishGraceMs: 50,
      now: () => fakeNow,
      stepLimiter: { maxStepsPerSecond: 10, maxBurst: 5, maxAmountPerMessage: 5 },
    }
  );

  const advanceTime = (ms: number) => {
    fakeNow += ms;
  };

  const getMessages = (clientId: string) => sent.get(clientId) ?? [];
  const lastOfType = <T extends ServerMessage["type"]>(
    clientId: string,
    type: T
  ): Extract<ServerMessage, { type: T }> | undefined => {
    const msgs = getMessages(clientId).filter(
      (m): m is Extract<ServerMessage, { type: T }> => m.type === type
    );
    return msgs[msgs.length - 1];
  };

  return { manager, advanceTime, getMessages, lastOfType };
}

describe("StepRateLimiter", () => {
  it("caps bursts and refills gradually over time", () => {
    const limiter = new StepRateLimiter({
      maxStepsPerSecond: 10,
      maxBurst: 5,
      maxAmountPerMessage: 5,
    });
    limiter.reset("p1", 1000);

    expect(limiter.consume("p1", 5, 1000)).toBe(5);
    expect(limiter.consume("p1", 5, 1000)).toBe(0);
    expect(limiter.getViolations("p1")).toBe(1);

    // After 300ms at 10 steps/sec -> 3 tokens
    expect(limiter.consume("p1", 5, 1300)).toBe(3);
  });
});

describe("RoomManager", () => {
  it("handles room creation, password validation, ready check, and host migration", () => {
    const { manager, lastOfType } = createTestHarness();
    const hostId = manager.connectClient("host-1");
    const guestId = manager.connectClient("guest-1");

    manager.handleMessage(hostId, {
      type: "hello",
      payload: { name: "Sebas", character: "grape" },
    });
    manager.handleMessage(guestId, {
      type: "hello",
      payload: { name: "Ana", character: "pummel" },
    });

    manager.handleMessage(hostId, {
      type: "create_room",
      payload: { name: "Copa Acida", distance: 100, password: "123", maxPlayers: 4 },
    });

    const joined = lastOfType(hostId, "room_joined");
    expect(joined).toBeDefined();
    const roomId = joined!.payload.room.id;
    expect(joined!.payload.room.hasPassword).toBe(true);

    // Wrong password rejected
    manager.handleMessage(guestId, {
      type: "join_room",
      payload: { roomId, password: "wrong" },
    });
    expect(lastOfType(guestId, "error")?.payload.code).toBe("INVALID_PASSWORD");

    // Correct password accepted
    manager.handleMessage(guestId, {
      type: "join_room",
      payload: { roomId, password: "123" },
    });
    expect(lastOfType(guestId, "room_joined")?.payload.room.players).toHaveLength(2);

    // Host cannot start until guest marks ready
    manager.handleMessage(hostId, { type: "start_race" });
    expect(lastOfType(hostId, "error")?.payload.code).toBe("PLAYERS_NOT_READY");

    // Host disconnects -> guest becomes new host automatically
    manager.disconnectClient(hostId);
    const updated = lastOfType(guestId, "room_updated");
    expect(updated?.payload.room.hostId).toBe(guestId);
    expect(updated?.payload.room.players[0].isHost).toBe(true);

    manager.dispose();
  });

  it("completes a race with anti-spam and produces ordered podium rankings", () => {
    const { manager, advanceTime, lastOfType } = createTestHarness();
    const p1 = manager.connectClient("p1");
    const p2 = manager.connectClient("p2");

    manager.handleMessage(p1, {
      type: "create_room",
      payload: { name: "Sprint", distance: 100, maxPlayers: 4 },
    });
    const roomId = lastOfType(p1, "room_joined")!.payload.room.id;

    manager.handleMessage(p2, { type: "join_room", payload: { roomId } });
    manager.handleMessage(p2, { type: "set_ready", payload: { ready: true } });
    manager.handleMessage(p1, { type: "start_race" });

    expect(lastOfType(p1, "race_started")).toBeDefined();

    // Advance p1 to finish over multiple ticks, p2 slower
    for (let i = 0; i < 20; i++) {
      advanceTime(500);
      manager.handleMessage(p1, { type: "step", payload: { amount: 5 } });
      manager.handleMessage(p2, { type: "step", payload: { amount: 3 } });
    }

    // Finish p2 as well
    for (let i = 0; i < 10; i++) {
      advanceTime(500);
      manager.handleMessage(p2, { type: "step", payload: { amount: 5 } });
    }

    const finished = lastOfType(p1, "race_finished");
    expect(finished).toBeDefined();
    expect(finished!.payload.rankings[0].id).toBe(p1);
    expect(finished!.payload.rankings[0].rank).toBe(1);
    expect(finished!.payload.rankings[1].id).toBe(p2);
    expect(finished!.payload.rankings[1].rank).toBe(2);
    expect(finished!.payload.rankings[0].finishTimeMs!).toBeLessThan(
      finished!.payload.rankings[1].finishTimeMs!
    );

    manager.dispose();
  });
});
