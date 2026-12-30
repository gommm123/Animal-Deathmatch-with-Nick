# Known issues

## Things you may notice

1. **Trees and stones in front of the camera vanish at once** instead of fading, as they did in Godot.
2. **Lightning bolts are thin** and trees often hide them; mostly you see the flash.
3. **In a full X-ray the flesh round the bone is very dark**, most of all in rain.
4. **A reflection in a puddle can be incomplete**: it only knows what is on the screen.
5. **Leaves look like plain folded shapes** from close by.
6. **Animals still press into themselves a little.** Skin and fur are soft in the picture, bodies
   are not, so in a deep nod a gorilla's jaw sinks into its chest fur (22 cm at worst; the whole
   jaw did before) and folded arms overlap. Claws and feet can dip into the ground for a moment
   in a fall or a gallop, up to 17 cm. The figures are in `MIGRATION_TEST_RESULTS.md`.
7. **A few loose hairs float above the gorilla's neck** when it lowers and turns its head all the way.
8. A broken paw bends at one joint; toes do not flop one by one.
9. Up to four breaks per animal are drawn bent and cracked. A fifth counts in every way, but the
   oldest one stops being drawn.
10. **Some pairs are lopsided** between computers, 7 or 8 of 8: gorilla loses to wolf, eagle and kangaroo and beats the hippo; kangaroo beats hippo and lion;
    crocodile beats wolf and tiger and loses to hippo and lion; tiger beats wolf and eagle; hippo beats wolf; wolf beats eagle and kangaroo; bear beats eagle. Over all opponents every animal wins 46 to 54 %.
11. **For tiger, crocodile, dire wolf and eagle the best CPU level is no better than the middle one** against their own kind (3 or 4 of 8). Against the easy one it wins 75 of 80.
12. **The dire wolf jumps further to its left than to its right** (5 m against 2 m), from the way it
    stands with one foot forward.
13. The wolf and the eagle circle each other for almost half of their fight.
14. The very first start can show a dark window for some seconds while the graphics driver prepares.
15. (Now in 10.)
16. **The hippo's slam and stamp do little to a gorilla**, and its head swing little to a kangaroo. The computer still swings its head often.
17. **The lion's jaw or a foreleg can come out of its joint for an instant**, up to 18 cm, in about 1 fight in 40.
18. **While the X-ray shows a bone in the hippo's mouth its own muzzle is cut open too**, as with every biting animal. With a mouth that big it looks hollow for a second.
19. Arms, legs and jaws sink up to 26 cm into the lion's mane. A thin jagged edge shows under the hippo's closed jaw. The lion's hind claws are always out.
20. With both forepaws broken the lion hardly gets forward at all.
21. (Now in 10.)
22. (Now in 11.)
23. **The eagle's leg or wing can come out of its joint for an instant**, up to 21 cm, in about 1 fight in 25. Titanis' or its opponent's forearm does the same, up to 20 cm, in about 1 in 30.
24. **The camera cuts off the edge of an eagle that tumbles with a broken wing**, by a tenth, for less than half a second.
25. A Titanis with both feet broken spends most of the time on the ground.
26. **A gorilla and a Titanis with a broken neck can circle each other for minutes**: 1 of 228 fights had no winner after 200 s. Exhaustion ends every fight within about four.
27. Dropped from a metre nothing happens to anybody; the eagle has to climb first, and with a load it climbs slowly.
28. In an X-ray of what Titanis struck, its own beak is cut open too, as with the hippo's muzzle.
29. The eagle's wing buffet is mostly wind: it shakes the footing and does little harm to low animals.
29b. **In a death roll the eagle can slide up to about 30 cm along the crocodile's jaws**, and the crocodile's hips swing up to 1.5 m high, as they do with every opponent.
    Heavier prey is still tied to the tip of the snout wherever the jaws closed on it: changing that cost the crocodile a third of its wins, so it stayed.
29c. Two eagles can still be fighting after 200 s: 2 of 16 fights between the best computers.
30. The eagle's folded feathers are not tested for poking through its legs in motion. Its tail and wings look like thin lines when seen exactly from the side.
31. The F3 sliders last for one match. To keep a number, change `DA_Tuning`.

## By design

- With blood switched off, blood is gold but torn flesh stays red, as in Godot.
- Practice injuries on F6 to F8 make no blood and no X-ray: nothing hit you. They only work in practice; in a match they lay right beside F4 and F5.
- F5 has to be pressed twice in a match: it throws the score away.
- The fight pauses by itself when the window loses the focus.
- A broken thigh costs less walking speed than a broken foot, as in Godot.
- After 75 seconds of a fight wounds stop closing and broken bones bleed inside, for both animals
  alike. Before that, two wrecks could go on hitting each other for ever.
- Neck and head each bend all the way, but not both at once: the chin meets the chest. Looking
  over a shoulder leaves less room to nod.
- The kangaroo's left hand is its lead hand: quicker to arrive, weaker than the right.
- The dire wolf has no joint keys for its legs. Those keys place and push its four feet.
- The bear's hug is new in Unreal; in Godot its paws could not hold at all. The crocodile holds with its teeth. Tiger and gorilla press and hold; the lion hooks.
- Things go into the lion's mane. It is hair, so teeth and arms sink in up to about 20 cm before they meet anything.
- Titanis and the eagle cannot leap: that key loads the rush, or springs into the air.
- A sound bear or gorilla is too heavy for the eagle. Feet that still answer dig in, so weakening them first helps.
- Under the canopy the air is still: from about four metres up the wings give less and less.
- The hippo cannot leap. That key loads its charge. Its front feet stamp only after it has reared up.
- The kangaroo, the dire wolf, the lion, the hippo, Titanis and the eagle were never in the Godot game; their target figures are designed.
- No gamepad in a fight (menus follow one) and no sound of rain: the Godot game has neither. A pad has too few buttons for 32 actions; it would need its own way of steering joints.
- One arena, as in Godot.

## Not tested

- **No person has played this version**, so how it feels, whether flying with one key per beat can be learnt, whether four feet on sixteen keys can be learnt, and whether the CPU levels are right
  for a person, is unknown. The levels were only measured against each other.
- Nobody has listened to it, the voices of lion, hippo, Titanis and eagle included. The sound was recorded and measured.
- Some keyboards cannot report many letters held at once. The tests send keys through the
  engine, not from a real keyboard.
- Slower PCs, other graphics cards, other screen shapes than 16:9, frame rates below about 60.

## For whoever works on it

- Close the editor before `Tools/build.sh`: an open editor on this project makes the build fail.
  Do not edit source files while a build runs.
- `Play.bat` prefers the packaged game. After changing anything, package again, or you will be
  looking at the old version.
- The first run after a material change shows gray animals for a few seconds while shaders
  compile. The packaged game does not do this.
- Keys follow the letters of a US keyboard, not physical positions as in Godot.
- `Tools/build_arena.py` rebuilds `L_TestArena` and puts plain materials back on the bear: run
  `Tools/looks.sh` after it. `Tools/build_jungle.py` must have run once before `looks.sh`, for
  the wetness number that skin and fur read.
- A Shipping build keeps no log and always exits with 0. Use `Tools/check_shipping.sh`, which reads
  the results from a file.
- Do not name a source folder `Tests`: the packager leaves such folders out.
- Scripted bouts are repeatable on this PC. Small changes can still tip a stumbling animal either
  way, so judge injuries and balance over many bouts, not one.
