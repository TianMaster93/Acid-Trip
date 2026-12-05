import crypto from "node:crypto";
import { StepRateLimiter, type StepRateLimiterOptions } from "./antiSpam.js";
import {
  COUNTDOWN_SECONDS,
  DEFAULT_DISTANCE,
  DEFAULT_MAX_PLAYERS,
  DISTANCE_PRESETS,
  MAX_DISTANCE,
  MAX_PLAYERS_LIMIT,
  MIN_DISTANCE,
  MIN_PLAYERS_LIMIT,
  isValidCharacter,
  sanitizeName,
  type CharacterId,
  type ClientMessage,
  type CreateRoomPayload,
  type HelloPayload,
  type JoinRoomPayload,
  type PlayerPublicState,
  type RacePlayerSnapshot,
  type RankingEntry,
  type RoomState,
  type RoomStatus,
  type RoomSummary,
  type ServerMessage,
  type SetReadyPayload,
  type StepPayload,
} from "./types.js";

export type SendMessageFn = (clientId: string, message: ServerMessage) => void;

export interface RoomManagerOptions {
  countdownSeconds?: number;
  countdownTickMs?: number;
  finishGraceMs?: number;
  stepLimiter?: Partial<StepRateLimiterOptions>;
  now?: () => number;
}

interface PlayerInternal {
  id: string;
  name: string;
  character: CharacterId;
  roomId: string | null;
  ready: boolean;
  position: number;
  finished: boolean;
  finishTimeMs: number | null;
}

interface RoomInternal {
  id: string;
  name: string;
  distance: number;
  password: string | null;
  maxPlayers: number;
  status: RoomStatus;
  hostId: string;
  playerIds: string[];
  startedAt: number | null;
  countdownTimer: NodeJS.Timeout | null;
  finishGraceTimer: NodeJS.Timeout | null;
}

export class RoomManager {
  private readonly players = new Map<string, PlayerInternal>();
  private readonly rooms = new Map<string, RoomInternal>();
  private readonly stepLimiter: StepRateLimiter;
  private readonly send: SendMessageFn;
  private readonly countdownSeconds: number;
  private readonly countdownTickMs: number;
  private readonly finishGraceMs: number;
  private readonly now: () => number;

  constructor(send: SendMessageFn, options: RoomManagerOptions = {}) {
    this.send = send;
    this.countdownSeconds = options.countdownSeconds ?? COUNTDOWN_SECONDS;
    this.countdownTickMs = options.countdownTickMs ?? 1000;
    this.finishGraceMs = options.finishGraceMs ?? 4000;
    this.stepLimiter = new StepRateLimiter(options.stepLimiter);
    this.now = options.now ?? (() => Date.now());
  }

  connectClient(clientId = crypto.randomUUID()): string {
    const suffix = clientId.slice(0, 4).toUpperCase();
    const player: PlayerInternal = {
      id: clientId,
      name: `Lemon_${suffix}`,
      character: "lemon_1",
      roomId: null,
      ready: false,
      position: 0,
      finished: false,
      finishTimeMs: null,
    };
    this.players.set(clientId, player);

    this.send(clientId, {
      type: "welcome",
      payload: {
        clientId,
        name: player.name,
        character: player.character,
        config: {
          distances: DISTANCE_PRESETS,
          maxPlayers: MAX_PLAYERS_LIMIT,
        },
      },
    });
    this.send(clientId, {
      type: "rooms_list",
      payload: { rooms: this.getRoomSummaries() },
    });

    return clientId;
  }

  disconnectClient(clientId: string): void {
    const player = this.players.get(clientId);
    if (!player) return;

    if (player.roomId) {
      this.removePlayerFromRoom(clientId, player.roomId, false);
    }

    this.stepLimiter.remove(clientId);
    this.players.delete(clientId);
  }

  handleMessage(clientId: string, msg: ClientMessage): void {
    const player = this.players.get(clientId);
    if (!player) return;

    switch (msg.type) {
      case "hello":
        this.handleHello(player, msg.payload);
        break;
      case "list_rooms":
        this.send(clientId, {
          type: "rooms_list",
          payload: { rooms: this.getRoomSummaries() },
        });
        break;
      case "create_room":
        this.handleCreateRoom(player, msg.payload);
        break;
      case "join_room":
        this.handleJoinRoom(player, msg.payload);
        break;
      case "leave_room":
        if (player.roomId) {
          this.removePlayerFromRoom(clientId, player.roomId, true);
        }
        break;
      case "set_ready":
        this.handleSetReady(player, msg.payload);
        break;
      case "start_race":
        this.handleStartRace(player);
        break;
      case "return_to_lobby":
        this.handleReturnToLobby(player);
        break;
      case "step":
        this.handleStep(player, msg.payload);
        break;
      case "ping":
        this.send(clientId, {
          type: "pong",
          payload: { ts: msg.payload?.ts ?? this.now() },
        });
        break;
      default:
        this.sendError(clientId, "UNKNOWN_MESSAGE", "Tipo de mensaje no soportado.");
    }
  }

  getStats(): { clients: number; rooms: number; activeRaces: number } {
    let activeRaces = 0;
    for (const room of this.rooms.values()) {
      if (room.status === "racing" || room.status === "countdown") {
        activeRaces += 1;
      }
    }
    return {
      clients: this.players.size,
      rooms: this.rooms.size,
      activeRaces,
    };
  }

  getRoomSummaries(): RoomSummary[] {
    const summaries: RoomSummary[] = [];
    for (const room of this.rooms.values()) {
      const host = this.players.get(room.hostId);
      summaries.push({
        id: room.id,
        name: room.name,
        distance: room.distance,
        status: room.status,
        hasPassword: room.password !== null,
        playerCount: room.playerIds.length,
        maxPlayers: room.maxPlayers,
        hostName: host?.name ?? "Host",
      });
    }
    return summaries;
  }

  getRoomState(roomId: string): RoomState | null {
    const room = this.rooms.get(roomId);
    if (!room) return null;
    return this.serializeRoom(room);
  }

  dispose(): void {
    for (const room of this.rooms.values()) {
      this.clearRoomTimers(room);
    }
    this.rooms.clear();
    this.players.clear();
  }

  private handleHello(player: PlayerInternal, payload?: HelloPayload): void {
    if (payload?.name !== undefined) {
      player.name = sanitizeName(payload.name, player.name);
    }
    if (payload?.character !== undefined && isValidCharacter(payload.character)) {
      player.character = payload.character;
    }

    if (player.roomId) {
      const room = this.rooms.get(player.roomId);
      if (room) {
        this.broadcastRoomUpdate(room);
        this.broadcastRoomsList();
      }
    }
  }

  private handleCreateRoom(player: PlayerInternal, payload?: CreateRoomPayload): void {
    if (player.roomId) {
      this.removePlayerFromRoom(player.id, player.roomId, false);
    }

    const roomId = crypto.randomBytes(4).toString("hex");
    const defaultRoomName = `Sala ${roomId.slice(0, 4).toUpperCase()}`;
    const name = sanitizeName(payload?.name, defaultRoomName);

    const rawDistance = Number(payload?.distance ?? DEFAULT_DISTANCE);
    const distance = Number.isFinite(rawDistance)
      ? Math.max(MIN_DISTANCE, Math.min(MAX_DISTANCE, Math.round(rawDistance)))
      : DEFAULT_DISTANCE;

    const rawMax = Number(payload?.maxPlayers ?? DEFAULT_MAX_PLAYERS);
    const maxPlayers = Number.isFinite(rawMax)
      ? Math.max(MIN_PLAYERS_LIMIT, Math.min(MAX_PLAYERS_LIMIT, Math.round(rawMax)))
      : DEFAULT_MAX_PLAYERS;

    const rawPassword = typeof payload?.password === "string" ? payload.password.trim() : "";
    const password = rawPassword.length > 0 ? rawPassword.slice(0, 32) : null;

    player.roomId = roomId;
    player.ready = true;
    player.position = 0;
    player.finished = false;
    player.finishTimeMs = null;

    const room: RoomInternal = {
      id: roomId,
      name,
      distance,
      password,
      maxPlayers,
      status: "waiting",
      hostId: player.id,
      playerIds: [player.id],
      startedAt: null,
      countdownTimer: null,
      finishGraceTimer: null,
    };

    this.rooms.set(roomId, room);
    this.send(player.id, {
      type: "room_joined",
      payload: { room: this.serializeRoom(room) },
    });
    this.broadcastRoomsList();
  }

  private handleJoinRoom(player: PlayerInternal, payload?: JoinRoomPayload): void {
    const roomId = payload?.roomId;
    if (!roomId || typeof roomId !== "string") {
      this.sendError(player.id, "INVALID_ROOM", "ID de sala inválido.");
      return;
    }

    const room = this.rooms.get(roomId);
    if (!room) {
      this.sendError(player.id, "ROOM_NOT_FOUND", "La sala no existe o fue cerrada.");
      return;
    }

    if (room.playerIds.includes(player.id)) {
      this.send(player.id, {
        type: "room_joined",
        payload: { room: this.serializeRoom(room) },
      });
      return;
    }

    if (room.status !== "waiting") {
      this.sendError(player.id, "RACE_IN_PROGRESS", "La carrera ya comenzó en esta sala.");
      return;
    }

    if (room.playerIds.length >= room.maxPlayers) {
      this.sendError(player.id, "ROOM_FULL", "La sala está llena.");
      return;
    }

    if (room.password !== null) {
      const provided = typeof payload?.password === "string" ? payload.password.trim() : "";
      if (provided !== room.password) {
        this.sendError(player.id, "INVALID_PASSWORD", "Contraseña incorrecta.");
        return;
      }
    }

    if (player.roomId && player.roomId !== roomId) {
      this.removePlayerFromRoom(player.id, player.roomId, false);
    }

    player.roomId = room.id;
    player.ready = false;
    player.position = 0;
    player.finished = false;
    player.finishTimeMs = null;
    room.playerIds.push(player.id);

    this.send(player.id, {
      type: "room_joined",
      payload: { room: this.serializeRoom(room) },
    });
    this.broadcastRoomUpdate(room);
    this.broadcastRoomsList();
  }

  private handleSetReady(player: PlayerInternal, payload?: SetReadyPayload): void {
    if (!player.roomId) {
      this.sendError(player.id, "NOT_IN_ROOM", "No estás dentro de una sala.");
      return;
    }
    const room = this.rooms.get(player.roomId);
    if (!room || room.status !== "waiting") return;

    player.ready = typeof payload?.ready === "boolean" ? payload.ready : !player.ready;
    this.broadcastRoomUpdate(room);
  }

  private handleStartRace(player: PlayerInternal): void {
    if (!player.roomId) {
      this.sendError(player.id, "NOT_IN_ROOM", "No estás dentro de una sala.");
      return;
    }

    const room = this.rooms.get(player.roomId);
    if (!room) return;

    if (room.hostId !== player.id) {
      this.sendError(player.id, "NOT_HOST", "Solo el anfitrión puede iniciar la carrera.");
      return;
    }

    if (room.status !== "waiting") {
      this.sendError(player.id, "INVALID_STATE", "La sala no está esperando para iniciar.");
      return;
    }

    const nonHostPlayers = room.playerIds
      .filter((id) => id !== room.hostId)
      .map((id) => this.players.get(id))
      .filter((p): p is PlayerInternal => Boolean(p));

    if (nonHostPlayers.some((p) => !p.ready)) {
      this.sendError(
        player.id,
        "PLAYERS_NOT_READY",
        "Todos los jugadores deben marcar Listo antes de iniciar."
      );
      return;
    }

    this.beginCountdown(room);
  }

  private handleReturnToLobby(player: PlayerInternal): void {
    if (!player.roomId) return;
    const room = this.rooms.get(player.roomId);
    if (!room) return;
    if (room.status !== "finished") return;

    this.clearRoomTimers(room);
    room.status = "waiting";
    room.startedAt = null;
    for (const id of room.playerIds) {
      const p = this.players.get(id);
      if (!p) continue;
      p.position = 0;
      p.finished = false;
      p.finishTimeMs = null;
      p.ready = id === room.hostId;
    }

    this.broadcastRoomUpdate(room);
    this.broadcastRoomsList();
  }

  private handleStep(player: PlayerInternal, payload?: StepPayload): void {
    if (!player.roomId) return;
    const room = this.rooms.get(player.roomId);
    if (!room || room.status !== "racing") return;
    if (player.finished) return;

    const nowMs = this.now();
    const requested = typeof payload?.amount === "number" ? payload.amount : 1;
    const accepted = this.stepLimiter.consume(player.id, requested, nowMs);
    if (accepted <= 0) return;

    player.position = Math.min(room.distance, player.position + accepted);

    if (player.position >= room.distance) {
      player.finished = true;
      player.finishTimeMs = Math.max(0, nowMs - (room.startedAt ?? nowMs));
    }

    this.broadcastRaceState(room);

    const participants = this.getRoomPlayers(room);
    const allFinished = participants.length > 0 && participants.every((p) => p.finished);
    if (allFinished) {
      this.finishRace(room);
      return;
    }

    if (player.finished && !room.finishGraceTimer) {
      room.finishGraceTimer = setTimeout(() => {
        room.finishGraceTimer = null;
        if (this.rooms.has(room.id) && room.status === "racing") {
          this.finishRace(room);
        }
      }, this.finishGraceMs);
    }
  }

  private beginCountdown(room: RoomInternal): void {
    this.clearRoomTimers(room);
    room.status = "countdown";
    room.startedAt = null;

    for (const id of room.playerIds) {
      const p = this.players.get(id);
      if (!p) continue;
      p.position = 0;
      p.finished = false;
      p.finishTimeMs = null;
    }

    this.broadcastRoomUpdate(room);
    this.broadcastRoomsList();

    let remaining = this.countdownSeconds;
    if (remaining <= 0) {
      this.startRaceNow(room);
      return;
    }

    this.broadcastToRoom(room, {
      type: "countdown",
      payload: { seconds: remaining },
    });

    room.countdownTimer = setInterval(() => {
      if (!this.rooms.has(room.id) || room.status !== "countdown") {
        this.clearRoomTimers(room);
        return;
      }
      remaining -= 1;
      if (remaining > 0) {
        this.broadcastToRoom(room, {
          type: "countdown",
          payload: { seconds: remaining },
        });
      } else {
        this.clearRoomTimers(room);
        this.startRaceNow(room);
      }
    }, this.countdownTickMs);
  }

  private startRaceNow(room: RoomInternal): void {
    const nowMs = this.now();
    room.status = "racing";
    room.startedAt = nowMs;

    for (const id of room.playerIds) {
      this.stepLimiter.reset(id, nowMs);
    }

    this.broadcastRoomUpdate(room);
    this.broadcastToRoom(room, {
      type: "race_started",
      payload: {
        roomId: room.id,
        distance: room.distance,
        startedAt: nowMs,
      },
    });
    this.broadcastRaceState(room);
    this.broadcastRoomsList();
  }

  private finishRace(room: RoomInternal): void {
    this.clearRoomTimers(room);
    room.status = "finished";

    const nowMs = this.now();
    const durationMs = Math.max(0, nowMs - (room.startedAt ?? nowMs));
    const participants = this.getRoomPlayers(room);

    const sorted = [...participants].sort((a, b) => {
      if (a.finished && b.finished) {
        return (a.finishTimeMs ?? Number.MAX_SAFE_INTEGER) - (b.finishTimeMs ?? Number.MAX_SAFE_INTEGER);
      }
      if (a.finished !== b.finished) {
        return a.finished ? -1 : 1;
      }
      return b.position - a.position;
    });

    const rankings: RankingEntry[] = sorted.map((p, index) => ({
      rank: index + 1,
      id: p.id,
      name: p.name,
      character: p.character,
      position: p.position,
      finished: p.finished,
      finishTimeMs: p.finishTimeMs,
    }));

    this.broadcastToRoom(room, {
      type: "race_finished",
      payload: { rankings, durationMs },
    });
    this.broadcastRoomUpdate(room);
    this.broadcastRoomsList();
  }

  private removePlayerFromRoom(clientId: string, roomId: string, notifyClient: boolean): void {
    const room = this.rooms.get(roomId);
    const player = this.players.get(clientId);

    if (player) {
      player.roomId = null;
      player.ready = false;
      player.position = 0;
      player.finished = false;
      player.finishTimeMs = null;
    }

    if (notifyClient) {
      this.send(clientId, { type: "room_left", payload: {} });
    }

    if (!room) return;

    room.playerIds = room.playerIds.filter((id) => id !== clientId);

    if (room.playerIds.length === 0) {
      this.clearRoomTimers(room);
      this.rooms.delete(room.id);
      this.broadcastRoomsList();
      return;
    }

    // Automatic host migration
    if (room.hostId === clientId) {
      const nextHostId = room.playerIds[0];
      room.hostId = nextHostId;
      const nextHost = this.players.get(nextHostId);
      if (nextHost && room.status === "waiting") {
        nextHost.ready = true;
      }
    }

    if (room.status === "racing") {
      const remaining = this.getRoomPlayers(room);
      if (remaining.length > 0 && remaining.every((p) => p.finished)) {
        this.finishRace(room);
        return;
      }
      this.broadcastRaceState(room);
    }

    this.broadcastRoomUpdate(room);
    this.broadcastRoomsList();
  }

  private clearRoomTimers(room: RoomInternal): void {
    if (room.countdownTimer) {
      clearInterval(room.countdownTimer);
      room.countdownTimer = null;
    }
    if (room.finishGraceTimer) {
      clearTimeout(room.finishGraceTimer);
      room.finishGraceTimer = null;
    }
  }

  private getRoomPlayers(room: RoomInternal): PlayerInternal[] {
    return room.playerIds
      .map((id) => this.players.get(id))
      .filter((p): p is PlayerInternal => Boolean(p));
  }

  private serializeRoom(room: RoomInternal): RoomState {
    const players: PlayerPublicState[] = this.getRoomPlayers(room).map((p) => ({
      id: p.id,
      name: p.name,
      character: p.character,
      ready: p.ready,
      isHost: p.id === room.hostId,
      position: p.position,
      finished: p.finished,
      finishTimeMs: p.finishTimeMs,
    }));

    return {
      id: room.id,
      name: room.name,
      distance: room.distance,
      status: room.status,
      hasPassword: room.password !== null,
      maxPlayers: room.maxPlayers,
      hostId: room.hostId,
      players,
    };
  }

  private broadcastToRoom(room: RoomInternal, message: ServerMessage): void {
    for (const id of room.playerIds) {
      this.send(id, message);
    }
  }

  private broadcastRoomUpdate(room: RoomInternal): void {
    this.broadcastToRoom(room, {
      type: "room_updated",
      payload: { room: this.serializeRoom(room) },
    });
  }

  private broadcastRaceState(room: RoomInternal): void {
    const snapshot: RacePlayerSnapshot[] = this.getRoomPlayers(room).map((p) => ({
      id: p.id,
      position: p.position,
      finished: p.finished,
      finishTimeMs: p.finishTimeMs,
    }));
    this.broadcastToRoom(room, {
      type: "race_state",
      payload: { players: snapshot },
    });
  }

  private broadcastRoomsList(): void {
    const message: ServerMessage = {
      type: "rooms_list",
      payload: { rooms: this.getRoomSummaries() },
    };
    for (const clientId of this.players.keys()) {
      this.send(clientId, message);
    }
  }

  private sendError(clientId: string, code: string, message: string): void {
    this.send(clientId, {
      type: "error",
      payload: { code, message },
    });
  }
}
