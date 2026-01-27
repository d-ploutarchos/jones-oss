---
name: jones-integrations
description: Third-party integrations for Jones. Hevy, Strava, and more.
homepage: https://jones.fitness
---

# jones-integrations

Connect Jones to your favorite fitness apps.

## Supported Integrations

### Hevy (Strength Training)

**Read:**
- Workout history
- Exercise library
- Personal records

**Write:**
- Push AI-generated workouts to Hevy
- Create workout templates

```bash
# Setup
mcporter auth hevy
```

### Strava (Cardio/Running/Cycling)

**Read:**
- Activity history
- Route data
- Effort analysis

**Write:**
- Log activities
- Update descriptions

```bash
# Setup
mcporter auth strava
```

### Future Integrations

- [ ] Whoop (direct API)
- [ ] Oura Ring
- [ ] Garmin Connect
- [ ] MyFitnessPal (nutrition)
- [ ] Cronometer (nutrition)

## Usage Examples

### Generate and Push a Workout

> "Create a push workout for today and add it to Hevy"

The agent will:
1. Check your recovery (jones-core)
2. Review recent workouts (avoid overlap)
3. Generate appropriate workout
4. Push to Hevy via integration

### Log a Run

> "I just ran 5k in 25 minutes, log it to Strava"

## Adding New Integrations

Integrations are MCP tools. To add a new one:

1. Add the tool to `apps/mcp-server/src/integrations/`
2. Register in the MCP server
3. Document in this skill

PRs welcome for new integrations!
