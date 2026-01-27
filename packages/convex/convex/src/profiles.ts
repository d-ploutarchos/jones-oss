import { mutation, query } from "../_generated/server";
import { v } from "convex/values";

/**
 * Profile Management
 *
 * Handles user profile creation, updates, and queries.
 */

// =============================================================================
// QUERIES
// =============================================================================

export const get = query({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    return await ctx.db.get(args.userId);
  },
});

export const getByToken = query({
  args: { tokenIdentifier: v.string() },
  handler: async (ctx, args) => {
    return await ctx.db
      .query("profiles")
      .withIndex("by_tokenIdentifier", (q) =>
        q.eq("tokenIdentifier", args.tokenIdentifier)
      )
      .first();
  },
});

// Alias for legacy compatibility
export const getByUserId = query({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    return await ctx.db.get(args.userId);
  },
});

export const getByChannel = query({
  args: { channelType: v.string(), channelId: v.string() },
  handler: async (ctx, args) => {
    return await ctx.db
      .query("profiles")
      .withIndex("by_channel", (q) =>
        q.eq("channelType", args.channelType).eq("channelId", args.channelId)
      )
      .first();
  },
});

// =============================================================================
// QUIET HOURS & DORMANCY CHECKS
// =============================================================================

export const checkQuietHours = query({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    const profile = await ctx.db.get(args.userId);
    if (!profile) {
      return { inQuietHours: false };
    }

    // Default quiet hours: 10 PM to 7 AM in user's timezone
    // For MVP, use simple hour-based check
    const now = new Date();
    const hour = now.getUTCHours();

    // Adjust for user's timezone (simplified)
    // In production, use proper timezone library
    let localHour = hour;
    if (profile.timezone) {
      try {
        const formatter = new Intl.DateTimeFormat("en-US", {
          timeZone: profile.timezone,
          hour: "numeric",
          hour12: false,
        });
        localHour = parseInt(formatter.format(now), 10);
      } catch {
        // Fall back to UTC
      }
    }

    // Quiet hours: 10 PM (22) to 7 AM (7)
    const inQuietHours = localHour >= 22 || localHour < 7;

    if (inQuietHours) {
      // Calculate when quiet hours end (7 AM local time)
      const resumeAt = new Date();
      if (localHour >= 22) {
        // It's late evening, resume tomorrow at 7 AM
        resumeAt.setDate(resumeAt.getDate() + 1);
      }
      resumeAt.setHours(7, 0, 0, 0);

      return {
        inQuietHours: true,
        resumeAt: resumeAt.getTime(),
      };
    }

    return { inQuietHours: false };
  },
});

export const checkDormancy = query({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    const profile = await ctx.db.get(args.userId);
    if (!profile) {
      return false;
    }

    // User is dormant if they haven't been active in 15+ days
    const dormancyThreshold = 15 * 24 * 60 * 60 * 1000; // 15 days in ms
    const lastActivity = profile.lastActiveAt || profile.createdAt;
    const daysSinceActivity = Date.now() - lastActivity;

    return daysSinceActivity > dormancyThreshold;
  },
});

// =============================================================================
// MUTATIONS
// =============================================================================

export const create = mutation({
  args: {
    tokenIdentifier: v.string(),
    name: v.string(),
    email: v.optional(v.string()),
    timezone: v.string(),
    units: v.union(v.literal("metric"), v.literal("imperial")),
  },
  handler: async (ctx, args) => {
    // Check if profile already exists
    const existing = await ctx.db
      .query("profiles")
      .withIndex("by_tokenIdentifier", (q) =>
        q.eq("tokenIdentifier", args.tokenIdentifier)
      )
      .first();

    if (existing) {
      return { profileId: existing._id, created: false };
    }

    const profileId = await ctx.db.insert("profiles", {
      tokenIdentifier: args.tokenIdentifier,
      name: args.name,
      email: args.email,
      timezone: args.timezone,
      units: args.units,
      role: "user",
      createdAt: Date.now(),
    });

    return { profileId, created: true };
  },
});

export const update = mutation({
  args: {
    userId: v.id("profiles"),
    name: v.optional(v.string()),
    email: v.optional(v.string()),
    timezone: v.optional(v.string()),
    units: v.optional(v.union(v.literal("metric"), v.literal("imperial"))),
    weekStartDay: v.optional(v.union(v.literal("monday"), v.literal("sunday"))),
    primaryGoal: v.optional(
      v.union(
        v.literal("performance"),
        v.literal("aesthetics"),
        v.literal("health_longevity"),
        v.literal("mental_wellbeing"),
        v.literal("weight_goal")
      )
    ),
  },
  handler: async (ctx, args) => {
    const { userId, ...updates } = args;

    // Filter out undefined values
    const cleanUpdates = Object.fromEntries(
      Object.entries(updates).filter(([_, v]) => v !== undefined)
    );

    if (Object.keys(cleanUpdates).length === 0) {
      return { success: true, updated: false };
    }

    await ctx.db.patch(userId, {
      ...cleanUpdates,
      updatedAt: Date.now(),
    });

    return { success: true, updated: true };
  },
});

// =============================================================================
// WEARABLE CONNECTION
// =============================================================================

export const setWearableType = mutation({
  args: {
    userId: v.id("profiles"),
    wearableType: v.union(
      v.literal("apple_watch"),
      v.literal("whoop"),
      v.literal("oura"),
      v.literal("none")
    ),
  },
  handler: async (ctx, args) => {
    const profile = await ctx.db.get(args.userId);
    if (!profile) {
      return { success: false, error: "Profile not found" };
    }

    // Update profile with wearable info
    await ctx.db.patch(args.userId, {
      updatedAt: Date.now(),
    });

    // If not "none", create or update device record
    if (args.wearableType !== "none") {
      const existingDevice = await ctx.db
        .query("devices")
        .withIndex("by_user", (q) => q.eq("userId", args.userId))
        .filter((q) => q.eq(q.field("type"), args.wearableType))
        .first();

      if (!existingDevice) {
        await ctx.db.insert("devices", {
          userId: args.userId,
          type: args.wearableType,
          syncStatus: "connected",
          createdAt: Date.now(),
        });
      }
    }

    return { success: true, wearableType: args.wearableType };
  },
});

// =============================================================================
// ONBOARDING
// =============================================================================

// Save onboarding progress incrementally (called after each screen)
export const updateOnboardingProgress = mutation({
  args: {
    userId: v.id("profiles"),
    progress: v.object({
      currentStep: v.string(),
      firstName: v.optional(v.string()),
      biologicalSex: v.optional(v.string()),
      unitSystem: v.optional(v.string()),
      age: v.optional(v.number()),
      heightCm: v.optional(v.number()),
      weightKg: v.optional(v.number()),
      rankedGoals: v.optional(v.array(v.string())),
      trainingFrequency: v.optional(v.string()),
      trainingModalities: v.optional(v.array(v.string())),
      trainingLocations: v.optional(v.array(v.string())),
      wearableType: v.optional(v.string()),
      channelType: v.optional(v.string()),
      channelId: v.optional(v.string()),
      channelMetadata: v.optional(v.any()),
    }),
  },
  handler: async (ctx, args) => {
    const profile = await ctx.db.get(args.userId);
    if (!profile) {
      return { success: false, error: "Profile not found" };
    }

    // Merge with existing progress (don't overwrite fields not in this update)
    const existingProgress = profile.onboardingProgress || {};
    const mergedProgress = {
      ...existingProgress,
      ...args.progress,
      updatedAt: Date.now(),
    };

    await ctx.db.patch(args.userId, {
      onboardingProgress: mergedProgress,
      updatedAt: Date.now(),
    });

    return { success: true };
  },
});

// Get onboarding progress for resuming
export const getOnboardingProgress = query({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    const profile = await ctx.db.get(args.userId);
    if (!profile) {
      return null;
    }
    return profile.onboardingProgress || null;
  },
});

export const completeOnboarding = mutation({
  args: {
    userId: v.id("profiles"),
    // Body metrics
    biologicalSex: v.optional(
      v.union(
        v.literal("male"),
        v.literal("female"),
        v.literal("prefer_not_to_say")
      )
    ),
    age: v.optional(v.number()),
    heightCm: v.optional(v.number()),
    weightKg: v.optional(v.number()),
    // Goals (matches FitnessGoal enum in iOS)
    primaryGoal: v.optional(
      v.union(
        v.literal("performance"),
        v.literal("aesthetics"),
        v.literal("health_longevity"),
        v.literal("mental_wellbeing"),
        v.literal("weight_goal")
      )
    ),
    goals: v.optional(v.array(v.string())),
    // Training preferences
    trainingFrequency: v.optional(
      v.union(
        v.literal("1-2"),
        v.literal("3-4"),
        v.literal("5-6"),
        v.literal("7+")
      )
    ),
    trainingModalities: v.optional(v.array(v.string())),
    trainingLocations: v.optional(v.array(v.string())),
    // Connections
    wearableType: v.optional(
      v.union(
        v.literal("apple_watch"),
        v.literal("whoop"),
        v.literal("oura"),
        v.literal("none")
      )
    ),
    channelType: v.optional(v.string()),
    channelId: v.optional(v.string()),
    channelMetadata: v.optional(v.any()),
  },
  handler: async (ctx, args) => {
    const { userId, wearableType, ...onboardingFields } = args;

    console.log(`[completeOnboarding] Starting for userId: ${userId}`);

    // Build profile updates
    const updates: Record<string, unknown> = {
      onboardingCompletedAt: Date.now(),
      status: "active",
      updatedAt: Date.now(),
      // Clear the progress blob since onboarding is complete
      onboardingProgress: undefined,
    };

    // Add all provided onboarding fields
    for (const [key, value] of Object.entries(onboardingFields)) {
      if (value !== undefined) {
        updates[key] = value;
      }
    }

    // Add wearable type
    if (wearableType) {
      updates.wearableType = wearableType;
    }

    await ctx.db.patch(userId, updates);

    // Set up wearable device record if specified
    if (wearableType && wearableType !== "none") {
      const existingDevice = await ctx.db
        .query("devices")
        .withIndex("by_user", (q) => q.eq("userId", userId))
        .filter((q) => q.eq(q.field("type"), wearableType))
        .first();

      if (!existingDevice) {
        await ctx.db.insert("devices", {
          userId,
          type: wearableType,
          syncStatus: "connected",
          createdAt: Date.now(),
        });
      }
    }

    // Create initial agent state
    const existingState = await ctx.db
      .query("agentState")
      .withIndex("by_user", (q) => q.eq("userId", userId))
      .first();

    if (!existingState) {
      await ctx.db.insert("agentState", {
        userId,
        programWeek: 1,
        programDay: 1,
        updatedAt: Date.now(),
      });
    }

    // TODO: Trigger Clawdbot registration/handshake after onboarding completes.
    // This should be done asynchronously so it doesn't block onboarding completion.

    console.log(`[completeOnboarding] Completed for userId: ${userId}`);
    return { success: true };
  },
});

// =============================================================================
// MESSAGING CONNECTIONS
// =============================================================================

export const connectChannel = mutation({
  args: {
    userId: v.id("profiles"),
    channelType: v.string(),
    channelId: v.string(),
    channelMetadata: v.optional(v.any()),
  },
  handler: async (ctx, args) => {
    const existingProfile = await ctx.db
      .query("profiles")
      .withIndex("by_channel", (q) =>
        q.eq("channelType", args.channelType).eq("channelId", args.channelId)
      )
      .first();

    if (existingProfile && existingProfile._id !== args.userId) {
      await ctx.db.patch(existingProfile._id, {
        channelType: undefined,
        channelId: undefined,
        channelMetadata: undefined,
        updatedAt: Date.now(),
      });
    }

    await ctx.db.patch(args.userId, {
      channelType: args.channelType,
      channelId: args.channelId,
      channelMetadata: args.channelMetadata,
      updatedAt: Date.now(),
    });

    return { success: true };
  },
});

export const unlinkChannel = mutation({
  args: { userId: v.id("profiles") },
  handler: async (ctx, args) => {
    const profile = await ctx.db.get(args.userId);
    if (!profile) {
      return { success: false, error: "Profile not found" };
    }

    await ctx.db.patch(args.userId, {
      channelType: undefined,
      channelId: undefined,
      channelMetadata: undefined,
      updatedAt: Date.now(),
    });

    return { success: true };
  },
});

// =============================================================================
// ACTIVITY TRACKING
// =============================================================================

export const recordActivity = mutation({
  args: {
    userId: v.id("profiles"),
    activityType: v.union(
      v.literal("app_open"),
      v.literal("workout_log"),
      v.literal("meal_log"),
      v.literal("checkin"),
      v.literal("message_reply"),
      v.literal("link_click"),
      v.literal("class_booking")
    ),
  },
  handler: async (ctx, args) => {
    const now = Date.now();

    await ctx.db.patch(args.userId, {
      lastActiveAt: now,
      lastBillableActivityAt: now,
      lastBillableActivityType: args.activityType,
      status: "active",
      updatedAt: now,
    });

    return { success: true, recordedAt: now };
  },
});
