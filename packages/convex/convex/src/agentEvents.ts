import { mutation, query, internalMutation } from "../_generated/server";
import { v } from "convex/values";
import { Id } from "../_generated/dataModel";

/**
 * Agent Events Queue
 *
 * This module manages the event queue that drives all agent behavior.
 * Key features:
 * - Idempotency via idempotencyKey (prevents duplicate events)
 * - Single-flight lock per user (only one event processed at a time)
 * - Status tracking: pending → processing → completed/failed/skipped
 */

// =============================================================================
// ENQUEUE - Add event to queue
// =============================================================================

export const enqueue = mutation({
  args: {
    userId: v.id("profiles"),
    type: v.string(), // "morning_trigger", "workout_completed", "user_message", etc.
    payload: v.optional(v.any()),
    idempotencyKey: v.optional(v.string()), // For deduplication
    scheduledFor: v.optional(v.number()), // Future scheduling
  },
  handler: async (ctx, args) => {
    // Check for duplicate via idempotencyKey
    if (args.idempotencyKey) {
      const existing = await ctx.db
        .query("agentEvents")
        .withIndex("by_idempotencyKey", (q) =>
          q.eq("idempotencyKey", args.idempotencyKey!)
        )
        .first();

      if (existing) {
        // Return existing event - idempotent behavior
        return {
          eventId: existing._id,
          deduplicated: true,
          status: existing.status,
        };
      }
    }

    // Generate idempotencyKey if not provided
    const idempotencyKey =
      args.idempotencyKey || `${args.userId}:${args.type}:${Date.now()}`;

    // Insert new event
    const eventId = await ctx.db.insert("agentEvents", {
      userId: args.userId,
      type: args.type,
      payload: args.payload ?? {},
      status: "pending",
      idempotencyKey,
      scheduledFor: args.scheduledFor,
      createdAt: Date.now(),
    });

    return {
      eventId,
      deduplicated: false,
      status: "pending",
    };
  },
});

// =============================================================================
// DEQUEUE - Get next pending event for a user
// =============================================================================

export const dequeue = query({
  args: {
    userId: v.optional(v.id("profiles")),
  },
  handler: async (ctx, args) => {
    const now = Date.now();

    // Build query for pending events
    let eventsQuery = ctx.db
      .query("agentEvents")
      .withIndex("by_status_scheduled", (q) => q.eq("status", "pending"));

    const pendingEvents = await eventsQuery.collect();

    // Filter by userId if provided, and by scheduledFor
    const eligibleEvents = pendingEvents.filter((event) => {
      // Filter by user if specified
      if (args.userId && event.userId !== args.userId) return false;

      // Check if scheduled for now or past
      if (event.scheduledFor && event.scheduledFor > now) return false;

      return true;
    });

    // Sort by createdAt and return the oldest
    eligibleEvents.sort((a, b) => a.createdAt - b.createdAt);

    return eligibleEvents[0] || null;
  },
});

// =============================================================================
// GET PENDING - List all pending events for a user
// =============================================================================

export const getPending = query({
  args: {
    userId: v.id("profiles"),
  },
  handler: async (ctx, args) => {
    const events = await ctx.db
      .query("agentEvents")
      .withIndex("by_user_status", (q) =>
        q.eq("userId", args.userId).eq("status", "pending")
      )
      .collect();

    return events.sort((a, b) => a.createdAt - b.createdAt);
  },
});

// =============================================================================
// GET - Retrieve a single event by ID
// =============================================================================

export const get = query({
  args: {
    eventId: v.id("agentEvents"),
  },
  handler: async (ctx, args) => {
    return await ctx.db.get(args.eventId);
  },
});

// =============================================================================
// MARK PROCESSING - Claim an event for processing
// =============================================================================

export const markProcessing = internalMutation({
  args: {
    eventId: v.id("agentEvents"),
    holderId: v.optional(v.string()), // UUID of the process claiming this event
  },
  handler: async (ctx, args) => {
    const event = await ctx.db.get(args.eventId);

    if (!event) {
      return { success: false, error: "Event not found" };
    }

    if (event.status !== "pending") {
      return {
        success: false,
        error: `Event already ${event.status}`,
        currentStatus: event.status,
      };
    }

    // Check single-flight lock for this user
    const existingLock = await ctx.db
      .query("eventLocks")
      .withIndex("by_lockKey", (q) => q.eq("lockKey", `user:${event.userId}`))
      .first();

    if (existingLock && existingLock.expiresAt > Date.now()) {
      return {
        success: false,
        error: "User has active event lock",
        lockHeldBy: existingLock.holderId,
        lockExpiresAt: existingLock.expiresAt,
      };
    }

    // Remove expired lock if exists
    if (existingLock) {
      await ctx.db.delete(existingLock._id);
    }

    // Create new lock
    const holderId = args.holderId || `process-${Date.now()}`;
    const lockDuration = 5 * 60 * 1000; // 5 minutes

    await ctx.db.insert("eventLocks", {
      lockKey: `user:${event.userId}`,
      holderId,
      acquiredAt: Date.now(),
      expiresAt: Date.now() + lockDuration,
      eventType: event.type,
    });

    // Mark event as processing
    await ctx.db.patch(args.eventId, {
      status: "processing",
      processedAt: Date.now(),
    });

    return {
      success: true,
      holderId,
      event: { ...event, status: "processing" },
    };
  },
});

// =============================================================================
// MARK DONE - Complete event processing successfully
// =============================================================================

export const markDone = internalMutation({
  args: {
    eventId: v.id("agentEvents"),
    result: v.optional(v.any()), // Optional result data
  },
  handler: async (ctx, args) => {
    const event = await ctx.db.get(args.eventId);

    if (!event) {
      return { success: false, error: "Event not found" };
    }

    // Update event status
    await ctx.db.patch(args.eventId, {
      status: "completed",
      processedAt: Date.now(),
    });

    // Release the user lock
    const lock = await ctx.db
      .query("eventLocks")
      .withIndex("by_lockKey", (q) => q.eq("lockKey", `user:${event.userId}`))
      .first();

    if (lock) {
      await ctx.db.delete(lock._id);
    }

    return { success: true, status: "completed" };
  },
});

// =============================================================================
// MARK FAILED - Record event processing failure
// =============================================================================

export const markFailed = internalMutation({
  args: {
    eventId: v.id("agentEvents"),
    error: v.string(),
    retry: v.optional(v.boolean()), // If true, set back to pending for retry
  },
  handler: async (ctx, args) => {
    const event = await ctx.db.get(args.eventId);

    if (!event) {
      return { success: false, error: "Event not found" };
    }

    const retryCount = (event.retryCount || 0) + 1;
    const maxRetries = 3;

    // Determine new status
    let newStatus: "failed" | "pending" = "failed";
    if (args.retry && retryCount < maxRetries) {
      newStatus = "pending";
    }

    // Update event
    await ctx.db.patch(args.eventId, {
      status: newStatus,
      error: args.error,
      retryCount,
      processedAt: Date.now(),
    });

    // Release the user lock
    const lock = await ctx.db
      .query("eventLocks")
      .withIndex("by_lockKey", (q) => q.eq("lockKey", `user:${event.userId}`))
      .first();

    if (lock) {
      await ctx.db.delete(lock._id);
    }

    return {
      success: true,
      status: newStatus,
      retryCount,
      willRetry: newStatus === "pending",
    };
  },
});

// =============================================================================
// MARK SKIPPED - Skip event (e.g., quiet hours, user dormant)
// =============================================================================

export const markSkipped = internalMutation({
  args: {
    eventId: v.id("agentEvents"),
    reason: v.string(),
  },
  handler: async (ctx, args) => {
    const event = await ctx.db.get(args.eventId);

    if (!event) {
      return { success: false, error: "Event not found" };
    }

    await ctx.db.patch(args.eventId, {
      status: "skipped",
      error: args.reason,
      processedAt: Date.now(),
    });

    // Release any lock
    const lock = await ctx.db
      .query("eventLocks")
      .withIndex("by_lockKey", (q) => q.eq("lockKey", `user:${event.userId}`))
      .first();

    if (lock) {
      await ctx.db.delete(lock._id);
    }

    return { success: true, status: "skipped", reason: args.reason };
  },
});

// =============================================================================
// CHECK LOCK - Check if user has an active processing lock
// =============================================================================

export const checkLock = query({
  args: {
    userId: v.id("profiles"),
  },
  handler: async (ctx, args) => {
    const lock = await ctx.db
      .query("eventLocks")
      .withIndex("by_lockKey", (q) => q.eq("lockKey", `user:${args.userId}`))
      .first();

    if (!lock) {
      return { locked: false };
    }

    if (lock.expiresAt < Date.now()) {
      return { locked: false, expiredLock: true };
    }

    return {
      locked: true,
      holderId: lock.holderId,
      eventType: lock.eventType,
      expiresAt: lock.expiresAt,
      acquiredAt: lock.acquiredAt,
    };
  },
});

// =============================================================================
// RELEASE LOCK - Manually release a user's lock (for cleanup)
// =============================================================================

export const releaseLock = mutation({
  args: {
    userId: v.id("profiles"),
    holderId: v.optional(v.string()), // If provided, only release if holder matches
  },
  handler: async (ctx, args) => {
    const lock = await ctx.db
      .query("eventLocks")
      .withIndex("by_lockKey", (q) => q.eq("lockKey", `user:${args.userId}`))
      .first();

    if (!lock) {
      return { success: true, message: "No lock to release" };
    }

    // If holderId provided, verify it matches
    if (args.holderId && lock.holderId !== args.holderId) {
      return {
        success: false,
        error: "Lock held by different process",
        currentHolder: lock.holderId,
      };
    }

    await ctx.db.delete(lock._id);
    return { success: true, message: "Lock released" };
  },
});

// =============================================================================
// CLEANUP EXPIRED LOCKS - Cron job helper to clean up stale locks
// =============================================================================

export const cleanupExpiredLocks = internalMutation({
  args: {},
  handler: async (ctx) => {
    const now = Date.now();
    const allLocks = await ctx.db.query("eventLocks").collect();

    let cleanedCount = 0;
    for (const lock of allLocks) {
      if (lock.expiresAt < now) {
        await ctx.db.delete(lock._id);
        cleanedCount++;
      }
    }

    return { cleanedCount };
  },
});

// =============================================================================
// CLEANUP ORPHANED EVENTS - Delete events for profiles that no longer exist
// =============================================================================

export const cleanupOrphanedEvents = internalMutation({
  args: {},
  handler: async (ctx) => {
    // Get all events
    const allEvents = await ctx.db.query("agentEvents").collect();

    let deletedCount = 0;
    const orphanedUserIds = new Set<string>();

    for (const event of allEvents) {
      // Check if profile exists
      const profile = await ctx.db.get(event.userId);

      if (!profile) {
        orphanedUserIds.add(event.userId);
        await ctx.db.delete(event._id);
        deletedCount++;
      }
    }

    console.log(`[cleanupOrphanedEvents] Deleted ${deletedCount} orphaned events for ${orphanedUserIds.size} non-existent profiles`);
    console.log(`[cleanupOrphanedEvents] Orphaned user IDs: ${Array.from(orphanedUserIds).join(", ")}`);

    return {
      deletedCount,
      orphanedUserIds: Array.from(orphanedUserIds)
    };
  },
});

// =============================================================================
// LIST RECENT - Get recent events for debugging
// =============================================================================

export const listRecent = query({
  args: {
    userId: v.optional(v.id("profiles")),
    limit: v.optional(v.number()),
  },
  handler: async (ctx, args) => {
    const limit = args.limit || 20;

    let events;
    if (args.userId) {
      events = await ctx.db
        .query("agentEvents")
        .withIndex("by_user_status", (q) => q.eq("userId", args.userId!))
        .order("desc")
        .take(limit);
    } else {
      events = await ctx.db
        .query("agentEvents")
        .order("desc")
        .take(limit);
    }

    return events;
  },
});
