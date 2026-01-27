# Jones iOS App

## Project Structure

```
JonesApp/
├── JonesApp/           # Main iOS app
│   └── Core/
│       ├── Services/   # iOS-specific services
│       └── Models/     # Data models
├── JonesWatch/         # watchOS app
│   └── Services/
│       ├── WatchHealthKitManager.swift  # HealthKit subscriptions
│       └── WatchSyncService.swift       # Convex sync
└── Shared/             # Shared between iOS and watchOS
    └── ConvexClient.swift  # HTTP client for Convex
```

## Setup Instructions

### 1. Create Xcode Project

1. Open Xcode → File → New → Project
2. Select **iOS App**
3. Product Name: `JonesApp`
4. Organization Identifier: `com.jones`
5. Interface: SwiftUI
6. Language: Swift

### 2. Add watchOS Target

1. File → New → Target
2. Select **watchOS** → **App**
3. Product Name: `JonesWatch`
4. Embed in Companion App: `JonesApp`

### 3. Add Source Files

Copy these files into your Xcode project:

**Shared (both targets):**
- `Shared/ConvexClient.swift` → Add to both iOS and watchOS targets

**watchOS only:**
- `JonesWatch/Services/WatchHealthKitManager.swift`
- `JonesWatch/Services/WatchSyncService.swift`
- `JonesWatch/JonesWatchApp.swift`

### 4. Configure HealthKit

**For watchOS target:**

1. Select JonesWatch target → Signing & Capabilities
2. Click "+ Capability" → Add **HealthKit**
3. Enable:
   - ✅ Health Records (if available)
   - ✅ Background Delivery

**Info.plist additions (watchOS):**
```xml
<key>NSHealthShareUsageDescription</key>
<string>Jones needs access to your health data to provide personalized coaching based on your sleep, workouts, and recovery metrics.</string>

<key>NSHealthUpdateUsageDescription</key>
<string>Jones may record workout data to track your progress.</string>

<key>UIBackgroundModes</key>
<array>
    <string>healthkit-background-delivery</string>
</array>
```

### 5. Configure Convex URL

Update `WatchSyncService.swift` with your Convex deployment URL:

```swift
private static var deploymentURL: String {
    // Replace with your actual Convex URL
    "https://your-project.convex.cloud"
}
```

Or set the `CONVEX_URL` environment variable in your scheme.

### 6. Authentication Integration

The Watch app needs a user ID to sync data. Options:

**Option A: WatchConnectivity (Recommended)**
- iOS app sends userId to Watch after login
- Store in UserDefaults/Keychain
- Watch reads on launch

**Option B: Independent Auth**
- User enters code on Watch
- Exchange for userId via Convex query

## Data Flow

```
┌─────────────────┐     ┌─────────────────┐     ┌─────────────────┐
│  Apple Watch    │────>│  WatchSync      │────>│    Convex       │
│  HealthKit      │     │  Service        │     │  healthIngestion│
└─────────────────┘     └─────────────────┘     └─────────────────┘
         │                      │                        │
         │ HKObserverQuery      │ HTTP POST              │ Write to
         │ (background)         │ mutation               │ sleepLogs/
         │                      │                        │ workoutLogs
         ▼                      ▼                        ▼
   Sleep/Workout         Transform to              agentEvent
   detected              Jones schema              triggered
```

## Key Components

### WatchHealthKitManager
- Requests HealthKit permissions
- Subscribes to workout/sleep/HRV updates via `HKObserverQuery`
- Enables background delivery for near-realtime sync
- Fetches historic data for onboarding backfill

### WatchSyncService
- Transforms HealthKit samples → Jones schema
- Calls Convex mutations via HTTP
- Queues failed syncs for retry (offline support)
- Distinguishes `realtime` vs `backfill` ingestion modes

### ConvexClient
- Generic HTTP client for Convex mutations/queries
- Handles offline queue with persistence
- Shared between iOS and watchOS

## Testing

### Simulator Testing
HealthKit is limited in Simulator. Use a real Apple Watch for:
- Background delivery
- Actual workout detection
- Sleep tracking

### Manual Testing Flow
1. Build and run on Watch
2. Grant HealthKit permissions
3. Start a workout on Watch
4. End workout
5. Check Convex Dashboard for `workoutLogs` entry
6. Verify `agentEvents` table has `workout_completed` event

### Expected Latency
- Workout end → Convex write: **1-2 minutes**
- Sleep end → Convex write: **1-2 minutes**
- Agent message to user: **3-5 minutes total**

## Troubleshooting

**"No health data syncing"**
- Check HealthKit permissions in Watch Settings → Privacy → Health
- Verify background delivery is enabled in capabilities
- Check Console.app for `[WatchSyncService]` logs

**"Mutations failing"**
- Verify Convex URL is correct
- Check network connectivity (Watch needs WiFi or iPhone nearby)
- Look for queued items in `pendingSyncCount`

**"Background sync not working"**
- Ensure `healthkit-background-delivery` is in Info.plist
- Background delivery only triggers when Watch is locked/screen off
- Can take a few minutes after workout ends
