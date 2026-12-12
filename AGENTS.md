# Agent instructions

Start with **[HANDOFF.md](HANDOFF.md)**. It says where the project is, what the
owner wants, what is left (with acceptance criteria) and how to verify.

Three rules that matter most:

1. Do not redesign the editor or the reader screens. Colour changes only.
2. After every batch of edits run `python3 tool/agent/analyze.py` and
   `python3 tool/agent/check.py` (or `flutter analyze` + `flutter test` if you
   have Flutter). Never claim something works without checking.
3. Only produce a zip when the owner says "send the zip". Delete `.dart_tool/`
   first.

Design rules: [design_system.md](design_system.md). Words:
`lib/config/labels.dart`. Palette: pure black and white, `AppColors.ink/paper`.
Motion: `lib/theme/motion.dart` (critically damped springs, no bounce).
