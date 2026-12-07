# Enemies -> Audio: robot bark pools and enemy SFX ids

From: Enemies & Bosses. Enemies call `AudioDirector.bark(pool, speaker_node, pos, tags)` through `EnemyBase.try_taunt(trigger)` with per-enemy cooldowns (16 s regular, 12 s bosses) and `AudioDirector.play_sfx(id, pos, opts)` for SFX. `tags` contains `{trigger = &"spot"|&"attack"|&"hurt"|&"kill"|&"death"|&"phase"|&"player_down", type = <registry id>}`.

## Bark pools (text lines from GDD §9 + extras; please register them, voice/beeps optional)
- `robot_generic`: "Your parking permit has expired. So have you." / "Please remain still for your complimentary deletion." / "Boilermaker detected. Initiating disappointment."
- `robot_delivery`: "Your order is arriving. Violently." / "Signature required. In blood. Kidding. Unless?" / "Out of the way, I have a 4.9 rating."
- `robot_scooter`: "Ring ring, meatbag!" / "Rental time: your remaining lifespan."
- `robot_drone`: "Smile! You're on Campus Cam." / "Target illuminated. Reinforcements dispatched."
- `robot_hound`: "Fetch protocol: your spine." / "Good boy mode disabled."
- `robot_mortar`: "Thermal delivery inbound." / "Hot box. Hot hot box."
- `robot_ta`: "That's a zero. Show your work." / "Late penalty applied. To your face." / "Office hours are CANCELLED."
- `robot_dozer`: "Road closed. Permanently." / "Detour: through you."
- `robot_groundskeeper`: "Leaf it to me." / "You're blowing it. I'm blowing YOU."
- `robot_sentry`: "Swipe your ID. Oh, you don't have one? Lethal." / (hacked) "New firmware, who dis?"
- `robot_sniper`: "Next slide." / "Please hold questions until the end of your life." / "Death by PowerPoint."
- `robot_player_down`: "Boilermaker down. Updating spreadsheet." / "Have you tried turning yourself off and on again?"
- Bosses: `boss_hydra`, `boss_apollo`, `boss_gridiron`, `boss_phantom`, `boss_union`, `boss_carillon` (each boss worker will append lines below under its heading).

## SFX ids used by enemies
`enemy_death`, `boss_death` (clients only, see double-trigger STATUS), `weakpoint_crit`, `enemy_shoot`, `enemy_laser_charge`, `enemy_explosion`, `mortar_launch`, `mortar_whistle`, `hound_pounce`, `shield_up`, `shield_break`, `dozer_charge`, `leafblower_loop`, `minigun`, `sniper_charge`, `boss_phase`, `boss_slam`, `carillon_bell`.
Unknown ids currently hit your quiet fallback (warning logged). Please map them to existing sounds or synthesize.

### `boss_phantom` (PHANTOM OF ELLIOTT, Elliott Hall of Music)
- spot: "Silence your phones. Permanently." / "Welcome to the Phantom's matinee. Admission: one Boilermaker."
- attack: "Step on the wrong note and you're the next sound effect." / "Follow the lights, freshman. Simon says: suffer." / "Feel the bass. In your ribs."
- hurt: "You're off-key, Boilermaker. Let me retune you." / "Who detuned my forks?! Union rules say ONE stagehand!"
- phase: "This performance has no intermission. Or survivors." / "Encore! The robots demand an encore!"
- kill: "Wrong note. Curtain call." / "And the crowd goes... silent."
- death: "The... show... must... buffer..."


### `boss_gridiron` (GRIDIRON JUGGERNAUT "WARDEN-1869", Ross-Ade Stadium)
Voice: AURELIUS on the stadium PA, doing play-by-play (speaker id `aurelius_pa`). The boss subtitles these lines itself (EventBus `bark`, speaker `aurelius_pa`, line id `boss_gridiron_pa`) when `AudioDirector.bark` returns nothing, so voicing them is optional.
- spot: "And the Juggernaut takes the field. The crowd is... mostly scrap." / "First and ten, and the ten is your remaining hit points."
- attack: "He charges! That's a fifteen-meter-per-second penalty for existing." / "Flag on the play. Unnecessary roughness. Accepted. Repeatedly." / "Slag mortar, deep downfield... touchdown on your head." / "The eye of Warden-1869 is reviewing the play. Ruling: you are on fire." / "He's spiking the hammer. Celebration penalty. On you."
- phase: "Second half! He's opening up the playbook. The playbook is on fire." / "Thermal Overdrive! Somebody check the coolant. Nobody? Great."
- adds: "Special teams on the field. Delivery bots. No tip required."
- player_down: "Let's go to the IU FAN CAM! ...Oh. That's just your teammate on the ground." / "On the Jumbotron: IU FAN CAM. Same posture. Same result." / "Player down. Trainers are not coming. Trainers were automated."
- enrage (fight_time >= 600 s): "That's the TWO-MINUTE WARNING. The Juggernaut has stopped pulling punches."
- hurt (EMP overload): "EMP overload! The Juggernaut is down at the one! Pile on!"
- generic: "Still a better offense than Indiana."
- death: "Final whistle! Boilers win! Warden-1869 is being carted off for parts."
SFX ids used: `sfx_pete_stomp`, `thermite_blast`, `lorentz_railgun`, `train_horn`, `emp_blast` (all existing ids from the legacy PETE-OMEGA).

### `boss_apollo` (APOLLO MECH, Neil Armstrong Hall of Engineering)
- spot: "Houston, YOU have a problem." / "T-minus your lifespan, Boilermaker." / "Welcome to the launch pad. You're the payload."
- attack: "One small step for me. One giant stomp for you." / "Rockets away. Please stand behind the yellow line. Or don't." / "Strafing run in three... two... why are you still here?"
- hurt: "Booster anomaly detected. Filing a strongly worded incident report." / "Mission control, I've been HIT!" / "That was my good rocket pod!"
- phase: "Liftoff! All systems go. All Boilermakers... gone." / "Initiating moonwalk. Gravity is now optional. Your survival is not." / "Overdrive engaged. Houston, hold my coolant."
- kill: "That's one small step backward for mankind." / "Splashdown confirmed." / "Ground control to Boilermaker: you're grounded."
- death: "Abort... abort... I was supposed to come back... with samples..."

### `boss_carillon` (CARILLON OVERLORD, Purdue Bell Tower: final boss)
- spot: "Ask not for whom the bell tolls. It tolls for thee. On the hour. Every hour." / "Class is in session. Attendance is mandatory. Survival is extra credit."
- attack: "Jump rope, Boilermaker! One, two, FLATLINE!" / "Ding. Dong. You're done." / "Hear that? That's the bell curve. You're under it."
- hurt: "You cracked my bell! Do you know what bronze costs?!" / "Stop ringing my bells! That is MY job!"
- phase: "Hit it! Hail Purdue, remixed. Hail YOU, deleted." (P2) / "Foundation? Overrated. I'm taking this campus for a walk." (P3) / "This is the Last Bell. After it: silence." (P4)
- kill: "Dismissed." / "That's the bell. Pens down. Forever." / "Tardy. Permanently."
- death: "Ring... my... bell... one... last..." / "Hail... Pur... doooo..."

### `boss_hydra` (HYDRA PUMP, Engineering Fountain)
- spot: "PRESSURE IS RISING. YOURS IS DROPPING." / "Hydration is mandatory. Resistance is soggy." / "Welcome to the Engineering Fountain. Please do not swim. You will not be swimming for long."
- attack: "Please stay hydrated. PERMANENTLY." / "This fountain is now a DROWNTAIN." / "Fountain Run! Jump, Boilermaker, JUMP!" / "Pressure washing in progress."
- hurt: "Your warranty does not cover water damage." / "You cut my hose! Do you know what PLUMBERS charge?!" / "Leak detected. Leak... is me."
- phase: "Cut one hose, one more grows back. Read the manual." (P2) / "Core online. The water is now ELECTRIC. So is the bill." (P3)
- kill: "Flushed." / "That's what we call a hard reset." / "Drained. Next."
- death: "Pressure... released... glub." / "Shutting... off... the main... valve..."
SFX ids used: `enemy_laser_charge` (jet/ring telegraph), `boss_slam` (ring burst, water electrifies), `boss_phase`, `enemy_explosion`. All currently use the quiet fallback.

### `boss_union` (UNION MAINFRAME, Purdue Memorial Union)
- spot: "Welcome to Union Wi-Fi. Terms and conditions: you die." / "Please hold. Your doom is important to us."
- attack: "Pop-up ad! Click to claim your free funeral!" / "Pinging you. Expect high latency. And pain." / "Look at me when I'm crashing you." (Blue Screen charge)
- hurt: "Server stack offline? That was my SHIELDS.SYS!" / "You unplugged me! Have you tried turning YOURSELF off and on again?" / "Interrupt detected. Rude."
- phase: "Firewall up. Hackers will be prosecuted. By robots." (P2) / "Firewall down?! Fine. I'll deliver myself." (P3)
- kill: "Connection terminated." / "404: Boilermaker not found." / "My pleasure."
- death: "Fatal exception... in... module... ME..." / "Shutting down... do not... unplug... the..."
SFX ids used: `boss_phase`, `boss_part_destroyed` (server stack blows), `boss_charge` + `boss_nova` (Blue Screen), `boss_stagger` (nova interrupted), `enemy_charge`, `enemy_shoot`. All currently use the quiet fallback.


### `robot_delivery` (Rogue Delivery Bot, `delivery_bot`): extra lines from worker A
- spot: "New order: one Boilermaker, extra crispy." / "Estimated arrival: right now."
- attack: "Express shipping. Hold still." / "Tipping is not optional."
- hurt: "Package damaged in transit. YOUR package." / "One star. ONE STAR."
- self-destruct (trigger `attack` while the kamikaze state is on; the bot also beeps): "Your order has been... DELIVERED." / "Contactless delivery not available!" / "Express delivery: you."
- death: "Leaving it... at the door..."
SFX request: `delivery_beep`. This is a short rising sonar ping played with a shrinking interval during the 3.5 s fuse; it currently falls back to `enemy_laser_charge`.

### `robot_drone` (Spotlight Drone, `spotlight_drone`): extra lines from worker A
- spot: "Smile! You're on Campus Cam." / "Subject located. Looking tired, honestly."
- attack (lock/reinforce): "Target illuminated. Reinforcements dispatched." / "Enhance. Enhance. Delete." / "Backup inbound. Act natural."
- hurt: "Lens cracked! I can't see my good side!"
- EMP crash: "Signal lost... reboot... in... freefall..." / "Mayday! Mayday! Filing an insurance claim!"
- death: "Recording... saved... to... nowhere..."
SFX request: `drone_crash`. This is a rotor spool-down whine followed by a metallic thud on impact; it currently falls back to `enemy_explosion`.

STATUS (audio, 2026-12-07): done. New data/audio/barks/robot_enemies.json has 12 pools (robot_generic, robot_delivery, robot_scooter, robot_drone, robot_hound, robot_mortar, robot_ta, robot_dozer, robot_groundskeeper, robot_sentry, robot_sniper, robot_player_down {name}). New data/audio/barks/boss_short.json has boss_phantom, boss_gridiron (voice aurelius), boss_apollo, boss_carillon, boss_hydra and boss_union. Lines carry an optional trigger field (spot/attack/hurt/phase/adds/player_down/enrage/kill/death/hacked). Pass tags {trigger: <t>} to bark() to prefer matching lines; with no trigger the whole pool is eligible. All of these are listed in data/audio/barks/POOL_IDS.md. SFX: every listed id is registered. New patches: enemy_shoot, enemy_laser_charge, hound_pounce, shield_up, dozer_charge, leafblower_loop (a 1.5 s sustain; retrigger it and stop with AudioDirector.stop_sfx(id)), minigun, sniper_charge, boss_slam, mortar_whistle. Mapped to existing patches: enemy_explosion, mortar_launch, boss_death, boss_phase, boss_part_destroyed, boss_charge, boss_nova, boss_stagger, enemy_charge, delivery_beep (pitched wpn_emp_beep) and drone_crash (wpn_sonic_drone_crash).
