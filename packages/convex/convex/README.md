# Jones Convex Backend (Clawdbot OSS)

This directory contains the Convex backend for Jones, adapted for Clawdbot OSS.
It provides the data model, health ingestion, metrics, and event queue used by
Clawdbot and the client apps.

## Structure

- `schema.ts`: Database schema for profiles, health data, messaging history,
  agent events, and B2B tables.
- `src/`: Convex functions (queries, mutations, actions).
- `http.ts`: HTTP routes (e.g., Whoop webhooks, health checks).
- `crons.ts`: Scheduled jobs (event dispatch + cleanup).

## Key Modules

- `src/healthIngestion.ts`: Sleep/workout/heart rate ingestion and daily scores.
- `src/metrics.ts`: Read-only metrics used by coaching tools.
- `src/magicMoment.ts`: Onboarding insights generation.
- `src/agentEvents.ts`: Event queue + locks (used by Clawdbot cron/heartbeat).
- `src/dispatcher.ts`: Event creation and pending dispatch hooks.
- `src/messaging.ts`: Channel linking and message history logging.
- `src/whoopInternal.ts` + `src/whoopWebhook.ts`: Whoop integration.

## Channel Bindings

Profiles store a single active channel binding:

- `channelType`: Provider identifier (e.g., "telegram", "discord", "sms").
- `channelId`: Provider-specific user/channel identifier.
- `channelMetadata`: Optional metadata required by the channel.

Channel linking flows are handled via `src/messaging.ts` with short-lived link
tokens. Clawdbot is expected to consume those tokens and set the binding.

## Clawdbot Integration

`dispatcher.ts` keeps the event creation mutations (morning triggers, workout
completed, sleep logged). Dispatching pending events is currently a TODO stub
and should be wired to Clawdbot's scheduler/heartbeat.

## Notes

- Letta-specific fields and gateway dispatch have been removed.
- The schema is designed to be channel-agnostic and Clawdbot-first.
