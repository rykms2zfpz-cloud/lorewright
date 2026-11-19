# Negative Prompt Sheet — How NOT to Sound Like AI

Research basis: public analyses of LLM prose (e.g. the Washington Post study of 300k+ ChatGPT messages on "not just X, but Y"), Wikipedia's "Signs of AI writing", writer community fanfic/webnovel guides, and the humanize-writing skill. **No single tell proves anything. Clusters do.** Rule of thumb: a pattern is a problem when it appears 3+ times in a paragraph, or once in a text that already carries the template. Vocabulary tells shift with every model generation, so rely on structure over word lists.

This sheet is injected into every generation prompt (compact form) and used by the offline linter.

## A. Structural tells (highest priority)

1. **Negative parallelism / contrast frames.** "It wasn't X. It was Y." "Not just X, but Y." "Less about X, more about Y." "This wasn't a fight. It was a massacre." *Fix:* state Y directly. If the contrast is real, say it once, with a because/although.
2. **Countdown negation.** "No fear. No doubt. Just…" *Fix:* one concrete detail.
3. **Tricolons and triads everywhere.** Three adjectives, three verbs, three clauses, every sentence. *Fix:* two, or four, or one. Break the symmetry.
4. **The punchy fragment run.** "He stopped. Breathed. Waited." *Fix:* let one longer sentence carry the beat; use fragments rarely, for real impact.
5. **The one-line paragraph as drumbeat.** Every paragraph ending on a quotable line. *Fix:* end on the action or the next thing, not the moral.
6. **Closing moral / summary line.** Scenes ending on a reflection ("And somehow, that was enough."). *Fix:* end on an image, action, or the next problem.
7. **Rhetorical question then answer.** "What did it mean? Everything." *Fix:* delete the question.
8. **Uniform rhythm.** Sentences of near-equal length; paragraphs of equal size. Human prose is bursty: 4-word sentences next to 40-word ones. *Fix:* vary on purpose; follow the sample's measured distribution.
9. **Symmetrical sentence pairs.** "While X was true, Y was also important." *Fix:* pick the one that matters.
10. **Announcing instead of showing.** "The room fell silent." "Tension filled the air." "A shiver ran down his spine." *Fix:* name what is physically observable and specific.
11. **Reaction-beat padding.** Every line of dialogue wrapped in a gesture: "She smiled softly." "He nodded slowly." *Fix:* gesture only when it changes meaning.
12. **Emotion labelled, then explained.** "Fear gripped her — the cold, creeping kind that…" *Fix:* one physical or behavioural signal.
13. **Em-dash overuse.** Several per paragraph, replacing commas and periods, stacking emphasis inside them. *Fix:* max one per page; use commas, periods, parentheses, or recast.
14. **Colon reveal.** "He had one thing left: hope." *Fix:* plain sentence.
15. **Over-explaining subtext.** Characters say what they feel, then the narrator repeats it. *Fix:* trust the reader.
16. **Name rotation.** Protagonist becomes "the young man", "the former thief", "the one who…" to avoid repeating a name. *Fix:* repeat the name or use "he/she".
17. **Everything is significant.** Every object "ancient", every look "meaningful", every pause "heavy". *Fix:* most things are just things.
18. **Perfectly tidy scenes.** Each scene wraps up its emotional arc, characters speak in complete, articulate sentences, nobody interrupts or mishears. *Fix:* messy talk, missed cues, unresolved beats.
19. **Dialogue that explains the world to someone who knows it** ("As you know, the Ley-Council…"). *Fix:* conflict-driven exposition only.
20. **Narrator summarising theme.** "In a world where power was everything…" *Fix:* cut.

## B. Fantasy-specific clichés and stock phrases

- Opening on weather/dawn/sunrise/"little did he know"; waking up; mirror descriptions; prologue with a nameless dying man.
- "Ancient evil stirs", "the weight of destiny", "chosen one" without subversion, "a world on the brink", "the fate of the realm".
- Eyes: "orbs", "piercing blue/emerald", "eyes that held centuries of sorrow", "gleaming with determination".
- "Let out a breath he didn't know he was holding", "heart hammered in his chest", "blood ran cold", "knuckles whitening", "a mix of X and Y", "something shifted", "something stirred".
- Power-up prose: "energy surged through him", "power coursed", "raw, untamed power", "he felt stronger than ever".
- Names: Elara, Lyra, Kael, Thorne, Aria, Seraphina, Elias, Lyria, Eldoria, Aethelgard, Whisperwind, Silverbrook, Eldermoor, "Sarah Chen"-style defaults, Marcus, Elara Voss, Dr. Chen. Invent names from the culture's phonology instead (see world step).
- Places: "ancient forest whispering secrets", "the Shadowlands", "Crystal Spire", "Obsidian Citadel" — avoid the first-draft default.
- "Tapestry", "symphony", "dance of", "testament to", "a kaleidoscope", "palpable", "unspoken", "intricate", "myriad", "whispers of", "echoes of", "a sense of", "the air was thick with", "hung in the air", "etched into", "couldn't help but", "found himself", "ministrations", "orbs", "shivers down the spine", "a mixture of", "ethereal", "otherworldly", "liminal", "visceral", "mere", "somehow".

## C. Vocabulary and phrasing patterns

- Vague grandeur nouns: tapestry, landscape, realm, paradigm, journey, testament, legacy, beacon, crucible, odyssey (outside literal use).
- Intensifiers and hedges: "truly", "deeply", "profoundly", "incredibly", "utterly", "suddenly" (as a crutch), "seemed to", "almost as if", "as though" repeated, "a hint of", "a flicker of".
- Stock transitions: "Moreover", "Furthermore", "Meanwhile" as scene glue, "In that moment", "For a long moment", "Then, without warning".
- Overuse of: "just", "simply", "quietly", "softly", "slowly", "gently", "carefully", "barely", "faintly".
- Pairs of adjectives or adverbs ("cold and calculating", "slowly and deliberately").
- Tag verbs: "murmured, whispered, breathed" replacing "said" in every line.
- "Smirk", "chuckle", "scoff" every other beat; "a ghost of a smile"; "the corner of his mouth twitched".

## D. Content-level tells

- Everyone is polite, reasonable and self-aware; conflicts resolve through articulate speeches.
- Characters share one voice (clean, mid-register, therapist-adjacent).
- Moral clarity delivered as a lecture; villains monologue their reasoning.
- Backstory dumped in one block; lore with Title Case Proper Nouns every sentence.
- Predictable emotional beats in predictable places; trauma as a character's only trait.
- Overuse of lists of three in worldbuilding: "three moons, three gods, three kingdoms".
- Perfect continuity of mood: no humor in dark scenes, no grief in jokes.
- The text never commits to a specific number, place, price, smell, or mistake.

## E. Formatting tells (for bible and chat output)

- Bold label on every bullet; Title Case headings; emoji; "Overview" over one sentence; closing recap; "Here's the thing"; "Let's dive in"; offers of help at the end; intros that announce.

## F. What to do instead (positive rules)

1. **Specificity:** a price, a smell, a bad habit, a wrong guess. One strange concrete detail beats three pretty adjectives.
2. **Variable rhythm:** copy the reference sample's measured sentence-length distribution and paragraph shape.
3. **Voice per character:** vocabulary, sentence shape, what they never say.
4. **Let scenes end unfinished or mid-action;** let some lines go unanswered.
5. **Use "said"** unless the verb adds information.
6. **Cut every sentence that restates the previous one.**
7. **Allow roughness that belongs to the voice** (a fragment, an aside, a joke that lands wrong) but never invent typos.
8. **Commit:** numbers, names, dates, consequences.
9. **Let characters be wrong, petty, funny, evasive, uninformed.**
10. **Prefer the second idea** over the first the model thinks of.

## G. Compact injection block (what the app prepends to generation prompts)

PRIME DIRECTIVE: write specific, surprising, character-filtered prose: the concrete detail only THIS character in THIS world would notice. Vary rhythm, trust subtext. Every rule pairs a don't with a do.
- Words: no delve, tapestry, testament, symphony of, kaleidoscope, myriad, plethora, realm (non-literal), intricate, pivotal, profound(ly), palpable, unsettlingly, visceral, resonate, embark, unwavering, ministrations, orbs, beacon, crucible, ethereal; shimmer/glint/gleam/flicker/echo/hum/thrum/ozone at most once a chapter. Do: name two real things instead of a grand abstraction.
- Phrases: no "barely above a whisper", "breath she didn't know she was holding", "shiver down her spine", "heart hammered", "weight of [abstract]", "couldn't help but", "a mix of X and Y", "something shifted", "for the first time in a long time", "maybe, just maybe", "in that moment", "the air was thick with", "a profound sense of". Do: show a body, a choice or a behaviour specific to the character.
- Structures: "not X but Y" and "it wasn't X, it was Y" at most once a chapter (state Y directly); no countdown negation; no reflexive triplets (use one exact detail, two, or four); no one-line dramatic closers after every beat; no rhetorical-question narration (turn doubt into action); no moral or summary sentences ("she realized that true strength..."); no sentence-initial participial stacks ("Taking a deep breath, he..."); at most one simile per paragraph and none in action beats; no hedge parades (seemed to, almost as if, somehow).
- Rhythm: mix fragments with at least one long clause-rich sentence per page; never three consecutive sentences of the same length or opening word; vary paragraph length with tension; start in motion and end on action or image.
- Dialogue: every speaker sounds different (vocabulary, length, what they avoid saying); people interrupt, deflect, misunderstand; nobody explains feelings in paragraphs; no "as you know"; prefer "said"; no quippy banter in every exchange.
- Emotion: never "She felt [emotion]"; replace with action, decision, physical detail or changed speech; characters can misread their own feelings; no therapist vocabulary in pre-modern settings.
- Description: specific nouns over adjectives ("the split oak where they hanged the miller", not "ancient tree"); filter through the POV character's job and bias; non-visual senses unique to this world.
- Endings: no hopeful sunrise, vow or reflection; end on a decision, reversal, new problem, unanswered line or concrete image; costs persist.
- Names: never Elara, Elena, Clara, Lyra, Kael/Kaelen, Theron, Seraphine, Thorne, Vance, Voss, Aria, Nova, Luna, Sage, Zephyr, Eldoria, Whispering Woods, Shadowfell. Build names from each culture's sound rules; mix long formal names, nicknames, plain and unflattering names; no apostrophe soup.
- Formatting: em dashes at most 2 per 1,000 words; no bold or italics for emphasis; no headings or lists in prose; no sycophantic or therapeutic tone; allow cruelty, boredom, pettiness, humour and moral mess.
- Final pass after drafting: search for banned items and rewrite whole sentences (never swap a synonym); count em dashes and "not...but"; check that each scene ends on change, not comfort.
