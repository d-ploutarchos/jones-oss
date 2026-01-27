# 🏃 Jones — AI Health Coach for Clawdbot

Turn your Clawdbot into a personalized fitness coach that actually knows your sleep, recovery, and workouts.

<!-- TODO: Add demo GIF/video here -->

## What is Jones?

Jones syncs your Apple Health data and gives your Clawdbot agent real-time access to your health metrics. Your AI assistant becomes a true fitness coach — one that knows when you're recovered, when you're overtrained, and what workout makes sense today.

**Not another generic fitness app.** Jones doesn't have its own chat interface. It upgrades YOUR existing Clawdbot with health superpowers.

## Features

- 🍎 **Apple Health Sync** — Sleep, workouts, HRV, recovery, strain
- 🤖 **MCP Tools** — Your Clawdbot can query your health data directly
- 💬 **Auto Check-ins** — Morning recovery reports, post-workout summaries
- 🏋️ **Workout Integrations** — Hevy, Strava (read AND write workouts)
- 📊 **Progress Tracking** — Analytics, trends, insights
- 🥗 **Meal Plans** — AI-generated nutrition based on your goals

## Quick Start

### Option 1: Jones Cloud (60 seconds)

Don't want to self-host? We handle the infrastructure.

```bash
mcporter config import https://jones.fitness/quick-start
```

Then download the iOS app, sign in, and you're done. **[$12/mo](https://jones.fitness/pricing)**

### Option 2: Self-Host (full control)

Your health data stays entirely on your infrastructure.

```bash
# Clone the repo
git clone https://github.com/d-ploutarchos/jones-oss.git
cd jones-oss

# See the full self-hosting guide
cat docs/self-hosting.md
```

[Full self-hosting guide →](docs/self-hosting.md)

## How It Works

```
┌─────────────┐     ┌─────────────┐     ┌─────────────┐
│   iPhone    │────▶│   Convex    │◀────│ MCP Server  │
│  (iOS App)  │     │  (Backend)  │     │  (Tools)    │
└─────────────┘     └─────────────┘     └──────┬──────┘
                                               │
     Your health data                          │ MCPorter
     syncs automatically                       │
                                               ▼
                                        ┌─────────────┐
                                        │  Clawdbot   │
                                        │ (Your Agent)│
                                        └─────────────┘
                                               │
                                               ▼
                                        Telegram / Discord / etc.
```

1. **iOS App** syncs Apple Health → Convex (background, automatic)
2. **MCP Server** exposes tools to query your health data
3. **Clawdbot** uses these tools via MCPorter
4. **Skills** add coaching prompts, auto check-ins, integrations

## Repository Structure

```
jones-oss/
├── apps/
│   ├── ios/              # iOS app (Swift)
│   └── mcp-server/       # MCP server (Node)
├── packages/
│   └── convex/           # Convex backend
├── skills/               # Clawdbot skills
│   ├── jones-core/       # MCP connection + health tools
│   ├── jones-coach/      # Coaching personality
│   ├── jones-checkins/   # Auto check-in cron recipes
│   └── jones-integrations/  # Hevy, Strava, etc.
└── docs/                 # Documentation
```

## Documentation

- [Self-Hosting Guide](docs/self-hosting.md)
- [Architecture Overview](docs/architecture.md)
- [MCP Tools Reference](docs/api.md)
- [Jones Cloud Setup](docs/cloud.md)

## Status

🚧 **Under Development** — Refactoring from internal Letta-based version to Clawdbot-native.

See [REFACTOR_BRIEFING.md](REFACTOR_BRIEFING.md) for the migration plan.

## Contributing

We welcome contributions! See [CONTRIBUTING.md](CONTRIBUTING.md) for guidelines.

## License

MIT — free forever. Self-host it, fork it, make it yours.

---

## Jones Cloud

Don't want to deal with infrastructure? [Jones Cloud](https://jones.fitness) handles everything for $12/mo.

- One-click setup
- Automatic updates
- No Convex to manage
- Priority support

[Get started →](https://jones.fitness)

---

Built with ❤️ for the Clawdbot community.
