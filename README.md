# Lorewright

A Mac app for planning fantasy web novels until no hole is left. Claude brainstorms with you step by step; you end with a finished story bible (Markdown and editable Word file), a timeline of breaker moments, a compact brief and a negative prompt sheet that keeps generated prose from sounding like AI.

- Claude runs through the CLI that ships with the Claude desktop app (your own login, no API key).
- Apple's on-device model gives a second opinion on ideas (macOS 26 with Apple Intelligence).
- Style Lab imports EPUB, PDF, text, Royal Road and Scribble Hub chapters, measures the prose and captures the voice.
- Research behind the rules lives in `Resources/Knowledge`.

Build: `./build.sh install`. Release: bump `VERSION`, then `./build.sh publish`. The app checks GitHub releases on launch and every four hours and installs updates itself.
