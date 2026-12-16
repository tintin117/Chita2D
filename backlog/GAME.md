# Chita: what this game is

## Vision
An online party brawler for 2 to 8 friends on Steam ("friendslop"). Everyone plays the same modest hero, the
Bonker. Rounds are short, readable in a few seconds and full of shared chaos. The best moments are funny clips,
not clean duels.

## Pillars
1. **Shared goal first, fighting second.** Every round has an objective everyone chases (a finish line, gold, a
   hill). Bonks, hooks, ring-outs and drops are how you get ahead or stop someone else. A deathmatch by itself is
   not enough (tester feedback, 2026-12).
2. **Chaos you can read.** Traps, hazards and drops tell you about themselves before they hurt you (telegraphs,
   timers, colours). Text stays minimal.
3. **Anyone can win a round.** Catch-up rules, a leader to target, and luck keep the weakest player in it. A
   good player still wins more often.
4. **Something new every round.** Variety between rounds, sections to learn and shortcuts to find, so there is
   something to explore beyond one flat arena.
5. **Feel is solved, rules are not.** Hit feel, art and visual quality are good (owner, 2026-12-17). The work now
   is the rules and the level design.

## What this game is not
- Not a hero-roster MOBA duel. The Friendslop modes use the one Bonker.
- Not a text-heavy game. Players have said "too much text feels AI".
- Not single player. Bots exist for testing and filling seats.

## Technical rules
- Godot 4.7. Online: damage and knockback apply on the victim's own peer. Match events go through reliable
  host / authority RPCs. Bots keep peer authority 1 and use peer ids 1000+n, so key everything on `peer_id`.
- Verify through the godot-ai editor connection or the override.cfg harness (see project memory). Never
  `git stash` (it swaps the live addon's files).
- Level editing: docs/iso_level_editing.md. New arenas are appended to the end of `Arenas.LIST`.
