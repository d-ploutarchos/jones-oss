# Jones Core

**Version:** 1.0.0  
**Author:** Jones Team  
**Description:** Core skill for Jones AI Coach - provides access to health data via MCP

---

## Overview

This skill connects the Clawdbot agent to Jones health data through the MCP server. It provides read-only access to user health metrics, workout history, sleep data, and recovery insights.

## MCP Connection

The skill connects to the Jones MCP server which exposes health data from Convex:

- **Server URL:** `https://jones-mcp.fly.dev` (or your deployment URL)
- **Transport:** SSE
- **Authentication:** Bearer token (configured via `MCP_AUTH_TOKEN` env var)

## Available Tools

### Data Access Tools

All tools require a `userId` parameter (Convex profile ID).

1. **metrics.getOvernightSummary**
   - Get sleep, HRV, and RHR metrics with 7-day baselines
   - Parameters: `userId` (required), `date` (optional, defaults to today)
   - Returns: sleep hours, quality, HRV metrics, heart rate data

2. **metrics.getReadinessScore**
   - Get recovery/readiness score (0-100) with training guidance
   - Parameters: `userId` (required), `date` (optional)
   - Returns: score, level (peak/good/moderate/low/recovery), suggestion

3. **metrics.getRecentActivity**
   - Get workout and sleep history over past N days
   - Parameters: `userId` (required), `days` (optional, default 7)
   - Returns: workout count, minutes, breakdown by type, sleep averages

4. **metrics.getTodayStatus**
   - Get today's dashboard status (3-ring view)
   - Parameters: `userId` (required)
   - Returns: recovery/sleep/strain scores, training recommendation, ghost plan

5. **profile.getBasics**
   - Get user profile information
   - Parameters: `userId` (required)
   - Returns: name, timezone, primary goal, connected devices

6. **metrics.getWorkoutDetails**
   - Get detailed workout metrics including HR zones
   - Parameters: `userId` (required), `workoutLogId` (required)
   - Returns: workout type, duration, cardio metrics, HR zone breakdown

## System Prompt

The agent should:
- **Understand health data:** Read sleep, workout, and recovery metrics
- **Respect privacy:** Never share raw health data externally or with other users
- **Be supportive:** Encourage progress, adapt to setbacks
- **Be concise:** Focus on actionable insights
- **Know limitations:** Don't diagnose medical conditions, suggest users consult professionals when needed

## Message Format

Keep messages:
- **Short and scannable** (use bullet points when appropriate)
- **Actionable** (specific next steps, not generic advice)
- **Personal** (reference their history and progress)
- **Positive** (frame setbacks as learning opportunities)

## Example Usage

```markdown
**Morning Check-In Example:**

🌅 Morning, Sarah!

Sleep: 7h 20m (quality: 84%)
Recovery: 78% → Ready for moderate training
HRV: 62ms (↑ 8% from baseline)

Today's focus: Medium-intensity workout (Zone 2-3)
Optional: 30-min walk or light strength session

Your streak: 4 days of solid recovery 🔥
```

## Configuration

### Environment Variables

- `MCP_AUTH_TOKEN` - Bearer token for MCP server authentication (required)
- `CONVEX_URL` - Convex deployment URL (for direct Convex access if needed)

### MCP Server Config

Configure the MCP server connection in your Clawdbot skill config:

```json
{
  "mcpServers": {
    "jones-coach": {
      "url": "https://jones-mcp.fly.dev",
      "transport": "sse",
      "auth": {
        "type": "bearer",
        "token": "${MCP_AUTH_TOKEN}"
      }
    }
  }
}
```

## Dependencies

- **MCP Server:** apps/mcp-server (Jones MCP Server)
- **Convex Backend:** Convex deployment with health data tables
- **User Authentication:** Assumes users are authenticated and userId is available

## Notes

- This is a **read-only** skill - no mutations or data writes
- All timestamps are in the user's configured timezone
- Data freshness depends on user's wearable sync frequency
- Health insights are informational, not medical advice

## Support

For issues or feature requests, open an issue on the Jones OSS repo.
