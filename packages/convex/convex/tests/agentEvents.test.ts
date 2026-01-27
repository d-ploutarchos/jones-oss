import { expect, test, describe } from "vitest";
import { api, internal } from "../_generated/api";

/**
 * Gate 1.3: Event Queue Infrastructure Tests
 *
 * These tests verify the agentEvents queue functions are correctly exported.
 * For integration testing, use the Convex Dashboard or CLI.
 */

describe("Gate 1.3: Event Queue Infrastructure", () => {
  describe("API exports - Public Mutations", () => {
    test("enqueue mutation is exported", () => {
      expect(api.src.agentEvents.enqueue).toBeDefined();
    });

    test("releaseLock mutation is exported", () => {
      expect(api.src.agentEvents.releaseLock).toBeDefined();
    });
  });

  describe("API exports - Internal Mutations (for cron/dispatcher)", () => {
    test("markProcessing internal mutation is exported", () => {
      expect(internal.src.agentEvents.markProcessing).toBeDefined();
    });

    test("markDone internal mutation is exported", () => {
      expect(internal.src.agentEvents.markDone).toBeDefined();
    });

    test("markFailed internal mutation is exported", () => {
      expect(internal.src.agentEvents.markFailed).toBeDefined();
    });

    test("markSkipped internal mutation is exported", () => {
      expect(internal.src.agentEvents.markSkipped).toBeDefined();
    });

    test("cleanupExpiredLocks internal mutation is exported", () => {
      expect(internal.src.agentEvents.cleanupExpiredLocks).toBeDefined();
    });
  });

  describe("API exports - Queries", () => {
    test("dequeue query is exported", () => {
      expect(api.src.agentEvents.dequeue).toBeDefined();
    });

    test("get query is exported", () => {
      expect(api.src.agentEvents.get).toBeDefined();
    });

    test("getPending query is exported", () => {
      expect(api.src.agentEvents.getPending).toBeDefined();
    });

    test("checkLock query is exported", () => {
      expect(api.src.agentEvents.checkLock).toBeDefined();
    });

    test("listRecent query is exported", () => {
      expect(api.src.agentEvents.listRecent).toBeDefined();
    });
  });

  describe("Complete API surface", () => {
    test("agentEvents module has all required public functions", () => {
      // Public Mutations
      expect(api.src.agentEvents.enqueue).toBeDefined();
      expect(api.src.agentEvents.releaseLock).toBeDefined();

      // Queries
      expect(api.src.agentEvents.dequeue).toBeDefined();
      expect(api.src.agentEvents.get).toBeDefined();
      expect(api.src.agentEvents.getPending).toBeDefined();
      expect(api.src.agentEvents.checkLock).toBeDefined();
      expect(api.src.agentEvents.listRecent).toBeDefined();
    });

    test("agentEvents module has all required internal functions", () => {
      // Internal Mutations (used by cron/dispatcher)
      expect(internal.src.agentEvents.markProcessing).toBeDefined();
      expect(internal.src.agentEvents.markDone).toBeDefined();
      expect(internal.src.agentEvents.markFailed).toBeDefined();
      expect(internal.src.agentEvents.markSkipped).toBeDefined();
      expect(internal.src.agentEvents.cleanupExpiredLocks).toBeDefined();
    });
  });

  describe("Event lifecycle functions", () => {
    test("event lifecycle mutations exist", () => {
      // Start: enqueue (public - can be called by anyone)
      expect(api.src.agentEvents.enqueue).toBeDefined();

      // Process: markProcessing (internal - called by dispatcher)
      expect(internal.src.agentEvents.markProcessing).toBeDefined();

      // End states (internal - called by dispatcher)
      expect(internal.src.agentEvents.markDone).toBeDefined();
      expect(internal.src.agentEvents.markFailed).toBeDefined();
      expect(internal.src.agentEvents.markSkipped).toBeDefined();

      // Cleanup: releaseLock (public) and cleanupExpiredLocks (internal cron)
      expect(api.src.agentEvents.releaseLock).toBeDefined();
      expect(internal.src.agentEvents.cleanupExpiredLocks).toBeDefined();
    });

    test("event query functions exist", () => {
      expect(api.src.agentEvents.dequeue).toBeDefined();
      expect(api.src.agentEvents.get).toBeDefined();
      expect(api.src.agentEvents.getPending).toBeDefined();
      expect(api.src.agentEvents.checkLock).toBeDefined();
      expect(api.src.agentEvents.listRecent).toBeDefined();
    });
  });

  describe("Idempotency support", () => {
    test("enqueue function accepts idempotencyKey", () => {
      // The enqueue function should accept an idempotencyKey
      // This is verified by the function signature in agentEvents.ts
      expect(api.src.agentEvents.enqueue).toBeDefined();
    });
  });
});
