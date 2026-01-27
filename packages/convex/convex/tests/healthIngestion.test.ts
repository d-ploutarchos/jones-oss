import { expect, test, describe } from "vitest";
import { api } from "../_generated/api";

/**
 * Gate 1.2: Health Ingestion Tests
 *
 * These tests verify the mutation structure is correct.
 * For integration testing, use the Convex Dashboard or:
 *   npx convex run src/healthIngestion:ingestSleep '{"userId": "...", ...}'
 */

describe("Gate 1.2: Health Ingestion", () => {
  describe("API exports", () => {
    test("ingestSleep mutation is exported", () => {
      expect(api.src.healthIngestion.ingestSleep).toBeDefined();
    });

    test("ingestWorkout mutation is exported", () => {
      expect(api.src.healthIngestion.ingestWorkout).toBeDefined();
    });

    test("ingestHeartRate mutation is exported", () => {
      expect(api.src.healthIngestion.ingestHeartRate).toBeDefined();
    });

    test("ingestSleepBatch mutation is exported", () => {
      expect(api.src.healthIngestion.ingestSleepBatch).toBeDefined();
    });
  });

  describe("Module structure", () => {
    test("healthIngestion module has all required mutations", () => {
      // Convex uses proxies, so we verify each export directly
      // (Object.keys doesn't work with Convex generated API)
      expect(api.src.healthIngestion.ingestSleep).toBeDefined();
      expect(api.src.healthIngestion.ingestWorkout).toBeDefined();
      expect(api.src.healthIngestion.ingestHeartRate).toBeDefined();
      expect(api.src.healthIngestion.ingestSleepBatch).toBeDefined();
    });
  });
});

/**
 * MANUAL INTEGRATION TEST INSTRUCTIONS
 * ====================================
 *
 * Run these commands in your terminal to test the mutations:
 *
 * 1. First, create a test profile:
 *    npx convex run --help  # See available commands
 *
 * 2. Test ingestSleep (realtime):
 *    npx convex run src/healthIngestion:ingestSleep '{
 *      "userId": "<profile_id>",
 *      "date": "2026-01-09",
 *      "startTime": 1736380800000,
 *      "endTime": 1736409600000,
 *      "durationMinutes": 480,
 *      "quality": {"score": 85},
 *      "hrvOvernight": 48,
 *      "rhrOvernight": 52,
 *      "source": "apple_watch",
 *      "ingestionMode": "realtime"
 *    }'
 *
 * 3. Check Convex Dashboard:
 *    - Verify sleepLogs table has new entry
 *    - Verify agentEvents table has "sleep_logged" event (realtime only)
 *
 * 4. Test ingestWorkout (realtime):
 *    npx convex run src/healthIngestion:ingestWorkout '{
 *      "userId": "<profile_id>",
 *      "date": "2026-01-09",
 *      "startTime": 1736420400000,
 *      "endTime": 1736424000000,
 *      "durationMinutes": 60,
 *      "type": "strength",
 *      "name": "Push Day",
 *      "source": "apple_watch",
 *      "ingestionMode": "realtime"
 *    }'
 *
 * 5. Verify "workout_completed" agent event was created
 *
 * 6. Test backfill mode (should NOT create agent events):
 *    npx convex run src/healthIngestion:ingestSleep '{
 *      "userId": "<profile_id>",
 *      "date": "2026-01-01",
 *      "startTime": 1735689600000,
 *      "endTime": 1735718400000,
 *      "durationMinutes": 480,
 *      "source": "apple_watch",
 *      "ingestionMode": "backfill"
 *    }'
 *
 *    Verify: sleepLogs entry created, but NO agentEvents entry for this date
 */
