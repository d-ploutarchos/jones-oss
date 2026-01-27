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

/**
 * Calculate and upsert daily scores from raw health data.
 * Called after health data ingestion to keep scores up to date.
 */
export const calculateDailyScores = internalMutation({
  args: {
    userId: v.id("profiles"),
    date: v.string(),
  },
  handler: async (ctx, args) => {
    const { userId, date } = args;

    // Fetch sleep data for this date
    // We need to find "last night's sleep" which could be:
    // 1. A sleep log with date = today (woke up today)
    // 2. A sleep log with date = yesterday but endTime is in early morning hours (timezone issue)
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

    // Find sleep that represents "last night" - wake up time should be early morning of today
    // Parse today's date to get the day boundaries
    const todayStart = new Date(date + "T00:00:00Z").getTime();
    const todayMorningEnd = new Date(date + "T12:00:00Z").getTime(); // Consider wake-ups before noon

    // For timezone handling: also consider yesterday's logs that end late (after 20:00 UTC)
    // because in timezones like CET (UTC+1), 23:00 UTC = 00:00 local = early morning
    const yesterdayLateNight = new Date(yesterdayStr + "T20:00:00Z").getTime();

    // Check yesterday's logs for any that end late (timezone: actually early morning local time)
    const yesterdayLogsEndingLate = yesterdaySleepLogs.filter((log) => {
      return log.endTime >= yesterdayLateNight;
    });

    // Check today's logs for morning wake-ups
    const todayMorningLogs = todaySleepLogs.filter((log) => {
      return log.endTime >= todayStart && log.endTime <= todayMorningEnd;
    });

    // Combine candidates and pick the best one (most complete, longest duration)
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

    // Fetch 7-day historical data for baselines
    const sevenDaysAgo = new Date(date);
    sevenDaysAgo.setDate(sevenDaysAgo.getDate() - 7);
    const startDateStr = sevenDaysAgo.toISOString().split("T")[0];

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

    // Calculate baselines
    const hrvValues = [
      ...recentSleepLogs.filter((s) => s.hrvOvernight).map((s) => s.hrvOvernight!),
      ...recentHealthSnapshots.filter((h) => h.hrvAverage).map((h) => h.hrvAverage!),
    ];
    // Conservative defaults for new users (aligned with population averages)
    // HRV: 50ms is average for adults - below this suggests reduced recovery
    // RHR: 55 bpm is good athletic baseline - above this suggests elevated stress
    const hrvBaseline = hrvValues.length > 0
      ? hrvValues.reduce((a, b) => a + b, 0) / hrvValues.length
      : 50; // Conservative default (average adult HRV)

    const rhrValues = [
      ...recentSleepLogs.filter((s) => s.rhrOvernight).map((s) => s.rhrOvernight!),
      ...recentHealthSnapshots.filter((h) => h.restingHeartRate).map((h) => h.restingHeartRate!),
    ];
    const rhrBaseline = rhrValues.length > 0
      ? rhrValues.reduce((a, b) => a + b, 0) / rhrValues.length
      : 55; // Conservative default (good resting HR)

    // Current values
    const currentHrv = sleepLog?.hrvOvernight ?? healthSnapshot?.hrvAverage ?? hrvBaseline;
    const currentRhr = sleepLog?.rhrOvernight ?? healthSnapshot?.restingHeartRate ?? rhrBaseline;
    const sleepMinutes = sleepLog?.durationMinutes ?? 0;
    const sleepHours = sleepMinutes / 60;
    const sleepEfficiency = sleepLog?.quality?.efficiency ?? 80; // Conservative default

    // ─────────────────────────────────────────────────────────────────────
    // SLEEP SCORE (0-100)
    // Based on: duration (target 8h), efficiency
    // ─────────────────────────────────────────────────────────────────────
    const targetSleepHours = 8;
    const durationScore = Math.min(100, (sleepHours / targetSleepHours) * 100);
    const efficiencyScore = sleepEfficiency;
    const sleepScore = sleepMinutes > 0
      ? Math.round(durationScore * 0.6 + efficiencyScore * 0.4)
      : 0;

    const sleepLabel = sleepScore >= 85 ? "excellent"
      : sleepScore >= 70 ? "good"
      : sleepScore >= 50 ? "fair"
      : "poor";

    // ─────────────────────────────────────────────────────────────────────
    // RECOVERY SCORE (0-100)
    // Based on: HRV vs baseline, RHR vs baseline, sleep quality
    // ─────────────────────────────────────────────────────────────────────
    const hrvChange = ((currentHrv - hrvBaseline) / hrvBaseline) * 100;
    const rhrChange = ((currentRhr - rhrBaseline) / rhrBaseline) * 100;

    // HRV contribution: higher than baseline = good (up to 30 pts)
    const hrvContribution = Math.max(0, Math.min(30, 15 + hrvChange * 0.5));
    // RHR contribution: lower than baseline = good (up to 30 pts)
    const rhrContribution = Math.max(0, Math.min(30, 15 - rhrChange * 0.5));
    // Sleep contribution (up to 40 pts)
    const sleepContribution = (sleepScore / 100) * 40;

    const recoveryScore = Math.round(hrvContribution + rhrContribution + sleepContribution);

    const recoveryLabel = recoveryScore >= 85 ? "peak"
      : recoveryScore >= 70 ? "good"
      : recoveryScore >= 50 ? "moderate"
      : recoveryScore >= 30 ? "low"
      : "recovery";

    // ─────────────────────────────────────────────────────────────────────
    // STRAIN SCORE (0-100)
    // Improved calculation using:
    // - Workout duration × intensity multiplier (based on type)
    // - Calories burned (weighted)
    // - Heart rate data when available (future)
    // ─────────────────────────────────────────────────────────────────────

    // Intensity multipliers by workout type (based on typical cardiovascular load)
    const intensityMultipliers: Record<string, number> = {
      hiit: 2.0,        // High intensity = 2x strain per minute
      cardio: 1.5,      // Running, cycling = 1.5x
      strength: 1.2,    // Weight training = 1.2x
      sport: 1.4,       // Sports = 1.4x
      flexibility: 0.5, // Yoga, stretching = 0.5x
      other: 1.0,       // Default
    };

    // Calculate weighted strain from each workout
    let totalWeightedMinutes = 0;
    let totalCalories = 0;
    let totalHRStrain = 0;
    let hasHRData = false;

    for (const workout of workoutLogs) {
      const multiplier = intensityMultipliers[workout.type] ?? 1.0;
      totalWeightedMinutes += workout.durationMinutes * multiplier;
      totalCalories += workout.cardio?.calories ?? 0;

      // If we have HR data, calculate HR-based strain (time in zones)
      if (workout.cardio?.avgHeartRate && workout.cardio?.maxHeartRate) {
        hasHRData = true;
        // Estimate strain from avg HR as % of max (assuming max HR ~190)
        const avgHR = workout.cardio.avgHeartRate;
        const estimatedMaxHR = 190; // Could be personalized
        const hrIntensity = avgHR / estimatedMaxHR;
        // Higher HR % = more strain (exponential relationship)
        const hrMultiplier = Math.pow(hrIntensity, 2) * 3;
        totalHRStrain += workout.durationMinutes * hrMultiplier;
      }
    }

    // Add active calories from healthSnapshot (non-workout activity)
    totalCalories += healthSnapshot?.activeCalories ?? 0;

    // Calculate strain components
    // Duration strain: 60 weighted minutes ≈ 40 strain, 120 weighted min ≈ 70
    const durationStrain = Math.min(70, totalWeightedMinutes * 0.58);

    // Calorie strain: 500 cal ≈ 30 strain (secondary factor)
    const calorieStrain = Math.min(30, totalCalories / 17);

    // If we have HR data, blend it in (future: make this primary)
    let strainScore: number;
    if (hasHRData && totalHRStrain > 0) {
      // Blend HR-based strain with duration/calorie strain
      const hrBasedStrain = Math.min(100, totalHRStrain);
      strainScore = Math.round((hrBasedStrain * 0.6) + (durationStrain * 0.3) + (calorieStrain * 0.1));
    } else {
      // No HR data - use duration + calories
      strainScore = Math.round(Math.min(100, durationStrain + calorieStrain));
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
          contribution: durationScore * 0.6,
        },
        efficiency: {
          percentage: sleepEfficiency,
          contribution: efficiencyScore * 0.4,
        },
      },
      sleepLogId: sleepLog?._id,
      strainScore,
      strainLabel: strainLabel as "restorative" | "low" | "moderate" | "high" | "overreaching",
      strainComponents: {
        activityCalories: totalCalories,
        workoutMinutes: workoutLogs.reduce((sum, w) => sum + w.durationMinutes, 0),
        weightedMinutes: totalWeightedMinutes,
        durationStrain,
        calorieStrain,
      },
      trainingRecommendation,
      calculatedAt: Date.now(),
    };

    // Upsert - check if exists first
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
