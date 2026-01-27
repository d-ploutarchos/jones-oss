import { mutation, query } from "../_generated/server";
import { v } from "convex/values";

/**
 * Messaging Integration
 *
 * Handles channel linking and message logging for Clawdbot.
 */

// =============================================================================
// LINK TOKEN MANAGEMENT
// =============================================================================

/**
 * Generate a link token for a user to connect a channel
 * Returns a short-lived token that can be used once
 */
export const generateLinkToken = mutation({
  args: {
    userId: v.id("profiles"),
    channelType: v.string(),
    channelMetadata: v.optional(v.any()),
  },
  handler: async (ctx, args) => {
    // Generate a random token
    const token = generateRandomToken();

    // Store token with 15-minute expiry
    const expiresAt = Date.now() + 15 * 60 * 1000;

    await ctx.db.insert("linkTokens", {
      userId: args.userId,
      token,
      channelType: args.channelType,
      channelMetadata: args.channelMetadata,
      expiresAt,
      used: false,
      createdAt: Date.now(),
    });

    return { token, expiresAt };
  },
});

/**
 * Consume a link token and connect the channel
 * Called by Clawdbot when a user completes a channel link flow
 */
export const consumeLinkToken = mutation({
  args: {
    token: v.string(),
    channelId: v.string(),
    channelMetadata: v.optional(v.any()),
  },
  handler: async (ctx, args) => {
    // Find the token
    const linkToken = await ctx.db
      .query("linkTokens")
      .filter((q) => q.eq(q.field("token"), args.token))
      .first();

    if (!linkToken) {
      return false; // Token not found
    }

    if (linkToken.used) {
      return false; // Already used
    }

    if (linkToken.expiresAt < Date.now()) {
      return false; // Expired
    }

    // Mark token as used
    await ctx.db.patch(linkToken._id, {
      used: true,
      usedAt: Date.now(),
    });

    // Update the user's profile with the channel binding
    // IMPORTANT: First unlink from any other profile that has this channel binding
    // A channel binding can only be linked to one user at a time
    const existingProfile = await ctx.db
      .query("profiles")
      .withIndex("by_channel", (q) =>
        q.eq("channelType", linkToken.channelType).eq("channelId", args.channelId)
      )
      .first();

    if (existingProfile && existingProfile._id !== linkToken.userId) {
      console.log(
        `[messaging] Unlinking channel ${linkToken.channelType}:${args.channelId} from user ${existingProfile._id} (now linking to ${linkToken.userId})`
      );
      await ctx.db.patch(existingProfile._id, {
        channelType: undefined,
        channelId: undefined,
        channelMetadata: undefined,
        updatedAt: Date.now(),
      });
    }

    await ctx.db.patch(linkToken.userId, {
      channelType: linkToken.channelType,
      channelId: args.channelId,
      channelMetadata: args.channelMetadata ?? linkToken.channelMetadata,
      updatedAt: Date.now(),
    });

    return true;
  },
});

/**
 * Get link token status (for UI polling)
 */
export const getLinkTokenStatus = query({
  args: { token: v.string() },
  handler: async (ctx, args) => {
    const linkToken = await ctx.db
      .query("linkTokens")
      .filter((q) => q.eq(q.field("token"), args.token))
      .first();

    if (!linkToken) {
      return { status: "not_found" };
    }

    if (linkToken.used) {
      return { status: "used", usedAt: linkToken.usedAt };
    }

    if (linkToken.expiresAt < Date.now()) {
      return { status: "expired" };
    }

    return { status: "pending", expiresAt: linkToken.expiresAt };
  },
});

/**
 * Unlink a channel from a user's profile
 * Called from the app when user wants to disconnect a channel
 */
export const unlinkChannel = mutation({
  args: {
    userId: v.id("profiles"),
  },
  handler: async (ctx, args) => {
    const profile = await ctx.db.get(args.userId);
    if (!profile) {
      return { success: false, error: "Profile not found" };
    }

    if (!profile.channelType || !profile.channelId) {
      return { success: false, error: "Channel not linked" };
    }

    await ctx.db.patch(args.userId, {
      channelType: undefined,
      channelId: undefined,
      channelMetadata: undefined,
      updatedAt: Date.now(),
    });

    console.log(`[messaging] Unlinked channel from user ${args.userId}`);

    return { success: true };
  },
});

// =============================================================================
// MESSAGE LOGGING
// =============================================================================

/**
 * Log a message to the message history
 * Called by Clawdbot after sending/receiving messages
 */
export const log = mutation({
  args: {
    userId: v.id("profiles"),
    userMessage: v.optional(v.string()), // Inbound message from user
    assistantMessage: v.optional(v.string()), // Outbound message from Jones
    messageType: v.optional(
      v.union(
        v.literal("morning_briefing"),
        v.literal("post_workout"),
        v.literal("evening_review"),
        v.literal("weekly_summary"),
        v.literal("check_in_reminder"),
        v.literal("insight"),
        v.literal("reply"),
        v.literal("user_message")
      )
    ),
    channelType: v.optional(v.string()),
    channelId: v.optional(v.string()),
    channelMetadata: v.optional(v.any()),
    chunkCount: v.optional(v.number()),
  },
  handler: async (ctx, args) => {
    const now = Date.now();

    // Get user profile to determine channel if not provided
    let channelType = args.channelType;
    let channelId = args.channelId;
    let channelMetadata = args.channelMetadata;
    if (!channelType) {
      const profile = await ctx.db.get(args.userId);
      channelType = profile?.channelType;
      channelId = channelId ?? profile?.channelId;
      channelMetadata = channelMetadata ?? profile?.channelMetadata;
    }
    const resolvedChannelType = channelType ?? "unknown";

    // Log user message if provided
    if (args.userMessage) {
      await ctx.db.insert("messageHistory", {
        userId: args.userId,
        type: "user_message",
        content: args.userMessage,
        direction: "inbound",
        channelType: resolvedChannelType,
        channelId,
        channelMetadata,
        deliveredAt: now,
        createdAt: now,
      });
    }

    // Log assistant message if provided
    if (args.assistantMessage) {
      await ctx.db.insert("messageHistory", {
        userId: args.userId,
        type: args.messageType ?? "reply",
        content: args.assistantMessage,
        direction: "outbound",
        channelType: resolvedChannelType,
        channelId,
        channelMetadata,
        chunkCount: args.chunkCount,
        deliveredAt: now,
        createdAt: now,
      });
    }

    // Update user's last active timestamp
    await ctx.db.patch(args.userId, {
      lastActiveAt: now,
      status: "active",
      updatedAt: now,
    });

    return { success: true };
  },
});

/**
 * Get recent message history for a user
 */
export const getHistory = query({
  args: {
    userId: v.id("profiles"),
    limit: v.optional(v.number()),
  },
  handler: async (ctx, args) => {
    const limit = args.limit || 50;

    const messages = await ctx.db
      .query("messageHistory")
      .withIndex("by_user_time", (q) => q.eq("userId", args.userId))
      .order("desc")
      .take(limit);

    return messages.reverse(); // Return in chronological order
  },
});

// =============================================================================
// HELPERS
// =============================================================================

function generateRandomToken(): string {
  // Generate a URL-safe random token
  const chars = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789";
  let token = "";
  for (let i = 0; i < 8; i++) {
    token += chars.charAt(Math.floor(Math.random() * chars.length));
  }
  return token;
}
