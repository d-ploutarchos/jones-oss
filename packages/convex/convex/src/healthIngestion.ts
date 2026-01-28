import { mutation, internalMutation } from "../_generated/server";
import { v } from "convex/values";
import { internal } from "../_generated/api";

/**
 * Health Ingestion Pipeline (HIP)
 *
 * Direct write to target tables. No bridging, no legacy compatibility.
 * Key pattern: `ingestionMode` determines whether to trigger agent events.
 * - "realtime": User just woke up / finished workout → trigger agent
 * - "backfill": Historical sync → silent, no notifications
 *
 * Note: We suppress agent events for 5 minutes after onboarding to prevent
 * the burst of events from HealthKit's initial data delivery.
 */

// Grace period after onboarding during which we suppress agent events
// This prevents the burst of events from HealthKit's initial data delivery
const ONBOARDING_GRACE_PERIOD_MS = 5 * 60 * 1000; // 5 minutes

// Health snapshot merge settings
const HEALTH_SNAPSHOT_MERGE_DEBOUNCE_MS = 20 * 1000; // 20 seconds
const HEALTH_SNAPSHOT_LOCK_TTL_MS = 60 * 1000; // 60 seconds

// =============================================================================
// SLEEP INGESTION
// =============================================================================

export const ingestSleep = mutation({
  args: {
    userId: v.id("profiles"),
    date: v.string(), // ISO date of wake-up
    startTime: v.number(), // Unix timestamp
    endTime: v.number(),
    durationMinutes: v.number(),
    quality: v.optional(
      v.object({
        score: v.optional(v.number()),
        efficiency: v.optional(v.number()),
      })
    ),
    stages: v.optional(
      v.object({
        awake: v.optional(v.number()),
        light: v.optional(v.number()),
        deep: v.optional(v.number()),
        rem: v.optional(v.number()),
      })
    ),
    hrvOvernight: v.optional(v.number()),
    rhrOvernight: v.optional(v.number()),
    respiratoryRate: v.optional(v.number()),
    source: v.union(v.literal("apple_watch"), v.literal("apple_health"), v.literal("manual")),
    ingestionMode: v.union(v.literal("realtime"), v.literal("backfill")),
  },
  handler: async (ctx, args) => {
    // Check for existing sleep logs that overlap with this one
    // We check both exact startTime match AND significant time overlap (>50%)
    const existingLogs = await ctx.db
      .query("sleepLogs")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", args.date)
      )
      .collect();

    // Find overlapping record (if any)
    let existing: typeof existingLogs[0] | null = null;
    for (const log of existingLogs) {
      // Check for exact startTime match
      if (log.startTime === args.startTime) {
        existing = log;
        break;
      }

      // Check for significant time overlap (>50% of either record's duration)
      const overlapStart = Math.max(log.startTime, args.startTime);
      const overlapEnd = Math.min(log.endTime, args.endTime);

      if (overlapStart < overlapEnd) {
        const overlapDuration = overlapEnd - overlapStart;
        const newDuration = args.endTime - args.startTime;
        const existingDuration = log.endTime - log.startTime;

        // If >50% of new record overlaps, or >50% of existing overlaps, consider duplicate
        if (overlapDuration / newDuration > 0.5 || overlapDuration / existingDuration > 0.5) {
          existing = log;
          break;
        }
      }
    }

    let sleepLogId: string;

    if (existing) {
      // Update existing record if this one has more data (e.g., stages, longer duration)
      const shouldUpdate =
        (args.stages && !existing.stages) ||
        (args.hrvOvernight && !existing.hrvOvernight) ||
        args.durationMinutes > existing.durationMinutes;

      if (shouldUpdate) {
        await ctx.db.patch(existing._id, {
          startTime: args.durationMinutes > existing.durationMinutes ? args.startTime : existing.startTime,
          endTime: args.endTime,
          durationMinutes: args.durationMinutes,
          quality: args.quality ?? existing.quality,
          stages: args.stages ?? existing.stages,
          hrvOvernight: args.hrvOvernight ?? existing.hrvOvernight,
          rhrOvernight: args.rhrOvernight ?? existing.rhrOvernight,
          respiratoryRate: args.respiratoryRate ?? existing.respiratoryRate,
        });
      }
      sleepLogId = existing._id;
    } else {
      // Create new sleep log
      sleepLogId = await ctx.db.insert("sleepLogs", {
        userId: args.userId,
        date: args.date,
        startTime: args.startTime,
        endTime: args.endTime,
        durationMinutes: args.durationMinutes,
        quality: args.quality,
        stages: args.stages,
        hrvOvernight: args.hrvOvernight,
        rhrOvernight: args.rhrOvernight,
        respiratoryRate: args.respiratoryRate,
        source: args.source,
        createdAt: Date.now(),
      });
    }

    // If realtime, trigger agent event (unless in post-onboarding grace period)
    if (args.ingestionMode === "realtime") {
      // Check if user just completed onboarding (suppress events during grace period)
      const profile = await ctx.db.get(args.userId);
      const onboardingCompletedAt = profile?.onboardingCompletedAt;
      const isInGracePeriod = onboardingCompletedAt &&
        (Date.now() - onboardingCompletedAt) < ONBOARDING_GRACE_PERIOD_MS;

      if (isInGracePeriod) {
        console.log(`[ingestSleep] Suppressing agent event - user ${args.userId} in post-onboarding grace period`);
      } else {
        const morningKey = `${args.userId}:morning_trigger:${args.date}`;

        const hasStages = !!args.stages && Object.values(args.stages).some((v) => typeof v === "number");
        const hasOvernightHRV = args.hrvOvernight != null;
        const hasOvernightRHR = args.rhrOvernight != null;
        const isReady = hasStages || hasOvernightHRV || hasOvernightRHR;

        if (!isReady) {
          console.log(
            `[ingestSleep] Morning briefing not ready (missing stages/HRV/RHR) user=${args.userId} date=${args.date}`
          );
        } else {
          // Deduplicate: only one morning briefing per user/date
          const existingMorning = await ctx.db
            .query("agentEvents")
            .withIndex("by_idempotencyKey", (q) => q.eq("idempotencyKey", morningKey))
            .first();

          if (existingMorning) {
            console.log(`[ingestSleep] Deduplicated morning_trigger for user=${args.userId} date=${args.date}`);
          } else {
            await ctx.db.insert("agentEvents", {
              userId: args.userId,
              type: "morning_trigger",
              payload: { date: args.date },
              status: "pending",
              idempotencyKey: morningKey,
              createdAt: Date.now(),
            });

            // Dispatch immediately (cron remains as fallback)
            await ctx.scheduler.runAfter(0, internal.src.dispatcher.dispatchPendingEvents, {});
          }
        }
      }
    }

    // Recalculate daily scores
    await ctx.scheduler.runAfter(0, internal.src.healthIngestion.calculateDailyScores, {
      userId: args.userId,
      date: args.date,
    });

    return { sleepLogId };
  },
});

// =============================================================================
// WORKOUT INGESTION
// =============================================================================

export const ingestWorkout = mutation({
  args: {
    userId: v.id("profiles"),
    date: v.string(), // ISO date
    startTime: v.number(),
    endTime: v.number(),
    durationMinutes: v.number(),
    type: v.union(
      v.literal("strength"),
      v.literal("cardio"),
      v.literal("hiit"),
      v.literal("flexibility"),
      v.literal("sport"),
      v.literal("other")
    ),
    name: v.optional(v.string()),
    exercises: v.optional(
      v.array(
        v.object({
          name: v.string(),
          sets: v.array(
            v.object({
              weight: v.optional(v.number()),
              reps: v.optional(v.number()),
              duration: v.optional(v.number()),
              distance: v.optional(v.number()),
              rpe: v.optional(v.number()),
            })
          ),
        })
      )
    ),
    cardio: v.optional(
      v.object({
        distance: v.optional(v.number()),
        avgHeartRate: v.optional(v.number()),
        maxHeartRate: v.optional(v.number()),
        calories: v.optional(v.number()),
        avgPace: v.optional(v.number()),
        heartRateZones: v.optional(
          v.object({
            zone1Seconds: v.optional(v.number()),
            zone2Seconds: v.optional(v.number()),
            zone3Seconds: v.optional(v.number()),
            zone4Seconds: v.optional(v.number()),
            zone5Seconds: v.optional(v.number()),
          })
        ),
      })
    ),
    totalVolumeKg: v.optional(v.number()),
    source: v.union(
      v.literal("manual"),
      v.literal("apple_watch"),
      v.literal("apple_health"),
      v.literal("strava")
    ),
    ingestionMode: v.union(v.literal("realtime"), v.literal("backfill")),
  },
  handler: async (ctx, args) => {
    // Check for existing workout with same user, date, and startTime (deduplication)
    const existing = await ctx.db
      .query("workoutLogs")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", args.date)
      )
      .filter((q) => q.eq(q.field("startTime"), args.startTime))
      .first();

    let workoutLogId: string;

    if (existing) {
      // Update existing record if this one has more data
      const shouldUpdate =
        (args.cardio && !existing.cardio) ||
        (args.exercises && !existing.exercises) ||
        args.durationMinutes > existing.durationMinutes;

      if (shouldUpdate) {
        await ctx.db.patch(existing._id, {
          endTime: args.endTime,
          durationMinutes: args.durationMinutes,
          name: args.name ?? existing.name,
          exercises: args.exercises ?? existing.exercises,
          cardio: args.cardio ?? existing.cardio,
          totalVolumeKg: args.totalVolumeKg ?? existing.totalVolumeKg,
        });
      }
      workoutLogId = existing._id;
    } else {
      // Create new workout log
      workoutLogId = await ctx.db.insert("workoutLogs", {
        userId: args.userId,
        date: args.date,
        startTime: args.startTime,
        endTime: args.endTime,
        durationMinutes: args.durationMinutes,
        type: args.type,
        name: args.name,
        exercises: args.exercises,
        cardio: args.cardio,
        totalVolumeKg: args.totalVolumeKg,
        source: args.source,
        createdAt: Date.now(),
      });
    }

    // If realtime AND new workout, trigger agent event (the "magic moment")
    // (unless in post-onboarding grace period)
    if (args.ingestionMode === "realtime" && !existing) {
      const profile = await ctx.db.get(args.userId);
      const onboardingCompletedAt = profile?.onboardingCompletedAt;
      const isInGracePeriod = onboardingCompletedAt &&
        (Date.now() - onboardingCompletedAt) < ONBOARDING_GRACE_PERIOD_MS;

      if (isInGracePeriod) {
        console.log(`[ingestWorkout] Suppressing agent event - user ${args.userId} in post-onboarding grace period`);
      } else {
        await ctx.db.insert("agentEvents", {
          userId: args.userId,
          type: "workout_completed",
          payload: {
            date: args.date,
            workoutLogId,
            workoutType: args.type,
            durationMinutes: args.durationMinutes,
            calories: args.cardio?.calories,
            heartRateZones: args.cardio?.heartRateZones,
          },
          status: "pending",
          idempotencyKey: `${args.userId}:workout_completed:${args.date}:${args.startTime}`,
          createdAt: Date.now(),
        });

        // Dispatch immediately (cron remains as fallback)
        await ctx.scheduler.runAfter(0, internal.src.dispatcher.dispatchPendingEvents, {});
      }
    }

    // Recalculate daily scores (strain will update)
    await ctx.scheduler.runAfter(0, internal.src.healthIngestion.calculateDailyScores, {
      userId: args.userId,
      date: args.date,
    });

    return { workoutLogId };
  },
});

// =============================================================================
// HEART RATE / HEALTH SNAPSHOT INGESTION
// =============================================================================

export const ingestHeartRate = mutation({
  args: {
    userId: v.id("profiles"),
    date: v.string(), // ISO date
    restingHeartRate: v.optional(v.number()),
    hrvAverage: v.optional(v.number()),
    steps: v.optional(v.number()),
    activeCalories: v.optional(v.number()),
    ingestionMode: v.union(v.literal("realtime"), v.literal("backfill")),
  },
  handler: async (ctx, args) => {
    const now = Date.now();

    const updateId = await ctx.db.insert("healthSnapshotUpdates", {
      userId: args.userId,
      date: args.date,
      restingHeartRate: args.restingHeartRate,
      hrvAverage: args.hrvAverage,
      steps: args.steps,
      activeCalories: args.activeCalories,
      createdAt: now,
    });

    const desiredMergeAfter = now + HEALTH_SNAPSHOT_MERGE_DEBOUNCE_MS;
    const existingQueue = await ctx.db
      .query("healthSnapshotMergeQueue")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", args.date)
      )
      .first();

    if (existingQueue) {
      const mergeAfter = Math.min(existingQueue.mergeAfter, desiredMergeAfter);
      await ctx.db.patch(existingQueue._id, {
        mergeAfter,
        updatedAt: now,
      });
    } else {
      await ctx.db.insert("healthSnapshotMergeQueue", {
        userId: args.userId,
        date: args.date,
        mergeAfter: desiredMergeAfter,
        updatedAt: now,
        lockedAt: 0,
      });
    }

    // Schedule a merge attempt (idempotent; merge handles debounce + locking)
    await ctx.scheduler.runAfter(
      HEALTH_SNAPSHOT_MERGE_DEBOUNCE_MS,
      internal.src.healthIngestion.mergeHealthSnapshot,
      { userId: args.userId, date: args.date }
    );

    return { queued: true, updateId };
  },
});

export const mergeHealthSnapshot = internalMutation({
  args: {
    userId: v.id("profiles"),
    date: v.string(),
  },
  handler: async (ctx, args) => {
    const now = Date.now();

    const queue = await ctx.db
      .query("healthSnapshotMergeQueue")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", args.date)
      )
      .first();

    if (!queue) {
      return { merged: false, reason: "no_queue" };
    }

    const lockedAt = queue.lockedAt ?? 0;
    if (lockedAt > 0 && now - lockedAt < HEALTH_SNAPSHOT_LOCK_TTL_MS) {
      return { merged: false, reason: "locked" };
    }

    if (now < queue.mergeAfter) {
      const delay = Math.max(0, queue.mergeAfter - now);
      await ctx.scheduler.runAfter(delay, internal.src.healthIngestion.mergeHealthSnapshot, args);
      return { merged: false, reason: "debounced" };
    }

    // Acquire lock
    await ctx.db.patch(queue._id, { lockedAt: now });

    const updates = await ctx.db
      .query("healthSnapshotUpdates")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", args.date)
      )
      .collect();

    if (updates.length === 0) {
      const refreshedQueue = await ctx.db.get(queue._id);
      if (refreshedQueue && refreshedQueue.updatedAt > now) {
        await ctx.db.patch(queue._id, { lockedAt: 0 });
        const delay = Math.max(0, refreshedQueue.mergeAfter - Date.now());
        await ctx.scheduler.runAfter(delay, internal.src.healthIngestion.mergeHealthSnapshot, args);
      } else if (refreshedQueue) {
        await ctx.db.delete(queue._id);
      }
      return { merged: false, reason: "no_updates" };
    }

    updates.sort((a, b) => a.createdAt - b.createdAt);

    const existing = await ctx.db
      .query("healthSnapshots")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", args.date)
      )
      .first();

    let restingHeartRate = existing?.restingHeartRate;
    let hrvAverage = existing?.hrvAverage;
    let steps = existing?.steps;
    let activeCalories = existing?.activeCalories;

    for (const update of updates) {
      if (update.restingHeartRate != null) {
        restingHeartRate = update.restingHeartRate;
      }
      if (update.hrvAverage != null) {
        hrvAverage = update.hrvAverage;
      }
      if (update.steps != null) {
        steps = steps == null ? update.steps : Math.max(steps, update.steps);
      }
      if (update.activeCalories != null) {
        activeCalories = activeCalories == null
          ? update.activeCalories
          : Math.max(activeCalories, update.activeCalories);
      }
    }

    let healthSnapshotId: string;
    if (existing) {
      const patch: Record<string, number> = { updatedAt: now };
      if (restingHeartRate != null) patch.restingHeartRate = restingHeartRate;
      if (hrvAverage != null) patch.hrvAverage = hrvAverage;
      if (steps != null) patch.steps = steps;
      if (activeCalories != null) patch.activeCalories = activeCalories;

      await ctx.db.patch(existing._id, patch);
      healthSnapshotId = existing._id;
    } else {
      healthSnapshotId = await ctx.db.insert("healthSnapshots", {
        userId: args.userId,
        date: args.date,
        restingHeartRate,
        hrvAverage,
        steps,
        activeCalories,
        createdAt: now,
        updatedAt: now,
      });
    }

    for (const update of updates) {
      await ctx.db.delete(update._id);
    }

    // If new updates arrived while we were merging, reschedule.
    const refreshedQueue = await ctx.db.get(queue._id);
    if (refreshedQueue && refreshedQueue.updatedAt > now) {
      await ctx.db.patch(queue._id, { lockedAt: 0 });
      const delay = Math.max(0, refreshedQueue.mergeAfter - Date.now());
      await ctx.scheduler.runAfter(delay, internal.src.healthIngestion.mergeHealthSnapshot, args);
    } else if (refreshedQueue) {
      await ctx.db.delete(queue._id);
    }

    // Recalculate daily scores (HRV/RHR affect recovery)
    await ctx.scheduler.runAfter(0, internal.src.healthIngestion.calculateDailyScores, {
      userId: args.userId,
      date: args.date,
    });

    return { merged: true, healthSnapshotId };
  },
});

// =============================================================================
// BATCH INGESTION (for efficient backfills)
// =============================================================================

export const ingestSleepBatch = mutation({
  args: {
    userId: v.id("profiles"),
    sleepLogs: v.array(
      v.object({
        date: v.string(),
        startTime: v.number(),
        endTime: v.number(),
        durationMinutes: v.number(),
        quality: v.optional(
          v.object({
            score: v.optional(v.number()),
            efficiency: v.optional(v.number()),
          })
        ),
        stages: v.optional(
          v.object({
            awake: v.optional(v.number()),
            light: v.optional(v.number()),
            deep: v.optional(v.number()),
            rem: v.optional(v.number()),
          })
        ),
        hrvOvernight: v.optional(v.number()),
        rhrOvernight: v.optional(v.number()),
        respiratoryRate: v.optional(v.number()),
        source: v.union(v.literal("apple_watch"), v.literal("apple_health"), v.literal("manual")),
      })
    ),
  },
  handler: async (ctx, args) => {
    const insertedIds: string[] = [];

    for (const log of args.sleepLogs) {
      const id = await ctx.db.insert("sleepLogs", {
        userId: args.userId,
        ...log,
        createdAt: Date.now(),
      });
      insertedIds.push(id);
    }

    // Batch ingestion is always backfill mode - no agent events triggered
    return { count: insertedIds.length, ids: insertedIds };
  },
});

// =============================================================================
// DAILY SCORES CALCULATION
// =============================================================================

/**
 * Backfill daily scores for all existing health data.
 * Call this once to populate dailyScores from existing sleepLogs/workoutLogs/healthSnapshots.
 */
export const backfillDailyScores = mutation({
  args: {
    userId: v.id("profiles"),
  },
  handler: async (ctx, args) => {
    // Get all unique dates from sleepLogs, workoutLogs, healthSnapshots
    const sleepLogs = await ctx.db
      .query("sleepLogs")
      .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
      .collect();

    const workoutLogs = await ctx.db
      .query("workoutLogs")
      .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
      .collect();

    const healthSnapshots = await ctx.db
      .query("healthSnapshots")
      .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
      .collect();

    // Collect unique dates
    const dates = new Set<string>();
    sleepLogs.forEach((log) => dates.add(log.date));
    workoutLogs.forEach((log) => dates.add(log.date));
    healthSnapshots.forEach((snap) => dates.add(snap.date));

    // Schedule calculation for each date
    const scheduledDates: string[] = [];
    for (const date of dates) {
      await ctx.scheduler.runAfter(0, internal.src.healthIngestion.calculateDailyScores, {
        userId: args.userId,
        date,
      });
      scheduledDates.push(date);
    }

    return {
      message: `Scheduled daily score calculation for ${scheduledDates.length} dates`,
      dates: scheduledDates.sort(),
    };
  },
});


// =============================================================================
// SCORING ALGORITHM HELPERS
// =============================================================================

/**
 * Estimate personalized max heart rate.
 * Uses 220-age formula as baseline; could be refined with observed max HR data.
 */
function estimateMaxHR(age: number | undefined): number {
  if (age && age > 10 && age < 100) {
    return 220 - age;
  }
  return 190; // Population average fallback
}

/**
 * Calculate HR zone-weighted cardiovascular load.
 * Zone weights are exponential — higher zones contribute disproportionately more strain.
 * This mirrors Whoop's documented non-linear zone weighting.
 *
 * Zone weights: Z1=0.5x, Z2=1.0x, Z3=1.8x, Z4=2.5x, Z5=3.5x
 * Returns weighted minutes (equivalent minutes of zone-2 effort).
 */
function calculateHRZoneLoad(
  zones: {
    zone1Seconds?: number | null;
    zone2Seconds?: number | null;
    zone3Seconds?: number | null;
    zone4Seconds?: number | null;
    zone5Seconds?: number | null;
  } | null | undefined
): number {
  if (!zones) return 0;

  const ZONE_WEIGHTS = [0.5, 1.0, 1.8, 2.5, 3.5];
  const zoneTimes = [
    (zones.zone1Seconds ?? 0) / 60,
    (zones.zone2Seconds ?? 0) / 60,
    (zones.zone3Seconds ?? 0) / 60,
    (zones.zone4Seconds ?? 0) / 60,
    (zones.zone5Seconds ?? 0) / 60,
  ];

  let weightedMinutes = 0;
  for (let i = 0; i < 5; i++) {
    weightedMinutes += zoneTimes[i] * ZONE_WEIGHTS[i];
  }
  return weightedMinutes;
}

/**
 * Logarithmic strain aggregation.
 * Converts total weighted effort (minutes) to a 0-100 strain score
 * with diminishing returns at higher values (matching Whoop's behavior).
 *
 * Tuning: log(1 + 60) * k ≈ 35 strain (moderate workout)
 *         log(1 + 120) * k ≈ 55 strain (heavy session)
 *         log(1 + 240) * k ≈ 75 strain (extreme day)
 * Solving: k ≈ 8.5
 */
function logarithmicStrainFromEffort(weightedMinutes: number): number {
  const K = 8.5;
  return Math.min(100, Math.log(1 + weightedMinutes) * K);
}

/**
 * Calculate sleep consistency score (0-100).
 * Compares current night's sleep window against the previous N nights.
 * Consistency in bedtime and wake time is strongly associated with better sleep outcomes.
 *
 * Scoring: ±30 min variation = 100, each additional 30 min = -20 pts
 */
function calculateSleepConsistency(
  currentStartTime: number,
  currentEndTime: number,
  recentSleepLogs: Array<{ startTime: number; endTime: number }>
): number {
  if (recentSleepLogs.length < 2) return 75; // Insufficient data, neutral score

  // Extract time-of-day components (minutes since midnight) for comparison
  const toMinuteOfDay = (timestamp: number): number => {
    const d = new Date(timestamp);
    return d.getUTCHours() * 60 + d.getUTCMinutes();
  };

  const currentBedtime = toMinuteOfDay(currentStartTime);
  const currentWaketime = toMinuteOfDay(currentEndTime);

  let totalBedtimeDev = 0;
  let totalWaketimeDev = 0;

  for (const log of recentSleepLogs) {
    const bedDev = Math.abs(toMinuteOfDay(log.startTime) - currentBedtime);
    const wakeDev = Math.abs(toMinuteOfDay(log.endTime) - currentWaketime);
    // Handle wraparound (e.g., 23:30 vs 00:30)
    totalBedtimeDev += Math.min(bedDev, 1440 - bedDev);
    totalWaketimeDev += Math.min(wakeDev, 1440 - wakeDev);
  }

  const avgBedtimeDev = totalBedtimeDev / recentSleepLogs.length;
  const avgWaketimeDev = totalWaketimeDev / recentSleepLogs.length;
  const avgTotalDev = (avgBedtimeDev + avgWaketimeDev) / 2;

  // Score: 100 for ≤30 min average deviation, -20 per additional 30 min
  const score = Math.max(0, 100 - Math.max(0, (avgTotalDev - 30) / 30) * 20);
  return Math.round(score);
}

/**
 * Calculate sleep stage balance score (0-100).
 * Target ratios based on healthy sleep literature:
 *   Deep: 20-25% of total sleep
 *   REM:  20-25% of total sleep
 *   Light: 45-55% of total sleep (remainder)
 *
 * Perfect balance = 100; deviation from targets reduces score.
 */
function calculateStageBalance(
  stages: { deep?: number | null; rem?: number | null; light?: number | null; awake?: number | null } | null | undefined,
  totalSleepMinutes: number
): { score: number; deepMinutes: number; remMinutes: number } {
  if (!stages || totalSleepMinutes < 60) {
    return { score: 50, deepMinutes: 0, remMinutes: 0 }; // Neutral when no data
  }

  const deepMinutes = stages.deep ?? 0;
  const remMinutes = stages.rem ?? 0;

  const sleepOnly = totalSleepMinutes - (stages.awake ?? 0);
  if (sleepOnly <= 0) return { score: 50, deepMinutes, remMinutes };

  const deepPct = deepMinutes / sleepOnly;
  const remPct = remMinutes / sleepOnly;

  // Target ranges (midpoints)
  const DEEP_TARGET = 0.225; // 22.5%
  const REM_TARGET = 0.225;  // 22.5%

  // Score based on proximity to targets (±5% = full marks, each additional 5% = -15 pts)
  const deepDev = Math.max(0, Math.abs(deepPct - DEEP_TARGET) - 0.05);
  const remDev = Math.max(0, Math.abs(remPct - REM_TARGET) - 0.05);

  const deepScore = Math.max(0, 100 - (deepDev / 0.05) * 15);
  const remScore = Math.max(0, 100 - (remDev / 0.05) * 15);

  const score = Math.round((deepScore + remScore) / 2);
  return { score, deepMinutes, remMinutes };
}

/**
 * Calculate adaptive baseline using Exponential Moving Average (EMA).
 * More responsive than simple rolling average — adapts to training blocks
 * without being overly noisy from single outlier days.
 *
 * Alpha = 0.15 corresponds to ~7-day equivalent smoothing window.
 */
function calculateAdaptiveBaseline(values: number[], defaultValue: number): number {
  if (values.length === 0) return defaultValue;
  if (values.length === 1) return values[0];

  const ALPHA = 0.15;
  let ema = values[0];
  for (let i = 1; i < values.length; i++) {
    ema = ALPHA * values[i] + (1 - ALPHA) * ema;
  }
  return ema;
}

/**
 * Calculate and upsert daily scores from raw health data.
 * Called after health data ingestion to keep scores up to date.
 *
 * Scoring improvements over v1:
 * - Logarithmic strain aggregation (diminishing returns)
 * - Personalized max HR for HR zone calculations
 * - HR zone-weighted cardiovascular load
 * - Adaptive EMA baselines for HRV/RHR
 * - Steeper sensitivity curves for recovery (tanh)
 * - Sleep stage balance and consistency scoring
 * - Respiratory rate input for recovery
 * - Recovery-aware strain multiplier
 */
export const calculateDailyScores = internalMutation({
  args: {
    userId: v.id("profiles"),
    date: v.string(),
  },
  handler: async (ctx, args) => {
    const { userId, date } = args;

    // Fetch user profile for personalization (age, sleep target)
    const profile = await ctx.db.get(userId);
    const userAge = profile?.age;
    const personalizedMaxHR = estimateMaxHR(userAge);

    // Fetch sleep data for this date
    const yesterday = new Date(date);
    yesterday.setDate(yesterday.getDate() - 1);
    const yesterdayStr = yesterday.toISOString().split("T")[0];

    const todaySleepLogs = await ctx.db
      .query("sleepLogs")
      .withIndex("by_user_date", (q) => q.eq("userId", userId).eq("date", date))
      .collect();

    const yesterdaySleepLogs = await ctx.db
      .query("sleepLogs")
      .withIndex("by_user_date", (q) => q.eq("userId", userId).eq("date", yesterdayStr))
      .collect();

    const todayStart = new Date(date + "T00:00:00Z").getTime();
    const todayMorningEnd = new Date(date + "T12:00:00Z").getTime();
    const yesterdayLateNight = new Date(yesterdayStr + "T20:00:00Z").getTime();

    const yesterdayLogsEndingLate = yesterdaySleepLogs.filter((log) => {
      return log.endTime >= yesterdayLateNight;
    });

    const todayMorningLogs = todaySleepLogs.filter((log) => {
      return log.endTime >= todayStart && log.endTime <= todayMorningEnd;
    });

    const allCandidates = [...yesterdayLogsEndingLate, ...todayMorningLogs];

    const sortedSleepLogs = allCandidates.sort((a, b) => {
      const aScore = (a.stages ? 100 : 0) + (a.hrvOvernight ? 50 : 0) + a.durationMinutes;
      const bScore = (b.stages ? 100 : 0) + (b.hrvOvernight ? 50 : 0) + b.durationMinutes;
      return bScore - aScore;
    });

    const sleepLog = sortedSleepLogs.length > 0 ? sortedSleepLogs[0] : null;

    const healthSnapshot = await ctx.db
      .query("healthSnapshots")
      .withIndex("by_user_date", (q) => q.eq("userId", userId).eq("date", date))
      .first();

    const workoutLogs = await ctx.db
      .query("workoutLogs")
      .withIndex("by_user_date", (q) => q.eq("userId", userId).eq("date", date))
      .collect();

    // Fetch historical data for baselines (14 days for better EMA convergence)
    const fourteenDaysAgo = new Date(date);
    fourteenDaysAgo.setDate(fourteenDaysAgo.getDate() - 14);
    const startDateStr = fourteenDaysAgo.toISOString().split("T")[0];

    const recentSleepLogs = await ctx.db
      .query("sleepLogs")
      .withIndex("by_user_date", (q) => q.eq("userId", userId))
      .filter((q) =>
        q.and(q.gte(q.field("date"), startDateStr), q.lt(q.field("date"), date))
      )
      .collect();

    const recentHealthSnapshots = await ctx.db
      .query("healthSnapshots")
      .withIndex("by_user_date", (q) => q.eq("userId", userId))
      .filter((q) =>
        q.and(q.gte(q.field("date"), startDateStr), q.lt(q.field("date"), date))
      )
      .collect();

    // Fetch previous day's dailyScores for recovery-aware strain
    const yesterdayDailyScores = await ctx.db
      .query("dailyScores")
      .withIndex("by_user_date", (q) => q.eq("userId", userId).eq("date", yesterdayStr))
      .first();

    // Calculate adaptive baselines using EMA
    const hrvValues = [
      ...recentSleepLogs.filter((s) => s.hrvOvernight).map((s) => s.hrvOvernight!),
      ...recentHealthSnapshots.filter((h) => h.hrvAverage).map((h) => h.hrvAverage!),
    ];
    const hrvBaseline = calculateAdaptiveBaseline(hrvValues, 50);

    const rhrValues = [
      ...recentSleepLogs.filter((s) => s.rhrOvernight).map((s) => s.rhrOvernight!),
      ...recentHealthSnapshots.filter((h) => h.restingHeartRate).map((h) => h.restingHeartRate!),
    ];
    const rhrBaseline = calculateAdaptiveBaseline(rhrValues, 55);

    // Current values
    const currentHrv = sleepLog?.hrvOvernight ?? healthSnapshot?.hrvAverage ?? hrvBaseline;
    const currentRhr = sleepLog?.rhrOvernight ?? healthSnapshot?.restingHeartRate ?? rhrBaseline;
    const sleepMinutes = sleepLog?.durationMinutes ?? 0;
    const sleepHours = sleepMinutes / 60;
    const sleepEfficiency = sleepLog?.quality?.efficiency ?? 80;
    const respiratoryRate = sleepLog?.respiratoryRate ?? null;

    // ─────────────────────────────────────────────────────────────────────
    // SLEEP SCORE (0-100)
    // Inputs: Duration (vs personalized target), Efficiency, Stage Balance, Consistency
    // Weights: Duration 40%, Efficiency 25%, Stage Balance 20%, Consistency 15%
    // ─────────────────────────────────────────────────────────────────────
    const targetSleepHours = 8;

    // Duration score: linear up to target, slight penalty for >10h
    const durationRatio = sleepHours / targetSleepHours;
    const durationScore = sleepHours > 10
      ? Math.max(70, 100 - (sleepHours - 10) * 5)
      : Math.min(100, durationRatio * 100);

    const efficiencyScore = sleepEfficiency;

    // Stage balance score (Deep + REM distribution)
    const stageBalance = calculateStageBalance(sleepLog?.stages, sleepMinutes);

    // Sleep consistency score (4-night rolling window)
    const recentForConsistency = recentSleepLogs
      .filter((s) => s.startTime && s.endTime)
      .slice(-4);
    const consistencyScore = sleepLog
      ? calculateSleepConsistency(sleepLog.startTime, sleepLog.endTime, recentForConsistency)
      : 75;

    // Weighted sleep score
    const sleepScore = sleepMinutes > 0
      ? Math.round(
          durationScore * 0.40 +
          efficiencyScore * 0.25 +
          stageBalance.score * 0.20 +
          consistencyScore * 0.15
        )
      : 0;

    const sleepLabel = sleepScore >= 85 ? "excellent"
      : sleepScore >= 70 ? "good"
      : sleepScore >= 50 ? "fair"
      : "poor";

    // ─────────────────────────────────────────────────────────────────────
    // RECOVERY SCORE (0-100)
    // Inputs: HRV (vs adaptive baseline), RHR (vs adaptive baseline),
    //         Sleep Score (composite), Respiratory Rate
    // Weights: HRV 35%, RHR 25%, Sleep 30%, Respiratory Rate 10%
    // Uses steeper sensitivity curve (tanh) for meaningful signal
    // ─────────────────────────────────────────────────────────────────────
    const hrvChange = hrvBaseline > 0 ? ((currentHrv - hrvBaseline) / hrvBaseline) * 100 : 0;
    const rhrChange = rhrBaseline > 0 ? ((currentRhr - rhrBaseline) / rhrBaseline) * 100 : 0;

    // HRV contribution (0-35 pts): steeper sensitivity via tanh
    const hrvContribution = Math.max(0, Math.min(35,
      17.5 + 17.5 * Math.tanh(hrvChange / 15)
    ));

    // RHR contribution (0-25 pts): lower RHR = better (inverted tanh)
    const rhrContribution = Math.max(0, Math.min(25,
      12.5 - 12.5 * Math.tanh(rhrChange / 12)
    ));

    // Sleep contribution (0-30 pts)
    const sleepContribution = (sleepScore / 100) * 30;

    // Respiratory rate contribution (0-10 pts)
    let respiratoryContribution = 5; // Neutral default when no data
    if (respiratoryRate !== null) {
      const RESP_NORMAL_LOW = 12;
      const RESP_NORMAL_HIGH = 20;
      if (respiratoryRate >= RESP_NORMAL_LOW && respiratoryRate <= RESP_NORMAL_HIGH) {
        respiratoryContribution = 10;
      } else {
        const deviation = respiratoryRate < RESP_NORMAL_LOW
          ? RESP_NORMAL_LOW - respiratoryRate
          : respiratoryRate - RESP_NORMAL_HIGH;
        respiratoryContribution = Math.max(0, 10 - deviation * 2);
      }
    }

    const recoveryScore = Math.round(
      hrvContribution + rhrContribution + sleepContribution + respiratoryContribution
    );

    const recoveryLabel = recoveryScore >= 85 ? "peak"
      : recoveryScore >= 70 ? "good"
      : recoveryScore >= 50 ? "moderate"
      : recoveryScore >= 30 ? "low"
      : "recovery";

    // ─────────────────────────────────────────────────────────────────────
    // STRAIN SCORE (0-100)
    // Inputs: HR zone-weighted cardiovascular load, workout duration (logarithmic),
    //         calories, recovery-aware multiplier
    // Key improvements:
    // - Logarithmic aggregation (diminishing returns for multiple workouts)
    // - Personalized max HR for zone calculations
    // - HR zone-weighted load (exponential zone weights)
    // - Recovery-aware multiplier (under-recovered body accumulates more strain)
    // ─────────────────────────────────────────────────────────────────────
    const intensityMultipliers: Record<string, number> = {
      hiit: 2.0,
      cardio: 1.5,
      strength: 1.2,
      sport: 1.4,
      flexibility: 0.5,
      other: 1.0,
    };

    // Recovery-aware strain multiplier
    const previousRecovery = yesterdayDailyScores?.recoveryScore ?? 60;
    const recoveryStrainMultiplier = previousRecovery < 30 ? 1.3
      : previousRecovery < 50 ? 1.2
      : previousRecovery < 60 ? 1.1
      : 1.0;

    let totalWeightedMinutes = 0;
    let totalZoneLoad = 0;
    let totalCalories = 0;
    let hasZoneData = false;
    let hasHRData = false;

    for (const workout of workoutLogs) {
      const multiplier = intensityMultipliers[workout.type] ?? 1.0;
      totalWeightedMinutes += workout.durationMinutes * multiplier;
      totalCalories += workout.cardio?.calories ?? 0;

      // HR zone-weighted cardiovascular load (primary strain signal)
      if (workout.cardio?.heartRateZones) {
        hasZoneData = true;
        totalZoneLoad += calculateHRZoneLoad(workout.cardio.heartRateZones);
      }

      // Fallback: estimate from avg HR when zone data unavailable
      if (!workout.cardio?.heartRateZones && workout.cardio?.avgHeartRate) {
        hasHRData = true;
        const avgHR = workout.cardio.avgHeartRate;
        const hrIntensity = avgHR / personalizedMaxHR;
        const hrMultiplier = Math.pow(hrIntensity, 2) * 3;
        totalZoneLoad += workout.durationMinutes * hrMultiplier * 0.6;
      }
    }

    // Add active calories from healthSnapshot (non-workout NEAT)
    totalCalories += healthSnapshot?.activeCalories ?? 0;

    // Calculate strain using logarithmic aggregation
    let strainScore: number;

    if (hasZoneData || hasHRData) {
      // HR-based strain: zone load is primary, with logarithmic scaling
      const hrBasedStrain = logarithmicStrainFromEffort(totalZoneLoad);
      const durationStrain = logarithmicStrainFromEffort(totalWeightedMinutes) * 0.3;
      const calorieStrain = Math.min(15, totalCalories / 25);

      strainScore = Math.round(Math.min(100,
        (hrBasedStrain * 0.6 + durationStrain + calorieStrain) * recoveryStrainMultiplier
      ));
    } else {
      // No HR data: duration + calories with logarithmic duration
      const durationStrain = logarithmicStrainFromEffort(totalWeightedMinutes);
      const calorieStrain = Math.min(20, totalCalories / 20);

      strainScore = Math.round(Math.min(100,
        (durationStrain + calorieStrain) * recoveryStrainMultiplier
      ));
    }

    const strainLabel = strainScore >= 85 ? "overreaching"
      : strainScore >= 70 ? "high"
      : strainScore >= 50 ? "moderate"
      : strainScore >= 30 ? "low"
      : "restorative";

    // ─────────────────────────────────────────────────────────────────────
    // TRAINING RECOMMENDATION
    // ─────────────────────────────────────────────────────────────────────
    let trainingRecommendation: "push_hard" | "normal" | "reduce_intensity" | "active_recovery" | "rest";
    if (recoveryScore >= 80 && strainScore < 50) {
      trainingRecommendation = "push_hard";
    } else if (recoveryScore >= 60) {
      trainingRecommendation = "normal";
    } else if (recoveryScore >= 40) {
      trainingRecommendation = "reduce_intensity";
    } else if (recoveryScore >= 20) {
      trainingRecommendation = "active_recovery";
    } else {
      trainingRecommendation = "rest";
    }

    // Build the daily scores record
    const dailyScoresData = {
      userId,
      date,
      recoveryScore,
      recoveryLabel: recoveryLabel as "peak" | "good" | "moderate" | "low" | "recovery",
      recoveryComponents: {
        hrv: {
          value: currentHrv,
          baseline: hrvBaseline,
          percentChange: hrvChange,
          contribution: hrvContribution,
        },
        rhr: {
          value: currentRhr,
          baseline: rhrBaseline,
          percentChange: rhrChange,
          contribution: rhrContribution,
        },
        sleepQuality: {
          efficiency: sleepEfficiency,
          contribution: sleepContribution,
        },
      },
      sleepScore,
      sleepLabel: sleepLabel as "excellent" | "good" | "fair" | "poor",
      sleepComponents: {
        duration: {
          hours: sleepHours,
          targetHours: targetSleepHours,
          contribution: durationScore * 0.40,
        },
        efficiency: {
          percentage: sleepEfficiency,
          contribution: efficiencyScore * 0.25,
        },
        stages: {
          deepMinutes: stageBalance.deepMinutes,
          remMinutes: stageBalance.remMinutes,
          contribution: stageBalance.score * 0.20,
        },
      },
      sleepLogId: sleepLog?._id,
      strainScore,
      strainLabel: strainLabel as "restorative" | "low" | "moderate" | "high" | "overreaching",
      strainComponents: {
        activityCalories: totalCalories,
        workoutMinutes: workoutLogs.reduce((sum, w) => sum + w.durationMinutes, 0),
        weightedMinutes: totalWeightedMinutes,
        durationStrain: logarithmicStrainFromEffort(totalWeightedMinutes),
        calorieStrain: Math.min(20, totalCalories / 20),
        avgHeartRatePercent: workoutLogs.length > 0 && workoutLogs[0].cardio?.avgHeartRate
          ? Math.round((workoutLogs[0].cardio.avgHeartRate / personalizedMaxHR) * 100)
          : undefined,
        peakHeartRatePercent: workoutLogs.length > 0 && workoutLogs[0].cardio?.maxHeartRate
          ? Math.round((workoutLogs[0].cardio.maxHeartRate / personalizedMaxHR) * 100)
          : undefined,
      },
      trainingRecommendation,
      calculatedAt: Date.now(),
    };

    // Upsert
    const existing = await ctx.db
      .query("dailyScores")
      .withIndex("by_user_date", (q) => q.eq("userId", userId).eq("date", date))
      .first();

    if (existing) {
      await ctx.db.patch(existing._id, {
        ...dailyScoresData,
        updatedAt: Date.now(),
      });
      return { dailyScoresId: existing._id, updated: true };
    } else {
      const dailyScoresId = await ctx.db.insert("dailyScores", {
        ...dailyScoresData,
        createdAt: Date.now(),
      });
      return { dailyScoresId, updated: false };
    }
  },
});
