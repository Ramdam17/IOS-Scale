# Data Dictionary — IOS Scale

> **Status: DRAFT** — schema_version target: `2` (first shipping version of the
> v2 rebuild), instrument_version target: `1`. This document is the single
> source of truth for what the app records and exports. Once a version has
> shipped, any change to it requires a `schema_version` or
> `instrument_version` bump (see AGENTS.md invariants 3–4). While the document
> is a draft, no data exists under these numbers, so changes are recorded in
> the changelog without a bump.

## Measurement record

Every measurement has three parts:

| Part | Content |
|---|---|
| `response` | The configuration the participant produced, in canonical units (base circle radius r₀ = 1). Typed per modality (below). |
| `position` | A coordinate in [0,1] on the modality's continuum, defined by two neutrally described poles. A coordinate — never a score. Absent for categorical modalities (`set_membership`). |
| `context` | Passation conditions, listed under "Context fields" below. |

## Canonical instrument space

The instrument is defined in a device-independent canonical space. Every
circle has radius r₀ = 1 unit, except in `advanced_ios`, where the participant
sets both radii. The screen applies one uniform scale (`points_per_unit`, which
is recorded) and never crops the domain or changes proportions. All constants
below belong to the instrument and are versioned under `instrument_version`.

Distances `d` are center-to-center distances, measured horizontally. In every
two-circle layout, Self is on the left and Other on the right. Horizontal
positions (`self_position`, `other_position`) are the x coordinates of circle
centers, with the origin at the center of the stimulus and x increasing to the
right.

Rendering convention (stance 5): fixed-diameter circles, uniform scaling to the
window, and the full manipulable domain defined for each modality as tabled
below.

Circle fills are flat: one solid color per role, with no shadow, glow, or
gradient, in every state including while the participant drags. Each role
(Self, Other) keeps a fixed named color per `style` × `color_scheme`
combination. In Classic, the Self/Other relative luminance inverts between
light and dark: Self is the darker circle in light mode and the lighter one in
dark mode. Both roles share the same shape, outline width and rendering, and
neither carries a hue. Their salience against the background is not equal:
the darker circle stands out more on the light canvas and the lighter one on
the dark canvas, so in Classic the Self circle has the higher contrast with
the background in both schemes (about 5.5:1 against 2.0:1 in light mode, and
7.7:1 against 2.8:1 in dark mode). Equal salience would require equal
luminance, which the inversion rules out. The exact
role-color table is part of the instrument. If a style defines distinct fills
for Increase Contrast, the table gains that dimension. The recorded
`color_scheme`, `increase_contrast` and `invert_colors` identify which
rendering the participant saw. Reduce Transparency has no effect on flat
fills. When two circles overlap, the top circle's fill is opaque, so the
occluded circle is hidden where they intersect. The drawing order is fixed per
modality (below). In `advanced_ios`, this means that when the circles are
concentric (or nearly so) with `r_self` < `r_other`, Other hides Self entirely.
That is what the participant saw, and analysts should know it.

The role-color table for Classic follows. Classic defines no Increase Contrast
variant, so the same fills are drawn whatever that setting. Both roles carry a
2-point outline, and the appearance is identical while the participant drags.
Every outline contrasts with the background and with a card at 3:1 or more,
the floor for graphical objects in WCAG 2.2 (success criterion 1.4.11). The
light Other stroke is one step darker than the system grey `#8E8E93`, which
reaches only 2.99:1 on the light background.

| `style` | `color_scheme` | Self fill | Self stroke | Other fill | Other stroke |
|---|---|---|---|---|---|
| `classic` | `light` | `#636366` | `#3A3A3C` | `#AEAEB2` | `#8D8D91` |
| `classic` | `dark` | `#AEAEB2` | `#E5E5EA` | `#636366` | `#8E8E93` |

The rule against shadows applies to the stimulus circles. The slider is part
of the interface: its handle carries two drop shadows that are the same in
every state and at every position.

## Per-modality geometry and response payloads (canonical units)

| Modality | Payload fields | Domain | `position` | Poles of `position` (0 ↔ 1) |
|---|---|---|---|---|
| `basic_ios` | `d`, `r` (= 1) | d ∈ [0, 4] | 1 − d/4 | fully separated ↔ concentric |
| `advanced_ios` | `d`, `r_self`, `r_other` | d ∈ [0, 5]; r_self, r_other ∈ [0.2, 2.0] | 1 − d/5 | fully separated ↔ concentric (distance axis only; radii are co-equal response variables, not folded into `position`) |
| `overlap` | `d`, `r` (= 1) | d ∈ [0, 2] | 1 − d/2 | tangent ↔ concentric |
| `set_membership` | `state` ∈ {`neither`,`self_only`,`other_only`,`both`}, `self_position`, `other_position` | four states; positions are fixed slots (below) | — (categorical; no `position`) | — |
| `proximity` | `self_position`, `other_position` | both centers in [−4, 4]; other_position − self_position ∈ [2, 8] | (8 − d)/6, with d = other_position − self_position | maximal separation ↔ contact |
| `identification` | `d`, `r` (= 1) | d ∈ [0, 4] | 1 − d/4 | fully separated ↔ concentric |
| `projection` | `d`, `r` (= 1) | d ∈ [0, 4] | 1 − d/4 | fully separated ↔ concentric |
| `attribution` | `d`, `r` (= 1) | d ∈ [0, 4] | 1 − d/4 | fully separated ↔ concentric |
| `observation` | `y` | y ∈ [0, 4.5] | 1 − y/4.5 | Self below the frame ↔ Self within the frame, level with Other |

The modalities differ in what moves, and those differences are constants of
the instrument rather than recorded fields, because the participant does not
choose them.

- **`basic_ios`, `advanced_ios`, `overlap`, `attribution`**: both circles move
  symmetrically about the stimulus center. Other is drawn on top.
- **`identification`**: Self is stationary at x = −2. Other moves from
  x = +2 (d = 4) to x = −2 (d = 0) and is drawn on top.
- **`projection`**: Other is stationary at x = +2. Self moves from x = −2 to
  x = +2 and is drawn on top.
- **`proximity`**: each circle moves on the horizontal axis and the circles
  never overlap (contact is allowed). A slider changes `d` symmetrically
  around the current midpoint. If a center would leave [−4, 4], the midpoint
  moves toward 0. The recorded positions are always those displayed.
- **`set_membership`**: a set rectangle of 5.5 × 3 units is centered at the
  origin. Circles snap to fixed slots on its horizontal midline: x = ∓1.25
  when both are inside (2.5 apart, separated), x = 0 for a circle alone
  inside, and x = ∓4.25 for a circle outside (Self on the left). The stored
  positions are determined by the state and are kept because they record what
  was displayed. A reader validates the pair against the state, and a
  mismatch is an error.
- **`observation`**: a scene frame of 5.5 × 3 units is centered at the
  origin, and Other sits inside it at x = +1.25. Self moves along the vertical
  line x = −1.25. `y` is the distance of Self's center below the frame's
  horizontal midline: Self is fully below the frame at y = 4.5 and level with
  Other at y = 0. No blur, transparency, or scaling depends on `y`. Self is
  drawn on top of the frame.

Out-of-domain values are errors, never clamped (stance 2). With equal circles
(r = 1), tangency occurs at d = 2, which is position 0.5 for the modalities
whose domain is [0, 4], and position 0.6 for `advanced_ios` with both radii
at 1.

Each modality also ships its documentation in English and French: its name,
what it measures, how it is manipulated, a suggested instruction, and a
geometric description of each end of its domain (of each state, for
`set_membership`). The app displays these texts as written, so they are part
of the instrument and are versioned under `instrument_version`.

## Context fields

Context values are those in effect at the moment of the save, except
`start_response` and `reset_behavior`, which describe the start of the trial. A
change during the trial (rotation, window resize, a setting toggled) is not
tracked; the recorded values are the final ones. The feedback toggles and the
interface language are researcher settings that the app does not expose
during a passation, so they are fixed when a passation starts and hold for
all of its trials.

| Field | Content |
|---|---|
| `style` | Active style. `classic` is the only value in this version. |
| `color_scheme` | Resolved appearance in effect: `light` or `dark`, never the "System" setting. |
| `shows_value`, `shows_labels`, `celebrations` | The three feedback toggles, `true` or `false`. |
| `language` | Interface language as a BCP 47 tag (`en`, `fr`). |
| `start_response` | The configuration displayed at the start of the trial, with the same type as `response`. |
| `reset_behavior` | How the start was actually set: `default_start`, `keep_position`, or `random_start` (rules below). |
| `duration_ms` | Time from the moment the trial's start configuration is first displayed to the save, in whole milliseconds (truncated), on a monotonic clock. A reset to the start configuration does not restart it, so the value covers the whole trial. |
| `device_model` | Hardware model identifier. |
| `orientation` | `portrait` or `landscape`, from the window's aspect ratio (width > height means landscape). |
| `window_width_pt`, `window_height_pt` | Size of the app window (the scene), in points, not of the stimulus area. |
| `points_per_unit` | Rendering scale of the canonical space: on-screen points per canonical unit. |
| `increase_contrast` | The device's Increase Contrast setting, `true` or `false`. |
| `reduce_transparency` | The device's Reduce Transparency setting, `true` or `false`. |
| `dynamic_type_size` | The device's text size: `x_small`, `small`, `medium`, `large`, `x_large`, `xx_large`, `xxx_large`, `accessibility_1` … `accessibility_5`. |
| `bold_text` | The device's Bold Text setting, `true` or `false`. |
| `invert_colors` | Whether the device's color inversion is active, `true` or `false`. Inversion swaps the Self/Other luminance relationship. |
| `app_version`, `schema_version`, `instrument_version` | Versions in effect at the save. |

The start of each trial follows one of three rules, and `reset_behavior`
records the rule that actually applied.

- **`default_start`**: position 0.5 for every continuous modality, which is
  d = 2 for `basic_ios`, `identification`, `projection` and `attribution`;
  d = 2.5 with both radii at 1 for `advanced_ios`; d = 1 for `overlap`; d = 5
  centered on the origin for `proximity`; and y = 2.25 for `observation`. For
  `set_membership`, both circles start outside the set.
- **`keep_position`**: the response saved in the previous trial of the same
  modality, within the same session. The first trial of a session has no such
  response; it uses the default start and records `default_start`.
- **`random_start`**: single-variable modalities draw their variable uniformly
  over its whole domain. `advanced_ios` draws `d`, `r_self` and `r_other`
  independently, each uniformly over its range. `proximity` draws d uniformly
  over [2, 8], with the circles centered on the origin. `set_membership` draws
  one of the four states with equal probability.

## Derived quantities (computed offline — never stored by the app)

- `center_distance_norm = d / (r_self + r_other)` — 1 at tangency, 0 at
  concentric, > 1 when separated. Defined on the whole domain, monotone.
- `overlap_proportion` — proportion of circle overlap; 0 whenever separated
  (honest censoring). For equal circles of radius r at distance d < 2r:
  `A(d) = 2r² · cos⁻¹(d/2r) − (d/2) · √(4r² − d²)`; proportion = A / (πr²).
  For unequal circles, use the standard circular-lens formula; the reference
  denominator (smaller circle vs union) is the analyst's explicit choice.
- 7-point conversions or any literature-comparability index: analyst-side,
  from stored geometry, with the reminder that this app's stimulus is
  fixed-diameter (stance 5).

## Export formats

- **JSON**: full fidelity, with nested `response`, `start_response` and
  `context`, the versions, and session metadata (participant code, device
  name and custom id, notes, timestamps). The document holds the exporting
  build's `schema_version` and `instrument_version`, then `sessions`, in
  export order. Each session holds `session_id`, `created_at`,
  `participant_code`, `device_name`, `device_custom_id`, `notes` and
  `measurements`. Each measurement holds `measurement_id`, `timestamp`,
  `modality`, `position`, `response` (the payload) and `context` (every
  context field, `start_response` included, as a payload). Absent values are
  written as `null`, so every object of a kind has the same keys. Numbers
  keep full precision.
- **CSV/TSV**: tidy long format (one row per measurement), with the fixed
  column superset below (columns empty when not applicable). Rows are ordered
  by session `created_at`, then measurement `timestamp`, compared at the
  millisecond written in the file, with the identifier as the tie-break when
  two written values are equal. Sessions in a JSON document follow the same
  order. Escaping follows
  RFC 4180; TSV applies the same quoting rule with a tab as the separator, so
  a field containing a tab, a quote or a line break is quoted. Numbers are
  written at full precision, as the shortest decimal that reads back to the
  same double, with no rounding and always a dot as the decimal point. Very
  small or very large magnitudes use exponent notation (`1e-05`), which
  common CSV readers parse as a number.
  Booleans are `true` or `false`. Records end with CRLF, as RFC 4180
  specifies, and the file is UTF-8 without a byte-order mark.
- Timestamps, in every format, are ISO 8601 in UTC with milliseconds
  (`2027-01-15T08:30:05.250Z`); sub-millisecond precision is truncated, not
  rounded, with an allowance of one microsecond for binary representation
  error. A timestamp read from an export and written again is identical.
- Filename: `ios-scale_{participant|all}_{yyyy-MM-dd_HHmmss}.{ext}`, with the
  date in the device's time zone. The participant code is first trimmed of
  leading and trailing white space; then any character other than a Unicode
  letter, a digit, `-` or `_` becomes `-`. An empty code gives `all`.

Trash policy is format-independent: **all export formats (JSON included)
exclude trashed sessions.**

### CSV/TSV columns, in order

Payload columns are prefixed by modality, so that identical short names never
carry modality-dependent meanings in the same column. Start-response columns
repeat the payload columns with an additional `start_` prefix.

There are 69 columns in total: 6 + 4 + 19 + 19 + 21.

1. Session: `session_id`, `session_created_at`, `participant_code`,
   `device_name`, `device_custom_id`, `session_notes`. `device_name` is the
   system device name, which iOS returns as the generic model name (such as
   "iPad") to apps without a special entitlement. `device_custom_id` is a
   label typed by the researcher. Free-text notes are the researcher's
   content and should not hold identities (stance 6).
2. Measurement identity: `measurement_id`, `timestamp`, `modality`,
   `position`.
3. Response payload: `basic_ios_d`, `basic_ios_r`, `advanced_ios_d`,
   `advanced_ios_r_self`, `advanced_ios_r_other`, `overlap_d`, `overlap_r`,
   `set_membership_state`, `set_membership_self_position`,
   `set_membership_other_position`, `proximity_self_position`,
   `proximity_other_position`, `identification_d`, `identification_r`,
   `projection_d`, `projection_r`, `attribution_d`, `attribution_r`,
   `observation_y`.
4. Start response: the 19 columns of group 3, each prefixed with `start_`
   (`start_basic_ios_d` … `start_observation_y`).
5. Context: `style`, `color_scheme`, `shows_value`, `shows_labels`,
   `celebrations`, `language`, `reset_behavior`, `duration_ms`,
   `device_model`, `orientation`, `window_width_pt`, `window_height_pt`,
   `points_per_unit`, `increase_contrast`, `reduce_transparency`,
   `dynamic_type_size`, `bold_text`, `invert_colors`, `app_version`,
   `schema_version`, `instrument_version`.

## Changelog

- 2026-12-09 — Details fixed while the core was implemented (still a draft,
  no version bump). A reset does not restart `duration_ms`, which is
  truncated to whole milliseconds. The feedback toggles and the language hold
  for a whole passation. The export layout is specified: the JSON structure
  with explicit nulls, CRLF records, UTF-8 without a byte-order mark,
  timestamps truncated to milliseconds in every format and stable through a
  read and a write, exponent notation for extreme magnitudes, row order
  decided on the written millisecond with identifier tie-breaks, and filename
  dates in the device's time zone with the participant code sanitized. The
  Classic role-color table is added, with the unequal salience of the two
  roles stated, the light Other stroke darkened to `#8D8D91` so that every
  outline meets 3:1, and the slider handle's static shadows are distinguished from
  the stimulus circles. The modality documentation is declared part of the
  instrument.
- 2026-12-09 — Payloads, geometry constants, and the CSV column list defined
  for phase 2 (still a draft, under the draft targets). The four modalities left open
  in July are defined: `identification`, `projection` and `attribution` use
  fixed-diameter circles and a center distance, and `observation` records
  Self's vertical distance to a scene frame. `overlap` poles become tangent ↔
  concentric. Circle fills are flat, without shadow or glow, including while
  dragging. Five device accessibility settings join the context
  (`increase_contrast`, `reduce_transparency`, `dynamic_type_size`,
  `bold_text`, `invert_colors`). The scalar `start_value` becomes
  `start_response`, typed like the response, because a single number cannot
  describe the start of a multi-field response. Context values are those in
  effect at the save. The three start rules, the duration clock, the window
  and scale fields, the number formatting, and the source of `device_name` are
  now defined. No version bump: no data exists under the draft targets.
- 2026-07-30 — `color_scheme` added to the context; per-appearance circle fill
  convention documented.
- 2026-07-28 — draft created (phase 0). Targets `schema_version 2`,
  `instrument_version 1`.
