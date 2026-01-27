# Jones Cloud

Don't want to self-host? Jones Cloud handles the infrastructure for you.

## What's Included

- ✅ Managed Convex backend (your data, our infrastructure)
- ✅ MCP Server endpoint (always online, auto-updated)
- ✅ One-click MCPorter configuration
- ✅ iOS app works out of the box
- ✅ Automatic updates
- ✅ Priority support

## Pricing

**$12/month** or **$99/year**

[Get started →](https://jones.fitness/signup)

## Setup (60 seconds)

### 1. Sign up
Go to [jones.fitness/signup](https://jones.fitness/signup) and create an account.

### 2. Configure MCPorter
After signup, you'll see your personal setup command:

```bash
mcporter config import https://jones.fitness/setup/abc123xyz
```

Run this in your terminal. Done.

### 3. Install iOS App
Download from the App Store (or TestFlight during beta).

Sign in with your Jones Cloud account. The app auto-configures to use your cloud backend.

### 4. Grant Permissions
The app will ask for Apple Health access. Grant it.

Initial sync takes 1-2 minutes depending on how much health data you have.

### 5. Test It
Ask your Clawdbot:
> "What's my Jones health summary?"

If you see your health data, you're all set! 🎉

## FAQ

### Where is my data stored?
Your health data is stored in an isolated Convex deployment. Each user gets their own database.

### Can I export my data?
Yes. Go to [jones.fitness/settings](https://jones.fitness/settings) → Export Data.

### Can I switch to self-hosted later?
Yes. Export your data, then follow the [self-hosting guide](self-hosting.md).

### What happens if I cancel?
Your data is retained for 30 days. After that, it's deleted. You can export anytime before deletion.

### Is my data used for training?
No. Your health data is yours. We don't access it, share it, or use it for anything other than serving it back to you.

## Support

- Email: support@jones.fitness
- Discord: #jones channel in Clawdbot Discord

---

[jones.fitness](https://jones.fitness)
