import { mutation, query } from "../_generated/server";
import { v } from "convex/values";

/**
 * Cloud Connect - Clawdbot Integration
 *
 * Handles connection flow between Jones iOS app and Clawdbot:
 * 1. Generate short-lived connect token
 * 2. Validate token and exchange for long-lived API key
 * 3. API key validation for MCP requests
 * 4. API key revocation
 */

// =============================================================================
// MUTATIONS
// =============================================================================

/**
 * Generate a short-lived connect token for Clawdbot connection flow
 * Called from iOS app when user taps "Connect to Clawdbot"
 */
export const generateConnectToken = mutation({
  args: {},
  handler: async (ctx) => {
    const identity = await ctx.auth.getUserIdentity();
    if (!identity) {
      throw new Error("Not authenticated");
    }

    // Extract the subject (user ID) from tokenIdentifier
    // Convex returns "issuer|subject" format, but iOS stores just the subject
    const tokenIdentifier = identity.tokenIdentifier;
    const subject = tokenIdentifier.includes("|") 
      ? tokenIdentifier.split("|")[1] 
      : tokenIdentifier;

    // Get user profile - try both formats for compatibility
    let profile = await ctx.db
      .query("profiles")
      .withIndex("by_tokenIdentifier", (q) =>
        q.eq("tokenIdentifier", subject)
      )
      .first();
    
    // Fallback to full tokenIdentifier if not found
    if (!profile) {
      profile = await ctx.db
        .query("profiles")
        .withIndex("by_tokenIdentifier", (q) =>
          q.eq("tokenIdentifier", tokenIdentifier)
        )
        .first();
    }

    if (!profile) {
      throw new Error("Profile not found");
    }

    // For now, just check profile exists
    // TODO: Add subscription check when billing is implemented
    // if (!profile.subscriptionActive) {
    //   throw new Error("Active subscription required");
    // }

    // Generate random token (base64 encoded random bytes)
    const tokenBytes = new Uint8Array(32);
    crypto.getRandomValues(tokenBytes);
    const token = btoa(String.fromCharCode(...tokenBytes))
      .replace(/\+/g, "-")
      .replace(/\//g, "_")
      .replace(/=/g, "");

    // Store in linkTokens table (reuse existing table structure)
    const expiresAt = Date.now() + 3600 * 1000; // 1 hour
    await ctx.db.insert("linkTokens", {
      userId: profile._id,
      token,
      channelType: "clawdbot",
      channelMetadata: {
        type: "connect_token",
        email: identity.email,
      },
      used: false,
      expiresAt,
      createdAt: Date.now(),
    });

    return {
      token,
      expiresAt,
    };
  },
});

/**
 * Validate connect token and exchange for long-lived API key
 * Called by Clawdbot when user pastes the /jones connect command
 */
export const validateAndExchangeToken = mutation({
  args: {
    token: v.string(),
  },
  handler: async (ctx, args) => {
    // Look up token
    const tokenRecord = await ctx.db
      .query("linkTokens")
      .withIndex("by_token", (q) => q.eq("token", args.token))
      .first();

    if (!tokenRecord) {
      return {
        valid: false,
        error: "Invalid token",
      };
    }

    // Check if expired
    if (Date.now() > tokenRecord.expiresAt) {
      return {
        valid: false,
        error: "Token expired",
      };
    }

    // Check if already used
    if (tokenRecord.used) {
      return {
        valid: false,
        error: "Token already used",
      };
    }

    // Check if it's a connect token
    if (
      tokenRecord.channelType !== "clawdbot" ||
      tokenRecord.channelMetadata?.type !== "connect_token"
    ) {
      return {
        valid: false,
        error: "Invalid token type",
      };
    }

    // Mark token as used
    await ctx.db.patch(tokenRecord._id, {
      used: true,
      usedAt: Date.now(),
    });

    // Generate long-lived API key
    const apiKeyBytes = new Uint8Array(48);
    crypto.getRandomValues(apiKeyBytes);
    const apiKey =
      "jones_" +
      btoa(String.fromCharCode(...apiKeyBytes))
        .replace(/\+/g, "-")
        .replace(/\//g, "_")
        .replace(/=/g, "");

    // Store API key
    await ctx.db.insert("apiKeys", {
      userId: tokenRecord.userId,
      key: apiKey,
      name: "Clawdbot connection",
      createdAt: Date.now(),
    });

    // Get user profile for email
    const profile = await ctx.db.get(tokenRecord.userId);

    // Get MCP URL from environment (default to production)
    const mcpUrl =
      process.env.MCP_SERVER_URL || "https://mcp.jones.fitness";

    return {
      valid: true,
      apiKey,
      userId: tokenRecord.userId,
      mcpUrl,
      userEmail: profile?.email,
    };
  },
});

/**
 * Validate API key for MCP requests
 * Called by MCP server on every request
 */
export const validateApiKey = query({
  args: {
    apiKey: v.string(),
  },
  handler: async (ctx, args) => {
    // Look up API key
    const keyRecord = await ctx.db
      .query("apiKeys")
      .withIndex("by_key", (q) => q.eq("key", args.apiKey))
      .first();

    if (!keyRecord) {
      return {
        valid: false,
        error: "Invalid API key",
      };
    }

    // Check if revoked
    if (keyRecord.revokedAt) {
      return {
        valid: false,
        error: "API key has been revoked",
      };
    }

    // Update last used timestamp
    // Note: We can't do this in a query, so the MCP server should call
    // updateLastUsed mutation separately (or we convert this to an action)
    // For now, just return valid

    return {
      valid: true,
      userId: keyRecord.userId,
    };
  },
});

/**
 * Update last used timestamp for API key
 * Called by MCP server after successful validation
 */
export const updateApiKeyLastUsed = mutation({
  args: {
    apiKey: v.string(),
  },
  handler: async (ctx, args) => {
    const keyRecord = await ctx.db
      .query("apiKeys")
      .withIndex("by_key", (q) => q.eq("key", args.apiKey))
      .first();

    if (keyRecord && !keyRecord.revokedAt) {
      await ctx.db.patch(keyRecord._id, {
        lastUsedAt: Date.now(),
      });
    }
  },
});

/**
 * Revoke an API key
 * Called from Jones app settings or by user request
 */
export const revokeApiKey = mutation({
  args: {
    apiKey: v.string(),
  },
  handler: async (ctx, args) => {
    const identity = await ctx.auth.getUserIdentity();
    if (!identity) {
      throw new Error("Not authenticated");
    }

    // Get user profile
    const profile = await ctx.db
      .query("profiles")
      .withIndex("by_tokenIdentifier", (q) =>
        q.eq("tokenIdentifier", identity.tokenIdentifier)
      )
      .first();

    if (!profile) {
      throw new Error("Profile not found");
    }

    // Look up API key
    const keyRecord = await ctx.db
      .query("apiKeys")
      .withIndex("by_key", (q) => q.eq("key", args.apiKey))
      .first();

    if (!keyRecord) {
      throw new Error("API key not found");
    }

    // Verify ownership
    if (keyRecord.userId !== profile._id) {
      throw new Error("Not authorized to revoke this API key");
    }

    // Revoke it
    await ctx.db.patch(keyRecord._id, {
      revokedAt: Date.now(),
    });

    return { success: true };
  },
});

/**
 * List API keys for current user
 * For settings UI
 */
export const listApiKeys = query({
  args: {},
  handler: async (ctx) => {
    const identity = await ctx.auth.getUserIdentity();
    if (!identity) {
      return [];
    }

    const profile = await ctx.db
      .query("profiles")
      .withIndex("by_tokenIdentifier", (q) =>
        q.eq("tokenIdentifier", identity.tokenIdentifier)
      )
      .first();

    if (!profile) {
      return [];
    }

    const keys = await ctx.db
      .query("apiKeys")
      .withIndex("by_user", (q) => q.eq("userId", profile._id))
      .collect();

    // Don't return actual key values, just metadata
    return keys.map((key) => ({
      id: key._id,
      name: key.name,
      createdAt: key.createdAt,
      lastUsedAt: key.lastUsedAt,
      revokedAt: key.revokedAt,
      // Return partial key for identification (last 8 chars)
      keyPreview: key.key.slice(-8),
    }));
  },
});
