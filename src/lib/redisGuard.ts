import { getUpstashRateLimitStatus } from "@/lib/cache";

/** Upstash REST from Railway regularly exceeds 250ms; keep a bound without false timeouts. */
export const REDIS_TIMEOUT_MS = 1000;
const CIRCUIT_OPEN_MS = 30_000;
const TIMEOUTS_BEFORE_OPEN = 2;

let circuitOpenUntil = 0;
let consecutiveTimeouts = 0;

export function isRedisCircuitOpen(): boolean {
  if (getUpstashRateLimitStatus().isLimited) return true;
  return Date.now() < circuitOpenUntil;
}

export function noteRedisFailure(error?: unknown): void {
  const isTimeout =
    error instanceof Error && error.message === "redis_timeout";
  if (isTimeout) {
    consecutiveTimeouts += 1;
    if (consecutiveTimeouts < TIMEOUTS_BEFORE_OPEN) return;
  } else {
    consecutiveTimeouts = 0;
  }
  circuitOpenUntil = Date.now() + CIRCUIT_OPEN_MS;
}

export function noteRedisSuccess(): void {
  consecutiveTimeouts = 0;
}

export function resetRedisCircuitForTests(): void {
  circuitOpenUntil = 0;
  consecutiveTimeouts = 0;
}

/**
 * Bound a Redis call so a slow or dead Upstash does not stall the request.
 * Two consecutive timeouts, or any other Redis error, open a short circuit.
 */
export async function withRedisDeadline<T>(op: () => Promise<T>): Promise<T> {
  if (isRedisCircuitOpen()) {
    throw new Error("redis_circuit_open");
  }

  let timer: ReturnType<typeof setTimeout> | undefined;
  try {
    const result = await Promise.race([
      op(),
      new Promise<never>((_, reject) => {
        timer = setTimeout(
          () => reject(new Error("redis_timeout")),
          REDIS_TIMEOUT_MS
        );
      }),
    ]);
    noteRedisSuccess();
    return result;
  } catch (error) {
    noteRedisFailure(error);
    throw error;
  } finally {
    if (timer) clearTimeout(timer);
  }
}
