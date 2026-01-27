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
declare global {
    namespace Express {
        interface Request {
            userId?: string;
        }
    }
}
export {};
