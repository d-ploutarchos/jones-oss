# Jones Cloud Connect Flow

> How users connect their Jones iOS app to their existing Clawdbot instance.

## Overview

Jones Cloud users need a frictionless way to connect their health data to their Clawdbot. This document describes the "Connect to Clawdbot" flow.

## User Journey

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                                                                             │
│  1. iOS App                2. Web Page                 3. Clawdbot          │
│  ───────────               ──────────                  ──────────           │
│                                                                             │
│  ┌─────────────┐          ┌─────────────┐          ┌─────────────┐         │
│  │             │          │             │          │             │         │
│  │  "Connect   │  tap     │  jones.fit/ │  copy    │  User       │         │
│  │   to        │ ──────▶  │  connect/   │ ──────▶  │  pastes     │         │
│  │  Clawdbot"  │          │  <token>    │          │  into chat  │         │
│  │             │          │             │          │             │         │
│  │  [Button]   │          │  [Copy]     │          │  Clawdbot   │         │
│  │             │          │             │          │  auto-      │         │
│  └─────────────┘          └─────────────┘          │  configures │         │
│                                                     │             │         │
│                                                     └─────────────┘         │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
```

## Step-by-Step

### Step 1: User Taps "Connect to Clawdbot" in iOS App

**Location:** Settings screen or post-onboarding

**Prerequisites:**
- User is authenticated
- User has active subscription (Jones Cloud)
- Health data is syncing

**Action:**
- App generates a short-lived connect token (JWT)
- Opens Safari/in-app browser to: `https://jones.fitness/connect/<token>`

### Step 2: Connect Web Page

**URL:** `https://jones.fitness/connect/<token>`

**Page Contents:**
```
┌─────────────────────────────────────────────────────────┐
│                                                         │
│  🏃 Connect Jones to Your Clawdbot                      │
│                                                         │
│  Copy this and paste it to your Clawdbot:               │
│                                                         │
│  ┌───────────────────────────────────────────────────┐  │
│  │                                                   │  │
│  │  /jones connect eyJhbGciOiJIUzI1NiIsInR5cCI6...   │  │
│  │                                                   │  │
│  └───────────────────────────────────────────────────┘  │
│                                                         │
│  [📋 Copy to Clipboard]                                 │
│                                                         │
│  ─────────────────────────────────────────────────────  │
│                                                         │
│  What happens next:                                     │
│  1. Paste this into any chat with your Clawdbot        │
│  2. Clawdbot will automatically configure Jones        │
│  3. Your AI assistant now has access to your health    │
│     data and becomes your personal fitness coach!      │
│                                                         │
└─────────────────────────────────────────────────────────┘
```

**The copied text format:**
```
/jones connect <jwt-token>
```

### Step 3: User Pastes into Clawdbot

User pastes the command into their Clawdbot chat (Telegram, Signal, Discord, whatever).

**Clawdbot recognizes** the `/jones connect` command and:
1. Extracts the JWT token
2. Validates it against Jones Cloud API
3. Adds the MCP server config to mcporter
4. Installs Jones skills (jones-core, jones-coach)
5. Sends confirmation message

**Example Clawdbot response:**
```
🏃 Jones connected successfully!

I now have access to your health data:
• Sleep tracking
• Workout logs  
• Recovery scores
• HRV metrics

Try asking me:
• "How did I sleep last night?"
• "Am I recovered enough to train hard today?"
• "Give me a morning briefing"
```

---

## Technical Implementation

### JWT Token Structure

```json
{
  "sub": "user@email.com",
  "userId": "j57abc123def456",          // Convex profile ID
  "mcpUrl": "https://mcp.jones.fitness", // MCP server URL
  "iat": 1706371200,                     // Issued at
  "exp": 1706374800                      // Expires (1 hour)
}
```

**Signing:** HS256 with `JONES_JWT_SECRET`

### iOS App: Generate Token

```swift
func generateConnectToken() async throws -> String {
    // Call Convex mutation to generate signed token
    let result = try await convex.mutation("src/connect:generateToken", args: [:])
    return result.token
}

func openConnectPage() {
    let token = try await generateConnectToken()
    let url = URL(string: "https://jones.fitness/connect/\(token)")!
    UIApplication.shared.open(url)
}
```

### Convex: Token Generation

```typescript
// convex/src/connect.ts

export const generateToken = mutation({
  args: {},
  handler: async (ctx) => {
    const identity = await ctx.auth.getUserIdentity();
    if (!identity) throw new Error("Not authenticated");
    
    const profile = await ctx.db
      .query("profiles")
      .withIndex("by_tokenIdentifier", q => q.eq("tokenIdentifier", identity.tokenIdentifier))
      .unique();
    
    if (!profile) throw new Error("Profile not found");
    
    // Check subscription status
    if (!profile.subscriptionActive) {
      throw new Error("Active subscription required");
    }
    
    // Generate JWT (signed server-side)
    const token = await generateJWT({
      sub: identity.email,
      userId: profile._id,
      mcpUrl: process.env.MCP_SERVER_URL,
      iat: Math.floor(Date.now() / 1000),
      exp: Math.floor(Date.now() / 1000) + 3600, // 1 hour
    });
    
    return { token };
  },
});
```

### Web Page: /connect/<token>

Simple static page (can be hosted on Vercel/Cloudflare):

```html
<!DOCTYPE html>
<html>
<head>
  <title>Connect Jones to Clawdbot</title>
  <meta name="viewport" content="width=device-width, initial-scale=1">
</head>
<body>
  <h1>🏃 Connect Jones to Your Clawdbot</h1>
  <p>Copy this and paste it to your Clawdbot:</p>
  
  <div class="code-box">
    <code id="command">/jones connect TOKEN_HERE</code>
  </div>
  
  <button onclick="copyToClipboard()">📋 Copy to Clipboard</button>
  
  <script>
    // Extract token from URL
    const token = window.location.pathname.split('/connect/')[1];
    document.getElementById('command').textContent = `/jones connect ${token}`;
    
    function copyToClipboard() {
      navigator.clipboard.writeText(`/jones connect ${token}`);
      // Show success feedback
    }
  </script>
</body>
</html>
```

### Clawdbot: Handle /jones connect

This requires a Clawdbot skill or built-in handler.

**Option A: Built into Clawdbot core** (ideal)
- Clawdbot recognizes `/jones connect <token>` natively
- Calls jones.fitness API to validate and get config
- Auto-configures mcporter

**Option B: Jones bootstrap skill**
- User installs a minimal "jones-bootstrap" skill first
- This skill handles the `/jones connect` command
- Then installs the full Jones skills

**Validation endpoint:**

```
POST https://jones.fitness/api/validate-token
Body: { "token": "<jwt>" }

Response (success):
{
  "valid": true,
  "userId": "j57abc123def456",
  "mcpConfig": {
    "url": "https://mcp.jones.fitness",
    "headers": {
      "Authorization": "Bearer <long-lived-api-key>"
    }
  },
  "skills": [
    "jones-core",
    "jones-coach"
  ]
}

Response (error):
{
  "valid": false,
  "error": "Token expired"
}
```

**Note:** The short-lived JWT is exchanged for a long-lived API key. This way:
- Connect token expires quickly (security)
- API key lasts until subscription ends (convenience)

---

## MCP Server Authentication

After setup, every MCP request includes the API key:

```
Authorization: Bearer <api-key>
```

MCP server validates:
1. API key is valid
2. Associated user has active subscription
3. Extracts `userId` for Convex queries

```typescript
// MCP server middleware
async function validateApiKey(req, res, next) {
  const apiKey = req.headers.authorization?.split('Bearer ')[1];
  
  if (!apiKey) {
    return res.status(401).json({ error: "Missing API key" });
  }
  
  // Lookup API key in database
  const keyRecord = await db.apiKeys.findByKey(apiKey);
  
  if (!keyRecord) {
    return res.status(401).json({ error: "Invalid API key" });
  }
  
  if (!keyRecord.subscriptionActive) {
    return res.status(403).json({ error: "Subscription inactive" });
  }
  
  // Attach userId to request for use in tool handlers
  req.userId = keyRecord.userId;
  next();
}
```

---

## Subscription Enforcement

**When subscription lapses:**
1. MCP server rejects requests with 403
2. Clawdbot skill shows: "Your Jones subscription has expired. Renew at jones.fitness"
3. User can still use iOS app to view their data (just can't access via Clawdbot)

**When subscription renews:**
1. API key automatically works again
2. No re-connection needed

---

## Security Considerations

1. **Connect token is short-lived** (1 hour) — prevents token theft
2. **API key is long-lived but revocable** — can be rotated in settings
3. **userId never exposed to user** — only in signed tokens
4. **MCP server validates subscription** — no freeloading

---

## Implementation Checklist

### Phase 1: Backend
- [ ] Convex: `connect:generateToken` mutation
- [ ] Convex: `apiKeys` table for long-lived keys
- [ ] API: `/api/validate-token` endpoint
- [ ] MCP server: API key validation middleware

### Phase 2: iOS App
- [ ] "Connect to Clawdbot" button in settings
- [ ] Opens web page with token

### Phase 3: Web
- [ ] `/connect/<token>` page
- [ ] Copy to clipboard functionality
- [ ] Mobile-friendly design

### Phase 4: Clawdbot Integration
- [ ] `/jones connect` command handler
- [ ] Auto mcporter config
- [ ] Skill installation
- [ ] Success confirmation

### Phase 5: Polish
- [ ] Error handling (expired token, invalid subscription)
- [ ] Re-connect flow (if user needs new API key)
- [ ] Disconnect flow (revoke API key)

---

## Future Enhancements

- **QR Code:** Show QR on web page for desktop→mobile
- **Deep link:** `clawdbot://jones/connect/<token>` for native app users
- **Multiple Clawdbots:** Support connecting to multiple instances
- **API key rotation:** Settings to generate new key, revoke old
