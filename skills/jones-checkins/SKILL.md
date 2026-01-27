# Jones Check-Ins

**Version:** 1.0.0  
**Author:** Jones Team  
**Description:** Scheduled check-in templates for proactive coaching

---

## Overview

This skill defines scheduled check-ins for the Jones AI Coach using Clawdbot's cron system. It manages proactive outreach at key moments: morning recovery briefings, post-workout follow-ups, and weekly reviews.

## Cron Templates

### Morning Recovery Check-In

**Schedule:** Daily at user's wake time (typically 7:00 AM in user's timezone)  
**Purpose:** Deliver morning briefing based on overnight recovery

**Cron Config:**
```json
{
  "name": "morning-recovery",
  "schedule": "0 7 * * *",
  "timezone": "${USER_TIMEZONE}",
  "action": "sendMorningBriefing"
}
```

**Logic:**
1. Check if user has synced sleep data
2. If yes → fetch overnight summary (jones-core)
3. Generate morning briefing (jones-coach template)
4. Send to user via their connected channel

**Skip conditions:**
- User in quiet hours
- No sleep data available
- User marked "do not disturb"

---

### Post-Workout Check-In

**Schedule:** Event-triggered (workout completed) + 30-minute delay  
**Purpose:** Acknowledge workout and provide recovery guidance

**Cron Config:**
```json
{
  "name": "post-workout",
  "trigger": "workout_completed",
  "delay": "30m",
  "action": "sendWorkoutInsight"
}
```

**Logic:**
1. Wait 30 minutes after workout completion
2. Fetch workout details (jones-core)
3. Generate post-workout insight (jones-coach template)
4. Send to user

**Skip conditions:**
- User is in another workout
- Workout was <10 minutes (likely invalid)
- User opted out of post-workout messages

---

### Weekly Summary

**Schedule:** Sunday at 8:00 PM (or Monday at 8:00 AM, user preference)  
**Purpose:** Reflect on the week and set intentions

**Cron Config:**
```json
{
  "name": "weekly-summary",
  "schedule": "0 20 * * 0",
  "timezone": "${USER_TIMEZONE}",
  "action": "sendWeeklySummary"
}
```

**Logic:**
1. Aggregate week's data (7 days)
2. Fetch recent activity (jones-core)
3. Generate weekly summary (jones-coach template)
4. Send to user

**Skip conditions:**
- No activity data for the week
- User marked "pause summaries"

---

## Convex Integration

### Event Queue (agentEvents)

Jones uses Convex's `agentEvents` table to queue proactive messages. The Clawdbot cron system should:

1. **Poll for pending events:**
   - Query `agentEvents.getPending()` for events with `status: "pending"`
   - Filter by `userId` and `eventType`

2. **Process events:**
   - For each pending event, execute the corresponding action
   - Mark event as `processing` while generating response
   - Mark as `done` on successful send, `failed` on error

3. **Event types:**
   - `morning_recovery` → Morning briefing
   - `workout_completed` → Post-workout insight
   - `sleep_logged` → Sleep insight
   - `weekly_summary` → Weekly review

### Event Creation

Events are created by Convex mutations:
- `triggerMorning(userId, date)` → morning_recovery event
- `triggerWorkoutCompleted(userId, workoutLogId)` → workout_completed event
- `triggerSleepLogged(userId, sleepLogId)` → sleep_logged event

Clawdbot crons process these events and deliver messages.

---

## Frequency Management

### User Preferences

Respect user's message frequency preferences:

**Levels:**
- `minimal` - Weekly summary only
- `moderate` - Morning briefing + weekly summary (default)
- `engaged` - Morning briefing + post-workout + weekly summary

**Quiet Hours:**
- Default: 22:00 - 07:00 (user's timezone)
- Configurable per user

**Pause State:**
- User can pause all check-ins temporarily (vacation mode)
- Duration: user-specified or 7 days default

---

## Cron Configuration Example

**Clawdbot skill.json:**
```json
{
  "crons": [
    {
      "name": "jones-morning-recovery",
      "schedule": "0 7 * * *",
      "timezone": "user",
      "handler": "checkMorningRecovery",
      "concurrency": 10,
      "timeout": "5m"
    },
    {
      "name": "jones-weekly-summary",
      "schedule": "0 20 * * 0",
      "timezone": "user",
      "handler": "sendWeeklySummary",
      "concurrency": 5,
      "timeout": "10m"
    }
  ]
}
```

**Handler Implementation:**
```javascript
// checkMorningRecovery handler
async function checkMorningRecovery(userId) {
  // 1. Check user preferences and quiet hours
  const profile = await getProfile(userId);
  if (profile.pausedUntil > Date.now()) return;
  if (profile.messageFrequency === 'minimal') return;
  
  // 2. Check for pending morning_recovery event
  const event = await agentEvents.getPending(userId, 'morning_recovery');
  if (!event) return;
  
  // 3. Fetch overnight data
  const summary = await mcp.call('metrics.getOvernightSummary', { userId });
  const readiness = await mcp.call('metrics.getReadinessScore', { userId });
  
  // 4. Generate and send message
  const message = generateMorningBriefing(profile, summary, readiness);
  await sendMessage(userId, message);
  
  // 5. Mark event as done
  await agentEvents.markDone(event._id);
}
```

---

## Testing Crons

**Manual Trigger:**
```bash
# Trigger a test morning briefing
convex run src/dispatcher:triggerMorning --userId "user123" --date "2024-01-27"

# Check pending events
convex run src/agentEvents:getPending --userId "user123"
```

**Local Testing:**
- Use Clawdbot's `/cron test` command to simulate scheduled runs
- Verify event queue processing
- Check message delivery to test channels

---

## Error Handling

**Failed Deliveries:**
- Retry up to 3 times with exponential backoff
- If all retries fail, mark event as `failed` and alert
- Log failure reason for debugging

**Data Unavailability:**
- If sleep data missing → skip morning briefing, don't fail
- If workout data incomplete → send partial insight
- Never send empty or error messages to user

**Rate Limiting:**
- Max 1 proactive message per hour per user
- Max 3 proactive messages per day (configurable)
- Respect Clawdbot's channel rate limits

---

## Dependencies

- **jones-core:** MCP data access
- **jones-coach:** Message templates
- **Convex:** Event queue (`agentEvents`)
- **User profiles:** Preferences and timezone

## Future Enhancements

- Adaptive timing (learn user's optimal check-in times)
- Context-aware skip logic (e.g., skip morning briefing if user already messaged)
- Multi-day event batching (summary of missed days)
