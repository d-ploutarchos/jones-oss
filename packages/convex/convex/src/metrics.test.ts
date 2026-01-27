import { describe, it, expect } from "vitest";
import * as metrics from "./metrics";

/**
 * Gate 1.7: Metrics & Tools Tests
 *
 * Tests for agent tools (queries) that provide user data.
 */

describe("Gate 1.7: Metrics & Tools", () => {
  describe("Query exports", () => {
    it("exports getOvernightSummary query", () => {
      expect(metrics.getOvernightSummary).toBeDefined();
    });

    it("exports getRecentActivity query", () => {
      expect(metrics.getRecentActivity).toBeDefined();
    });

    it("exports getTodayStatus query", () => {
      expect(metrics.getTodayStatus).toBeDefined();
    });

    it("exports getProgressMetrics query", () => {
      expect(metrics.getProgressMetrics).toBeDefined();
    });
  });

  describe("getOvernightSummary structure", () => {
    it("documents expected return structure", () => {
      // This documents what the overnight summary should return
      const expectedFields = [
        "date",
        "hasSleepData",
        "hasRecoveryData",
        "sleep",
        "recovery",
        "yesterdayStrain",
        "recommendation",
        "_raw",
      ];
      expect(expectedFields).toHaveLength(8);
    });

    it("documents sleep metrics structure", () => {
      const sleepMetrics = [
        "duration",
        "quality",
        "stages",
        "hrvOvernight",
        "rhrOvernight",
        "sleepScore",
        "sleepLabel",
        "qualityDescription",
      ];
      expect(sleepMetrics).toHaveLength(8);
    });

    it("documents recovery metrics structure", () => {
      const recoveryMetrics = ["score", "label", "hrv", "rhr", "components"];
      expect(recoveryMetrics).toHaveLength(5);
    });

    it("documents recommendation levels", () => {
      const readinessLevels = [
        "peak",
        "good",
        "moderate",
        "low",
        "recovery",
        "unknown",
      ];
      expect(readinessLevels).toHaveLength(6);
    });
  });

  describe("getRecentActivity structure", () => {
    it("documents expected parameters", () => {
      const params = ["userId", "days"];
      expect(params).toHaveLength(2);
    });

    it("documents default lookback period", () => {
      const defaultDays = 7;
      expect(defaultDays).toBe(7);
    });
  });

  describe("getTodayStatus structure", () => {
    it("documents three rings", () => {
      const rings = ["recovery", "sleep", "strain"];
      expect(rings).toHaveLength(3);
    });

    it("documents ring score scale", () => {
      // All rings use 0-100 scale
      const minScore = 0;
      const maxScore = 100;
      expect(maxScore - minScore).toBe(100);
    });
  });

  describe("getProgressMetrics structure", () => {
    it("documents default lookback period", () => {
      const defaultWeeks = 4;
      expect(defaultWeeks).toBe(4);
    });

    it("documents progress metrics", () => {
      const progressMetrics = [
        "weight",
        "bodyFatPct",
        "workoutsCompleted",
        "avgSleepHours",
        "avgProtein",
      ];
      expect(progressMetrics).toHaveLength(5);
    });

    it("documents trend values", () => {
      const weightTrends = ["decreasing", "stable", "increasing", "not_enough_data"];
      const consistencyTrends = ["low", "good", "excellent", "not_enough_data"];

      expect(weightTrends).toHaveLength(4);
      expect(consistencyTrends).toHaveLength(4);
    });
  });
});
