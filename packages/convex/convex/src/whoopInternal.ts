import { internalMutation, mutation, query } from "../_generated/server";
import { v } from "convex/values";

/**
 * Whoop Internal Processing
 *
 * Internal mutations called by the webhook handler.
 * Transforms Whoop data → Jones schema and triggers agent events.
 */

// =============================================================================
// WHOOP USER LOOKUP
// =============================================================================

/**
 * Find Jones user by their Whoop user ID
 */
export const getUserByWhoopId = query({
  args: { whoopUserId: v.string() },
  handler: async (ctx, args) => {
    // Look up device record with Whoop type
    const device = await ctx.db
      .query("devices")
      .filter((q) =>
        q.and(
          q.eq(q.field("type"), "whoop"),
          q.eq(q.field("name"), args.whoopUserId) // Store Whoop user ID in name field
        )
      )
      .first();

    if (!device) {
      return null;
    }

    return await ctx.db.get(device.userId);
  },
});

// =============================================================================
// PROCESS WORKOUT
// =============================================================================

export const processWorkout = internalMutation({
  args: {
    whoopUserId: v.string(),
    data: v.any(),
  },
  handler: async (ctx, args) => {
    // Find the Jones user
    const device = await ctx.db
      .query("devices")
      .filter((q) =>
        q.and(
          q.eq(q.field("type"), "whoop"),
          q.eq(q.field("name"), args.whoopUserId)
        )
      )
      .first();

    if (!device) {
      console.log(`[WhoopInternal] No user found for Whoop ID: ${args.whoopUserId}`);
      return { success: false, error: "User not found" };
    }

    const userId = device.userId;
    const workout = args.data as WhoopWorkoutData;

    // Transform Whoop workout → Jones workoutLog
    const startTime = new Date(workout.start).getTime();
    const endTime = new Date(workout.end).getTime();
    const durationMinutes = Math.round((endTime - startTime) / 60000);
    const date = workout.end.split("T")[0]; // ISO date

    // Map Whoop sport_id to Jones workout type
    const type = mapWhoopSportToType(workout.sport_id);

    // Insert workout log
    const workoutLogId = await ctx.db.insert("workoutLogs", {
      userId,
      date,
      startTime,
      endTime,
      durationMinutes,
      type,
      name: getWhoopSportName(workout.sport_id),
      cardio: {
        avgHeartRate: workout.score.average_heart_rate,
        maxHeartRate: workout.score.max_heart_rate,
        calories: Math.round(workout.score.kilojoules * 0.239), // kJ to kcal
      },
      source: "manual", // Using "manual" since we don't have "whoop" in schema yet
      createdAt: Date.now(),
    });

    // Create agent event (realtime - user just finished workout)
    await ctx.db.insert("agentEvents", {
      userId,
      type: "workout_completed",
      payload: {
        date,
        workoutLogId,
        workoutType: type,
        durationMinutes,
        strainScore: workout.score.strain,
        calories: Math.round(workout.score.kilojoules * 0.239),
        source: "whoop",
      },
      status: "pending",
      idempotencyKey: `${userId}:workout_completed:whoop:${workout.id}`,
      createdAt: Date.now(),
    });

    // Update device last sync time
    await ctx.db.patch(device._id, {
      lastSyncAt: Date.now(),
      syncStatus: "connected",
    });

    console.log(`[WhoopInternal] Processed workout for user ${userId}: ${type}`);
    return { success: true, workoutLogId };
  },
});

// =============================================================================
// PROCESS SLEEP
// =============================================================================

export const processSleep = internalMutation({
  args: {
    whoopUserId: v.string(),
    data: v.any(),
  },
  handler: async (ctx, args) => {
    // Find the Jones user
    const device = await ctx.db
      .query("devices")
      .filter((q) =>
        q.and(
          q.eq(q.field("type"), "whoop"),
          q.eq(q.field("name"), args.whoopUserId)
        )
      )
      .first();

    if (!device) {
      console.log(`[WhoopInternal] No user found for Whoop ID: ${args.whoopUserId}`);
      return { success: false, error: "User not found" };
    }

    const userId = device.userId;
    const sleep = args.data as WhoopSleepData;

    // Transform Whoop sleep → Jones sleepLog
    const startTime = new Date(sleep.start).getTime();
    const endTime = new Date(sleep.end).getTime();
    const date = sleep.end.split("T")[0]; // Wake-up date

    const stages = sleep.score.stage_summary;
    const totalSleepMs =
      stages.total_light_sleep_time_milli +
      stages.total_slow_wave_sleep_time_milli +
      stages.total_rem_sleep_time_milli;
    const durationMinutes = Math.round(totalSleepMs / 60000);

    // Insert sleep log
    const sleepLogId = await ctx.db.insert("sleepLogs", {
      userId,
      date,
      startTime,
      endTime,
      durationMinutes,
      quality: {
        score: Math.round(sleep.score.sleep_performance_percentage),
        efficiency: Math.round(sleep.score.sleep_efficiency_percentage),
      },
      stages: {
        awake: Math.round(stages.total_awake_time_milli / 60000),
        light: Math.round(stages.total_light_sleep_time_milli / 60000),
        deep: Math.round(stages.total_slow_wave_sleep_time_milli / 60000),
        rem: Math.round(stages.total_rem_sleep_time_milli / 60000),
      },
      respiratoryRate: sleep.score.respiratory_rate,
      source: "manual", // Using "manual" since we don't have "whoop" in schema
      createdAt: Date.now(),
    });

    // Create morning briefing event (one per day, data-driven)
    const morningKey = `${userId}:morning_trigger:${date}`;
    const existingMorning = await ctx.db
      .query("agentEvents")
      .withIndex("by_idempotencyKey", (q) => q.eq("idempotencyKey", morningKey))
      .first();

    if (!existingMorning) {
      await ctx.db.insert("agentEvents", {
        userId,
        type: "morning_trigger",
        payload: { date },
        status: "pending",
        idempotencyKey: morningKey,
        createdAt: Date.now(),
      });
    }

    // Update device
    await ctx.db.patch(device._id, {
      lastSyncAt: Date.now(),
      syncStatus: "connected",
    });

    console.log(`[WhoopInternal] Processed sleep for user ${userId}: ${durationMinutes}min`);
    return { success: true, sleepLogId };
  },
});

// =============================================================================
// PROCESS RECOVERY
// =============================================================================

export const processRecovery = internalMutation({
  args: {
    whoopUserId: v.string(),
    data: v.any(),
  },
  handler: async (ctx, args) => {
    // Find the Jones user
    const device = await ctx.db
      .query("devices")
      .filter((q) =>
        q.and(
          q.eq(q.field("type"), "whoop"),
          q.eq(q.field("name"), args.whoopUserId)
        )
      )
      .first();

    if (!device) {
      console.log(`[WhoopInternal] No user found for Whoop ID: ${args.whoopUserId}`);
      return { success: false, error: "User not found" };
    }

    const userId = device.userId;
    const recovery = args.data as WhoopRecoveryData;
    const today = new Date().toISOString().split("T")[0];

    // Update or create health snapshot with recovery data
    const existing = await ctx.db
      .query("healthSnapshots")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", userId).eq("date", today)
      )
      .first();

    if (existing) {
      await ctx.db.patch(existing._id, {
        restingHeartRate: recovery.score.resting_heart_rate,
        hrvAverage: recovery.score.hrv_rmssd_milli,
        recoveryScore: recovery.score.recovery_score,
        updatedAt: Date.now(),
      });
    } else {
      await ctx.db.insert("healthSnapshots", {
        userId,
        date: today,
        restingHeartRate: recovery.score.resting_heart_rate,
        hrvAverage: recovery.score.hrv_rmssd_milli,
        recoveryScore: recovery.score.recovery_score,
        createdAt: Date.now(),
        updatedAt: Date.now(),
      });
    }

    // Recovery score is useful for morning briefing but doesn't trigger immediate event
    // The morning_trigger event will pick up this data

    // Update device
    await ctx.db.patch(device._id, {
      lastSyncAt: Date.now(),
      syncStatus: "connected",
    });

    console.log(`[WhoopInternal] Processed recovery for user ${userId}: ${recovery.score.recovery_score}%`);
    return { success: true };
  },
});

// =============================================================================
// OAUTH TOKEN MANAGEMENT
// =============================================================================

export const storeWhoopTokens = mutation({
  args: {
    userId: v.id("profiles"),
    whoopUserId: v.string(),
    accessToken: v.string(),
    refreshToken: v.string(),
    expiresAt: v.number(),
  },
  handler: async (ctx, args) => {
    // Check if device already exists
    const existing = await ctx.db
      .query("devices")
      .withIndex("by_user", (q) => q.eq("userId", args.userId))
      .filter((q) => q.eq(q.field("type"), "whoop"))
      .first();

    if (existing) {
      // Update existing device
      await ctx.db.patch(existing._id, {
        name: args.whoopUserId,
        lastSyncAt: Date.now(),
        syncStatus: "connected",
      });
      return { deviceId: existing._id, updated: true };
    }

    // Create new device
    const deviceId = await ctx.db.insert("devices", {
      userId: args.userId,
      type: "whoop",
      name: args.whoopUserId, // Store Whoop user ID
      syncStatus: "connected",
      lastSyncAt: Date.now(),
      createdAt: Date.now(),
    });

    return { deviceId, updated: false };
  },
});

export const getWhoopDevice = query({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    return await ctx.db
      .query("devices")
      .withIndex("by_user", (q) => q.eq("userId", args.userId))
      .filter((q) => q.eq(q.field("type"), "whoop"))
      .first();
  },
});

// =============================================================================
// HELPERS
// =============================================================================

function mapWhoopSportToType(sportId: number): "strength" | "cardio" | "hiit" | "flexibility" | "sport" | "other" {
  // Whoop sport IDs (partial list)
  const strengthSports = [1, 44, 48, 52]; // Weightlifting, CrossFit, etc.
  const cardioSports = [0, 16, 17, 33, 42, 43]; // Running, Cycling, Swimming, etc.
  const hiitSports = [47, 63, 71]; // HIIT, Bootcamp, etc.
  const flexibilitySports = [35, 36, 51]; // Yoga, Pilates, Stretching

  if (strengthSports.includes(sportId)) return "strength";
  if (cardioSports.includes(sportId)) return "cardio";
  if (hiitSports.includes(sportId)) return "hiit";
  if (flexibilitySports.includes(sportId)) return "flexibility";
  return "other";
}

function getWhoopSportName(sportId: number): string {
  const sportNames: Record<number, string> = {
    0: "Running",
    1: "Weightlifting",
    16: "Cycling",
    17: "Swimming",
    33: "Rowing",
    35: "Yoga",
    36: "Pilates",
    42: "Walking",
    43: "Hiking",
    44: "CrossFit",
    47: "HIIT",
    48: "Functional Fitness",
    51: "Stretching",
    52: "Strength Training",
    63: "Bootcamp",
    71: "Circuit Training",
  };
  return sportNames[sportId] || "Workout";
}

// =============================================================================
// TYPES
// =============================================================================

interface WhoopWorkoutData {
  id: number;
  start: string;
  end: string;
  sport_id: number;
  score: {
    strain: number;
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
    recovery_score: number;
    resting_heart_rate: number;
    hrv_rmssd_milli: number;
    spo2_percentage: number;
    skin_temp_celsius: number;
  };
}
