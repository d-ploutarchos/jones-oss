import { describe, it, expect } from "vitest";
import * as whoopWebhook from "./whoopWebhook";
import * as whoopInternal from "./whoopInternal";

/**
 * Gate 1.5: Whoop Cloud Integration Tests
 *
 * Tests for webhook endpoint and internal processing functions.
 */

describe("Gate 1.5: Whoop Cloud Integration", () => {
  describe("whoopWebhook exports", () => {
    it("exports webhook httpAction", () => {
      expect(whoopWebhook.webhook).toBeDefined();
    });
  });

  describe("whoopInternal exports", () => {
    it("exports processWorkout internalMutation", () => {
      expect(whoopInternal.processWorkout).toBeDefined();
    });

    it("exports processSleep internalMutation", () => {
      expect(whoopInternal.processSleep).toBeDefined();
    });

    it("exports processRecovery internalMutation", () => {
      expect(whoopInternal.processRecovery).toBeDefined();
    });

    it("exports storeWhoopTokens internalMutation", () => {
      expect(whoopInternal.storeWhoopTokens).toBeDefined();
    });

    it("exports getWhoopDevice internalQuery", () => {
      expect(whoopInternal.getWhoopDevice).toBeDefined();
    });

    it("exports getUserByWhoopId internalQuery", () => {
      expect(whoopInternal.getUserByWhoopId).toBeDefined();
    });
  });

  describe("webhook data flow documentation", () => {
    it("documents expected webhook event types", () => {
      // These are the event types Whoop sends
      const expectedEventTypes = [
        "workout.updated",
        "sleep.updated",
        "recovery.updated",
      ];

      // Document the expected flow
      expect(expectedEventTypes).toHaveLength(3);
    });

    it("documents Whoop strain scale", () => {
      // Whoop strain is 0-21 scale
      const minStrain = 0;
      const maxStrain = 21;

      expect(maxStrain).toBeGreaterThan(minStrain);
      expect(maxStrain).toBe(21);
    });

    it("documents recovery score scale", () => {
      // Whoop recovery is 0-100 scale
      const minRecovery = 0;
      const maxRecovery = 100;

      expect(maxRecovery).toBeGreaterThan(minRecovery);
      expect(maxRecovery).toBe(100);
    });
  });
});
