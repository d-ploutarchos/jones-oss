import { httpRouter } from "convex/server";
import { httpAction } from "./_generated/server";
import { webhook } from "./src/whoopWebhook";

/**
 * HTTP Routes
 *
 * Exposes HTTP endpoints for webhooks and external integrations.
 */

const http = httpRouter();

// Whoop webhook endpoint
// POST /webhooks/whoop
http.route({
  path: "/webhooks/whoop",
  method: "POST",
  handler: webhook,
});

// Health check endpoint
const healthCheck = httpAction(async () => {
  return new Response(JSON.stringify({ status: "ok", timestamp: Date.now() }), {
    status: 200,
    headers: { "Content-Type": "application/json" },
  });
});

http.route({
  path: "/health",
  method: "GET",
  handler: healthCheck,
});

export default http;
