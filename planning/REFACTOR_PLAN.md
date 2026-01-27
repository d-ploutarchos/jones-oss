# Refactor Plan: Letta + Telegram → Clawdbot

Target: Clawdbot-native agent, MCPorter for tools, Convex as data layer, channel-agnostic messaging.

---

## 1) Convex Refactor

### Keep As-Is
- Tables: health + analytics + B2B tables (sleepLogs, workoutLogs, dailyScores, magicMomentAnalysis, studios, etc.)
- Functions: healthIngestion.ts, metrics.ts, magicMoment.ts, whoopInternal.ts, whoopWebhook.ts, debug.ts
- agentEvents queue + eventLocks (agentEvents.ts) — reuse for Clawdbot cron/heartbeat

### Modify
- profiles:
  - Remove/replace lettaAgentId
  - Replace messengerType/telegramChatId/whatsappPhoneNumber with Clawdbot channel bindings (e.g., channelType + channelAddress + channelMetadata)
  - Replace triggerAgentCreation with a Clawdbot registration hook (or remove entirely if Clawdbot handles agent lifecycle)
- messaging:
  - Replace generateLinkToken/consumeLinkToken semantics with Clawdbot channel linking (token or OAuth depending on channel)
  - Update messageHistory.channel to generic channel identifiers
- dispatcher:
  - Replace dispatchPendingEvents to call Clawdbot heartbeat/cron endpoint or enqueue to Clawdbot queue
  - Keep event creation mutations (triggerMorning, triggerWorkoutCompleted, triggerSleepLogged)
- crons:
  - Replace dispatch-agent-events cron with Clawdbot-native scheduling (or keep cron but dispatch to Clawdbot)

### Remove
- profiles.setLettaAgentId, profiles.getByLettaAgentId
- Any Letta-specific idempotency or gateway-specific logic

### Add
- New profile fields for Clawdbot channel linkage (channelType, channelId, channelMetadata)
- New mutations for linking/unlinking Clawdbot channels
- Optional: Clawdbot agent registration state (if needed for safety)

---

## 2) MCP Server Refactor

### Keep As-Is
- Tools list and Convex queries (metrics + profile.getBasics + workout details)
- SSE + JSON-RPC MCP transport

### Modify
- Add auth (token or signed JWT) for /sse and /messages
- Rename package to align with new repo structure (apps/mcp-server)
- Update README to remove Letta references and include MCPorter usage

### Remove
- Letta-specific documentation and diagrams

### Add
- Optional tool: messaging.log or agentEvents.enqueue (if Clawdbot needs to write back via MCP)
- Health check metadata (version, build SHA)

### Auth Changes
- Require bearer token in headers, validate against env var
- Document how MCPorter passes auth for tools

---

## 3) iOS App Refactor

### Screens to Keep
- All health + onboarding capture screens (ONB01–ONB18)
- Dashboard and settings UI (TODAY/SET screens)

### Screens to Modify
- ONB19MessengerSelectionView: replace Telegram/WhatsApp selection with Clawdbot channel setup (e.g., “Connect your coach”)
- Settings: Connected accounts screen to show Clawdbot channel bindings rather than Telegram
- ContentView: remove “Open Telegram” CTA

### Screens to Remove
- Telegram-specific deep link flows (no channel-specific “open Telegram”)

### Screens to Add
- New “Connect Coach” flow with channel selection (Telegram/Discord/etc) powered by Clawdbot
- Optional QR / OAuth linking UI depending on channel

### Onboarding Flow (New)
1) Collect profile + health data as before
2) Create/update Convex profile
3) Show Clawdbot connect screen (choose channel + link)
4) Confirm link + complete onboarding

---

## 4) Gateway Refactor (apps/jones-gateway)

### Keep As-Is
- None required in target architecture

### Modify
- If retained for legacy, downgrade to a compatibility shim (optional)

### Remove
- LettaClient usage, templates, streaming
- Telegram/WhatsApp adapters (Clawdbot handles messaging)
- /agent/create and /trigger endpoints (migrate to Clawdbot)
- /tools HTTP endpoints (redundant with MCP)

### Add
- None (Clawdbot replaces this service)

---

## 5) Skills to Create

### jones-core
- MCP connection config for Convex tools
- Basic system prompt: data access, privacy, message format

### jones-coach
- Prompt templates:
  - Morning briefing (sleep + recovery)
  - Post-workout coaching
  - Sleep logged insight
  - Weekly summary

### jones-checkins
- Cron templates:
  - Morning recovery check-in
  - Post-workout check-in
  - Weekly review
- Map to agentEvents queue (Convex) or Clawdbot scheduler

### jones-integrations
- Identify current integrations: Whoop + Apple Health
- Plan for additional integrations (Oura, Terra) without Letta dependencies

---

## 6) Key Questions Answered

**Minimal viable refactor**
- Keep Convex + MCP tools, remove gateway + Letta fields, add Clawdbot channel linkage, update iOS messenger selection to Clawdbot setup.

**Deferrable features (v1.1)**
- WhatsApp support
- Advanced messaging analytics
- Studio/B2B features if not required for Clawdbot MVP

**Hardest part**
- Replacing Telegram deep-link linking with robust Clawdbot channel linking across platforms

**Risks**
- Data migration for profiles (lettaAgentId + messengerType removal)
- Backward compatibility for existing users linked to Telegram
- Auth changes for MCP server

**Time estimate (rough)**
- Convex refactor: 2–4 days
- MCP server auth + docs: 1–2 days
- iOS onboarding + settings changes: 3–5 days
- Clawdbot skills + cron wiring: 2–4 days
- Migration + QA: 3–5 days

---

## 7) Recommendations

- Keep agentEvents queue; replace dispatch target with Clawdbot cron/heartbeat so logic remains stable.
- Add MCP auth immediately; MCPorter should not rely on open endpoints.
- Phase migration: ship “Clawdbot-only” for new users first, keep legacy gateway for existing Telegram-linked users, then migrate.
- Create migration script to map telegramChatId/whatsappPhoneNumber → Clawdbot channel bindings.

