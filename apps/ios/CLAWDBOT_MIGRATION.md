# Jones iOS App - Clawdbot Migration Guide

## Overview

The Jones iOS app has been migrated from the Letta+Telegram architecture to be Clawdbot-compatible. This document outlines the key changes made.

## Key Changes

### 1. Onboarding Flow (ONB19)

**Before:** `ONB19MessengerSelectionView.swift`
- User selected Telegram or WhatsApp
- Deep link to Telegram bot
- Token-based linking flow

**After:** `ONB19MessengerSelectionView.swift` (updated in place)
- Generic "Connect Coach" screen
- Clawdbot-agnostic channel setup
- No platform-specific deep links
- Shows three channel features with emojis
- Note: File renamed conceptually but kept same filename for Xcode project compatibility

### 2. Onboarding State

**Added:** `coachConnected: Bool` field
- Replaces `messengerType` as the primary completion check
- `isComplete` validation now checks `coachConnected` instead of `messengerType`
- Legacy `messengerType` field preserved for backward compatibility

### 3. Onboarding Steps Enum

**Changed:** `.messengerSelection` → `.connectCoach`
- Updated progress key: `"messengerSelection"` → `"connectCoach"`
- Legacy mapping preserved for existing users
- View updated to use `ONB19ConnectCoachView`

### 4. Configuration

**Removed:** `TELEGRAM_BOT_USERNAME` from Config.plist
**Removed:** `telegramBotUsername` property from AppConfiguration.swift

### 5. Messaging Service

**Status:** Partially updated (compilation errors fixed)
- ✅ Removed `openTelegramDeepLink()` function (replaced with stub)
- ⏳ Remove link token flow (future work)
- ⏳ Update to Clawdbot channel linking (future work)

### 6. ContentView (Main Tab)

**Status:** ✅ Updated (compilation errors fixed)
- ✅ Removed `openTelegram()` function
- ✅ Updated `launchChat()` to show connected accounts sheet (Clawdbot-agnostic)
- Chat tab now opens settings sheet instead of Telegram deep link

### 7. Settings / Connected Accounts

**Status:** To be updated (Phase 4 continuation)
- Update `SET03ConnectedAccountsView.swift` to show Clawdbot channel status
- Add Clawdbot channel management UI

---

## Migration Impact

### Existing Users

**Onboarding:**
- Existing users with `messengerType` set will map to legacy flow
- `isComplete` validation ensures backward compatibility

**Data:**
- Convex profiles table still has `messengerType` field (for existing users)
- New users will use `coachConnected` field going forward

### New Users

- Onboarding flow uses generic "Connect Coach" screen
- No platform-specific setup during onboarding
- Channel linking happens post-onboarding via Clawdbot

---

## Next Steps

### Phase 4 Continuation (Not Yet Complete)

1. **MessagingService.swift**
   - Remove `generateLinkToken()` logic
   - Remove `openTelegramBot()` deep link
   - Add Clawdbot channel status check

2. **ContentView.swift**
   - Remove "Open Telegram" CTA
   - Add "Connect Coach" button (if not connected)
   - Show Clawdbot channel status

3. **SET03ConnectedAccountsView.swift**
   - Remove Telegram-specific UI
   - Add Clawdbot channel display
   - Add disconnect/reconnect flow

4. **Testing**
   - Verify onboarding flow works end-to-end
   - Test backward compatibility with existing users
   - Validate Clawdbot channel linking (when available)

---

## Implementation Notes

### Clawdbot Channel Linking (Future)

When Clawdbot channel linking is available:

1. **During Onboarding:**
   - ONB19ConnectCoachView opens Clawdbot channel selector
   - User chooses their preferred channel (Telegram/Discord/etc)
   - OAuth or token flow completes linking
   - `markCoachConnected()` called on success

2. **Post-Onboarding:**
   - Settings screen shows connected channel
   - User can disconnect/reconnect
   - Multiple channels supported (optional)

### Code Snippets

**Check if coach is connected:**
```swift
if viewModel.state.coachConnected {
    // Coach is connected via Clawdbot
} else {
    // Show "Connect Coach" button
}
```

**Mark coach as connected:**
```swift
viewModel.markCoachConnected()
```

**Legacy support:**
```swift
// Old users might have messengerType set
if viewModel.state.messengerType != nil || viewModel.state.coachConnected {
    // User has some form of messaging configured
}
```

---

## Testing Checklist

- [x] iOS app compiles without errors
- [ ] New user onboarding completes successfully
- [ ] ONB19MessengerSelectionView (Connect Coach) displays correctly
- [ ] `coachConnected` field saves to UserDefaults
- [ ] Progress syncs to Convex (onboardingProgress table)
- [ ] Existing users can still complete onboarding
- [ ] Settings screen doesn't crash (connected accounts)
- [ ] Health data sync still works
- [ ] Convex mutations use correct field names
- [ ] Chat tab opens settings sheet (not Telegram)

---

## Questions / Decisions

### Open Questions:
1. **Clawdbot Channel API:** What's the URL scheme or SDK for channel linking?
2. **Multiple Channels:** Should users be able to connect multiple channels?
3. **Migration Strategy:** Do we migrate existing Telegram-linked users to Clawdbot, or keep dual support?
4. **Disconnect Flow:** How should users disconnect their coach?

### Design Decisions Made:
- Generic "Connect Coach" instead of platform-specific selection
- Backward compatibility with `messengerType` for existing users
- Post-onboarding channel management (not during onboarding)
- Clawdbot-agnostic iOS app (no platform-specific code)

---

## Contributors

- Initial migration: Jones OSS Subagent
- Date: January 27, 2025
- Convex schema updates: TBD
- Clawdbot integration: TBD
