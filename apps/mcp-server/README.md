# Jones Coach MCP Server

Data-only MCP server for Clawdbot agent integration via MCPorter.

## Overview

This MCP server provides read-only access to user health metrics from Convex. It exposes tools for reading sleep, workout, recovery, and profile data.

## Available Tools

| Tool | Description |
|------|-------------|
| `metrics.getOvernightSummary` | Sleep, HRV, RHR with 7-day baselines |
| `metrics.getReadinessScore` | Recovery score and training suggestion |
| `metrics.getRecentActivity` | Workout and sleep history |
| `metrics.getTodayStatus` | Dashboard rings and ghost plan |
| `profile.getBasics` | User profile (name, timezone, goals) |
| `metrics.getWorkoutDetails` | Detailed workout metrics with HR zones |

## Setup

```bash
npm install
npm run build
```

## Environment Variables

```
CONVEX_URL=https://your-deployment.convex.cloud
MCP_AUTH_TOKEN=your-secure-random-token
PORT=3000  # Optional, defaults to 3000
```

Generate a secure auth token:
```bash
openssl rand -hex 32
```

## Running

```bash
npm start
```

For development with auto-reload:
```bash
npm run dev
```

## Authentication

All MCP endpoints (`/sse` and `/messages`) require bearer token authentication. Include the token in the Authorization header:

```
Authorization: Bearer <MCP_AUTH_TOKEN>
```

The `/health` endpoint is public (no auth required).

## Usage with MCPorter (Clawdbot)

Configure MCPorter to connect to this server in your Clawdbot skill:

**skill.json:**
```json
{
  "mcpServers": {
    "jones-coach": {
      "url": "https://your-mcp-server.fly.dev",
      "transport": "sse",
      "auth": {
        "type": "bearer",
        "token": "${MCP_AUTH_TOKEN}"
      }
    }
  }
}
```

**SKILL.md:**
```markdown
## MCP Tools Available

- `metrics.getOvernightSummary` - Get sleep and recovery metrics
- `metrics.getReadinessScore` - Get readiness score and training guidance
- `metrics.getRecentActivity` - Get workout/sleep history
- `metrics.getTodayStatus` - Get today's dashboard status
- `profile.getBasics` - Get user profile basics
- `metrics.getWorkoutDetails` - Get detailed workout metrics

All tools require a `userId` parameter (Convex profile ID).
```

## Architecture

```
Clawdbot Agent → MCPorter → MCP Server (HTTP/SSE) → Convex
```

The agent uses MCP tools via MCPorter to read health data from Convex. Message delivery is handled by Clawdbot's native channel system (not through this server).

## Deployment (Fly.io)

```bash
fly deploy
```

Make sure to set secrets:
```bash
fly secrets set CONVEX_URL=https://your-deployment.convex.cloud
fly secrets set MCP_AUTH_TOKEN=$(openssl rand -hex 32)
```

## Health Check

```bash
curl http://localhost:3000/health
```

Returns:
```json
{
  "status": "ok",
  "service": "jones-coach-mcp",
  "timestamp": "2024-01-27T12:00:00.000Z",
  "activeSessions": 2
}
```
