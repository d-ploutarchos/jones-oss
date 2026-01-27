import Foundation

/// State model for onboarding data collection
/// Persisted to UserDefaults for crash recovery
struct OnboardingState: Codable {
    // Step 1: Name
    var firstName: String = ""

    // Step 2: Physical baseline
    var biologicalSex: BiologicalSex?

    // Step 3: Unit preference
    var unitSystem: UnitSystem = .metric

    // Step 4: Body metrics
    var age: Int?
    var heightCm: Double?
    var weightKg: Double?

    // Step 5: Goals (ranked order)
    var rankedGoals: [FitnessGoal] = []

    // Step 6: Training frequency
    var trainingFrequency: TrainingFrequency?

    // Step 7: Training modalities (multi-select)
    var trainingModalities: Set<TrainingModality> = []

    // Step 8: Training locations (multi-select)
    var trainingLocations: Set<TrainingLocation> = []

    // Step 9: Wearable connection
    var wearableType: WearableType?

    // Step 10: Messenger selection (legacy)
    var messengerType: MessengerType?
    
    // Step 10 (new): Coach connected via Clawdbot
    var coachConnected: Bool = false

    // Validation
    // Note: wearableType is now optional since we always use Apple Health
    var isComplete: Bool {
        !firstName.isEmpty &&
        coachConnected
    }

    // Progress tracking
    var currentStep: OnboardingStep = .welcome
}

// MARK: - Enums

enum BiologicalSex: String, Codable, CaseIterable {
    case male = "male"
    case female = "female"
    case preferNotToSay = "prefer_not_to_say"

    var displayName: String {
        switch self {
        case .male: return "Male"
        case .female: return "Female"
        case .preferNotToSay: return "Prefer not to say"
        }
    }
}

enum UnitSystem: String, Codable, CaseIterable {
    case metric = "metric"
    case imperial = "imperial"

    var displayName: String {
        switch self {
        case .metric: return "Metric (kg, cm)"
        case .imperial: return "Imperial (lb, ft)"
        }
    }

    var weightUnit: String {
        switch self {
        case .metric: return "kg"
        case .imperial: return "lb"
        }
    }

    var heightUnit: String {
        switch self {
        case .metric: return "cm"
        case .imperial: return "ft"
        }
    }
}

enum FitnessGoal: String, Codable, CaseIterable {
    case performance = "performance"
    case aesthetics = "aesthetics"
    case healthLongevity = "health_longevity"
    case mentalWellbeing = "mental_wellbeing"
    case weightGoal = "weight_goal"

    var displayName: String {
        switch self {
        case .performance: return "Performance"
        case .aesthetics: return "Aesthetics"
        case .healthLongevity: return "Health & Longevity"
        case .mentalWellbeing: return "Mental Wellbeing"
        case .weightGoal: return "Weight Goal"
        }
    }

    var subtitle: String {
        switch self {
        case .performance: return "Get stronger, faster, more capable"
        case .aesthetics: return "Build muscle, lose fat, look better"
        case .healthLongevity: return "Optimize biomarkers, live longer"
        case .mentalWellbeing: return "Stress relief, mood, energy"
        case .weightGoal: return "Reach a specific number"
        }
    }

    var icon: String {
        switch self {
        case .performance: return "figure.run"
        case .aesthetics: return "dumbbell.fill"
        case .healthLongevity: return "heart.fill"
        case .mentalWellbeing: return "brain.head.profile"
        case .weightGoal: return "scalemass.fill"
        }
    }
}

enum TrainingFrequency: String, Codable, CaseIterable {
    case oneToTwo = "1-2"
    case threeToFour = "3-4"
    case fiveToSix = "5-6"
    case sevenPlus = "7+"

    var displayName: String {
        switch self {
        case .oneToTwo: return "1-2 times per week"
        case .threeToFour: return "3-4 times per week"
        case .fiveToSix: return "5-6 times per week"
        case .sevenPlus: return "7+ times per week"
        }
    }
}

enum TrainingModality: String, Codable, CaseIterable {
    case strength = "strength"
    case cardio = "cardio"
    case hiit = "hiit"
    case yoga = "yoga"
    case sports = "sports"
    case functional = "functional"

    var displayName: String {
        switch self {
        case .strength: return "Strength training"
        case .cardio: return "Cardio"
        case .hiit: return "HIIT"
        case .yoga: return "Yoga / Mobility"
        case .sports: return "Sports"
        case .functional: return "Functional training"
        }
    }

    var subtitle: String {
        switch self {
        case .strength: return "Weights, resistance bands, bodyweight"
        case .cardio: return "Running, cycling, swimming"
        case .hiit: return "High intensity intervals"
        case .yoga: return "Stretching, flexibility, mindfulness"
        case .sports: return "Basketball, tennis, soccer, etc."
        case .functional: return "CrossFit, kettlebells, circuits"
        }
    }
}

enum TrainingLocation: String, Codable, CaseIterable {
    case commercialGym = "commercial_gym"
    case homeGym = "home_gym"
    case boutiqueStudio = "boutique_studio"
    case outdoors = "outdoors"
    case noEquipment = "no_equipment"

    var displayName: String {
        switch self {
        case .commercialGym: return "Commercial gym"
        case .homeGym: return "Home gym"
        case .boutiqueStudio: return "Boutique studio"
        case .outdoors: return "Outdoors"
        case .noEquipment: return "No equipment"
        }
    }
}

enum WearableType: String, Codable, CaseIterable {
    case appleWatch = "apple_watch"
    case whoop = "whoop"
    case oura = "oura"
    case none = "none"

    var displayName: String {
        switch self {
        case .appleWatch: return "Apple Watch"
        case .whoop: return "Whoop"
        case .oura: return "Oura Ring"
        case .none: return "No wearable"
        }
    }

    var icon: String {
        switch self {
        case .appleWatch: return "applewatch"
        case .whoop: return "waveform.path.ecg"
        case .oura: return "circle.circle"
        case .none: return "xmark.circle"
        }
    }

    var subtitle: String {
        switch self {
        case .appleWatch: return "Syncs sleep, HRV, workouts"
        case .whoop: return "Syncs sleep, strain, recovery"
        case .oura: return "Syncs sleep, readiness, activity"
        case .none: return "You'll check in manually"
        }
    }
}

enum MessengerType: String, Codable, CaseIterable {
    case telegram = "telegram"
    case whatsapp = "whatsapp"

    var displayName: String {
        switch self {
        case .telegram: return "Telegram"
        case .whatsapp: return "WhatsApp"
        }
    }

    var icon: String {
        switch self {
        case .telegram: return "paperplane.fill"
        case .whatsapp: return "message.fill"
        }
    }
}

// MARK: - Onboarding Steps

enum OnboardingStep: Int, Codable, CaseIterable {
    case welcome = 0              // ONB01
    case valueProposition = 1     // ONB02 - Core value prop
    case firstName = 2            // ONB03
    case physicalBaseline = 3     // ONB04
    case unitPreference = 4       // ONB05
    case bodyMetrics = 5          // ONB06
    case goals = 6                // ONB07
    case trainingFrequency = 7    // ONB08
    case trainingModalities = 8   // ONB09
    case whereYouTrain = 9        // ONB10
    case valueAdapts = 10         // ONB11
    case healthPermission = 11    // ONB13 - Health permission (renamed from wearableConnection)
    case valueMinutes = 12        // ONB14
    case dataSync = 13            // ONB15
    case cliffhanger = 14         // ONB16
    case magicMoment = 15         // ONB17
    case scoreEducation = 16      // ONB18 - Three rings explained
    case connectCoach = 17        // ONB19 - Connect coach (Clawdbot-agnostic)
    case complete = 18            // ONB20

    var progress: (current: Int, total: Int) {
        return (rawValue + 1, OnboardingStep.allCases.count)
    }

    var next: OnboardingStep? {
        OnboardingStep(rawValue: rawValue + 1)
    }

    var previous: OnboardingStep? {
        guard rawValue > 0 else { return nil }
        return OnboardingStep(rawValue: rawValue - 1)
    }

    var showsProgressBar: Bool {
        switch self {
        case .welcome, .valueProposition, .valueAdapts, .valueMinutes, .dataSync, .cliffhanger, .magicMoment, .scoreEducation, .complete:
            return false
        default:
            return true
        }
    }

    var showsBackButton: Bool {
        switch self {
        case .welcome, .valueProposition, .dataSync, .complete:
            return false
        default:
            return true
        }
    }

    /// Key for storing progress in Convex
    var progressKey: String {
        switch self {
        case .welcome: return "welcome"
        case .valueProposition: return "valueProposition"
        case .firstName: return "firstName"
        case .physicalBaseline: return "physicalBaseline"
        case .unitPreference: return "unitPreference"
        case .bodyMetrics: return "bodyMetrics"
        case .goals: return "goals"
        case .trainingFrequency: return "trainingFrequency"
        case .trainingModalities: return "trainingModalities"
        case .whereYouTrain: return "whereYouTrain"
        case .valueAdapts: return "valueAdapts"
        case .healthPermission: return "healthPermission"
        case .valueMinutes: return "valueMinutes"
        case .dataSync: return "dataSync"
        case .cliffhanger: return "cliffhanger"
        case .magicMoment: return "magicMoment"
        case .scoreEducation: return "scoreEducation"
        case .connectCoach: return "connectCoach"
        case .complete: return "complete"
        }
    }

    /// Initialize from a progress key string
    static func from(progressKey: String) -> OnboardingStep? {
        switch progressKey {
        case "welcome": return .welcome
        case "valueProposition": return .valueProposition
        case "firstName": return .firstName
        case "physicalBaseline": return .physicalBaseline
        case "unitPreference": return .unitPreference
        case "bodyMetrics": return .bodyMetrics
        case "goals": return .goals
        case "trainingFrequency": return .trainingFrequency
        case "trainingModalities": return .trainingModalities
        case "whereYouTrain": return .whereYouTrain
        case "valueAdapts": return .valueAdapts
        case "healthPermission": return .healthPermission
        case "wearableConnection": return .healthPermission  // Legacy mapping
        case "valueMinutes": return .valueMinutes
        case "dataSync": return .dataSync
        case "cliffhanger": return .cliffhanger
        case "magicMoment": return .magicMoment
        case "scoreEducation": return .scoreEducation
        case "connectCoach": return .connectCoach
        case "messengerSelection": return .connectCoach  // Legacy mapping
        case "complete": return .complete
        default: return nil
        }
    }
}
