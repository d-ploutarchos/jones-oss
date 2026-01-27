import { mutation, internalQuery, internalAction, internalMutation } from "../_generated/server";
import { v } from "convex/values";
import { internal } from "../_generated/api";

/**
 * Event Dispatcher
 *
 * Connects Convex scheduler to downstream agents via Clawdbot.
 * This module is responsible for:
 * - Creating triggered events (morning, workout completed, etc.)
 * - Dispatching pending events to Clawdbot
 * - Handling event lifecycle
 */

// =============================================================================
// TRIGGER MUTATIONS - Create events for specific triggers
// =============================================================================

/**
 * Create a morning trigger event for a user
 * Called by cron job or manually to trigger morning briefing
 */
export const triggerMorning = mutation({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    const today = new Date().toISOString().split("T")[0];
    const idempotencyKey = `${args.userId}:morning_trigger:${today}`;

    // Check for existing event today
    const existing = await ctx.db
      .query("agentEvents")
      .withIndex("by_idempotencyKey", (q) => q.eq("idempotencyKey", idempotencyKey))
      .first();

    if (existing) {
      return {
        eventId: existing._id,
        deduplicated: true,
        status: existing.status,
      };
    }

    // Create new morning trigger event
    const eventId = await ctx.db.insert("agentEvents", {
      userId: args.userId,
      type: "morning_trigger",
      payload: { date: today },
      status: "pending",
      idempotencyKey,
      createdAt: Date.now(),
    });

    return {
      eventId,
      deduplicated: false,
      status: "pending",
    };
  },
});

/**
 * Create a workout completed event
 * Called when a workout is logged
 */
export const triggerWorkoutCompleted = mutation({
  args: {
    userId: v.id("profiles"),
    workoutLogId: v.id("workoutLogs"),
  },
  handler: async (ctx, args) => {
    const idempotencyKey = `${args.userId}:workout_completed:${args.workoutLogId}`;

    const existing = await ctx.db
      .query("agentEvents")
      .withIndex("by_idempotencyKey", (q) => q.eq("idempotencyKey", idempotencyKey))
      .first();

    if (existing) {
      return { eventId: existing._id, deduplicated: true };
    }

    const eventId = await ctx.db.insert("agentEvents", {
      userId: args.userId,
      type: "workout_completed",
      payload: { workoutLogId: args.workoutLogId },
      status: "pending",
      idempotencyKey,
      createdAt: Date.now(),
    });

    return { eventId, deduplicated: false };
  },
});

/**
 * Create a sleep logged event
 * Called when sleep data is synced
 */
export const triggerSleepLogged = mutation({
  args: {
    userId: v.id("profiles"),
    sleepLogId: v.id("sleepLogs"),
  },
  handler: async (ctx, args) => {
    const idempotencyKey = `${args.userId}:sleep_logged:${args.sleepLogId}`;

    const existing = await ctx.db
      .query("agentEvents")
      .withIndex("by_idempotencyKey", (q) => q.eq("idempotencyKey", idempotencyKey))
      .first();

    if (existing) {
      return { eventId: existing._id, deduplicated: true };
    }

    const eventId = await ctx.db.insert("agentEvents", {
      userId: args.userId,
      type: "sleep_logged",
      payload: { sleepLogId: args.sleepLogId },
      status: "pending",
      idempotencyKey,
      createdAt: Date.now(),
    });

    return { eventId, deduplicated: false };
  },
});

// =============================================================================
// INTERNAL QUERIES - For dispatcher action
// =============================================================================

export const listPendingEvents = internalQuery({
  args: {},
  handler: async (ctx) => {
    const now = Date.now();

    const events = await ctx.db
      .query("agentEvents")
      .withIndex("by_status_scheduled", (q) => q.eq("status", "pending"))
      .collect();

    // Filter out future scheduled events
    return events.filter((event) => {
      if (event.scheduledFor && event.scheduledFor > now) return false;
      return true;
    });
  },
});

export const getProfile = internalQuery({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    return await ctx.db.get(args.userId);
  },
});

export const getOvernightSummaryInternal = internalQuery({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    const today = new Date().toISOString().split("T")[0];

    const sleepLog = await ctx.db
      .query("sleepLogs")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", today)
      )
      .first();

    const dailyScores = await ctx.db
      .query("dailyScores")
      .withIndex("by_user_date", (q) =>
        q.eq("userId", args.userId).eq("date", today)
      )
      .first();

    return {
      date: today,
      sleep: sleepLog
        ? {
            durationMinutes: sleepLog.durationMinutes,
            quality: sleepLog.quality,
            hrvOvernight: sleepLog.hrvOvernight,
            rhrOvernight: sleepLog.rhrOvernight,
          }
        : null,
      recovery: dailyScores
        ? {
            score: dailyScores.recoveryScore,
            label: dailyScores.recoveryLabel,
          }
        : null,
      strain: dailyScores
        ? {
            score: dailyScores.strainScore,
            label: dailyScores.strainLabel,
          }
        : null,
      recommendation: dailyScores?.trainingRecommendation ?? "normal",
    };
  },
});

export const getWorkoutDetails = internalQuery({
  args: { workoutLogId: v.id("workoutLogs") },
  handler: async (ctx, args) => {
    return await ctx.db.get(args.workoutLogId);
  },
});

export const getSleepDetails = internalQuery({
  args: { sleepLogId: v.id("sleepLogs") },
  handler: async (ctx, args) => {
    return await ctx.db.get(args.sleepLogId);
  },
});

// =============================================================================
// DISPATCH ACTION - Send pending events to Clawdbot
// =============================================================================

/**
 * Dispatch pending events to Clawdbot
 * Called by cron job every 5 minutes
 */
export const dispatchPendingEvents = internalAction({
  args: {},
  handler: async (ctx) => {
    // Get pending events
    const events = await ctx.runQuery(internal.src.dispatcher.listPendingEvents, {});

    if (events.length > 0) {
      console.warn(
        `[dispatchPendingEvents] TODO: Dispatch ${events.length} pending events via Clawdbot integration.`
      );
    }

    return { dispatched: 0, errors: 0, pending: events.length };
  },
});

// =============================================================================
// SCHEDULE MORNING TRIGGERS - Queue morning events for all active users
// =============================================================================

/**
 * Schedule morning triggers for all active users
 * Called by cron job once per day
 */
export const scheduleMorningTriggers = internalAction({
  args: {},
  handler: async (ctx) => {
    // Get all active users
    const profiles = await ctx.runQuery(internal.src.dispatcher.listActiveProfiles, {});

    let scheduled = 0;

    for (const profile of profiles) {
      try {
        await ctx.runMutation(internal.src.dispatcher.triggerMorningInternal, {
          userId: profile._id,
        });
        scheduled++;
      } catch (error) {
        console.error(`Failed to schedule morning trigger for ${profile._id}:`, error);
      }
    }

    return { scheduled };
  },
});

export const listActiveProfiles = internalQuery({
  args: {},
  handler: async (ctx) => {
    // Get profiles that are active or slipping (not dormant)
    const profiles = await ctx.db
      .query("profiles")
      .withIndex("by_status", (q) => q.eq("status", "active"))
      .collect();

    return profiles;
  },
});

export const triggerMorningInternal = internalMutation({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    const today = new Date().toISOString().split("T")[0];
    const idempotencyKey = `${args.userId}:morning_trigger:${today}`;

    const existing = await ctx.db
      .query("agentEvents")
      .withIndex("by_idempotencyKey", (q) => q.eq("idempotencyKey", idempotencyKey))
      .first();

    if (existing) return;

    await ctx.db.insert("agentEvents", {
      userId: args.userId,
      type: "morning_trigger",
      payload: { date: today },
      status: "pending",
      idempotencyKey,
      createdAt: Date.now(),
    });
  },
});
