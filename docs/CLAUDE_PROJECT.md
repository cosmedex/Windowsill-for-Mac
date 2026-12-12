# Setting up the Windowsill Claude Project

A Claude Project keeps Windowsill's context (the brief, the decisions, the code) in one place so every
chat starts informed. Create it at claude.ai › Projects › New project, then fill it in as below.

## Name and description

- **Name:** Windowsill
- **Description:** Free, open source macOS menu bar app that shows the real local weather on the desktop as
  calm ambient animation.

## Project knowledge

Add these, in this order of importance:

1. **The GitHub repo** `cosmedex/Windowsill-for-Mac` (Add content › GitHub). Select at least
   `CLAUDE.md`, `docs/BRIEF.md`, `project.yml`, `App/` and `Packages/`. Use the sync button after
   each milestone so Claude sees the latest code.
2. **The user flow whiteboard:** https://claude.ai/artifact/4zZ6UDQy3Uj6TnJnb4AaVf (paste the link in a chat
   when it's relevant; artifacts can't be attached as knowledge).

## Project instructions

Paste this into the Project's instructions:

```
You're helping build Windowsill, a free, open source macOS menu bar app that shows the real local
weather on the desktop as ambient animation. I'm a UX/UI designer and UI developer; treat this as a
craft project. Motion quality and restraint matter more than features.

Sources of truth, in order: CLAUDE.md (architecture, conventions, decisions log, milestones) then
docs/BRIEF.md (the original brief). When they disagree, CLAUDE.md wins. If something I ask for
contradicts a logged decision, point that out before going ahead.

Design principles: ambient, never attention seeking (if I notice it while working, it's too much);
default to Subtle; motion feels physical, with easing, inertia and natural variation, nothing
synchronized or visibly looping, nothing pops in; show less, beautifully, rather than more, cheaply.

Hard constraints: Swift 6 strict concurrency, macOS 14+, fully sandboxed, Apple frameworks only
(Sparkle in the Direct build is the one exception), no analytics or network calls other than
Open-Meteo, coordinates rounded to 2 decimal places before leaving the Mac.

When you propose UI, describe exactly what I'd see and how it moves. When something in my request
is technically wrong or a bad idea, say so and propose something better.
```
