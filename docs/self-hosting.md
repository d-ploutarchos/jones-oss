# Self-Hosting Jones

This guide walks you through hosting Jones on your own infrastructure.

## Overview

Self-hosting Jones means running:
1. **Convex Backend** — Stores your health data
2. **MCP Server** — Provides tools for your Clawdbot
3. **iOS App** — Syncs data from your iPhone (uses your Convex deployment)

## Prerequisites

- Node.js 20+
- A [Convex](https://convex.dev) account (free tier works)
- An iPhone with Apple Health data
- Clawdbot with MCPorter configured

## Step 1: Deploy Convex Backend

```bash
cd packages/convex

# Install dependencies
npm install

# Login to Convex
npx convex login

# Deploy to your Convex project
npx convex deploy
```

Note your deployment URL: `https://your-deployment.convex.cloud`

## Step 2: Run MCP Server

```bash
cd apps/mcp-server

# Install dependencies
npm install

# Configure environment
cp .env.example .env
# Edit .env with your Convex URL

# Run the server
npm start
```

The MCP server runs on `http://localhost:3001` by default.

## Step 3: Configure MCPorter

```bash
mcporter config add jones --url http://localhost:3001/mcp
```

Test the connection:
```bash
mcporter call jones.get_health_summary days=1
```

## Step 4: Install iOS App

<!-- TODO: TestFlight link or build instructions -->

1. Build the iOS app from `apps/ios/` in Xcode
2. Or install via TestFlight (link TBD)
3. On first launch, enter your Convex deployment URL
4. Grant Apple Health permissions
5. Initial sync will begin

## Step 5: Install Skills

Copy the skills to your Clawdbot workspace:

```bash
cp -r skills/* ~/clawd/skills/
```

## Step 6: Test It

Ask your Clawdbot:
> "What's my recovery score today?"

If everything is set up correctly, it will query your health data via Jones.

## Troubleshooting

### MCP server not connecting
- Check that the server is running on the expected port
- Verify MCPorter config: `mcporter config list`

### No health data
- Ensure iOS app has Apple Health permissions
- Check Convex dashboard for sync status
- Wait a few minutes for initial sync

### Convex deployment issues
- Run `npx convex logs` to see errors
- Check schema matches latest version

## Updating

```bash
git pull origin main
cd packages/convex && npx convex deploy
cd ../apps/mcp-server && npm install && npm start
```

---

Need help? Open an issue on GitHub or ask in Clawdbot Discord.
