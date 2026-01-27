import { query, mutation } from "../_generated/server";
import { v } from "convex/values";

export const debugHealthSnapshots = query({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    const snapshots = await ctx.db
      .query("healthSnapshots")
      .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
      .collect();
    return snapshots.map(s => ({
      _id: s._id,
      date: s.date,
      hrvAverage: s.hrvAverage,
      restingHeartRate: s.restingHeartRate,
      steps: s.steps,
      activeCalories: s.activeCalories,
    }));
  },
});

export const debugWorkoutLogs = query({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    const logs = await ctx.db
      .query("workoutLogs")
      .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
      .collect();
    return logs.map(w => ({
      _id: w._id,
      date: w.date,
      type: w.type,
      name: w.name,
      durationMinutes: w.durationMinutes,
      cardio: w.cardio,
      source: w.source,
    }));
  },
});

export const debugDailyScores = query({
  args: { userId: v.id("profiles"), date: v.optional(v.string()) },
  handler: async (ctx, args) => {
    if (args.date) {
      const score = await ctx.db
        .query("dailyScores")
        .withIndex("by_user_date", (q) => q.eq("userId", args.userId).eq("date", args.date!))
        .first();
      return score;
    }
    const scores = await ctx.db
      .query("dailyScores")
      .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
      .collect();
    return scores;
  },
});

/**
 * Force recalculate a single day's scores directly (no scheduler)
 */
export const forceRecalculateDay = mutation({
  args: { userId: v.id("profiles"), date: v.string() },
  handler: async (ctx, args) => {
    const { userId, date } = args;

    // Fetch sleep data for this date
    // The "date" field represents the wake-up date, so we use today's sleep log directly
    const todaySleepLogs = await ctx.db
      .query("sleepLogs")
      .withIndex("by_user_date", (q) => q.eq("userId", userId).eq("date", date))
      .collect();

    // Use the most complete sleep log for today (prefer one with HRV and stages)
    const sortedSleepLogs = todaySleepLogs.sort((a, b) => {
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

    // Calculate strain with improved formula
    const intensityMultipliers: Record<string, number> = {
      hiit: 2.0,
      cardio: 1.5,
      strength: 1.2,
      sport: 1.4,
      flexibility: 0.5,
      other: 1.0,
    };

    let totalWeightedMinutes = 0;
    let totalCalories = 0;

    for (const workout of workoutLogs) {
      const multiplier = intensityMultipliers[workout.type] ?? 1.0;
      totalWeightedMinutes += workout.durationMinutes * multiplier;
      totalCalories += workout.cardio?.calories ?? 0;
    }
    totalCalories += healthSnapshot?.activeCalories ?? 0;

    const durationStrain = Math.min(70, totalWeightedMinutes * 0.58);
    const calorieStrain = Math.min(30, totalCalories / 17);
    const strainScore = Math.round(Math.min(100, durationStrain + calorieStrain));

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

    // Calculate baselines from user data (conservative defaults if no data)
    const hrvValues = [
      ...recentSleepLogs.filter((s) => s.hrvOvernight).map((s) => s.hrvOvernight!),
      ...recentHealthSnapshots.filter((h) => h.hrvAverage).map((h) => h.hrvAverage!),
    ];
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

    // Get current values
    const currentHrv = sleepLog?.hrvOvernight ?? healthSnapshot?.hrvAverage ?? hrvBaseline;
    const currentRhr = sleepLog?.rhrOvernight ?? healthSnapshot?.restingHeartRate ?? rhrBaseline;
    const sleepMinutes = sleepLog?.durationMinutes ?? 0;
    const sleepHours = sleepMinutes / 60;
    const sleepEfficiency = sleepLog?.quality?.efficiency ?? 80; // Conservative default

    // Sleep score
    const durationScore = Math.min(100, (sleepHours / 8) * 100);
    const sleepScore = sleepMinutes > 0 ? Math.round(durationScore * 0.6 + sleepEfficiency * 0.4) : 0;
    const hrvChange = ((currentHrv - hrvBaseline) / hrvBaseline) * 100;
    const rhrChange = ((currentRhr - rhrBaseline) / rhrBaseline) * 100;
    const hrvContribution = Math.max(0, Math.min(30, 15 + hrvChange * 0.5));
    const rhrContribution = Math.max(0, Math.min(30, 15 - rhrChange * 0.5));
    const sleepContribution = (sleepScore / 100) * 40;
    const recoveryScore = Math.round(hrvContribution + rhrContribution + sleepContribution);

    // Update in DB
    const existing = await ctx.db
      .query("dailyScores")
      .withIndex("by_user_date", (q) => q.eq("userId", userId).eq("date", date))
      .first();

    const strainLabel = (strainScore >= 85 ? "overreaching" : strainScore >= 70 ? "high" : strainScore >= 50 ? "moderate" : strainScore >= 30 ? "low" : "restorative") as "overreaching" | "high" | "moderate" | "low" | "restorative";
    const sleepLabel = (sleepScore >= 85 ? "excellent" : sleepScore >= 70 ? "good" : sleepScore >= 50 ? "fair" : "poor") as "excellent" | "good" | "fair" | "poor";
    const recoveryLabel = (recoveryScore >= 85 ? "peak" : recoveryScore >= 70 ? "good" : recoveryScore >= 50 ? "moderate" : recoveryScore >= 30 ? "low" : "recovery") as "peak" | "good" | "moderate" | "low" | "recovery";
    const trainingRecommendation = (recoveryScore >= 80 && strainScore < 50 ? "push_hard" : recoveryScore >= 60 ? "normal" : recoveryScore >= 40 ? "reduce_intensity" : recoveryScore >= 20 ? "active_recovery" : "rest") as "push_hard" | "normal" | "reduce_intensity" | "active_recovery" | "rest";

    const data = {
      userId,
      date,
      strainScore,
      strainLabel,
      strainComponents: {
        activityCalories: totalCalories,
        workoutMinutes: workoutLogs.reduce((sum, w) => sum + w.durationMinutes, 0),
        weightedMinutes: totalWeightedMinutes,
        durationStrain,
        calorieStrain,
      },
      sleepScore,
      sleepLabel,
      recoveryScore,
      recoveryLabel,
      trainingRecommendation,
      calculatedAt: Date.now(),
    };

    if (existing) {
      await ctx.db.patch(existing._id, { ...data, updatedAt: Date.now() });
    } else {
      await ctx.db.insert("dailyScores", { ...data, createdAt: Date.now() } as any);
    }

    return {
      strainScore,
      totalWeightedMinutes,
      durationStrain,
      calorieStrain,
      workouts: workoutLogs.map(w => ({ type: w.type, minutes: w.durationMinutes })),
    };
  },
});

/**
 * List all pending agent events (for debugging)
 */
export const debugAgentEvents = query({
  args: { userId: v.optional(v.id("profiles")) },
  handler: async (ctx, args) => {
    if (args.userId) {
      const events = await ctx.db
        .query("agentEvents")
        .withIndex("by_user_status", (q) => q.eq("userId", args.userId!))
        .collect();
      return events.map(e => ({
        _id: e._id,
        type: e.type,
        status: e.status,
        createdAt: new Date(e.createdAt).toISOString(),
        processedAt: e.processedAt ? new Date(e.processedAt).toISOString() : null,
        error: e.error,
      }));
    }
    // Get all pending events
    const events = await ctx.db
      .query("agentEvents")
      .withIndex("by_status_scheduled", (q) => q.eq("status", "pending"))
      .collect();
    return events.map(e => ({
      _id: e._id,
      userId: e.userId,
      type: e.type,
      status: e.status,
      createdAt: new Date(e.createdAt).toISOString(),
    }));
  },
});

/**
 * Clear all pending events for a user (for cleanup)
 */
export const clearPendingEvents = mutation({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    const events = await ctx.db
      .query("agentEvents")
      .withIndex("by_user_status", (q) =>
        q.eq("userId", args.userId).eq("status", "pending")
      )
      .collect();

    let cleared = 0;
    for (const event of events) {
      await ctx.db.patch(event._id, {
        status: "skipped",
        processedAt: Date.now(),
        error: "Manually cleared via debug tool",
      });
      cleared++;
    }

    return { cleared };
  },
});

/**
 * Clear ALL pending events across all users (nuclear option)
 */
export const clearAllPendingEvents = mutation({
  args: {},
  handler: async (ctx) => {
    const events = await ctx.db
      .query("agentEvents")
      .withIndex("by_status_scheduled", (q) => q.eq("status", "pending"))
      .collect();

    let cleared = 0;
    for (const event of events) {
      await ctx.db.patch(event._id, {
        status: "skipped",
        processedAt: Date.now(),
        error: "Bulk cleared via debug tool",
      });
      cleared++;
    }

    return { cleared };
  },
});

export const debugSleepLogs = query({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    const logs = await ctx.db
      .query("sleepLogs")
      .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
      .collect();
    return logs.map(log => ({
      _id: log._id,
      date: log.date,
      durationMinutes: log.durationMinutes,
      startTime: new Date(log.startTime).toISOString(),
      endTime: new Date(log.endTime).toISOString(),
      stages: log.stages,
      hrvOvernight: log.hrvOvernight,
    }));
  },
});

/**
 * Remove duplicate sleep logs, keeping only the one with the most data
 * Detects both exact duplicates (same date+startTime) AND overlapping time ranges
 */
export const deduplicateSleepLogs = mutation({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    const logs = await ctx.db
      .query("sleepLogs")
      .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
      .collect();

    // Sort by date, then by duration (longest first - we prefer more complete records)
    logs.sort((a, b) => {
      if (a.date !== b.date) return a.date.localeCompare(b.date);
      // For same date, prefer: has stages > has HRV > longer duration
      const aScore = (a.stages ? 100 : 0) + (a.hrvOvernight ? 50 : 0) + a.durationMinutes;
      const bScore = (b.stages ? 100 : 0) + (b.hrvOvernight ? 50 : 0) + b.durationMinutes;
      return bScore - aScore;
    });

    const keptLogs: typeof logs = [];
    const toDelete: typeof logs[0]["_id"][] = [];

    for (const log of logs) {
      // Check if this log overlaps significantly with any kept log
      let shouldKeep = true;

      for (const kept of keptLogs) {
        // Only compare logs on the same date
        if (kept.date !== log.date) continue;

        // Calculate overlap
        const overlapStart = Math.max(log.startTime, kept.startTime);
        const overlapEnd = Math.min(log.endTime, kept.endTime);

        if (overlapStart < overlapEnd) {
          const overlapDuration = overlapEnd - overlapStart;
          const logDuration = log.endTime - log.startTime;

          // If >50% of this log overlaps with a kept log, it's a duplicate
          if (overlapDuration / logDuration > 0.5) {
            shouldKeep = false;
            toDelete.push(log._id);
            break;
          }
        }
      }

      if (shouldKeep) {
        keptLogs.push(log);
      }
    }

    // Delete duplicates
    for (const id of toDelete) {
      await ctx.db.delete(id);
    }

    return {
      message: `Deleted ${toDelete.length} duplicate/overlapping sleep logs`,
      keptCount: keptLogs.length,
      deletedCount: toDelete.length,
    };
  },
});

/**
 * Remove duplicate workout logs, keeping only the one with the most data
 */
export const deduplicateWorkoutLogs = mutation({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    const logs = await ctx.db
      .query("workoutLogs")
      .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
      .collect();

    // Group by date + startTime
    const groups = new Map<string, typeof logs>();
    for (const log of logs) {
      const key = `${log.date}:${log.startTime}`;
      const existing = groups.get(key) || [];
      existing.push(log);
      groups.set(key, existing);
    }

    let deletedCount = 0;
    const keptIds: string[] = [];

    for (const [key, groupLogs] of groups) {
      if (groupLogs.length <= 1) {
        if (groupLogs.length === 1) keptIds.push(groupLogs[0]._id);
        continue;
      }

      // Sort by data completeness: prefer ones with cardio data, exercises, then by durationMinutes
      groupLogs.sort((a, b) => {
        const aScore = (a.cardio ? 10 : 0) + (a.exercises ? 10 : 0) + (a.name ? 5 : 0) + a.durationMinutes;
        const bScore = (b.cardio ? 10 : 0) + (b.exercises ? 10 : 0) + (b.name ? 5 : 0) + b.durationMinutes;
        return bScore - aScore;
      });

      // Keep the first (best), delete the rest
      keptIds.push(groupLogs[0]._id);
      for (let i = 1; i < groupLogs.length; i++) {
        await ctx.db.delete(groupLogs[i]._id);
        deletedCount++;
      }
    }

    return {
      message: `Deleted ${deletedCount} duplicate workout logs`,
      keptCount: keptIds.length,
      deletedCount,
    };
  },
});

/**
 * Delete a specific sleep log by ID (for cleanup)
 */
export const deleteSleepLog = mutation({
  args: { sleepLogId: v.id("sleepLogs") },
  handler: async (ctx, args) => {
    const log = await ctx.db.get(args.sleepLogId);
    if (!log) {
      return { success: false, message: "Sleep log not found" };
    }
    await ctx.db.delete(args.sleepLogId);
    return {
      success: true,
      message: `Deleted sleep log for ${log.date} (${log.durationMinutes} min)`,
    };
  },
});

/**
 * Update a sleep log's timing (for fixing incorrect records)
 */
export const updateSleepLog = mutation({
  args: {
    sleepLogId: v.id("sleepLogs"),
    startTime: v.optional(v.number()),
    durationMinutes: v.optional(v.number()),
  },
  handler: async (ctx, args) => {
    const log = await ctx.db.get(args.sleepLogId);
    if (!log) {
      return { success: false, message: "Sleep log not found" };
    }
    const updates: Record<string, number> = {};
    if (args.startTime !== undefined) updates.startTime = args.startTime;
    if (args.durationMinutes !== undefined) updates.durationMinutes = args.durationMinutes;

    await ctx.db.patch(args.sleepLogId, updates);
    return {
      success: true,
      message: `Updated sleep log: ${JSON.stringify(updates)}`,
    };
  },
});

/**
 * Reset all health data for a user (for re-sync after iOS app fix)
 * This deletes sleep logs, workout logs, health snapshots, and daily scores.
 * After running this, rebuild the iOS app and re-onboard to sync fresh data.
 */
export const resetHealthData = mutation({
  args: {
    userId: v.id("profiles"),
    includeSleep: v.optional(v.boolean()),
    includeWorkouts: v.optional(v.boolean()),
    includeSnapshots: v.optional(v.boolean()),
    includeScores: v.optional(v.boolean()),
  },
  handler: async (ctx, args) => {
    const deleteSleep = args.includeSleep ?? true;
    const deleteWorkouts = args.includeWorkouts ?? false;
    const deleteSnapshots = args.includeSnapshots ?? false;
    const deleteScores = args.includeScores ?? true;

    const results = {
      sleepLogs: 0,
      workoutLogs: 0,
      healthSnapshots: 0,
      dailyScores: 0,
    };

    // Delete sleep logs
    if (deleteSleep) {
      const sleepLogs = await ctx.db
        .query("sleepLogs")
        .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
        .collect();
      for (const log of sleepLogs) {
        await ctx.db.delete(log._id);
        results.sleepLogs++;
      }
    }

    // Delete workout logs
    if (deleteWorkouts) {
      const workoutLogs = await ctx.db
        .query("workoutLogs")
        .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
        .collect();
      for (const log of workoutLogs) {
        await ctx.db.delete(log._id);
        results.workoutLogs++;
      }
    }

    // Delete health snapshots
    if (deleteSnapshots) {
      const snapshots = await ctx.db
        .query("healthSnapshots")
        .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
        .collect();
      for (const snapshot of snapshots) {
        await ctx.db.delete(snapshot._id);
        results.healthSnapshots++;
      }
    }

    // Delete daily scores
    if (deleteScores) {
      const scores = await ctx.db
        .query("dailyScores")
        .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
        .collect();
      for (const score of scores) {
        await ctx.db.delete(score._id);
        results.dailyScores++;
      }
    }

    return {
      success: true,
      message: `Reset complete. Deleted: ${results.sleepLogs} sleep logs, ${results.workoutLogs} workouts, ${results.healthSnapshots} snapshots, ${results.dailyScores} scores`,
      results,
    };
  },
});
