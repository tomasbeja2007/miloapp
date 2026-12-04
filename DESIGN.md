# Milo — Design system

**Direction: "Opal, but lighter, with Tiimo's warmth."** Think of a misty morning in a greenhouse: pearl-white light, a sage
and mint glow bleeding in from the top, frosted white glass, little pops of pastel. Opal gives us the *language*
(floating frosted glass, glow blooms, a pill tab bar, hold-to-confirm gradients, immersive scene cards, collectible gems,
cinematic calm). Tiimo gives us the *warmth and planner structure* (serif day heading, week strip, pastel task rows,
collapsible day-part groups, dashed add rows, a buddy in the tab bar, celebrations).

Visual spec: `design-prototype/index.html` (screenshots in `design-prototype/screenshots/`).
SwiftUI source of truth: `Shared/Design/Palette.swift`, `App/Theme/*`.

## 1. Moods (one palette family)

| | **Day** (default light) | **Dusk** (focus session, shield, complete) | **Night** (system dark) |
|---|---|---|---|
| Background | `canvas #F6F7F3` + radial blooms: sage `#CFE3C9` (top), mint `#C4E6DC` (top-right), lavender `#E9E3FA` + peach `#FBE6D6` (low, faint), drifting slowly | vertical gradient `#13201A → #152519 → #1B3024` + moss bloom `#2E5240` 35% behind the ring, glow rising from the bottom: moss `#2E5240`, teal `#2B4A47` | `#0B0F0D`, green-teal glow from the top: `#2D4033` / `#1F3A33` |
| Glass card | white 70% + `.ultraThinMaterial` blur, 1pt inner hairline white 90%, shadow `rgba(40,62,46,.08) y12 r36` | white 9%, hairline white 12% | `#141A16 → #17201A` at 86%, hairline white 8% |
| Text | ink `#1D2420`, secondary `#59625C`, tertiary `#8A928C` | white / 65% / 40% | white / 62% / 36% |

The **signature moment**: pressing *Hold to Start* makes Day dissolve into Dusk. A circular reveal expands from the button
(~0.9s, `.smooth(duration: 0.9)`), the bottom glow rises, the digits blur in (blur 12→0, opacity 0→1) and Milo yawns into
`sleepy`. Ending reverses it like dawn. Under Reduce Motion it's a 0.35s crossfade.

## 2. Colour tokens (Day / Night)

| Token | Day | Night | Use |
|---|---|---|---|
| `canvas` | `#F6F7F3` | `#0B0F0D` | screen background base |
| `glowSage` | `#CFE3C9` | `#2D4033` | top bloom |
| `glowMint` | `#C4E6DC` | `#1F3A33` | secondary bloom |
| `glowLavender` | `#E9E3FA` | `#242138` | faint low bloom |
| `glowPeach` | `#FBE6D6` | `#2E241E` | faint low bloom |
| `ink` | `#1D2420` | `#FFFFFF` | primary text, ink pill |
| `inkSecondary` | `#59625C` (6.0:1) | `#FFFFFF 62%` | secondary text |
| `inkTertiary` | `#8A928C` (3.2:1, ≥15pt/icons only) | `#FFFFFF 36%` | hints, placeholders |
| `hairline` | `#1D2420 8%` | `#FFFFFF 8%` | separators |
| `glassFill` | `#FFFFFF 70%` | `#151B17 86%` | cards |
| `glassStroke` | `#FFFFFF 90%` | `#FFFFFF 8%` | card hairline |
| `primaryA→B→C` | `#3F5E48 → #5A7F63 → #466A50` | `#2C4636 → #4A6A51 → #34503E` | Hold to Start, primary CTAs (white label ≥ 4.5:1) |
| `primarySheen` | `#FFFFFF 35%` | `#D3FF9C 25%` | moving sheen on hold fill |
| `inkPill` | `#1D2420` (white text) | `#F2F4F0` (ink text) | secondary CTA |
| `progress` | `#9E85FF` | `#B3A0FF` | rings, bars |
| `progressText` | `#6650D6` (5.0:1) | `#C9BCFF` | progress labels |
| `on` | `#CDE98A` | `#D3FF9C` | toggles on, active badges (ink glyphs on top) |
| `success` | `#3D7A52` | `#9BD3A8` | "Active now", done |
| `danger` | `#B8445A` | `#FF8FA0` | delete |
| `wine` | `#70343E → #1D1D1D` | same | "Leave early?" sheet tint |

**Dusk**: `duskTop #13201A`, `duskMid #142219`, `duskBottom #1B3024`, `duskGlowMoss #2E5240`, `duskGlowTeal #2B4A47`,
`duskGlass #FFFFFF 9%`, `duskStroke #FFFFFF 12%`, text white / 65% / 40%, accent `#D3FF9C`.

### Task pastels (bg Day · glyph · bg Night)
lavender `#ECE7FF · #7A63E0 · #2B2742` — peach `#FFE7D6 · #C86C3E · #3A2B22` — lime `#EAF4C8 · #627F1F · #2C331E` —
mint `#D9F2E8 · #2F8A68 · #1E3530` — sky `#DCEEFC · #3B7FBF · #1D2D3B` — rose `#FCE3E9 · #C24A69 · #3A2329` —
butter `#FFF3C9 · #9A7614 · #38321D` — lilac `#F3E4F8 · #9450B2 · #33253A`.

**Text on pastel** (AA): lavender `#5B46C9`, peach `#A4532A`, lime `#4C6614`, mint `#246C51`, sky `#2C6399`, rose `#A23756`,
butter `#7A5C0C`, lilac `#7A3C96` (Night: lighter tints, e.g. lavender `#C9BCFF`). Glyph colours above are for icons only.

**Faded conversation lines** (onboarding): `#7C847E` (≥3:1 at 22pt+ serif).

## 3. Typography

| Style | Font | Size / weight | Notes |
|---|---|---|---|
| `displayXL` | Instrument Serif | 44 | "Monday", "Good morning, Ana", tracking −0.5 |
| `displayL` | Instrument Serif | 34 | "Focus", onboarding questions, sheet titles |
| `displayM` | Instrument Serif | 26 | card titles in celebrations, paywall plan prices |
| `title` | SF Pro | 22 semibold | section titles ("This week") |
| `headline` | SF Pro | 17 semibold | card headings, button labels |
| `body` | SF Pro | 16 medium | task titles |
| `callout` | SF Pro | 15 regular | descriptions |
| `caption` | SF Pro Rounded | 13 medium | durations, meta ("25m") |
| `micro` | SF Pro Rounded | 11 semibold, UPPERCASE, tracking 0.8 | section pills ("MORNING · 3") |
| `count` | SF Pro Rounded | 15 semibold, monospaced digits | counts, chips |
| `timerXL` | SF Pro | 92 light, monospaced digits | active session |
| `timerL` | SF Pro | 56 light, monospaced digits | dial centre |

All sizes scale with Dynamic Type via `@ScaledMetric`/`Font.custom(_:size:relativeTo:)`. Instrument Serif is bundled
(OFL); fallback `.system(.largeTitle, design: .serif)`. Timers use `.contentTransition(.numericText())`.

## 4. Spacing, radii, elevation
- Spacing scale (pt): **4 · 8 · 12 · 16 · 20 · 24 · 32 · 40**. Screen margins **20**. Card padding 16–20. Row height ≥ 64.
- Radii (`.continuous` always): **task row 22**, **card 26**, **scene card 28**, **sheet 32** (`.presentationCornerRadius(32)`),
  chips/buttons/tab bar = capsule, emoji circle = circle.
- Elevation: one soft wide shadow only (`y 12, radius 36, rgba(40,62,46,.08)` Day; none in Night/Dusk; glow instead).
  Never harsh shadows.

## 5. Motion & haptics
| Moment | Animation | Haptic |
|---|---|---|
| Task check | `.snappy`, check scale 0.85 → 1, title strike + fade to 45%, row moves to group bottom after 0.6s | `.success` |
| Group complete | `ConfettiView` burst (Canvas + TimelineView), Milo `cheering` toast `.bouncy` | `.success` |
| Screen/section | `.smooth` | — |
| Chip toggle | `.snappy` | `.selection` light |
| Dial | knob follows finger; tick every 5 min | `.selection` per 5 min |
| Hold to Start | fill sweeps L→R over 1.2s with moving sheen; release springs back `.bouncy` | impact ramps every 150ms (0.2 → 1.0), `.success` on fire |
| Day → Dusk | circular reveal 0.9s `.smooth` | `.impact(weight: .heavy)` |
| Gem unlock | gem rotates in 3D, glow pulse, confetti `.bouncy` | `.success` |
| Ambient | MeshGradient control points drift (period ~24s) via `TimelineView(.animation)`; static under Reduce Motion; paused off-screen | — |
| Numbers | `.contentTransition(.numericText())` | — |

Global haptics toggle in Settings gates every `sensoryFeedback`.

## 6. Components
`GlassCard` · `PastelTile` · `TaskRow` · `SectionHeaderPill` · `DashedAddRow` · `WeekStrip` · `HoldButton` · `DialPicker` ·
`ChipRow`/`Chip` · `StatTile` · `GemView` · `OrbGlowBackground` · `SceneCard` · `SheetHeader` · `ConfettiView` ·
`EmptyState(milo:)` · `MiloTabBar` (floating glass pill, `.glassEffect`, raised inner capsule via `matchedGeometryEffect`) ·
`InkPillButton` · `GlowButton` · `ToggleRow` · `ProgressRing`.

- **TaskRow**: glass row 22 radius, 44pt pastel circle with emoji/SF Symbol, title (body) over duration (caption, secondary),
  optional subtask progress "2/5" with chevron to expand, 28pt round check on the right (ink stroke 1.5 → filled ink with
  white check). Min height 64.
- **SectionHeaderPill**: capsule, glass, SF Symbol 12pt + MICRO label + count + chevron that rotates on collapse.
- **DashedAddRow**: 1pt dashed hairline stroke, 22 radius, secondary placeholder text, small "+" at right.
- **WeekStrip**: 7 columns, day initial (micro) over number (Instrument Serif 26); today in a soft glass capsule; selected
  day ink capsule; dots under days with tasks.
- **HoldButton**: capsule 60pt, primary gradient, label centred; fill layer masks L→R; sheen = moving white gradient band.
- **OptionRow**: 60pt row, 28pt pastel circle with a `.medium` SF Symbol, label, value in a capsule (ink 6%, 13pt rounded) or a toggle; hairlines inset 60pt. Replaces any List/Form look.
- **StatTile**: fixed 88pt, serif numeral top-aligned, one-word micro label.
- **SceneCard**: 28 radius, MeshGradient scene (each mode has a 3×3 palette), title in Instrument Serif 30 white,
  duration with clock glyph, glass "Start" capsule.
- **GemView**: silhouette (GemOutline) filled with MeshGradient, `.hueRotation` shimmer, facet lines, specular highlight.

## 7. Iconography
SF Symbols only, **one weight per screen family: `.medium`**, hierarchical rendering for tinted glyphs. Never system blue;
tints come from tokens.

## 8. Voice
Warm, brief, second person, few exclamation marks, never guilt, no productivity-bro tone. Examples:
"A clear day. What's one thing that would make it count?" · "Everything's done. Go enjoy the rest of today." ·
"That's 50 minutes of real focus. Nicely done." · "New streak, fresh start. I'm right here." ·
"Study Time starts in 10 minutes. Wrap up what you're on."

## 9. Milo
v2: a round, mochi-soft pearl (a little wider than tall) — pearl white over a warm cream base with only a faint opal tint
(mint low-left, lavender right), dot eyes with catchlights, rosy cheeks, two little round side nubs. No sprout: the streak shows
as soft gold rays on big Milos (≥80pt, calm moods only) (0: none · 1: two rays (1–2 days) · 2: three rays (3+) · 3: rays both
sides (7+) · 4: gold glow, rim and sparkles (30+)).
Moods: idle, happy, cheering, proud, sleepy, meditating, curious, wave, supportive. Source: `design-assets/milo.mjs`;
SwiftUI port: `Shared/Design/MiloView.swift`.

## 10. Never
Default List/Form styling · system blue · mixed SF Symbol weights · harsh shadows · >2 accents per screen · centred-everything
layouts · cramped rows · truncated text · "No items" labels · grey placeholder boxes · inconsistent radii · gradients on every
surface · emoji overload.
