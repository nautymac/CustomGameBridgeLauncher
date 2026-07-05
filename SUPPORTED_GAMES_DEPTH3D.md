# SuperDepth3D 방식 지원 후보 게임 목록 (Depth3D 프로젝트 기반)

이 목록은 Lenovo의 하드코딩된 ~30개 공식 지원 게임과는 **별개**입니다. 이 파일은
[BlueSkyDefender/Depth3D](https://github.com/BlueSkyDefender/Depth3D) 프로젝트(Lenovo의
`SuperDepth3D.fx`와 같은 저자/같은 계열 셰이더)가 자체적으로 게임별 튜닝값을 갖고 있는
게임 869종의 목록입니다 (`Shaders/Overwatch.fxh`에서 추출, 2026-07-05 기준).

## 이게 왜 중요한가

`CustomGameBridgeLauncher`로 **Lenovo가 공식 지원하지 않는 새 게임**을 추가할 때
(SuperDepth3D 방식, `--is3d` 아님), 이 목록에 그 게임이 있으면 Depth3D의 구조적 튜닝값
일부를 가져와 Lenovo의 범용 `Default` 프리셋보다 나은 시작값을 만들 수 있습니다.

**단, 확정적으로 매핑 가능한 값은 아래 "구조적" 파라미터들뿐입니다:**

| Depth3D 코드명 | Lenovo 실제 이름 | 확신도 |
|---|---|---|
| `DE_X` | `View_Mode_Warping` | 높음 (3개 게임 교차검증 완전 일치) |
| `DF_Y` | `Separation_Adjust` | 높음 |
| `DB_Z` | `Auto_Depth_Adjust` | 높음 |
| `DB_W` | `WP` | 높음 |
| `DF_X` | `Weapon_ZPD_Boundary` | 높음 |
| `DE_Y`, `DE_Z` | `ZPD_Boundary_n_Fade` (쌍) | 중간 |

**깊이감/팝아웃의 핵심 값(`Divergence`, `Zero_Parallax_Distance`, `Depth_Map_Adjust`에
해당하는 `DA_X`/`DA_Y`)은 게임마다 신뢰도가 달라 자동 반영하지 않습니다** — Metro에서는
Lenovo 값과 정확히 일치했지만 Ghostrunner에서는 완전히 달랐음(Lenovo가 주요 타이틀은
자체 재튜닝함). 이 값들은 여전히 게임 내 ReShade 오버레이로 직접 조절하고, 세션 종료 시
자동 저장(SyncBack)되는 방식을 그대로 사용합니다.

**NieR:Automata는 이 목록에 있지만 실제 튜닝값이 없습니다** (주석 처리, "Generic Depth
Mod Add-on 필요"라는 안내만 존재) — Lenovo 자체 튜닝값(이미 사용 중)이 유일한 소스입니다.

## 지원 후보 게임 (869개, 가나다/알파벳순)

<details>
<summary>전체 목록 펼치기</summary>

```
[Gothic 1.08k_mod - Gothic 2: Night of the Raven] with Kirides GD3D11 Mod
35MM
3DSen Games
77p egg: EggWife
A Plague Tale Innocence
A Plague Tale Requiem
Abiotic Factor
Abzu
AD Infinitum
After Us
Agony Unrated
Alan Wake | Alan Wake's American Nightmare | Alan Wake Remaster
Alan Wake 2
Alice Madness Returns
Alien Isolation
Alien: Rogue Incursion Evolved Edition [ Part One ]
Aliens Dark Descent
Aliens: Fireteam Elite
Alisa
Alone In The Dark
American Truck Simulator
AMID EVIL RTX
Amnesia Bunker
Amnesia Rebirth
Amnesia: Machine for Pigs
Amnesia: The Dark Descent
Among The Sleep
Anno: Mutationem
Armor Core 6
Asphalt 9 AKA Asphalt Legends Unite
Assassin's Creed Odyssey
Assassin's Creed Shadows
Assassin's Creed Syndicate
Assassin's Creed Unity
Assassin's Mirage
Assassin's Origins
Assassin's Valhalla
Assetto Corsa
Astroneer
Atomfall
Atomic Heart Steam | Windows Store
Avatar Frontiers of Pandora
Avowed
Babbdi
Baldur's Gate 3
Banishers
Batman Arkham Asylum
Batman Arkham Knight
BATMAN TTS
BattleField 1
BattleTech
Bayonetta
BBQ The First Berserker Khazan
BeamNG.drive
Bendy and the Dark Revival
Bendy and the Ink Machine
Betrayer
Beyond Good & Evil
Beyond Two Souls
Biomutant
Bioshock 2 Remaster
Bioshock Remaster
Biped
Black Desert 64
Black Mesa **
Black Myth: Wukong
Blacksad
Blacktail
Blades Of Fire
Blair Witch
Bleak Faith: Forsaken
Blood 2
Blood: Fresh Suppy
Bloodhound
Bloodstauned Riturl of the Night
BorderLands 2 & Pre-Sequel
BorderLands 3
BorderLands 4
BorderLands Enhanced
Borderlands OG
Boxes
Bramble
Breathedge
Bright Memory: Infinite
Broken Lore: Dont Watch
Brothers - A tale of two sons
Bugnaxs
BulletStorme: FullClip
Bully Scholarship Edition
Butcher's Creek
Calcium Contract
Call of Cthulhu
Call of Duty: Vangard
Call of Juarez Gunslinger ****
Call of the Sea
Caput Mortum
CARNAL
CarX Base Profile May come back to this to fix menus...
Castle of Illusion
Catherine with a K
Chained Together
Chasm The Rift
Chernobylite
Chex Quest HD
Children Of The Sun
Choo Choo Charlies
Chorus
Chronos
Chronos Before The Ashes
City / Origins
Close to the Sun
Cloud Punk
Clustertruck
CoD | CoD:UO | CoD:2
CoD: Black Ops IIII
COD: Modern Warfare 2019
CoD: WWII
CoD:AW | CoD:MW Re
CoD:Black Ops | CoD:MW2 |CoD:MW3
CoD:Black Ops II
CoD:Ghost
CoD:IW
CoD:WaW
Conarium
Condemned Criminal Origins
Contrast
Control DX12
COOCOON
CopyCat
Crab Champions
Crash Bandicoot 4 It's About Time
Crash Bandicoot N.Saine Trilogy
Crimson Desert
Crow Country
Cruel
Cry of Fear
Cryostasis ****
Cryptis
Crysis 2 DX11 1.9
Crysis 2 Remastered
Crysis 3 Remastered
Crysis DX10 32bit / 64bit
Crysis Remastered
Cyberpunk 2077
CYGNI
Daemon X Machina
Daggerfall Unity
Dagon*
Daikatana
Dark Souls II
Dark Souls II Scholar of the First Sin
Dark Souls III
Dark Souls: Remastered
DarkSiders 2 Depthinitve Edition
DarkSiders Genisis
DarkSiders III
DarkSiders Warmastered Edition
DarkTide
Dawn Of War III
Daydream: Forgotte Sorrow
Days Gone
Dead Island
Dead Island 2
Dead Island DE
Dead or Alive  Xtream Venus Vacation
Dead or Alive 6
Dead Rising | Dead Rising 2 | Dead Rising 2 Off The Record
Dead Rising 3 | Dead Rising 4
Dead Space 2
Dead Space 2008
Dead Space 2023
Dead Space 3
DeadLink
Death in the Water 2
DEATH STRANDING
DEATHLOOP
Deep Rock Galactic
Deliver Us Mars
Deliver Us The Moon
Dementium 2
Demonologist
Descenders
Destroy All Humans! || Destroy All Humans! 2 - Reprobed
Detroit Become Human
Deus Ex DX9
Deus Ex Rev DX9
Devil May Cry 5
Devolverland Expo
Diablo 2
Diablo III
Diablo IV
Dirt 5
DIRT RALLY 2.0
Dishonored
Dishonored 2
Diva Mega Mix
DMC: Devil May Cry
DollsNest
Don't Stop Girly Pop
DOOM 2016 ****
Doom Eternal
Doom The Dark Ages
DQIII HD2D Remake
Dragon Ball Z: Kakarot
DragonBall Fighters Z
Dragons Dogma 2
Draugen
DreadOut 2
DreamFall Chapters
Dreamscaper
Dredge
Duke Nukem 3D: 20th Anniversary World Tour
Dungeons 2
Dusk
DXMD
Dying Light
Dying Light 2 | Dying Light The Beast
EastShade
EasyDiliveryCo
ECHO
Eclipsium
Elden Ring
Eldritch
ELEX
Empyreal Demo
En Garde
Epic
Epic Mickey Recolored
ES: Oblivion
Escape From Tarkov
Europa
EuroTruckSim2
EverSpace 2
Everyone Gone to Rapture
Evil West
Exanima
Exit 8
F.E.A.R | F.E.A.R 2: Project Origin
F1 2019 | F1 2020 DX12
Fall of Avalon
Fallout 3 GOTY & NV "Note Needs ReShade 4.4.2"
Fallout 4
Fallout 76
Far Cry 3
Far Cry 4
Far Cry 5
Far Cry New Dawn
Farcry
Farcry 2
FarCry 6
Farcry Primal
FarmingSimulator 2019
Fasion Police Squad
FATAL Frame Maiden of the Black Water.... Too Damn spooky....
FATAL Frame Mask ofthe Lunar
Fe
FEZ
FFVII Remake Intergrade
Final Fantasy VII Rebirth
Final Fantasy XIV Online MMORPG
Final Fantasy XV Windows Edition
Finding the Soul Orb
Firewatch
Five Night's At Freddy's: Security Breach
Fly Knight
Forgive Me Father
Forgive Me Father 2
Forsaken Remastred
Fort Solis
Fortress Of Varnolis
Fortunes Run
Forza Horizon 4
Forza Horizon 5
Forza Motorsports
Fossil Fuel 2
Frostpunk
Furi
Futureport 82
G.U.
Game Name
Gears 5
Generation Zero
Genshin Impact
Ghost of Tale
Ghost of Tsushima DIRECTOR'S CUT Steam
Ghostrunner
GhostRunner 2
Ghostwire: Tokyo
God Damn The Garden
God of War
Godfall ****
GOG
Going Under
Gold Source AKA HL
Golden Light
Golf With Your Firends
Gone Golfing
Gotham Knights
Grand Theft Auto III: Liberty City - The Definitive Edition
Grand Theft Auto SA
Grand Theft Auto San Andreas [GTA SA]
Graven
Graveyard Shift
GreenHell
Grid 2019
Grim Dawn 64bit/32bit
Grime II
Gripper
Grounded
Grow Up | Grow Home
G-String
GTA V
GTA V Enhanced
GTFO
Guardians of the galaxy ****
Guild Wars 2
Guilty Gear
GYLT
Half-Life 2
Halo Infinite New
Halo The Master Chief Collection
Hand Drawn Games
HardReset Redux
Harold Halibut
Harry Potter and the Chamber of Secrets 2
Harry Potter and the Prisoner of Azkaban 3
Harry Potter and the Sorcerer's Stone 1
Harvestella
Hat in Time
Heavy Rain
Hell Is Us
Hellblade
Hellblade 2 Windows Store and Steam
HellBound
Helldivers 2
Hello Neighbor
Hexen 2 FTEQW 64
Hexen 2 Hammer of Thyrion
Hi-Fi RUSH
HITMAN 3 / World of Assassination
Hob
Hogwarts Legacy
Hollow Cocoon
Hollowbody
Horizon Chase Turbo
Horizon Forbidden West Steam
Horizon Zero Dawn
Hot Wheels Unleashed
HROT
Human FallFlat
Humanity
Idol of Ash
Ikai
IllWill
Immortal Redneck CP alt 1.9375
Immortals Fenyx Rising
Immortals of Aveum Demo
In Sound Mind
Indiana Jones and the Great Circle - STEAM | Windos Game Store
Indika
Industria
Inertial Drift
Injustice 2
Inscryption
INSIDE
Inside the Backrooms
Iron Harvest
It takes two* WIP
JDM
Jedi Knight Remastered: Star Wars Jedi Knight: Dark Forces II |
Jhon Carpenter's Toxic Commandos
Journey
jsHexen II
Judgment
Jusant
Just Cause 3
Just Cause 4
Kena Bridge of Spirits
KHOLAT
Kibord
Killer Clowns - Game Has EAC This base profile only works in Solo Mode
Killing Time: Resurrected
Kindom Hearts Launcher
Kindom Hearts: Birth by Sleep
Kindom Hearts: Chain of Memories
Kindom Hearts: Dream Drop Distance
Kindom Hearts: Final Mix | II Final Mix
Kingdom Come Diliverance I & II
Kingdoms of Amalur: Re-Reckoning
KingMaker
Kingpin Life of Crime ****
Kingpin Reloaded
Kona 2
Labrys
Lara Croft and the Temple of Osiris
Last Epoch
Lay of the Land
Layer of Fear
Layers of Fear 2
Layers of Fear 2023 dx12
Lazaret
League of Legends
Left 4 Dead 2
Legend of Dungeon
Legend of Grimrock
Legend of Grimrock 2
Lego Batman 3
LEGO Marvel Super Heros
Lego Starwars Skywalker Saga
Lempo
Lethal Company
Lies of P
Life is Strange
Little Nightmares & Little Nightmares II
Little Nightmares 3
Little Orpheus
Lords of the Fallen
Lords of the Fallen 2023
Lost Ark
Lost in Random
Lost In Vivo
Lost Planet 2 DX11
Lost Planet 3 Dx9
Lost Planet Colonies
Lunacid
Lunacid Tears of the Moon
LUST for Darkness
Mafia Definitive Edition
Mafia II Definitive Edition
Mafia Known as "game" WTF.... Need to correct this
Magica 2
Maid of Sker
Man Of Medan
Manus Del
Marvel's Avengers
Marvels Spider-Man - Older Profile Should Update
Marvels Spider-Man Miles Morales - Older Profile Should Update
MassEffect 2
MassEffect 3
MassEffect Andromeda
MassEffect LE
Matrix Demo UE 5
Max Payne 3 ****
Mega Bonk
MegaMan 2.5D in 3D
Metal Garden
Metal Hellsinger
Metaphor
Metro Exodus
Metro Redux Games ****
MGS 2 SoL
MGS 3 SE
MGSDelta
Mimic Search
Minecraft / BuildGDX / Delver
Minecraft Dungeons Steam | Windows Store
Mirror's Edge
MiSide
Monster Hunter Rise
Monster Hunter Wilds
Monster Hunter World
Moons of Madness
Mordhau
Moria
Mortal Kombat 11 DX11**** Note needs dx12
Mortal Shell
MotherGunShip
Mouthwashing
Murdered Soul Suspect
My Friendly Neighborhood
My Summer Car
Myst
Myst Riven
N64 Recompiled
Naraka Bladepoint
Narcosis
Narvle's Midnight Suns
nba2kol2
NeckBreak
Necromunda Hired Gun
Necrophosis
NecroVisioN & NecroVisioN: Lost Company
Need For Speed Unbound
Need for Speed(TM) Rivals
Need For Speed: Heat | Payback
Needs to be befor No One Lives Forever and 2
Never Alone
Nevermind
Ni No Kuni II: Revenant Kingdom****
NieR Replicant ver.1.22474487139
NieRAutomata
Night Cry
Nightmare Reaper
Nightreign
Nioh
Nioh 2
Nioh 3
No Man Sky
No One Lives Forever and 2
No one Lives under the lighthouse
No Players Online
No Rest for the Wicked
Oblivion Remastred
Observer
Observer System Redux
Oceanhorn 2: Knights of the Lost Realm
Octopath Traveler ****
Octopath Traveler II
Okami HD
Old City: Leviathan / Naissancee
Omno
Once Human
One Piece Odyssey
Onirism
Only If
Out Of Sight
Outlast
Outlast II
Outlast Trials
Outlaws
Outward DE
Pacific Drive
Painkiller 2025
Palworld
Paradise Lost
Paranormal Motel
Paratopic
Party Animals
Path of Exile 2
PayDay 3
PCSX2 again\
PEAK
Pennys Big Breakaway
Penumbra: Oberture
perfect Dark
Perish
Persona 5
Phatom Fury
Pilgram
Pine Harbor
Planet Zoo
Platform 8
Pools
Poppy PlayTime Ch. 1
Poppy PlayTime Ch. 2
Portal 2 ****
Post Trauma
Power Wash Simulator
PowerSlave Exhumed ****
Prey 2006 ****
Prey 2017
Prince of Persia: The Lost Crown
Prodeus
Project Cars | Project Cars 2
Project SandFall
Project Warlock
Project64 GL
Pseudoregalia
Pumkin Jack
Pyrami Head
Q.U.B.E 2
QRSL
Quake 2
Quake 2 XP *
Quake 4 #ED7B83DE
Quake DarkPlaces
QuantumBreak DX11
Raft
Rage 2
Rage64
Raji: an Ancient Epic EE
Ratchet and Clank  Rift Apart
RATSHAKER
REANIMAL
Rec Room Non VR
Red Dead Redemption 2
Remember Me
Remnant 2
Remothered: Broken Porcelain
Remothered: Tormented Fathers
Replaylee
Requiem: Avenging Angel
Resident Evil
Resident Evil 0
RESIDENT EVIL 2  BIOHAZARD RE2
Resident Evil 3 -Steam
Resident Evil 4 Remake
Resident Evil 7
Resident Evil Village
Return to Castle Wolfenstein ****
Returnal
REVEIL
Ride 4
Riders Republic
RiME
Rise of the TombRaider | TombRaider 2013
Risk of Rain
Road 96
Road 96 Mile 0
Roadcraft Retail
Roblox Games
RoboCop
RoboQuest
Rocket League Steam
Ronin
Routine
Russain Fishing 4
S.T.A.L.K.E.R: Games
Sable
Sackboy A Big Adventure
Saints Row Remake
Saints Row: Gat out of Hell | Saints Row The Third
Samurai Jack
Sauerbraten
Scars Above *** Watch for App ID diffrence
Scathe
Schedule I
Scorn
Sea of Stars
Sea of Thieves
Secret Neighbor
Secret of Mana
Sekiro Shadows Die Twice
Seria
Serious Sam Fusion | Serious Sam 4: Planet Badass | Serious Sam Siberian Mayhem/Unrestricted
Sessions Skate Sim
Severed Steel
SGWContracts2
Shadow of a Doubt
Shadow of Mordor
Shadow of the Tombraider
Shadow of War
Shadow Tactics: Blades of the Shogun
Shadow Warrior 3 ****
Shadow Warrior Classic Redux
Shadow Warrior Classic source port
ShadowWarrior 2
ShadowWarrior 2013 DX11 & DX9
Sherlock Holmes Chapter One
Shinigami
Shovel Knight
Sifu
Signalis
Silent Hill 2
Silent Hill f
Silent Hill: Homecoming
Singularity
Sinned
Skyrim: SE
Sleeping Doggs: Definitinve Edition****
Slitterhead
SM64 us f3dx2e
Smushi Come Home
Snake Pass
SniperElite 4
SniperElite 5
SnowRunner
SoF
SOMA
Someday Youll Return
Somerville
Song of Horror
Sonic Adventure DX Modded with BetterSADX
Sonic Frontiers
Sonic Robo Blast 2
Sonic Superstars
Sonic the Hedgehog 2006 Fan Remake
Sons of the Forest
Soul Reaver I & 2
Soulcaliber VI
South of Midnight
South Park Snow Day
SpaceHulk DeathWing Enhanced Edition
Sparkling Zero Dragon Ball Game -Thank you GenesisJeanz
Spcial Depth Trigger Needs to be reworked.To also account for DLSS Offsets if Detected.
SpecOps The Line
Spellforce
Spider-Man 2
Splinter Cell Blacklist
SpongeBob SquarePants: Battle for Bikini Bottom - Rehydrated
Spooky's House of Jump Scares
Spyro Reignited Trilogy****
STALKER 2 Steam | Windows
Star Foxes Starship
Star Rail
Star Trek EliteForce II
Star Wars Jedi: Survivor
Starfield
Starwars Battle Front II
STARWARS Jedi Fallen Order
StarWars: Outlaws
State of Decay 2
Steam
Steelrising
STEEP
Stellar Blade
Still Wakes The Deep
Strange Brigade DX12 & Vulkan
Stranger Odd Worlds
Stray
Street Fighter 6
StreetFighter V
Strife
STRIFE: Gold Edition
Styx: Master of Shadows
Styx: Shards of Darkness
Subliminal
Subnautica
Super Mario 64
SuperKiwi64
SuperLucky's Tale
Supraland & Six Inches Under
SWKotOR
SWKotOR II
System ReShock Updated
System Shock 2: 25th Anniversary Remaster
Taboo Trial
Tales from Borderlands
Talos Principle
Talos Principle 2
Teardown DX12
Tekken 7
Tekken 8 Demo
Tell Me Why
Terminator
The Alien Cube
The Angler Steam
The Ascent
The Bards Tale 4
The Beast Inside
The Bureau: XCOM Declassified
The Cabin Factory
The Callisto Protocol
The Chant
The Chronicles of Riddick: Assault on Dark Athena
The Citadel
The Convenience Store Yakin Jiken
The Council
The Crew 2
The Crew Motorfest
The Cult of Lamb
The Dark Mod 64
The Dark Pictures Anthology: House Of Ashes
The Dark Pictures Anthology: Little Hope
The Dark Pictures Anthology: Man Of Medan
The Door in the Basement
The Entropy Center
The Evil Within
The Evil Within II
The Expance
The Forest
The Gunk
The Invincible -- Too many issue due to FOV/BD
The Land of Pain
The Last Camp fire
The Last of Us Part 1
The Last of Us Part 2
The Light Remake
The Medium
The Midnight Walk
The Mortuary Assistant
THE MULLER-POWELL PRINCIPLE
The Outer Wilds
The Outer Worlds
The Park
The Patheless ****
The Pony Factory
The Quarry
The Sinking City
The Suicide of Rachel Foster
The Surge
The Surge 2 ****
The Swapper
The Tartarus Key
The Thaumaturge
The Thing Remastred
The Town of Light
The Turing Test
The Uncertain: Last Quite Day
The Vanishing of Ethan Carter
The Vanishing of Ethan Carter Redux
The Voidness
The Witness
Thief
Thief Gold Vulkan DXVK
THRESHOLD
ThymeSia
Tiny Tina's Wonderlands
TinyKin
TitanFall 2 ****
TLHON
Tom Clancy's Endwar
Tom Clancy's Ghost Recon Breakpoint
Tomb Raider Anniversary :)
TombRaider 1 2 3
TombRaider 4 5 6
Tony Hawk's Pro Skater 1+2
Tormented Shouls & Demo
Tormented Souls 2
TrackMania 2020
Transference
Trepang2
Trials
Triangle Strategy
Trine 4
Trine 5
Turok 3: Shadow of Oblivion
Turok: DH 2017
Turok2: SoE 2017
Twin Mirror
Twisted Gallery
Two Worlds Epic Edition
Uncharted: Legacy of Thieves Collection; Uncharted 4 / Steam |
Uncharted: Legacy of Thieves Collection; Uncharted: The Lost Legacy / Steam |
Under The Waves
Unholy
Unreal Gold with v227 ****
Until Dawn
V Rising
Valfaris: Mecha Therion
Valheim
Vampire Hunters
Vampyr
Vanquish DXVK
Vermintide 2
Viewfinder
Visage
Void Bastards
Warhammer 40000 Boltgun
Warhammer 40K Space Marine 2
Watch Dogs
Watch Dogs 2
Watch Dogs Leagon
We Happy Few
We Where here Together
We Where Here Too
What Remains of Edith Finch
Windows Store
Witch it
Witcher 3 DX12
Witchfire
Wizordum
Wo Long
Wolfenstein: The New Order | The Old Blood
Wolfenstine New Colossus II
Wolfenstine Youngblood
World of Warcraft DX12
World Rally Championship 10
WRATH: Aeon of Ruin
WRC Generations
Wuchang
Wuthering Waves
WWM
X4
Xash3D RT HL
X-Com
X-Com 2
Xenia EMU
Xianjian7
Yakuza Like a Dragon
Yakuza0
Yooka-Laylee
Yooka-Laylee and the Impossible Lair
Yume Nikki -Dream Diary-
Zenless Zone Zero
ZingangGame
Zombie Army Dead War 4
Zombie Army Trilogy
Zortch
```

</details>

## 출처
- https://github.com/BlueSkyDefender/Depth3D/blob/master/Shaders/Overwatch.fxh
- 로컬 캐시: `Overwatch.fxh` (이 폴더, 2026-07-05 다운로드)
