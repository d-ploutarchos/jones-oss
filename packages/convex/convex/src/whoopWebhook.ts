import { httpAction } from "../_generated/server";
import { internal } from "../_generated/api";

/**
 * Whoop Cloud Integration
 *
 * Receives webhooks from Whoop when users complete workouts, sleep, or get recovery scores.
 * Data flow: Whoop Band → Whoop Cloud → Webhook → Convex → agentEvent
 *
 * Whoop webhook events:
 * - workout.updated: User completed a workout
 * - sleep.updated: Sleep session recorded
 * - recovery.updated: Daily recovery score calculated
 */

// =============================================================================
// WEBHOOK ENDPOINT
// =============================================================================

export const webhook = httpAction(async (ctx, request) => {
  // Verify webhook signature (Whoop uses HMAC-SHA256)
  const signature = request.headers.get("x-whoop-signature");
  const webhookSecret = process.env.WHOOP_WEBHOOK_SECRET;
  const isDev = process.env.CONVEX_CLOUD_URL?.includes("localhost") ||
    process.env.NODE_ENV === "development";

  if (!webhookSecret) {
    console.error("[WhoopWebhook] WHOOP_WEBHOOK_SECRET not configured");
    return new Response("Server configuration error", { status: 500 });
  }

  // Get raw body for signature verification
  const body = await request.text();

  // Signature verification policy:
  // - In production: signature is REQUIRED, reject if missing or invalid
  // - In development: log warning if missing, still verify if present
  if (!signature) {
    if (isDev) {
      console.warn("[WhoopWebhook] Missing signature in dev mode - allowing request");
    } else {
      console.error("[WhoopWebhook] Missing signature in production");
      return new Response("Missing signature", { status: 401 });
    }
  } else {
    const isValid = await verifySignatureAsync(body, signature, webhookSecret);
    if (!isValid) {
      console.error("[WhoopWebhook] Invalid signature");
      return new Response("Invalid signature", { status: 401 });
    }
  }

  // Parse the webhook payload
  let payload: WhoopWebhookPayload;
  try {
    payload = JSON.parse(body);
  } catch (e) {
    console.error("[WhoopWebhook] Invalid JSON payload");
    return new Response("Invalid JSON", { status: 400 });
  }

  console.log(`[WhoopWebhook] Received event: ${payload.type}`);

  // Route to appropriate handler
  try {
    switch (payload.type) {
      case "workout.updated":
        await ctx.runMutation(internal.src.whoopInternal.processWorkout, {
          whoopUserId: payload.user_id.toString(),
          data: payload.data,
        });
        break;

      case "sleep.updated":
        await ctx.runMutation(internal.src.whoopInternal.processSleep, {
          whoopUserId: payload.user_id.toString(),
          data: payload.data,
        });
        break;

      case "recovery.updated":
        await ctx.runMutation(internal.src.whoopInternal.processRecovery, {
          whoopUserId: payload.user_id.toString(),
          data: payload.data,
        });
        break;

      default:
        console.log(`[WhoopWebhook] Unhandled event type: ${payload.type}`);
    }

    return new Response("OK", { status: 200 });
  } catch (error) {
    console.error("[WhoopWebhook] Processing error:", error);
    return new Response("Processing error", { status: 500 });
  }
});

// =============================================================================
// SIGNATURE VERIFICATION
// =============================================================================

/**
 * Verify Whoop webhook signature using HMAC-SHA256
 * Uses Web Crypto API which is available in Convex runtime
 */
async function verifySignatureAsync(
  payload: string,
  signature: string,
  secret: string
): Promise<boolean> {
  try {
    // Format: "sha256=<hex>"
    const parts = signature.split("=");
    if (parts.length !== 2 || parts[0] !== "sha256") {
      console.error("[WhoopWebhook] Invalid signature format");
      return false;
    }
    const providedHash = parts[1];

    // Convert secret to key using Web Crypto API
    const encoder = new TextEncoder();
    const keyData = encoder.encode(secret);
    const key = await crypto.subtle.importKey(
      "raw",
      keyData,
      { name: "HMAC", hash: "SHA-256" },
      false,
      ["sign"]
    );

    // Compute HMAC-SHA256
    const payloadData = encoder.encode(payload);
    const signatureBuffer = await crypto.subtle.sign("HMAC", key, payloadData);

    // Convert to hex string
    const computedHash = Array.from(new Uint8Array(signatureBuffer))
      .map((b) => b.toString(16).padStart(2, "0"))
      .join("");

    // Constant-time comparison to prevent timing attacks
    return constantTimeEqual(computedHash, providedHash);
  } catch (error) {
    console.error("[WhoopWebhook] Signature verification error:", error);
    return false;
  }
}

/**
 * Constant-time string comparison to prevent timing attacks
 */
function constantTimeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) {
    return false;
  }

  let result = 0;
  for (let i = 0; i < a.length; i++) {
    result |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return result === 0;
}

// =============================================================================
// TYPES
// =============================================================================

interface WhoopWebhookPayload {
  type: string;
  user_id: number;
  data: WhoopWorkoutData | WhoopSleepData | WhoopRecoveryData;
}

interface WhoopWorkoutData {
  id: number;
  start: string; // ISO timestamp
  end: string;
  sport_id: number;
  score: {
    strain: number; // 0-21 scale
    average_heart_rate: number;
    max_heart_rate: number;
    kilojoules: number;
  };
}

interface WhoopSleepData {
  id: number;
  start: string;
  end: string;
  score: {
    stage_summary: {
      total_in_bed_time_milli: number;
      total_awake_time_milli: number;
      total_light_sleep_time_milli: number;
      total_slow_wave_sleep_time_milli: number;
      total_rem_sleep_time_milli: number;
    };
    sleep_needed: {
      baseline_milli: number;
    };
    respiratory_rate: number;
    sleep_performance_percentage: number;
    sleep_efficiency_percentage: number;
  };
}

interface WhoopRecoveryData {
  cycle_id: number;
  score: {
    recovery_score: number; // 0-100
    resting_heart_rate: number;
    hrv_rmssd_milli: number;
    spo2_percentage: number;
    skin_temp_celsius: number;
  };
}
