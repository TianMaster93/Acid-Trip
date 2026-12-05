export interface StepRateLimiterOptions {
  /** Maximum steps allowed per second per player. */
  maxStepsPerSecond: number;
  /** Maximum burst capacity accumulated in the token bucket. */
  maxBurst: number;
  /** Maximum single-message step amount accepted. */
  maxAmountPerMessage: number;
}

export const DEFAULT_STEP_LIMITER_OPTIONS: StepRateLimiterOptions = {
  maxStepsPerSecond: 38,
  maxBurst: 12,
  maxAmountPerMessage: 5,
};

interface BucketState {
  tokens: number;
  lastRefillMs: number;
  violations: number;
}

/**
 * Token-bucket rate limiter that caps step rate per client so a modified
 * client cannot teleport to the finish line while still allowing fast swipes.
 */
export class StepRateLimiter {
  private readonly buckets = new Map<string, BucketState>();
  private readonly options: StepRateLimiterOptions;

  constructor(options: Partial<StepRateLimiterOptions> = {}) {
    this.options = { ...DEFAULT_STEP_LIMITER_OPTIONS, ...options };
  }

  reset(clientId: string, nowMs = Date.now()): void {
    this.buckets.set(clientId, {
      tokens: this.options.maxBurst,
      lastRefillMs: nowMs,
      violations: 0,
    });
  }

  remove(clientId: string): void {
    this.buckets.delete(clientId);
  }

  /**
   * Returns the accepted integer step increment (>= 0).
   */
  consume(clientId: string, requestedAmount = 1, nowMs = Date.now()): number {
    const clampedRequest = Math.max(
      0,
      Math.min(Math.floor(requestedAmount), this.options.maxAmountPerMessage)
    );
    if (clampedRequest <= 0) return 0;

    let bucket = this.buckets.get(clientId);
    if (!bucket) {
      bucket = {
        tokens: this.options.maxBurst,
        lastRefillMs: nowMs,
        violations: 0,
      };
      this.buckets.set(clientId, bucket);
    }

    const elapsedSec = Math.max(0, (nowMs - bucket.lastRefillMs) / 1000);
    bucket.tokens = Math.min(
      this.options.maxBurst,
      bucket.tokens + elapsedSec * this.options.maxStepsPerSecond
    );
    bucket.lastRefillMs = nowMs;

    const granted = Math.floor(Math.min(clampedRequest, bucket.tokens));
    if (granted <= 0) {
      bucket.violations += 1;
      return 0;
    }

    bucket.tokens -= granted;
    return granted;
  }

  getViolations(clientId: string): number {
    return this.buckets.get(clientId)?.violations ?? 0;
  }
}
