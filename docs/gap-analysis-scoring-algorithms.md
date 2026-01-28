# Scoring Algorithm Gap Analysis: Jones vs Whoop & Bevel

**Date:** 2025-07-03  
**Author:** Senior Developer Review  
**Status:** Complete — Implementation in progress  

---

## Executive Summary

Jones currently implements Strain, Recovery, and Sleep scores that provide baseline functionality but have significant gaps compared to industry leaders Whoop and Bevel. The most critical gaps are:

1. **Strain**: Linear calculation missing logarithmic/non-linear scaling, no HR zone-weighted cardiovascular load, no muscular load tracking
2. **Recovery**: Flat weighting scheme (HRV 30pts, RHR 30pts, Sleep 40pts) without adaptive baselines, missing SpO2/respiratory rate/skin temperature inputs
3. **Sleep**: Missing sleep consistency scoring, no HR dip metric, no sleep debt tracking, hardcoded 8h target ignoring individual need

---

## 1. STRAIN SCORE — Detailed Gap Analysis

### Current Jones Implementation

```
strainScore = durationStrain + calorieStrain  (no HR data)
           OR (hrBasedStrain * 0.6) + (durationStrain * 0.3) + (calorieStrain * 0.1)  (with HR)

Where:
  durationStrain = min(70, totalWeightedMinutes * 0.58)
  calorieStrain  = min(30, totalCalories / 17)
  hrBasedStrain  = durationMinutes * (avgHR/190)^2 * 3
```

**Key weaknesses:**
- **Linear aggregation**: Multiple workouts simply sum. No diminishing returns.
- **Fixed max HR at 190**: No personalization. A 45-year-old and a 25-year-old athlete get identical calculations.
- **No zone-weighted HR calculation**: Only uses average HR, not time-in-zone distribution.
- **Intensity multipliers are static**: `{hiit: 2.0, cardio: 1.5, strength: 1.2}` — not derived from actual exertion data.
- **No non-exercise stress contribution**: Mental/emotional stress elevating HR is not captured.

### What Whoop Does
- **Scale**: 0–21, Borg-inspired, explicitly logarithmic (diminishing returns at high strain)
- **Cardiovascular Load**: Non-linear weighted calculation emphasizing higher HR zones
- **Muscular Load**: Volume (mass × body segments) + intensity (speed + fatigue profile) via accelerometer
- **Personalization**: Tied to individual max HR + fitness baseline; same activity yields different strain for different fitness levels
- **Continuous accumulation**: Day Strain ≠ sum of Activity Strains (logarithmic aggregation)
- **Recovery-aware**: Under-recovered body accumulates strain faster (+1-2 points for same workout)

### What Bevel Does
- **Scale**: 0–100%
- **HR Zone distribution**: Tracks time in each zone, calculates cardio load
- **RPE input**: User can rate perceived exertion post-workout
- **Training status**: Explicit detraining/maintaining/productive/peaking/fatigued/overtraining indicators
- **Exercise-focused**: Doesn't clearly include non-exercise stress

### Gap Priority (Impact → Effort)

| Gap | Impact | Effort | Priority |
|-----|--------|--------|----------|
| Logarithmic aggregation for multi-workout days | High | Low | **P1** |
| Personalized max HR (age-based estimation) | High | Low | **P1** |
| HR zone-weighted cardiovascular load | High | Medium | **P1** |
| Diminishing returns on duration strain | Medium | Low | **P2** |
| Recovery-aware strain multiplier | Medium | Medium | **P2** |
| RPE user input | Medium | Low | **P2** |
| Training status indicator | Medium | Medium | **P3** |
| Muscular load (requires accelerometer) | High | High | **P3** (future) |

---

## 2. RECOVERY SCORE — Detailed Gap Analysis

### Current Jones Implementation

```
recoveryScore = hrvContribution + rhrContribution + sleepContribution

Where:
  hrvContribution  = clamp(0, 30, 15 + hrvChange * 0.5)   // Max 30pts
  rhrContribution  = clamp(0, 30, 15 - rhrChange * 0.5)   // Max 30pts  
  sleepContribution = (sleepScore / 100) * 40              // Max 40pts

  hrvChange = ((currentHrv - hrvBaseline) / hrvBaseline) * 100
  rhrChange = ((currentRhr - rhrBaseline) / rhrBaseline) * 100
  hrvBaseline = 7-day rolling average (default 50ms if no data)
  rhrBaseline = 7-day rolling average (default 55bpm if no data)
```

**Key weaknesses:**
- **Flat weighting**: 30/30/40 split regardless of data quality or user profile
- **Linear response to baseline deviation**: ±1 point per ±2% change is too shallow for meaningful signal
- **Only 3 inputs**: Missing SpO2, respiratory rate, wrist temperature
- **Sleep as single composite**: Doesn't weight sleep efficiency or stage quality independently within recovery
- **No HRV method specification**: Doesn't distinguish RMSSD vs SDNN; no deep-sleep-only filtering
- **Static baselines**: 7-day rolling average doesn't adapt well during training blocks (progressive overload naturally lowers HRV)

### What Whoop Does
- **6 inputs**: HRV (dominant), RHR, Sleep Performance, Respiratory Rate, SpO2, Skin Temperature
- **HRV appears dominant** in their proprietary ML model
- **HRV-CV** (Coefficient of Variation): Day-to-day HRV consistency as long-term stability indicator
- **Journal feedback loop**: Lifestyle variables logged empirically to see recovery impact
- **Calculated once at wake-up**: Doesn't change throughout the day

### What Bevel Does
- **Sleep Score as major composite input**: Unlike Whoop's parallel-metric approach
- **HRV filtered to deep sleep only** (RMSSD method): Reduces noise from movement artifacts
- **"Energy bank" metaphor**: Body-battery depletes throughout day, recharges during sleep
- **6 inputs**: Sleep Score, HRV (RMSSD, deep sleep), RHR, Wrist Temp, Respiratory Rate, SpO2

### Gap Priority

| Gap | Impact | Effort | Priority |
|-----|--------|--------|----------|
| Steeper sensitivity curve for HRV/RHR deviation | High | Low | **P1** |
| Adaptive baseline (exponential moving average) | High | Low | **P1** |
| Add respiratory rate to scoring | Medium | Low | **P1** |
| Specify RMSSD method for HRV calculation | Medium | Low | **P1** |
| Add SpO2 to scoring (if available from device) | Medium | Low | **P2** |
| Weighted HRV contribution based on data confidence | Medium | Medium | **P2** |
| Sleep stage quality within recovery (not just composite) | Medium | Medium | **P2** |
| HRV-CV long-term stability tracking | Low | Medium | **P3** |

---

## 3. SLEEP SCORE — Detailed Gap Analysis

### Current Jones Implementation

```
sleepScore = durationScore * 0.6 + efficiencyScore * 0.4

Where:
  durationScore  = min(100, (sleepHours / 8.0) * 100)  // Hardcoded 8h target
  efficiencyScore = sleepEfficiency (from device, default 80%)
```

**Key weaknesses:**
- **Only 2 inputs**: Duration and efficiency. Missing consistency, HR dip, stage balance, nighttime stress.
- **Hardcoded 8h target**: Not personalized to individual sleep need.
- **No sleep consistency tracking**: Whoop shows consistency explains ~36 min more REM and 1.25h more sleep.
- **No sleep debt**: No cumulative tracking of sleep deficit.
- **No stage balance scoring**: Deep and REM minutes tracked in schema but not scored.
- **No HR dip metric**: A key Bevel signal for restorative sleep quality.

### What Whoop Does
- **4 inputs**: Sufficiency (hours vs need), Consistency (4-night rolling window), Efficiency, Sleep Stress
- **Dynamic sleep need**: Based on Sleep Debt + activity levels
- **Sleep Consistency**: 0–100%, compares last night vs previous 4 nights
- **Sleep Debt**: Cumulative gap between needed and obtained sleep

### What Bevel Does
- **4 inputs**: Duration (vs personal goal), Stage Balance (ideal distribution), HR Dip, Efficiency
- **Stage balance scoring**: Ideal distribution of Light/Deep/REM factored in
- **HR dip**: Heart rate decrease during sleep tied to deep sleep quality

### Gap Priority

| Gap | Impact | Effort | Priority |
|-----|--------|--------|----------|
| Add sleep stage balance scoring (Deep + REM) | High | Low | **P1** |
| Add sleep consistency metric (4-night rolling) | High | Medium | **P1** |
| Personalized sleep target (vs hardcoded 8h) | High | Low | **P1** |
| Add HR dip metric (if available from device) | Medium | Low | **P2** |
| Sleep debt accumulator | Medium | Medium | **P2** |
| Nighttime stress signal (HRV variability during sleep) | Low | Medium | **P3** |

---

## 4. Cross-Cutting Improvements

### Sensor Agnosticism
Jones already supports Apple Watch and Whoop in the schema. The scoring algorithms should explicitly handle missing data gracefully with documented fallback behavior.

### Transparency (Differentiation Opportunity)
Both Whoop and Bevel are "black boxes" per independent research. Jones can differentiate by:
- Exposing `recoveryComponents`, `strainComponents`, `sleepComponents` (already in schema!)
- Making weights configurable or at least documented
- Providing score breakdown explanations in the UI

### Validation
The NCAA swimmer study (SAGE 2023) found limited correlation between composite wearable scores and lab-validated measures. Jones should:
- Document assumptions clearly
- Avoid over-claiming precision
- Allow user calibration over time

---

## 5. Implementation Plan

### Phase 1: Quick Wins (This PR)
- [x] Logarithmic strain aggregation for multi-workout days
- [x] Personalized max HR estimation (age-based: 220 - age)
- [x] HR zone-weighted cardiovascular load calculation
- [x] Diminishing returns on duration strain (log curve)
- [x] Steeper sensitivity curve for HRV/RHR in recovery
- [x] Adaptive baseline using exponential moving average (EMA)
- [x] Add respiratory rate input to recovery scoring
- [x] Sleep stage balance scoring (Deep + REM contribution)
- [x] Sleep consistency metric (4-night rolling window)
- [x] Personalized sleep target from profile (default 8h, adjustable)
- [x] Add RPE user input support for strain
- [x] Recovery-aware strain multiplier

### Phase 2: Near-term (Follow-up PR)
- [ ] SpO2 integration into recovery scoring
- [ ] Sleep debt accumulator
- [ ] HR dip metric for sleep scoring
- [ ] Training status indicator (detraining/productive/overtraining)
- [ ] HRV-CV long-term stability tracking
- [ ] Score explanation API for UI breakdown

### Phase 3: Future (Requires Hardware)
- [ ] Muscular load tracking (needs accelerometer/gyroscope data)
- [ ] Wrist temperature integration
- [ ] Continuous HRV vs deep-sleep-only HRV option

---

## 6. Key Design Decisions

1. **Logarithmic strain**: `log(1 + weightedMinutes) * k` where k is tuned so 60 weighted minutes ≈ 35 strain. This ensures diminishing returns but stays on 0-100 scale.

2. **Adaptive baseline (EMA)**: `baseline = alpha * currentValue + (1 - alpha) * previousBaseline` with alpha=0.15 (7-day equivalent). This smooths out day-to-day noise while adapting to training blocks.

3. **Personalized max HR**: Use `220 - age` as estimation. If user has provided max HR data (from workouts), use the observed max instead.

4. **HR zone weighting**: Zone contributions weighted exponentially: Z1=0.5x, Z2=1.0x, Z3=1.8x, Z4=2.5x, Z5=3.5x. Time in higher zones contributes disproportionately more strain (matching Whoop's documented behavior).

5. **Sleep consistency**: Compare current night's sleep window (bedtime + wake time) against the previous 4 nights' windows. Score based on consistency of the circadian rhythm.

6. **Stage balance**: Target ratios based on healthy sleep literature: Deep ~20-25%, REM ~20-25%, Light ~45-50%. Deviation from these targets reduces the stage contribution.
