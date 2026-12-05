export const VALID_CHARACTERS = [
  "lemon_1",
  "lemon_2",
  "lemon_3",
  "lemon_4",
  "lemon_5",
  "grape",
  "orange",
  "pummel",
] as const;

export type CharacterId = (typeof VALID_CHARACTERS)[number];

export const DISTANCE_PRESETS = [250, 500, 1000] as const;
export const DEFAULT_DISTANCE = 500;
export const MIN_DISTANCE = 100;
export const MAX_DISTANCE = 3000;
export const DEFAULT_MAX_PLAYERS = 6;
export const MIN_PLAYERS_LIMIT = 2;
export const MAX_PLAYERS_LIMIT = 6;
export const COUNTDOWN_SECONDS = 3;

export type RoomStatus = "waiting" | "countdown" | "racing" | "finished";

export interface PlayerPublicState {
  id: string;
  name: string;
  character: CharacterId;
  ready: boolean;
  isHost: boolean;
  position: number;
  finished: boolean;
  finishTimeMs: number | null;
}

export interface RoomSummary {
  id: string;
  name: string;
  distance: number;
  status: RoomStatus;
  hasPassword: boolean;
  playerCount: number;
  maxPlayers: number;
  hostName: string;
}

export interface RoomState {
  id: string;
  name: string;
  distance: number;
  status: RoomStatus;
  hasPassword: boolean;
  maxPlayers: number;
  hostId: string;
  players: PlayerPublicState[];
}

export interface RacePlayerSnapshot {
  id: string;
  position: number;
  finished: boolean;
  finishTimeMs: number | null;
}

export interface RankingEntry {
  rank: number;
  id: string;
  name: string;
  character: CharacterId;
  position: number;
  finished: boolean;
  finishTimeMs: number | null;
}

// Client -> Server payloads
export interface HelloPayload {
  name?: string;
  character?: string;
}

export interface CreateRoomPayload {
  name?: string;
  distance?: number;
  password?: string;
  maxPlayers?: number;
}

export interface JoinRoomPayload {
  roomId?: string;
  password?: string;
}

export interface SetReadyPayload {
  ready?: boolean;
}

export interface StepPayload {
  amount?: number;
}

export interface PingPayload {
  ts?: number;
}

export type ClientMessage =
  | { type: "hello"; payload?: HelloPayload }
  | { type: "list_rooms"; payload?: Record<string, never> }
  | { type: "create_room"; payload?: CreateRoomPayload }
  | { type: "join_room"; payload?: JoinRoomPayload }
  | { type: "leave_room"; payload?: Record<string, never> }
  | { type: "set_ready"; payload?: SetReadyPayload }
  | { type: "start_race"; payload?: Record<string, never> }
  | { type: "return_to_lobby"; payload?: Record<string, never> }
  | { type: "step"; payload?: StepPayload }
  | { type: "ping"; payload?: PingPayload };

// Server -> Client messages
export type ServerMessage =
  | {
      type: "welcome";
      payload: {
        clientId: string;
        name: string;
        character: CharacterId;
        config: {
          distances: readonly number[];
          maxPlayers: number;
        };
      };
    }
  | { type: "rooms_list"; payload: { rooms: RoomSummary[] } }
  | { type: "room_joined"; payload: { room: RoomState } }
  | { type: "room_updated"; payload: { room: RoomState } }
  | { type: "room_left"; payload: { reason?: string } }
  | { type: "countdown"; payload: { seconds: number } }
  | {
      type: "race_started";
      payload: { roomId: string; distance: number; startedAt: number };
    }
  | { type: "race_state"; payload: { players: RacePlayerSnapshot[] } }
  | {
      type: "race_finished";
      payload: { rankings: RankingEntry[]; durationMs: number };
    }
  | { type: "error"; payload: { code: string; message: string } }
  | { type: "pong"; payload: { ts: number } };

export function isValidCharacter(value: unknown): value is CharacterId {
  return (
    typeof value === "string" &&
    (VALID_CHARACTERS as readonly string[]).includes(value)
  );
}

export function sanitizeName(raw: unknown, fallback: string): string {
  if (typeof raw !== "string") return fallback;
  const cleaned = raw.trim().replace(/\s+/g, " ").slice(0, 18);
  return cleaned.length > 0 ? cleaned : fallback;
}
