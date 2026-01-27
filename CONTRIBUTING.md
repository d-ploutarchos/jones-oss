# Contributing to Jones

First off, thanks for considering contributing to Jones! 🏃

## How to Contribute

### Reporting Bugs

1. Check if the bug has already been reported in [Issues](https://github.com/d-ploutarchos/jones/issues)
2. If not, open a new issue using the bug report template
3. Include as much detail as possible: steps to reproduce, expected vs actual behavior, logs

### Suggesting Features

1. Open an issue with the `enhancement` label
2. Describe the feature and why it would be useful
3. Be open to discussion — we might have ideas to make it even better

### Pull Requests

1. Fork the repo
2. Create a branch: `feature/my-thing` or `fix/bug-description`
3. Make your changes
4. Test your changes locally
5. Open a PR with a clear description

### Development Setup

```bash
# Clone the repo
git clone https://github.com/d-ploutarchos/jones.git
cd jones

# Install dependencies
pnpm install

# Set up Convex (for backend development)
cd packages/convex
npx convex dev

# Run MCP server locally
cd apps/mcp-server
pnpm dev
```

## Code Style

- Use TypeScript where possible
- Run `pnpm lint` before committing
- Keep PRs focused — one feature/fix per PR

## Community Guidelines

- Be kind and respectful
- This is a side project maintained by humans
- Assume good intent
- Help others who are stuck

## Questions?

Open a [Discussion](https://github.com/d-ploutarchos/jones/discussions) or ask in the Clawdbot Discord.

---

Thank you for helping make Jones better! 🙏
