# Jones Refactor Briefing

**Purpose:** Guide for AI agent to review the current Jones codebase and plan the refactor from Letta+Telegram Gateway to Clawdbot-native architecture.

---

## Context

### Current State (What Exists)

Jones was originally built as a standalone AI fitness coach using:

- **Letta AI** — Agent framework (memory, tool use, personality)
- **Telegram Gateway** — Custom gateway for messaging
- **Convex Backend** — Health data storage (this stays)
- **iOS App** — Apple Health sync (this stays, needs modifications)
- **MCP Server** — Tools for agent (this stays, may need updates)

The current architecture:
```
iPhone → Convex ← MCP ← Letta Agent → Telegram Gateway → Telegram → User
                              ↑
                    (Custom event dispatcher)
```

### Target State (What We're Building)

Jones as an open-source upgrade pack for Clawdbot:

```
iPhone → Convex ← MCP ← MCPorter ← Clawdbot → Any channel (Telegram, Discord, etc.)
                              ↑
                    (Clawdbot cron/heartbeat)
```

**Key changes:**
1. **Remove Letta dependency** — Clawdbot IS the agent now
2. **Remove Telegram Gateway** — Clawdbot handles messaging
3. **Remove custom event dispatcher** — Use Clawdbot cron/heartbeat instead
4. **Keep Convex** — Data layer stays the same
5. **Keep/adapt MCP Server** — Tools layer, may need auth changes
6. **Modify iOS App** — Remove Letta-specific onboarding, add Clawdbot setup flow

---

## Your Task

### Phase 1: Codebase Audit

Review the existing Jones codebase and document:

#### 1.1 Convex Backend (`convex/` or similar)
- [ ] List all tables in the schema
- [ ] List all functions (queries, mutations, actions)
- [ ] Identify which functions are Letta-specific vs generic
- [ ] Note any hardcoded Letta/Telegram references
- [ ] Assess: What can be kept as-is? What needs changes?

#### 1.2 MCP Server
- [ ] List all MCP tools exposed
- [ ] How does it authenticate? (Letta-specific or generic?)
- [ ] How does it connect to Convex?
- [ ] Identify any Letta-specific tool implementations
- [ ] Assess: Can this work with MCPorter as-is?

#### 1.3 iOS App
- [ ] What's the current onboarding flow?
- [ ] How does it create/link to a Letta agent?
- [ ] What Letta-specific code exists?
- [ ] What APIs does it call? (Convex direct? Letta? Gateway?)
- [ ] Assess: How much UI can be reused vs rebuilt?

#### 1.4 Telegram Gateway / Event Dispatcher
- [ ] How do auto-messages work? (sleep events, post-workout)
- [ ] What triggers these events?
- [ ] How is the Telegram bot configured?
- [ ] Assess: How do we replicate this with Clawdbot cron?

#### 1.5 Documentation & Config
- [ ] What docs exist? Are they accurate?
- [ ] What environment variables / secrets are needed?
- [ ] Any deployment scripts?

---

### Phase 2: Refactor Plan

Based on the audit, create a detailed refactor plan:

#### 2.1 Convex Changes
```markdown
## Convex Refactor

### Keep As-Is
- [list tables/functions that don't change]

### Modify
- [table/function]: [what changes and why]

### Remove
- [Letta-specific tables/functions to delete]

### Add
- [new tables/functions needed for Clawdbot flow]
```

#### 2.2 MCP Server Changes
```markdown
## MCP Server Refactor

### Keep As-Is
- [tools that work unchanged]

### Modify
- [tool]: [what changes]

### Remove
- [Letta-specific tools]

### Add
- [new tools needed]

### Auth Changes
- [how auth needs to change for MCPorter]
```

#### 2.3 iOS App Changes
```markdown
## iOS App Refactor

### Screens to Keep
- [list screens that work as-is]

### Screens to Modify
- [screen]: [what changes]

### Screens to Remove
- [Letta-specific screens]

### Screens to Add
- [new screens for Clawdbot setup]

### Onboarding Flow (New)
1. [step]
2. [step]
...
```

#### 2.4 Skills Creation
```markdown
## Skills to Create

### jones-core
- MCP connection config
- [specific tools to expose]

### jones-coach
- Prompt templates for:
  - [scenario 1]
  - [scenario 2]

### jones-checkins
- Cron job templates for:
  - Morning recovery
  - Post-workout
  - Weekly summary
- How to replicate current auto-messaging

### jones-integrations
- Which integrations exist today?
- Which can be ported?
```

#### 2.5 Migration Checklist

Create a step-by-step migration checklist:

```markdown
## Migration Checklist

### Preparation
- [ ] Fork/backup current codebase
- [ ] Set up new repo structure
- [ ] ...

### Convex Migration
- [ ] Step 1
- [ ] Step 2
- [ ] ...

### MCP Server Migration
- [ ] Step 1
- [ ] Step 2
- [ ] ...

### iOS App Migration
- [ ] Step 1
- [ ] Step 2
- [ ] ...

### Testing
- [ ] Test case 1
- [ ] Test case 2
- [ ] ...

### Documentation
- [ ] Update README
- [ ] Write self-hosting guide
- [ ] ...
```

---

## Reference: New Repo Structure

The target repo structure is already scaffolded:

```
jones/
├── README.md
├── LICENSE (MIT)
├── CONTRIBUTING.md
├── apps/
│   ├── ios/              # iOS app source
│   └── mcp-server/       # MCP server source
├── packages/
│   └── convex/           # Convex schema & functions
├── skills/
│   ├── jones-core/
│   ├── jones-coach/
│   ├── jones-checkins/
│   └── jones-integrations/
├── docs/
│   ├── self-hosting.md
│   ├── architecture.md
│   ├── api.md
│   └── cloud.md
└── examples/
    └── clawdbot-workspace/
```

---

## Key Questions to Answer

1. **What's the minimal viable refactor?** What's the fastest path to a working Clawdbot integration?

2. **What can be deferred?** What features can wait for v1.1?

3. **What's the hardest part?** Where will we spend the most time?

4. **What's risky?** Any data migrations? Breaking changes?

5. **Time estimate?** Rough estimate for each phase.

---

## Output Format

Please produce:

1. **AUDIT.md** — Findings from Phase 1
2. **REFACTOR_PLAN.md** — Detailed plan from Phase 2
3. **MIGRATION_CHECKLIST.md** — Step-by-step checklist
4. **Recommendations** — Any strategic suggestions

Save these to `~/clawd/repos/jones/planning/`

---

## Notes

- The existing codebase is at `~/clawd/repos/jones/` (the original Letta version)
- The new structure has been scaffolded in the same repo
- Health data in Convex should NOT be affected by this refactor
- Prioritize: Working integration > Feature parity > Polish
