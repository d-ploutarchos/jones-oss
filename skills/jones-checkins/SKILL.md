---
name: jones-checkins
description: Automatic check-in schedules for Jones. Morning recovery, post-workout, sleep summaries.
homepage: https://jones.fitness
---

# jones-checkins

Pre-configured cron jobs for automatic health check-ins.

## Available Check-ins

### Morning Recovery (Default: 7:00 AM)

Checks your sleep data and recovery score, sends a morning briefing.

```json
{
  "id": "jones-morning",
  "schedule": "0 7 * * *",
  "task": "Check my sleep from last night and recovery score. Give me a brief morning health briefing and suggest whether today is good for a hard workout or if I should take it easy."
}
```

### Post-Workout

Triggers when a new workout is detected in Convex.

```json
{
  "id": "jones-post-workout",
  "trigger": "webhook:workout_completed",
  "task": "I just finished a workout: {workout_summary}. Give me quick feedback and recovery tips."
}
```

### Weekly Summary (Default: Sunday 8:00 PM)

Reviews your week's health data and provides insights.

```json
{
  "id": "jones-weekly",
  "schedule": "0 20 * * 0",
  "task": "Give me a weekly health summary: total workouts, average sleep, recovery trends, and suggestions for next week."
}
```

## Setup

### Via Clawdbot Cron

Add to your Clawdbot cron jobs:

```bash
# In your Clawdbot workspace
clawdbot cron add --schedule "0 7 * * *" --task "Check my Jones morning recovery and brief me"
```

### Via HEARTBEAT.md

Add Jones checks to your heartbeat routine:

```markdown
# HEARTBEAT.md

- [ ] If morning (6-9 AM) and haven't checked today: Get Jones morning briefing
- [ ] If new workout detected: Provide post-workout feedback
```

## Customization

Adjust schedules and prompts to match your routine:
- Change wake time
- Add midday check-ins
- Customize the briefing style
