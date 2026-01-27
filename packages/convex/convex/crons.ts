import { cronJobs } from "convex/server";
import { internal } from "./_generated/api";

const crons = cronJobs();

// =============================================================================
// EVENT DISPATCHER - Send pending events to Clawdbot
// =============================================================================

// Run every 5 minutes to dispatch pending events
crons.interval(
  "dispatch-agent-events",
  { minutes: 5 },
  internal.src.dispatcher.dispatchPendingEvents
);
// TODO: Replace cron dispatch with Clawdbot-native scheduling/heartbeat.

// =============================================================================
// MORNING TRIGGERS
// =============================================================================

// Morning briefings are now triggered by realtime sleep ingestion only.
// (No daily cron scheduling; avoids empty briefings before sleep data arrives.)

// =============================================================================
// CLEANUP - Maintain system health
// =============================================================================

// Clean up expired event locks every hour
crons.hourly(
  "cleanup-expired-locks",
  { minuteUTC: 30 },
  internal.src.agentEvents.cleanupExpiredLocks
);

export default crons;
