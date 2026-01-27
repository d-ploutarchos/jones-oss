import {
  internalAction,
  internalMutation,
  internalQuery,
  query,
  mutation,
} from "../_generated/server";
import { v } from "convex/values";
import { internal } from "../_generated/api";
import { Id } from "../_generated/dataModel";

/**
 * Magic Moment Analysis
 *
 * Generates personalized onboarding insights from health data using Claude Haiku.
 * This module handles:
 * - Fetching and aggregating health data from the past 28 days
 * - Calling Claude API to generate personalized insights
 * - Falling back to rule-based insights if Claude fails
 * - Status-driven state machine for iOS polling
 *
 * AUTH NOTE: Public endpoints take userId without auth checks, matching the
 * pattern used throughout this codebase (first-party iOS app only).
 * For production with third-party clients, add tokenIdentifier verification.
 */

// =============================================================================
// TYPES
// =============================================================================

interface Metrics {
  dataWindowDays: number;
  workoutCount: number;
  avgWorkoutsPerWeek: number;
  dominantWorkoutType?: string;
  avgSleepMinutes?: number;  // Optional - may have no sleep data
  avgWeekdaySleepMinutes?: number;
  avgWeekendSleepMinutes?: number;
  avgRecoveryScore?: number;
  avgStrainScore?: number;
  avgHRV?: number;
}

interface ProfileContext {
  firstName?: string;
  primaryGoal?: string;
  trainingFrequency?: string;
}

interface InsightCard {
  headline: string;
  subtext: string;
}

interface Insights {
  training: InsightCard;
  recovery: InsightCard;
  sleep: InsightCard;
  wow?: { headline: string; followup: string };
  generatedBy: "claude" | "fallback";
}

// =============================================================================
// INTERNAL QUERIES
// =============================================================================

/**
 * Fetch health data for analysis
 * Returns aggregated data + profile context (NO raw samples for privacy)
 */
export const getHealthDataForAnalysis = internalQuery({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    const now = new Date();
    const daysAgo28 = new Date(now);
    daysAgo28.setDate(daysAgo28.getDate() - 28);
    const startDateStr = daysAgo28.toISOString().split("T")[0];

    // Fetch sleep logs - use index range query for efficiency
    const sleepLogs = await ctx.db
      .query("sleepLogs")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).gte("date", startDateStr)
      )
      .collect();

    // Fetch workout logs
    const workoutLogs = await ctx.db
      .query("workoutLogs")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).gte("date", startDateStr)
      )
      .collect();

    // Fetch daily scores
    const dailyScores = await ctx.db
      .query("dailyScores")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).gte("date", startDateStr)
      )
      .collect();

    // Fetch health snapshots
    const healthSnapshots = await ctx.db
      .query("healthSnapshots")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).gte("date", startDateStr)
      )
      .collect();

    // Fetch profile for context
    const profile = await ctx.db.get(args.userId);

    return {
      sleepLogs,
      workoutLogs,
      dailyScores,
      healthSnapshots,
      profile: profile
        ? {
            firstName:
              profile.onboardingProgress?.firstName ?? profile.name ?? undefined,
            primaryGoal: profile.primaryGoal ?? undefined,
            trainingFrequency: profile.trainingFrequency ?? undefined,
          }
        : null,
    };
  },
});

// =============================================================================
// INTERNAL MUTATIONS
// =============================================================================

/**
 * Save analysis results to profile
 */
export const saveMagicMomentAnalysis = internalMutation({
  args: {
    userId: v.id("profiles"),
    analysis: v.object({
      status: v.union(
        v.literal("pending"),
        v.literal("ready"),
        v.literal("insufficient"),
        v.literal("failed")
      ),
      metrics: v.optional(
        v.object({
          dataWindowDays: v.number(),
          workoutCount: v.number(),
          avgWorkoutsPerWeek: v.number(),
          dominantWorkoutType: v.optional(v.string()),
          avgSleepMinutes: v.optional(v.number()),  // Optional - may have no sleep data
          avgWeekdaySleepMinutes: v.optional(v.number()),
          avgWeekendSleepMinutes: v.optional(v.number()),
          avgRecoveryScore: v.optional(v.number()),
          avgStrainScore: v.optional(v.number()),
          avgHRV: v.optional(v.number()),
        })
      ),
      insights: v.optional(
        v.object({
          training: v.object({ headline: v.string(), subtext: v.string() }),
          recovery: v.object({ headline: v.string(), subtext: v.string() }),
          sleep: v.object({ headline: v.string(), subtext: v.string() }),
          wow: v.optional(
            v.object({ headline: v.string(), followup: v.string() })
          ),
          generatedBy: v.union(v.literal("claude"), v.literal("fallback")),
        })
      ),
      generatedAt: v.optional(v.number()),
      model: v.optional(v.string()),
      claudeRequestMs: v.optional(v.number()),
    }),
  },
  handler: async (ctx, args) => {
    await ctx.db.patch(args.userId, {
      magicMomentAnalysis: args.analysis,
      updatedAt: Date.now(),
    });
  },
});

// =============================================================================
// MAIN ACTION - Generate Magic Moment Analysis
// =============================================================================

export const generateMagicMomentAnalysis = internalAction({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    console.log(`[MagicMoment] Starting analysis for userId: ${args.userId}`);

    // 1. Fetch health data via internal query
    const data = await ctx.runQuery(
      internal.src.magicMoment.getHealthDataForAnalysis,
      { userId: args.userId }
    );

    // 2. Compute metrics from aggregated data
    const metrics = computeMetrics(data);
    console.log(
      `[MagicMoment] Computed metrics: ${metrics.dataWindowDays} days, ${metrics.workoutCount} workouts`
    );

    // 3. Check data threshold
    if (metrics.dataWindowDays < 7) {
      console.log(
        `[MagicMoment] Insufficient data: ${metrics.dataWindowDays} days`
      );
      await ctx.runMutation(internal.src.magicMoment.saveMagicMomentAnalysis, {
        userId: args.userId,
        analysis: {
          status: "insufficient",
          metrics,
          generatedAt: Date.now(),
        },
      });
      return { status: "insufficient", dataWindowDays: metrics.dataWindowDays };
    }

    // 4. Try Claude API (only send aggregated metrics, not raw data)
    const apiKey = process.env.ANTHROPIC_API_KEY;
    if (!apiKey) {
      console.log(`[MagicMoment] No ANTHROPIC_API_KEY, using fallback`);
      const fallbackInsights = generateFallbackInsights(metrics);
      await ctx.runMutation(internal.src.magicMoment.saveMagicMomentAnalysis, {
        userId: args.userId,
        analysis: {
          status: "failed",
          metrics,
          insights: fallbackInsights,
          generatedAt: Date.now(),
        },
      });
      return { status: "failed", reason: "no_api_key" };
    }

    const start = Date.now();
    try {
      const claudeInsights = await callClaudeHaiku(
        apiKey,
        metrics,
        data.profile
      );
      const elapsed = Date.now() - start;

      // Log only: timing, status, userId - NOT request/response bodies
      console.log(
        `[MagicMoment] Generated for ${args.userId} in ${elapsed}ms`
      );

      // Server adds generatedBy (don't rely on Claude to include it)
      const insights: Insights = { ...claudeInsights, generatedBy: "claude" };

      await ctx.runMutation(internal.src.magicMoment.saveMagicMomentAnalysis, {
        userId: args.userId,
        analysis: {
          status: "ready",
          metrics,
          insights,
          generatedAt: Date.now(),
          model: "claude-3-haiku-20240307",
          claudeRequestMs: elapsed,
        },
      });
      return { status: "ready", claudeRequestMs: elapsed };
    } catch (error) {
      console.error(`[MagicMoment] Claude API error:`, error);

      // Fallback to rule-based insights
      const fallbackInsights = generateFallbackInsights(metrics);
      await ctx.runMutation(internal.src.magicMoment.saveMagicMomentAnalysis, {
        userId: args.userId,
        analysis: {
          status: "failed",
          metrics,
          insights: fallbackInsights,
          generatedAt: Date.now(),
        },
      });
      return { status: "failed", error: String(error) };
    }
  },
});

// =============================================================================
// PUBLIC QUERY - Get Analysis for iOS
// =============================================================================

export const getMagicMomentAnalysis = query({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    const profile = await ctx.db.get(args.userId);
    return profile?.magicMomentAnalysis ?? null;
  },
});

// =============================================================================
// PUBLIC MUTATION - Trigger Analysis
// =============================================================================

export const triggerMagicMomentAnalysis = mutation({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    const profile = await ctx.db.get(args.userId);
    const existing = profile?.magicMomentAnalysis;

    // Guard: Don't retrigger if already complete or recently triggered
    if (existing) {
      // If status is ready or insufficient, don't retrigger (final success states)
      // But allow retrigger for "failed" status (API error may be transient)
      if (existing.status === "ready" || existing.status === "insufficient") {
        return {
          triggered: false,
          reason: "already_complete",
          status: existing.status,
        };
      }

      // If pending or failed but triggered recently (<20s ago), don't duplicate
      const triggeredAt = existing.generatedAt ?? 0;
      const staleness = Date.now() - triggeredAt;
      if (staleness < 20_000) {
        return { triggered: false, reason: "recently_triggered", staleness };
      }
    }

    // Mark as pending with timestamp
    await ctx.db.patch(args.userId, {
      magicMomentAnalysis: { status: "pending" as const, generatedAt: Date.now() },
      updatedAt: Date.now(),
    });

    // Run after brief delay - backfill is complete, just allow writes to settle
    await ctx.scheduler.runAfter(
      1_000, // 1 second
      internal.src.magicMoment.generateMagicMomentAnalysis,
      { userId: args.userId }
    );

    return { triggered: true };
  },
});

// =============================================================================
// HELPER FUNCTIONS
// =============================================================================

/**
 * Compute aggregate metrics from health data
 */
function computeMetrics(data: {
  sleepLogs: Array<{ date: string; durationMinutes: number; hrvOvernight?: number }>;
  workoutLogs: Array<{ date: string; type: string }>;
  dailyScores: Array<{
    date: string;
    recoveryScore?: number;
    strainScore?: number;
  }>;
  healthSnapshots: Array<{ date: string; hrvAverage?: number }>;
}): Metrics {
  const { sleepLogs, workoutLogs, dailyScores, healthSnapshots } = data;

  // Calculate date window (unique days with any data)
  const allDates = new Set<string>();
  sleepLogs.forEach((s) => allDates.add(s.date));
  workoutLogs.forEach((w) => allDates.add(w.date));
  dailyScores.forEach((d) => allDates.add(d.date));
  healthSnapshots.forEach((h) => allDates.add(h.date));
  const dataWindowDays = allDates.size;

  // Workout metrics
  const workoutCount = workoutLogs.length;
  const weeksOfData = Math.max(1, dataWindowDays / 7);
  const avgWorkoutsPerWeek =
    Math.round((workoutCount / weeksOfData) * 10) / 10;

  // Dominant workout type
  const typeCounts: Record<string, number> = {};
  workoutLogs.forEach((w) => {
    typeCounts[w.type] = (typeCounts[w.type] || 0) + 1;
  });
  const dominantWorkoutType = Object.entries(typeCounts).sort(
    (a, b) => b[1] - a[1]
  )[0]?.[0];

  // Sleep metrics - return undefined if no sleep data (not 0)
  const sleepMinutes = sleepLogs.map((s) => s.durationMinutes);
  const avgSleepMinutes =
    sleepMinutes.length > 0
      ? Math.round(
          sleepMinutes.reduce((a, b) => a + b, 0) / sleepMinutes.length
        )
      : undefined;

  // Weekday vs weekend sleep
  // Parse date string directly to avoid timezone issues (YYYY-MM-DD format)
  const weekdayMinutes: number[] = [];
  const weekendMinutes: number[] = [];
  sleepLogs.forEach((s) => {
    // Parse date parts directly to avoid timezone shifts
    const [year, month, dayOfMonth] = s.date.split("-").map(Number);
    // Create date in UTC to get consistent day of week
    const utcDate = new Date(Date.UTC(year, month - 1, dayOfMonth));
    const dayOfWeek = utcDate.getUTCDay();
    if (dayOfWeek === 0 || dayOfWeek === 6) {
      weekendMinutes.push(s.durationMinutes);
    } else {
      weekdayMinutes.push(s.durationMinutes);
    }
  });
  const avgWeekdaySleepMinutes =
    weekdayMinutes.length > 0
      ? Math.round(
          weekdayMinutes.reduce((a, b) => a + b, 0) / weekdayMinutes.length
        )
      : undefined;
  const avgWeekendSleepMinutes =
    weekendMinutes.length > 0
      ? Math.round(
          weekendMinutes.reduce((a, b) => a + b, 0) / weekendMinutes.length
        )
      : undefined;

  // Recovery/Strain metrics from dailyScores
  const recoveryScores = dailyScores
    .filter((d) => d.recoveryScore !== undefined)
    .map((d) => d.recoveryScore!);
  const avgRecoveryScore =
    recoveryScores.length > 0
      ? Math.round(
          recoveryScores.reduce((a, b) => a + b, 0) / recoveryScores.length
        )
      : undefined;

  const strainScores = dailyScores
    .filter((d) => d.strainScore !== undefined)
    .map((d) => d.strainScore!);
  const avgStrainScore =
    strainScores.length > 0
      ? Math.round(
          strainScores.reduce((a, b) => a + b, 0) / strainScores.length
        )
      : undefined;

  // HRV metrics (combine from sleep logs and health snapshots)
  const hrvValues = [
    ...sleepLogs.filter((s) => s.hrvOvernight).map((s) => s.hrvOvernight!),
    ...healthSnapshots.filter((h) => h.hrvAverage).map((h) => h.hrvAverage!),
  ];
  const avgHRV =
    hrvValues.length > 0
      ? Math.round(hrvValues.reduce((a, b) => a + b, 0) / hrvValues.length)
      : undefined;

  return {
    dataWindowDays,
    workoutCount,
    avgWorkoutsPerWeek,
    dominantWorkoutType,
    avgSleepMinutes,
    avgWeekdaySleepMinutes,
    avgWeekendSleepMinutes,
    avgRecoveryScore,
    avgStrainScore,
    avgHRV,
  };
}

/**
 * Generate fallback insights when Claude API is unavailable
 */
function generateFallbackInsights(metrics: Metrics): Insights {
  const avgHours = metrics.avgSleepMinutes
    ? (metrics.avgSleepMinutes / 60).toFixed(1)
    : null;
  const weekdayH = metrics.avgWeekdaySleepMinutes
    ? (metrics.avgWeekdaySleepMinutes / 60).toFixed(1)
    : null;
  const weekendH = metrics.avgWeekendSleepMinutes
    ? (metrics.avgWeekendSleepMinutes / 60).toFixed(1)
    : null;

  // Determine sleep headline based on available data
  let sleepHeadline: string;
  let sleepSubtext: string;

  if (weekdayH && weekendH) {
    sleepHeadline = `Weeknights ${weekdayH}h · Weekends ${weekendH}h`;
    sleepSubtext =
      Math.abs(parseFloat(weekdayH) - parseFloat(weekendH)) > 0.5
        ? `You sleep more on weekends — I'll help you balance this`
        : `Based on ${metrics.dataWindowDays} days of data`;
  } else if (avgHours) {
    sleepHeadline = `Average sleep: ${avgHours}h`;
    sleepSubtext = `Based on ${metrics.dataWindowDays} days of data`;
  } else {
    // No sleep data at all
    sleepHeadline = `Sleep data building`;
    sleepSubtext = `Keep wearing your device overnight for sleep insights`;
  }

  return {
    training: {
      headline: `You trained ${metrics.avgWorkoutsPerWeek.toFixed(1)}× per week`,
      subtext: `${metrics.workoutCount} workouts logged${metrics.dominantWorkoutType ? ` · mostly ${metrics.dominantWorkoutType}` : ""}`,
    },
    recovery: {
      headline: metrics.avgRecoveryScore
        ? `Average recovery: ${metrics.avgRecoveryScore}%`
        : `Recovery data building`,
      subtext: metrics.avgRecoveryScore
        ? `Based on ${metrics.dataWindowDays} days of HRV and sleep data`
        : `Keep wearing your device for personalized insights`,
    },
    sleep: {
      headline: sleepHeadline,
      subtext: sleepSubtext,
    },
    // No wow insight for fallback (requires pattern detection)
    generatedBy: "fallback",
  };
}

/**
 * Call Claude Haiku API to generate personalized insights
 */
async function callClaudeHaiku(
  apiKey: string,
  metrics: Metrics,
  profile: ProfileContext | null
): Promise<Omit<Insights, "generatedBy">> {
  const prompt = buildPrompt(metrics, profile);

  const response = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "x-api-key": apiKey,
      "anthropic-version": "2023-06-01",
    },
    body: JSON.stringify({
      model: "claude-3-haiku-20240307",
      max_tokens: 800,
      messages: [
        {
          role: "user",
          content: prompt,
        },
      ],
    }),
  });

  if (!response.ok) {
    const errorText = await response.text();
    throw new Error(`Claude API error: ${response.status} ${errorText}`);
  }

  const result = await response.json();
  const content = result.content[0]?.text;

  if (!content) {
    throw new Error("No content in Claude response");
  }

  // Parse JSON from response - handle code fences and extra text
  let jsonStr = content;

  // Strip markdown code fences if present (```json ... ``` or ``` ... ```)
  const codeFenceMatch = jsonStr.match(/```(?:json)?\s*([\s\S]*?)```/);
  if (codeFenceMatch) {
    jsonStr = codeFenceMatch[1];
  }

  // Find the JSON object in the response
  const jsonMatch = jsonStr.match(/\{[\s\S]*\}/);
  if (!jsonMatch) {
    throw new Error("No JSON found in Claude response");
  }

  try {
    return JSON.parse(jsonMatch[0]);
  } catch (parseError) {
    throw new Error(`Failed to parse JSON from Claude response: ${parseError}`);
  }
}

/**
 * Build prompt for Claude API
 * Only sends aggregated metrics - no raw data, no timestamps, no identifiers
 */
function buildPrompt(metrics: Metrics, profile: ProfileContext | null): string {
  const firstName = profile?.firstName ?? "there";
  const goal = profile?.primaryGoal ?? "general fitness";
  const includeWow = metrics.dataWindowDays >= 14;

  const avgSleepHours = metrics.avgSleepMinutes
    ? (metrics.avgSleepMinutes / 60).toFixed(1)
    : null;
  const weekdayHours = metrics.avgWeekdaySleepMinutes
    ? (metrics.avgWeekdaySleepMinutes / 60).toFixed(1)
    : null;
  const weekendHours = metrics.avgWeekendSleepMinutes
    ? (metrics.avgWeekendSleepMinutes / 60).toFixed(1)
    : null;

  // Build sleep line for prompt
  let sleepLine = "";
  if (avgSleepHours) {
    sleepLine = `- Average sleep: ${avgSleepHours} hours`;
    if (weekdayHours && weekendHours) {
      sleepLine += `\n- Weekday sleep avg: ${weekdayHours}h | Weekend sleep avg: ${weekendHours}h`;
    }
  } else {
    sleepLine = "- Sleep data: Not yet available";
  }

  return `You are Jones, a friendly fitness coach analyzing health data to provide personalized onboarding insights.

AGGREGATED METRICS (past ${metrics.dataWindowDays} days):
- Workouts: ${metrics.workoutCount} total (${metrics.avgWorkoutsPerWeek}/week avg)
- Dominant workout type: ${metrics.dominantWorkoutType ?? "varied"}
${sleepLine}
${metrics.avgRecoveryScore ? `- Average recovery score: ${metrics.avgRecoveryScore}%` : ""}
${metrics.avgStrainScore ? `- Average strain score: ${metrics.avgStrainScore}%` : ""}
${metrics.avgHRV ? `- Average HRV: ${metrics.avgHRV}ms` : ""}

USER CONTEXT:
- Name: ${firstName}
- Primary goal: ${goal}

Generate JSON with personalized insights. Be specific to their data. Use casual, encouraging language.
${!avgSleepHours ? 'For sleep, note that data is still building and encourage them to wear their device overnight.' : ''}
${!includeWow ? "Do NOT include a wow field - not enough data for pattern detection." : "Include a wow field with a surprising pattern you noticed."}

Required JSON format (respond ONLY with this JSON, no other text):
{
  "training": {
    "headline": "You trained X.X× per week",
    "subtext": "Brief insight about their training pattern"
  },
  "recovery": {
    "headline": "Average recovery: XX%",
    "subtext": "Brief insight about recovery patterns"
  },
  "sleep": {
    "headline": "${avgSleepHours ? 'Weeknights Xh · Weekends Xh' : 'Sleep data building'}",
    "subtext": "Brief insight about sleep patterns"
  }${includeWow ? `,
  "wow": {
    "headline": "A surprising pattern you noticed in their data",
    "followup": "How you'll help them with this"
  }` : ""}
}`;
}
