# Lorewright

A Mac app for planning fantasy web novels until no hole is left. Claude brainstorms with you step by step; you end with a finished story bible (Markdown and editable Word file), a timeline of breaker moments, a compact brief and a negative prompt sheet that keeps generated prose from sounding like AI.

- Guided setup works like Margin's planning session: one Claude conversation per novel (resumed, so each turn is a few seconds), one small question at a time with four short options that build each field up gradually. The title is the last question. Claude offers the options, you comment or answer in your own words, Siri (Apple's on-device model) picks a favourite and adds a twist, and the Muse chat on the right knows what's on screen. "All fields" shows the full form.
- Ideas, drafts and hole-finding follow the research in `Resources/Knowledge/reference.md` per step (magic checklist, political checklist, balance table…). Answers that stray far from the usual way, or clash with the bible, get a heads-up.
- Claude runs through the CLI that ships with the Claude desktop app (your own login, no API key).
- Apple's on-device model gives a second opinion on ideas (macOS 26 with Apple Intelligence).
- Style Lab imports EPUB, PDF, text, Royal Road and Scribble Hub chapters, measures the prose and captures the voice.
- Research behind the rules lives in `Resources/Knowledge`.

Build: `./build.sh install`. Release: bump `VERSION`, then `./build.sh publish`. The app checks GitHub releases on launch and every four hours and installs updates itself.
