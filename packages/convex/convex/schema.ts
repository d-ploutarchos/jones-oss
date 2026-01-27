import { defineSchema, defineTable } from "convex/server";
import { v } from "convex/values";

export default defineSchema({
  // ═══════════════════════════════════════════════════════════════════════════
  // CORE TABLES
  // ═══════════════════════════════════════════════════════════════════════════

  profiles: defineTable({
    // Identity
    tokenIdentifier: v.string(), // Auth provider token
    name: v.string(),
    email: v.optional(v.string()),

    // Onboarding data
    biologicalSex: v.optional(
      v.union(
        v.literal("male"),
        v.literal("female"),
        v.literal("prefer_not_to_say")
      )
    ),
    age: v.optional(v.number()),
    heightCm: v.optional(v.number()),
    weightKg: v.optional(v.number()),
    trainingFrequency: v.optional(
      v.union(
        v.literal("1-2"),
        v.literal("3-4"),
        v.literal("5-6"),
        v.literal("7+")
      )
    ),
    trainingModalities: v.optional(v.array(v.string())),
    trainingLocations: v.optional(v.array(v.string())),
    wearableType: v.optional(
      v.union(
        v.literal("apple_watch"),
        v.literal("whoop"),
        v.literal("oura"),
        v.literal("none")
      )
    ),
    // Channel binding (Clawdbot-managed)
    channelType: v.optional(v.string()),
    channelId: v.optional(v.string()),
    channelMetadata: v.optional(v.any()),

    // Onboarding progress (draft data until completion)
    onboardingProgress: v.optional(
      v.object({
        currentStep: v.string(), // e.g., "firstName", "goals", "wearableConnection"
        firstName: v.optional(v.string()),
        biologicalSex: v.optional(v.string()),
        unitSystem: v.optional(v.string()),
        age: v.optional(v.number()),
        heightCm: v.optional(v.number()),
        weightKg: v.optional(v.number()),
        rankedGoals: v.optional(v.array(v.string())),
        trainingFrequency: v.optional(v.string()),
        trainingModalities: v.optional(v.array(v.string())),
        trainingLocations: v.optional(v.array(v.string())),
        wearableType: v.optional(v.string()),
        channelType: v.optional(v.string()),
        channelId: v.optional(v.string()),
        channelMetadata: v.optional(v.any()),
        updatedAt: v.number(),
      })
    ),

    // Goals (from onboarding - matches FitnessGoal enum in iOS)
    primaryGoal: v.optional(
      v.union(
        v.literal("performance"),
        v.literal("aesthetics"),
        v.literal("health_longevity"),
        v.literal("mental_wellbeing"),
        v.literal("weight_goal")
      )
    ),
    goals: v.optional(v.array(v.string())), // Additional goals

    // Preferences
    timezone: v.string(), // e.g., "Europe/London"
    units: v.union(v.literal("metric"), v.literal("imperial")),
    weekStartDay: v.optional(
      v.union(v.literal("monday"), v.literal("sunday"))
    ),

    // B2B (studio membership)
    studioId: v.optional(v.id("studios")), // Primary studio affiliation

    // Status
    status: v.optional(
      v.union(
        v.literal("active"), // < 3 days since last data
        v.literal("slipping"), // 3-14 days
        v.literal("dormant") // > 14 days
      )
    ),
    lastActiveAt: v.optional(v.number()),

    // B2B billing (strict activity tracking)
    lastBillableActivityAt: v.optional(v.number()), // For rev-share calculation
    lastBillableActivityType: v.optional(
      v.union(
        v.literal("app_open"),
        v.literal("workout_log"),
        v.literal("meal_log"),
        v.literal("checkin"),
        v.literal("message_reply"),
        v.literal("link_click"),
        v.literal("class_booking")
      )
    ),

    // Access Control (B2B Admin)
    role: v.optional(
      v.union(
        v.literal("user"), // Default: Regular app user
        v.literal("studio_admin"), // Studio owner/manager (sees Studio Dashboard)
        v.literal("super_admin") // Jones internal team (God Mode)
      )
    ),

    // Lifecycle
    onboardingCompletedAt: v.optional(v.number()),
    createdAt: v.number(),
    updatedAt: v.optional(v.number()),

    // Magic Moment Analysis (onboarding insights from Claude)
    magicMomentAnalysis: v.optional(
      v.object({
        // Status for UI state machine (server-driven)
        status: v.union(
          v.literal("pending"), // Analysis triggered, not complete
          v.literal("ready"), // Full insights available
          v.literal("insufficient"), // < 7 days of data
          v.literal("failed") // Claude API failed, fallback used
        ),

        // Computed metrics (always present when status != pending)
        metrics: v.optional(
          v.object({
            dataWindowDays: v.number(),
            workoutCount: v.number(),
            avgWorkoutsPerWeek: v.number(),
            dominantWorkoutType: v.optional(v.string()),
            avgSleepMinutes: v.optional(v.number()),  // Optional - may have no sleep data
            avgWeekdaySleepMinutes: v.optional(v.number()),
            avgWeekendSleepMinutes: v.optional(v.number()),
            avgRecoveryScore: v.optional(v.number()),
            avgStrainScore: v.optional(v.number()),
            avgHRV: v.optional(v.number()),
          })
        ),

        // Insights (present when status = ready OR failed with fallback)
        insights: v.optional(
          v.object({
            training: v.object({ headline: v.string(), subtext: v.string() }),
            recovery: v.object({ headline: v.string(), subtext: v.string() }),
            sleep: v.object({ headline: v.string(), subtext: v.string() }),
            wow: v.optional(
              v.object({ headline: v.string(), followup: v.string() })
            ),
            generatedBy: v.union(v.literal("claude"), v.literal("fallback")),
          })
        ),

        // Metadata
        generatedAt: v.optional(v.number()),
        model: v.optional(v.string()),
        claudeRequestMs: v.optional(v.number()),
      })
    ),
  })
    .index("by_tokenIdentifier", ["tokenIdentifier"])
    .index("by_channel", ["channelType", "channelId"])
    .index("by_status", ["status"])
    .index("by_studioId", ["studioId"])
    .index("by_role", ["role"]),

  goals: defineTable({
    userId: v.id("profiles"),

    // Goal definition
    type: v.union(
      v.literal("weight"),
      v.literal("strength"),
      v.literal("consistency"),
      v.literal("body_comp"),
      v.literal("nutrition"),
      v.literal("custom")
    ),
    name: v.string(), // "Lose 5kg", "Bench 100kg"

    // Metrics
    targetMetric: v.string(), // "weight_kg", "bench_1rm"
    startValue: v.number(),
    targetValue: v.number(),
    currentValue: v.number(),

    // Timeline
    startDate: v.string(), // ISO date
    targetDate: v.optional(v.string()),

    // Status
    status: v.union(
      v.literal("active"),
      v.literal("achieved"),
      v.literal("paused"),
      v.literal("abandoned")
    ),

    // Milestones
    milestones: v.optional(
      v.array(
        v.object({
          value: v.number(),
          name: v.string(),
          achievedAt: v.optional(v.number()),
        })
      )
    ),

    createdAt: v.number(),
    updatedAt: v.number(),
  })
    .index("by_user", ["userId"])
    .index("by_user_status", ["userId", "status"]),

  devices: defineTable({
    userId: v.id("profiles"),

    // Device info
    type: v.union(
      v.literal("apple_watch"),
      v.literal("garmin"),
      v.literal("whoop"),
      v.literal("oura"),
      v.literal("fitbit")
    ),
    name: v.optional(v.string()), // "John's Apple Watch"

    // Connection
    lastSyncAt: v.optional(v.number()),
    syncStatus: v.union(
      v.literal("connected"),
      v.literal("syncing"),
      v.literal("error"),
      v.literal("disconnected")
    ),

    // Metadata
    createdAt: v.number(),
  }).index("by_user", ["userId"]),

  // ═══════════════════════════════════════════════════════════════════════════
  // HEALTH DATA TABLES
  // ═══════════════════════════════════════════════════════════════════════════

  sleepLogs: defineTable({
    userId: v.id("profiles"),

    // Timing
    date: v.string(), // ISO date of wake-up
    startTime: v.number(), // Unix timestamp
    endTime: v.number(),
    durationMinutes: v.number(),

    // Quality metrics
    quality: v.optional(
      v.object({
        score: v.optional(v.number()), // 0-100
        efficiency: v.optional(v.number()), // Percentage
      })
    ),

    // Stages (minutes)
    stages: v.optional(
      v.object({
        awake: v.optional(v.number()),
        light: v.optional(v.number()),
        deep: v.optional(v.number()),
        rem: v.optional(v.number()),
      })
    ),

    // Biometrics during sleep
    hrvOvernight: v.optional(v.number()), // Average HRV in ms
    rhrOvernight: v.optional(v.number()), // Resting HR in bpm
    respiratoryRate: v.optional(v.number()), // Breaths per minute

    // Source
    source: v.union(v.literal("apple_watch"), v.literal("apple_health"), v.literal("manual")),

    createdAt: v.number(),
  })
    .index("by_user_date", ["userId", "date"])
    .index("by_user_created", ["userId", "createdAt"]),

  workoutLogs: defineTable({
    userId: v.id("profiles"),

    // Timing
    date: v.string(), // ISO date
    startTime: v.number(),
    endTime: v.number(),
    durationMinutes: v.number(),

    // Classification
    type: v.union(
      v.literal("strength"),
      v.literal("cardio"),
      v.literal("hiit"),
      v.literal("flexibility"),
      v.literal("sport"),
      v.literal("other")
    ),
    name: v.optional(v.string()), // "Push Day", "Morning Run"

    // Exercises (strength)
    exercises: v.optional(
      v.array(
        v.object({
          name: v.string(),
          sets: v.array(
            v.object({
              weight: v.optional(v.number()), // kg
              reps: v.optional(v.number()),
              duration: v.optional(v.number()), // seconds
              distance: v.optional(v.number()), // meters
              rpe: v.optional(v.number()), // 1-10
            })
          ),
        })
      )
    ),

    // Cardio metrics
    cardio: v.optional(
      v.object({
        distance: v.optional(v.number()), // meters
        avgHeartRate: v.optional(v.number()),
        maxHeartRate: v.optional(v.number()),
        calories: v.optional(v.number()),
        avgPace: v.optional(v.number()), // seconds per km
        // Heart rate zone breakdown (time spent in each zone)
        heartRateZones: v.optional(
          v.object({
            zone1Seconds: v.optional(v.number()), // Recovery (<60% max HR)
            zone2Seconds: v.optional(v.number()), // Aerobic (60-70%)
            zone3Seconds: v.optional(v.number()), // Tempo (70-80%)
            zone4Seconds: v.optional(v.number()), // Threshold (80-90%)
            zone5Seconds: v.optional(v.number()), // VO2max (90%+)
          })
        ),
      })
    ),

    // Computed
    totalVolumeKg: v.optional(v.number()), // Sum of weight × reps

    // Linking
    dailyPlanId: v.optional(v.id("dailyPlans")), // If from a plan
    adherenceScore: v.optional(v.number()), // 0-100 vs plan

    // Source
    source: v.union(
      v.literal("manual"),
      v.literal("apple_watch"),
      v.literal("apple_health"),
      v.literal("strava")
    ),

    createdAt: v.number(),
  })
    .index("by_user_date", ["userId", "date"])
    .index("by_user_type", ["userId", "type"]),

  mealLogs: defineTable({
    userId: v.id("profiles"),

    // Timing
    date: v.string(), // ISO date
    time: v.number(), // Unix timestamp
    mealType: v.union(
      v.literal("breakfast"),
      v.literal("lunch"),
      v.literal("dinner"),
      v.literal("snack")
    ),

    // Food items
    items: v.array(
      v.object({
        name: v.string(),
        quantity: v.number(),
        unit: v.string(), // "g", "ml", "serving"

        // Macros (per item, adjusted for quantity)
        calories: v.number(),
        protein: v.number(), // grams
        carbs: v.number(),
        fat: v.number(),
        fiber: v.optional(v.number()),

        // Source tracking
        source: v.union(
          v.literal("food_cache"),
          v.literal("user_history"),
          v.literal("llm_estimate"),
          v.literal("barcode"),
          v.literal("manual")
        ),
        confidence: v.optional(v.number()), // 0-1 for LLM estimates
        foodCacheId: v.optional(v.id("foodCache")),
      })
    ),

    // Totals (computed)
    totalCalories: v.number(),
    totalProtein: v.number(),
    totalCarbs: v.number(),
    totalFat: v.number(),

    // Input method
    inputMethod: v.union(
      v.literal("search"),
      v.literal("barcode"),
      v.literal("quick_add"),
      v.literal("voice"),
      v.literal("photo")
    ),
    rawInput: v.optional(v.string()), // Original text for quick add

    createdAt: v.number(),
  })
    .index("by_user_date", ["userId", "date"])
    .index("by_user_meal", ["userId", "mealType"]),

  discreteEventsV2: defineTable({
    userId: v.id("profiles"),

    // Event type
    type: v.string(), // "heart_rate", "steps", "sleep_analysis", etc.

    // Timing
    startTime: v.number(),
    endTime: v.number(),

    // Value (flexible based on type)
    value: v.number(),
    unit: v.string(),

    // Metadata
    metadata: v.optional(v.any()),

    // Source
    source: v.string(),
    sourceId: v.optional(v.string()), // For deduplication

    // Ingestion mode
    ingestionMode: v.union(
      v.literal("realtime"),
      v.literal("backfill"),
      v.literal("manual")
    ),

    createdAt: v.number(),
  })
    .index("by_user_type_time", ["userId", "type", "startTime"])
    .index("by_sourceId", ["sourceId"]),

  healthSnapshots: defineTable({
    userId: v.id("profiles"),
    date: v.string(), // ISO date

    // Sleep
    sleepDurationMinutes: v.optional(v.number()),
    sleepScore: v.optional(v.number()),

    // Heart
    restingHeartRate: v.optional(v.number()),
    hrvAverage: v.optional(v.number()),

    // Activity
    steps: v.optional(v.number()),
    activeCalories: v.optional(v.number()),
    workoutMinutes: v.optional(v.number()),

    // Nutrition (if logged)
    totalCalories: v.optional(v.number()),
    totalProtein: v.optional(v.number()),

    // Computed (from dailyScores)
    recoveryScore: v.optional(v.number()),
    strainScore: v.optional(v.number()),

    createdAt: v.number(),
    updatedAt: v.number(),
  }).index("by_user_date", ["userId", "date"]),

  healthSnapshotUpdates: defineTable({
    userId: v.id("profiles"),
    date: v.string(), // ISO date

    restingHeartRate: v.optional(v.number()),
    hrvAverage: v.optional(v.number()),
    steps: v.optional(v.number()),
    activeCalories: v.optional(v.number()),

    createdAt: v.number(),
  }).index("by_user_date", ["userId", "date"]),

  healthSnapshotMergeQueue: defineTable({
    userId: v.id("profiles"),
    date: v.string(), // ISO date
    mergeAfter: v.number(),
    updatedAt: v.number(),
    lockedAt: v.optional(v.number()),
  }).index("by_user_date", ["userId", "date"]),

  // ═══════════════════════════════════════════════════════════════════════════
  // COACHING TABLES
  // ═══════════════════════════════════════════════════════════════════════════

  dailyPlans: defineTable({
    userId: v.id("profiles"),
    date: v.string(), // ISO date

    // Workout plan
    workout: v.optional(
      v.object({
        type: v.string(), // "push", "pull", "legs", "rest", "cardio"
        name: v.string(),
        exercises: v.optional(
          v.array(
            v.object({
              name: v.string(),
              sets: v.number(),
              reps: v.optional(v.string()), // "8-12" or "8"
              weight: v.optional(v.string()), // "80kg" or "RPE 8"
              notes: v.optional(v.string()),
            })
          )
        ),
        estimatedDuration: v.optional(v.number()), // minutes
        coachNote: v.optional(v.string()),
      })
    ),

    // Rest day
    isRestDay: v.boolean(),
    restReason: v.optional(v.string()), // "Recovery", "Scheduled", "Low readiness"

    // Nutrition targets
    nutritionTargets: v.optional(
      v.object({
        calories: v.optional(v.number()),
        protein: v.optional(v.number()),
        carbs: v.optional(v.number()),
        fat: v.optional(v.number()),
      })
    ),

    // State
    status: v.union(
      v.literal("active"),
      v.literal("completed"),
      v.literal("skipped"),
      v.literal("modified")
    ),

    // Linking
    dailyScoresId: v.optional(v.id("dailyScores")),
    ghostPlanId: v.optional(v.id("ghostPlans")),

    createdAt: v.number(),
    updatedAt: v.optional(v.number()),
  }).index("by_user_date", ["userId", "date"]),

  ghostPlans: defineTable({
    userId: v.id("profiles"),
    date: v.string(), // ISO date

    // Source determines plan type (CRITICAL for B2B)
    source: v.union(
      v.literal("studio_class"), // B2B: Recommended class from studio
      v.literal("template"), // D2C: Generated workout from program
      v.literal("rest") // Either: Rest/recovery day
    ),

    // For studio_class source (B2B users)
    studioOfferingId: v.optional(v.id("studioOfferings")),
    studioScheduleId: v.optional(v.id("studioSchedule")),

    // For template source (D2C users)
    workout: v.optional(
      v.object({
        type: v.string(),
        name: v.string(),
        exercises: v.optional(
          v.array(
            v.object({
              name: v.string(),
              sets: v.number(),
              reps: v.string(),
              weight: v.optional(v.string()),
            })
          )
        ),
        estimatedDuration: v.number(),
      })
    ),

    // Common fields
    reasoning: v.string(), // "High recovery → HIIT class" or "Recovery day"
    recoveryScore: v.number(), // Recovery score at time of plan creation
    programWeek: v.optional(v.number()), // D2C only
    programDay: v.optional(v.number()), // D2C only

    // Whether it was surfaced
    surfacedAs: v.optional(
      v.union(
        v.literal("prescribed"),
        v.literal("suggested"),
        v.literal("on_request") // User asked "what should I do?"
      )
    ),
    surfacedAt: v.optional(v.number()),

    createdAt: v.number(),
  }).index("by_user_date", ["userId", "date"]),

  dailyScores: defineTable({
    userId: v.id("profiles"),
    date: v.string(), // ISO date

    // ═══════════════════════════════════════════════════════════════════
    // RECOVERY SCORE (0-100) — How ready your body is to perform
    // Calculated from: HRV, RHR, sleep quality
    // ═══════════════════════════════════════════════════════════════════
    recoveryScore: v.number(),
    recoveryLabel: v.union(
      v.literal("peak"), // 85-100 (green)
      v.literal("good"), // 70-84 (green)
      v.literal("moderate"), // 50-69 (yellow)
      v.literal("low"), // 30-49 (red)
      v.literal("recovery") // 0-29 (red)
    ),
    recoveryComponents: v.object({
      hrv: v.object({
        value: v.number(), // ms
        baseline: v.number(), // 7-day rolling average
        percentChange: v.number(),
        contribution: v.number(), // Points contributed to score
      }),
      rhr: v.object({
        value: v.number(), // bpm
        baseline: v.number(),
        percentChange: v.number(),
        contribution: v.number(),
      }),
      sleepQuality: v.object({
        efficiency: v.number(), // Percentage
        contribution: v.number(),
      }),
    }),

    // ═══════════════════════════════════════════════════════════════════
    // SLEEP SCORE (0-100) — How well you slept last night
    // Calculated from: Duration, efficiency, stages
    // ═══════════════════════════════════════════════════════════════════
    sleepScore: v.number(),
    sleepLabel: v.union(
      v.literal("excellent"), // 85-100 (green)
      v.literal("good"), // 70-84 (green)
      v.literal("fair"), // 50-69 (yellow)
      v.literal("poor") // 0-49 (red)
    ),
    sleepComponents: v.object({
      duration: v.object({
        hours: v.number(),
        targetHours: v.number(), // User's target (default 8)
        contribution: v.number(),
      }),
      efficiency: v.object({
        percentage: v.number(), // Time asleep / time in bed
        contribution: v.number(),
      }),
      stages: v.optional(
        v.object({
          deepMinutes: v.number(),
          remMinutes: v.number(),
          contribution: v.number(),
        })
      ),
    }),
    sleepLogId: v.optional(v.id("sleepLogs")), // Reference to source data

    // ═══════════════════════════════════════════════════════════════════
    // STRAIN SCORE (0-100) — How hard you've pushed today
    // Calculated from: Activity, workouts, heart rate zones
    // Accumulates throughout the day (starts at 0, increases with activity)
    // ═══════════════════════════════════════════════════════════════════
    strainScore: v.number(),
    strainLabel: v.union(
      v.literal("restorative"), // 0-29 (light day)
      v.literal("low"), // 30-49
      v.literal("moderate"), // 50-69
      v.literal("high"), // 70-84
      v.literal("overreaching") // 85-100 (may need extra recovery)
    ),
    strainComponents: v.object({
      activityCalories: v.number(),
      workoutMinutes: v.number(),
      weightedMinutes: v.optional(v.number()), // Duration × intensity multiplier
      durationStrain: v.optional(v.number()), // Contribution from weighted duration
      calorieStrain: v.optional(v.number()), // Contribution from calories
      avgHeartRatePercent: v.optional(v.number()), // % of max HR
      peakHeartRatePercent: v.optional(v.number()),
    }),

    // ═══════════════════════════════════════════════════════════════════
    // TRAINING RECOMMENDATION (derived from all three scores)
    // ═══════════════════════════════════════════════════════════════════
    trainingRecommendation: v.union(
      v.literal("push_hard"), // High recovery + low strain
      v.literal("normal"), // Good recovery
      v.literal("reduce_intensity"), // Moderate recovery
      v.literal("active_recovery"), // Low recovery
      v.literal("rest") // Very low recovery or high strain
    ),

    // Timing
    calculatedAt: v.number(), // When scores were calculated
    createdAt: v.number(),
    updatedAt: v.optional(v.number()),
  }).index("by_user_date", ["userId", "date"]),

  messageHistory: defineTable({
    userId: v.id("profiles"),

    // Message
    type: v.union(
      v.literal("morning_briefing"),
      v.literal("post_workout"),
      v.literal("evening_review"),
      v.literal("weekly_summary"),
      v.literal("check_in_reminder"),
      v.literal("insight"),
      v.literal("reply"),
      v.literal("user_message") // Incoming messages from user
    ),
    content: v.string(),
    direction: v.union(v.literal("inbound"), v.literal("outbound")),

    // Delivery
    channelType: v.string(),
    channelId: v.optional(v.string()),
    channelMetadata: v.optional(v.any()),

    // For outbound: how many chunks were sent
    chunkCount: v.optional(v.number()),

    // Timing
    deliveredAt: v.number(),

    createdAt: v.number(),
  })
    .index("by_user_time", ["userId", "createdAt"])
    .index("by_user_type", ["userId", "type"]),

  // ═══════════════════════════════════════════════════════════════════════════
  // PROGRESS TABLES
  // ═══════════════════════════════════════════════════════════════════════════

  weeklyCheckIns: defineTable({
    userId: v.id("profiles"),

    // Week tracking
    weekNumber: v.number(), // Weeks since first check-in
    checkInDate: v.string(), // ISO date

    // Weight
    weight: v.optional(
      v.object({
        value: v.number(),
        unit: v.union(v.literal("kg"), v.literal("lbs")),
        source: v.union(v.literal("apple_health"), v.literal("manual")),
      })
    ),

    // Photo references
    photoFront: v.optional(v.id("progressPhotos")),
    photoSide: v.optional(v.id("progressPhotos")),
    photoBack: v.optional(v.id("progressPhotos")),

    // Status
    completedAt: v.optional(v.number()),
    skipped: v.boolean(),
    skipReason: v.optional(v.string()),

    createdAt: v.number(),
  })
    .index("by_user_week", ["userId", "weekNumber"])
    .index("by_user_date", ["userId", "checkInDate"]),

  progressPhotos: defineTable({
    userId: v.id("profiles"),

    // Classification
    weekNumber: v.number(),
    angle: v.union(v.literal("front"), v.literal("side"), v.literal("back")),

    // Storage
    imageStorageId: v.id("_storage"),
    thumbnailStorageId: v.optional(v.id("_storage")),

    // Capture info
    capturedAt: v.number(),

    // AI analysis (Phase 2+)
    metadata: v.optional(
      v.object({
        // Consistency feedback
        lightingScore: v.optional(v.number()), // 0-1
        poseScore: v.optional(v.number()),
        distanceScore: v.optional(v.number()),
        consistencyWarnings: v.optional(v.array(v.string())),

        // Body composition (Phase 3, experimental)
        aiBodyFatEstimate: v.optional(v.number()),
        aiConfidence: v.optional(v.number()),
      })
    ),

    createdAt: v.number(),
  })
    .index("by_user_week", ["userId", "weekNumber"])
    .index("by_user_angle", ["userId", "angle"]),

  dexaScans: defineTable({
    userId: v.id("profiles"),

    // Scan info
    scanDate: v.string(), // ISO date
    facility: v.optional(v.string()),

    // Core metrics
    metrics: v.object({
      totalBodyFatPct: v.number(),
      leanMassKg: v.number(),
      fatMassKg: v.number(),
      boneMineralDensity: v.optional(v.number()),
      visceralFatArea: v.optional(v.number()), // cm²

      // Regional breakdown
      regional: v.optional(
        v.object({
          arms: v.object({
            fatPct: v.number(),
            leanMassKg: v.number(),
          }),
          legs: v.object({
            fatPct: v.number(),
            leanMassKg: v.number(),
          }),
          trunk: v.object({
            fatPct: v.number(),
            leanMassKg: v.number(),
          }),
        })
      ),
    }),

    // Source document
    sourceFileId: v.optional(v.id("_storage")),
    inputMethod: v.union(
      v.literal("pdf_upload"),
      v.literal("photo"),
      v.literal("manual")
    ),

    // Extraction confidence (for AI-extracted)
    extractionConfidence: v.optional(v.number()),

    notes: v.optional(v.string()),
    createdAt: v.number(),
  }).index("by_user_date", ["userId", "scanDate"]),

  // ═══════════════════════════════════════════════════════════════════════════
  // NUTRITION TABLES
  // ═══════════════════════════════════════════════════════════════════════════

  foodCache: defineTable({
    // Lookup keys
    barcode: v.optional(v.string()),
    name: v.string(),
    nameNormalized: v.string(), // Lowercase, trimmed for search

    // Nutrition per 100g
    nutritionPer100g: v.object({
      calories: v.number(),
      protein: v.number(),
      carbs: v.number(),
      fat: v.number(),
      fiber: v.optional(v.number()),
      sugar: v.optional(v.number()),
      sodium: v.optional(v.number()),
    }),

    // Serving info
    servingSize: v.optional(v.number()), // grams
    servingUnit: v.optional(v.string()), // "cup", "piece"

    // Source
    source: v.union(
      v.literal("open_food_facts"),
      v.literal("usda"),
      v.literal("manual")
    ),
    sourceId: v.optional(v.string()),

    // Cache management
    lastVerifiedAt: v.number(),
    createdAt: v.number(),
  })
    .index("by_barcode", ["barcode"])
    .index("by_name", ["nameNormalized"]),

  userFoodHistory: defineTable({
    userId: v.id("profiles"),

    // Food reference
    name: v.string(),
    foodCacheId: v.optional(v.id("foodCache")),

    // User's typical portion
    typicalQuantity: v.number(),
    typicalUnit: v.string(),

    // Nutrition (for this portion)
    calories: v.number(),
    protein: v.number(),
    carbs: v.number(),
    fat: v.number(),

    // Usage stats
    timesLogged: v.number(),
    lastLoggedAt: v.number(),

    // Common meal associations
    commonMealTypes: v.optional(v.array(v.string())), // ["breakfast", "snack"]

    createdAt: v.number(),
  })
    .index("by_user_recent", ["userId", "lastLoggedAt"])
    .index("by_user_frequent", ["userId", "timesLogged"]),

  // ═══════════════════════════════════════════════════════════════════════════
  // AGENT TABLES
  // ═══════════════════════════════════════════════════════════════════════════

  agentEvents: defineTable({
    userId: v.id("profiles"),

    // Event
    type: v.string(), // "morning_trigger", "workout_completed", "user_message"
    payload: v.any(), // Event-specific data

    // Processing state
    status: v.union(
      v.literal("pending"),
      v.literal("processing"),
      v.literal("completed"),
      v.literal("failed"),
      v.literal("skipped")
    ),

    // Idempotency
    idempotencyKey: v.string(), // `${userId}:${type}:${date}`

    // Processing info
    processedAt: v.optional(v.number()),
    error: v.optional(v.string()),
    retryCount: v.optional(v.number()),

    // Scheduling
    scheduledFor: v.optional(v.number()),

    createdAt: v.number(),
  })
    .index("by_status_scheduled", ["status", "scheduledFor"])
    .index("by_idempotencyKey", ["idempotencyKey"])
    .index("by_user_status", ["userId", "status"]),

  agentState: defineTable({
    userId: v.id("profiles"),

    // Current program state
    programWeek: v.number(),
    programDay: v.number(),
    programPhase: v.optional(v.string()), // "base", "build", "peak", "deload"

    // Conversation context
    lastInteractionAt: v.optional(v.number()),
    pendingFollowUp: v.optional(v.string()),

    // Learning state
    learnedPreferences: v.optional(v.any()), // Structured preferences

    updatedAt: v.number(),
  }).index("by_user", ["userId"]),

  eventLocks: defineTable({
    // Lock key
    lockKey: v.string(), // `user:${userId}`

    // Lock holder
    holderId: v.string(), // UUID of the process holding the lock

    // Timing
    acquiredAt: v.number(),
    expiresAt: v.number(), // Auto-release if process dies

    // Debug info
    eventType: v.optional(v.string()),
  }).index("by_lockKey", ["lockKey"]),

  linkTokens: defineTable({
    userId: v.id("profiles"),

    // Token
    token: v.string(),
    channelType: v.string(),
    channelMetadata: v.optional(v.any()),

    // Status
    used: v.boolean(),
    usedAt: v.optional(v.number()),
    expiresAt: v.number(),

    createdAt: v.number(),
  })
    .index("by_token", ["token"])
    .index("by_user", ["userId"]),

  apiKeys: defineTable({
    userId: v.id("profiles"),
    key: v.string(),              // The API key (hashed or raw)
    name: v.optional(v.string()), // "Clawdbot connection"
    createdAt: v.number(),
    lastUsedAt: v.optional(v.number()),
    revokedAt: v.optional(v.number()),
  })
    .index("by_key", ["key"])
    .index("by_user", ["userId"]),

  // ═══════════════════════════════════════════════════════════════════════════
  // PERSONAL RECORDS
  // ═══════════════════════════════════════════════════════════════════════════

  personalRecords: defineTable({
    userId: v.id("profiles"),

    // Exercise
    exercise: v.string(), // Normalized name
    recordType: v.union(
      v.literal("1rm"),
      v.literal("max_reps"),
      v.literal("max_volume_session")
    ),

    // Record
    value: v.number(),
    unit: v.string(),

    // Context
    achievedAt: v.number(),
    workoutLogId: v.id("workoutLogs"),

    // Previous record (for celebration)
    previousValue: v.optional(v.number()),
    improvement: v.optional(v.number()), // Percentage

    createdAt: v.number(),
  })
    .index("by_user_exercise", ["userId", "exercise"])
    .index("by_user_recent", ["userId", "achievedAt"]),

  // ═══════════════════════════════════════════════════════════════════════════
  // PROGRESS SNAPSHOTS
  // ═══════════════════════════════════════════════════════════════════════════

  progressSnapshots: defineTable({
    userId: v.id("profiles"),

    // Period
    date: v.string(), // ISO date (start of period)
    period: v.union(v.literal("daily"), v.literal("weekly")),

    // Body metrics
    metrics: v.object({
      weight: v.optional(v.number()),
      bodyFatPct: v.optional(v.number()), // From DEXA or estimate
      leanMass: v.optional(v.number()),

      // Strength (estimated 1RMs)
      benchPress1RM: v.optional(v.number()),
      squat1RM: v.optional(v.number()),
      deadlift1RM: v.optional(v.number()),
      overheadPress1RM: v.optional(v.number()),

      // Volume
      totalVolumeKg: v.optional(v.number()),
      pushVolumeKg: v.optional(v.number()),
      pullVolumeKg: v.optional(v.number()),
      legsVolumeKg: v.optional(v.number()),

      // Consistency
      workoutsCompleted: v.optional(v.number()),
      workoutsPlanned: v.optional(v.number()),
      mealsLogged: v.optional(v.number()),

      // Nutrition averages
      avgCalories: v.optional(v.number()),
      avgProtein: v.optional(v.number()),
      proteinAdherencePct: v.optional(v.number()),

      // Recovery averages
      avgSleepHours: v.optional(v.number()),
      avgSleepScore: v.optional(v.number()),
      avgReadiness: v.optional(v.number()),
    }),

    createdAt: v.number(),
  })
    .index("by_user_date", ["userId", "date"])
    .index("by_user_period", ["userId", "period"]),

  // ═══════════════════════════════════════════════════════════════════════════
  // B2B / STUDIO TABLES
  // ═══════════════════════════════════════════════════════════════════════════

  studios: defineTable({
    // Identity
    name: v.string(),
    slug: v.string(), // URL-safe identifier

    // Branding
    branding: v.object({
      logoStorageId: v.optional(v.id("_storage")),
      primaryColor: v.optional(v.string()), // Hex color
      secondaryColor: v.optional(v.string()),
      displayMode: v.union(
        v.literal("powered_by"), // "Powered by Jones"
        v.literal("co_branded"), // Studio logo + Jones
        v.literal("white_label") // Studio only (enterprise)
      ),
    }),

    // Contact
    ownerEmail: v.string(),
    ownerName: v.string(),

    // Booking system
    bookingSystem: v.optional(
      v.union(
        v.literal("mindbody"),
        v.literal("momence"),
        v.literal("mariana_tek"),
        v.literal("manual")
      )
    ),

    // Revenue share tier (determines split percentage in Stripe Connect)
    revShareTier: v.union(
      v.literal("base"), // $5/user/month (1-49 users) → 25% to studio
      v.literal("growth"), // $7/user/month (50-199 users) → 35% to studio
      v.literal("partner") // $9/user/month (200+ users) → 45% to studio
    ),
    revSharePercent: v.number(), // e.g., 25, 35, 45 — used in Stripe split

    // Stripe Connect (handles payouts, KYC, 1099s)
    stripeConnectAccountId: v.optional(v.string()), // "acct_..." from Stripe
    stripeOnboardingStatus: v.optional(
      v.union(
        v.literal("not_started"), // Haven't begun Stripe onboarding
        v.literal("pending"), // Started but not completed
        v.literal("completed"), // Fully onboarded, can receive payouts
        v.literal("restricted") // Needs more documents
      )
    ),

    // Status
    status: v.union(
      v.literal("onboarding"),
      v.literal("active"),
      v.literal("paused"),
      v.literal("churned")
    ),

    // Metadata
    timezone: v.string(),
    createdAt: v.number(),
    updatedAt: v.number(),
  })
    .index("by_slug", ["slug"])
    .index("by_status", ["status"])
    .index("by_stripeOnboardingStatus", ["stripeOnboardingStatus"]),

  studioIntegrations: defineTable({
    studioId: v.id("studios"),

    // Provider
    provider: v.union(
      v.literal("mindbody"),
      v.literal("momence"),
      v.literal("mariana_tek")
    ),

    // OAuth tokens
    accessToken: v.string(),
    refreshToken: v.optional(v.string()),
    tokenExpiresAt: v.optional(v.number()),

    // Provider-specific IDs
    externalStudioId: v.string(), // Studio ID in Mindbody/Momence

    // Sync status
    syncStatus: v.union(
      v.literal("connected"),
      v.literal("syncing"),
      v.literal("error"),
      v.literal("disconnected")
    ),
    lastSyncAt: v.optional(v.number()),
    lastSyncError: v.optional(v.string()),

    // What's synced
    memberRosterSynced: v.boolean(),
    scheduleSynced: v.boolean(),
    offeringsSynced: v.boolean(),

    createdAt: v.number(),
    updatedAt: v.number(),
  })
    .index("by_studio", ["studioId"])
    .index("by_provider", ["provider"]),

  studioMemberships: defineTable({
    userId: v.id("profiles"),
    studioId: v.id("studios"),

    // Status
    status: v.union(
      v.literal("invited"), // Invitation sent
      v.literal("active"), // Subscribed and active
      v.literal("churned"), // Was active, now cancelled
      v.literal("declined") // Declined invitation
    ),

    // Invitation tracking
    invitedAt: v.number(),
    invitedVia: v.union(
      v.literal("email"),
      v.literal("sms"),
      v.literal("qr_code"),
      v.literal("link")
    ),

    // Subscription
    activatedAt: v.optional(v.number()),
    cancelledAt: v.optional(v.number()),

    // External ID from booking system
    externalMemberId: v.optional(v.string()),

    createdAt: v.number(),
  })
    .index("by_user", ["userId"])
    .index("by_studio", ["studioId"])
    .index("by_studio_status", ["studioId", "status"]),

  studioOfferings: defineTable({
    studioId: v.id("studios"),

    // Basic info
    name: v.string(),
    description: v.optional(v.string()),

    // Type
    type: v.union(
      v.literal("class"), // Group fitness class
      v.literal("service"), // Massage, PT session
      v.literal("workshop"), // Special event
      v.literal("amenity") // Sauna, recovery room
    ),

    // Classification (for recommendations)
    intensity: v.union(
      v.literal("recovery"), // Massage, sauna, gentle yoga
      v.literal("low"), // Walking, stretching
      v.literal("moderate"), // Standard yoga, Pilates
      v.literal("high"), // HIIT, spin, strength
      v.literal("max") // Competition, advanced
    ),
    modality: v.union(
      v.literal("strength"),
      v.literal("cardio"),
      v.literal("flexibility"),
      v.literal("recovery"),
      v.literal("mixed")
    ),

    // Duration
    durationMinutes: v.number(),

    // Booking
    bookingUrl: v.optional(v.string()), // Deep link
    externalOfferingId: v.optional(v.string()), // ID in booking system

    // Status
    isActive: v.boolean(),

    // AI tagging (human-in-the-loop)
    autoTagged: v.boolean(), // Was this tagged by LLM?
    tagConfidence: v.optional(v.number()), // 0-1, LLM confidence. < 0.7 requires review
    tagConfirmed: v.boolean(), // Did studio or Super Admin confirm the tags?
    tagReviewedBy: v.optional(v.id("profiles")), // Who reviewed (if Super Admin)

    createdAt: v.number(),
    updatedAt: v.number(),
  })
    .index("by_studio", ["studioId"])
    .index("by_studio_type", ["studioId", "type"])
    .index("by_studio_intensity", ["studioId", "intensity"])
    .index("by_tag_review_needed", ["autoTagged", "tagConfirmed"]),

  studioSchedule: defineTable({
    studioId: v.id("studios"),
    offeringId: v.id("studioOfferings"),

    // Timing
    startTime: v.number(), // Unix timestamp
    endTime: v.number(),

    // Details
    instructor: v.optional(v.string()),
    location: v.optional(v.string()), // Room, studio name

    // Availability
    totalSpots: v.optional(v.number()),
    spotsAvailable: v.optional(v.number()),

    // Booking
    bookingUrl: v.optional(v.string()), // Deep link for this specific time
    externalScheduleId: v.optional(v.string()), // ID in booking system

    // Status
    isCancelled: v.boolean(),

    createdAt: v.number(),
    updatedAt: v.number(),
  })
    .index("by_studio_time", ["studioId", "startTime"])
    .index("by_offering", ["offeringId"]),

  userOfferingHistory: defineTable({
    userId: v.id("profiles"),
    studioId: v.id("studios"),
    offeringId: v.id("studioOfferings"),

    // Attendance record
    attendedAt: v.number(), // When they attended
    scheduleId: v.optional(v.id("studioSchedule")),

    // Source
    source: v.union(
      v.literal("booking_sync"), // Synced from Mindbody/Momence
      v.literal("jones_booking"), // Booked via Jones recommendation
      v.literal("manual") // Manually added
    ),

    // If booked via Jones
    wasRecommended: v.boolean(),
    recommendationContext: v.optional(
      v.object({
        recoveryScore: v.number(), // Recovery score when recommendation was made
        recommendationReason: v.string(),
      })
    ),

    createdAt: v.number(),
  })
    .index("by_user", ["userId"])
    .index("by_user_studio", ["userId", "studioId"])
    .index("by_offering", ["offeringId"]),

  userOfferingPrefs: defineTable({
    userId: v.id("profiles"),
    studioId: v.id("studios"),

    // Liked/disliked modalities
    likedModalities: v.optional(v.array(v.string())),
    dislikedModalities: v.optional(v.array(v.string())),

    // Liked/disliked specific offerings
    favoriteOfferingIds: v.optional(v.array(v.id("studioOfferings"))),
    blockedOfferingIds: v.optional(v.array(v.id("studioOfferings"))),

    // Time preferences
    preferredTimes: v.optional(
      v.array(
        v.object({
          dayOfWeek: v.number(), // 0-6
          startHour: v.number(), // 0-23
          endHour: v.number(),
        })
      )
    ),

    // Instructor preferences
    preferredInstructors: v.optional(v.array(v.string())),

    updatedAt: v.number(),
  })
    .index("by_user", ["userId"])
    .index("by_user_studio", ["userId", "studioId"]),

  studioPayoutSnapshots: defineTable({
    studioId: v.id("studios"),

    // Period
    periodStart: v.string(), // ISO date (1st of month)
    periodEnd: v.string(), // ISO date (last of month)

    // Metrics (calculated by Jones for reporting)
    billableUsers: v.number(), // Users with lastBillableActivityAt in period
    totalMembers: v.number(), // Total studio members
    newUsers: v.number(),
    churnedUsers: v.number(),

    // Revenue (calculated, not ledger)
    revSharePercent: v.number(), // e.g., 25, 35, 45
    studioEarnings: v.number(), // Estimated $ for dashboard display
    platformEarnings: v.number(), // Estimated $ for internal reporting

    // Stripe Connect payout info (synced from Stripe)
    stripePayoutId: v.optional(v.string()), // "po_..." from Stripe
    stripePayoutStatus: v.optional(
      v.union(
        v.literal("pending"),
        v.literal("in_transit"),
        v.literal("paid"),
        v.literal("failed"),
        v.literal("canceled")
      )
    ),
    stripePayoutAmount: v.optional(v.number()), // Actual $ from Stripe
    stripePayoutDate: v.optional(v.number()), // When Stripe paid out

    createdAt: v.number(),
    updatedAt: v.optional(v.number()),
  })
    .index("by_studio", ["studioId"])
    .index("by_studio_period", ["studioId", "periodStart"]),

  studioInvitations: defineTable({
    studioId: v.id("studios"),

    // Recipient
    email: v.optional(v.string()),
    phone: v.optional(v.string()),
    externalMemberId: v.optional(v.string()), // ID from booking system

    // Invitation
    inviteCode: v.string(), // Unique code for tracking
    inviteUrl: v.string(), // Full URL to join

    // Delivery
    sentAt: v.number(),
    sentVia: v.union(
      v.literal("email"),
      v.literal("sms"),
      v.literal("bulk_import") // Batch from roster
    ),

    // Status
    status: v.union(
      v.literal("sent"),
      v.literal("opened"), // Clicked link
      v.literal("converted"), // Signed up
      v.literal("expired"), // Link expired
      v.literal("bounced") // Email/SMS failed
    ),

    convertedAt: v.optional(v.number()),
    convertedUserId: v.optional(v.id("profiles")),

    expiresAt: v.number(),
    createdAt: v.number(),
  })
    .index("by_studio", ["studioId"])
    .index("by_inviteCode", ["inviteCode"])
    .index("by_email", ["email"])
    .index("by_status", ["status"]),
});
