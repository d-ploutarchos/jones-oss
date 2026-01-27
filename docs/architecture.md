# Jones Architecture

## Overview

Jones is designed as a modular upgrade for Clawdbot, not a standalone app.

```
┌──────────────────────────────────────────────────────────────────┐
│                         USER'S DEVICES                            │
├──────────────────────────────────────────────────────────────────┤
│                                                                   │
│   ┌─────────────┐                           ┌─────────────┐      │
│   │   iPhone    │                           │  Computer   │      │
│   │  (iOS App)  │                           │ (Clawdbot)  │      │
│   └──────┬──────┘                           └──────┬──────┘      │
│          │                                         │              │
└──────────│─────────────────────────────────────────│──────────────┘
           │                                         │
           │ Apple Health                            │ MCPorter
           │ data sync                               │
           ▼                                         ▼
┌──────────────────────┐                   ┌──────────────────────┐
│       Convex         │◀──────────────────│    MCP Server        │
│   (Data Backend)     │   queries data    │   (Tools Layer)      │
│                      │                   │                      │
│  - User profiles     │                   │  - get_health_summary│
│  - Health metrics    │                   │  - get_sleep         │
│  - Workout history   │                   │  - get_workouts      │
│  - Sync state        │                   │  - get_recovery      │
│                      │                   │  - integrations      │
└──────────────────────┘                   └──────────────────────┘
```

## Components

### iOS App (`apps/ios/`)

**Purpose:** Sync engine for Apple Health data.

**Responsibilities:**
- Authenticate user
- Request Apple Health permissions
- Sync health data to Convex (foreground + background)
- Display health dashboard (optional, mostly runs in background)

**Does NOT:**
- Handle chat/messaging (that's Clawdbot's job)
- Run AI inference (that's Clawdbot's job)
- Store data locally long-term (Convex is source of truth)

### Convex Backend (`packages/convex/`)

**Purpose:** Store and serve health data.

**Schema (simplified):**
```typescript
// users
{ userId, email, createdAt, settings }

// healthMetrics
{ userId, date, sleep, recovery, strain, hrv, ... }

// workouts
{ userId, date, type, duration, calories, details, ... }

// syncState
{ userId, lastSync, syncStatus }
```

**Functions:**
- `health.getSummary(userId, days)`
- `health.getSleep(userId, startDate, endDate)`
- `health.getWorkouts(userId, limit)`
- `health.ingestData(userId, healthData)` — called by iOS app
- `users.create()`, `users.get()`, etc.

### MCP Server (`apps/mcp-server/`)

**Purpose:** Expose Convex data as MCP tools for Clawdbot.

**Tools:**
- `jones.get_health_summary` — Overview of recent health
- `jones.get_sleep` — Sleep data for date range
- `jones.get_workouts` — Workout history
- `jones.get_recovery` — Recovery/readiness score
- `jones.get_strain` — Activity/strain metrics

**Authentication:**
- Self-hosted: Convex deployment URL in config
- Jones Cloud: API key tied to user account

### Skills (`skills/`)

**Purpose:** Pre-built prompts, cron jobs, and behaviors for Clawdbot.

| Skill | Purpose |
|-------|---------|
| jones-core | MCP connection, basic health queries |
| jones-coach | Coaching personality, workout suggestions |
| jones-checkins | Automated morning/post-workout/weekly check-ins |
| jones-integrations | Hevy, Strava, etc. |

## Data Flow

### Initial Setup
```
1. User installs iOS app
2. User grants Apple Health permissions
3. App creates user in Convex
4. Initial health data sync (may take a few minutes)
5. User configures MCPorter with Jones MCP server
6. User installs Jones skills in Clawdbot workspace
7. Done — Clawdbot can now query health data
```

### Ongoing Sync
```
1. iOS app runs background sync (every ~15 min when possible)
2. New health data pushed to Convex
3. Convex updates user's healthMetrics
4. Next time Clawdbot queries, it gets fresh data
```

### Query Flow
```
1. User asks Clawdbot: "How did I sleep?"
2. Clawdbot (via MCPorter) calls jones.get_sleep
3. MCP Server queries Convex
4. Data returned to Clawdbot
5. Clawdbot formats response for user
```

## Security Model

- **Health data never touches LLM providers** — only the query results
- **Self-hosted:** Data stays on your Convex deployment
- **Jones Cloud:** Isolated per-user Convex environments
- **iOS App ↔ Convex:** Authenticated via user token
- **MCP Server ↔ Convex:** Server-side auth (deployment secret)
