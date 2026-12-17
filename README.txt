Dark Fantasy RPG v0.14 — new hero "Iron Vanguard" (Meshy model, Mixamo-style 65-bone rig)
Import the ZIP in Godot 4.7 as a new project and run main.tscn.

assets/hero.glb  - hero mesh, textures, sword (right hand), potion (left hand) and 9 clips:
                   idle, walk, run, slash1-3, heavy, drink, death.
                   Mixamo "Sword and Shield" clips retargeted offline onto the hero skeleton
                   by matching bone directions from the T-pose (see ANIMATION_SOURCES.json).
cloth_sim.gd     - real-time verlet cloth: red cape (9x12) and two front flaps (3x7),
                   pinned to Spine2/shoulders/hips, collides with body capsules and the floor.
                   Driven by player.gd every frame; HUD line 4 shows cloth status.
assets/cape.png  - ragged red cloth texture (alpha scissor, double-sided material).

Controls: joystick (small tilt = walk, full = run), УДАР (3-hit combo), ТЯЖ. УДАР (lunge),
ЗЕЛЬЕ (drink, +35 HP), СМЕРТЬ / ВСТАТЬ (test death: falls, drops the sword, lies; tap again to stand).
Keyboard: WASD, Space, H, Q, E (death toggle), Z zoom, P pixels.

Not tested inside Godot in the build environment: check on the phone, especially the cape.
Cape tuning lives at the top of cloth_sim.gd (DRAG, ITERATIONS, capsule radii).

v0.14: round shield on the left forearm (cape collides with it, hidden only while drinking),
БЛОК button (key B), attacks while walking/running (legs keep walk/run, upper body attacks).

v0.14: hell colosseum (assets/arena.glb): lava moat, skulls, bones, crowd of lesser demons,
three caves (west, east, north) with bridges, council balcony with three winged demons and the
overlord on a tower above them. Waves of demons (assets/demon.glb, procedural, Mixamo skeleton)
run out of the caves and fight: mob.gd (AI), main.gd (waves), player.gd (strikes, damage, block).
Death -> ВСТАТЬ repeats the wave. Lava animation: lava.gdshader.

v0.15: Riftfiend mob (assets/fiend.glb, Meshy model on the Mixamo skeleton): runs on all fours
(Mixamo "Running Crawl"), pounces from 2.4-4.2 m (Mixamo "Jump Attack", lowered arc), swipes up
close; idle, hit and death are generated from the crawl pose. About a third of each wave.

v0.16: performance pass (no omni lights, no shadows from scenery, glow off, 3D at 65 % resolution,
single-sided props, hit flash overlay only while flashing); faster demons; stick: inner ring walks,
outer ring runs; moving/attacking/blocking cancels the potion before it is swallowed.

v0.17: Voidhorn caster (assets/caster.glb, Mixamo "Pro Magic Pack"): keeps 5-9 m from the hero,
backs off and strafes, throws slow purple fireballs (fireball.gd) that the shield blocks. From wave 2.

v0.18: procedural demons removed (mobs: Riftfiend + Voidhorn; council: Voidhorn casters, overlord
tinted red). Settings panel (НАСТРОЙКИ): immortality, auto-fight, auto-move, demon limit on/off,
game speed x1.0/x1.25/x1.5 (default x1.25), +10 demons. Hero flinches only when standing still.

v0.20: loot. Every demon drops gold (more on later waves); 18 % also drop a bag (grey/blue/yellow/
orange by rarity, with a light beam). Loot imp companion (pet.gd, assets/pet.glb, scaled to 0.56):
follows the hero, runs to the nearest drop, picks it up instantly into the bag; never fights,
demons ignore it. HUD shows gold and bag counts by rarity.

v0.21: real textures (assets/tex, CC0): floor = Poly Haven red sandstone tiles with the glowing
cracks/sigil as an overlay (floor.gdshader); walls = Poly Haven castle wall; tier tops/bridges =
ambientCG Rock030; thrones = Rock022; lava = ambientCG Lava005, flowing (lava.gdshader).

v0.22: Meshy demon thrones (assets/throne.glb, 2M -> 16.7K tris, texture rebaked to a 2K atlas, red veins glow) for the council and the overlord; old box thrones removed.

v0.23: sharper picture (render scale 0.85 + setting "Чёткость картинки" 0.65/0.85/1.0, mipmaps + anisotropic filtering on all arena textures); Meshy skull braziers (assets/brazier.glb, 4.6M -> 11.8K tris) on the wall top.

v0.24: fix - a demon hit while still in its tunnel switched to CHASE without ever being marked inside, so casters backed out through the walls onto the stands; the hero (auto-move) got stuck at a gate and loot dropped out of reach of the imp. Tunnel demons now ignore hits until inside, loot always lands inside the arena, auto-move only targets demons inside, imp clamps its goal.

v0.25: Meshy infernal arches over the three cave gates (arch.glb, 2.9M -> 24K tris) and chained demon pillars on the far wall top (pillar.glb, 2.1M -> 13K tris).

v0.26: darker arena (neutral ambient/sun, darker floor and walls); attack button no longer stacks swings (tap only chains in the 2nd half of a swing, queued swing dropped if nothing in reach); hero runs through demons (no hero push in mob._separate); Meshy skull piles at the gates and two winged demon statues beside the council.

v0.27: minimal see-through HUD (info panel, death/get-up, potion, zoom and pixel buttons removed; only joystick, УДАР, ТЯЖ. УДАР, БЛОК, НАСТРОЙКИ; FPS shown in the settings title); hero gets up by himself 3.5 s after dying.

v0.28: Meshy imp spectators (imp.glb 1.35K tris, 385 seats, one MultiMesh, crowd.gdshader bounce/sway/arm pump; setting "Зрители" выкл/мало/средне/много, default 200); floor cracks removed, sigil deep red; releasing the stick mid-swing finishes the swing standing; bigger touch areas and smaller stick dead zone; one-finger drag on free screen orbits the camera (double tap resets), joystick follows the camera; new attacks: slash4 low sweep, slash5 kick (standing combo of 5), heavy2 jumping chop, heavy3 leap (picked when the target is 2.6-4.6 m away).

v0.29: fix "Could not resolve external class" - crowd_data.gd is now a RefCounted script with a static get_data() instead of a const array.

v0.30: fix purple puffs in the arena centre - fireballs (and loot) are positioned before add_child, so their world-space particles no longer start at (0,0,0).

v0.31: Diablo-style progression. items.gd (8 slots, 4 rarities, 14 affixes, upgrades +1..+5, enchant, salvage), progress.gd (level/xp, 5 points per level into Str/Dex/Vit/Int, gold, materials, 40-slot bag, save to user://save.json), menus.gd (Hero: gear + attributes; Blacksmith: upgrade + salvage; Enchantress), camp.gd (camp at x=90 with anvil, enchant altar, portal arch). Flow: start in camp -> portal -> waves; after a wave choose next/camp (auto next after 20 s); death wakes you in the camp. Combat uses gear stats (weapon damage, crit, armour, dodge, regen, leech, magic resist), damage numbers. HUD: HP/XP bars, ГЕРОЙ button, loot notices. emulate_mouse_from_touch=true for menu buttons; HUD ignores emulated mouse.

v0.32: camp NPCs - demon blacksmith (smith.glb: Meshy+Mixamo, helper-bone weights folded, cross-limb weight bleed cleaned, procedural hammering loop + hammer prop) behind the anvil; enchantress (enchantress.glb: legs/hips frozen so the dress stays whole, fingers frozen, arm raises damped for the wide sleeves; idle + 2 casts from the Pro Magic Pack, casts every 6-10 s and when you open her menu).

v0.33: hero screen restyled after the inventory mock-up (assets/ui: bronze frame corners, demon crest, close button, stat icons, slot silhouettes, cell frame, tabs, backdrop; 20 sword icons from the icon sheets picked by rarity). 10 gear slots like the mock-up: helm, chest, gloves, ring, weapon | amulet, shoulders, belt, boots, shield (trousers from old saves become shoulders; jewelry has no armour but one extra affix). Item details open as a popup. Blacksmith/enchantress use the same icon cells.

v0.34: menu frame ornaments cut out cleanly (dark backgrounds masked, mirrored corners), smaller corners and crest, wider margins so nothing covers the title, stats or resources.

v0.35: 8 armour sets (items.gd SETS: Lion Heart, Abyss Flame, Void Whisper, Cursed Grove, Eternal Ice, Council Regalia, Beast Hide, Blood Ruby) over 9 slots, bonuses at 3/6/9 pieces; new rarity 4 "Комплект" (green, ~4% of bag drops); 180 gear icons from the icon sheets (assets/ui/gear), non-set items use the remaining pictures; set info in item details and on the hero screen. Crimson Hellqueen (hellqueen.glb: wings bound to the back, only tight arm skin follows the arms) sits in the middle council seat.

v0.36: relic set "Доспех Падшего Владыки" (rarity 5 Реликвия, red): 10 pieces incl. the sword, bonuses at 3/6/10, ~0.6% of bag drops from wave 5; icons cut from the set sheet (gear/*_fallen.png). Sets now carry their own slot list and tiers.

v0.37: blacksmith and enchantress windows are the painted panels (assets/ui/panel_smith.png, panel_ench.png) with items, text and hit areas laid over the painted cells, bars, resource boxes and buttons (layout table L in menus.gd, image pixels); 8 items per page with arrows. HUD uses the new sheets: round attack/heavy/block/settings/hero buttons, ornate HP and XP bars, lava/iron buttons for camp actions and the wave choice. Resource and action icons saved for later (res_*, ic_*).

v0.38: painted panels toned down (glow and lava darkened, hues kept red), button captions on dark pills, item properties over two lines, costs/yields shown next to gold and each material.

v0.39: regular gear uses the new painted icon sheets (assets/ui/gear2, 110 icons: 20 weapons incl. axes/maces/daggers, 10 per armour slot), plainer pictures for lower rarities. Old pixel sword icons and unused old gear pictures removed; sets keep their pictures until new set sheets arrive.

v0.40: the weapon in the hero hand matches the equipped icon: sword, axe, mace, dagger, cleaver, hammer or scythe (built from simple parts under the Sword node, glowing edge for lava/void/ice/blood weapons); item text names the weapon type.

v0.41: dash (button » above block, Shift on keyboard): ~4 m in 0.22 s in stick direction, no damage while dashing, cancels the current swing/potion, 3 s cooldown shown on the button. Set icons replaced by the new painted set sheets (gear/<slot>_<set>.png); sets now have 10 pieces incl. the sword, bonuses at 3/6/9; new set "Ярость Солнечного Льва"; set swords glow in their colour. Old numbered set icons removed.

v0.42: global balance. Gear: flat values (weapon, armour, health, regen, leech) grow 12%/item level, attributes +0.5/level, percent affixes capped. Enemies: health x1.15 and damage x1.13 per wave, armour reference x1.13. Hero: base health (60+3*Vit) x1.09/level, Str +0.5% damage, Int regen = 0.04% max health per point; XP to level 50*1.2^(L-1), XP and gold per kill x1.12/wave; set regen/leech scale with level. Costs: upgrade 20*(n+1)*1.12^(ilvl-1) gold, enchant 35*(n+1)*... Drops improve with the wave (legendary up to 5%, sets up to 7%, relic from wave 8). Waves 4+2(n-1) demons, max 30. Wooden barrels in the camp.

v0.43: endgame. Story bosses every 10th wave (5 named bosses, then "Древний ..."): x22 health, x2.2 damage, giant, no stagger, summon two helpers every 8-11 s, casters throw three orbs; boss bar on top; guaranteed legendary/set + 2 rares + x8 gold; wave 50 boss = story done. The Abyss (second portal in the camp, opens after the wave 10 boss): endless levels of 20 demons + a boss, power = wave 10+2*level, depth record. Skills (button next to block, E): Whirlwind, Blood Harvest, Fire Wave, Frost Nova, Executioner Leap, unlocked at levels 1/3/6/10/15, picked in Hero > Умения. Legendary aspects (8): every legendary/relic has one; salvaging teaches it to the codex (Hero > Материалы); the enchantress "Аспекты" tab imprints a known aspect on any non-set item.

v0.44: progress marks itself dirty on xp, gold and drops and saves 2 s later, or at once when the app is paused/loses focus/closes (progress runs while paused). One salvage routine (_break_down: materials + learn aspect) for manual, bulk and full-bag salvage. main._collect_leftover_loot() runs at the start of every wave and on the way to the camp, before the wave number changes. HUD reset_input() clears touches and the stick when a menu or settings opens and when the app loses focus.

v0.45: two builds to test. Set mechanics at 3 pieces: Eternal Ice = shatter (heavy blow on a frozen demon: x2 damage + shards 60% in 3 m; bosses freeze for 40% of the time, so a frost-block opens a short window), Abyss Flame = the Fire Wave detonates the burning trail left by the Fire Trail dash (each patch 120% in 2.5 m, trail lasts 4 s). Camp armoury (rack by the campfire): one tap cycles own gear -> Ice Guardian (5 frost pieces, frost-block gloves, thorns weapon, Frost Nova) -> Ash Raider (5 flame pieces, fire-trail gloves, skill-power weapon, Fire Wave) -> own gear back; kits are made at your best wave and cannot be swapped piece by piece.

v0.46: hunt loop. 4 unique items with a fixed effect and rolled strength (quality %): Последний довод (shield, Привратник: perfect block marks the attacker / the boss for 2-3.5 s, a heavy blow on the mark deals x2), Угли скитальца (boots, Колдун: Fire Wave detonates the dash trail, 100-160% per patch), Ответный клинок (weapon, Пожиратель: heavy blow 30-60% faster for 2 s after a block), Хватка поджигателя (gloves, Архимаг: a detonation hitting 3+ demons refunds 1-2 s of dash). Boss altar in the camp: rematch any beaten story boss (6 helpers + boss, power = max(its wave, best-5)); every win = a trophy, 35% a unique of that boss; 5 trophies = a unique of your choice. Waves/Abyss give smith materials (per kill and per clear; Abyss records time per level); boss hunts give uniques. Arsenal: two saved loadouts "Зачистка"/"Босс" (gear + skill), worn with one tap, protected from bulk salvage; test kits moved here.

v0.47: reasons to come back. Council bargains after a boss wave (story/Abyss): Queen (2 waves, every potion drunk = +20% demon damage; survive = pick 1 of 3 legendary rings), Beast (a champion x6 health joins the next wave; kill = trophy + 3 steel + 1 ash), Trickster (a chest now, or two previewed chests to pick from after the next wave). Personal hunt: mark a unique or a no-potion boss challenge as your goal at the boss altar; the goal shows in the camp, the best no-potion attempt (boss health left) is remembered. Trickster vault: rare key drop (0.6% from wave 3), opened at the altar: 3 chests, 3 fleeing key imps, 60 s. Trophy hall: 5 braziers by the near wall light on the first win over each story boss (records skill, sets, best time); 3 perfect blocks in a winning fight turn the flame violet. "ПРОДОЛЖИТЬ ПОЗЖЕ" after a cleared fight saves the run (mode, next wave, bargain) and offers to resume at the next launch.

v0.48: 16 new affixes. Pace: attack speed, single-target damage, finisher damage, reach, swing width, skill radius, dash cooldown, cooldown refund per target. Defence/control: counter speed, moving while blocking, freeze duration, perfect-block window (perfect block = hit within 0.45 s of raising the shield; only perfect blocks trigger counters, marks, freezes and barrier), barrier strength (perfect block = shield of max-health %), interrupt resistance (heavy wind-ups can now be broken; bosses always break them), stagger (boss poise bar under its health, full = 2.5 s stun), bleed (normal hits stack bleeding, 3 s). Weapon character: dagger fast/light, sword even, axe/mace/hammer slow/heavy (equal damage per second); attack animations speed up with it. Uniques: Зеркало Пустоты (shield, Архимаг: perfect block returns the orb), Хватка пепла (gloves, Колдун: finisher drags demons to the target), Последняя капля (ring, Палач: Harvest drinks all bleeding at once). Bag: sort by power/type/newest, "мощь" score, comparison lines (hit damage, swing time, health, armour, dash, crit) green/red, a short story on every item. Camp chest (100 slots), trophy hall pedestal now opens its screen.

v0.49: Aspect hunt: every aspect has one rolling number (e.g. Chain Lightning 10-20%), the Codex keeps the best one salvaged; bag cells show orange ◆ (new for Codex) or green ◆+ (improves Codex), popup says "Улучшит Кодекс: 12 → 18"; tap an aspect in the Codex tab to hunt it (35% of legendaries roll it, goal shown on HUD, ends at max). Aspects lean to a home slot. New aspects: Зеркало Пустоты, Хватка пепла (were uniques; old items convert at max), Раскол. Same aspect twice = only the strongest, duplicate marked. Runes (Skills tab): condition Страж/Странник/Жатва fills a charge (one action = one charge), effect Приговор/Эхо/Притяжение spends it; blue ring on the button that spends it. Start with Страж+Приговор, bosses drop the rest (50%). Gems: ruby/emerald/sapphire/amethyst, 3 qualities, bonus depends on weapon/armour/jewellery; drops after waves, abyss, bosses; "◆ КАМНИ" button at smith and enchantress: add socket, insert, extract whole, combine 3→1; salvage returns stones.

v0.50: Readable workshops instead of the painted smith/enchantress panels. Layout: items left (list position kept), chosen item + result right, price and one main button at the bottom; the chosen item stays when switching operations. Smith: Улучшить (step +N→+N+1, every line old→new, hero change if worn, exact "Не хватает" or "Предел"), Разобрать (materials, Codex change, stones back, what is lost, loadout warning, bulk salvage with count + confirm), Гнездо. Enchantress: Изменить свойство (pick the line, what you pay for, old next to options with hero change, keep-old always), Нанести аспект (now vs new, loss of old aspect, set items explained, duplicates), Камни (pick socket and stone, effect in this socket first, other sockets folded, replacement loss, free extraction, 3→1). Item window: compare-first (set bonus off/on, aspects/uniques lost/gained, properties gained/lost, combat numbers e.g. time between blows, all stats on one tap), main losses repeated next to НАДЕТЬ. "?" help cards on operations and complex properties (with your hero numbers). Runes: "1. Как набрать заряд" / "2. Что произойдёт" + one sentence. Joystick reset on menu close. Saves and formulas unchanged.
v0.51: fix menus.gd:836 (rune button type error).
v0.52: player.gd typed loops over demons (fix "Cannot infer the type of off").
v0.53: the 3D world is not drawn while a menu is open (menus are opaque); weapon model rebuilt only when it changes.
v0.54: scythe rebuilt (long haft, wide hooked blade); XP as a thin strip at the bottom, level next to health; goal text between health and settings (2 lines max); skill name on two lines; Diablo-like item card (item power, value ranges [min – max] for every property), adjectives agree with nouns; full character sheet (Атака/Защита/Поддержка/Действуют); codex and skills tabs scroll, no overlaps; bosses: 2-column buttons, rune sources; help cards fit their text.
v0.55: icons for skills (HUD button + list), runes, gems (12), Привратник portrait; resource icons in menu headers. Frost nova and Echo are recoloured fire icons for now.
v0.56: real Ice Nova and Echo icons, 6 workshop operation icons, 11 aspect icons (codex, enchantress, item cards), portraits for all 5 bosses.
v0.57: auto-move no longer walks to the centre when there are no demons (camp); bulk salvage by ticked qualities (saved) with confirm; button pictures are fixed-size children (no shrinking when chosen/pressed); big centre notice for a new or stronger aspect (menus and HUD).
v0.58: item lock (padlock on the cell; button in the item window and at the smith); locked items are skipped by single and bulk salvage.
v0.59: camp rebuilt: tiled plaza and paved paths to every station with kerb stones, glowing cracks and rubble, a jagged wall (uneven blocks, merlons, buttresses with iron spikes) on a rock island in a lava sea with cliffs around; hell sky (dark red horizon) instead of a flat background everywhere.
v0.60: arena: glowing judgement sigil in the floor (flares when the Council calls a wave), lava sea with spires and a far cliff ring outside the stands, falling ash and embers; camp under-light removed (performance).
v0.61: real fire: animated 16-frame flame tongues, glow halo, embers and thin smoke (fire_fx.gd) for all braziers, forge and campfire; camp sparks are soft dots instead of squares.
v0.62: arena caves are real tunnels (rough walls, roof, lava seam, torch, red glow, closed dark end; the flat orange card is hidden); camp: hero collides with props, enchantress orb removed, the winged statue now stands at the boss altar instead of the skull heap.
v0.63: 7 demon variants from the existing models (colour, glow, behaviour), unlocked by wave and introduced on first sight: pack imps (3+, small fast fiends), ash hound (explodes after death, hurts demons too), ice caster (slows; perfect block freezes it), armoured hound (front shrugs off normal slashes), blink caster (teleports away), toxic hound (poison pools), summoner (raises pack imps).
v0.64: camp: Meshy blacksmith stall behind the smith, Hellforge anvil on a stump, the witch shop counter with the enchantress behind it (all solid).
v0.65: stall, witch counter and hellforge anvil re-imported at full quality: original geometry (5.6-6.2k tris), original Meshy textures (2048), normal maps and metal/roughness maps.
v0.66: texture audit: smith/enchantress/Hellqueen textures 2048 (were 1024); statue, pillar, brazier rebaked at 2048, imp at 1024 (were 1024/512); barrel rebuilt from the original low-poly OBJ with its 2K PBR maps; arena/camp floor and wall textures 2048 from the 4K sources (were 1024).
v0.67: performance: crowd spacing uses a 1 m grid rebuilt once per frame (each demon checks only nearby cells); the camp sleeps and is hidden during fights, the arena sleeps in the camp; gold piles are one shared merged mesh, loot materials and glow are shared; tall beams only for legendary/set/relic drops.
v0.68: hero animations from the Universal Animation Library (Quaternius, CC0), retargeted to the hero skeleton: dash is a forward roll; hit reactions depend on where the blow came from (chest/head/stomach from the front, left/right shoulder from the side); two deaths (random); celebration after a boss falls (any input cancels).
v0.69: enchantress shopkeeper animations from the UAL library: counter idle, showing wares, handing an item across when you come up, angry when you swing a weapon at her counter; her own legs and dress are kept so the dress hangs right.
v0.70: casters got two spells from the UAL library (aimed one-hand shot, two-hand volley with two orbs); new setting "Управление: ДЖОЙСТИК / КАСАНИЕ": tap the floor to run there (hold and drag to steer), tap a demon to run up and fight it, nearby demons are fought automatically; second finger turns the camera; saved.
v0.71: tap control: drag in the top strip of the screen to turn the camera (double tap there resets it); faint hint line shows the strip.

v0.72: no more than 5 shooting demons (casters and their variants) alive at once; extra spawns
become fiends (main.gd MAX_RANGED). Bow: 20% of dropped weapons are bows (items.gd BOW_CHANCE,
icons assets/ui/gear2/bow_00..03.png), one magic bow is given once in the bag. 16 painted bow icons (bow_00..15, items.gd BOW_LOOK/BOW_POOL).
Normal attack = arrow (arrow.gd, hits the first demon, crit/leech/bleed through hit_mob),
heavy = charged piercing arrow + two side arrows. Bow model is procedural, held in the left
hand (shield hidden), string follows the right hand while drawing. New hero clips bow_shot /
bow_heavy authored by /tools/bow_anim.py. Auto-fight and tap control keep 7-11 m distance.

v0.74: Malgarot, Lord of the Shattered Inferno (malgarot.gd, assets/malgarot.glb, Meshy model on the
Mixamo skeleton, clips from the Mixamo packs + UAL kneel/tired/death; build: /tools/build_boss.py).
Replaces "Палач Совета" as the 5th boss (wave 50; "Пробный вызов" at the boss altar before that).
Phases at 65% / 25% health, heat gauge under the boss bar (each ability adds heat; at 100%: heat blast
+ kneel in phases 1-2, "Гибель мира" with safe islands in phase 3, then 4.5-5.5 s exhausted, +30% damage).
Abilities: swipe L/R, combo, stomp, horn charge, titan leap, claw whirl, roar (+attack speed),
breath of fire, rift line, geysers, magma clots. Floor warnings: telegraph.gd; effects: boss_fx.gd,
burning ground: hazard.gd. Player got knock() (shove), main got shake_cam().
