# AI Reel Generator — System Design (HLD / LLD / DB / AI)

Status: research / design only. No implementation in this document.  
Scope: v1 feasible path = **embeddings + similarity + templates/songs + deterministic assembly + light LLM text**.  
Product fit: extends TripThread media + trip context into shareable Instagram-style reels (not Google/Apple-style slideshow-only).

---

## 1. Problem statement

Given a user’s photos/videos (typically from a trip thread), produce a **creative short-form reel draft**:

1. Understand media (labels, vibe, shot roles)
2. Match song + template
3. Assemble timeline (cuts, transitions, overlays)
4. Optionally generate caption / overlay text with an LLM
5. Let the user preview, edit, export/share

### Non-goals (v1)

- Full generative video from scratch as the core
- Perfect clone of any one creator’s reel
- Online training / fine-tuning of foundation models in-product
- Guaranteeing licensed commercial music without a rights catalog

---

## 2. Design principles

1. **Retrieve, don’t freely invent** — creativity comes from curated templates + smart filling.
2. **Understanding ≠ rendering** — embeddings/labels choose; an editor builds the MP4.
3. **LLM is text-only helper** — captions, hooks, overlay lines.
4. **Async by default** — reel jobs are long-running relative to API request latency.
5. **Human-in-the-loop** — always emit a draft the user can edit before publish/share.
6. **Privacy-aware split** — prefer on-device embeddings when possible; cloud for heavy render / stronger models.

---

## 3. High-level architecture (HLD)

```text
┌────────────────────────────────────────────────────────────────────┐
│ Clients (Flutter iOS / Android / Web)                              │
│  - pick media / trip                                               │
│  - optional on-device embedding + shot signals                      │
│  - preview player, template/song overrides, edit draft             │
└───────────────┬───────────────────────▲────────────────────────────┘
                │ REST                  │ job status / signed URLs
                ▼                       │
┌────────────────────────────────────────────────────────────────────┐
│ TripThread API (Next.js / server.cjs)                              │
│  - auth, ownership, quotas                                         │
│  - create ReelJob                                                  │
│  - CRUD templates metadata (admin)                                 │
│  - fetch job / draft / publish hooks                               │
└───────────────┬────────────────────────────────────────────────────┘
                │ enqueue
                ▼
┌────────────────────────────────────────────────────────────────────┐
│ Orchestrator / Worker (new service or queue consumers)             │
│  Pipeline stages:                                                  │
│   A Ingest + normalize                                             │
│   B Embed / label / shot-role infer                                │
│   C Aggregate vibe vector                                          │
│   D Match template + song                                          │
│   E Slot casting (assign media → template roles)                   │
│   F Timeline plan (JSON edit decision list)                        │
│   G Optional LLM text fill                                         │
│   H Render (FFmpeg / Cloudinary / AVFoundation export)             │
│   I Persist draft artifacts + mark READY/FAILED                    │
└───────┬───────────────┬───────────────┬───────────────┬────────────┘
        │               │               │               │
        ▼               ▼               ▼               ▼
   Postgres        Redis/Queue     Vector index     Object storage
   (jobs,          (BullMQ /       (pgvector or     (Cloudinary /
    templates,      equivalent)     managed)         S3-like)
    embeddings
    metadata)
        │
        ▼
   Optional LLM provider (caption / overlays only)
```

### Trust boundaries

| Zone | Holds | Notes |
|---|---|---|
| Device | raw camera roll optional, local embeddings | least data exfil |
| API | auth, job create, metadata | no raw model weights required |
| Worker | media bytes or signed URLs, model inference, render | heaviest compute |
| Vector store | embeddings + ids only | no need to store pixels |
| LLM provider | text prompts derived from labels/places | avoid sending full video |

### Fit with current TripThread

Existing pieces to reuse:

- `Media` + Cloudinary direct upload / confirm
- Trip + `TripThreadEntry` as media/context source
- `GenerationStatus`-style job states (extend or mirror for reels)
- Current final-post draft flow remains for static recap; reels are a **parallel artifact type**

Do **not** overload `TripFinalPost.curatedMedia` as the reel timeline. Reels need ordered slots, durations, transitions, song, and render outputs.

---

## 4. End-to-end architectural flow

### 4.1 Happy path

```text
1. User selects trip (or media set) + optional preferred style
2. Client creates ReelJob via API
3. API validates membership/quota, writes job=QUEUED, enqueues work
4. Worker loads candidate media (user-owned / trip-scoped policy)
5. For each media item missing features:
     - fetch proxy/thumbnail or short clip sample
     - compute embedding + labels + shot role + quality scores
     - upsert MediaAssetFeatures
6. Aggregate job-level vibe embedding + label histogram
7. Rank templates by vibe similarity × constraint fit
8. Rank songs by vibe/energy/tempo compatibility with top templates
9. Cast media into winning template slots (Hungarian / greedy with constraints)
10. Build TimelinePlan JSON (canonical edit decision list)
11. Optional LLM: caption + overlay strings for text slots
12. Render MP4 (+ poster + scrubbing sprites optional)
13. Store artifacts, job=READY, notify client
14. User previews, can swap template/song/clips, re-run from stage D/E/H
15. Export/share/publish
```

### 4.2 Incremental recompute matrix

| User action | Recompute from |
|---|---|
| Swap song only | F (retiming) → H |
| Swap template | D/E → H |
| Remove/add clip | E → H (features reused) |
| Regenerate caption | G only |
| Full regenerate | C or D |

Cache embeddings aggressively; they are the expensive reusable artifact.

---

## 5. AI / ML core (system view)

### 5.1 Embedding

A model maps media → `R^d` vector (e.g. 512–768 dims).  
Same embedding space (or aligned spaces) should cover:

- image frames / video clip summaries
- text labels (`"windy commute"`)
- template vibe text or prototype reel summary vectors
- song mood text or audio-mood vectors

**Video handling (v1 practical):**

- sample N frames (e.g. 4–8) + optional short audio energy features
- mean / attention-pool frame embeddings → one clip embedding
- store both clip embedding and per-keyframe embeddings if slot casting needs close-ups vs wides

### 5.2 Cosine similarity

For vectors `a`, `b`:

```text
cos(a,b) = (a · b) / (||a|| ||b||)
```

Used for:

- clip ↔ label lexicon entry
- job vibe ↔ template vibe
- job vibe ↔ song mood
- clip ↔ template slot prototype (e.g. “hook motion shot”)

Normalize vectors on write so ranking can use dot product (= cosine).

### 5.3 Labels and vibe

Two parallel representations:

1. **Dense vibe vector** — continuous style fingerprint  
2. **Sparse labels** — top-k tags with scores for debugging, filters, LLM prompts

Example labels taxonomy (closed set v1):

- scene: `beach`, `city`, `mountain`, `food`, `transit`, `indoor`, `nightlife`
- mood: `chill`, `romantic`, `energetic`, `melancholy`, `epic`
- motion: `static`, `walk`, `vehicle`, `handheld-shake`
- shot role candidates: `hook`, `wide`, `detail`, `face`, `pov`, `outro`

### 5.4 Template as a typed recipe (not just a mood tag)

```text
Template = {
  vibe_embedding,
  vibe_labels[],
  duration_sec,
  fps_target,
  aspect_ratio,            // 9:16 for reels
  slots: [
    { role, min_dur, max_dur, allowed_media_types, embedding_prototype?, required }
  ],
  transition_default,
  text_slots[],
  music_constraints: { min_bpm, max_bpm, energy_min, energy_max },
  render_style_id           // LUT / overlay pack / caption style
}
```

Matching score (conceptual):

```text
score(template) =
  w1 * cos(job_vibe, template.vibe)
+ w2 * label_jaccard_or_weighted_overlap
+ w3 * constraint_fit(media, template.slots)   // hard penalties if infeasible
- w4 * scarcity_penalty
```

`constraint_fit` matters as much as vibe. A romantic template that needs 1 face + 4 wides cannot win if the user only has food close-ups.

### 5.5 Song matching

Song catalog row contains:

- audio preview URL / stems if licensed
- bpm, duration, chorus timestamps / beat grid
- mood embedding + labels
- energy curve optional

Score:

```text
score(song | template, job) =
  cos(job_vibe, song.mood)
+ tempo_fit(song.bpm, template.music_constraints)
+ duration_fit(song.duration, template.duration)
+ section_fit (has chorus usable as hook window)
```

Your “Hawayein / windy commute” example is mood/label retrieval. In production you need a **licensed catalog** (or user-provided audio) with the same mood embeddings.

### 5.6 Slot casting (mix-match)

After template T wins:

1. Build cost matrix: `cost[clip_i][slot_j] = 1 - similarity(clip, slot_prototype) + penalties`
2. Penalties: wrong orientation, too short, low aesthetic score, duplicate near-identical clips, faces-required miss
3. Assign with greedy + local improvement, or Hungarian algorithm for small N
4. Enforce diversity (time spread across trip days, avoid 5 near-duplicate frames)

### 5.7 Timeline plan (LLM-free editing brain)

Deterministic planner outputs JSON the renderer understands:

```json
{
  "aspect": "9:16",
  "durationMs": 15000,
  "soundtrackId": "song_123",
  "beatMarksMs": [0, 480, 960],
  "clips": [
    {
      "slot": "hook",
      "mediaId": "...",
      "srcInMs": 1200,
      "srcOutMs": 2700,
      "dstInMs": 0,
      "dstOutMs": 1500,
      "transition": "fade",
      "crop": "center-smart"
    }
  ],
  "texts": [
    { "id": "hook_title", "content": "", "startMs": 200, "endMs": 1800, "styleId": "minimal-white" }
  ]
}
```

This JSON is the **LLD contract** between matching and rendering.

### 5.8 Light LLM usage

Inputs (structured, small):

- trip title, places, dates
- top labels / vibe
- template text-slot purposes
- optional user tone (`funny`, `poetic`)

Outputs:

- caption
- 1–3 overlay lines mapped to `texts[].id`

Guardrails:

- max tokens low
- JSON schema output
- profanity / PII filters
- fallback to rule-based captions (you already have `generateDefaultCaption` patterns)

---

## 6. Logical components (LLD)

### 6.1 Service map

| Component | Responsibility | Suggested runtime |
|---|---|---|
| `ReelApi` | auth’d job CRUD, signed artifact URLs | existing Next API |
| `ReelOrchestrator` | stage machine, retries, idempotency | worker process |
| `MediaFeatureService` | embeddings, labels, shot roles, quality | worker GPU/CPU or on-device precompute |
| `VectorIndex` | ANN search over templates/songs/labels | pgvector / managed vector DB |
| `MatcherService` | template + song ranking | worker CPU |
| `CasterService` | slot assignment | worker CPU |
| `TimelinePlanner` | beat snap, durations, transitions | worker CPU |
| `CaptionLLM` | text fill | external API |
| `RenderService` | MP4 generation | FFmpeg worker / Cloudinary transform / device export |
| `CatalogAdmin` | templates, songs, label lexicon | internal tools |

### 6.2 Job state machine

```text
QUEUED → FEATURES_RUNNING → MATCHING → PLANNING → RENDERING → READY
                │              │          │           │
                └──────────────┴──────────┴───────────┴→ FAILED
READY → EDIT_QUEUED → (reenter MATCHING|PLANNING|RENDERING)
```

Persist `currentStage`, `attempt`, `errorCode`, `errorMessage`, `idempotencyKey`.

### 6.3 Feature extraction LLD

**Input:** `mediaId`  
**Steps:**

1. Resolve authoritative source URL (Cloudinary)
2. Choose representation:
   - IMAGE: resized longest-side 336–512 px
   - VIDEO: evenly spaced frames + optional 2–4s center window
3. Run embedding model
4. Run multi-label classifier head **or** nearest-neighbor against label embeddings
5. Run shot-role heuristics/model (composition, face present, motion magnitude)
6. Compute quality: sharpness, exposure, junk detection (screenshot/meme optional)
7. Persist features with `modelName`, `modelVersion`

**Idempotency key:** `(mediaId, modelName, modelVersion, paramsHash)`

### 6.4 On-device vs cloud split (LLD)

| Stage | v1 recommendation | Why |
|---|---|---|
| Embedding + labels | on-device when available; cloud fallback | privacy + cost |
| Template/song ANN | cloud (small vectors, catalogs change) | catalogs are server-owned |
| Slot casting / planning | cloud or device | cheap CPU |
| LLM caption | cloud | quality |
| Render | cloud worker for consistency; device export optional later | ops simplicity |

Protocol if device computes features:

1. Device posts `MediaFeatureUpload` with vectors + labels + modelVersion
2. API verifies user owns media, stores features, skips server embedding
3. Worker starts at aggregation/matching

Reject features from unknown `modelVersion` (embedding spaces must match catalogs).

### 6.5 Matcher LLD

```text
candidates = ANN(template_index, job_vibe, k=25)
for t in candidates:
  if not feasible(t, media_features): discard
  else score(t)
pick top template
songs = ANN(song_index, job_vibe, k=50) filtered by template.music_constraints
pick top song (or top 3 for UI alternatives)
```

Always return **explanations** for research/debug:

- top overlapping labels
- missing slot roles
- similarity scores

### 6.6 Renderer LLD

Renderer consumes only `TimelinePlan` + media URLs + soundtrack.

Responsibilities:

- download/transcode inputs
- crop to 9:16 (face-aware later; center crop v1)
- apply transitions
- mux audio with loudness normalize
- burn-in text overlays
- upload MP4 + poster
- checksum + duration validation

Renderer must be **pure**: same plan ⇒ same output bytes (approx), enabling retries.

---

## 7. Database design

PostgreSQL remains source of truth. Use `pgvector` if staying on Postgres; otherwise external vector DB with FK ids mirrored in Postgres.

### 7.1 ER diagram (new domain)

```mermaid
erDiagram
  users ||--o{ reel_jobs : userId
  trips |o--o{ reel_jobs : tripId
  reel_jobs ||--o{| reel_timeline_plans : reelJobId
  reel_jobs ||--o{| reel_artifacts : reelJobId
  reel_jobs }o--o| reel_templates : templateId
  reel_jobs }o--o| songs : songId
  media ||--o{| media_asset_features : mediaId
  reel_jobs ||--o{ reel_job_media : reelJobId
  media ||--o{ reel_job_media : mediaId
  reel_templates ||--o{ reel_template_slots : templateId
  songs ||--o{ song_beats : songId
  label_lexicon ||--o{ label_embeddings : labelId
```

### 7.2 Tables (logical schema)

#### `reel_jobs`
| Column | Type | Notes |
|---|---|---|
| id | uuid PK | |
| userId | uuid FK | |
| tripId | uuid NULL FK | optional scope |
| status | enum | see state machine |
| currentStage | text | |
| selectedTemplateId | uuid NULL | set after matching / user override |
| selectedSongId | uuid NULL | |
| vibeEmbedding | vector NULL | job aggregate |
| vibeLabels | jsonb | `{label, score}[]` |
| options | jsonb | duration preference, tone, aspect |
| errorCode | text NULL | |
| errorMessage | text NULL | |
| createdAt / updatedAt | timestamptz | |

Indexes: `(userId, createdAt DESC)`, `(status, updatedAt)` for workers.

#### `reel_job_media`
| Column | Type | Notes |
|---|---|---|
| reelJobId | uuid | |
| mediaId | uuid | |
| orderHint | int NULL | user pin order |
| include | bool | default true |
| roleLock | text NULL | user forces clip into role |

PK `(reelJobId, mediaId)`.

#### `media_asset_features`
| Column | Type | Notes |
|---|---|---|
| id | uuid PK | |
| mediaId | uuid FK | |
| modelName | text | e.g. `tripthread-clip-v1` |
| modelVersion | text | |
| embedding | vector(d) | required |
| labels | jsonb | |
| shotRoles | jsonb | scores per role |
| quality | jsonb | sharpness, aesthetic, junk |
| durationMs | int NULL | |
| width / height | int | |
| createdAt | timestamptz | |

Unique: `(mediaId, modelName, modelVersion)`.  
ANN index on `embedding`.

#### `reel_templates`
| Column | Type | Notes |
|---|---|---|
| id | uuid PK | |
| slug | text unique | |
| title | text | |
| status | enum ACTIVE/DEPRECATED | |
| durationMs | int | |
| aspectRatio | text | `9:16` |
| vibeEmbedding | vector | |
| vibeLabels | jsonb | |
| musicConstraints | jsonb | bpm/energy |
| renderStyleId | text | |
| sourcePrototypeUri | text NULL | sample reel used to author template |
| version | int | |

#### `reel_template_slots`
| Column | Type | Notes |
|---|---|---|
| id | uuid PK | |
| templateId | uuid FK | |
| slotKey | text | `hook`, `broll_1`… |
| role | text | |
| required | bool | |
| minDurationMs / maxDurationMs | int | |
| allowedMediaTypes | text[] | IMAGE/VIDEO |
| prototypeEmbedding | vector NULL | |
| sortOrder | int | |

#### `songs`
| Column | Type | Notes |
|---|---|---|
| id | uuid PK | |
| title / artist | text | |
| licenseSource | text | critical for legality |
| previewUrl / storageKey | text | |
| durationMs | int | |
| bpm | float | |
| moodEmbedding | vector | |
| moodLabels | jsonb | |
| energy | float | 0–1 |
| isActive | bool | |

#### `song_beats`
| Column | Type | Notes |
|---|---|---|
| songId | uuid | |
| beatMs | int | |
| strength | float | |
| section | text NULL | intro/verse/chorus |

#### `label_lexicon` + `label_embeddings`
Closed vocabulary used for NN labeling and UI filters.  
`label_embeddings` keyed by `(labelId, modelName, modelVersion)`.

#### `reel_timeline_plans`
| Column | Type | Notes |
|---|---|---|
| id | uuid PK | |
| reelJobId | uuid FK | |
| revision | int | increments on edits |
| planJson | jsonb | canonical TimelinePlan |
| matcherDebug | jsonb | scores, rejected templates |
| createdAt | timestamptz | |

Unique `(reelJobId, revision)`.

#### `reel_artifacts`
| Column | Type | Notes |
|---|---|---|
| id | uuid PK | |
| reelJobId | uuid FK | |
| timelineRevision | int | |
| type | enum | MASTER_MP4, POSTER, GIF_PREVIEW |
| url | text | |
| width / height / durationMs | | |
| bytes | int | |
| checksum | text | |
| createdAt | timestamptz | |

### 7.3 Relationship to existing tables

- `media.id` is the stable FK; do not duplicate Cloudinary URLs as source of truth beyond existing `Media`.
- Optional later: `trip_final_posts.reelJobId` or a new `TripReel` publish entity for feed integration.
- Keep `TripFinalPost` static recap path unchanged while reels mature.

---

## 8. API surface (LLD)

### Create job
`POST /api/reels/jobs`

```json
{
  "tripId": "...",
  "mediaIds": ["..."],
  "options": {
    "targetDurationMs": 15000,
    "tone": "poetic",
    "templateId": null,
    "songId": null
  }
}
```

Returns `{ jobId, status }`.

### Get job
`GET /api/reels/jobs/:id` → status, stage, selected template/song, artifact URLs, explanation summary.

### Override + regenerate
`POST /api/reels/jobs/:id/regenerate`

```json
{ "templateId": "...", "songId": "...", "fromStage": "MATCHING" }
```

### List alternatives
`GET /api/reels/jobs/:id/alternatives` → top templates/songs with scores.

### Publish/share (product-specific)
Hook into existing share/deep-link systems once artifact exists.

All endpoints: auth, membership checks, rate limits, quota (daily reel renders).

---

## 9. Queue / workers / observability

- Queue: Redis-backed (BullMQ or equivalent). Separate queues: `features`, `match`, `render` so render backlog does not block feature extraction.
- Visibility timeout + heartbeat for long FFmpeg jobs.
- Exactly-once stage transitions via DB transaction: `UPDATE ... WHERE status=expected`.
- Metrics: stage latency, model version mix, template win rate, render failure rate, cost per READY job.
- Trace id = `reelJobId` across logs.

---

## 10. Security, privacy, compliance

1. Only media the user may use (owner/trip policy) enters a job.
2. Signed short-lived URLs for worker fetches.
3. Do not send full videos to LLM providers in v1.
4. Song license fields enforced; disable tracks when rights expire.
5. Model/version pinning to prevent embedding space drift attacks from clients.
6. Abuse quotas: max media per job, max concurrent renders per user.

---

## 11. Cost & feasibility model (v1)

| Piece | Relative cost | Notes |
|---|---|---|
| Embeddings | low–medium | cache per media forever (per model version) |
| Vector search | very low | tiny catalogs initially |
| LLM captions | low | one short call |
| Render | medium | CPU/GPU time dominates |
| Generative video | high | excluded from v1 core |

**Feasible v1 quality bar:** “feels like a CapCut template auto-fill with smart clip choice,” not “Runway generates unique footage.”

---

## 12. Bootstrapping templates from ~10 example reels

Offline authoring pipeline (ops/ML, not user runtime):

1. Ingest sample reels
2. Detect cut boundaries → slot durations
3. Classify each segment role
4. Embed segments + whole-reel vibe
5. Extract beat grid from soundtrack (or replace with catalog twin)
6. Store as `reel_templates` + `reel_template_slots`
7. Curators edit roles/text slots until reusable
8. Freeze `version`

Runtime never copies sample pixels; it reuses structure + style id.

---

## 13. Failure modes

| Failure | System behavior |
|---|---|
| Too few usable clips | fail early with `INSUFFICIENT_MEDIA`, suggest lower-constraint templates |
| No feasible template | return best partial + warnings, or fallback “simple beat montage” template |
| Feature model timeout | retry then mark FAILED; keep successful per-media features |
| Render crash | retry with safer encode preset |
| LLM down | rule-based caption fallback |
| Song unavailable | next-best song auto-pick |

---

## 14. Phased rollout

### Phase 0 — Design validation
Taxonomy, 5–10 hand-authored templates, fake matcher on labeled fixtures.

### Phase 1 — Features + matching only
No fancy render: output TimelinePlan + still sequence preview.

### Phase 2 — Deterministic render + song catalog
MP4 draft, user overrides.

### Phase 3 — On-device embeddings + better shot-role model

### Phase 4 — Feed publish integration + growth analytics

### Phase 5 (optional) — Generative B-roll / effects as add-on, not core

---

## 15. Monorepo layout (separate components, shared schema)

Stay in the TripThread monorepo, but isolate reel code as its own packages/processes. **One Prisma schema / one Postgres** remains shared.

```text
TripThread/
├── prisma/schema.prisma              # shared DB including reel_* tables
├── src/                              # existing Next API
│   └── app/api/reels/                # thin HTTP adapters only
├── packages/                         # (or top-level folders if you prefer no workspace yet)
│   ├── reel-core/                    # pure TS: types, scoring, casting, TimelinePlan
│   ├── reel-feature/                 # embedding/label adapters (interfaces + local/cloud impl)
│   └── reel-caption/                 # prompt builders + LLM provider adapter
├── workers/
│   └── reel-worker/                  # stage machine, queue consumers, FFmpeg render
├── mobile/lib/reels/                 # Flutter UX + optional on-device features
└── documentations/technical/20-...
```

### Boundaries

| Component | Allowed deps | Must not do |
|---|---|---|
| `reel-core` | none/runtime-light | no Prisma, no HTTP, no FFmpeg |
| API routes | `reel-core`, Prisma, auth | no model inference, no render |
| `reel-worker` | `reel-core`, Prisma, queue, FFmpeg, feature/caption adapters | no JWT session handling for clients |
| `reel-feature` | model runtimes / HTTP to inferencing | no product auth rules |
| Flutter `reels` | API client, local ML optional | no direct DB |

### Process topology (still monorepo)

1. **API process** (`server.cjs`) — create job, auth, quota, read status  
2. **Reel worker process** — features/match/plan/render  
3. **Flutter app** — UX  

Same repo, separate deployables. Mirror how `scheduler/` is already independent from the API.

### Shared schema rule

- All `reel_*` / `media_asset_features` tables live in `prisma/schema.prisma`
- Worker and API both use Prisma against the same DB
- Vector column via `pgvector` extension (or store `float[]` / bytes first and add ANN index next)

---

## 15b. Do you need LangChain / LangGraph / an “agent”?

### Recommendation for v1: **No.**

This product is a **pipeline / workflow**, not an autonomous agent:

```text
features → match → cast → plan → (optional caption) → render
```

| Tool | Need for v1? | Notes |
|---|---|---|
| LangChain | **No** | Useful glue, not required; adds abstraction cost |
| LangGraph | **No** | For branching multi-agent loops; overkill here |
| Multi-agent “director” | **No** | Expensive/unpredictable vs template matcher |
| OpenAI Agents SDK / similar | **No** for core | Optional later for experiments only |
| Plain TypeScript stage machine + queue | **Yes** | Matches your cost and control goals |

Use an LLM as a **single function call** for captions/overlays.  
If you later want tool-calling “fix a plan,” add it behind `reel-caption` / a planner interface — don’t entangle the whole system in a framework first.

### “Agentic development” (building with AI coding tools)

You do **not** need a special agent platform signup to implement this architecture.  
Cursor/your current workflow is enough for development. Product runtime ≠ coding agents.

---

## 15c. External providers — what to sign up for (cheap-first)

### Required to implement a usable v1

| Need | Cheap-first choice | Signup? |
|---|---|---|
| Postgres + files you already have | Existing Postgres + Cloudinary | Already in TripThread |
| Job queue | Redis (Upstash already used for cache) **or** DB-backed queue table first | Maybe enable Redis lists / separate Redis if you don’t want to overload cache Redis |
| Embeddings | **Open-source CLIP/SigLIP** via ONNX/TFLite/local Python sidecar or on-device | No paid signup if self-hosted |
| Vector search | **pgvector** on your Postgres | Free extension; no new vendor |
| Render | **FFmpeg** in `reel-worker` | Free |
| Music | Start with **licensed free catalog** (e.g. Creative Commons / Epidemic-style later) or user-provided audio | Rights matter more than ML |

### Optional (can delay)

| Need | Cheap-first choice | Notes |
|---|---|---|
| LLM captions | **Gemini free tier** / **Groq free tier** / local **Ollama** in dev | Keep provider behind interface; free tiers change — always have rule-based fallback |
| Hosted GPU embeddings | Only if phones/local CPU too slow | Replicate/Modal/etc. are paid — avoid on free tier path |
| AWS Bedrock / SageMaker | **Not for v1** | Powerful but paid/complex vs your goal |
| Fully managed multimodal “AI video” APIs | **Not for v1 core** | Conflicts with affordable free feature |

### Explicit non-goals for cheap v1

- No AWS Bedrock-required stack  
- No LangGraph-required stack  
- No paid generative video API as the reel builder  
- No training your own foundation model from 500 reels  

### Suggested default runtime stack (cost-optimized)

```text
Flutter app
  + optional on-device embedding model (later)
Next API (auth/jobs)
Postgres + Prisma + pgvector
Redis queue (or Postgres jobs table in phase 1)
reel-worker:
  - Node stage machine
  - embedding via local ONNX or small Python sidecar (open model)
  - FFmpeg render
  - optional LLM HTTP call for caption only
```

This is the cheaper alternative to AWS multimodal platforms: **open models + your worker + FFmpeg + light LLM**.

---

## 15d. Step-by-step implementation walkthrough (design order — do not skip)

### Phase A — Close data contracts (no ML scale yet)

1. Freeze taxonomy: labels, shot roles, template JSON shape, `TimelinePlan` JSON schema  
2. Add Prisma models (`reel_jobs`, features, templates, songs, plans, artifacts)  
3. Write 3–5 **hand-authored templates** + 1 fallback “simple montage”  
4. Build golden fixtures: sample media set → expected template/song/slots (can come from your 500 later)

### Phase B — Monorepo skeleton (separate packages, no polish)

1. Create `reel-core` with pure scoring/casting/plan types  
2. Create `workers/reel-worker` process entrypoint (even if it only logs stages)  
3. Add API routes that create/read jobs only  
4. Choose queue: Postgres `reel_jobs` polling **first** (cheapest), Redis queue when load hurts  

### Phase C — Features without paid APIs

1. Implement `MediaFeatureService` with open embedding model (local/sidecar)  
2. Persist `media_asset_features` + modelVersion  
3. Aggregate job vibe + labels  
4. Measure latency/cost on 10–50 clips before continuing  

### Phase D — Matching + plan (still may skip MP4)

1. Seed templates/songs with vibe embeddings  
2. Implement cosine rankers + constraint fit in `reel-core`  
3. Emit `TimelinePlan` + debug scores to DB  
4. Flutter: show chosen template/song + clip order (preview as stills)

### Phase E — Render

1. FFmpeg assembler from `TimelinePlan`  
2. Upload MP4/poster to Cloudinary/storage  
3. Quotas: max jobs/day, max seconds, 720p free defaults  

### Phase F — Optional LLM captions

1. Provider interface (`Ollama | Gemini | Groq | none`)  
2. Free tier = rules only or 1 caption call  
3. Never block render on LLM failure  

### Phase G — Use your 500 reels correctly

1. Parse inputs/outputs into plans/template families  
2. Train **small ranker heads** offline (separate scripts/, not runtime agents)  
3. Evaluate against holdout; only then replace rule weights  

### Phase H — Freemium switches

1. Entitlement flags in API  
2. Paid: longer duration, 1080p, premium templates, priority queue, LLM on  

### Definition of done for “v1 free feature”

- User can create a draft reel from trip media  
- Template+song auto-selected  
- MP4 draft returned under quota  
- No paid generative-video dependency  
- LLM optional with fallback  
- Worker isolated from API process  

---

## 15e. Technical decisions — LOCKED

| # | Decision | Status |
|---|---|---|
| 1 | Queue: **Postgres polling first** | **LOCKED — Yes** |
| 2 | Captions: **rules first**, LLM later | **LOCKED — Yes** |
| 3 | Music: **free/licensed catalog on day 1** (not user-only) | **LOCKED — Yes** |
| 4 | Embeddings: **worker-local open model first**; on-device later | **LOCKED — Yes** |
| 5 | **No LangChain / LangGraph / agent framework in v1** | **LOCKED — Yes** |
| 6 | Vector: **pgvector** | Locked by cheap-stack default |
| 7 | No AWS Bedrock requirement in v1 | Locked by cheap-stack default |
| 8 | No foundation-model fine-tune in v1 | Locked earlier |
| 9 | Free limits: daily jobs, 15s, 720p, basic templates | Product default until freemium |
| 10 | Monorepo + separate `reel-core` / `reel-worker` / thin API | Locked earlier |

Design is closed for v1 architecture. Implementation may start from Phase A when scheduled.

---

## 15f. Day-1 free music catalog

Requirement: users can get a soundtrack without uploading their own audio.

### Rules

1. Only tracks you have **redistribution + app sync rights** for (not random YouTube rips).
2. Start tiny: **20–50 tracks** across moods (`chill`, `romantic`, `energetic`, `epic`, `melancholy`).
3. Store in `songs` + `song_beats` (bpm, duration, mood labels; beat grid can be precomputed offline).
4. Prefetch mood embeddings with the **same modelVersion** as media vibe embeddings.
5. Free tier: catalog only. Paid later can add larger packs / user upload.

### Practical sourcing options (pick one before impl)

- Curated **Creative Commons** tracks with licenses that allow commercial app use + modification (verify each file’s license)
- A free developer tier from a stock-music API that explicitly allows short-form app use (still check ToS)
- Commission / buy a small royalty-free pack once

**Do not** scrape Instagram/YouTube audio for the catalog.

### Minimal catalog row for day 1

```text
title, artist, licenseSource, licenseUrl, storageUrl,
durationMs, bpm, moodLabels[], energy, isActive
```

Beat marks: offline script once per track; if missing, planner falls back to fixed cut cadence.

---

## 15g. Bootstrapping from ~10 finished reels (no embeddings/taxonomy yet)

Current asset reality: **~10 final reels + the clips used to make them**.  
Missing today: embeddings, taxonomy, template JSON. That is normal. Those are **derived**, not required as inputs from creators.

### What 10 reels are enough for

| Outcome | Enough? |
|---|---|
| Hand-author **3–8 templates** | **Yes** (primary use) |
| Freeze first label/shot-role taxonomy | **Yes** |
| Golden test fixtures for matcher/planner | **Yes** |
| Train a supervised ranker | **No** (too few; keep rules/weights) |
| Train generative models | **No** |

Treat 10 as **template mining + QA fixtures**, not as an ML training set. Grow toward dozens/hundreds later for rankers.

### Offline bootstrap procedure (before/during Phase A)

For each of the 10 finals:

1. **Inventory**
   - `final_reel` file
   - list of source clips/images used
   - optional: song name if known
2. **Watch + annotate by hand** (spreadsheet is fine)
   - vibe labels (from the closed taxonomy below)
   - rough cut count / duration
   - slot sequence in plain English: `hook → wide → detail → wide → outro`
   - text overlay style (none / minimal / heavy)
   - pacing: slow / medium / fast
3. **Cluster into template families**
   - e.g. Soft Travel, Party Night, Food Closeup, Commute/Windy, Epic Scenic
   - multiple reels can map to one family
4. **Author `reel_templates` + slots** from each family (not 1:1 copy of every reel)
5. **Run worker-local embeddings later** on source clips + on template vibe text / prototype frames
6. **Store the 10 as fixtures**: inputs + expected template family + expected slot order

No need to invent embeddings manually. After the open model is wired, generate them in batch.

### v1 closed taxonomy (start here; edit only with care)

**Scene:** `beach`, `city`, `mountain`, `food`, `transit`, `indoor`, `nightlife`, `nature`  
**Mood:** `chill`, `romantic`, `energetic`, `melancholy`, `epic`  
**Motion:** `static`, `walk`, `vehicle`, `handheld`  
**Shot roles:** `hook`, `wide`, `detail`, `face`, `pov`, `outro`

Keep this list small. New labels require regenerating label embeddings for that modelVersion.

### Template JSON minimum (hand-authored from annotations)

```text
slug, title, durationMs, aspectRatio=9:16,
vibeLabels[],
slots[{ slotKey, role, required, minDurationMs, maxDurationMs, allowedMediaTypes }],
musicConstraints[{ moodLabels, minBpm, maxBpm, energyMin, energyMax }],
renderStyleId
```

`vibeEmbedding` / slot `prototypeEmbedding` are filled by batch job once the embedding model exists — not by hand.

### Suggested yield from 10 reels

- **1 fallback** always-on montage template (weak constraints)
- **3–5** styled templates from clusters
- **20–50** catalog songs tagged with the same mood labels
- **10** golden fixtures for regression later

### If annotation is ambiguous

Prefer fewer templates with looser slots over many brittle templates.  
v1 quality comes from **good recipes + constraint fit**, not from training on 10 examples.

---

## 16. Summary architecture in one paragraph

User media is fingerprinted into embeddings and labels (on-device or cloud). A job aggregates those fingerprints into a vibe. The matcher retrieves the best template recipe and compatible licensed song using cosine similarity plus hard slot constraints. A caster fills template roles with the user’s clips. A deterministic planner emits a TimelinePlan JSON. An optional LLM fills text slots. A renderer turns the plan into an MP4 draft for preview and share. This is an **AI retrieval + editing system**, not an end-to-end generative-video system, which is why it is the feasible low–medium cost v1.

---

## 17. Can 500 input→output reels train a model? (supervised learning)

### Short answer

**500 finished reels + their inputs is useful, but not enough to train a general “reel generator model” end-to-end.**  
It is enough to bootstrap **templates + a small supervised ranker/classifier** on top of frozen embeddings. That matches the cost-efficient architecture.

### What each training target needs

| Learning target | 500 pairs enough? | Why |
|---|---|---|
| Train generative video model from scratch | **No** | Needs orders of magnitude more data + huge compute |
| Fine-tune large video/LLM editor end-to-end | **Usually no** | Overfits; expensive; fragile generalization |
| Author / cluster templates from outputs | **Yes** | 500 can yield dozens of reusable recipes after curation |
| Supervised **template ranker** (pick template id) | **Yes, as v1** | Classic ML / small MLP on frozen features |
| Supervised **song ranker** / mood classifier | **Yes, as v1** | Same; freeze audio/text embeddings |
| Shot-role classifier head | **Maybe** | Works if labels are clean; still benefit from more data |
| Clip→slot casting policy | **Weak alone** | Better as rules + ranker; improve with user edit feedback later |
| Caption LLM fine-tune | **Optional / often unnecessary** | Prompting + 500 exemplars in eval set is cheaper |

### Correct way to use 500 pairs

Treat each example as:

```text
inputs:  media set (+ optional trip metadata)
output:  final reel
derive:  cut list, slot roles, duration pattern, vibe, song mood, text style
```

Then do **supervised learning only on decision heads**, not on pixel generation:

1. Freeze a pretrained embedding model (do not train this from 500 clips)
2. From each finished reel, extract a **TimelinePlan-like label** (cuts, roles, template family, song mood)
3. Train small models:
   - `P(template_family | job_vibe, media_stats)`
   - `P(song_mood_bin | job_vibe)`
   - optional `P(role | clip_embedding)`
4. Keep assembly/render rule-based
5. Hold out ~20% (100) for evaluation; never train on those

### Data quality > data count

500 high-quality, diverse, rights-clean pairs beat 5,000 noisy ones. Requirements:

- clear mapping from source clips → final timeline
- diverse vibes (not 500 beach montages only)
- consistent annotation of roles/templates
- licensed songs or mood proxies you can legally reuse

### Learning after launch (better than only 500 offline pairs)

Online supervision is cheaper and stronger:

- user keeps / publishes draft ⇒ positive
- user swaps template/song/clips ⇒ preference pairs
- user deletes draft ⇒ negative

This becomes continuous **learning-to-rank** improvement without training a generative model.

### Practical recommendation

- **Do not** plan v1 around “train our own reel generation model on 500 examples.”
- **Do** use 500 to: build template catalog, evaluate matcher, train small ranking heads.
- Revisit heavier fine-tuning only after you have **tens of thousands** of accepted plans or clear failure modes that rules cannot fix.

---

## 18. Cost efficiency & freemium economics

### Cost order (cheapest → most expensive per job)

1. Cached embeddings reuse — ~$0 marginal
2. Vector search + matching CPU — near $0
3. Rule-based caption fallback — $0
4. Short LLM caption call — cents or less
5. Video render/transcode — **main bill**
6. Generative video — excluded from free tier core

### Architecture choices that keep free tier affordable

1. **Retrieval + templates, not generative video core**
2. **Embed once per media / model version; never re-embed on every regenerate**
3. **On-device embeddings when possible** (shift CPU off your bill)
4. **LLM optional + hard capped** (or free tier uses rule captions only)
5. **Short default duration** (e.g. 10–15s) on free tier
6. **Resolution/bitrate caps** on free renders (e.g. 720p)
7. **Async quotas** so abuse cannot spawn unbounded FFmpeg
8. **Deterministic re-render from stored plan** when only text changes
9. **Fallback template** that skips expensive beat-sync polish if needed
10. **Catalog songs** you host/compress once; don’t call paid music AI per job

### Suggested freemium levers (product + systems)

| Lever | Free | Paid |
|---|---|---|
| Reels / day or / month | low cap (e.g. 3–7) | higher / unlimited soft cap |
| Max media per job | 8–12 | 20–30 |
| Output length | 15s | 30–60s |
| Resolution | 720p | 1080p |
| LLM captions | off or 1x | on |
| Template pack | basic set | premium packs |
| Priority render queue | best-effort | priority |
| Watermark | optional free watermark | none |

### Control-plane requirements (must-have for free feature)

- per-user daily job + render seconds budget in Redis/Postgres
- reject at API before enqueue when budget exceeded
- worker concurrency limits + circuit breaker on render queue depth
- cost metrics: `$/READY job`, render-seconds, LLM tokens, cache hit rate
- degrade gracefully: still return plan preview even if render budget exhausted

### Why this approach stays optimized for you as operator

You mainly pay for **render minutes** and rare **LLM tokens**, not for training GPUs or per-user generative video APIs.  
500 example reels improve **matching quality** without forcing an expensive custom model training loop.  
Freemium converts the expensive dimensions (seconds rendered, resolution, LLM, priority) into paid upgrades while free users still get value from the cheap path: embeddings + similarity + templates.
