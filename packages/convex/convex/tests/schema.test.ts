import { expect, test, describe } from "vitest";
import schema from "../schema";

describe("Gate 1.1: Clean Schema Verification", () => {
  test("all core tables exist", () => {
    expect(schema.tables.profiles).toBeDefined();
    expect(schema.tables.sleepLogs).toBeDefined();
    expect(schema.tables.agentEvents).toBeDefined();
    expect(schema.tables.messageHistory).toBeDefined();
    expect(schema.tables.dailyScores).toBeDefined();
  });

  test("sleepLogs has required fields", () => {
    const fields = schema.tables.sleepLogs.validator.fields;
    expect(fields.userId).toBeDefined();
    expect(fields.date).toBeDefined();
    expect(fields.durationMinutes).toBeDefined();
    expect(fields.hrvOvernight).toBeDefined();
  });

  // Additional comprehensive tests for all 22+ tables
  describe("Core Tables", () => {
    test("profiles table exists with required fields", () => {
      const fields = schema.tables.profiles.validator.fields;
      expect(fields.tokenIdentifier).toBeDefined();
      expect(fields.name).toBeDefined();
      expect(fields.timezone).toBeDefined();
      expect(fields.units).toBeDefined();
      expect(fields.createdAt).toBeDefined();
    });

    test("goals table exists with required fields", () => {
      const fields = schema.tables.goals.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.type).toBeDefined();
      expect(fields.name).toBeDefined();
      expect(fields.targetMetric).toBeDefined();
      expect(fields.status).toBeDefined();
    });

    test("devices table exists with required fields", () => {
      const fields = schema.tables.devices.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.type).toBeDefined();
      expect(fields.syncStatus).toBeDefined();
    });
  });

  describe("Health Data Tables", () => {
    test("workoutLogs table exists with required fields", () => {
      const fields = schema.tables.workoutLogs.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.date).toBeDefined();
      expect(fields.type).toBeDefined();
      expect(fields.durationMinutes).toBeDefined();
      expect(fields.source).toBeDefined();
    });

    test("mealLogs table exists with required fields", () => {
      const fields = schema.tables.mealLogs.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.date).toBeDefined();
      expect(fields.mealType).toBeDefined();
      expect(fields.items).toBeDefined();
      expect(fields.totalCalories).toBeDefined();
    });

    test("discreteEventsV2 table exists with required fields", () => {
      const fields = schema.tables.discreteEventsV2.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.type).toBeDefined();
      expect(fields.startTime).toBeDefined();
      expect(fields.endTime).toBeDefined();
      expect(fields.value).toBeDefined();
      expect(fields.ingestionMode).toBeDefined();
    });

    test("healthSnapshots table exists with required fields", () => {
      const fields = schema.tables.healthSnapshots.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.date).toBeDefined();
      expect(fields.createdAt).toBeDefined();
    });
  });

  describe("Coaching Tables", () => {
    test("dailyPlans table exists with required fields", () => {
      const fields = schema.tables.dailyPlans.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.date).toBeDefined();
      expect(fields.isRestDay).toBeDefined();
      expect(fields.status).toBeDefined();
    });

    test("ghostPlans table exists with required fields", () => {
      const fields = schema.tables.ghostPlans.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.date).toBeDefined();
      expect(fields.source).toBeDefined();
      expect(fields.reasoning).toBeDefined();
      expect(fields.recoveryScore).toBeDefined();
    });

    test("dailyScores has three-ring score fields", () => {
      const fields = schema.tables.dailyScores.validator.fields;
      // Recovery ring
      expect(fields.recoveryScore).toBeDefined();
      expect(fields.recoveryLabel).toBeDefined();
      expect(fields.recoveryComponents).toBeDefined();
      // Sleep ring
      expect(fields.sleepScore).toBeDefined();
      expect(fields.sleepLabel).toBeDefined();
      expect(fields.sleepComponents).toBeDefined();
      // Strain ring
      expect(fields.strainScore).toBeDefined();
      expect(fields.strainLabel).toBeDefined();
      expect(fields.strainComponents).toBeDefined();
      // Training recommendation
      expect(fields.trainingRecommendation).toBeDefined();
    });

    test("messageHistory table exists with required fields", () => {
      const fields = schema.tables.messageHistory.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.type).toBeDefined();
      expect(fields.content).toBeDefined();
      expect(fields.direction).toBeDefined();
      expect(fields.channelType).toBeDefined();
      expect(fields.deliveredAt).toBeDefined();
    });
  });

  describe("Progress Tables", () => {
    test("weeklyCheckIns table exists with required fields", () => {
      const fields = schema.tables.weeklyCheckIns.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.weekNumber).toBeDefined();
      expect(fields.checkInDate).toBeDefined();
      expect(fields.skipped).toBeDefined();
    });

    test("progressPhotos table exists with required fields", () => {
      const fields = schema.tables.progressPhotos.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.weekNumber).toBeDefined();
      expect(fields.angle).toBeDefined();
      expect(fields.imageStorageId).toBeDefined();
      expect(fields.capturedAt).toBeDefined();
    });

    test("dexaScans table exists with required fields", () => {
      const fields = schema.tables.dexaScans.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.scanDate).toBeDefined();
      expect(fields.metrics).toBeDefined();
      expect(fields.inputMethod).toBeDefined();
    });
  });

  describe("Nutrition Tables", () => {
    test("foodCache table exists with required fields", () => {
      const fields = schema.tables.foodCache.validator.fields;
      expect(fields.name).toBeDefined();
      expect(fields.nameNormalized).toBeDefined();
      expect(fields.nutritionPer100g).toBeDefined();
      expect(fields.source).toBeDefined();
    });

    test("userFoodHistory table exists with required fields", () => {
      const fields = schema.tables.userFoodHistory.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.name).toBeDefined();
      expect(fields.calories).toBeDefined();
      expect(fields.protein).toBeDefined();
      expect(fields.timesLogged).toBeDefined();
    });
  });

  describe("Agent Tables", () => {
    test("agentEvents table exists with required fields", () => {
      const fields = schema.tables.agentEvents.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.type).toBeDefined();
      expect(fields.payload).toBeDefined();
      expect(fields.status).toBeDefined();
      expect(fields.idempotencyKey).toBeDefined();
    });

    test("agentState table exists with required fields", () => {
      const fields = schema.tables.agentState.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.programWeek).toBeDefined();
      expect(fields.programDay).toBeDefined();
      expect(fields.updatedAt).toBeDefined();
    });

    test("eventLocks table exists with required fields", () => {
      const fields = schema.tables.eventLocks.validator.fields;
      expect(fields.lockKey).toBeDefined();
      expect(fields.holderId).toBeDefined();
      expect(fields.acquiredAt).toBeDefined();
      expect(fields.expiresAt).toBeDefined();
    });
  });

  describe("Personal Records & Progress Snapshots", () => {
    test("personalRecords table exists with required fields", () => {
      const fields = schema.tables.personalRecords.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.exercise).toBeDefined();
      expect(fields.recordType).toBeDefined();
      expect(fields.value).toBeDefined();
      expect(fields.workoutLogId).toBeDefined();
    });

    test("progressSnapshots table exists with required fields", () => {
      const fields = schema.tables.progressSnapshots.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.date).toBeDefined();
      expect(fields.period).toBeDefined();
      expect(fields.metrics).toBeDefined();
    });
  });

  describe("B2B / Studio Tables", () => {
    test("studios table exists with required fields", () => {
      const fields = schema.tables.studios.validator.fields;
      expect(fields.name).toBeDefined();
      expect(fields.slug).toBeDefined();
      expect(fields.branding).toBeDefined();
      expect(fields.ownerEmail).toBeDefined();
      expect(fields.revShareTier).toBeDefined();
      expect(fields.revSharePercent).toBeDefined();
      expect(fields.status).toBeDefined();
    });

    test("studioIntegrations table exists with required fields", () => {
      const fields = schema.tables.studioIntegrations.validator.fields;
      expect(fields.studioId).toBeDefined();
      expect(fields.provider).toBeDefined();
      expect(fields.accessToken).toBeDefined();
      expect(fields.externalStudioId).toBeDefined();
      expect(fields.syncStatus).toBeDefined();
    });

    test("studioMemberships table exists with required fields", () => {
      const fields = schema.tables.studioMemberships.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.studioId).toBeDefined();
      expect(fields.status).toBeDefined();
      expect(fields.invitedAt).toBeDefined();
      expect(fields.invitedVia).toBeDefined();
    });

    test("studioOfferings table exists with required fields", () => {
      const fields = schema.tables.studioOfferings.validator.fields;
      expect(fields.studioId).toBeDefined();
      expect(fields.name).toBeDefined();
      expect(fields.type).toBeDefined();
      expect(fields.intensity).toBeDefined();
      expect(fields.modality).toBeDefined();
      expect(fields.durationMinutes).toBeDefined();
      expect(fields.isActive).toBeDefined();
      expect(fields.autoTagged).toBeDefined();
      expect(fields.tagConfirmed).toBeDefined();
    });

    test("studioSchedule table exists with required fields", () => {
      const fields = schema.tables.studioSchedule.validator.fields;
      expect(fields.studioId).toBeDefined();
      expect(fields.offeringId).toBeDefined();
      expect(fields.startTime).toBeDefined();
      expect(fields.endTime).toBeDefined();
      expect(fields.isCancelled).toBeDefined();
    });

    test("userOfferingHistory table exists with required fields", () => {
      const fields = schema.tables.userOfferingHistory.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.studioId).toBeDefined();
      expect(fields.offeringId).toBeDefined();
      expect(fields.attendedAt).toBeDefined();
      expect(fields.source).toBeDefined();
      expect(fields.wasRecommended).toBeDefined();
    });

    test("userOfferingPrefs table exists with required fields", () => {
      const fields = schema.tables.userOfferingPrefs.validator.fields;
      expect(fields.userId).toBeDefined();
      expect(fields.studioId).toBeDefined();
      expect(fields.updatedAt).toBeDefined();
    });

    test("studioPayoutSnapshots table exists with required fields", () => {
      const fields = schema.tables.studioPayoutSnapshots.validator.fields;
      expect(fields.studioId).toBeDefined();
      expect(fields.periodStart).toBeDefined();
      expect(fields.periodEnd).toBeDefined();
      expect(fields.billableUsers).toBeDefined();
      expect(fields.revSharePercent).toBeDefined();
      expect(fields.studioEarnings).toBeDefined();
    });

    test("studioInvitations table exists with required fields", () => {
      const fields = schema.tables.studioInvitations.validator.fields;
      expect(fields.studioId).toBeDefined();
      expect(fields.inviteCode).toBeDefined();
      expect(fields.inviteUrl).toBeDefined();
      expect(fields.sentAt).toBeDefined();
      expect(fields.sentVia).toBeDefined();
      expect(fields.status).toBeDefined();
      expect(fields.expiresAt).toBeDefined();
    });
  });

  describe("Table Count Verification", () => {
    test("schema has all expected tables (28 tables)", () => {
      const tableNames = Object.keys(schema.tables);

      // Core tables (3)
      expect(tableNames).toContain("profiles");
      expect(tableNames).toContain("goals");
      expect(tableNames).toContain("devices");

      // Health data tables (5)
      expect(tableNames).toContain("sleepLogs");
      expect(tableNames).toContain("workoutLogs");
      expect(tableNames).toContain("mealLogs");
      expect(tableNames).toContain("discreteEventsV2");
      expect(tableNames).toContain("healthSnapshots");

      // Coaching tables (4)
      expect(tableNames).toContain("dailyPlans");
      expect(tableNames).toContain("ghostPlans");
      expect(tableNames).toContain("dailyScores");
      expect(tableNames).toContain("messageHistory");

      // Progress tables (3)
      expect(tableNames).toContain("weeklyCheckIns");
      expect(tableNames).toContain("progressPhotos");
      expect(tableNames).toContain("dexaScans");

      // Nutrition tables (2)
      expect(tableNames).toContain("foodCache");
      expect(tableNames).toContain("userFoodHistory");

      // Agent tables (3)
      expect(tableNames).toContain("agentEvents");
      expect(tableNames).toContain("agentState");
      expect(tableNames).toContain("eventLocks");

      // Personal records & progress snapshots (2)
      expect(tableNames).toContain("personalRecords");
      expect(tableNames).toContain("progressSnapshots");

      // B2B / Studio tables (9)
      expect(tableNames).toContain("studios");
      expect(tableNames).toContain("studioIntegrations");
      expect(tableNames).toContain("studioMemberships");
      expect(tableNames).toContain("studioOfferings");
      expect(tableNames).toContain("studioSchedule");
      expect(tableNames).toContain("userOfferingHistory");
      expect(tableNames).toContain("userOfferingPrefs");
      expect(tableNames).toContain("studioPayoutSnapshots");
      expect(tableNames).toContain("studioInvitations");

      // Messaging (1)
      expect(tableNames).toContain("linkTokens");

      // Total: 32 tables (all phases, not just MVP)
      // Core (3) + Health (5) + Coaching (4) + Progress (3) + Nutrition (2) +
      // Agent (3) + Personal Records (1) + Progress Snapshots (1) + B2B (9) + Messaging (1: linkTokens) = 32
      expect(tableNames.length).toBe(32);
    });
  });
});
