import { query } from "../_generated/server";
import { v } from "convex/values";

/**
 * Metrics & Tools
 *
 * Query functions for user health data.
 * Used by the iOS app dashboard and Clawdbot coaching skills.
 */

// =============================================================================
// OVERNIGHT SUMMARY - Used for morning briefings
// =============================================================================

/**
 * Get overnight summary for a user
 *
 * Returns standardized interface:
 * - sleepHours: number | null
 * - sleepQuality: "excellent" | "good" | "fair" | "poor" | null
 * - hrvMs: number | null
 * - hrvDeltaPct: number | null (vs 7-day baseline)
 * - rhrBpm: number | null
 * - rhrStatus: "normal" | "elevated" | "low" | null
 * - dataCompleteness: "full" | "partial" | "sparse"
 */
export const getOvernightSummary = query({
  args: {
    userId: v.id("profiles"),
    date: v.optional(v.string()), // ISO date, defaults to today
  },
  handler: async (ctx, args) => {
    const date = args.date || new Date().toISOString().split("T")[0];

    // Fetch sleep data for this date
    // Sleep spanning midnight is split into segments, so we need to:
    // 1. Get segments dated today (after-midnight portions)
    // 2. Get segments from yesterday that are part of the same night (before-midnight portions)
    // 3. EXCLUDE today's segments that are the start of TOMORROW's sleep
    const yesterday = new Date(date);
    yesterday.setDate(yesterday.getDate() - 1);
    const yesterdayStr = yesterday.toISOString().split("T")[0];

    const tomorrow = new Date(date);
    tomorrow.setDate(tomorrow.getDate() + 1);
    const tomorrowStr = tomorrow.toISOString().split("T")[0];

    const todaySleepLogs = await ctx.db
      .query("sleepLogs")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", date)
      )
      .collect();

    const yesterdaySleepLogs = await ctx.db
      .query("sleepLogs")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", yesterdayStr)
      )
      .collect();

    const tomorrowSleepLogs = await ctx.db
      .query("sleepLogs")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", tomorrowStr)
      )
      .collect();

    // Find yesterday's segments that connect to today's sleep (same night)
    const todayStartTimes = new Set(todaySleepLogs.map((s) => s.startTime));
    const connectedYesterdayLogs = yesterdaySleepLogs.filter((log) => {
      return todayStartTimes.has(log.endTime);
    });

    // Exclude today's segments that connect FORWARD to tomorrow (belong to tomorrow's night)
    const tomorrowStartTimes = new Set(tomorrowSleepLogs.map((s) => s.startTime));
    const todayLogsForThisMorning = todaySleepLogs.filter((log) => {
      return !tomorrowStartTimes.has(log.endTime);
    });

    // Combine all segments for THIS morning's sleep
    const allNightSegments = [...connectedYesterdayLogs, ...todayLogsForThisMorning];

    // Aggregate sleep data
    const sleepLog = allNightSegments.length > 0
      ? {
          durationMinutes: allNightSegments.reduce((sum, s) => sum + s.durationMinutes, 0),
          hrvOvernight: allNightSegments.find((s) => s.hrvOvernight)?.hrvOvernight ?? null,
          rhrOvernight: allNightSegments.find((s) => s.rhrOvernight)?.rhrOvernight ?? null,
          quality: allNightSegments.find((s) => s.quality)?.quality ?? null,
          stages: allNightSegments.reduce(
            (acc, s) => {
              if (s.stages) {
                acc.awake += s.stages.awake || 0;
                acc.light += s.stages.light || 0;
                acc.deep += s.stages.deep || 0;
                acc.rem += s.stages.rem || 0;
              }
              return acc;
            },
            { awake: 0, light: 0, deep: 0, rem: 0 }
          ),
        }
      : null;

    // Fetch health snapshot (may have RHR, HRV from morning)
    const healthSnapshot = await ctx.db
      .query("healthSnapshots")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", date)
      )
      .first();

    // Fetch daily scores if calculated
    const dailyScores = await ctx.db
      .query("dailyScores")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", date)
      )
      .first();

    // Fetch 7-day historical data for baselines
    const sevenDaysAgo = new Date(date);
    sevenDaysAgo.setDate(sevenDaysAgo.getDate() - 7);
    const startDateStr = sevenDaysAgo.toISOString().split("T")[0];

    const recentSleepLogs = await ctx.db
      .query("sleepLogs")
      .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
      .filter((q) =>
        q.and(
          q.gte(q.field("date"), startDateStr),
          q.lt(q.field("date"), date)
        )
      )
      .collect();

    const recentHealthSnapshots = await ctx.db
      .query("healthSnapshots")
      .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
      .filter((q) =>
        q.and(
          q.gte(q.field("date"), startDateStr),
          q.lt(q.field("date"), date)
        )
      )
      .collect();

    // Calculate 7-day HRV baseline
    const hrvValues = [
      ...recentSleepLogs.filter((s) => s.hrvOvernight).map((s) => s.hrvOvernight!),
      ...recentHealthSnapshots.filter((h) => h.hrvAverage).map((h) => h.hrvAverage!),
    ];
    const hrvBaseline =
      hrvValues.length > 0
        ? hrvValues.reduce((a, b) => a + b, 0) / hrvValues.length
        : null;

    // Calculate 7-day RHR baseline
    const rhrValues = [
      ...recentSleepLogs.filter((s) => s.rhrOvernight).map((s) => s.rhrOvernight!),
      ...recentHealthSnapshots
        .filter((h) => h.restingHeartRate)
        .map((h) => h.restingHeartRate!),
    ];
    const rhrBaseline =
      rhrValues.length > 0
        ? rhrValues.reduce((a, b) => a + b, 0) / rhrValues.length
        : null;

    // Current values
    const hrvMs = sleepLog?.hrvOvernight ?? healthSnapshot?.hrvAverage ?? null;
    const rhrBpm =
      sleepLog?.rhrOvernight ?? healthSnapshot?.restingHeartRate ?? null;

    // Use dailyScores for sleep hours if available (more accurate - already handles deduplication)
    // Fall back to raw sleepLog calculation only if dailyScores doesn't exist
    const sleepHours = dailyScores?.sleepComponents?.duration?.hours ??
      (sleepLog
        ? Math.round((sleepLog.durationMinutes / 60) * 10) / 10
        : null);

    // Calculate HRV delta percentage vs baseline
    let hrvDeltaPct: number | null = null;
    if (hrvMs !== null && hrvBaseline !== null && hrvBaseline > 0) {
      hrvDeltaPct = Math.round(((hrvMs - hrvBaseline) / hrvBaseline) * 100);
    }

    // Calculate RHR status (elevated if >10% above baseline, low if >10% below)
    let rhrStatus: "normal" | "elevated" | "low" | null = null;
    if (rhrBpm !== null && rhrBaseline !== null && rhrBaseline > 0) {
      const rhrDelta = ((rhrBpm - rhrBaseline) / rhrBaseline) * 100;
      if (rhrDelta > 10) {
        rhrStatus = "elevated";
      } else if (rhrDelta < -10) {
        rhrStatus = "low";
      } else {
        rhrStatus = "normal";
      }
    }

    // Calculate sleep quality
    let sleepQuality: "excellent" | "good" | "fair" | "poor" | null = null;
    if (dailyScores?.sleepScore !== undefined) {
      const score = dailyScores.sleepScore;
      if (score >= 85) sleepQuality = "excellent";
      else if (score >= 70) sleepQuality = "good";
      else if (score >= 50) sleepQuality = "fair";
      else sleepQuality = "poor";
    } else if (sleepLog?.quality?.score !== undefined) {
      const score = sleepLog.quality.score;
      if (score >= 85) sleepQuality = "excellent";
      else if (score >= 70) sleepQuality = "good";
      else if (score >= 50) sleepQuality = "fair";
      else sleepQuality = "poor";
    }

    // Calculate data completeness
    // full: sleep + HRV + RHR all present
    // partial: some but not all metrics
    // sparse: minimal or no data
    let dataCompleteness: "full" | "partial" | "sparse";
    const hasFields = [sleepHours !== null, hrvMs !== null, rhrBpm !== null];
    const fieldCount = hasFields.filter(Boolean).length;

    if (fieldCount === 3) {
      dataCompleteness = "full";
    } else if (fieldCount >= 1) {
      dataCompleteness = "partial";
    } else {
      dataCompleteness = "sparse";
    }

    return {
      date,
      sleepHours,
      sleepQuality,
      hrvMs,
      hrvDeltaPct,
      hrvBaseline: hrvBaseline ? Math.round(hrvBaseline) : null,
      rhrBpm,
      rhrStatus,
      rhrBaseline: rhrBaseline ? Math.round(rhrBaseline) : null,
      dataCompleteness,

      // Additional context for agent
      recoveryScore: dailyScores?.recoveryScore ?? null,
      trainingRecommendation: dailyScores?.trainingRecommendation ?? null,
    };
  },
});

// =============================================================================
// RECENT ACTIVITY - What has the user done recently?
// =============================================================================

export const getRecentActivity = query({
  args: {
    userId: v.id("profiles"),
    days: v.optional(v.number()), // Default 7 days
  },
  handler: async (ctx, args) => {
    const days = args.days || 7;
    const startDate = new Date();
    startDate.setDate(startDate.getDate() - days);
    const startDateStr = startDate.toISOString().split("T")[0];

    // Fetch recent workouts
    const workouts = await ctx.db
      .query("workoutLogs")
      .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
      .filter((q) => q.gte(q.field("date"), startDateStr))
      .collect();

    // Fetch recent sleep
    const sleepLogs = await ctx.db
      .query("sleepLogs")
      .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
      .filter((q) => q.gte(q.field("date"), startDateStr))
      .collect();

    // Calculate summary stats
    const workoutCount = workouts.length;
    const totalWorkoutMinutes = workouts.reduce(
      (sum, w) => sum + w.durationMinutes,
      0
    );
    const avgSleepMinutes =
      sleepLogs.length > 0
        ? sleepLogs.reduce((sum, s) => sum + s.durationMinutes, 0) /
          sleepLogs.length
        : null;

    // Group workouts by type
    const workoutsByType = workouts.reduce((acc, w) => {
      acc[w.type] = (acc[w.type] || 0) + 1;
      return acc;
    }, {} as Record<string, number>);

    // Sort workouts by date descending (most recent first)
    const sortedWorkouts = [...workouts].sort((a, b) => {
      // First by date descending
      if (a.date !== b.date) return b.date.localeCompare(a.date);
      // Then by startTime descending
      return b.startTime - a.startTime;
    });

    // Intensity multipliers (same as strain calculation)
    const intensityMultipliers: Record<string, number> = {
      hiit: 2.0,
      cardio: 1.5,
      strength: 1.2,
      sport: 1.4,
      flexibility: 0.5,
      other: 1.0,
    };

    return {
      period: { days, startDate: startDateStr },
      workouts: {
        count: workoutCount,
        totalMinutes: totalWorkoutMinutes,
        byType: workoutsByType,
        list: sortedWorkouts.map((w) => {
          const multiplier = intensityMultipliers[w.type] ?? 1.0;
          const weightedMinutes = w.durationMinutes * multiplier;
          const strainContribution = Math.round(Math.min(100, Math.log(1 + weightedMinutes) * 8.5));
          return {
            date: w.date,
            type: w.type,
            name: w.name,
            durationMinutes: w.durationMinutes,
            strainContribution,
          };
        }),
      },
      sleep: {
        logsCount: sleepLogs.length,
        avgDurationMinutes: avgSleepMinutes
          ? Math.round(avgSleepMinutes)
          : null,
        avgDurationHours: avgSleepMinutes
          ? Math.round((avgSleepMinutes / 60) * 10) / 10
          : null,
      },
    };
  },
});

// =============================================================================
// TODAY'S STATUS - Quick overview for dashboard
// =============================================================================

export const getTodayStatus = query({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    const today = new Date().toISOString().split("T")[0];

    // Get daily scores (the three rings)
    const dailyScores = await ctx.db
      .query("dailyScores")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", today)
      )
      .first();

    // Get today's workout if any
    const todayWorkout = await ctx.db
      .query("workoutLogs")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", today)
      )
      .first();

    // Get ghost plan (recommendation)
    const ghostPlan = await ctx.db
      .query("ghostPlans")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", today)
      )
      .first();

    return {
      date: today,

      // Three rings
      rings: dailyScores
        ? {
            recovery: {
              score: dailyScores.recoveryScore,
              label: dailyScores.recoveryLabel,
            },
            sleep: {
              score: dailyScores.sleepScore,
              label: dailyScores.sleepLabel,
            },
            strain: {
              score: dailyScores.strainScore,
              label: dailyScores.strainLabel,
            },
          }
        : null,

      // Training recommendation
      recommendation: dailyScores?.trainingRecommendation || "normal",

      // Today's workout status
      workout: todayWorkout
        ? {
            completed: true,
            type: todayWorkout.type,
            name: todayWorkout.name,
            durationMinutes: todayWorkout.durationMinutes,
          }
        : {
            completed: false,
            suggestion: ghostPlan?.reasoning,
          },

      // Ghost plan
      ghostPlan: ghostPlan
        ? {
            source: ghostPlan.source,
            reasoning: ghostPlan.reasoning,
            workout: ghostPlan.workout,
          }
        : null,
    };
  },
});

// =============================================================================
// PROGRESS OVER TIME - For progress tracking
// =============================================================================

export const getProgressMetrics = query({
  args: {
    userId: v.id("profiles"),
    weeks: v.optional(v.number()), // Default 4 weeks
  },
  handler: async (ctx, args) => {
    const weeks = args.weeks || 4;
    const startDate = new Date();
    startDate.setDate(startDate.getDate() - weeks * 7);
    const startDateStr = startDate.toISOString().split("T")[0];

    // Fetch progress snapshots
    const snapshots = await ctx.db
      .query("progressSnapshots")
      .withIndex("by_user_date", (q) => q.eq("userId", args.userId))
      .filter((q) => q.gte(q.field("date"), startDateStr))
      .collect();

    // Fetch personal records achieved in this period
    const startTimestamp = startDate.getTime();
    const prs = await ctx.db
      .query("personalRecords")
      .withIndex("by_user_recent", (q) => q.eq("userId", args.userId))
      .filter((q) => q.gte(q.field("achievedAt"), startTimestamp))
      .collect();

    // Calculate trends
    const weeklySnapshots = snapshots.filter((s) => s.period === "weekly");

    return {
      period: { weeks, startDate: startDateStr },
      snapshots: weeklySnapshots.map((s) => ({
        date: s.date,
        weight: s.metrics.weight,
        bodyFatPct: s.metrics.bodyFatPct,
        workoutsCompleted: s.metrics.workoutsCompleted,
        avgSleepHours: s.metrics.avgSleepHours,
        avgProtein: s.metrics.avgProtein,
      })),
      personalRecords: prs.map((pr) => ({
        exercise: pr.exercise,
        recordType: pr.recordType,
        value: pr.value,
        unit: pr.unit,
        improvement: pr.improvement,
        achievedAt: pr.achievedAt,
      })),
      trends: calculateTrends(weeklySnapshots),
    };
  },
});

// =============================================================================
// READINESS SCORE - Direct query for MCP tool
// =============================================================================

export const getReadinessScore = query({
  args: {
    userId: v.id("profiles"),
    date: v.optional(v.string()),
  },
  handler: async (ctx, args) => {
    const date = args.date || new Date().toISOString().split("T")[0];

    // Fetch daily scores
    const dailyScores = await ctx.db
      .query("dailyScores")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", date)
      )
      .first();

    // Fetch sleep log as fallback
    const sleepLog = await ctx.db
      .query("sleepLogs")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", date)
      )
      .first();

    // Fetch health snapshot as fallback
    const healthSnapshot = await ctx.db
      .query("healthSnapshots")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", date)
      )
      .first();

    // Calculate readiness
    const readiness = calculateReadiness(sleepLog, healthSnapshot, dailyScores);

    return {
      date,
      score: dailyScores?.recoveryScore ?? null,
      level: readiness.level,
      suggestion: readiness.suggestion,
      hasData: !!dailyScores || !!sleepLog,
      components: dailyScores?.recoveryComponents ?? null,
    };
  },
});

// =============================================================================
// WORKOUT DETAILS - Full workout info including HR zones for agent
// =============================================================================

export const getWorkoutDetails = query({
  args: {
    userId: v.id("profiles"),
    workoutLogId: v.id("workoutLogs"),
  },
  handler: async (ctx, args) => {
    const workout = await ctx.db.get(args.workoutLogId);
    if (!workout || workout.userId !== args.userId) {
      return null;
    }

    // Format zones for readability (convert seconds to minutes)
    const zones = workout.cardio?.heartRateZones;
    const formattedZones = zones
      ? {
          zone1: {
            label: "Recovery",
            minutes: Math.round((zones.zone1Seconds || 0) / 60),
          },
          zone2: {
            label: "Aerobic",
            minutes: Math.round((zones.zone2Seconds || 0) / 60),
          },
          zone3: {
            label: "Tempo",
            minutes: Math.round((zones.zone3Seconds || 0) / 60),
          },
          zone4: {
            label: "Threshold",
            minutes: Math.round((zones.zone4Seconds || 0) / 60),
          },
          zone5: {
            label: "VO2max",
            minutes: Math.round((zones.zone5Seconds || 0) / 60),
          },
        }
      : null;

    return {
      id: workout._id,
      date: workout.date,
      type: workout.type,
      name: workout.name,
      durationMinutes: workout.durationMinutes,
      cardio: workout.cardio
        ? {
            distanceMeters: workout.cardio.distance,
            avgHeartRate: workout.cardio.avgHeartRate,
            maxHeartRate: workout.cardio.maxHeartRate,
            calories: workout.cardio.calories,
            avgPaceSecondsPerKm: workout.cardio.avgPace,
            heartRateZones: formattedZones,
          }
        : null,
      source: workout.source,
    };
  },
});

// =============================================================================
// HELPERS
// =============================================================================

function describeSleepQuality(
  sleepLog: { durationMinutes: number; quality?: { score?: number } | null } | null
): string {
  if (!sleepLog) return "No sleep data";

  const hours = sleepLog.durationMinutes / 60;
  const score = sleepLog.quality?.score;

  if (hours < 5) return "Very short sleep";
  if (hours < 6) return "Short sleep";
  if (hours < 7) return "Below target";
  if (hours < 8) return "Good duration";
  if (hours < 9) return "Excellent duration";
  return "Long sleep";
}

function calculateReadiness(
  sleepLog: { durationMinutes: number; hrvOvernight?: number | null } | null,
  healthSnapshot: { hrvAverage?: number | null; recoveryScore?: number | null } | null,
  dailyScores: { recoveryScore?: number; recoveryLabel?: string } | null
): { level: string; suggestion: string } {
  // If we have daily scores, use them
  if (dailyScores?.recoveryScore !== undefined) {
    const score = dailyScores.recoveryScore;
    if (score >= 85) return { level: "peak", suggestion: "Great day to push hard!" };
    if (score >= 70) return { level: "good", suggestion: "Ready for a solid workout" };
    if (score >= 50) return { level: "moderate", suggestion: "Consider moderate intensity" };
    if (score >= 30) return { level: "low", suggestion: "Focus on active recovery" };
    return { level: "recovery", suggestion: "Rest day recommended" };
  }

  // Fallback to simple sleep-based estimate
  if (!sleepLog) {
    return { level: "unknown", suggestion: "Sync your wearable for insights" };
  }

  const hours = sleepLog.durationMinutes / 60;
  if (hours >= 7) {
    return { level: "good", suggestion: "Good sleep, ready to train" };
  } else if (hours >= 5) {
    return { level: "moderate", suggestion: "Consider lighter training today" };
  }
  return { level: "low", suggestion: "Prioritize rest and recovery" };
}

function calculateTrends(
  snapshots: Array<{ metrics: { weight?: number; workoutsCompleted?: number } }>
): { weight: string; consistency: string } {
  if (snapshots.length < 2) {
    return { weight: "not_enough_data", consistency: "not_enough_data" };
  }

  // Sort by date
  const sorted = [...snapshots].sort((a, b) => 0); // Assume already sorted

  const firstWeight = sorted[0].metrics.weight;
  const lastWeight = sorted[sorted.length - 1].metrics.weight;

  let weightTrend = "stable";
  if (firstWeight && lastWeight) {
    const change = lastWeight - firstWeight;
    if (change < -0.5) weightTrend = "decreasing";
    else if (change > 0.5) weightTrend = "increasing";
  }

  // Consistency trend
  const avgWorkouts =
    sorted.reduce((sum, s) => sum + (s.metrics.workoutsCompleted || 0), 0) /
    sorted.length;
  let consistencyTrend = "good";
  if (avgWorkouts < 2) consistencyTrend = "low";
  else if (avgWorkouts >= 4) consistencyTrend = "excellent";

  return { weight: weightTrend, consistency: consistencyTrend };
}
