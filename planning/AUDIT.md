# Jones (Letta-era) Codebase Audit

Scope: ~/clawd/repos/jones (original Letta + Telegram gateway). Focused on Convex backend, MCP server, iOS app, gateway, and Letta-specific code.

---

## 1) Convex Backend (apps/backend/convex)

### 1.1 Tables (schema.ts)
Core + integrations (full list):
- profiles
- goals
- devices
- sleepLogs
- workoutLogs
- mealLogs
- discreteEventsV2
- healthSnapshots
- healthSnapshotUpdates
- healthSnapshotMergeQueue
- dailyPlans
- ghostPlans
- dailyScores
- messageHistory
- weeklyCheckIns
- progressPhotos
- dexaScans
- foodCache
- userFoodHistory
- agentEvents
- agentState
- eventLocks
- linkTokens
- personalRecords
- progressSnapshots
- studios
- studioIntegrations
- studioMemberships
- studioOfferings
- studioSchedule
- userOfferingHistory
- userOfferingPrefs
- studioPayoutSnapshots
- studioInvitations

Letta/Telegram-specific fields in schema:
- profiles.lettaAgentId
- profiles.messengerType ("telegram" | "whatsapp")
- profiles.telegramChatId / whatsappPhoneNumber
- messageHistory.channel ("telegram" | "whatsapp")
- linkTokens.platform ("telegram" | "whatsapp")

### 1.2 Functions (queries/mutations/actions)
Source: apps/backend/convex/src/*

**dispatcher.ts** (event dispatcher → gateway)
- mutations: triggerMorning, triggerWorkoutCompleted, triggerSleepLogged
- internal queries: listPendingEvents, getProfile, getOvernightSummaryInternal, getWorkoutDetails, getSleepDetails, listActiveProfiles
- internal actions: dispatchPendingEvents, scheduleMorningTriggers
- internal mutation: triggerMorningInternal
**Classification:** Letta/gateway-specific (dispatches to JONES_GATEWAY_URL). Event queue logic is generic, but dispatch target is Letta gateway.

**agentEvents.ts** (queue + locks)
- enqueue, dequeue, getPending, get, markProcessing, markDone, markFailed, markSkipped, checkLock, releaseLock, cleanupExpiredLocks, cleanupOrphanedEvents, listRecent
**Classification:** Generic event queue. Not Letta-specific; can be reused for Clawdbot cron/heartbeat.

**messaging.ts** (messenger linking + message history)
- generateLinkToken, consumeLinkToken, getLinkTokenStatus, unlinkMessenger, log, getHistory
**Classification:** Channel-specific (Telegram/WhatsApp). Concept is generic (linking + log), but implementation assumes Telegram/WhatsApp and gateway-based linking.

**profiles.ts**
- Queries: get, getByToken, getByTelegram, getByUserId, getByTelegramChatId, getByWhatsAppPhone, checkQuietHours, checkDormancy, getByLettaAgentId
- Mutations: create, update, setWearableType, updateOnboardingProgress, completeOnboarding, connectTelegram, connectWhatsApp, recordActivity, setLettaAgentId
- Internal action: triggerAgentCreation (calls gateway /agent/create)
**Classification:** Mixed. Core profile + onboarding are generic. Letta-specific items:
  - fields and queries around lettaAgentId
  - triggerAgentCreation → gateway
  - connectTelegram/connectWhatsApp + messengerType usage

**metrics.ts**
- getOvernightSummary, getRecentActivity, getTodayStatus, getProgressMetrics, getReadinessScore, getWorkoutDetails
**Classification:** Generic data access for coach tools (used by Letta via MCP/gateway).

**healthIngestion.ts**
- ingestSleep, ingestWorkout, ingestHeartRate, mergeHealthSnapshot, ingestSleepBatch, backfillDailyScores, calculateDailyScores
**Classification:** Generic health ingestion.

**whoopInternal.ts / whoopWebhook.ts**
- whoop webhooks + data processing
**Classification:** Generic integration (not Letta-specific).

**magicMoment.ts**
- generateMagicMomentAnalysis uses Anthropic (Claude) API; saves insights into profiles.magicMomentAnalysis.
**Classification:** Generic onboarding insight pipeline (not Letta-specific).

**debug.ts**
- debug / maintenance utilities
**Classification:** Generic.

**crons.ts**
- dispatch-agent-events every 5 minutes
- cleanup-expired-locks hourly
**Classification:** Dispatch cron is Letta/gateway-specific, cleanup is generic.

### 1.3 Convex HTTP Routes
- http.ts exposes /webhooks/whoop and /health
**Classification:** Generic.

### 1.4 Convex: What stays vs changes
**Keep as-is (likely):** health ingestion, metrics, magic moment, profiles core, agentEvents queue, eventLocks, most schema tables.
**Modify:** profiles (remove lettaAgentId + messengerType + Telegram/WhatsApp linkage), messaging/linkTokens (replace with Clawdbot channel config), dispatcher (replace gateway dispatch with Clawdbot cron/heartbeat).
**Remove:** Letta agent management fields + any gateway-dependent actions.

---

## 2) MCP Server (apps/coach-mcp)

### 2.1 Exposed Tools
Defined in apps/coach-mcp/src/index.ts:
- metrics.getOvernightSummary
- metrics.getReadinessScore
- metrics.getRecentActivity
- metrics.getTodayStatus
- profile.getBasics
- metrics.getWorkoutDetails

### 2.2 Auth + Transport
- Uses @modelcontextprotocol/sdk with SSE transport (/sse) and JSON-RPC (/messages).
- **No auth** on MCP endpoints (open to anyone with network access).

### 2.3 Convex Connection
- Uses ConvexHttpClient with CONVEX_URL.

### 2.4 Letta-Specific Items
- README and architecture diagram explicitly reference Letta.
- Code itself is **generic** and should work with MCPorter if auth is added.

---

## 3) iOS App (apps/ios/JonesApp)

### 3.1 Onboarding Flow (OnboardingState + Views)
Steps:
1) Welcome
2) Value proposition
3) First name
4) Physical baseline
5) Unit preference
6) Body metrics
7) Goals
8) Training frequency
9) Training modalities
10) Where you train
11) Value adapts
12) Health permission
13) Value minutes
14) Data sync
15) Cliffhanger
16) Magic moment
17) Score education
18) Messenger selection (Telegram/WhatsApp)
19) Complete

### 3.2 Letta/Telegram-Specific iOS Code
- MessagingService: link token flow for Telegram/WhatsApp (Convex mutations + deep link to Telegram).
- AppConfiguration: TELEGRAM_BOT_USERNAME in Config.plist/env.
- ContentView + SettingsViewModel: Telegram linking status + “Open Telegram” CTA.
- OnboardingStep messenger selection and UI (ONB19MessengerSelectionView).

### 3.3 APIs Called
- Direct Convex HTTP calls (ConvexClient) for profiles, onboarding progress, messaging link tokens, metrics.
- No direct Letta calls; Letta is accessed via gateway on backend.

### 3.4 Keep vs change
- **Keep:** Most health sync, onboarding data capture, profile + metrics usage, UI components.
- **Change:** Messenger selection and Telegram deep link flow; replace with Clawdbot connection flow (channel-agnostic).

---

## 4) Telegram/WhatsApp Gateway (apps/jones-gateway)

### 4.1 What It Does
- Receives inbound messages from Telegram/WhatsApp adapters.
- Streams responses from Letta Cloud (LettaClient SSE) and chunks output for human-like delivery.
- Exposes HTTP endpoints:
  - POST /agent/create (Convex → gateway) for Letta agent creation
  - POST /trigger (Convex dispatcher → gateway) for proactive messages
  - GET /tools/* (Letta tool HTTP API)

### 4.2 Letta-Specific Components
- LettaClient usage in src/index.ts
- Agent lifecycle + template sync in src/services/agent-service.ts
- scripts/sync-template.ts, scripts/migrate-agents.ts
- stream-processor.ts assumes Letta stream chunk format

### 4.3 Telegram/WhatsApp Specific
- adapters/telegram.ts (grammY) + adapters/whatsapp.ts (Baileys)
- profiles.messengerType / telegramChatId / whatsappPhoneNumber
- messaging link tokens + deep link flow

### 4.4 Gateway Dependencies
- Env vars: LETTA_API_KEY, LETTA_PROJECT_ID, LETTA_TEMPLATE_NAME, TELEGRAM_BOT_TOKEN, CONVEX_URL, CONVEX_WEBHOOK_SECRET, TOOLS_API_KEY, ENABLE_WHATSAPP

---

## 5) Letta-Specific Code Inventory (non-exhaustive)

- apps/jones-gateway/* (Letta client, templates, streaming, tool HTTP endpoints)
- apps/backend/convex/src/dispatcher.ts (dispatch to gateway)
- apps/backend/convex/src/profiles.ts: lettaAgentId, triggerAgentCreation, getByLettaAgentId
- apps/backend/convex/schema.ts: profiles.lettaAgentId, messengerType, telegramChatId/whatsappPhoneNumber, messageHistory.channel
- coaching/system-prompt.md (Letta template prompt)
- apps/coach-mcp/README.md (Letta usage)

---

## 6) Docs & Config

### Env vars observed
- Convex: JONES_GATEWAY_URL, CONVEX_WEBHOOK_SECRET
- Gateway: LETTA_API_KEY, LETTA_PROJECT_ID, LETTA_TEMPLATE_NAME, TELEGRAM_BOT_TOKEN, ENABLE_WHATSAPP, CONVEX_URL, CONVEX_WEBHOOK_SECRET, TOOLS_API_KEY
- MCP Server: CONVEX_URL
- iOS: CONVEX_URL, CLERK_PUBLISHABLE_KEY, TELEGRAM_BOT_USERNAME

### Docs referencing Letta
- apps/coach-mcp/README.md
- planning/LETTA_AGENT_TELEGRAM_PLAN.md
- coaching/system-prompt.md (Letta template content)

---

## 7) Summary: Letta-Specific vs Generic

**Letta-specific (remove/replace):**
- Letta agent creation, template sync, and streaming (gateway)
- Convex triggerAgentCreation + lettaAgentId fields
- Gateway /trigger and /agent/create endpoints + Letta stream processor
- Telegram/WhatsApp linking flow as the primary messaging connection

**Generic (keep/adapt):**
- Convex health ingestion, metrics, magic moment, agentEvents queue
- MCP server tool surface (with auth additions)
- iOS onboarding data capture + HealthKit sync + profile management

