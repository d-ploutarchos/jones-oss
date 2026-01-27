import { expect, test, describe } from "vitest";
import { api } from "../_generated/api";

/**
 * Gate 1.5: Whoop Cloud Integration Tests
 */

describe("Gate 1.5: Whoop Cloud Integration", () => {
  describe("API exports - Mutations", () => {
    test("storeWhoopTokens mutation is exported", () => {
      expect(api.src.whoopInternal.storeWhoopTokens).toBeDefined();
    });
  });

  describe("API exports - Queries", () => {
    test("getWhoopDevice query is exported", () => {
      expect(api.src.whoopInternal.getWhoopDevice).toBeDefined();
    });

    test("getUserByWhoopId query is exported", () => {
      expect(api.src.whoopInternal.getUserByWhoopId).toBeDefined();
    });
  });

  describe("HTTP routes", () => {
    test("http router is exported", async () => {
      // HTTP routes are defined in http.ts
      // Verification: check that the module exists
      const httpModule = await import("../http");
      expect(httpModule.default).toBeDefined();
    });
  });
});

/**
 * MANUAL INTEGRATION TEST INSTRUCTIONS
 * ====================================
 *
 * 1. Set up Whoop Developer Account:
 *    - Go to https://developer.whoop.com
 *    - Create an application
 *    - Get client_id and client_secret
 *    - Set webhook URL to: https://<your-convex>.convex.site/webhooks/whoop
 *
 * 2. Set environment variables in Convex Dashboard:
 *    - WHOOP_CLIENT_ID
 *    - WHOOP_CLIENT_SECRET
 *    - WHOOP_WEBHOOK_SECRET
 *
 * 3. Test webhook with curl:
 *    curl -X POST https://<your-convex>.convex.site/webhooks/whoop \
 *      -H "Content-Type: application/json" \
 *      -H "x-whoop-signature: sha256=test" \
 *      -d '{
 *        "type": "workout.updated",
 *        "user_id": 12345,
 *        "data": {
 *          "id": 1,
 *          "start": "2026-01-09T10:00:00Z",
 *          "end": "2026-01-09T11:00:00Z",
 *          "sport_id": 1,
 *          "score": {
 *            "strain": 12.5,
 *            "average_heart_rate": 145,
 *            "max_heart_rate": 175,
 *            "kilojoules": 1500
 *          }
 *        }
 *      }'
 *
 * 4. Verify in Convex Dashboard:
 *    - Check workoutLogs table for new entry
 *    - Check agentEvents table for workout_completed event
 */
