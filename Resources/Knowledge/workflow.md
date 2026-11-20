# Fantasy Webnovel Canon/Story-Bible Workflow Spec (for brainstorm-program generation)

Optimal workflow: lock the reader promise (genre contract and tone) first, then the power/magic system and its costs, then only the world layers the story touches (iceberg, bottom-up with top-down constraints), then cast, then arc skeleton, and from launch on run a living continuity ledger (facts, state-by-chapter, promise/payoff, retcon log) as the source of truth.

## TL;DR
- Order: P0 genre_contract → P1 core_premise → P2 power_system (hard if it resolves conflict) → P3 world_macro → P4 factions/cultures/religion/economy → P5 cast → P6 arc_skeleton → P7 style_guide → P8 serial_ops → P9 living_ledger (loops through all phases). Iterate snowflake-style: expand plot ↔ character in alternating passes.
- Genre selects modules: progression/xianxia/LitRPG → tier ladder + stat/rank sheet-by-chapter + power-ceiling-first; romantasy → dual braided arcs + HEA/HFN lock; urban → masquerade mechanics; grimdark → cost/complicity ledger; S&S → episodic, soft dangerous magic; isekai/regression → origin-world knowledge + divergence log; wuxia → jianghu/sect/code rules, mortal ceiling.
- Serial-specific: power ceiling defined before ch1, backlog before launch, promise→progress→payoff ledger per thread, append-only canon with versioned retcons and reader-facing author notes.

## Key Findings (principles → program rules)
- Sanderson L1 (his wording, brandonsanderson.com FAQ): an author's ability to solve conflict with magic is directly proportional to how well the reader understands it → rule: any power used to resolve a climax must be shown earlier (ledger check). L2 (Sanderson, 2011 Psychopomp interview): limitations are more interesting than powers; what magic can't do interests readers more (his example: Wheel of Time's male channelers go mad) → every ability needs cost/limit/flaw fields. L3: expand existing before adding new → add-element gate. L0: keep it awesome. Sanderson himself calls the laws guidelines that worked for him, not rules.
- Sanderson Promise/Progress/Payoff: tone, plot, character promises made early; middle must show measurable progress; payoff fulfills "and then some." Big-P (umbrella) plot vs little-p (arc) plot → arc tree.
- Sanderson character scales (proactivity, likability, competence): arcs = movement along scales; use as diagnostic. Villains often high competence/proactivity, low likability.
- Snowflake (Randy Ingermanson's 10 steps): 1-sentence summary (≤15 words, no character names) → 5-sentence paragraph (setup, 3 disasters, ending) → character sheets (motivation, goal, conflict, epiphany) → 1-page synopsis → character synopses → 4-page synopsis → character charts → scene list → scene details → draft; cycle back and update docs.
- Iceberg: author knows far more than shown; reveal tip, imply mass. Program flag `reveal_level` per fact.
- Top-down vs bottom-up: top-down = coherent (Jemisin-style macro-first); bottom-up = story-driven (VanderMeer-style); hybrid best for serials: rough macro map → story locale deep → back-fill with macro constraints.
- Patricia C. Wrede's "Fantasy Worldbuilding Questions" (1996; republished by SFWA in sections, 2009) as the canonical checklist: The World (basics, geography/climate/resources, history); Magic and Magicians (rules incl. what magic cannot do and its limits, practitioners, magic+tech); Peoples and Customs (customs, language, ethics, religion, population); Social Organization (government, law, war); Commerce, Trade, and Public Life; Daily Life.
- Mendlesohn's Rhetorics of Fantasy (Wesleyan UP, 2008; 2009 BSFA non-fiction award): 4 modes by how the fantastic enters: portal-quest (explain via discovery), immersive (no explaining-voice; reader inhabits), intrusion (fantastic breaks normal; escalation cycle), liminal (magic unquestioned by characters, uncanny to reader). Mode dictates exposition style; per Mendlesohn, an immersive fantasy told in a portal-fantasy voice feels leaden, and a liminal one written with intrusion naiveté feels contrived.
- Progression community (Royal Road): find the world's power ceiling and work down; scale costs with power; diverse progression sources; meaningful tier gaps; tease future tiers; external power sources can be threatened to restore tension; avoid pure-combat grind incentives; plan system around story needs.
- LitRPG community: fewer stats, lower numbers (4–6 attributes); numbers must mean something relative to people; meaningful choices > number-go-up; track every number per chapter even if hidden; ration system boxes for moments that matter; show deltas only.
- Eastern webnovel (CN): golden finger (MC's cheat) is the first question readers ask; shuangwen loop = suppression → reversal → face-slap payoff; risk = repetition. KR: hunter/gate/tower/regression/returner/constellations; stacked tropes; mechanic decides how growth is shown.
- Release ops (Royal Road community): launch burst then settle; write ≥ release rate + 1; large backlog before launch; consistency > frequency.

## Details

### Phase graph
```yaml
phases:
- id: P0_genre_contract
  depends_on: []
  inputs: [author_intent, target_platform(RR|Webnovel|KU|Wattpad|Kakao|Qidian)]
  outputs: [genre_profile.yaml, reader_promises[], mendlesohn_mode, tone_targets, content_limits, module_flags]
  q: [Primary genre + 1-2 secondary? Which reader emotion is the core payout (power-up, romance, dread, mystery, catharsis)? Ending contract (HEA/HFN, bittersweet, open, tragic)? Portal/immersive/intrusion/liminal? Western or Eastern convention set? Target length (chapters, words) + is it endless-serial or planned-finite? Comps (3)? Hard no-gos/content warnings?]
- id: P1_core_premise
  depends_on: [P0]
  outputs: [logline(1 sentence), paragraph(5 sentences: setup, disaster1, disaster2, disaster3, ending), hook, golden_finger_or_edge, central_question, theme_statement]
  q: [Who wants what, what stops them, what's at stake, in <25 words? MC's unfair edge and its built-in limit? Why this story now? What does the ending prove (theme)? What's the series-level question that stays open longest?]
- id: P2_power_system
  depends_on: [P0, P1]
  outputs: [magic_rules.yaml, tier_ladder, cost_limit_flaw table, power_ceiling, hard_soft_rating, acquisition_paths, counterplay]
  q: [Hard or soft? Will magic resolve climaxes (then hard)? Source of power? Cost (paid willingly), limitation (can't), flaw (exploitable weakness)? Who can use it and why? World ceiling and where MC ends (regional power vs god)? How many tiers, gap per tier, time per tier? Non-combat progression routes? What breaks the economy/war/society if this exists? Counters? What do readers learn when?]
- id: P3_world_macro
  depends_on: [P0, P2]
  outputs: [cosmology, geography/map, climate, resources, deep_history/eras, calendar, species]
  q: [Earth-like/alternate/other? Story footprint (how much ground)? Travel/communication times? Resource imbalances → conflicts? Ages/eras and the cataclysm(s)? What lies beneath the iceberg that shapes visible conflict? Where does magic/qi concentrate geographically?]
- id: P4_societies
  depends_on: [P3, P2]
  outputs: [factions.yaml, cultures, religions, economy/currency, law, military, languages/naming]
  q: [Each faction: goal, resource, fear, public vs secret agenda, relation matrix? How does power-system access shape class/government? Religion vs magic (miracle ≠ magic?)? Currency incl. magical currency (spirit stones, cores, XP shop)? Daily life: greetings, death rites, food, luxuries? Naming conventions per culture?]
- id: P5_cast
  depends_on: [P1, P2, P4]
  outputs: [characters/*.yaml, relationship_graph, knowledge_matrix, arc_per_character]
  q: [Motivation (abstract), goal (concrete), conflict, epiphany? Sanderson scales start/end? Power tier start/end? Lie/wound/need? Who knows which secrets when? Rival who mirrors MC? Antagonist plan independent of MC? Voice tics?]
- id: P6_arc_skeleton
  depends_on: [P1, P2, P5]
  outputs: [series_arc, volumes[], arcs[], promise_ledger_seed, foreshadow_seeds, power_curve_by_chapter, mystery_reveal_schedule]
  q: [Umbrella plot vs core arcs? Per arc: promise, progress markers, payoff, mini-climax? Power curve: tier vs chapter plot, no flat zones > N chapters? Where are breakthroughs/tournaments/romance beats? Which reveals are seeded where (min 2 plants before payoff)? Arc length target (e.g. 20–50 ch)?]
- id: P7_style_guide
  depends_on: [P0, P2]
  outputs: [style.md: POV, tense, chapter length, system-box format, term glossary, honorific rules, profanity/violence levels, banned words]
  q: [POV(s)/tense? Chapter word range? System message format & frequency cap? Translationese/honorifics (Eastern) or not? Prose register by tone? How to render stats (delta-only)? Exposition rhetoric per Mendlesohn mode?]
- id: P8_serial_ops
  depends_on: [P6, P7]
  outputs: [release_plan, backlog_target, launch_plan, chapter_template, cliffhanger_policy, author_note_policy, patreon_lead]
  q: [Release cadence sustainable at writing pace − 1? Backlog chapters before launch? Launch burst size? Patreon advance count? Chapter end types (cliffhanger/question/reveal/emotional button) rotation? Hiatus/break policy?]
- id: P9_living_ledger
  depends_on: [P2, P4, P5, P6]
  loop: per_chapter_after_publish
  outputs: [facts.jsonl, state snapshots, promise_ledger update, timeline, retcon_log, glossary]
  q: [What new facts were stated (canonical once published)? Whose state changed (tier, stats, injuries, location, items, relationships, knowledge)? Which promises progressed/paid/opened? Any contradiction with canon? Any new element violating L3 add-gate?]
```

### Dependency rules
- P2 before P3/P4 when power system shapes society (progression/xianxia/LitRPG/system); else P3 may precede P2 (epic/grimdark/S&S).
- P6 requires power_ceiling (P2) and endpoint of MC arc (P5).
- P8 blocks launch; P9 begins at chapter 1 and is append-only.
- Snowflake loop: after P6, return to P1/P5 to rewrite logline/sheets; repeat until stable.
- Discovery-writer variant: P0→P1→P2(min)→P7→draft 10–20 ch→backfill P3–P6 from text (bottom-up), then lock canon.

### Genre modules
```yaml
modules:
- if: genre in [progression, cultivation, xianxia, xuanhuan]
  add: M_tier_ladder
  fields: [realm_name, sub_stages(early/mid/late/peak), lifespan, capability_benchmarks, breakthrough_requirements(resources/insight/tribulation), failure_consequence, est_pop_share, time_to_reach]
  q: [Is there a hard filter tier most never pass? What does a breakthrough cost and risk? Body/soul parallel paths? Dao/insight vs resources? How do sect hierarchies map to realms?]
  conv: [common ladder: Qi Refining/Condensation → Foundation Establishment → Core Formation/Golden Core → Nascent Soul → Deity/Spirit Transformation → ...; each novel may rename/reorder; sects, alchemy/pills, tribulations, young-master antagonists, tournaments, face-slapping]
- if: genre in [litrpg, gamelit, system, tower, dungeon]
  add: M_system_ui
  fields: [attributes(4–6), derived_stats_formula, level_cap, xp_curve, class/skill_trees, rarity_tiers(≤5), system_personality, who_has_access, UI_format, reveal_rules, exploit_policy, loot_economy, sinks]
  q: [Is the System a character? Why does it exist (in-world origin)? Do NPCs have it? What numbers mean vs ordinary people? What choices does a level-up force? Grind ROI — does it push MC to kill everything? Cap? Hidden mechanics to discover?]
- if: genre in [isekai, reincarnation, portal, regression, returner, transmigration]
  add: M_crossover
  fields: [origin_world, transfer_mechanism, retained_knowledge, cheat, foreknowledge_scope, divergence_log, butterfly_rules, home_ties]
  q: [What skill crosses over and where is it wrong for this world? Does foreknowledge decay as events diverge? Who else crossed? Can MC go back? Was there a real home loss?]
- if: genre == wuxia or murim
  add: M_jianghu
  fields: [orthodox/unorthodox sects, alliance_leader, martial_manuals, neigong_levels, xia_code, vendettas(en/chou ledger), government_vs_jianghu]
  q: [Who arbitrates when courts fail? Which manuals exist, split where? Mortal ceiling (no immortality)? Debts of favor/vengeance per character?]
- if: genre == romantasy
  add: M_romance_arc
  fields: [romance_beats(meet/adhesion/deepening/midpoint/breakup/grand_gesture/HEA), heat_level, tropes, dual_arc_alignment_map]
  rule: HEA/HFN mandatory; romance beats and fantasy beats converge on same climax; worldbuilding creates obstacles to the couple
- if: genre == urban_fantasy
  add: M_masquerade
  fields: [secrecy_mechanism(institutional/self-policing/intrinsic), enforcers, breach_consequences, knowledge_hierarchy, thin_spots, real_city_specifics]
  q: [Why hasn't it leaked? Who cleans up? Open-masquerade variant?]
- if: genre in [grimdark]
  add: M_cost_ledger
  fields: [moral_cost_per_victory, institution_corruption, complicity_beats, glimmer_of_hope]
- if: genre in [dark_fantasy, horror_fantasy, cosmic]
  add: M_dread
  fields: [horror_source, rules_of_the_monster, sanity/corruption_track, reveal_withholding]
- if: genre == sword_and_sorcery
  add: M_episodic
  fields: [episode_template(self-contained crisis, villain, locale), personal_stakes, soft_dangerous_magic, recurring_duo]
  rule: magic usually villain-held, untrusted; avoid world-ending scope creep
- if: genre in [epic, high_fantasy]
  add: M_macro_history
  fields: [multi-POV map, prophecy/myth canon, war timeline, succession trees]
- if: genre == mythic
  add: M_pantheon
  fields: [deities, domains, myths(true vs believed), divine intervention rules]
- if: platform_convention == eastern_cn
  add: M_shuangwen
  fields: [golden_finger, suppression→reversal→payoff cadence, face_slap variety rotation, power_gap reveal schedule]
- if: platform_convention == korean
  add: M_kr_modern
  fields: [gate_ranks(E–S), guilds, constellations/sponsors, tower_floors, regression_count]
- always: [M_continuity, M_promise_ledger, M_style]
```

### Serial practices
- Power: define ceiling + MC endpoint before ch1; plot tier vs chapter; tie ladder to plot; tension via cost, external-dependency threats, injury/curse, stronger peers.
- Pacing: every chapter progresses ≥1 promise; arcs close mini-payoffs; vary chapter-end types; ration system boxes; "ding" should reveal new mechanics, not just numbers.
- Foreshadow ledger: each payoff ≥2 plants; payoff ≥ promise; log chapter IDs.
- Retcon control: published = canon; fix forward where possible; if editing: note in changed chapter + latest chapter, changelog, archive old version; full rewrite only with schedule slack. Precedents: per The Wandering Inn Wiki, pirateaba rewrote and re-released Volume 1 (begun July 27, 2016) on March 5, 2023 to match later continuity and style (448,142 words, ch 1.00–1.63; originals archived); Wildbow replaced one Worm chapter overnight and deferred cleanup to the polished edition. Silent plot-changing edits draw backlash.
- Cadence: sustainable; write > release; backlog first; burst at launch.

### Data schema / file layout
```
/canon
  genre_profile.yaml        # P0 flags, module list, promises, mode
  premise.md                # logline, 5-sentence, theme
  style.md                  # P7
  /systems
    magic_rules.yaml        # source, cost, limit, flaw, hardness, ceiling
    tiers.yaml              # ladder, benchmarks, breakthrough reqs
    system_ui.yaml          # if LitRPG
  /world
    cosmology.md  geography.yaml  history_timeline.yaml  calendar.yaml
    cultures/*.yaml  religions/*.yaml  economy.yaml  languages/naming.yaml
  /factions/*.yaml          # goal, assets, fear, public/secret agenda, relations{id:score}
  /characters/*.yaml        # see entity schema
  relationships.yaml        # edges w/ type, intensity, since_ch
  knowledge_matrix.yaml     # secret_id → [char_id, learned_ch]
  /plot
    series_arc.md  volumes.yaml  arcs/*.yaml  power_curve.csv
  /ledgers
    facts.jsonl             # {id, text, entity_ids, first_ch, reveal_level, status}
    promises.yaml           # {id, type, planted_ch[], progress_ch[], payoff_ch, status}
    state/ch_####.yaml      # per-chapter snapshot of changed entities
    retcons.yaml            # {id, date, old, new, affected_ch, announced}
    glossary.yaml
  /ops release_plan.yaml backlog.yaml
```
```yaml
entity_character:
  id, name, aliases, culture, faction, role
  motivation, goal, conflict, epiphany, lie, wound
  scales: {proactivity:0-10, likability:0-10, competence:0-10}  # start/end
  power: {tier, sub_stage, abilities:[{name, cost, limit, cooldown}], stats:{}}
  appearance, voice_notes
  arc: [{ch, change}]
  status: alive|dead|unknown
fact:
  canon_level: draft|planned|published|retconned
  reveal_level: hidden|hinted|revealed
validation:
  - published facts immutable except via retcons.yaml
  - climax resolution power must have reveal_level=revealed earlier
  - new system element requires justification vs L3
  - stats monotone unless logged cause
```

## Recommendations
- Build the brainstorm program as a DAG executor over P0–P9 with module injection from genre_profile flags; each step emits YAML validated by schema.
- Ask ≤7 questions per step; offer genre-default answers; store unknowns as `TBD` with blocking flags only where dependents need them (e.g., power_ceiling).
- Run P9 validator after every chapter: diff facts, update state snapshot, update promise ledger, flag contradictions.

## Caveats
- Convention notes (cultivation ladders, LitRPG stat counts, release cadences) are community norms, not rules; each novel renames/reorders.
- Sanderson's laws are self-described guidelines; soft magic is valid if it doesn't resolve climaxes.
- Genre boundaries (grimdark vs dark fantasy, romantasy vs fantasy romance) are contested; treat as flags not taxonomies.
