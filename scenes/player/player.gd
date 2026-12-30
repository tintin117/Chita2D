class_name Player extends CharacterBody2D
## A hero: move, aim, dash (charges, passes through rocks), and two skills: basic (LMB) and one signature skill (RMB). Input actions are prefixed p1_ / p2_.

signal hp_changed(hp: int, max_hp: int)
signal refused(slot: int)   ## a press that cannot go out: a skill slot, or -1 for the dash (the kit bar shakes)
signal ult_cast(title: String, blurb: String)   ## the local player let the ultimate go (the combat HUD slams its name)
signal healed(amount: int)   ## health actually gained (the combat HUD's green flash)
signal downed
signal stats_changed   ## level, skill rank or gear changed and stats were recomputed
signal bomb_touch(other: Player)   ## the hot-potato carrier (owner's peer only) touched `other`; the match decides the pass
signal emoted(player: Player)
signal fragged(victim: Player, killer_peer: int, cause: String)   ## online: emitted on every peer when a player dies (killer_peer 0 = no player; cause = "hit" | "fall" | "bomb" | "meteor" | "reflect")

const SLOTS := ["basic", "skill", "ult"]   ## input action suffixes; slot 0 = LMB basic, slot 1 = RMB skill, slot 2 = F ult (only heroes that have one)
const ULT_SLOT := 2
const PURIFY_IMPACT := "purify"
const FirePx := preload("res://spells/fire_px.gd")   ## the Mage kit's pixel fire (Kindling flames)
const FireFx := preload("res://spells/fire_fx.gd")   ## its hit licks
const ULT_TAKEN := 0.35    ## damage taken fills the ult at this rate of damage dealt: the one getting beaten on gets a way back
const WEAPON_CAST := 10    ## _net_cast slot offset meaning "the Friendslop weapon held in that slot"
const SOLID_MASK := 1    ## collision layer of rocks and the dummy
const WALL_MASK := 32    ## collision layer of the hard room walls (rocks are not on it): a dash never passes these
const LOW_MASK := 64     ## collision layer of low rails (Colosseum): walking bumps into them, shots and dashes go over
const MAX_DASH := 2         ## the dash is what shakes off a lock-on, so it is scarce: one escape, one spare
const DASH_SPEED := 1500.0
const DASH_TIME := 0.16
const DASH_RECHARGE := 2.5
const AIM_REACH := 280.0   ## aim_pos distance for stick aiming
const BUFFER_TIME := 0.25  ## a press this close to coming off cooldown is queued, not dropped (was 0.15: mashing between swings ate presses)
const COLORS := ["Blue", "Yellow", "Red", "Black"]   ## Tiny Swords unit colours, by player_index % 4
const TEAM_SPRITES := ["Red", "Blue", "Yellow", "Black"]   ## teams 2 and 3: Extraction only
const TEAM_COLORS := [Color("ff6a5f"), Color("5fa8ff"), Color("ffd84a"), Color("b9b9c8")]
const NAME_COLORS := [Color("5fa8ff"), Color("ffd84a"), Color("ff6a5f"), Color("b9b9c8"), Color("6fe08a"), Color("e08aff"), Color("ff9a3c"), Color("4fe3e3")]
const RESPAWN_TIME := 3.0
const ONLINE_HIT_IFRAMES := 0.15   ## offline a hit grants 0.7s; online that would swallow most basic attacks
const KNOCK_BASE := 220.0          ## launch speed of a light hit: a flinch (~11 px) so basic combos keep connecting
const KNOCK_LIGHT_DMG := 15        ## hits up to this damage are light; only heavier ones (finishers, skills) launch. Was 12: the
								   ## Tidecaller's 15-dmg swing then shoved its target out of his reach every hit, and a held LMB
								   ## (hold-to-chase) walked him forward after it
const KNOCK_PER_DMG := 20.0        ## extra launch speed per damage above KNOCK_LIGHT_DMG (skills add their own Spell.shove on top)
const KNOCK_MAX := 1500.0
## True while a basic attack's hit is being dealt (set around the take_damage call by the basic itself, on every peer).
## Basic attacks only flinch their target (the punch, the flash, the brief slow): no push at all, whatever the damage,
## so nobody gets shoved out of a swing. Launches belong to skills, ults and the Knight's 3rd-swing finisher.
static var basic_hit := false
static var truce := false   ## Extraction (co-op): no player can hurt, target or block the shots of another
const KNOCK_DECEL := 2200.0        ## slide = v^2 / (2 * this): a 1470 px/s launch carries ~490 px. The Hook sizes its pull from this
const ATTACK_MOVE := 0.9           ## move speed multiplier during the cast lock (was 0.75: speed pulsed 75/100% on every shot, felt sticky)
const ATTACK_MOVE_MELEE := 0.4     ## melee heroes plant during a swing, so a hit reads as committed (docs/game_feel_pace.md)
const HIT_SLOW_LIGHT := [0.75, 0.2] ## [speed multiplier, seconds] on the victim of a light hit: lets a chaser stay on them
const HIT_SLOW_HEAVY := [0.55, 0.4] ## (was 0.3 / 0.3s light, 0.5 / 0.6s heavy: under steady fire you walked in mud)
const SINK_TIME := 0.3             ## seconds over water before you drown
const LAST_HIT_WINDOW := 4.0       ## a fall within this long of a hit is credited to the hitter
const GIANT_SCALE := 1.8
const BOMB_FUSE := 8.0
const BOMB_GRACE := 1.2            ## after getting or passing the bomb, no passing for this long (no instant ping-pong)
const BOMB_PASS_DIST := 56.0
const SLOTS_NAME := ["LMB", "RMB", "F"]
const EMOTES := ["Bonk!", "Haha", "Oops", "GG"]
const EMOTE_COOLDOWN := 1.5
const CHICKEN_SCALE := 0.7
const HIT_STOP := [0.05, 0.09, 0.14]   ## sprite hit-stop seconds: light hit, heavy hit, kill
## Ring-outs, the rule players learn: every hit adds a Stagger stack (pips under the HP bar). At STAGGER_MAX the
## hero is Off-Balance (red cracked ring at the feet), and only then can a knock carry them into the water. The first
## real knock on an Off-Balance hero is a Launch: it flies LAUNCH_MULT further and spends the stagger. Stacks fall off
## after Modifiers' "stagger" secs without a hit.
const STAGGER_MAX := 3
const LAUNCH_MULT := 1.35
const STUN_IMMUNITY := Modifiers.HOLD_IMMUNITY             ## after a stun wears off, no new stun for this long: no stunlocks in a brawl

@export var player_index := 0
var ai: BotBrain            ## set before add_child: this player is a bot and its input comes from here, not the keyboard
var team := -1              ## 0/1 in a team match (Red/Blue), -1 = free-for-all
var friendly_fire := true   ## false: hits from a teammate do nothing
var peer_id := 0            ## who this player is in the match (kills, pickups, bombs); the owning peer, or a made-up id for a bot
var online := false         ## set by the match before add_child; the node's multiplayer authority is then the owning peer
var display_name := ""
var respawn_point := Callable()   ## online: returns a Vector2; set by the match
var water_check := Callable()     ## online: (Vector2) -> bool, true over deadly water; set by the match
var ground_check := Callable()    ## (Vector2) -> bool, true where there is no standing ground (water or past a wall); dashes stop short of it. Falls back to water_check
var dealt := 0                  ## damage this player has landed in the match (the owner's peer counts it; the results screen shows it)
var last_hit_peer := 0            ## peer of the last player to hurt this one (credited if they then fall in the water)
var last_hit_msec := 0
var rng := RandomNumberGenerator.new()   ## reseeded from every cast so all peers roll the same AoE layout
var net_pos := Vector2.ZERO   ## replicated; puppets ease toward it
@export var max_hp := 100
@export var speed := 260.0
@export var spells: Array[Spell] = []
const RangerHunFx := preload("res://spells/ranger_hunfx.gd")
const ShadeHunFx := preload("res://spells/shade_hunfx.gd")
var hero: Hero              ## set before add_child; defaults to the Wizard
var prog: Progression       ## XP, level, skill ranks; created by init_loadout()
var equipment := {}         ## Item.SLOTS entry -> Item
var damage_mult := 1.0      ## level * gear; already baked into spells[i].damage by recalc_stats()
var cooldown_mult := 1.0
var _base_spells: Array = []  ## [damage, cooldown] per slot before any bonus
var weapons: Array = [null, null]   ## Friendslop: the FsWeapon held per slot (replaces the basic / skill while it lasts); kept on every peer
var build := {}             ## Draft Rounds: Draft item id -> level (see apply_build); kept on every peer
var respawn_hp := 1.0        ## Friendslop: health share on the next respawn (half while the ring closes)
var no_respawn := false     ## Draft Rounds: dead until the next round
var draft_shell_hp := 0
var draft_hold_left := 0.0
var draft_hold_move := ""
var _draft_silence_left := 0.0
var _draft_tether := DraftMove.TetherPower.new()
const EVO := preload("res://scripts/camp_evolution.gd")
var camp_swings := 0
var bonk_swings := 0
var camp_stomps := 0

func evolved(id: String) -> bool:
	if not camp_match:
		return false
	var index := camp_kit.find(id)
	return index >= 0 and camp_levels[index] == 3

var camp_match := false
# HUD order: basic, secondary, passive, ultimate. Ranks survive swaps and deaths.
var camp_kit := ["bonk", "hook", "", ""]
var camp_levels := [1, 1, 0, 0]

func camp_bonus(slot: int) -> int:
	# Two steps per level: each upgrade is a change you can feel, not a rounding error.
	return 2 * maxi(0, camp_levels[slot] - 1) if camp_match else 0

func camp_power() -> int:
	return camp_levels[0] + camp_levels[1] + camp_levels[2] + camp_levels[3]

func camp_burn_interval() -> float:
	return BURN_TICK * (1.0 - 0.07 * camp_bonus(2)) if hero and hero.kindling else BURN_TICK

var choosing_loot := false
var saved_weapon: FsWeapon
var pvp_off := false        ## Draft Rounds creep round: players cannot hurt, target or be hit by each other's attacks
var ui_open := false        ## local human only: a panel over the game (the creep-round shop) holds the controls
var peaceful := false       ## Extraction's day camp: no attacks or skills (walking and dashing only)
var buffs := {}             ## PvP pickup kind -> expiry in seconds (Time.get_ticks_msec); kept on every peer so hits can read the attacker's
var shield_hp := 0          ## Shield drop: damage it still absorbs (owner's state; synced so every screen draws the ring)
var channeling := 0.0       ## 0 = not taking a drop, else the channel 0..1. Synced: every screen sees the ring fill
var _channel_pk: PvpPickup = null   ## owner only: the drop being channelled
var _move_in := Vector2.ZERO        ## owner only: this frame's move input (a channel needs it to be zero)
var _tag: Node2D            ## the name tag (hidden in Fog for everyone but yourself)

var hp := 0
var down := false
var aim_dir := Vector2.RIGHT
var aim_pos := Vector2.ZERO
var cooldowns: Array[float] = [0.0, 0.0, 0.0]
var cooldown_max: Array[float] = [1.0, 1.0, 1.0]  ## last applied cooldown, for HUD
var ult_charge := 0.0       ## owner only: damage banked toward the ult (full at hero.ult_cost); kept through death
var _ult_lock := 0.0        ## seconds after an ult during which nothing charges it (the ult cannot pay for itself)
var dash_charges := MAX_DASH
var dash_recharge := 0.0
var knock := Vector2.ZERO
var _p := "p1_"
var _dash_time := 0.0
var _leap_settle_time := 0.0
var _dash_vec := Vector2.RIGHT
var _dash_speed := DASH_SPEED
var _ghost := false        ## mid-dash: rocks do not block, only the hard walls
var _slow_mult := 1.0      ## movement slow from a field / aiming; lasts while _slow_left > 0
var _slow_left := 0.0
var _slows: Array = []     ## active slows as [mult, seconds left]; the strongest one applies, each for its own time
var _phase_left := 0.0     ## Shadow Step: untargetable and see-through
var _cast_time := 0.0
var _judgement_art: Judgement.Slam
var _knight_sweep: HeroBasic.Sweep
var _judgement_height := 0.0
var _cast_facing := Vector2.ZERO
var _queued := -1          ## buffered slot index, -1 = none
var _queued_time := 0.0
var _puppet := false       ## online and owned by another peer: no input, position comes from net_pos
var _mouse_aim := true     ## P1 only: aim with the mouse until a gamepad is touched, then with the right stick
var pointer_on_ui := false ## the mouse is over a clickable panel (the gym's): its clicks are not attacks
var _swing := false        ## alternates basic-attack animations (cast / cast2) when the hero has both
var _iframes := 0.0
var mods := Modifiers.new()   ## every timed status on this hero: see Modifiers for the stacking rules
## The old per-status timers are views of `mods`, so bots, spells and tests keep reading and writing them by name.
var _stun_left: float:
	get: return mods.left("stun")
	set(v): mods.set_left("stun", v)
var _frozen_left: float:
	get: return mods.left("frozen")
	set(v): mods.set_left("frozen", v)
var _chrono_left: float:
	get: return mods.left("chrono")
	set(v): mods.set_left("chrono", v)
var _stun_immune: float:
	get: return mods.left("hold_immune")
	set(v): mods.set_left("hold_immune", v)
var _hex_left: float:
	get: return mods.left("hex")
	set(v): mods.set_left("hex", v)
var _angel_left: float:
	get: return mods.left("angel")
	set(v): mods.set_left("angel", v)
var _parry_left: float:
	get: return mods.left("parry")
	set(v): mods.set_left("parry", v)
var _spin_left: float:
	get: return mods.left("spin")
	set(v): mods.set_left("spin", v)
var _empowered_left: float:
	get: return mods.left("empowered")
	set(v): mods.set_left("empowered", v)
var _rooted_left: float:
	get: return mods.left("rooted")
	set(v): mods.set_left("rooted", v)
var _veiled_left: float:
	get: return mods.left("veiled")
	set(v): mods.set_left("veiled", v)
var _smoked_left: float:
	get: return mods.left("smoked")
	set(v): mods.set_left("smoked", v)
var _revealed_left: float:
	get: return mods.left("revealed")
	set(v): mods.set_left("revealed", v)
var _weak_left: float:
	get: return mods.left("weak")
	set(v): mods.set_left("weak", v)
var _brace_left: float:
	get: return mods.left("brace")
	set(v): mods.set_left("brace", v)
var _fiend_left: float:
	get: return mods.left("fiend")
	set(v): mods.set_left("fiend", v)
var _overclock_left: float:
	get: return mods.left("overclock")
	set(v): mods.set_left("overclock", v)
var _vanish_left: float:
	get: return mods.left("vanish")
	set(v): mods.set_left("vanish", v)
var _lives_guard: float:
	get: return mods.left("lives_guard")
	set(v): mods.set_left("lives_guard", v)
var _ff_left: float:
	get: return mods.left("focus")
	set(v): mods.set_left("focus", v)
var burn: int:   ## Burn stacks. The owner ticks them; replicated, so every screen shows the flames
	get: return mods.stacks("burn")
	set(v): mods.set_stacks("burn", v)
var stagger: int:   ## Stagger stacks (see STAGGER_MAX). The owner adds them on hits; replicated like burn
	get: return mods.stacks("stagger")
	set(v): _set_stagger(v)
var _launched := false   ## owner only: flying from a Launch; the shore does not stop it
var _shown_left := 0.0   ## every peer: an attack or a hit keeps a hero in reeds visible this long (Terrain.REVEAL)
var _terrain_tick := 0.0 ## owner only: the next spring heal / fire burn is due when this runs out
var _geysers := {}       ## owner only: geyser index -> eruptions already seen (Terrain.eruptions)
var _launch_fx := 0.0    ## every peer: seconds of launch streaks left (see _net_launch)
var _launch_dir := Vector2.RIGHT
var _recoil := Vector2.ZERO   ## sprite kicked back along the last hit (see hit_fx); decays in _apply_look
var _body_hold := 0.0         ## a one-shot body move (flinch, roll) owns the sprite this much longer (see _animate)
const ROLL_SPEED := 900.0     ## moving faster than legs can (a dash, a launch): the hero rolls / tumbles
var _freeze := 0.0        ## sprite hit-stop left (see hit_fx)
var _frozen_aim := Vector2.RIGHT   ## the facing a freeze locked
var _charge_slot := -1     ## owner only: the slot being drawn (hold-and-release, Power Shot), -1 = none
var _charge := 0.0         ## owner only: charge built so far (seconds, sped up by Steady Aim)
var _charge_held := 0.0    ## owner only: real seconds held (caps at the spell's max_hold)
var _charge_drawn := false ## the aim line was drawn last frame (one more redraw clears it)
var charge_show := 0.0     ## 0 = not drawing, else the draw 0..1. Synced, so every screen shows the aim line growing
const DRAW_SLOW := 0.5     ## move speed while drawing

# --- kit statuses (Kindling burn, Paladin, Shade, Scout). The timed ones are set by a cast, which runs on every peer.
const BURN_MAX := 12        ## Kindling: Burn stacks cap
const BURN_TICK := 1.0      ## seconds between burn ticks; each tick deals `burn` damage (1 per stack per second)
const BURN_DECAY := 1.2     ## one stack falls off every this many seconds
const ANGEL_STEAL := 0.5    ## Guardian Angel: share of your damage dealt that heals you while it lasts
const RIPOSTE_RANGE := 320.0   ## Riposte: an attacker within this reach is countered (the Shade blinks to it)
const RIPOSTE_CRIT := 2.5   ## Riposte counter: the basic's damage times this
var _burn_by: Node = null   ## who lit them: credited for the burn damage (and kills)
var _burn_tick := 0.0
var _burn_decay := 0.0
var _burning := false       ## inside a burn tick: a burn tick never adds stacks
var _burn_shown := 0
const STALK_DELAY := 1.5    ## Stalk (Rogue passive): seconds without attacking or being hit before he fades
const STALK_SEEN := 260.0   ## a faded Rogue is seen (as a shimmer) by a foe this close, and only then can be locked onto
const STALK_FADE := 80.0    ## px over which he shades in past STALK_SEEN
const AMBUSH_TIME := 0.35   ## a stab started out of the fade counts as a backstab for this long (covers the windup)
var _stalk_cd := 0.0        ## seconds until the fade; reset on every peer by a cast (_net_cast) and a hit (_net_hp)
var _ambush_left := 0.0

# --- heroes 9-13 (Tidecaller, Rampager, Demonbound, Chaos Lord, Pactknight) and the Knight's Rebound Shield.
# Every timed one is set by a cast or a hit that runs on every peer, so every screen agrees on it.
const HEX_SPEED := 0.8      ## Cluckcurse: a cursed chicken walks slower (the drop's chicken runs faster)
const WEAK_MULT := 0.7      ## Keel Slam: damage dealt by a weakened player
const BRACE_MULT := 0.7     ## Ebb & Flow: damage taken while the tide plays
const STRIDE_STEP := 90.0   ## Rumble Stride: px of movement per stomp
const STRIDE_RADIUS := 110.0
const STRIDE_DMG := 3
const WAVE_CD := 7.0        ## Breaker Wave: seconds between waves
const DARKVISION := 200.0   ## Darkvision: hidden foes this close are seen (by you only)
const TOLL_SHIELD := 15     ## Fiend's Toll: shield on a kill
const TOLL_TIME := 5.0
var shield_out := false     ## Rebound Shield in flight: Bulwark is off until it comes back
var _wave_cd := 0.0
var _stride := 0.0
var _stride_last := Vector2.INF
var _fel: FelTrail            ## Hellwalker (Demonbound): his burning trail, made on first move
var _fel_last := Vector2.INF
var _fel_acc := 0.0
var _chrono_paused := false
const LIVES_CD := 67.0      ## 67 Lives (Six Seven): a lethal hit leaves him at LIVES_HP instead, once per this many seconds
const LIVES_HP := 67
const LIVES_GUARD := 1.0    ## and nothing hurts him for this long after
var _lives_cd := 0.0
var _ff_target: Node2D      ## and at whom
const SMOKE_MISS := 0.5     ## chance a smoked attacker's hit misses
const STEADY_RATE := 2.0   ## Steady Aim (Ranger passive): charge rate while standing still
var _hover: Node2D         ## local human only: the foe the basic attack would lock onto right now (drawn as a ring)
var _chase: Node2D         ## local human only: the foe a held basic attack is walking toward (see _tick_chase)
var hit_sound_msec := 0    ## when this player's last hit sound played on this peer
var _punch := 0.0         ## 1 -> 0 squash on being hit (see _apply_look)
var _sink := 0.0          ## seconds spent over water
var crowned := false: set = _set_crowned   ## wears the match crown (set by the match); drawn as a crown and a beam
var crown_speed := 1.0     ## Crown mode: the king's move speed multiplier, and below 1 he cannot dash (the king cannot run)
var has_bomb := false      ## carrying the hot potato; every peer ticks bomb_left, the host decides when it blows
var bomb_left := 0.0
var _bomb_grace := 0.0
var _bomb_tick := 0.0
var _cluck_at := 0
var _emote_cd := 0.0
var _emote_text := ""
var _emote_until := 0
var _shape: CircleShape2D
var _sprite: AnimatedSprite2D
var _dirs: Array[SpriteFrames] = []   ## one per facing, see SheetFrames.face
const SPRITE_SCALE := 1.5   ## the isometric sheets are 128 px frames with a ~60 px body
const TURN_SPEED := 4.0 * PI   ## rad/s the sprite turns at: a half turn takes 0.25 s and shows every facing on the way
const CAST_TURN_SPEED := 12.0 * PI   ## faster while casting, so the swing points where the hit goes
var _face_angle := PI / 2.0   ## the facing on screen, trailing aim_dir; starts south like the first frames

## True when this peer simulates this player: it is ours, or a bot we run.
func owns() -> bool:
	return ai != null or is_multiplayer_authority()

## Launch speed for a hit of `amount` damage. Same at any HP: what decides a ring-out is Stagger, which everyone can see.
static func knock_for(amount: int) -> float:
	return minf(KNOCK_BASE + maxi(amount - KNOCK_LIGHT_DMG, 0) * KNOCK_PER_DMG, KNOCK_MAX)

## True when `n` is a human player simulated on this peer (not a bot, not a puppet).
static func is_local(n: Node) -> bool:
	var p := n as Player
	return p != null and p.ai == null and p.owns()

## Impact feedback on `victim` for a hit of `amount`: a spark and a sprite hit-stop (victim and `attacker` hold their frame
## and shudder; purely visual, the simulation and Engine.time_scale never pause, so peers stay in step) for everyone;
## camera shake only when `shaken` (the local human is the victim: shake means "you were hit", and landing a hit
## confirms with the freeze, spark, number and sound instead, so the shake never spoils your aim). `felt` (the local
## human dealt or took it) adds a beat to the freeze. Also used by the gym dummy.
static func hit_fx(victim: Node2D, amount: int, felt: bool, killed := false, shaken := false, attacker: Node = null, show_impact := true, dir := Vector2.ZERO, sparks := true) -> void:
	if not victim.is_inside_tree():
		return
	var heavy := amount > KNOCK_LIGHT_DMG
	if dir == Vector2.ZERO and attacker is Node2D and attacker != victim:
		dir = (victim.global_position - attacker.global_position).normalized()
	var tint := Color(1.0, 0.85, 0.5)
	if attacker is Player and attacker.hero:
		tint = attacker.hero.basic_color.lightened(0.35)
	if show_impact:
		var fx := SheetFrames.FX + ("AoE/FireAoE/" if heavy else "AoE/SwordAoE/")
		var spark := SheetFrames.play_once(victim.get_parent(), victim.global_position + Vector2(0, -8), fx, 0, 40.0, 0.25 if heavy else 0.4)
		spark.z_index = 20
		spark.modulate = tint
	if sparks:
		ImpactFx.sparks(victim.get_parent(), victim.global_position + Vector2(0, -14), dir, tint, heavy or killed)   # debris flies on, away from the hitter
	if show_impact:
		ImpactFx.streak(victim.get_parent(), victim.global_position + Vector2(0, -14), dir)
	ImpactFx.flash_white(victim.get("_sprite") as CanvasItem)   # a solid white silhouette for ~6 frames, like Wizard of Legend
	if killed:
		ImpactFx.ring(victim.get_parent(), victim.global_position + Vector2(0, 14), Color(1, 1, 1, 0.8), 80.0)
	if victim is Player:
		victim._recoil = dir * (14.0 if heavy or killed else 7.0)
	var cam := victim.get_tree().get_first_node_in_group("camera") as GameCamera
	if cam and shaken:
		cam.shake(0.85 if killed else (0.6 if heavy else 0.3))
		cam.kick(dir, 16.0 if heavy or killed else 8.0)
		cam.hurt_flash(0.9 if killed else (0.55 if heavy else 0.3))
	elif cam and felt and (heavy or killed):
		cam.kick(dir, 5.0)   # your heavy hit landing: a small push the way it went, never a shake
	var stop: float = HIT_STOP[2 if killed else (1 if heavy else 0)] + (0.02 if felt else 0.0)
	if victim is Player:
		victim.hit_freeze(stop)
	if attacker is Player and attacker != victim and (heavy or killed):
		attacker.hit_freeze(stop * 0.7)   # light hits never stop the hitter: the combo keeps its beat (docs/game_feel_pace.md)
	hit_sound(victim, amount)

## The impact sound of a hit that landed: heavier hits are louder and lower. Played here and nowhere else, so a hit the
## victim's dash dodged is silent. `victim.hit_sound_msec` stops the observer path in _net_hp from doubling it.
static func hit_sound(victim: Node2D, amount: int) -> void:
	if victim is Player:
		victim.hit_sound_msec = Time.get_ticks_msec()
	var weight := clampf(amount / 45.0, 0.0, 1.0)
	var heavy := amount > KNOCK_LIGHT_DMG
	Sfx.play_layered("hit_big" if heavy else "hit", "chop" if heavy else "", victim.global_position, lerpf(-4.0, 3.0, weight), lerpf(1.1, 0.8, weight), -6.0, lerpf(1.1, 0.85, weight))   # a heavy hit has a body thud under the punch

## Closest living player, or null.
static func nearest_alive(tree: SceneTree, pos: Vector2) -> Player:
	var best: Player = null
	for n in tree.get_nodes_in_group("players"):
		var p := n as Player
		if p and not p.down and (best == null or p.global_position.distance_squared_to(pos) < best.global_position.distance_squared_to(pos)):
			best = p
	return best

func _ready() -> void:
	add_to_group("players")
	PlaySettings.load_once()   # the saved playtest toggles (aim mode, melee step-in) apply from the first frame
	collision_layer = 2
	collision_mask = SOLID_MASK | WALL_MASK | LOW_MASK
	_p = "p1_" if online else "p%d_" % (player_index + 1)
	if peer_id == 0:
		peer_id = get_multiplayer_authority()
	_puppet = online and not owns()
	if hero == null:
		hero = Hero.by_id("wizard")
	init_loadout()
	RuleSet.current.changed.connect(recalc_stats)   # slot-machine rules change max HP / speed / cooldowns
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 14.0
	_shape = circle
	shape.shape = circle
	shape.position = Vector2(0, 14)
	add_child(shape)
	_sprite = AnimatedSprite2D.new()
	if hero.id == "chaoslord":
		var phase_material := ShaderMaterial.new()
		phase_material.shader = preload("res://scenes/player/chaos_phase.gdshader")
		_sprite.material = phase_material
	elif hero.id == "knight":
		var jump_material := ShaderMaterial.new()
		jump_material.shader = preload("res://scenes/player/knight_air.gdshader")
		_sprite.material = jump_material
	_dirs = hero.dir_frames(TEAM_SPRITES[team] if team >= 0 else COLORS[player_index % COLORS.size()])
	_sprite.sprite_frames = _dirs[1]
	_sprite.offset = Vector2(0, -16)  # feet sit 41 px below the 128 px frame centre; at SPRITE_SCALE that lands them on the collider
	add_child(_sprite)
	_sprite.play("idle")
	add_child(OverheadHpBar.new())
	if online:
		_setup_online()
	hp_changed.emit(hp, max_hp)

func _setup_online() -> void:
	net_pos = position
	var cfg := SceneReplicationConfig.new()
	for prop in [":net_pos", ":aim_dir", ":aim_pos", ":charge_show", ":burn", ":stagger", ":channeling", ":shield_hp"]:
		cfg.add_property(NodePath(prop))
		cfg.property_set_replication_mode(NodePath(prop), SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	sync.replication_config = cfg
	sync.replication_interval = 0.033
	sync.set_multiplayer_authority(get_multiplayer_authority())   # children added after set_multiplayer_authority do not inherit it
	add_child(sync)
	_tag = world_text(display_name, 14, 4)
	_tag.position = Vector2(0, -64)
	_tag.modulate = TEAM_COLORS[team] if team >= 0 else NAME_COLORS[player_index % NAME_COLORS.size()]
	_tag.z_index = 50
	add_child(_tag)

## Builds the kit, progression and stats from the hero. Called by _ready (callable without a tree, for tests).
func init_loadout() -> void:
	if hero == null:
		hero = Hero.by_id("wizard")
	if hero == Hero.bonker():
		hero = hero.duplicate()   # Friendslop: passive / ult drops write onto this player's own copy (see FsLoot)
	prog = Progression.new()
	prog.changed.connect(recalc_stats)
	prog.leveled_up.connect(_on_level_up)
	prog.rewarded.connect(_on_reward)
	if spells.is_empty():
		spells = hero.make_kit()
	_base_spells.clear()
	for s in spells:
		_base_spells.append([s.damage, s.cooldown])
	max_hp = 0
	recalc_stats()
	hp = max_hp

## Stats = hero base + level/power + gear; spell damage and cooldown also scale with skill rank.
func recalc_stats() -> void:
	var old_max := max_hp
	var rules := RuleSet.current
	max_hp = int((hero.max_hp + prog.hp_bonus() + int(_gear("max_hp"))) * rules.hp)
	speed = hero.speed * (1.0 + prog.speed_bonus() + _gear("speed")) * rules.speed
	damage_mult = (1.0 + prog.damage_bonus()) * (1.0 + _gear("damage")) * hero.damage_dealt   # damage_dealt: Glass Cannon
	cooldown_mult = maxf(1.0 - _gear("cooldown"), 0.5) / rules.attack_rate
	for i in mini(spells.size(), _base_spells.size()):
		var ranked := i < Progression.SLOTS   # the ult has no skill ranks
		spells[i].damage = roundi(_base_spells[i][0] * damage_mult * (prog.skill_damage_mult(i) if ranked else 1.0))
		spells[i].cooldown = _base_spells[i][1] * cooldown_mult * (prog.skill_cooldown_mult(i) if ranked else 1.0)
	if not down:
		hp = clampi(hp + maxi(max_hp - old_max, 0), 0, max_hp)  # gaining max HP heals the gain
	hp_changed.emit(hp, max_hp)
	stats_changed.emit()

func _gear(key: String) -> float:
	var total: float = Draft.mods(build).get(key, 0.0)
	for it: Item in equipment.values():
		total += it.mods.get(key, 0.0)
	return total

## Draft Rounds: rebuilds the fighter from a build (Draft item id -> level). Runs on every peer at each round start,
## before the respawn that refills health.
func apply_build(new_build: Dictionary) -> void:
	build = new_build
	hero = Draft.hero_for(build)
	spells = Draft.kit_for(hero, build)
	_base_spells.clear()
	for s in spells:
		_base_spells.append([s.damage, s.cooldown])
	ult_from_drop = false
	ult_charge = minf(ult_charge, hero.ult_cost) if spells.size() > ULT_SLOT else 0.0
	_sync_basic_passive()
	recalc_stats()
	clear_weapons()
	var id := Draft.owned_of_kind(build, "w")
	if id != "":
		var base: Array = Draft.WEAPONS[Draft.key(id)]
		var level: int = build[id] - 1
		weapons[0] = FsWeapon.make_permanent(Draft.key(id), roundi(base[0] * Draft.LEVEL_DAMAGE[level] * damage_mult),
			base[1] * Draft.LEVEL_COOLDOWN[level])
	cooldowns.fill(0.0)
	dash_charges = MAX_DASH
	dash_recharge = 0.0
	_wave_cd = 0.0

## Equips item if its slot is empty or it is a rarer item than the current one. Returns whether it was taken.
func try_equip(item: Item) -> bool:
	var cur: Item = equipment.get(item.slot)
	if cur != null and cur.rarity >= item.rarity:
		return false
	equipment[item.slot] = item
	recalc_stats()
	note(item.display_name, item.color())
	return true

func _on_level_up(lv: int) -> void:
	if not down:
		hp = max_hp
		hp_changed.emit(hp, max_hp)
	note("LEVEL %d" % lv, Color(1.0, 0.85, 0.3))

func _on_reward(kind: String) -> void:
	if kind == "power":
		heal(int(max_hp * 0.4))
		note("POWER UP", Color(1.0, 0.5, 0.3))

const BUFF_TIME := 10.0
const BUFF_TIMES := {"speed": 8.0, "shield": 8.0, "warcry": 8.0}   ## per kind; the rest last BUFF_TIME
const SPEED_BUFF := 1.5
const TIMED_BUFFS := ["damage", "speed", "shield", "warcry", "giant", "chicken"]   ## what the HUD lists

func buffed(kind: String) -> bool:
	return buff_left(kind) > 0.0

func buff_left(kind: String) -> float:
	return maxf(buffs.get(kind, 0.0) - Time.get_ticks_msec() / 1000.0, 0.0)

## A PvP pickup was taken by this player. Runs on every peer; only the owner touches its own HP, ult and cooldowns.
func apply_pickup(kind: String) -> void:
	note(PvpPickup.LABELS[kind], PvpPickup.COLORS[kind])
	_pickup_fx(kind)
	match kind:
		"heal":
			if owns():
				var share: float = PvpPickup.HEAL_FRACTION_FS if GameMode.is_friendslop(Net.mode) else PvpPickup.HEAL_FRACTION
				heal(int(max_hp * share))
				_net_hp.rpc(hp)
		"bomb":
			give_bomb(BOMB_FUSE)
		"ult":   # half an ult, straight in (past the ult lock: a drop is not the ult paying for itself)
			if owns() and spells.size() > ULT_SLOT and not ult_from_drop:
				var was := ult_ready()
				ult_charge = minf(ult_charge + hero.ult_cost * PvpPickup.ULT_SPARK, hero.ult_cost)
				if was:
					note("ULT FULL", Color(0.8, 0.8, 0.8), 16)
				elif ult_ready() and is_local(self):
					_ult_ready_fx()
		"reset":   # every cooldown and both dashes, now
			if owns():
				for i in cooldowns.size():
					cooldowns[i] = 0.0
				dash_charges = MAX_DASH
				dash_recharge = 0.0
		"shield":
			shield_hp = PvpPickup.SHIELD_HP
			buffs[kind] = Time.get_ticks_msec() / 1000.0 + BUFF_TIMES[kind]
		_:
			if PvpPickup.is_weapon(kind):
				equip_weapon(kind)
			elif FsLoot.is_passive(kind):
				equip_passive(kind.substr(4))
			elif FsLoot.is_ult(kind):
				equip_ult(kind.substr(4))
			else:   # damage / speed / warcry / giant / chicken: timed forms, read from the buffs on every peer
				buffs[kind] = Time.get_ticks_msec() / 1000.0 + BUFF_TIMES.get(kind, BUFF_TIME)

# --- taking a drop: the channel (docs §6.3). Stand still on it, no swing, no dash; a hit, a step or a dash drops it.

## The drop this player is channelling, or null.
func channel_target() -> PvpPickup:
	return _channel_pk if is_instance_valid(_channel_pk) else null

## True when a channel could run right now: standing still, not swinging, drawing, dashing, stunned, frozen or flying.
func can_channel() -> bool:
	if down or _puppet or _dash_time > 0.0 or _stun_left > 0.0 or _frozen_left > 0.0 or _cast_time > 0.0 or _charge_slot >= 0 or _spin_left > 0.0:
		return false
	if _move_in.length() > 0.1 or knock.length() > 60.0:
		return false
	for i in SLOTS.size():
		if _held(i):
			return false
	return true

## Called by the drop every frame this player stands on it (owner only).
func start_channel(pk: PvpPickup) -> void:
	_channel_pk = pk
	channeling = 0.001
	Sfx.play("swing", global_position, -8.0, 1.3)

func stop_channel() -> void:
	_channel_pk = null
	channeling = 0.0

## A hit landed: the channel breaks (the taker's own peer).
func break_channel() -> void:
	if channel_target() != null:
		note("INTERRUPTED", Color(1.0, 0.45, 0.4), 16)
	stop_channel()

func _tick_channel(delta: float) -> void:
	var pk := channel_target()
	if pk == null:
		if channeling > 0.0:
			channeling = 0.0
		return
	if not can_channel() or global_position.distance_to(pk.global_position) > PvpPickup.RADIUS + 6.0:
		stop_channel()
		return
	channeling = minf(channeling + delta / maxf(pk.channel_time, 0.05), 1.0)
	if channeling >= 1.0:
		pk.finish_channel(self)
		stop_channel()

# --- Friendslop weapons

## Takes a weapon into its slot (swapping out whatever was there). Runs on every peer.
func equip_weapon(weapon_id: String) -> void:
	var w := FsWeapon.make(weapon_id)
	w.until = Time.get_ticks_msec() / 1000.0 + w.time
	weapons[w.slot] = w
	cooldowns[w.slot] = minf(cooldowns[w.slot], 0.2)   # usable right away
	note("%s: %s x%d" % [Player.SLOTS_NAME[w.slot], w.display_name, w.uses], PvpPickup.tier_color(weapon_id), 20)

## True while the slot's weapon has uses and time left.
func weapon_active(slot: int) -> bool:
	if slot >= weapons.size():
		return false   # the ult slot never holds a weapon
	var w: FsWeapon = weapons[slot]
	return w != null and w.uses > 0 and w.seconds_left() > 0.0

## What a press of this slot casts right now: the weapon, else the hero's own spell.
func spell_in(slot: int) -> Spell:
	return weapons[slot] if weapon_active(slot) else (spells[slot] if slot < spells.size() else null)

func clear_weapons() -> void:
	weapons = [null, null]

func _tick_weapons() -> void:
	for i in weapons.size():
		var w: FsWeapon = weapons[i]
		# other peers allow a little slack: a cast the owner made just before its own expiry must still find the weapon
		if w != null and (w.uses <= 0 or w.seconds_left() <= (0.0 if owns() else -0.6)):
			weapons[i] = null
			note("%s gone" % w.display_name, Color(0.8, 0.8, 0.8))

# --- Friendslop kit drops (FsLoot): fill the Bonker's empty passive and ult. Run on every peer (from apply_pickup /
# _die), so every peer's Hero copy and kit agree.

var ult_from_drop := false   ## the F slot is a drop slot: ready on pickup, one use, never charges, emptied on death

## A passive drop: the hero passive's fields go onto this player's own Hero copy, swapping out the old one. Kept until death.
func equip_passive(pid: String) -> void:
	if not FsLoot.PASSIVES.has(pid):
		return
	clear_passive()
	var d: Dictionary = FsLoot.PASSIVES[pid]
	for f: String in d.props:
		hero.set(f, d.props[f])
	hero.passive_name = d.name
	hero.passive_text = d.text
	_wave_cd = 0.0   # Tide Breaker: the first wave is ready now
	if camp_match:
		scale_passive(pid)
	_stalk_cd = STALK_DELAY - 0.15 * camp_bonus(2)   # Stalk: fade after the usual quiet time, not instantly
	_sync_basic_passive()
	recalc_stats()   # Glass Cannon changes damage_mult
	note("PASSIVE: %s" % d.name, PvpPickup.PASSIVE_COLOR, 20)

func scale_passive(pid: String) -> void:
	var rank := camp_bonus(2)
	match pid:
		"static":
			hero.static_field = 0.015 + 0.003 * rank
			hero.passive_text = "Hits add %.1f%% of current HP." % (hero.static_field * 100)
		"vampire":
			hero.lifesteal = 0.15 + 0.025 * rank
			hero.passive_text = "Heal for %.1f%% of damage dealt." % (hero.lifesteal * 100)
		"glass":
			hero.damage_dealt = 1.2 + 0.035 * rank
			hero.taken_mult = 1.2
			hero.passive_text = "Deal %.1f%% more damage. Take 20%% more." % (20 + 3.5 * rank)
		"bulwark":
			hero.front_mult = 0.75 - 0.04 * rank
			hero.passive_text = "Block %d%% of frontal damage." % (25 + 4 * rank)
		"stalk":
			hero.passive_text = "Fade after %.2f s. Open with a weapon for 30%% bonus damage." % (STALK_DELAY - rank * 0.15)
		"tide":
			hero.passive_text = "Your attack sends a wave every %.2f s." % (WAVE_CD - 0.75 * rank)
		"trampler":
			hero.passive_text = "Stomp for 3 damage every %d px." % (STRIDE_STEP - 8 * rank)
		"devils_eye":
			hero.passive_text = "Reveal nearby foes. Kills grant %d shield." % (TOLL_SHIELD + 4 * rank)
		"hellwalker":
			hero.passive_text = "Leave fire every %.0f px. Twice as dense during dash." % (FelTrail.STEP * (1.0 - 0.1 * rank))
		"kindling":
			hero.passive_text = "Hits add burn. Each stack deals 1 every %.2f s." % camp_burn_interval()

## Back to the Bonker's empty passive (death, or a new passive coming in). Never touches a picked hero's own passive.
func clear_passive() -> void:
	if hero == null or hero.id != "bonker" or hero.passive_name == "":
		return
	var base := Hero.bonker()
	for f: String in FsLoot.passive_fields():
		hero.set(f, base.get(f))
	hero.passive_name = ""
	hero.passive_text = ""
	_sync_basic_passive()
	recalc_stats()

## The Bonk was built with the hero's back_mult baked in (Hero.make_basic): a passive that changes it (Stalk) copies it over.
func _sync_basic_passive() -> void:
	if not spells.is_empty() and spells[0] is HeroBasic:
		spells[0].back_mult = hero.back_mult

## An ult drop: the hero ult goes into the F slot, ready right away, one use (swaps out an unused one).
func equip_ult(uid: String) -> void:
	if not FsLoot.ULTS.has(uid):
		return
	var skill: String = FsLoot.ULTS[uid]
	var s := Hero.make_skill(skill)
	if spells.size() > ULT_SLOT:
		spells[ULT_SLOT] = s
	else:
		spells.append(s)
	_base_spells.resize(mini(_base_spells.size(), ULT_SLOT))
	_base_spells.append([s.damage, s.cooldown])
	hero.ult_skill = skill
	hero.ult_text = FsLoot.ult_text(skill)
	ult_from_drop = true
	_ult_lock = 0.0
	ult_charge = hero.ult_cost
	cooldowns[ULT_SLOT] = 0.0
	recalc_stats()
	note("ULT: %s  [F]" % s.display_name, PvpPickup.ULT_COLOR, 22)

## A drop ult that is spent or lost: the slot shows empty until the next ult drop.
func ult_slot_empty() -> bool:
	return ult_from_drop and not ult_ready()

func clear_drop_ult() -> void:
	if ult_from_drop:
		ult_charge = 0.0

func _speed_mult() -> float:
	var m := (SPEED_BUFF if buffed("speed") else 1.0) * (_slow_mult if _slow_left > 0.0 else 1.0)
	if evolved("pas_glass") and hp * 2 <= max_hp:
		m *= 1.18
	if crowned:
		m *= crown_speed
	if buffed("giant"):
		m *= 0.8
	if buffed("chicken"):
		m *= 1.8
	if _hex_left > 0.0:
		m *= HEX_SPEED
	return m

## Damage after the victim's own form: giant takes 40% less, chicken 50% more.
func form_damage(amount: int) -> int:
	if buffed("giant"):
		return roundi(amount * 0.6)
	if buffed("chicken"):
		return roundi(amount * 1.5)
	return amount

## Launch multiplier from the attacker's form (giant hits harder) and the victim's (giant is heavy).
func form_knock(attacker: Node) -> float:
	var m := 1.0
	if attacker is Player and attacker.buffed("giant"):
		m *= 1.6
	if attacker is Player and attacker.buffed("warcry"):   # Warcry drop: every hit shoves twice as hard
		m *= PvpPickup.WARCRY_KNOCK
	if buffed("giant"):
		m *= 0.5
	return m

# --- hot potato

func give_bomb(fuse: float) -> void:
	has_bomb = true
	bomb_left = fuse
	_bomb_grace = BOMB_GRACE
	_bomb_tick = 0.0
	queue_redraw()

func clear_bomb() -> void:
	has_bomb = false
	bomb_left = 0.0
	_bomb_grace = BOMB_GRACE   # the player who just passed it can't take it straight back
	queue_redraw()

func _tick_bomb(delta: float) -> void:
	_bomb_grace = maxf(_bomb_grace - delta, 0.0)
	if not has_bomb or down:
		return
	bomb_left -= delta
	_bomb_tick -= delta
	if _bomb_tick <= 0.0:
		Sfx.play("bomb_tick", global_position)
		_bomb_tick = clampf(bomb_left * 0.12, 0.12, 0.8)   # ticks faster as the fuse burns down
	queue_redraw()
	if _puppet or _bomb_grace > 0.0:
		return
	for n in get_tree().get_nodes_in_group("players"):
		var o := n as Player
		if o and o != self and not o.down and not o.has_bomb and o.global_position.distance_to(global_position) < BOMB_PASS_DIST:
			_bomb_grace = BOMB_GRACE   # one request per touch; the host answers with the real pass
			bomb_touch.emit(o)
			return

func _set_crowned(v: bool) -> void:
	crowned = v
	queue_redraw()

## True when the hero has an ult and it is fully charged.
func ult_ready() -> bool:
	return spells.size() > ULT_SLOT and ult_charge >= hero.ult_cost

## 0..1 for the HUD.
func ult_fraction() -> float:
	return clampf(ult_charge / maxf(hero.ult_cost, 1.0), 0.0, 1.0) if spells.size() > ULT_SLOT else 0.0

## Banks `amount` of damage toward the ult. Owner only (the charge is the owner's state; the cast travels by RPC).
func charge_ult(amount: float) -> void:
	if spells.size() <= ULT_SLOT or ult_from_drop or _ult_lock > 0.0 or down or amount <= 0.0:
		return
	var was := ult_ready()
	ult_charge = minf(ult_charge + amount, hero.ult_cost)
	if not was and ult_ready() and is_inside_tree() and is_local(self):
		_ult_ready_fx()

## Your ult just filled (your screen only, like the charge itself): the pack's level-up burst round you, and a chime.
func _ult_ready_fx() -> void:
	SheetFrames.play_once(self, Vector2(0, -30), SheetFrames.FX + "Effects/LevelUp/", 0, 22.0, 1.3).modulate = Color(0.95, 0.75, 1.0)
	Sfx.play("crown", global_position, -4.0, 1.5)

## What a drop does to you, on every screen (apply_pickup runs on every peer): a burst of the pack's buff art.
const PICKUP_FX := {"damage": ["Effects/Buff4/", Color(1.0, 0.55, 0.4)], "speed": ["Effects/Buff10/", Color(0.6, 1.0, 0.6)],
	"shield": ["Effects/Buff2/", Color(0.9, 0.95, 1.0)], "warcry": ["Effects/Buff1/", Color(1.0, 0.55, 0.3)],
	"heal": ["Effects/Buff4/", Color(0.55, 1.0, 0.6)], "giant": ["Effects/Buff9/", Color(1.0, 0.85, 1.0)],
	"chicken": ["Effects/Buff9/", Color(1.0, 0.95, 0.6)], "ult": ["Effects/LevelUp/", Color(0.95, 0.75, 1.0)]}

func _pickup_fx(kind: String) -> void:
	if PICKUP_FX.has(kind) and is_inside_tree():
		var fx: Array = PICKUP_FX[kind]
		SheetFrames.play_once(self, Vector2(0, -24), SheetFrames.FX + fx[0], 0, 24.0, 1.1).modulate = fx[1]

## True while wearing a crown that slows and grounds its king (Crown mode): no dash, slower feet.
func burdened() -> bool:
	return crowned and crown_speed < 1.0

const ROAR_RADIUS := 210.0
const ROAR_CD := 7.0
const ROAR_WINDUP := 0.28
const ROAR_FLASH := 0.22
const ROAR_FORCE := 820.0
var roar_cd := 0.0
var _roar_time := 0.0
var _roar_origin := Vector2.ZERO

func _try_roar() -> void:
	if roar_cd > 0.0 or _hex_left > 0.0 or _frozen_left > 0.0 or _rooted_left > 0.0:
		return
	if ai:
		for foe in Spell.foes(self):
			if global_position.distance_to(foe.global_position) < ROAR_RADIUS * 0.78:
				_net_roar.rpc(global_position)
				return
	elif _dash_pressed():
		_net_roar.rpc(global_position)

@rpc("authority", "call_local", "reliable")
func _net_roar(at: Vector2) -> void:
	if not burdened() or down or roar_cd > 0.05:
		return
	_roar_origin = at
	_roar_time = ROAR_WINDUP + ROAR_FLASH
	roar_cd = ROAR_CD
	Sfx.play("crown", at, -5.0, 0.8)

func _tick_roar(delta: float) -> void:
	roar_cd = maxf(0.0, roar_cd - delta)
	if _roar_time <= 0.0:
		return
	queue_redraw()
	var winding := _roar_time > ROAR_FLASH
	_roar_time = maxf(0.0, _roar_time - delta)
	if down or not burdened():
		_roar_time = 0.0
	elif winding and _roar_time <= ROAR_FLASH:
		Sfx.play("dash", _roar_origin, 0.0, 0.65)
		for foe in Spell.foes(self):
			if foe is Player and foe.owns() and foe.global_position.distance_to(_roar_origin) <= ROAR_RADIUS:
				var dir := _roar_origin.direction_to(foe.global_position)
				Spell.shove(foe, (aim_dir if dir.is_zero_approx() else dir) * ROAR_FORCE)
				foe.last_hit_peer = peer_id
				foe.last_hit_msec = Time.get_ticks_msec()

func _draw() -> void:
	if _roar_time > 0.0:
		var origin := to_local(_roar_origin)
		var gold := Color(1.0, 0.76, 0.18)
		if _roar_time > ROAR_FLASH:
			var progress := 1.0 - (_roar_time - ROAR_FLASH) / ROAR_WINDUP
			draw_circle(origin, ROAR_RADIUS, Color(gold, 0.10))
			draw_arc(origin, ROAR_RADIUS, 0, TAU, 64, gold, 3.0)
			draw_arc(origin, ROAR_RADIUS * progress, 0, TAU, 64, Color.WHITE, 2.0)
		else:
			var fade := _roar_time / ROAR_FLASH
			draw_arc(origin, ROAR_RADIUS, 0, TAU, 64, Color(gold, fade), 18.0 * fade)
			draw_arc(origin, ROAR_RADIUS - 30.0 * fade, 0, TAU, 64, Color(Color.WHITE, fade), 5.0)
	if _judgement_height > 0.0 and not down:
		KnightFx.draw_jump_shadow(self, _judgement_height / Judgement.HEIGHT)
	if crowned and not down:
		var beam := Color(1.0, 0.85, 0.3, 0.3)
		draw_polygon(PackedVector2Array([Vector2(-20, 14), Vector2(20, 14), Vector2(9, -520), Vector2(-9, -520)]),
			PackedColorArray([beam, beam, Color(beam, 0.0), Color(beam, 0.0)]))
		var c := PackedVector2Array([Vector2(-14, -92), Vector2(-14, -108), Vector2(-7, -100), Vector2(0, -112), Vector2(7, -100), Vector2(14, -108), Vector2(14, -92)])
		draw_colored_polygon(c, Color(1.0, 0.85, 0.3))
		draw_polyline(c + PackedVector2Array([c[0]]), Color.BLACK, 2.0)
	if is_instance_valid(_hover) and not down and not _target_in_fog(_hover):   # lock-on marker
		var chasing := _hover == _chase   # orange while a held attack is walking to it
		draw_arc(to_local(_hover.global_position) + Vector2(0, 14), 30.0, 0.0, TAU, 28, Color(1.0, 0.55, 0.15, 0.95) if chasing else Color(1.0, 0.3, 0.25, 0.9), 4.0 if chasing else 3.0)
	if not down:
		_draw_statuses()
		_draw_drop_states()
	if charge_show > 0.0 and not down:   # a drawn bow: everyone sees where it points and how full it is
		var cs := charge_spell()
		if cs:
			cs.draw_charge(self, aim_dir, charge_show)
	if not has_bomb or down:
		return
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * (0.01 + 0.02 / maxf(bomb_left, 0.5)))
	draw_arc(Vector2(0, 14), 42.0 + pulse * 6.0, 0.0, TAU, 32, Color(1.0, 0.25, 0.2, 0.9), 4.0)
	draw_circle(Vector2(0, 14), 40.0, Color(1.0, 0.2, 0.15, 0.12 + 0.18 * pulse))
	draw_string(ThemeDB.fallback_font, Vector2(-30, -104), "%.1f" % maxf(bomb_left, 0.0), HORIZONTAL_ALIGNMENT_CENTER, 60, 22, Color(1.0, 0.6, 0.3))

# --- emotes

func silence_draft(seconds: float) -> void:
	if _draft_silence_left <= 0.0:
		seconds = maxf(seconds, 0.0)
		float_text("SILENCED", Color("#caa8ff"))
	_draft_silence_left = maxf(_draft_silence_left, seconds)
	if _charge_slot > 0:
		cancel_charge()
	if _queued > 0:
		_queued = -1

func start_draft_hold(move: String, seconds: float) -> void:
	draft_hold_move = move
	draft_hold_left = seconds
	if move == "cinderheart":
		knock = Vector2.ZERO
		draft_shell_hp = roundi(max_hp * 0.35)

@rpc("authority", "call_local", "reliable")
func _net_end_draft_hold(move: String, at: Vector2, radius: float, damage: int) -> void:
	if draft_hold_move != move:
		return
	draft_shell_hp = 0
	draft_hold_left = 0.0
	draft_hold_move = ""
	if down or peaceful:
		return
	if damage <= 0:
		if move == "cinderheart" and evolved("ult_cinderheart"):
			EVO.pulse(self, at, radius, 0.25, 16, EVO.FIRE, "launch")
		return
	for foe in Spell.foes(self):
		if at.distance_to(foe.global_position) <= radius and foe.take_damage(damage, at, false, self):
			Spell.stun(foe, 0.9)

func draft_tether_power(delta: float, seconds: float, source: Node) -> void:
	_draft_tether.set_power(delta, seconds, source)

func draft_outgoing_multiplier() -> float:
	return _draft_tether.multiplier()

func draft_echo_frame() -> Texture2D:
	return _sprite.sprite_frames.get_frame_texture(_sprite.animation, _sprite.frame)

func _try_emote() -> void:
	_emote_cd = maxf(_emote_cd - get_physics_process_delta_time(), 0.0)
	if choosing_loot:
		return
	if _emote_cd > 0.0 or _chat_locked():
		return
	if ai:
		var e := ai.take_emote()
		if e >= 0:
			_emote_cd = EMOTE_COOLDOWN
			_net_emote.rpc(e)
		return
	for i in EMOTES.size():
		if Input.is_action_just_pressed("emote_%d" % (i + 1)):
			_emote_cd = EMOTE_COOLDOWN
			_net_emote.rpc(i)
			return

@rpc("authority", "call_local", "reliable")
func _net_emote(idx: int) -> void:
	if idx < 0 or idx >= EMOTES.size():
		return
	Sfx.play("emote", global_position)
	float_text(EMOTES[idx], NAME_COLORS[player_index % NAME_COLORS.size()], 30)
	emoted.emit(self)

const SAY_TIME := 4.0
const SAY_CHARS := 40
var _say_node: Node2D

## A chat line as a bubble over the head for SAY_TIME (a new line replaces the old one).
func say(text: String) -> void:
	if not is_inside_tree() or down:
		return
	if is_instance_valid(_say_node):
		_say_node.queue_free()
	if text.length() > SAY_CHARS:
		text = text.left(SAY_CHARS - 1) + "..."
	var n := Node2D.new()
	var font := ArenaUi.BODY
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	n.draw.connect(func() -> void:
		n.draw_rect(Rect2(-w / 2.0 - 8.0, -18.0, w + 16.0, 26.0), Color(0, 0, 0, 0.6))
		n.draw_string(font, Vector2(-w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE))
	_say_node = n
	_say_node.z_index = 100
	_say_node.position = Vector2(0, -112)
	add_child(_say_node)
	var t := _say_node.create_tween()
	t.tween_interval(SAY_TIME)
	t.tween_property(_say_node, "modulate:a", 0.0, 0.4)
	t.tween_callback(_say_node.queue_free)

## The keyboard / mouse belongs to the chat box (or an open panel) right now: this player stands still and casts nothing.
func _chat_locked() -> bool:
	return (ChatBox.typing or ui_open) and ai == null and not _puppet

## float_text on this hero's own player's screen only: what you picked up or lost is yours to read, not everyone's.
func note(text: String, color: Color, font_size := 18) -> void:
	if is_local(self):
		float_text(text, color, font_size)

func float_text(text: String, color: Color, font_size := 18) -> void:
	if not is_inside_tree():
		return
	var l := world_text(text, font_size, 5, preload("res://scripts/ui/chita_theme.gd").DISPLAY)   # numbers in the world: Pixelify with an ink edge
	l.modulate = color
	l.scale = Vector2(1.6, 1.6)
	l.z_index = 100
	l.position = Vector2(randf_range(-22.0, 22.0), -90 + font_size)   # jitter so stacked hit numbers stay readable
	add_child(l)
	var t := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel()   # ticked like the body, so it interpolates with it
	t.tween_property(l, "position:y", -140.0 + font_size, 1.2)
	t.tween_property(l, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "modulate:a", 0.0, 0.6).set_delay(0.7)
	t.chain().tween_callback(l.queue_free)

## Outlined text centred on its origin's x, baseline at its y. A Node2D and not a Label: Controls are not physics-
## interpolated, so a Label riding on a running hero jitters against the smoothly drawn sprite.
static func world_text(text: String, font_size: int, outline: int, face: Font = null) -> Node2D:
	var n := Node2D.new()
	var font: Font = face if face != null else ThemeDB.fallback_font
	n.draw.connect(func() -> void:
		n.draw_string_outline(font, Vector2(-80, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 160, font_size, outline, Color.BLACK)
		n.draw_string(font, Vector2(-80, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 160, font_size))
	return n

func _input(event: InputEvent) -> void:
	if _puppet or ai != null or (player_index != 0 and not online):
		return
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		_mouse_aim = true
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		_mouse_aim = false

func _physics_process(delta: float) -> void:
	if roar_cd > 0.0 or _roar_time > 0.0:
		_tick_roar(delta)
	_tick_bomb(delta)
	_tick_weapons()
	if _tag:   # Fog: name tags off for everyone but yourself
		_tag.visible = not OverheadHpBar.nameplates and (not MatchEvent.is_on(MatchEvent.FOG) or is_local(self))   # a match draws its own nameplate
	if channeling > 0.0 or shield_hp > 0 or buffed("warcry") or MatchEvent.current != MatchEvent.NONE:
		queue_redraw()   # the drop / event marks animate
	if _puppet:
		_puppet_tick(delta)
		return
	_tick_timers(delta)
	if down:
		return
	_tick_terrain(delta)
	if ai:
		ai.think(delta)
	var move := ai.move if ai else Input.get_vector(_p + "left", _p + "right", _p + "up", _p + "down")
	if _chat_locked():
		move = Vector2.ZERO
	_update_aim(move)
	if _frozen_left > 0.0:   # cannot turn: attacks go out the locked way, as far as the cursor is
		aim_dir = _frozen_aim
		aim_pos = global_position + _frozen_aim * maxf(aim_pos.distance_to(global_position), 40.0)
		move = Vector2.ZERO
	if _rooted_left > 0.0 or draft_hold_left > 0.0:   # rooted: can turn and aim, not walk
		move = Vector2.ZERO
	var chase := Vector2.ZERO
	if ai == null and not spells.is_empty():
		chase = _tick_chase(move)
		var seen: Node2D = null
		if _stun_left <= 0.0:
			seen = spell_in(0).target(self, aim_pos, aim_dir)
			if seen == null and is_instance_valid(_chase):
				seen = _chase
		if seen != _hover or seen != null:   # redraw while a ring is up: it follows the target
			_hover = seen
			queue_redraw()
	_move_in = move + chase
	_tick_channel(delta)
	if _dash_time > 0.0:
		var travel_left := maxf(_dash_time - _leap_settle_time, 0.0)
		var part := minf(delta, travel_left) / delta   # end travel at the exact destination, then hold above it
		_dash_time -= delta
		if _leap_settle_time > 0.0 and _dash_time < 0.00001:
			_dash_time = 0.0
		velocity = _dash_vec * _dash_speed * part
		if not _ghost and shore_guard(velocity) != velocity:   # a lunge (Shield Charge) runs on the ground: it stops at the shore
			_dash_time = 0.0
			velocity = Vector2.ZERO
	elif _stun_left > 0.0 or _chrono_left > 0.0:
		velocity = Vector2.ZERO   # knockback (a hook's pull, a launch) still carries a stunned player
		if _chrono_left > 0.0:
			knock = Vector2.ZERO   # stopped time: nothing moves you
		if _charge_slot >= 0:
			cancel_charge()   # a stun breaks the draw
	else:
		if burdened():
			_try_roar()
		elif can_start_dash() and _dash_pressed():
			_start_dash(move)
		elif ai == null and not down and dash_charges <= 0 and _dash_pressed():
			refused.emit(-1)
		if _frozen_left > 0.0:
			chase = Vector2.ZERO   # rooted: a held attack cannot walk you anywhere either
		velocity = (move + chase) * speed * _speed_mult() * (((ATTACK_MOVE_MELEE if hero.attack_type == "melee" else ATTACK_MOVE) if hero else ATTACK_MOVE) if _cast_time > 0.0 else 1.0)  # a swing slows you a little instead of rooting you (move or chase is zero)
		velocity = shore_guard(velocity)   # you never walk into the water yourself: only a knockback (added below) puts you in
		_try_cast()
		_try_emote()
	_check_launch()
	knock = knock_guard(knock)
	velocity += knock
	move_and_slide()
	if _ghost and _dash_time <= 0.0:
		_end_ghost()
	net_pos = position
	_tick_stride()
	_tick_steps()
	_tick_fel()
	_animate(move + chase)
	if _update_sink(delta):
		_fall()
	_apply_look()

const CHASE_MAX := 1100.0   ## a held attack gives up on a foe this far away
const SHORE_LOOK := 56.0    ## hold-to-chase never steps toward water closer than this

## Hold-to-chase (the Dota "attack-move"): while the basic attack is held and a foe is out of its reach, walk toward that
## foe until it is in reach, then the normal lock-on attack takes over. The foe is the one under the cursor when the
## button goes down; it stays chased until the button is released, it dies, or it gets away (CHASE_MAX). Any movement
## key wins over the chase, a stun or a dash interrupts it, and it never walks you into water. Returns the move vector.
func _tick_chase(move: Vector2) -> Vector2:
	var spell := spell_in(0)
	if not _held(0) or spell.reach() <= 0.0 or buffed("chicken") or _hex_left > 0.0:
		_chase = null
		return Vector2.ZERO
	if not is_instance_valid(_chase) or _chase.down or _target_in_fog(_chase) \
			or _chase.global_position.distance_to(global_position) > CHASE_MAX:
		_chase = null
		if spell.target(self, aim_pos, aim_dir) == null:   # nobody lockable in reach already: pick the foe under the cursor
			_chase = Spell.pick_foe(self, aim_pos, aim_dir, HeroBasic.LOCK_RADIUS, 0.0, CHASE_MAX)
			if _chase:
				Sfx.play("emote", Vector2.INF, -6.0, 1.5)   # a small "target acquired" click
	if _chase == null or move != Vector2.ZERO or _stun_left > 0.0 or _dash_time > 0.0:
		return Vector2.ZERO
	var off := _chase.global_position - global_position
	aim_dir = off.normalized()
	if (off / spell.range_projection()).length() <= spell.reach() * 0.9:
		return Vector2.ZERO
	if _over_water(position + aim_dir * SHORE_LOOK):
		return Vector2.ZERO
	return aim_dir

## Another peer's player: ease toward the replicated position, animate from the movement.
func _puppet_tick(delta: float) -> void:
	_tick_status(delta)
	_cast_time = maxf(_cast_time - delta, 0.0)
	_phase_left = maxf(_phase_left - delta, 0.0)
	_update_sink(delta)   # puppets only show the sinking; the owner decides when it kills
	_apply_look()
	if down:
		return
	var off := net_pos - position
	var before := position
	if off.length() > 300.0:
		position = net_pos
		reset_physics_interpolation()   # a teleport (respawn, blink): no streak across the map
	else:
		position = position.lerp(net_pos, 1.0 - exp(-20.0 * delta))
	velocity = (position - before) / delta   # never moved by physics here; the soft lock leads a puppet by this
	_tick_stride()
	_tick_steps()
	_tick_fel()
	_animate(off if off.length() > 3.0 else Vector2.ZERO)

## Counts time over water (shared by owner and puppets so everyone sees the sinking). True once the drowning is complete.
func _update_sink(delta: float) -> bool:
	if down or not water_check.is_valid():
		return false
	if water_check.call(global_position + Vector2(0, 14)):
		if _sink == 0.0:
			Sfx.play("splash", global_position)
			SheetFrames.play_once(get_parent(), global_position + Vector2(0, 20), SheetFrames.FX + "AoE/IceAoE/", 0, 30.0, 0.25).modulate = Color(0.55, 0.75, 1.0)
		_sink += delta
	else:
		_sink = 0.0
	return _sink >= SINK_TIME

## Size, tint and wobble from the active forms (giant / chicken) and the sinking fade. self_modulate, so _flash() keeps its own tween.
func _apply_look() -> void:
	if burn != _burn_shown or not mods.is_empty() or _launch_fx > 0.0 or (ai and PlaySettings.bot_debug):
		_burn_shown = burn
		queue_redraw()   # the status marks below follow every frame while one is on
	if charge_show > 0.0 or _charge_drawn:   # the aim line follows the aim every frame while drawing, on every screen
		_charge_drawn = charge_show > 0.0
		queue_redraw()
	var s := 1.0
	var tint := hero.tint
	_sprite.rotation = 0.0
	if buffed("giant"):
		s = GIANT_SCALE
	elif buffed("chicken") or _hex_left > 0.0:
		s = CHICKEN_SCALE
		tint = hero.tint * Color(1.0, 0.95, 0.4)
		_sprite.rotation = sin(Time.get_ticks_msec() * 0.03) * 0.15
	if _fiend_left > 0.0:
		s *= 1.2
		tint = tint * Color(1.4, 0.55, 0.5)
	if (buffed("chicken") or _hex_left > 0.0) and Time.get_ticks_msec() > _cluck_at:
		Sfx.play("cluck", global_position)
		_cluck_at = Time.get_ticks_msec() + randi_range(900, 1500)
	if _chrono_left > 0.0:
		tint = Color(0.55, 0.5, 0.75)   # stopped time: grey-violet, no wobble
		if not _chrono_paused:
			_chrono_paused = true
			_sprite.pause()
	elif _chrono_paused:
		_chrono_paused = false
		if not down:
			_sprite.play()   # time runs again: pick the frame up where it stopped
	if _chrono_left > 0.0:
		pass
	elif _stun_left > 0.0:
		_sprite.rotation = sin(Time.get_ticks_msec() * 0.025) * 0.22   # dizzy wobble
		tint = tint * Color(1.0, 1.0, 0.55)
	elif _frozen_left > 0.0:
		tint = tint * Color(0.55, 0.85, 1.35)   # iced over, standing stiff (no wobble: it can still swing)
	elif _stun_immune > 0.0:
		tint = tint.lerp(Color(1.4, 1.4, 1.6), 0.35 + 0.15 * sin(Time.get_ticks_msec() * 0.03))   # pale shimmer: can't be stunned
	if down and not _sprite.sprite_frames.has_animation("die"):
		_sprite.rotation = PI / 2.0   # knocked flat until the respawn (painted units have no death sheet)
	_shape.radius = 14.0 * maxf(s, 1.0)   # a giant is also harder to miss
	var sink := clampf(_sink / SINK_TIME, 0.0, 1.0)
	_punch = move_toward(_punch, 0.0, get_physics_process_delta_time() * 7.0)
	_sprite.scale = Vector2(1.0 + 0.3 * _punch, 1.0 - 0.3 * _punch) * s * (1.0 - 0.7 * sink) * SPRITE_SCALE
	var dt := get_physics_process_delta_time()
	_recoil = _recoil.lerp(Vector2.ZERO, 1.0 - exp(-18.0 * dt))
	_launch_fx = maxf(_launch_fx - dt, 0.0)
	_sprite.position = Vector2(0, -(s - 1.0) * 20.0 - _judgement_height) + _recoil   # keep the feet on the ground while resizing
	if _freeze > 0.0:
		_freeze -= get_physics_process_delta_time()
		_sprite.position.x += 3.0 if Engine.get_physics_frames() % 2 else -3.0   # shudder while the frame holds
		if _freeze <= 0.0 and not down and not is_instance_valid(_judgement_art) and (not is_instance_valid(_knight_sweep) or _cast_time <= 0.0):
			_sprite.play()   # resumes the paused animation where it stopped
	var phase_alpha := 0.87 if is_instance_valid(_judgement_art) else 0.35
	_sprite.self_modulate = Color(tint, (1.0 - sink) * (phase_alpha if _phase_left > 0.0 or veiled() else 1.0))
	modulate.a = 0.0 if veiled() and not is_local(self) else 1.0   # veiled: gone from everyone else's screen, name and bar too
	if stalking() and not veiled():
		if is_local(self):
			_sprite.self_modulate.a *= 0.45   # you see yourself faded
		else:
			modulate.a = _stalk_alpha()
	if _vanish_left > 0.0:   # inside the Illusion Orb: gone (a ghost of himself on his own screen)
		modulate.a = 0.25 if is_local(self) else 0.0
	if (veiled() or stalking()) and not is_local(self) and is_inside_tree():
		var me := _local_viewer(get_tree())
		if me and me.sees_hidden(self):
			modulate.a = maxf(modulate.a, 0.6)   # Darkvision: the Pactknight sees through it
	if in_reeds() and is_inside_tree():   # in the reeds: gone from far foes' screens, faded on your own
		if is_local(self):
			_sprite.self_modulate.a *= 0.55
		else:
			var viewer := _local_viewer(get_tree())
			if viewer and hidden_from(viewer):
				modulate.a = 0.0
	if MatchEvent.is_on(MatchEvent.FOG) and not is_local(self) and is_inside_tree():
		modulate.a = minf(modulate.a, FogOverlay.target_visibility(_local_viewer(get_tree()), self))

func in_reeds() -> bool:
	return not Terrain.at(global_position + Vector2(0, 14), "reeds").is_empty()

## Owner only, each frame on the ground: what the terrain under the feet does (see Terrain). Quicksand slows, a spring
## heals, fire burns, and a geyser that blows under you launches you off it.
func _tick_terrain(delta: float) -> void:
	if Terrain.features.is_empty():
		return
	var feet := global_position + Vector2(0, 14)
	if not Terrain.at(feet, "sand").is_empty() and _dash_time <= 0.0:
		apply_slow(Terrain.SAND_SLOW, SLOW_SHOWN + 0.05)   # refreshed every frame, so the slow badge shows while you wade
	_terrain_tick -= delta
	if _terrain_tick <= 0.0:
		_terrain_tick = Terrain.FIRE_TICK
		if not Terrain.at(feet, "fire").is_empty():
			add_burn(1, null)
		if not Terrain.at(feet, "spring").is_empty() and hp < max_hp:
			heal(roundi(Terrain.SPRING_HEAL * Terrain.FIRE_TICK))
			if online and is_inside_tree():
				_net_hp.rpc(hp)
	for i in Terrain.features.size():
		var f: Dictionary = Terrain.features[i]
		if f.kind != "geyser":
			continue
		var n := Terrain.eruptions(f)
		if _geysers.get(i, n) != n and Terrain.inside(f, feet):
			var out: Vector2 = feet - f.pos
			knock += (out.normalized() if out.length() > 4.0 else aim_dir) * Terrain.GEYSER_KNOCK
			_punch = 1.0
		_geysers[i] = n

## Drowned: the owner announces the death, crediting the last player who hit us recently.
func _fall() -> void:
	var killer := last_hit_peer if Time.get_ticks_msec() - last_hit_msec < LAST_HIT_WINDOW * 1000.0 else 0
	_net_died.rpc(killer, "fall")

func _tick_timers(delta: float) -> void:
	_tick_status(delta)
	_tick_burn(delta)
	_iframes = maxf(_iframes - delta, 0.0)
	_cast_time = maxf(_cast_time - delta, 0.0)
	_tick_slows(delta)
	_phase_left = maxf(_phase_left - delta, 0.0)
	_queued_time -= delta
	if _queued_time <= 0.0:
		_queued = -1
	knock = knock.move_toward(Vector2.ZERO, KNOCK_DECEL * delta)
	for i in cooldowns.size():
		cooldowns[i] = maxf(cooldowns[i] - delta, 0.0)
	_ult_lock = maxf(_ult_lock - delta, 0.0)
	if dash_charges < MAX_DASH:
		dash_recharge -= delta
		if dash_recharge <= 0.0:
			dash_charges += 1
			dash_recharge = DASH_RECHARGE

func _dash_pressed() -> bool:
	if _chat_locked():
		return false
	return ai.take_dash() if ai else Input.is_action_just_pressed(_p + "dash")

func can_start_dash() -> bool:
	return not down and _dash_time <= 0.0 and _stun_left <= 0.0 and _chrono_left <= 0.0 \
		and dash_charges > 0 and not burdened() and _frozen_left <= 0.0 and _rooted_left <= 0.0 and _hex_left <= 0.0

## The mouse buttons (LMB, RMB) belong to the panel under the cursor; the ult's key still works.
func _on_ui(slot: int) -> bool:
	return pointer_on_ui and slot < ULT_SLOT

func _held(slot: int) -> bool:
	if slot >= spells.size() or _on_ui(slot):
		return false   # also a hero with no ult: F does nothing
	if _chat_locked():
		return false
	return ai.held[slot] if ai else Input.is_action_pressed(_p + SLOTS[slot])

func _update_aim(move: Vector2) -> void:
	if ai:
		aim_pos = ai.aim_pos
		aim_dir = (aim_pos - global_position).normalized() if aim_pos.distance_to(global_position) > 4.0 else aim_dir
		return
	if (player_index == 0 or online) and _mouse_aim and PlaySettings.aim_facing:
		if move != Vector2.ZERO:   # playtest toggle: attacks go the way you walk, the cursor does nothing
			aim_dir = move.normalized()
		aim_pos = global_position + aim_dir * AIM_REACH
	elif (player_index == 0 or online) and _mouse_aim:
		aim_pos = get_global_mouse_position()
		aim_dir = (aim_pos - global_position).normalized() if aim_pos.distance_to(global_position) > 4.0 else aim_dir
	else:
		var stick := Input.get_vector(_p + "aim_left", _p + "aim_right", _p + "aim_up", _p + "aim_down")
		if stick.length() > 0.3:
			aim_dir = stick.normalized()
		elif move != Vector2.ZERO:
			aim_dir = move.normalized()  # keyboard fallback: aim where you walk
		aim_pos = global_position + aim_dir * AIM_REACH

## Short forward burst without spending a dash charge (melee sweeps step into the target).
func lunge(vec: Vector2, time: float, spd: float) -> void:
	_dash_vec = vec.normalized()
	_dash_time = time
	_dash_speed = spd
	_leap_settle_time = 0.0

## Travel over rocks with the wall mask active. Settle in place before returning to the floor.
## Only the owner moves the character.
func leap(offset: Vector2, travel_time: float, settle_time := 0.0) -> void:
	_cast_time = 0.0
	_dash_vec = offset.normalized() if offset.length() > 1.0 else aim_dir
	_dash_time = travel_time + settle_time
	_dash_speed = offset.length() / maxf(travel_time, 0.01)
	_leap_settle_time = settle_time
	if settle_time > 0.0:
		velocity = Vector2.ZERO
	_ghost = true
	collision_mask = WALL_MASK
	knock = Vector2.ZERO

## Bulwark (Knight passive): true when a hit coming from `from_pos` lands on the side this player is facing.
func faces(from_pos: Vector2) -> bool:
	var off := from_pos - global_position
	return off.length() > 1.0 and aim_dir.dot(off.normalized()) > 0.3

## Slows movement to `mult` for `secs` (refreshing, not stacking). Only the owner simulates movement, so only it needs this.
const SLOW_SHOWN := 0.6   ## slows at least this long get a badge (a hit's own short slow does not)

func apply_slow(mult: float, secs: float) -> void:
	if secs <= 0.0:
		return
	if secs >= SLOW_SHOWN and mult < 1.0:
		mods.add("slow", secs)   # owner only, like the slow itself
	for s in _slows:
		if is_equal_approx(s[0], mult):   # the same slow again (a field tick, a burst of hits): refresh, never stack
			s[1] = maxf(s[1], secs)
			_refresh_slow()
			return
	_slows.append([mult, secs])
	_refresh_slow()

func _tick_slows(delta: float) -> void:
	if _slows.is_empty():
		_slow_left = 0.0
		return
	for s in _slows:
		s[1] -= delta
	_slows = _slows.filter(func(s: Array) -> bool: return s[1] > 0.0)
	_refresh_slow()

## The strongest active slow, alone, for as long as it lasts: a short hard slow no longer inherits a long weak
## slow's timer (the old single slot kept a 0.3x hit slow for the whole length of an Ember Field).
func _refresh_slow() -> void:
	_slow_mult = 1.0
	_slow_left = 0.0
	for s in _slows:
		if s[0] < _slow_mult:
			_slow_mult = s[0]
		_slow_left = maxf(_slow_left, s[1])

## Frozen for `secs`: rooted, no dash, facing locked, but still able to attack. Shares the stun rules: never stacks
## onto a stun or another freeze, never lands during the immunity after one, and starts that immunity when it thaws,
## so a stun and a freeze cannot be chained either. Safe on any peer, like stun().
func freeze(secs: float) -> void:
	if down or not mods.add("frozen", secs):
		return
	if is_inside_tree():
		Sfx.play("stun", global_position, -6.0, 1.35)   # the stun "ding", higher and glassier
	_frozen_aim = aim_dir

func frozen() -> bool:
	return _frozen_left > 0.0

## Stunned for `secs`. A stun never stacks onto or extends another, and none lands for STUN_IMMUNITY after one wears
## off, so the longest a player can be held is one stun. Safe on any peer: see _stun_left. Every peer runs the same
## stun calls in the same order, so they agree on the immunity too.
func stun(secs: float) -> void:
	if down or not mods.add("stun", secs):
		return
	if is_inside_tree():
		Sfx.play("stun", global_position, -4.0)   # the stun "ding"

## Sprite hit-stop: hold the current frame for `secs`. Visual only: movement, timers and the network never pause.
func hit_freeze(secs: float) -> void:
	if down or not is_instance_valid(_sprite):
		return
	_freeze = maxf(_freeze, secs)
	_sprite.pause()

func stunned() -> bool:
	return _stun_left > 0.0 or _chrono_left > 0.0

## Stillwake: held in stopped time for `secs` (refreshed while inside the field). Ignores the stun immunity on purpose:
## it is an ult. When time runs again the immunity starts, so nothing chains off it. Safe on any peer.
func chrono_hold(secs: float, _label := "TIME STOP") -> void:
	if down or secs <= 0.0 or spinning():
		return
	mods.remove("stun")
	mods.remove("frozen")
	mods.add("chrono", secs, 1, true)
	knock = Vector2.ZERO

func time_stopped() -> bool:
	return _chrono_left > 0.0

## Cluckcurse: a chicken for `secs`: no attacks, no skills, no dash, slower. Safe on any peer.
func hex(secs: float) -> void:
	if down or not mods.add("hex", secs):
		return
	if _charge_slot >= 0:
		cancel_charge()

func hexed() -> bool:
	return _hex_left > 0.0

## Illusion Orb: he rides inside the orb for `secs` (it ends early on landing, end_vanish). Safe on any peer.
func vanish(secs: float) -> void:
	mods.add("vanish", secs)
	phase(secs)
	root(secs)

func end_vanish() -> void:
	_vanish_left = 0.0
	_phase_left = 0.0
	_rooted_left = 0.0
	_iframes = minf(_iframes, 0.1)

func vanished() -> bool:
	return _vanish_left > 0.0

## Connection Lost: basics recover twice as fast for `secs`. Set on every peer by the cast.
func overclock(secs: float) -> void:
	mods.add("overclock", secs)

## Rubber Band: snapping back drops every slow.
func clear_slows() -> void:
	mods.remove("slow")
	_slows.clear()
	_slow_left = 0.0
	_slow_mult = 1.0

## 67 Lives: ready to save him from the next lethal hit.
func lives_ready() -> bool:
	return hero != null and hero.lives_67 and _lives_cd <= 0.0

## Keel Slam: this player deals WEAK_MULT damage for `secs`.
func weaken(secs: float) -> void:
	mods.add("weak", secs)

func weakened() -> bool:
	return _weak_left > 0.0

## Ebb & Flow: this player takes BRACE_MULT damage for `secs`.
func brace(secs: float) -> void:
	mods.add("brace", secs)

## Fiendform (Demonbound ult).
func fiend(secs: float) -> void:
	mods.add("fiend", secs)

func fiended() -> bool:
	return _fiend_left > 0.0

## Breaker Wave (Tidecaller passive): ready to ride the next swing.
func wave_ready() -> bool:
	return hero != null and hero.tide_wave and _wave_cd <= 0.0

## A wave that found a foe pays back part of its own wait (once per wave, see BreakerWave).
func wave_refund(secs: float) -> void:
	_wave_cd = maxf(_wave_cd - secs, 0.0)

## True when the passive tile on the HUD should glow.
func passive_lit() -> bool:
	if hero == null:
		return false
	return stalking() or wave_ready() or fiended() or (hero.fiend_toll and buffed("shield")) or lives_ready()

## Fiend's Toll: a kill wraps the Pactknight in a short shield. Runs on every peer (from _net_died).
func grant_toll() -> void:
	if evolved("pas_devils_eye"):
		EVO.dash(self, 1)
	shield_hp = maxi(shield_hp, TOLL_SHIELD + 4 * camp_bonus(2))
	buffs["shield"] = Time.get_ticks_msec() / 1000.0 + TOLL_TIME

## Footsteps: one quiet step every STEP_DIST px actually walked (a dash, blink or respawn jump makes none). Every
## peer runs it from the movement it sees, so a foe's steps are heard too, fading with distance.
const STEP_DIST := 78.0
var _step_acc := 0.0
var _step_last := Vector2.INF
func _tick_steps() -> void:
	if down or _dash_time > 0.0 or vanished():
		_step_last = Vector2.INF
		return
	if _step_last == Vector2.INF:
		_step_last = global_position
		return
	var d := global_position.distance_to(_step_last)
	_step_last = global_position
	if d > 24.0:   # too far in one frame to be walking
		return
	_step_acc += d
	if _step_acc >= STEP_DIST:
		_step_acc -= STEP_DIST
		Sfx.play("footstep", global_position, 0.0, 1.0 if hero and hero.attack_type == "melee" else 1.12)

## Rumble Stride (Rampager passive): every STRIDE_STEP px moved stomps foes close by. Runs on every peer from the
## movement it sees (a puppet's eased position too); the damage only lands on each victim's own peer, like any hit.
func _tick_stride() -> void:
	if hero == null or not hero.stride or down:
		_stride_last = Vector2.INF
		return
	if _stride_last == Vector2.INF:
		_stride_last = global_position
		return
	_stride += minf(global_position.distance_to(_stride_last), 40.0)   # a blink or respawn is not a marathon
	_stride_last = global_position
	var stride_step := STRIDE_STEP - 8 * camp_bonus(2)
	while _stride >= stride_step:
		_stride -= stride_step
		var hit := false
		camp_stomps += 1
		if evolved("pas_trampler") and camp_stomps % 3 == 0:
			EVO.pulse(self, global_position, 125, 0.16, 2, EVO.GOLD, "launch")
		for e in Spell.foes(self):
			if e.global_position.distance_to(global_position) <= STRIDE_RADIUS:
				e.take_damage(STRIDE_DMG, global_position, true, self)
				hit = true
		if is_inside_tree():   # every stomp shows (a dust puff), a stomp that hits shows bigger and louder
			var puff := SheetFrames.play_once(get_parent(), global_position + Vector2(0, 18), SheetFrames.FX + "AoE/SwordAoE/", 0, 40.0, STRIDE_RADIUS / 110.0 * (0.6 if hit else 0.3))
			puff.modulate = Color(hero.basic_color, 0.85 if hit else 0.4)
			puff.z_index = 1
			if hit:
				Sfx.play("hit", global_position, -8.0, 0.6)

## Hellwalker (Demonbound): lay burning ground along the way, thick where he dashed. Every peer, from the movement it
## sees (a puppet's too), so every screen shows the same trail and its burn lands on each victim's own peer.
func _tick_fel() -> void:
	if hero == null or not hero.fel_trail or down or not is_inside_tree():
		_fel_last = Vector2.INF
		return
	if not is_instance_valid(_fel):
		_fel = FelTrail.new()
		_fel.caster = self
		_fel.color = hero.basic_color
		get_parent().add_child(_fel)
	var feet := global_position + Vector2(0, 14)
	if _fel_last == Vector2.INF:
		_fel_last = feet
		return
	var step := feet.distance_to(_fel_last)
	if step > 200.0:   # a blink or respawn: start a new trail there
		_fel_last = feet
		return
	var dashing := step > FelTrail.DASH_PX or _dash_time > 0.0
	_fel_acc += step
	var spacing := FelTrail.STEP * (1.0 - 0.1 * camp_bonus(2))
	if _fel_acc >= spacing or (dashing and _fel_acc >= spacing * 0.5):
		_fel_acc = 0.0
		_fel.add(feet, FelTrail.THICK if dashing else FelTrail.THIN)
	_fel_last = feet

func _exit_tree() -> void:
	if is_instance_valid(_fel):
		_fel.queue_free()

## Darkvision (Pactknight): does this player see `other` although it is hidden?
func sees_hidden(other: Node2D) -> bool:
	return hero != null and hero.darkvision and global_position.distance_to(other.global_position) <= DARKVISION

static func _local_viewer(tree: SceneTree) -> Player:
	for n in tree.get_nodes_in_group("players"):
		if is_local(n):
			return n
	return null

## True while a real dash or a phase is on: a locked-on bolt loses its target (a melee lunge does not count).
## ponytail: _ghost is only known on the owner's peer, so a shooter's own screen can show a bolt still homing on a
## dash that dodged it; the victim's peer decides the hit. Replicate the dash state if that looks wrong online.
func dodging() -> bool:
	return _ghost or _phase_left > 0.0

## Untargetable and see-through for `secs` (Shadow Step).
func phase(secs: float) -> void:
	_phase_left = secs
	_iframes = maxf(_iframes, secs)

## The dash is over: the rocks are solid again, so make sure we are not standing inside one.
func _end_ghost() -> void:
	_ghost = false
	_leap_settle_time = 0.0
	collision_mask = SOLID_MASK | WALL_MASK | LOW_MASK
	position = free_spot(position)

## Mid Shadow Step: attacks and projectiles pass through.
func phased() -> bool:
	return _phase_left > 0.0

## True if a solid (rock, wall, dummy) overlaps the body when its origin is at `pos` (a local position).
func _blocked_at(pos: Vector2) -> bool:
	if not is_inside_tree():
		return false
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = _shape
	q.transform = Transform2D(0.0, to_global(pos - position) + Vector2(0, 14))
	q.collision_mask = SOLID_MASK | WALL_MASK | LOW_MASK   # never land inside a rail either
	q.exclude = [get_rid()]
	return not get_world_2d().direct_space_state.intersect_shape(q, 1).is_empty()

const SHORE_LOOK_WALK := 18.0   ## a step this far ahead of the feet must stay dry
const DASH_SHORE_MARGIN := 20.0 ## a dash cut short by the water stops this far before the edge

## Walking velocity `v` with any part that would step into deadly water taken out: straight on if dry, else slide along
## the shore on one axis, else stop. Knockback is added after this, so a hit still throws you in.
func shore_guard(v: Vector2) -> Vector2:
	if v.length() < 1.0 or not water_check.is_valid():
		return v
	var feet := global_position + Vector2(0, 14)
	if water_check.call(feet):
		return v   # already in (knocked in): no rescue, the sinking decides
	if not water_check.call(feet + v.normalized() * SHORE_LOOK_WALK):
		return v
	for part: Vector2 in [Vector2(v.x, 0.0), Vector2(0.0, v.y)]:
		if part.length() > 1.0 and not water_check.call(feet + part.normalized() * SHORE_LOOK_WALK):
			return part
	return Vector2.ZERO

const KNOCK_SHORE_MIN := 350.0   ## a knock at least this fast is a real launch (it spends an Off-Balance); slower is a flinch

## A knock that would tip us into the water stops at the shore, unless we are Off-Balance or flying from a Launch:
## that is the ring-out, and it is never a surprise (the pips and the ring said so).
func knock_guard(k: Vector2) -> Vector2:
	if k.length() < 1.0 or _launched or off_balance() or not water_check.is_valid():
		return k
	var feet := global_position + Vector2(0, 14)
	if water_check.call(feet) or not water_check.call(feet + k.normalized() * SHORE_LOOK_WALK):
		return k
	return Vector2.ZERO

func off_balance() -> bool:
	return stagger >= STAGGER_MAX

## Owner only: a hit landed on us.
func _add_stagger() -> void:
	_set_stagger(mini(stagger + 1, STAGGER_MAX), true)

## Every peer: `n` stacks (the owner from a hit, puppets from replication). Reaching Off-Balance cracks audibly.
func _set_stagger(n: int, fresh := false) -> void:
	var was := stagger
	if fresh and n > 0:
		mods.add("stagger", 0.0, n - was)   # refreshes the timer even at the cap
	else:
		mods.set_stacks("stagger", n)
	if n >= STAGGER_MAX and was < STAGGER_MAX and is_inside_tree():
		Sfx.play("ice", global_position, -2.0, 0.7)   # a crack
		queue_redraw()

## Owner only, every frame: the first real knock on an Off-Balance hero becomes a Launch.
func _check_launch() -> void:
	if knock.length() < 1.0:
		_launched = false
		return
	if _launched or knock.length() < KNOCK_SHORE_MIN or not off_balance():
		return
	knock *= LAUNCH_MULT
	_launched = true
	stagger = 0
	_net_launch.rpc(knock.normalized())

@rpc("authority", "call_local", "reliable")
func _net_launch(dir: Vector2) -> void:
	_launch_dir = dir
	_launch_fx = 0.5
	Sfx.play("hit_big", global_position, 2.0, 0.6)
	Sfx.play("dash", global_position, 0.0, 0.7)
	SheetFrames.play_once(get_parent(), global_position + Vector2(0, 10), SheetFrames.FX + "AoE/SwordAoE/", 0, 34.0, 0.6).modulate = Color(1.0, 0.5, 0.4)
	ImpactFx.ring(get_parent(), global_position + Vector2(0, 14), Color(1.0, 0.45, 0.35), 90.0)
	var cam := get_tree().get_first_node_in_group("camera") as GameCamera
	if cam:
		cam.shake(0.35, global_position)
		cam.kick(dir, 10.0)
	queue_redraw()

## Dash length check: a dash of `offset` from `from` that would end over water is cut short to end on the last dry
## ground along its path (it may still cross a narrow channel if the far side is dry). Returns the dash time to use.
func dash_time_to_shore(from: Vector2, offset: Vector2, full_time: float) -> float:
	var off := ground_check if ground_check.is_valid() else water_check
	if not off.is_valid() or offset.length() < 1.0:
		return full_time
	var feet := from + Vector2(0, 14)
	if off.call(feet) or not off.call(feet + offset):
		return full_time
	var step := offset.normalized() * 12.0
	var reach := offset.length()
	var d := reach
	while d > 0.0 and off.call(feet + offset.normalized() * d):
		d -= step.length()
	d -= DASH_SHORE_MARGIN   # stop a little short of the edge, not on it
	return full_time * maxf(d, 0.0) / reach

func _over_water(pos: Vector2) -> bool:
	return water_check.is_valid() and water_check.call(to_global(pos - position) + Vector2(0, 14))

## The closest spot to `pos` (searched in rings, always in the same order) that is not inside a solid. Never trades dry land
## for water: a spot over water is only taken if `pos` itself was already over water. Returns `pos` if it is already free.
func free_spot(pos: Vector2) -> Vector2:
	if not _blocked_at(pos):
		return pos
	var wet := _over_water(pos)
	for ring in range(1, 17):
		var r := ring * 12.0
		for k in 16:
			var c := pos + Vector2.from_angle(k * TAU / 16.0 + ring * 0.4) * r
			if not _blocked_at(c) and (wet or not _over_water(c)):
				return c
	return pos

## Teleports toward `dest` (Shadow Step): stops at a hard wall on the way, never lands in a rock, and prefers dry ground.
func blink_to(dest: Vector2) -> void:
	position = blink_target(dest)
	reset_physics_interpolation()
	net_pos = position
	velocity = Vector2.ZERO
	knock = Vector2.ZERO

## Where a blink toward `dest` would land (stopped by hard walls, walked back off water, out of rocks), without moving.
## Spells that do something where he lands (Six Seven!) ask this so every peer uses the same spot.
func blink_target(dest: Vector2) -> Vector2:
	var target := dest
	if is_inside_tree():
		var q := PhysicsRayQueryParameters2D.create(global_position, dest, WALL_MASK)
		var hit := get_world_2d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			target = hit.position - (dest - global_position).normalized() * 24.0
	var back := (position - target).normalized() * 16.0   # over water but we started on land: walk back toward where we were
	var tries := 0
	while _over_water(target) and not _over_water(position) and tries < 40 and target.distance_to(position) > 16.0:
		target += back
		tries += 1
	return free_spot(target)


@rpc("authority", "call_local", "reliable")
func _net_repel(path: NodePath) -> void:
	var foe := get_node_or_null(path) as Player
	if foe and evolved("pas_bulwark"):
		Spell.shove(foe, global_position.direction_to(foe.global_position) * 320)
		ImpactFx.ring(get_parent(), global_position, EVO.ICE, 66)

@rpc("authority", "call_local", "reliable")
func _net_mine(at: Vector2) -> void:
	if evolved("pas_hellwalker"):
		EVO.pulse(self, at, 98, 0.65, 8, EVO.FIRE, "slow")

func _start_dash(move: Vector2) -> void:
	if evolved("pas_hellwalker"):
		_net_mine.rpc(global_position)
	dash_charges -= 1
	cancel_charge()   # the dash is the escape: it drops a drawn bow
	if dash_recharge <= 0.0:
		dash_recharge = DASH_RECHARGE
	_cast_time = 0.0  # dash cancels the cast lock
	_clear_judgement_art()
	Sfx.play("dash", global_position)
	_dash_vec = move if move != Vector2.ZERO else aim_dir
	_dash_time = dash_time_to_shore(global_position, _dash_vec * DASH_SPEED * DASH_TIME, DASH_TIME)
	_leap_settle_time = 0.0
	_dash_speed = DASH_SPEED
	_ghost = true
	collision_mask = WALL_MASK   # rocks are passable for the dash; the room walls still hold
	_iframes = maxf(_iframes, DASH_TIME + 0.05)
	SheetFrames.play_once(get_parent(), global_position + Vector2(0, 20), SheetFrames.FX + "AoE/IceAoE/", 0, 30.0, 0.18).modulate = Color(1, 1, 1, 0.6)
	var smoke := SheetFrames.play_once(get_parent(), global_position + Vector2(0, 6), SheetFrames.FX + "Effects/Dash/", 0, 40.0, 0.55)
	smoke.rotation = _dash_vec.angle()   # the puff streams out along the dash
	smoke.offset = Vector2(180, 0)       # from where the dash began
	smoke.modulate = Color(1, 1, 1, 0.75)

## True while an attack button is held or the cast anim is still playing (no gap between rapid taps).
func _firing() -> bool:
	if _cast_time > 0.0 or _queued >= 0:
		return true
	if _puppet:
		return false
	for i in SLOTS.size():
		if _held(i):
			return true
	return false

## True while a held basic attack is still walking toward a foe it cannot reach yet. Like Dota's attack order, nothing
## is swung or fired until the foe is in reach (a foe already lockable by the cursor or aim cone still counts as in reach).
func _chase_pending() -> bool:
	if not is_instance_valid(_chase) or _chase.down:
		return false
	var spell := spell_in(0)
	return ((_chase.global_position - global_position) / spell.range_projection()).length() > spell.reach()

## Hold-and-release (Power Shot). Owner only. Holding builds `charge` (faster standing still with Steady Aim), the aim
## stays free the whole time (puppets see it through the synced aim_dir and charge_show), and letting go, or holding to
## the spell's max_hold, sends the cast with power = charge / charge_time. A stun or a dash drops the draw (no cooldown).
func _tick_charge(delta: float) -> bool:
	if _charge_slot < 0:
		return false
	var spell := spell_in(_charge_slot)
	if spell == null or spell.charge_time() <= 0.0 or buffed("chicken"):
		cancel_charge()
		return false
	_charge += delta * draw_rate()
	_charge_held += delta
	apply_slow(DRAW_SLOW, 0.1)
	var was_full := charge_show >= 1.0
	charge_show = clampf(_charge / spell.charge_time(), 0.01, 1.0)
	if charge_show >= 1.0 and not was_full and is_local(self):
		Sfx.play("pickup", global_position, -4.0, 1.4)   # full draw: the ding that says let go
	var release: bool = (not _held(_charge_slot)) if ai == null else (charge_show >= 1.0 or not ai.held[_charge_slot])
	if release or _charge_held >= spell.max_hold():
		var slot := _charge_slot
		var p := charge_show
		cancel_charge()
		_net_cast.rpc(slot, spell.aim(self, aim_dir), aim_pos, randi(), NodePath(), p)
	return true

# --- kit statuses -------------------------------------------------------------------------------------------

## Why a hit from `attacker` would not land on this player, checked before any damage maths: "miss" (the attacker is
## in a foe's Smoke Screen and swung blind; rolled here, once, on the victim's peer), "immune" (Guardian Angel, Blade
## Fury), "parry" (a Riposte stance), or "" (it lands). A burn tick only stops on "immune".
func hit_blocked(attacker: Node, reflected := false) -> String:
	if not _burning and not reflected and attacker is Player and attacker != self and attacker.smoked() and randf() < SMOKE_MISS:
		return "miss"
	if _angel_left > 0.0 or _spin_left > 0.0 or _lives_guard > 0.0:
		return "immune"
	if _parry_left > 0.0 and not _burning and not reflected:
		return "parry"
	return ""

## Our hit landed on `amount`. Owner of the attacker only (see take_damage): banks the ult and heals for any lifesteal
## (Paladin Hammer, Guardian Angel).
func on_hit_landed(amount: int) -> void:
	dealt += maxi(amount, 0)
	charge_ult(amount)
	if hero == null or down or amount <= 0:
		return
	var steal := hero.lifesteal + (ANGEL_STEAL if _angel_left > 0.0 else 0.0)
	if steal > 0 and evolved("pas_vampire") and hp >= max_hp:
		var stored := shield_hp if buffed("shield") else 0
		if stored < 8:
			EVO.guard(self, mini(8, stored + maxi(1, roundi(amount * hero.lifesteal))), 3.0)
	if steal > 0.0 and hp < max_hp:
		heal(maxi(roundi(amount * steal), 1))
		if hero.lifesteal > 0.0 and is_inside_tree():
			SheetFrames.play_once(self, Vector2(0, -76), HammerThrow.SPARK_PATH, 1, 5.0, 1.2).z_index = 1
		if online and is_inside_tree():
			_net_hp.rpc(hp)

## Kindling: `n` more Burn stacks (capped), lit by `by`. Victim's owner only (take_damage).
func add_burn(n: int, by: Node) -> void:
	if down:
		return
	if burn == 0:
		_burn_tick = BURN_TICK
		_burn_decay = BURN_DECAY
	burn = mini(burn + n, BURN_MAX)
	_burn_by = by

func _tick_burn(delta: float) -> void:
	if burn <= 0 or down:
		return
	_burn_tick -= delta
	if _burn_tick <= 0.0:
		_burn_tick += _burn_by.camp_burn_interval() if is_instance_valid(_burn_by) and _burn_by is Player else BURN_TICK
		_burning = true
		take_damage(burn, global_position, true, _burn_by if is_instance_valid(_burn_by) else null)
		_burning = false
	_burn_decay -= delta
	if _burn_decay <= 0.0:
		_burn_decay += BURN_DECAY
		burn = maxi(burn - 1, 0)

## The timed kit statuses, ticked on every peer (they were all started by a cast that ran everywhere).
func _tick_status(delta: float) -> void:
	if camp_match:
		_draft_silence_left = maxf(_draft_silence_left - delta, 0.0)
		draft_hold_left = maxf(draft_hold_left - delta, 0.0)
		_draft_tether.tick(delta)
	mods.tick(delta)
	_stalk_cd = maxf(_stalk_cd - delta, 0.0)
	_shown_left = maxf(_shown_left - delta, 0.0)
	_ambush_left = maxf(_ambush_left - delta, 0.0)
	_lives_cd = maxf(_lives_cd - delta, 0.0)
	_wave_cd = maxf(_wave_cd - delta, 0.0)
	if _parry_left > 0.0 and owns():
		apply_slow(0.5, 0.1)   # braced: a slow shuffle

func guardian(secs: float) -> void:
	mods.add("angel", secs)
	if secs > 0.0 and is_inside_tree():
		GuardianAngel.show_mantle(self, secs)

func parry(secs: float) -> void:
	mods.add("parry", secs)

func spin(secs: float) -> void:
	mods.add("spin", secs)
	mods.remove("frozen")   # a freeze that landed the same frame as the cast does not survive it (a stunned player cannot cast at all)

func empower(secs: float) -> void:
	mods.add("empowered", secs)

func root(secs: float) -> void:
	mods.add("rooted", secs)

func rooted() -> bool:
	return _rooted_left > 0.0

## Smoke Screen keeps these up while you stand in it (refreshing, like a slow).
func veil(secs: float) -> void:
	mods.add("veiled", secs)

func veiled() -> bool:
	return _veiled_left > 0.0 and _revealed_left <= 0.0

## Stalk (Rogue passive): faded right now (out of combat long enough, not revealed by a Lightning Bolt).
func stalking() -> bool:
	return hero != null and hero.stalk and not down and _stalk_cd <= 0.0 and _revealed_left <= 0.0

## The current stab was started out of the fade: it counts as from behind (HeroBasic sweep).
func ambushing() -> bool:
	return _ambush_left > 0.0

## Breaks the fade: an attack or a hit puts the Rogue back in the open for STALK_DELAY. Runs on every peer.
func break_stalk() -> void:
	_stalk_cd = STALK_DELAY - 0.15 * camp_bonus(2)

## True when `viewer` cannot see (or lock onto) this player: a Smoke Screen veil, or a Stalk fade and the viewer is
## farther than STALK_SEEN. Allies always see each other.
func hidden_from(viewer: Node2D) -> bool:
	if viewer is Player and viewer != self and team >= 0 and viewer.team == team:
		return false
	if FogOverlay.fogged(viewer, self):
		return true    # Fog: too far to see
	if viewer is Player and viewer != self and viewer.sees_hidden(self):
		return false   # Darkvision
	if veiled():
		return true
	if viewer != null and in_reeds() and _shown_left <= 0.0 and viewer.global_position.distance_to(global_position) > Terrain.REEDS_SEEN:
		return true
	return stalking() and viewer != null and viewer.global_position.distance_to(global_position) > STALK_SEEN

func _target_in_fog(target: Node2D) -> bool:
	return FogOverlay.fogged(self, target) or (target is Dummy and target.hidden_from(self))

## How visible a faded Rogue is to this screen's player: 0 far away, a shimmer (0.35) once inside STALK_SEEN.
func _stalk_alpha() -> float:
	var me: Player = null
	for n in get_tree().get_nodes_in_group("players"):
		if is_local(n):
			me = n
			break
	if me == null or me == self or (team >= 0 and me.team == team):
		return 1.0
	var d := me.global_position.distance_to(global_position)
	return clampf((STALK_SEEN + STALK_FADE - d) / STALK_FADE, 0.0, 1.0) * 0.35

## Focus Fire: auto-fire the basic at `t` for `secs` (FocusFire.RATE x faster, FocusFire.DAMAGE_MULT per arrow).
func focus_fire_on(t: Node2D, secs: float) -> void:
	_ff_target = t
	mods.add("focus", secs)

func focus_firing() -> bool:
	return _ff_left > 0.0 and is_instance_valid(_ff_target)

## Owner only: while focusing, the basic fires at the target by itself whenever it is ready and the target is in reach.
## Returns true if it fired this frame.
func _try_focus_fire() -> bool:
	if not focus_firing() or _ff_target.down or spells.is_empty() or cooldowns[0] > 0.0 or (weapon_active(0) and not camp_match):
		return false
	if ai and _ff_target is Player and not ai.can_see_foe(_ff_target):
		return false
	var b := spell_in(0)
	var reach: float = b.max_range if b is FsWeapon else b.reach()
	if global_position.distance_to(_ff_target.global_position) > reach + 40.0:
		return false   # out of range: the fire pauses until it is back in reach
	var dir := (_ff_target.global_position - global_position).normalized()
	_net_cast.rpc(WEAPON_CAST if b is FsWeapon else 0, dir, _ff_target.global_position, randi(), _ff_target.get_path(), 1.0)
	return true

## Lightning Bolt: seen through any Smoke Screen for `secs`.
func reveal(secs: float) -> void:
	mods.add("revealed", secs)

func smoke(secs: float) -> void:
	mods.add("smoked", secs)

func smoked() -> bool:
	return _smoked_left > 0.0

func guarded() -> bool:
	return _angel_left > 0.0

func parrying() -> bool:
	return _parry_left > 0.0

func spinning() -> bool:
	return _spin_left > 0.0

## Tumble: true (and spent) if the next basic is empowered. Called by the basic's cast on every peer, so all agree.
func consume_empower() -> bool:
	if _empowered_left <= 0.0:
		return false
	_empowered_left = 0.0
	return true

## Riposte: the victim's owner (this Shade) counters `attacker`: blinks next to it if it is close enough, and every
## peer applies a guaranteed crit from the basic. Out of reach, the hit is still cancelled.
func _riposte(attacker: Player) -> void:
	if global_position.distance_to(attacker.global_position) > RIPOSTE_RANGE:
		return
	var side := (global_position - attacker.global_position).normalized()
	blink_to(attacker.global_position + (side if side != Vector2.ZERO else Vector2.LEFT) * 56.0)
	aim_dir = (attacker.global_position - global_position).normalized()
	_net_riposte.rpc(attacker.get_path())

@rpc("authority", "call_local", "reliable")
func _net_riposte(target_path: NodePath) -> void:
	var t := get_node_or_null(target_path) as Node2D
	if t == null or spells.is_empty():
		return
	Sfx.play("swing", global_position, 3.0, 0.6)
	SheetFrames.play_once(get_parent(), t.global_position + Vector2(0, 10), SheetFrames.FX + "AoE/SwordAoE/", 0, 30.0, 0.3)
	if t.has_method("float_text"):
		ImpactFx.crit(t, Color(0.7, 0.95, 1.0))
	t.take_damage(roundi(spells[0].damage * RIPOSTE_CRIT), global_position, false, self)
	var b := spells[0] as HeroBasic
	if b:
		b.prime_focus(t)   # Focus: the counter leaves you one hit from the next crit

func _draw_statuses() -> void:
	var font := ThemeDB.fallback_font
	if ai and PlaySettings.bot_debug:   # playtest: what the bot is doing right now
		var label: String = ai.state_name()
		draw_string_outline(font, Vector2(-100, -112), label, HORIZONTAL_ALIGNMENT_CENTER, 200, 14, 4, Color.BLACK)
		draw_string(font, Vector2(-100, -112), label, HORIZONTAL_ALIGNMENT_CENTER, 200, 14, BotBrain.STATE_COLORS[ai.state])
	if burn > 0:   # flames over the head and the stack count
		var col := Color(1.0, 0.45 + 0.03 * (BURN_MAX - burn), 0.1)
		var flicker := int(Time.get_ticks_msec() / 1000.0 * FirePx.STEP)
		for i in mini(burn, 6):   # pixel flames, one per stack (up to 6), on the kit's art grid
			FirePx.frame(self, "kindle", (flicker + i * 5) % FirePx.frames("kindle"), Vector2(roundf((-15.0 + i * 6.0) / FirePx.PX), roundf(-66.0 / FirePx.PX)))
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.015)
	if _parry_left > 0.0:   # a bright arc in front: hit me now and regret it
		draw_arc(Vector2(0, -10), 40.0, aim_dir.angle() - 1.1, aim_dir.angle() + 1.1, 16, Color(0.75, 0.95, 1.0, 0.6 + 0.4 * pulse), 5.0)
	if _spin_left > 0.0:
		var a := Time.get_ticks_msec() * 0.03
		for k in 3:
			var ang := a + k * TAU / 3.0
			draw_arc(Vector2(0, 0), 110.0, ang, ang + 1.2, 12, Color(0.3, 1.0, 0.55, 0.55), 6.0)
	if _empowered_left > 0.0:
		draw_arc(Vector2(0, 14), 30.0, 0.0, TAU, 20, Color(1.0, 0.85, 0.3, 0.5 + 0.5 * pulse), 3.0)
	_draw_cc_marks(pulse)

## What a status looks like on the body, so it reads without any words (stun stars: OverheadHpBar, above the sprite): an ice shell,
## chains at rooted feet, a clock face for stopped time, a cracked red ring when Off-Balance, streaks behind a Launch.
func _draw_cc_marks(pulse: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	if frozen():   # an ice shell
		var shell := PackedVector2Array([Vector2(-26, 16), Vector2(-30, -20), Vector2(-14, -58), Vector2(8, -62), Vector2(28, -28), Vector2(26, 16)])
		draw_colored_polygon(shell, Color(0.6, 0.9, 1.0, 0.28))
		draw_polyline(shell + PackedVector2Array([shell[0]]), Color(0.85, 0.97, 1.0, 0.85), 2.0)
		draw_line(Vector2(-14, -40), Vector2(-4, -20), Color(1, 1, 1, 0.7), 2.0)
	if time_stopped():   # a clock face with a stuck hand
		draw_arc(Vector2(0, -24), 46.0, 0.0, TAU, 32, Color(0.75, 0.6, 1.0, 0.6), 3.0)
		for k in 12:
			var a := k * TAU / 12.0
			draw_line(Vector2(0, -24) + Vector2(cos(a), sin(a)) * 40.0, Vector2(0, -24) + Vector2(cos(a), sin(a)) * 46.0, Color(0.85, 0.75, 1.0, 0.8), 2.0)
		draw_line(Vector2(0, -24), Vector2(0, -24) + Vector2(cos(-1.2), sin(-1.2)) * 32.0, Color(0.9, 0.8, 1.0), 3.0)
	if rooted() and not vanished():   # chain links round the feet
		for k in 8:
			var a := k * TAU / 8.0 + 0.2
			draw_arc(Vector2(cos(a) * 26.0, 14.0 + sin(a) * 12.0), 6.0, 0.0, TAU, 10, Color(0.75, 0.7, 0.6, 0.9), 2.5)
	if off_balance():   # cracked red ring: one shove from the water
		var r := 34.0 + 3.0 * pulse
		for k in 6:
			var a := k * TAU / 6.0 + t * 0.6
			draw_arc(Vector2(0, 14), r, a, a + 0.8, 8, Color(1.0, 0.3, 0.25, 0.6 + 0.4 * pulse), 4.0)
	if _launch_fx > 0.0:   # speed streaks trailing a Launch
		var k := _launch_fx / 0.5
		var back := -_launch_dir
		var side := _launch_dir.orthogonal()
		for i in 4:
			var o := side * (i - 1.5) * 12.0 + Vector2(0, -24)
			draw_line(o + back * 20.0, o + back * (60.0 + 50.0 * k), Color(1, 1, 1, 0.75 * k), 3.0)

## Drop and event reads on every screen: the channel ring, the shield, Warcry, Blademail's spikes.
func _draw_drop_states() -> void:
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.015)
	if channeling > 0.0:   # taking a drop: a white ring fills clockwise round the feet, so everyone knows to come stop it
		draw_arc(Vector2(0, 14), 34.0, 0.0, TAU, 32, Color(1, 1, 1, 0.25), 5.0)
		draw_arc(Vector2(0, 14), 34.0, -PI / 2.0, -PI / 2.0 + TAU * channeling, 32, Color(1, 1, 1, 0.95), 5.0)
	if shield_hp > 0 and buffed("shield"):   # a white bubble; its alpha is what is left
		var k := float(shield_hp) / PvpPickup.SHIELD_HP
		draw_circle(Vector2(0, -20), 44.0, Color(0.9, 0.95, 1.0, 0.08 + 0.12 * k))
		draw_arc(Vector2(0, -20), 44.0 + 2.0 * pulse, 0.0, TAU, 32, Color(0.92, 0.96, 1.0, 0.35 + 0.55 * k), 3.0)
	if buffed("warcry"):   # red-orange glow and a shove arrow the way you face
		draw_circle(Vector2(0, 14), 36.0 + 4.0 * pulse, Color(1.0, 0.4, 0.2, 0.18 + 0.1 * pulse))
		var tip := Vector2(0, 14) + aim_dir * 50.0
		var side := aim_dir.orthogonal() * 9.0
		draw_colored_polygon(PackedVector2Array([tip, tip - aim_dir * 16.0 + side, tip - aim_dir * 16.0 - side]), Color(1.0, 0.5, 0.25, 0.75))
	if MatchEvent.is_on(MatchEvent.BLADEMAIL):   # thin spiked ring: every hit on this one bites back
		var c := MatchEvent.color(MatchEvent.BLADEMAIL)
		for i in 10:
			var a := TAU * i / 10.0 + Time.get_ticks_msec() * 0.0006
			var base := Vector2(0, 14) + Vector2(cos(a), sin(a) * 0.55) * 30.0
			draw_line(base, base + Vector2(cos(a), sin(a) * 0.55) * 7.0, Color(c, 0.7), 2.0)

## How fast a draw fills: STEADY_RATE standing still with Steady Aim (Ranger passive), else 1.
func draw_rate() -> float:
	return STEADY_RATE if hero and hero.steady_aim and velocity.length() < 12.0 else 1.0

## The kit's hold-and-release spell (the one charge_show belongs to), or null.
func charge_spell() -> Spell:
	for sp in spells:
		if sp and sp.charge_time() > 0.0:
			return sp
	return null

## Drops a draw without casting (a stun, a dash, death).
func cancel_charge() -> void:
	_charge_slot = -1
	_charge = 0.0
	_charge_held = 0.0
	charge_show = 0.0

func _try_cast() -> void:
	if peaceful or draft_hold_left > 0:
		return
	if _chat_locked():
		if _charge_slot >= 0:
			cancel_charge()
		return
	if buffed("chicken") or _spin_left > 0.0 or _hex_left > 0.0 or _vanish_left > 0.0:
		return   # a chicken cannot cast; Blade Fury is the attack while it spins
	if _tick_charge(get_physics_process_delta_time()):
		return   # the bow is drawn: nothing else goes out until it is loosed
	_try_focus_fire()   # Focus Fire: the basic goes by itself; the other buttons still work
	for i in SLOTS.size():
		if i > 0 and _draft_silence_left > 0:
			continue
		if ai == null and i < spells.size() and not _on_ui(i) and Input.is_action_just_pressed(_p + SLOTS[i]):
			if i == ULT_SLOT and ult_ready() and not spells[i].can_cast(self, aim_pos):
				note("Nobody in reach", Color(0.8, 0.8, 0.8), 16)   # the charge is kept
			elif i == ULT_SLOT and not ult_ready():
				refused.emit(i)
			elif cooldowns[i] > 0.0:
				_queued = i
				_queued_time = BUFFER_TIME
				if cooldowns[i] > BUFFER_TIME:
					refused.emit(i)   # too long to wait for: this press is lost
	for i in SLOTS.size():
		if i > 0 and _draft_silence_left > 0:
			continue
		var spell := spell_in(i)
		if i == ULT_SLOT and (not ult_ready() or spell == null or not spell.can_cast(self, aim_pos)):
			continue
		if spell and cooldowns[i] <= 0.0 and (_queued == i or _held(i)):
			var foe := spell.target(self, aim_pos, aim_dir)   # lock-on: the cast goes for this foe on every peer
			if foe == null and i == 0 and is_instance_valid(_chase) and not _chase.down and not _chase_pending():
				foe = _chase   # the foe a held attack walked up to, even if the cursor has left it
			# Out of reach: the attack still goes, at full range toward the cursor (holding keeps walking you closer).
			# No target: the attack goes where you aim, a free swing or shot at the ground. The visible whiff is the
			# feedback that teaches new players to aim at someone; lock-on only assists.
			_queued = -1
			if spell.charge_time() > 0.0 and not weapon_active(i):   # hold-and-release: start drawing, the cast goes out on release
				_charge_slot = i
				_charge = 0.0
				_charge_held = 0.0
				charge_show = 0.01
				Sfx.play("swing", global_position, -6.0, 0.7)
				return
			var dir := (foe.global_position - global_position).normalized() if foe else spell.aim(self, aim_dir)
			_net_cast.rpc(i + (WEAPON_CAST if weapon_active(i) else 0), dir, aim_pos, randi(), foe.get_path() if foe else NodePath(), 1.0)
			return

## Runs on every peer (offline: just here), so every screen gets the same projectiles / sweeps / explosions.
## Damage still only lands on the victim's own peer (see take_damage).
@rpc("authority", "call_local", "reliable")
func _net_cast(slot: int, dir: Vector2, pos: Vector2, seed_value: int, lock_path := NodePath(), cast_power := 1.0) -> void:
	_shown_left = Terrain.REVEAL   # swinging out of the reeds gives you away
	var weapon: FsWeapon = null
	if slot >= WEAPON_CAST:   # the Friendslop weapon held in slot - WEAPON_CAST
		slot -= WEAPON_CAST
		weapon = weapons[slot]
	if weapon == null and slot >= spells.size():
		return
	var spell: Spell = weapon if weapon != null else spells[slot]
	if slot == ULT_SLOT:
		ult_charge = 0.0
		_ult_lock = spell.ult_lock()   # nothing charges the next ult until this one is over (its own ticks never pay for it)
		if is_local(self):
			Sfx.play("ult", global_position, -2.0)
			if hero != null:
				var info := ArenaUi.skill_info(hero, 3)
				ult_cast.emit(info[0], info[1])
	if slot == 0 and camp_match:
		camp_swings += 1
		if not weapon and evolved("bonk"):
			bonk_swings += 1
			if bonk_swings % 3 == 0:
				BreakerWave.spawn(self, dir, 6, false)
		if camp_swings % 3 == 0 and evolved("pas_static"):
			var first := EVO.arc(self, global_position, null, 270, 3)
			if is_instance_valid(first):
				EVO.arc(self, first.global_position, first, 210, 3)
	if slot == 0 and stalking():
		if evolved("pas_stalk"):
			EVO.dart(self, global_position, dir, 9, 400, EVO.VOID_TINT, 1)
		_ambush_left = AMBUSH_TIME   # the opener out of the fade is a backstab
	if slot == 0 and (weapon == null or camp_match) and wave_ready():
		_wave_cd = WAVE_CD - 0.75 * camp_bonus(2)
		BreakerWave.spawn(self, dir)
		if evolved("pas_tide"):
			BreakerWave.spawn(self, -dir, 9, false)
	break_stalk()
	rng.seed = seed_value
	_cast_facing = Vector2.ZERO
	_knight_sweep = null
	_clear_judgement_art()
	spell.lock = null if lock_path.is_empty() else get_node_or_null(lock_path) as Node2D   # node paths match on every peer
	if hero and hero.id in ["chaoslord", "knight", "rogue"] and weapon == null:
		var cast_direction := Stillwake.spot(global_position, pos) - global_position if spell is Stillwake else dir
		if spell is SmokeScreen:
			cast_direction = SmokeScreen.spot(global_position, pos) - global_position
		elif spell is ReboundShield and is_instance_valid(spell.lock):
			cast_direction = spell.lock.global_position - global_position
		elif spell is Judgement:
			cast_direction = pos - global_position
		_face_cast(cast_direction)
	spell.power = cast_power
	if camp_match and slot in [1, ULT_SLOT]:
		var column := 3 if slot == ULT_SLOT else 1
		if camp_levels[column] == 3:
			EVO.release(self, camp_kit[column], dir, pos, cast_power, spell.lock)
	var cd := weapon.cast_camp(self, dir, pos) if camp_match and weapon != null else spell.cast(self, dir, pos)
	spell.lock = null
	spell.power = 1.0
	if weapon != null:
		cd *= cooldown_mult
		weapon.uses -= 1
		if weapon.uses <= 0:
			weapons[slot] = saved_weapon
			saved_weapon = null
			note("%s empty" % weapon.display_name, Color(0.8, 0.8, 0.8))
	if slot == 0 and weapon == null and _overclock_left > 0.0:
		cd *= 0.5   # Connection Lost: overclocked
	if slot == 0 and weapon == null and _ff_left > 0.0:
		cd /= FocusFire.RATE   # Focus Fire: the bow sings
	if slot == 0 and weapon != null and camp_match:
		if focus_firing():
			cd /= 1.65
		elif _overclock_left > 0.0:
			cd /= 1.5
	if camp_match and slot == 1:
		cd *= 1.0 - 0.08 * camp_bonus(1)
	elif camp_match and slot == 0 and (not weapon or weapon.display_name != "Golden Bonk"):
		cd *= 1.0 - 0.075 * camp_bonus(0)
	cooldowns[slot] = cd
	cooldown_max[slot] = cd
	_cast_time = clampf(cd, 0.25, SWING_TIME)  # cover fast-attack cooldowns so tapping never unlocks movement
	if ai:
		ai.on_spell_cast(slot)
	_play_cast(slot, spell)

## The cast lock and its animation last this long at most, so the blade comes down when the hit lands
## (0.1 s windup + 0.12 s active) and you are free to move again right after.
const SWING_TIME := 0.3

## The cast sound, held back by spell.sfx_delay so a melee whoosh lands with the blade, not a tenth of a second before it.
func _cast_sound(spell: Spell) -> void:
	var sound := spell.sfx
	var body := spell.sfx_body
	var vol := spell.cast_vol
	var pitch := spell.cast_pitch
	var delay := spell.sfx_delay
	if delay <= 0.0:
		Sfx.play_layered(sound, body, global_position, vol, pitch)
		return
	await get_tree().create_timer(delay).timeout
	if is_inside_tree() and not down:
		Sfx.play_layered(sound, body, global_position, vol, pitch)

## Alternates basic casts and stretches the chosen animation to fill the cast lock.
func _play_cast(slot: int, spell: Spell) -> void:
	_cast_sound(spell)
	var anim := "cast"
	var frames := _sprite.sprite_frames
	if slot == 0 and is_instance_valid(_knight_sweep) and frames.has_animation(_knight_sweep.pose):
		anim = _knight_sweep.pose
	elif slot == 0 and frames.has_animation("cast2"):
		_swing = not _swing
		anim = "cast2" if _swing else "cast"
	elif slot == 1 and frames.has_animation("skill") and (not hero or hero.id != "knight" or spell is ReboundShield):
		anim = "skill"
	elif slot == ULT_SLOT and frames.has_animation("ult") and (not hero or hero.id != "knight" or spell is Judgement):
		anim = "ult"
	if anim == "cast" and slot >= 1 and hero and is_inside_tree():   # the default skill or ult ring
		var flash := CastFlash.new()
		flash.color = hero.basic_color
		flash.big = slot == ULT_SLOT
		flash.position = position
		flash.z_index = 2
		get_parent().add_child(flash)
	_sprite.speed_scale = frames.get_frame_count(anim) / frames.get_animation_speed(anim) / _cast_time
	_sprite.play(anim)
	if is_instance_valid(_judgement_art) and anim == "ult":
		_sprite.pause()
		_show_judgement_pose(0.0)
	elif is_instance_valid(_knight_sweep) and anim == _knight_sweep.pose:
		_sprite.pause()
		_sprite.set_frame_and_progress(0, 0.0)

func _show_judgement_pose(age: float) -> void:
	if _sprite.animation != &"ult":
		return
	_sprite.set_frame_and_progress(Judgement.pose_at(age), 0.0)
	_set_judgement_height(Judgement.height_at(age))

func _set_judgement_height(height: float) -> void:
	if _judgement_height == height:
		return
	_sprite.position.y += _judgement_height - height
	_judgement_height = height
	var material := _sprite.material as ShaderMaterial
	material.set_shader_parameter("lift", smoothstep(0.0, 14.0, height))
	queue_redraw()

func _clear_judgement_art() -> void:
	_judgement_art = null
	_set_judgement_height(0.0)

## The cast flash (see _play_cast): one expanding ring for a skill, a ring and a glow for an ult.
class CastFlash extends Node2D:
	const LIFE := 0.35
	var color := Color.WHITE
	var big := false
	var _age := 0.0

	func _process(delta: float) -> void:
		_age += delta
		if _age >= LIFE:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var k := _age / LIFE
		var r := (70.0 if big else 42.0) * (0.45 + 0.75 * k)
		var at := Vector2(0, 14)
		if big:
			draw_circle(at, r * 0.85, Color(color, 0.28 * (1.0 - k)))
		draw_arc(at, r, 0.0, TAU, 36, Color(color.lightened(0.3), 1.0 - k), 5.0 * (1.0 - k) + 1.0)

## Locomotion sheets by where the legs go, a quarter turn at a time clockwise from the aim (screen y points down,
## so clockwise of the facing is the hero's right).
const RUN_ANIMS := ["run", "strafe_r", "run_back", "strafe_l"]
const RUN_SHEETS := {"run": "Run.png", "strafe_r": "StrafeRight.png", "run_back": "RunBackwards.png", "strafe_l": "StrafeLeft.png"}

## Facing for the sprite and launch art only. Aim input is free to move during recovery.
func _face_cast(direction: Vector2) -> void:
	if direction.is_zero_approx() or not is_instance_valid(_sprite):
		return
	_cast_facing = direction.normalized()
	_face_angle = direction.angle()
	SheetFrames.face(_sprite, _dirs, _cast_facing, true)

## Always turns toward the aim (aim_dir is replicated, so puppets and bots show the same facing); the legs pick
## run / strafe / backpedal from the move direction relative to it, so walking away from the cursor never moonwalks.
## The turn is visual only: aim_dir, and so every hit, changes at once.
func _animate(move: Vector2) -> void:
	if is_instance_valid(_judgement_art) or (_cast_time > 0.0 and _cast_facing != Vector2.ZERO):
		return
	var turn := CAST_TURN_SPEED if _cast_time > 0.0 else TURN_SPEED
	_face_angle = rotate_toward(_face_angle, aim_dir.angle(), turn * get_physics_process_delta_time())
	SheetFrames.face(_sprite, _dirs, Vector2.from_angle(_face_angle))
	if _cast_time > 0.0:
		return
	var dt := get_physics_process_delta_time()
	if velocity.length() > ROLL_SPEED and _sprite.sprite_frames.has_animation("roll"):   # dashing or launched: tumble
		if _sprite.animation != "roll":
			_sprite.play("roll")
		_body_hold = 0.12
		return
	if _body_hold > 0.0:   # let the roll or the flinch finish its beat
		_body_hold -= dt
		return
	_sprite.speed_scale = 1.0
	var anim := "idle" if move == Vector2.ZERO else _run_anim(move)
	if _sprite.animation == anim:
		return
	if anim != "idle" and _sprite.animation in RUN_ANIMS:   # same 15-frame stride: keep the step, only swap the sheet
		var fr := _sprite.frame
		var prog := _sprite.frame_progress
		_sprite.play(anim)
		_sprite.set_frame_and_progress(fr, prog)
	else:
		_sprite.play(anim)

func _run_anim(move: Vector2) -> String:
	var rel := angle_difference(aim_dir.angle(), move.angle())
	var cur := RUN_ANIMS.find(_sprite.animation)
	if cur >= 0 and absf(angle_difference(cur * PI / 2.0, rel)) < PI / 4.0 + SheetFrames.FACE_HYSTERESIS:
		return _sprite.animation   # still near the current sheet's quarter: no flip-flop on a diagonal
	var anim: String = RUN_ANIMS[wrapi(roundi(rel / (PI / 2.0)), 0, 4)]
	return anim if _sprite.sprite_frames.has_animation(anim) else "run"

## Only the player's own peer applies damage; everyone else's copy of the same hit is a no-op (victim-side hits).
## Returns true when the hit landed (on other peers: when it looks like it did), so stuns and pulls skip a dodged hit.
## `cause` names the death in the kill feed when this hit kills ("" = "hit" from a player, "bomb" otherwise; an
## Explosion passes its own; "reflect" = Blademail, which also skips every attacker-side effect so it never chains).
func take_damage(amount: int, from_pos: Vector2, silent := false, attacker: Node = null, cause := "", impact_power := 0.0) -> bool:
	if down:
		return false
	if camp_match and cause == "draft_hp_cost":
		if owns():
			_net_hp.rpc(maxi(1, hp - amount))
		return true
	if not silent:
		_shown_left = Terrain.REVEAL
	if attacker is Player and attacker != self and (pvp_off or truce or (team >= 0 and attacker.team == team and not friendly_fire)):
		return false
	var purify_impact := cause == PURIFY_IMPACT
	var custom_impact := cause if has_custom_impact(cause) else ""
	var shared_impact := not purify_impact and custom_impact == ""
	if not shared_impact:
		cause = ""   # use ordinary kill attribution for attacks with custom impact art
	var reflected := cause == "reflect"
	if not owns():
		# Our own hit on somebody else's player: show the impact now instead of waiting for their peer's reply.
		# ponytail: predicted, so it also fires when their i-frames ate the hit; replicate _iframes if that reads wrong.
		if not silent and is_local(attacker):
			_punch = 1.0
			_flash()
			hit_fx(self, amount, true, false, false, attacker, shared_impact, (global_position - from_pos).normalized(), not is_hunfx_impact(custom_impact))
		if attacker is Player and attacker != self and attacker.owns() and not reflected:
			attacker.on_hit_landed(amount)   # predicted like the impact above: the attacker's peer is the only one that banks it
			_reflect(attacker, amount)
		return true
	if _iframes > 0.0 and not _burning and not reflected:   # i-frames stop hits, not a burn already lit or a reflection
		return false
	match hit_blocked(attacker, reflected):
		"miss":   # Smoke Screen: the attacker swings blind
			return false
		"immune":   # Guardian Angel / Blade Fury: nothing gets through
			if not silent:
				_flash_tint(Color(1.6, 1.5, 0.9))   # a golden glint: it bounced off
			return false
		"parry":   # Riposte: the hit is cancelled, a player who struck us is countered
			_parry_left = 0.0
			Sfx.play("swing", global_position, 0.0, 1.5)
			ImpactFx.ring(get_parent(), global_position + Vector2(0, 14), Color(0.7, 0.95, 1.0), 60.0)
			if attacker is Player and attacker != self:
				_riposte(attacker)
			return false
	if camp_match and attacker is Player and not reflected and not silent:
		amount = maxi(roundi(amount * attacker.draft_outgoing_multiplier()), 1)
	if attacker is Player and attacker.buffed("damage") and not reflected:   # victim-side hit: read the attacker's copy of the buff
		amount *= 2
	if hero and hero.front_mult < 1.0 and not shield_out and faces(from_pos) and not reflected:   # Bulwark: the shield takes the front
		var blocked := amount - roundi(amount * hero.front_mult)
		amount -= blocked
		if blocked > 0 and evolved("pas_bulwark") and attacker is Player and attacker != self and global_position.distance_to(attacker.global_position) < 155:
			_net_repel.rpc(attacker.get_path())
		if blocked >= 3:
			ImpactFx.sparks(get_parent(), global_position + Vector2(0, -14) + (from_pos - global_position).normalized() * 18.0, (from_pos - global_position).normalized(), Color(0.7, 0.85, 1.0))   # sparks off the shield
	if attacker is Player and attacker != self and attacker.hero and attacker.hero.static_field > 0.0 and not _burning and not reflected:
		amount += roundi(hp * attacker.hero.static_field)   # Static Field (Sorcerer): a slice of what you have left
	if hero and hero.taken_mult != 1.0:   # Glass Cannon (Scout) takes more
		amount = maxi(roundi(amount * hero.taken_mult), 1)
	if attacker is Player and attacker != self and attacker.weakened() and not reflected:   # Keel Slam
		amount = roundi(amount * WEAK_MULT)
	if _brace_left > 0.0:   # Ebb & Flow
		amount = roundi(amount * BRACE_MULT)
	amount = form_damage(roundi(amount * RuleSet.current.damage))
	break_channel()   # any hit drops a drop channel
	if draft_shell_hp > 0 and amount > 0:
		var spent := mini(draft_shell_hp, amount)
		draft_shell_hp -= spent
		amount -= spent
		if amount == 0:
			return true
	if shield_hp > 0 and buffed("shield") and amount > 0:   # Shield drop: the bubble eats it first
		var absorbed := mini(shield_hp, amount)
		shield_hp -= absorbed
		amount -= absorbed
		_hit_number(absorbed, Color(0.75, 0.85, 1.0))   # a pale number: the bubble took it
		if shield_hp <= 0:
			buffs.erase("shield")
		if amount <= 0:
			_flash()
			return true   # the hit landed (a stun or pull still takes), it just did not hurt
	if attacker is Player and attacker != self and attacker.owns() and not reflected:
		attacker.on_hit_landed(amount)   # attacker and victim simulated on the same peer (a bot, offline co-op)
	if attacker is Player and attacker != self and attacker.hero and attacker.hero.kindling and not _burning and not reflected:
		if burn >= 3 and attacker.evolved("pas_kindling"):
			burn = 0
			amount += 9
			ImpactFx.ring(get_parent(), global_position, EVO.FIRE, 74)
		else:
			add_burn(1, attacker)   # Kindling: every Mage hit stacks another Burn
	charge_ult(amount * ULT_TAKEN * (hero.ult_taken_mult if hero else 1.0))
	var saved := false
	if amount >= hp and lives_ready():   # 67 Lives: the killing blow leaves him at 67 instead
		saved = true
		amount = maxi(hp - mini(LIVES_HP, max_hp), 0)
		_lives_cd = LIVES_CD
		_lives_guard = LIVES_GUARD
		float_text("67 LIVES!", hero.basic_color, 26)
		Sfx.play("crown", global_position, 0.0, 1.4)
	hp = maxi(hp - amount, 0)
	if saved:
		hp = mini(LIVES_HP, max_hp)
	if amount > 0:
		break_stalk()
	if attacker is Player:
		last_hit_peer = attacker.peer_id
		last_hit_msec = Time.get_ticks_msec()
	if not silent:   # rapid-tick hits (an ember field's burn) neither stagger nor grant i-frames
		if not reflected and attacker != self and amount > 0:
			_add_stagger()
		if not purify_impact:
			_iframes = ONLINE_HIT_IFRAMES if online else 0.7
		# Purify tracks one contact per sweep. It flinches without pushing foes past the returning ring.
		knock = Vector2.ZERO if basic_hit or purify_impact else (global_position - from_pos).normalized() * knock_for(amount) * form_knock(attacker)
		var slow: Array = HIT_SLOW_HEAVY if amount > KNOCK_LIGHT_DMG else HIT_SLOW_LIGHT
		apply_slow(slow[0], slow[1])
		_punch = 1.0
		if custom_impact != "" and amount > 0:
			var impact_direction := (global_position - from_pos).normalized()
			if online:
				_net_custom_impact.rpc(custom_impact, impact_direction, impact_power)
			else:
				_net_custom_impact(custom_impact, impact_direction, impact_power)
		if hp > 0 or not online:   # an online kill gets its bigger impact from _net_died, on every peer
			hit_fx(self, amount, is_local(self) or is_local(attacker), hp == 0, is_local(self), attacker, shared_impact, (global_position - from_pos).normalized(), not is_hunfx_impact(custom_impact))
	if reflected:   # Blademail: a grey number and a tink, so the attacker reads what just bit him
		_hit_number(amount, MatchEvent.color(MatchEvent.BLADEMAIL))
		Sfx.play("hit", global_position, -10.0, 1.7)
	else:
		_hit_number(amount)
	_flash()
	hp_changed.emit(hp, max_hp)
	if not reflected and attacker is Player and attacker != self and attacker.owns():
		_reflect(attacker, amount)
	if not online:
		if hp == 0:
			_die()
		return true
	if hp == 0:
		if cause == "":
			cause = "hit" if attacker is Player else ("creep" if attacker is Enemy else "bomb")   # no attacker = an ownerless Explosion (the hot potato)
		_net_died.rpc(attacker.peer_id if attacker is Player else 0, cause, custom_impact != "" and not silent)
	else:
		_net_hp.rpc(hp)
	return true

## Blademail (match event): the attacker takes REFLECT of what it just dealt us. Runs on the attacker's own peer (the one
## that just called our take_damage), never for a burn tick, never for a reflection.
func _reflect(attacker: Player, amount: int) -> void:
	if not MatchEvent.is_on(MatchEvent.BLADEMAIL) or _burning or amount <= 0 or attacker.down:
		return
	attacker.take_damage(maxi(roundi(amount * MatchEvent.REFLECT), 1), global_position, true, self, "reflect")

func _flash_tint(c: Color) -> void:
	_sprite.modulate = c
	create_tween().tween_property(_sprite, "modulate", Color.WHITE, 0.2)

## A flinch on a hit taken while not mid-attack (every peer: it rides the hit flash).
func _flinch() -> void:
	if down or _cast_time > 0.0 or _sprite.animation == "roll" or not _sprite.sprite_frames.has_animation("hurt"):
		return
	_sprite.play("hurt")
	_body_hold = 0.28

func _flash() -> void:
	_flinch()
	_sprite.modulate = Color(2.5, 1.1, 1.1)   # overbright, so it reads as an impact and not just a tint
	create_tween().tween_property(_sprite, "modulate", Color.WHITE, 0.2)

## The damage number: pops big and settles, then floats off. Heavier hits are bigger and hotter.
func _hit_number(amount: int, color := Color.TRANSPARENT) -> void:
	pop_number(self, Vector2(0, -26), amount, color)

## A chunky pixel damage number at `host` + `offset`: pops big, settles, drifts up and stays about a second. Heavy hits
## are bigger and redder. `follow` false leaves it in the world (a creep that dies takes its number with it otherwise).
static func pop_number(host: Node2D, offset: Vector2, amount: int, color := Color.TRANSPARENT, follow := true) -> void:
	if host == null or not host.is_inside_tree() or amount <= 0:
		return
	var w := clampf(amount / 40.0, 0.0, 1.0)
	if color == Color.TRANSPARENT:
		color = Color(1.0, 0.97, 0.85).lerp(Color(1.0, 0.3, 0.2), w)
	var l := world_text(str(amount), 22 + roundi(18 * w), 6, preload("res://scripts/ui/chita_theme.gd").DISPLAY)
	l.modulate = color
	l.z_index = 100
	var side := 1.0 if randf() < 0.5 else -1.0   # beside the body, clear of the badges and the name over the head
	l.position = Vector2(side * randf_range(22.0, 40.0), randf_range(-8.0, 8.0)) + offset + (Vector2.ZERO if follow else host.position)
	l.scale = Vector2.ONE * 2.0
	(host if follow else host.get_parent()).add_child(l)
	var t := l.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	t.tween_property(l, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(l, "position", l.position + Vector2(side * 10.0, -44.0), 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "modulate:a", 0.0, 0.3)
	t.tween_callback(l.queue_free)

func _die() -> void:
	draft_shell_hp = 0
	draft_hold_left = 0
	draft_hold_move = ""
	_clear_judgement_art()
	down = true
	cancel_charge()
	if ai:
		ai.reset_intent()
	stop_channel()
	shield_hp = 0
	queue_redraw()
	buffs.clear()
	if not no_respawn and not camp_match:
		clear_weapons()
		clear_passive()
		clear_drop_ult()
	velocity = Vector2.ZERO
	if _sprite.sprite_frames.has_animation("die"):   # the pack's fall; it holds on its last frame until the respawn
		_sprite.modulate = Color(0.75, 0.75, 0.8)
		_sprite.rotation = 0.0
		_sprite.play("die")
	else:   # painted units have no death sheet: knocked flat
		_sprite.modulate = Color(0.5, 0.5, 0.6, 0.6)
		_sprite.rotation = PI / 2.0   # the owner stops calling _apply_look while down, so set the knocked-flat pose here too
		_sprite.play("idle")
	downed.emit()

@rpc("authority", "call_remote", "reliable")
func _net_hp(value: int) -> void:
	if value < hp:   # a heal must not flash red
		break_stalk()
		_flash()
		_hit_number(hp - value)
		if Time.get_ticks_msec() - hit_sound_msec > 500:   # a bystander's peer: nothing predicted this hit, so the sound is due now
			hit_sound(self, hp - value)
	var gained := value - hp
	hp = value
	hp_changed.emit(hp, max_hp)
	if gained > 0:
		healed.emit(gained)

static func has_custom_impact(kind: String) -> bool:
	return ChaosFx.is_impact(kind) or KnightFx.is_impact(kind) or kind in [HeroBasic.RANGER_HIT, HeroBasic.RANGER_POWER_HIT, HeroBasic.ROGUE_STAB_HIT, HeroBasic.ROGUE_RUSH_HIT, LightningBolt.IMPACT, ChainLightning.IMPACT, Thunderstorm.IMPACT] or kind in FirePx.IMPACTS or kind == HammerThrow.IMPACT or ShadeHunFx.is_impact(kind)

## Impacts drawn by hun0fx (Knight, Mage, Rogue, Ranger): the old spark debris that every shared hit adds is dropped for them.
static func is_hunfx_impact(kind: String) -> bool:
	return kind != "" and (KnightFx.is_impact(kind) or kind in FirePx.IMPACTS or kind in [HeroBasic.ROGUE_STAB_HIT, HeroBasic.ROGUE_RUSH_HIT, HeroBasic.RANGER_HIT, HeroBasic.RANGER_POWER_HIT, HammerThrow.IMPACT, PURIFY_IMPACT, LightningBolt.IMPACT, ChainLightning.IMPACT, Thunderstorm.IMPACT] or ShadeHunFx.is_impact(kind))

static func play_custom_impact(victim: Node2D, kind: String, direction: Vector2, power: float) -> void:
	if kind == HammerThrow.IMPACT:
		HammerThrow.PaladinHunFx.hammer_hit(victim.get_parent(), victim.global_position + Vector2(0, -26))
	elif ShadeHunFx.is_impact(kind):
		ShadeHunFx.hit(victim.get_parent(), victim.global_position + Vector2(0, -16), 1.3 if kind == ShadeHunFx.CRIT_HIT else (0.7 if kind == ShadeHunFx.RING_HIT else 1.0), kind != ShadeHunFx.RING_HIT)
	elif kind in [HeroBasic.RANGER_HIT, HeroBasic.RANGER_POWER_HIT]:
		RangerHunFx.hit(victim.get_parent(), victim.global_position + Vector2(0, -14), 1.0 if kind == HeroBasic.RANGER_POWER_HIT else 0.0)
	elif KnightFx.is_impact(kind):
		KnightFx.victim_impact(victim, kind, direction)
	elif ChaosFx.is_impact(kind):
		ChaosFx.victim_impact(victim, kind, direction, power)
	elif kind in [HeroBasic.ROGUE_STAB_HIT, HeroBasic.ROGUE_RUSH_HIT]:
		HeroBasic.rogue_impact(victim, direction, kind == HeroBasic.ROGUE_RUSH_HIT)
	elif kind in [LightningBolt.IMPACT, ChainLightning.IMPACT, Thunderstorm.IMPACT]:
		LightningBolt.victim_impact(victim, kind == ChainLightning.IMPACT)
	elif kind in FirePx.IMPACTS:
		FireFx.victim_impact(victim, kind)

@rpc("authority", "call_local", "reliable")
func _net_custom_impact(kind: String, direction: Vector2, power: float) -> void:
	play_custom_impact(self, kind, direction, power)

@rpc("authority", "call_local", "reliable")
func _net_died(killer_peer: int, cause: String, custom_impact := false) -> void:
	hp = 0
	hp_changed.emit(hp, max_hp)
	Sfx.play("death", global_position)
	_sink = SINK_TIME if cause == "fall" else 0.0   # a drowned player stays under until the respawn
	_die()
	if cause != "fall":   # everyone sees the burst; only the killer and the victim feel the shake and the freeze
		hit_fx(self, 99, is_local(self) or (cause == "hit" and killer_peer == Net.local_id()), true, is_local(self), null, not custom_impact)
	fragged.emit(self, killer_peer, cause)
	if killer_peer != 0 and killer_peer != peer_id and is_inside_tree():   # Fiend's Toll
		for n in get_tree().get_nodes_in_group("players"):
			if n.peer_id == killer_peer and n.hero and n.hero.fiend_toll and not n.down:
				n.grant_toll()
	if owns() and not no_respawn:
		get_tree().create_timer(RESPAWN_TIME).timeout.connect(_respawn)

func _respawn() -> void:
	if is_inside_tree() and not no_respawn:
		_net_respawn.rpc(respawn_point.call() if respawn_point.is_valid() else position, respawn_hp)

@rpc("authority", "call_local", "reliable")
func _net_respawn(pos: Vector2, hp_fraction := 1.0) -> void:
	position = pos
	reset_physics_interpolation()
	net_pos = pos
	knock = Vector2.ZERO
	_dash_time = 0.0
	_leap_settle_time = 0.0
	_slows.clear()
	_slow_left = 0.0
	_slow_mult = 1.0
	mods.clear()
	_phase_left = 0.0
	_clear_judgement_art()
	_stride_last = Vector2.INF
	if _ghost:
		_end_ghost()
	revive(hp_fraction)
	Sfx.play("respawn", pos)
	_iframes = 2.0

func revive(hp_fraction := 0.5) -> void:
	down = false
	queue_redraw()
	_sink = 0.0
	last_hit_peer = 0
	hp = maxi(int(max_hp * hp_fraction), 1)
	_iframes = 1.5
	_sprite.modulate = Color.WHITE
	hp_changed.emit(hp, max_hp)

func heal(amount: int) -> void:
	if down:
		return
	var before := hp
	hp = mini(hp + amount, max_hp)
	hp_changed.emit(hp, max_hp)
	if hp > before:
		healed.emit(hp - before)
