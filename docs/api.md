# MCP Tools Reference

Jones exposes the following tools via MCP.

## Authentication

### Self-Hosted
Configure MCPorter with your MCP server URL:
```bash
mcporter config add jones --url http://localhost:3001/mcp
```

### Jones Cloud
```bash
mcporter config import https://jones.fitness/setup/<your-key>
```

---

## Tools

### `jones.get_health_summary`

Get an overview of recent health metrics.

**Parameters:**
| Name | Type | Required | Description |
|------|------|----------|-------------|
| days | number | No | Number of days to summarize (default: 7) |

**Returns:**
```json
{
  "avgSleep": 7.2,
  "avgRecovery": 72,
  "avgStrain": 12.4,
  "workoutCount": 4,
  "trend": "improving"
}
```

---

### `jones.get_sleep`

Get detailed sleep data.

**Parameters:**
| Name | Type | Required | Description |
|------|------|----------|-------------|
| start | string | No | Start date (ISO format, default: 7 days ago) |
| end | string | No | End date (ISO format, default: today) |

**Returns:**
```json
{
  "nights": [
    {
      "date": "2026-01-26",
      "duration": 7.5,
      "quality": "good",
      "deepSleep": 1.8,
      "remSleep": 2.1,
      "awakeTime": 0.3
    }
  ]
}
```

---

### `jones.get_workouts`

Get workout history.

**Parameters:**
| Name | Type | Required | Description |
|------|------|----------|-------------|
| limit | number | No | Max workouts to return (default: 10) |
| type | string | No | Filter by workout type |

**Returns:**
```json
{
  "workouts": [
    {
      "date": "2026-01-26",
      "type": "strength",
      "duration": 65,
      "calories": 420,
      "details": "Push day - chest, shoulders, triceps"
    }
  ]
}
```

---

### `jones.get_recovery`

Get recovery/readiness score.

**Parameters:**
| Name | Type | Required | Description |
|------|------|----------|-------------|
| date | string | No | Date to check (default: today) |

**Returns:**
```json
{
  "date": "2026-01-27",
  "score": 78,
  "status": "recovered",
  "factors": {
    "sleep": "good",
    "hrv": "above_baseline",
    "rhr": "normal"
  },
  "recommendation": "Good day for high intensity"
}
```

---

### `jones.get_strain`

Get strain/activity metrics.

**Parameters:**
| Name | Type | Required | Description |
|------|------|----------|-------------|
| date | string | No | Date to check (default: today) |

**Returns:**
```json
{
  "date": "2026-01-27",
  "score": 12.4,
  "activeCalories": 580,
  "steps": 8432,
  "breakdown": {
    "workout": 8.2,
    "daily": 4.2
  }
}
```

---

## Error Handling

All tools return errors in this format:
```json
{
  "error": "No health data available for this date range",
  "code": "NO_DATA"
}
```

Common error codes:
- `NO_DATA` — No data for the requested range
- `AUTH_FAILED` — Invalid or expired credentials
- `SYNC_PENDING` — Data is still syncing, try again later
