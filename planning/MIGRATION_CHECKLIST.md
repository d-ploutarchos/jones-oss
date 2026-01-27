# Migration Checklist: Letta → Clawdbot

## Preparation
- [ ] Backup current `jones` repo and Convex deployment
- [ ] Freeze schema changes until migration is complete
- [ ] Inventory active users with telegramChatId/whatsappPhoneNumber
- [ ] Define Clawdbot channel binding schema (type/id/metadata)
- [ ] Decide whether to keep legacy gateway during migration

## Convex Migration
- [ ] Add new channel binding fields to profiles
- [ ] Add new linking mutations for Clawdbot channels
- [ ] Update messageHistory to accept generic channels
- [ ] Update messaging/linkTokens flows to Clawdbot linking
- [ ] Remove lettaAgentId + related queries/mutations
- [ ] Replace dispatcher dispatch target with Clawdbot cron/heartbeat
- [ ] Run schema migration script to map Telegram/WhatsApp data to new channel fields
- [ ] Verify agentEvents queue still drives proactive messages

## MCP Server Migration
- [ ] Add auth (bearer token) to /sse and /messages
- [ ] Update docs for MCPorter configuration
- [ ] Rename package to apps/mcp-server (if moving to new repo structure)
- [ ] Optional: add write tools (log messages, enqueue events)

## iOS App Migration
- [ ] Replace ONB19 messenger selection with “Connect Coach”
- [ ] Remove Telegram deep link usage + Open Telegram CTA
- [ ] Update Settings → Connected Accounts to show Clawdbot channel
- [ ] Update AppConfiguration to remove TELEGRAM_BOT_USERNAME
- [ ] Validate onboarding progress save/restore still works

## Gateway Migration
- [ ] Disable /agent/create and /trigger usage in Convex
- [ ] Remove Letta templates + agent-service dependency
- [ ] Sunset Telegram/WhatsApp adapters (or keep for legacy users)

## Testing
- [ ] New user onboarding end-to-end (Clerk → Convex → Clawdbot link)
- [ ] Health sync ingestion (sleep/workout) still updates metrics
- [ ] Agent events queue → Clawdbot cron/heartbeat → message delivery
- [ ] MCP tools access with auth from MCPorter
- [ ] Regression: existing users can still receive messages (if legacy mode kept)

## Documentation
- [ ] Update README and architecture docs
- [ ] Add self-hosting steps for MCP + Convex + Clawdbot
- [ ] Document new env vars + remove Letta variables

