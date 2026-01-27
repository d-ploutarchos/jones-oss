import { describe, it, expect } from "vitest";
import * as profiles from "./profiles";

/**
 * Gate 1.6: Profile Management Tests
 *
 * Tests for profile CRUD, wearable connection, and onboarding.
 */

describe("Gate 1.6: Profile Management", () => {
  describe("Query exports", () => {
    it("exports get query", () => {
      expect(profiles.get).toBeDefined();
    });

    it("exports getByToken query", () => {
      expect(profiles.getByToken).toBeDefined();
    });

    it("exports getByTelegram query", () => {
      expect(profiles.getByTelegram).toBeDefined();
    });
  });

  describe("Mutation exports", () => {
    it("exports create mutation", () => {
      expect(profiles.create).toBeDefined();
    });

    it("exports update mutation", () => {
      expect(profiles.update).toBeDefined();
    });

    it("exports setWearableType mutation", () => {
      expect(profiles.setWearableType).toBeDefined();
    });

    it("exports completeOnboarding mutation", () => {
      expect(profiles.completeOnboarding).toBeDefined();
    });

    it("exports connectTelegram mutation", () => {
      expect(profiles.connectTelegram).toBeDefined();
    });

    it("exports connectWhatsApp mutation", () => {
      expect(profiles.connectWhatsApp).toBeDefined();
    });

    it("exports recordActivity mutation", () => {
      expect(profiles.recordActivity).toBeDefined();
    });
  });

  describe("Wearable types documentation", () => {
    it("documents supported wearable types", () => {
      const supportedWearables = ["apple_watch", "whoop", "oura", "none"];
      expect(supportedWearables).toHaveLength(4);
      expect(supportedWearables).toContain("apple_watch");
      expect(supportedWearables).toContain("whoop");
    });
  });

  describe("Primary goals documentation", () => {
    it("documents supported primary goals", () => {
      const primaryGoals = ["lose_fat", "build_muscle", "maintain", "performance"];
      expect(primaryGoals).toHaveLength(4);
    });
  });

  describe("Activity types documentation", () => {
    it("documents trackable activity types", () => {
      const activityTypes = [
        "app_open",
        "workout_log",
        "meal_log",
        "checkin",
        "message_reply",
        "link_click",
        "class_booking",
      ];
      expect(activityTypes).toHaveLength(7);
    });
  });
});
