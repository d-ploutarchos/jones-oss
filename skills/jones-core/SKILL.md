---
name: jones-core
description: Core health data tools for Jones. Query sleep, recovery, workouts via MCP.
homepage: https://jones.fitness
---

# jones-core

Core skill for Jones health data access. Provides MCP tools to query your health metrics.

## Prerequisites

- Jones iOS app installed and syncing
- MCPorter configured with Jones MCP server
- Convex backend running (self-hosted or Jones Cloud)

## Setup

### Jones Cloud

```bash
mcporter config import https://jones.fitness/setup/<your-key>
```

### Self-Hosted

```bash
mcporter config add jones --url http://localhost:3001/mcp
```

## Available Tools

### `jones.get_health_summary`
Get a summary of recent health metrics.

```
mcporter call jones.get_health_summary days=7
```

### `jones.get_sleep`
Get sleep data for a date range.

```
mcporter call jones.get_sleep start=2026-01-20 end=2026-01-27
```

### `jones.get_workouts`
Get workout history.

```
mcporter call jones.get_workouts limit=10
```

### `jones.get_recovery`
Get recovery/readiness score.

```
mcporter call jones.get_recovery date=today
```

### `jones.get_strain`
Get strain/activity metrics.

```
mcporter call jones.get_strain date=today
```

## Example Usage in Clawdbot

Once configured, your Clawdbot can naturally access your health data:

> "How did I sleep last night?"
> "Am I recovered enough for a hard workout today?"
> "Show me my workout history this week"

The agent will use the Jones MCP tools automatically.

## Notes

- Data syncs from iPhone in background (no manual refresh needed)
- All times are in your local timezone
- Historical data depends on what Apple Health has available
