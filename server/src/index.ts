import { createAcidTripServer } from "./server.js";

async function main(): Promise<void> {
  const port = Number(process.env.PORT ?? 8080);
  const host = process.env.HOST;

  const handle = await createAcidTripServer({ port, host });
  const displayHost = host ?? "localhost";
  console.log(`[Acid-Trip WS] Listening on ws://${displayHost}:${handle.port} (IPv4 + IPv6)`);
  console.log(`[Acid-Trip WS] Health endpoint: http://${displayHost}:${handle.port}/health`);

  const shutdown = async (signal: string): Promise<void> => {
    console.log(`[Acid-Trip WS] Received ${signal}, shutting down...`);
    await handle.close();
    process.exit(0);
  };

  process.on("SIGINT", () => void shutdown("SIGINT"));
  process.on("SIGTERM", () => void shutdown("SIGTERM"));
}

main().catch((err) => {
  console.error("[Acid-Trip WS] Fatal startup error:", err);
  process.exit(1);
});
