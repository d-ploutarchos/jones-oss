# Jones Integrations

**Version:** 1.0.0  
**Author:** Jones Team  
**Description:** Integration guides for Whoop and Apple Health wearables

---

## Overview

This skill documents how Jones integrates with health wearables and data sources. Currently supported:
- **Whoop** - Primary recovery and strain tracking
- **Apple Health** - iOS HealthKit integration for workouts and sleep

Future integrations: Oura, Garmin, Terra

---

## Whoop Integration

### Overview

Whoop provides high-quality recovery metrics (HRV, RHR, sleep) and strain tracking. Jones uses Whoop's webhook system to receive real-time data.

### Setup

**1. Whoop Developer Account**
- Register at https://developer.whoop.com
- Create an app and obtain:
  - Client ID
  - Client Secret
  - Webhook secret

**2. OAuth Flow**
- User authorizes Jones to access their Whoop data
- Jones stores access/refresh tokens in Convex `profiles.whoopIntegration`

**3. Webhook Registration**
- Jones registers for webhook events:
  - `recovery.updated` - New recovery score
  - `sleep.updated` - Sleep session completed
  - `workout.updated` - Workout recorded
  - `cycle.updated` - Daily cycle (24hr period) completed

**4. Data Ingestion**
- Webhooks hit `/webhooks/whoop` (Convex HTTP endpoint)
- Validated with HMAC signature
- Data saved to Convex tables:
  - `sleepLogs`
  - `workoutLogs`
  - `healthSnapshots`

### Data Mapping

**Whoop → Convex:**

| Whoop Field | Convex Field | Notes |
|-------------|--------------|-------|
| `recovery.score` | `healthSnapshots.readinessScore` | 0-100 |
| `recovery.hrv.rmssd` | `healthSnapshots.hrvMs` | HRV in milliseconds |
| `recovery.resting_heart_rate` | `healthSnapshots.rhrBpm` | RHR in BPM |
| `sleep.score` | `sleepLogs.quality` | 0-100 |
| `sleep.duration_millis` | `sleepLogs.durationMinutes` | Converted to minutes |
| `workout.sport_id` | `workoutLogs.type` | Mapped to internal types |
| `workout.strain` | `workoutLogs.strain` | Whoop strain (0-21) |

### Webhook Payload Examples

**Recovery Updated:**
```json
{
  "id": "recovery_123",
  "user_id": "user_456",
  "created_at": "2024-01-27T08:00:00Z",
  "score": 78,
  "user_calibrating": false,
  "recovery_score": 78,
  "resting_heart_rate": 52,
  "hrv_rmssd_milli": 62.5,
  "spo2_percentage": 96.5,
  "skin_temp_celsius": 33.2
}
```

**Sleep Updated:**
```json
{
  "id": "sleep_789",
  "user_id": "user_456",
  "created_at": "2024-01-27T07:30:00Z",
  "start": "2024-01-26T23:00:00Z",
  "end": "2024-01-27T07:00:00Z",
  "timezone_offset": "-08:00",
  "nap": false,
  "score_state": "SCORED",
  "score": {
    "stage_summary": {
      "total_in_bed_time_milli": 28800000,
      "total_awake_time_milli": 1200000,
      "total_light_sleep_time_milli": 12000000,
      "total_slow_wave_sleep_time_milli": 8400000,
      "total_rem_sleep_time_milli": 7200000
    },
    "sleep_needed": {
      "baseline_milli": 28800000,
      "need_from_sleep_debt_milli": 0,
      "need_from_recent_strain_milli": 0,
      "need_from_recent_nap_milli": 0
    },
    "respiratory_rate": 14.2,
    "sleep_performance_percentage": 95,
    "sleep_consistency_percentage": 88,
    "sleep_efficiency_percentage": 93
  }
}
```

### Error Handling

**Common Issues:**
- **Token expiration:** Refresh OAuth token automatically
- **Webhook signature mismatch:** Reject and log
- **Duplicate events:** Idempotency via `eventId`
- **Missing data:** Skip incomplete records, don't fail

### Whoop API Limits

- **Rate limit:** 100 requests/minute
- **Webhook retries:** 3 attempts with exponential backoff
- **Data retention:** 90 days (Whoop's policy)

---

## Apple Health Integration

### Overview

Apple Health (HealthKit) integration is handled client-side via the Jones iOS app. Data is synced to Convex when the app is opened or via background refresh.

### Data Sources

**Sleep:**
- `HKCategoryTypeIdentifierSleepAnalysis`
- Aggregated into sleep sessions
- Mapped to `sleepLogs`

**Workouts:**
- `HKWorkoutType`
- Includes workout type, duration, heart rate, calories
- Mapped to `workoutLogs`

**Heart Rate:**
- `HKQuantityTypeIdentifierHeartRate`
- Resting heart rate (RHR) calculated daily
- Mapped to `healthSnapshots.rhrBpm`

**HRV:**
- `HKQuantityTypeIdentifierHeartRateVariabilitySDNN`
- Morning readiness HRV (SDNN)
- Mapped to `healthSnapshots.hrvMs`

### Sync Logic (iOS App)

**1. Permission Request**
- Request read access to:
  - Sleep analysis
  - Workouts
  - Heart rate
  - HRV
  - Active energy

**2. Background Sync**
- Runs on app launch
- Background refresh (if enabled)
- Query last 7 days of data
- Upload new/changed records to Convex

**3. Data Deduplication**
- Use HealthKit UUID as `sourceId`
- Skip records already synced
- Merge updates (e.g., workout edited in Health app)

### iOS Implementation Notes

**Key Files:**
- `HealthKitManager.swift` - HealthKit queries and permissions
- `ConvexClient.swift` - Upload mutations
- `BackgroundSync.swift` - Background refresh handler

**Example Sync Code:**
```swift
func syncRecentData() async {
    let sevenDaysAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date())!
    
    // Sync sleep
    let sleepSamples = try await querySleepSessions(since: sevenDaysAgo)
    for sample in sleepSamples {
        try await convex.mutation("src/healthIngestion:ingestSleep", args: [
            "userId": userId,
            "sourceId": sample.uuid.uuidString,
            "source": "apple_health",
            "startTime": sample.startDate.ISO8601Format(),
            "endTime": sample.endDate.ISO8601Format(),
            "quality": calculateSleepQuality(sample)
        ])
    }
    
    // Sync workouts
    let workouts = try await queryWorkouts(since: sevenDaysAgo)
    for workout in workouts {
        try await convex.mutation("src/healthIngestion:ingestWorkout", args: [
            "userId": userId,
            "sourceId": workout.uuid.uuidString,
            "source": "apple_health",
            "type": mapWorkoutType(workout.workoutActivityType),
            "startTime": workout.startDate.ISO8601Format(),
            "endTime": workout.endDate.ISO8601Format(),
            "durationMinutes": workout.duration / 60,
            "calories": workout.totalEnergyBurned?.doubleValue(for: .kilocalorie())
        ])
    }
}
```

### Data Quality Notes

**Apple Health Challenges:**
- **Sleep quality:** No native sleep quality score → calculate from duration + restlessness
- **HRV timing:** Best HRV reading is morning (filter for 6-10 AM)
- **Workout heart rate:** May be missing if user didn't wear Apple Watch

**Workarounds:**
- Estimate sleep quality from sleep stages (deep sleep %, REM %)
- Calculate readiness score from available metrics
- Prompt user to wear watch during workouts

---

## Future Integrations

### Oura Ring

**Status:** Planned  
**Why:** High-quality sleep and recovery data  
**API:** Oura Cloud API v2  
**Approach:** Similar to Whoop (OAuth + webhooks)

### Garmin

**Status:** Planned  
**Why:** Popular with endurance athletes  
**API:** Garmin Health API  
**Approach:** OAuth + daily data fetch

### Terra API

**Status:** Under evaluation  
**Why:** Unified API for 20+ wearables  
**Benefits:** Single integration for multiple devices  
**Trade-off:** Extra API hop, less direct control

---

## Integration Architecture

```
User Wearable (Whoop/Apple Health)
    ↓
[Webhook or iOS App Sync]
    ↓
Convex HTTP Route (/webhooks/whoop) or Mutation (ingestSleep/ingestWorkout)
    ↓
Convex Tables (sleepLogs, workoutLogs, healthSnapshots)
    ↓
MCP Server (read-only queries)
    ↓
Clawdbot Agent (jones-core skill)
    ↓
User (coaching messages)
```

## Testing Integrations

**Whoop:**
```bash
# Send test webhook
curl -X POST https://your-convex-url/webhooks/whoop \
  -H "Content-Type: application/json" \
  -H "X-Whoop-Signature: <calculated-hmac>" \
  -d @test-recovery-payload.json

# Verify data saved
convex query src/healthSnapshots:get --userId "user123"
```

**Apple Health:**
- Use iOS Simulator with sample health data
- Run sync in Xcode and monitor Convex logs
- Verify data appears in Convex dashboard

---

## Security Considerations

**OAuth Tokens:**
- Store encrypted in Convex (profiles table)
- Refresh tokens before expiry (Whoop: 30 days)
- Revoke on user disconnect

**Webhooks:**
- Validate HMAC signature on every webhook
- Reject unsigned or malformed requests
- Rate limit webhook endpoint (100/min per user)

**Data Privacy:**
- Health data is PHI - handle with care
- HIPAA considerations for production
- User consent for data access and storage

---

## Dependencies

- **Convex:** Data storage and webhook endpoints
- **iOS App:** Apple Health sync client
- **Whoop OAuth:** Token management
- **jones-core:** MCP data access layer

## Support

For integration issues:
1. Check Convex logs for webhook errors
2. Verify OAuth tokens are valid
3. Test with sample payloads
4. Open issue on Jones OSS repo
