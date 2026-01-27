/**
 * Jones Coach MCP Server (HTTP/SSE)
 *
 * HTTP-based MCP server for Clawdbot agent integration via MCPorter.
 * Provides data tools for metrics and profile information.
 *
 * Endpoints:
 *   GET  /sse      - SSE connection for MCP protocol (requires auth)
 *   POST /messages - JSON-RPC message handling (requires auth)
 *   GET  /health   - Health check (no auth)
 *
 * Authentication:
 *   Requires bearer token in Authorization header matching MCP_AUTH_TOKEN env var
 *   or a valid Convex API key.
 */
import express from "express";
import { Server } from "@modelcontextprotocol/sdk/server/index.js";
import { SSEServerTransport } from "@modelcontextprotocol/sdk/server/sse.js";
import { CallToolRequestSchema, ListToolsRequestSchema, } from "@modelcontextprotocol/sdk/types.js";
import { ConvexHttpClient } from "convex/browser";
// Initialize Convex client
const convexUrl = process.env.CONVEX_URL;
if (!convexUrl) {
    console.error("CONVEX_URL environment variable is required");
    process.exit(1);
}
const mcpAuthToken = process.env.MCP_AUTH_TOKEN;
const convex = new ConvexHttpClient(convexUrl);
// =============================================================================
// AUTH MIDDLEWARE
// =============================================================================
async function requireAuth(req, res, next) {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
        return res.status(401).json({ error: "Missing or invalid Authorization header" });
    }
    const token = authHeader.substring(7); // Remove "Bearer " prefix
    if (mcpAuthToken && token === mcpAuthToken) {
        return next();
    }
    try {
        const result = await convex.query("src/connect:validateApiKey", { apiKey: token });
        if (!result.valid) {
            return res.status(403).json({ error: result.error });
        }
        req.userId = result.userId;
        await convex.mutation("src/connect:updateApiKeyLastUsed", { apiKey: token });
        return next();
    }
    catch (error) {
        console.error("Auth validation failed", error);
        return res.status(500).json({ error: "Authentication validation failed" });
    }
}
// =============================================================================
// TOOL DEFINITIONS (Data-Only)
// =============================================================================
const TOOLS = [
    {
        name: "metrics.getOvernightSummary",
        description: "Get overnight health summary for a user including sleep, HRV, and RHR metrics. " +
            "Returns sleepHours, sleepQuality, hrvMs, hrvDeltaPct (vs 7-day baseline), " +
            "rhrBpm, rhrStatus, and dataCompleteness.",
        inputSchema: {
            type: "object",
            properties: {
                userId: {
                    type: "string",
                    description: "The user's Convex profile ID (optional when using API key auth)",
                },
                date: {
                    type: "string",
                    description: "ISO date string (YYYY-MM-DD). Defaults to today.",
                },
            },
            required: [],
        },
    },
    {
        name: "metrics.getReadinessScore",
        description: "Get readiness/recovery score for a user. " +
            "Returns score (0-100), level (peak/good/moderate/low/recovery), " +
            "and training suggestion.",
        inputSchema: {
            type: "object",
            properties: {
                userId: {
                    type: "string",
                    description: "The user's Convex profile ID (optional when using API key auth)",
                },
                date: {
                    type: "string",
                    description: "ISO date string (YYYY-MM-DD). Defaults to today.",
                },
            },
            required: [],
        },
    },
    {
        name: "metrics.getRecentActivity",
        description: "Get recent workout and sleep activity for a user over the past N days. " +
            "Returns workout count, total minutes, breakdown by type, and sleep averages.",
        inputSchema: {
            type: "object",
            properties: {
                userId: {
                    type: "string",
                    description: "The user's Convex profile ID (optional when using API key auth)",
                },
                days: {
                    type: "number",
                    description: "Number of days to look back. Defaults to 7.",
                },
            },
            required: [],
        },
    },
    {
        name: "metrics.getTodayStatus",
        description: "Get today's dashboard status for a user. " +
            "Returns the three ring scores (recovery, sleep, strain), " +
            "training recommendation, and ghost plan.",
        inputSchema: {
            type: "object",
            properties: {
                userId: {
                    type: "string",
                    description: "The user's Convex profile ID (optional when using API key auth)",
                },
            },
            required: [],
        },
    },
    {
        name: "profile.getBasics",
        description: "Get basic profile information for a user. " +
            "Returns name, timezone, primary goal, and connected devices.",
        inputSchema: {
            type: "object",
            properties: {
                userId: {
                    type: "string",
                    description: "The user's Convex profile ID (optional when using API key auth)",
                },
            },
            required: [],
        },
    },
    {
        name: "metrics.getWorkoutDetails",
        description: "Get detailed information about a specific workout including heart rate zone breakdown. " +
            "Returns workout type, duration, cardio metrics (distance, avgHR, maxHR, calories, pace), " +
            "and time spent in each HR zone (Zone 1-5 with labels and minutes).",
        inputSchema: {
            type: "object",
            properties: {
                userId: {
                    type: "string",
                    description: "The user's Convex profile ID (optional when using API key auth)",
                },
                workoutLogId: {
                    type: "string",
                    description: "The workout log ID (from workout_completed event or getRecentActivity)",
                },
            },
            required: ["workoutLogId"],
        },
    },
];
// =============================================================================
// MCP SERVER SETUP
// =============================================================================
// Create MCP server instance with optional default userId from auth
function createMCPServer(defaultUserId) {
    // Helper to get userId from args or default to authenticated user
    const getUserId = (args) => {
        if (args?.userId)
            return args.userId;
        if (defaultUserId)
            return defaultUserId;
        throw new Error("userId is required (not authenticated with API key)");
    };
    const server = new Server({
        name: "jones-coach-mcp",
        version: "1.0.0",
    }, {
        capabilities: {
            tools: {},
        },
    });
    // List available tools
    server.setRequestHandler(ListToolsRequestSchema, async () => {
        return { tools: TOOLS };
    });
    // Handle tool calls
    server.setRequestHandler(CallToolRequestSchema, async (request) => {
        const { name, arguments: args } = request.params;
        try {
            switch (name) {
                case "metrics.getOvernightSummary": {
                    const result = await convex.query("src/metrics:getOvernightSummary", {
                        userId: getUserId(args),
                        date: args?.date,
                    });
                    return {
                        content: [{ type: "text", text: JSON.stringify(result, null, 2) }],
                    };
                }
                case "metrics.getReadinessScore": {
                    const result = await convex.query("src/metrics:getReadinessScore", {
                        userId: getUserId(args),
                        date: args?.date,
                    });
                    return {
                        content: [{ type: "text", text: JSON.stringify(result, null, 2) }],
                    };
                }
                case "metrics.getRecentActivity": {
                    const result = await convex.query("src/metrics:getRecentActivity", {
                        userId: getUserId(args),
                        days: args?.days,
                    });
                    return {
                        content: [{ type: "text", text: JSON.stringify(result, null, 2) }],
                    };
                }
                case "metrics.getTodayStatus": {
                    const result = await convex.query("src/metrics:getTodayStatus", {
                        userId: getUserId(args),
                    });
                    return {
                        content: [{ type: "text", text: JSON.stringify(result, null, 2) }],
                    };
                }
                case "profile.getBasics": {
                    const profile = await convex.query("src/profiles:getByUserId", {
                        userId: getUserId(args),
                    });
                    if (!profile) {
                        return {
                            content: [{ type: "text", text: "Profile not found" }],
                            isError: true,
                        };
                    }
                    // Return only safe, non-sensitive fields
                    const basics = {
                        name: profile.name,
                        timezone: profile.timezone,
                        primaryGoal: profile.primaryGoal,
                        goals: profile.goals,
                        units: profile.units,
                        status: profile.status,
                        lastActiveAt: profile.lastActiveAt,
                    };
                    return {
                        content: [{ type: "text", text: JSON.stringify(basics, null, 2) }],
                    };
                }
                case "metrics.getWorkoutDetails": {
                    const result = await convex.query("src/metrics:getWorkoutDetails", {
                        userId: getUserId(args),
                        workoutLogId: args?.workoutLogId,
                    });
                    if (!result) {
                        return {
                            content: [{ type: "text", text: "Workout not found or access denied" }],
                            isError: true,
                        };
                    }
                    return {
                        content: [{ type: "text", text: JSON.stringify(result, null, 2) }],
                    };
                }
                default:
                    return {
                        content: [{ type: "text", text: `Unknown tool: ${name}` }],
                        isError: true,
                    };
            }
        }
        catch (error) {
            const message = error instanceof Error ? error.message : String(error);
            return {
                content: [{ type: "text", text: `Error: ${message}` }],
                isError: true,
            };
        }
    });
    return server;
}
// =============================================================================
// DIRECT TOOL CALL HANDLER (stateless, for REST API)
// =============================================================================
async function callToolDirect(name, args) {
    try {
        switch (name) {
            case "metrics.getOvernightSummary": {
                const result = await convex.query("src/metrics:getOvernightSummary", {
                    userId: args?.userId,
                    date: args?.date,
                });
                return { content: JSON.stringify(result, null, 2) };
            }
            case "metrics.getReadinessScore": {
                const result = await convex.query("src/metrics:getReadinessScore", {
                    userId: args?.userId,
                    date: args?.date,
                });
                return { content: JSON.stringify(result, null, 2) };
            }
            case "metrics.getRecentActivity": {
                const result = await convex.query("src/metrics:getRecentActivity", {
                    userId: args?.userId,
                    days: args?.days,
                });
                return { content: JSON.stringify(result, null, 2) };
            }
            case "metrics.getTodayStatus": {
                const result = await convex.query("src/metrics:getTodayStatus", {
                    userId: args?.userId,
                });
                return { content: JSON.stringify(result, null, 2) };
            }
            case "profile.getBasics": {
                const profile = await convex.query("src/profiles:getByUserId", {
                    userId: args?.userId,
                });
                if (!profile) {
                    return { content: "Profile not found", isError: true };
                }
                const basics = {
                    name: profile.name,
                    timezone: profile.timezone,
                    primaryGoal: profile.primaryGoal,
                    goals: profile.goals,
                    units: profile.units,
                    status: profile.status,
                    lastActiveAt: profile.lastActiveAt,
                };
                return { content: JSON.stringify(basics, null, 2) };
            }
            case "metrics.getWorkoutDetails": {
                const result = await convex.query("src/metrics:getWorkoutDetails", {
                    userId: args?.userId,
                    workoutLogId: args?.workoutLogId,
                });
                if (!result) {
                    return { content: "Workout not found or access denied", isError: true };
                }
                return { content: JSON.stringify(result, null, 2) };
            }
            default:
                return { content: `Unknown tool: ${name}`, isError: true };
        }
    }
    catch (error) {
        const message = error instanceof Error ? error.message : String(error);
        return { content: `Error: ${message}`, isError: true };
    }
}
// =============================================================================
// HTTP SERVER WITH SSE TRANSPORT
// =============================================================================
const app = express();
// Note: Do NOT use express.json() globally - the MCP SDK's handlePostMessage
// reads the raw body itself. Using express.json() would consume the body first.
// Session storage for active SSE connections
const sessions = new Map();
// Health check endpoint
app.get("/health", (req, res) => {
    res.json({
        status: "ok",
        service: "jones-coach-mcp",
        timestamp: new Date().toISOString(),
        activeSessions: sessions.size,
    });
});
// =============================================================================
// REST API ENDPOINTS (stateless, for direct tool calls)
// =============================================================================
// List available tools
app.get("/api/tools", requireAuth, (req, res) => {
    res.json({ tools: TOOLS });
});
// Call a tool directly (stateless)
app.post("/api/call", requireAuth, express.json(), async (req, res) => {
    const { tool, args } = req.body;
    if (!tool) {
        return res.status(400).json({ error: "Missing 'tool' in request body" });
    }
    const result = await callToolDirect(tool, args || {});
    if (result.isError) {
        return res.status(400).json({ error: result.content });
    }
    try {
        res.json({ result: JSON.parse(result.content) });
    }
    catch {
        res.json({ result: result.content });
    }
});
// SSE connection endpoint - establishes MCP connection
app.get("/sse", requireAuth, async (req, res) => {
    console.log(`[MCP] New SSE connection request (userId: ${req.userId || "none"})`);
    // Create a new MCP server instance for this connection with the authenticated user
    const server = createMCPServer(req.userId);
    // Create SSE transport
    const transport = new SSEServerTransport("/messages", res);
    // Store session
    sessions.set(transport.sessionId, { transport, server });
    console.log(`[MCP] Session ${transport.sessionId} created, active sessions: ${sessions.size}`);
    // Clean up on disconnect
    res.on("close", () => {
        console.log(`[MCP] Session ${transport.sessionId} closed`);
        sessions.delete(transport.sessionId);
    });
    // Connect MCP server to transport
    try {
        await server.connect(transport);
        console.log(`[MCP] Session ${transport.sessionId} connected`);
    }
    catch (error) {
        console.error(`[MCP] Failed to connect session ${transport.sessionId}:`, error);
        sessions.delete(transport.sessionId);
    }
});
// Message handling endpoint - receives JSON-RPC messages
app.post("/messages", requireAuth, async (req, res) => {
    const sessionId = req.query.sessionId;
    if (!sessionId) {
        return res.status(400).json({ error: "sessionId query parameter required" });
    }
    const session = sessions.get(sessionId);
    if (!session) {
        return res.status(404).json({ error: "Session not found" });
    }
    try {
        await session.transport.handlePostMessage(req, res);
    }
    catch (error) {
        console.error(`[MCP] Error handling message for session ${sessionId}:`, error);
        res.status(500).json({ error: "Internal server error" });
    }
});
// =============================================================================
// STARTUP
// =============================================================================
const port = process.env.PORT || 3000;
app.listen(port, () => {
    console.log(`Jones Coach MCP Server running on port ${port}`);
    console.log(`  MCP SSE endpoint: http://localhost:${port}/sse`);
    console.log(`  MCP Messages endpoint: http://localhost:${port}/messages`);
    console.log(`  REST API tools: http://localhost:${port}/api/tools`);
    console.log(`  REST API call: http://localhost:${port}/api/call`);
    console.log(`  Health check: http://localhost:${port}/health`);
});
