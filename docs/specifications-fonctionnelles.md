# Live Wire — documentation fonctionnelle

État au 2026-10-25 : **version 1.6.1 publiée sur le Workshop** du mod (`Contents/mods/batman_LiveWire/42.21`). Ce document est né en phase de conception (2026-10-17) : ses sections 1 à 9 décrivent la v0.1 et ses justifications ; la section 10 résume les fonctionnalités ajoutées ensuite. Les chiffres sont des **valeurs de départ** destinées à l'équilibrage. Les contrats techniques à jour (objets, commandes, ModData, options) sont dans [`specifications-techniques.md`](specifications-techniques.md) ; le guide du joueur est le [wiki](wiki/fr/Home.md).

- **Sources des faits du moteur** : le dépôt de sources de référence de l'utilisateur (Java décompilé 42.21 et `media/` vanilla ; chemins relatifs à sa racine) et [`annexes/recherches/notes-moteur.md`](annexes/recherches/notes-moteur.md) (« NM-n » = note n).
- **Choix de l'utilisateur** : toutes les décisions de [`decisions.md`](decisions.md) (« D-n ») ont été **validées le 2026-10-17**. Les sections de conception décrivent la v0.1 ; les validations actuelles sont consignées dans le [bilan SP/MP](annexes/tests/validation.md).

**Exigences de l'utilisateur** (2026-10-17), non négociables :
1. L'onduleur peut être posé **à l'intérieur** d'une maison.
2. L'installation fonctionne **même quand aucun joueur n'est dans la zone**.
3. L'onduleur peut **s'user** et faire un **très léger bruit**.
4. Trois rôles distincts : les **sources** fournissent la puissance, les **batteries** la stockent, l'**onduleur** la convertit.

---

## Identifiants des fonctionnalités

Identifiants stables, à citer dans les autres documents, le code et les tickets. « § F-n » (notation de [`architecture.md`](architecture.md)) désigne la section n de ce document.

| ID | Fonctionnalité | Section |
|---|---|---|
| F01 | Objets d'inventaire et recettes (catégorie LiveWire) | § 2.1, 2.2, 2.5 |
| F02 | Appareils posés : panneau, éolienne, roue à aubes, onduleur, powerbank | § 2.3 |
| F03 | Équipements optionnels : disjoncteur, alarme de batterie faible, kit d'insonorisation, générateur de secours, ordinateur de gestion | § 2.4 |
| F04 | Production solaire | § 3.1, 3.2 |
| F05 | Production éolienne | § 3.3 |
| F06 | Production hydraulique (roue à aubes, rivières seulement) | § 3.4 |
| F07 | Compétence Électricité : paliers, expérience, effets à l'installation | § 4.1 à 4.3 |
| F08 | Usure, pannes, inspection, réparation, révision | § 4.4 |
| F09 | Batteries rangées dans une powerbank : stockage | § 5.1 |
| F10 | Onduleur : conversion, distribution, disjonction | § 5.2 |
| F11 | Consommation des appareils mesurée par le jeu | § 5.3 |
| F12 | Fonctionnement sans joueur et frigos pendant une absence | § 5.4 |
| F13 | Menus contextuels et raccordement au fil électrique | § 6.1 |
| F14 | Écran de l'onduleur et logiciel de gestion | § 6.2 |
| F15 | Testeur de tension | § 6.4 |
| F16 | Outils de debug et d'administration | § 6.5 |
| F17 | Options sandbox | § 7 |
| F18 | Multijoueur (autorité serveur, refuges) | § 8.1 |
| F19 | Coexistence avec les générateurs vanilla | § 8.2 |
| F20 | Pompe à eau (1.2.0) | § 10.1 |
| F21 | Onduleurs en parallèle (1.3.0) | § 10.2 |
| F22 | Logiciel dans le Computer Mod (facultatif) | § 10.3 |
| F23 | Modèles 3D pour Project Viewpoint (mod facultatif `batman_LiveWireViewpoint`) | § 10.4 |
| F24 | Consommateurs, raccordements, événements et noms de réseau | § 11 |
| F25 | Orientation et nettoyage des panneaux, compléments du frein | § 11 |
| F26 | Froid, diagnostic et réparation des batteries | § 11 |
| F27 | Équipement hors d'usage et risque électrique | § 11 |
| F28 | Tableau électrique graphique, deux circuits indépendants | § 11 |
| F29 | Clic direct, LCD individuels, raccordements ciblés et globaux | § 12 |
| F32 | Éolienne en trois étapes, amplificateurs, branchement éolienne/roue au niveau 2 (pose sans niveau) | § 15 |
| F31 | Butin d’équipements réglable par famille, lieux élargis | § 14 |
| F30 | Deux powerbanks superposées, conteneurs et raccordements distincts | § 13 |
| F33 | LiveWire Extended (module facultatif) : bâtiment entier, borne et zone, tableaux et disjoncteurs | § 16 |

---

## 1. Vision

### 1.1 L'idée en une phrase

**Le courant devient un métier.** Le générateur vanilla reste bruyant, gourmand et visible. L'électricien de Live Wire construit à côté une installation silencieuse et durable, en trois étages :

```
 SOURCES                        BATTERIES                ONDULEUR                   BASE
 panneaux solaires  ─┐
 éolienne           ─┼─►  courant continu  ◄──►  stockage   ──►  convertit  ──►  courant de la maison
 roue à aubes       ─┘    (produit)              (stocke)        (et répartit)   (frigo, lumières...)
```

| Rôle | Ce qu'il fait | Ce qu'il ne fait pas |
|---|---|---|
| **Source** (panneau, éolienne, roue à aubes) | Produit une puissance qui dépend du soleil, du vent ou de l'eau | Ne stocke rien et n'alimente pas directement la maison |
| **Batterie** (batterie de voiture, batterie stationnaire) | Stocke l'énergie ; se charge et se décharge ; s'use à chaque cycle | Ne produit rien ; ne fait pas fonctionner les appareils seule |
| **Onduleur** | Convertit le courant des sources pour charger les batteries, et celui des batteries pour alimenter les appareils de la base. Il a une **puissance maximale** et un **rendement** ; il s'use et bourdonne légèrement | Ne stocke rien : sans batterie, il ne transmet que la production du moment |

**Trois règles de conception :**
1. **Le jeu reste juge de l'alimentation.** Une case est alimentée parce que le moteur la voit alimentée, comme près d'un générateur. Réfrigérateurs, lumières, cuisinières et radios fonctionnent donc exactement comme en vanilla. Le comment technique est dans `architecture.md`, § 1.
2. **L'énergie se mérite et se lit.** Chaque watt a une origine (heure, nuages, vent, rivière) et une destination (appareils allumés). Le testeur et le tableau de bord rendent tout cela lisible.
3. **La compétence Électricité compte à chaque étape** : fabriquer, installer, raccorder, entretenir, réparer, diagnostiquer.

### 1.2 La boucle de jeu, du premier jour à la base autonome

| Phase | Situation | Ce que fait le joueur avec Live Wire |
|---|---|---|
| **1. Avant la coupure** (réseau public actif) | Le courant est partout. | Il récupère des batteries de voiture, du fil électrique, de l'électronique, des calculatrices et des livres d'électricité. Il fabrique un **testeur de tension** (niv. 1) et apprend à lire une installation. |
| **2. La coupure** | Le générateur vanilla devient la seule source et attire les zombies. | Il installe un **onduleur** dans la maison (niv. 3) et une **powerbank** à côté (niv. 2), raccordée à l'onduleur, dans laquelle il range ses **batteries de voiture**. La nuit, la maison vit sur les batteries, sans bruit. *En v0.1, ces batteries se chargent par les sources ; la charge depuis un générateur vanilla arrive en v0.2 (§ 9).* |
| **3. Premières sources** | Le carburant se raréfie. | Il pose des **panneaux photovoltaïques** sur un toit plat ou dans le jardin et les **branche** à l'onduleur (niv. 3), puis une **petite éolienne** (branchement niv. 2, fabrication niv. 3). Il apprend que la production dépend de l'heure, des nuages, de la neige et du vent. |
| **4. Base autonome** | Plus de carburant. | Il ajoute une **roue à aubes** sur une rive de rivière (branchement niv. 2, fabrication niv. 4), qui produit jour et nuit. Il dimensionne l'installation : assez de batteries pour la nuit, un onduleur assez puissant. Il entretient et remplace ce qui s'use. **Quand il part en expédition, la base continue de tourner** : le réfrigérateur reste froid. |
| **5. Fin de partie** (versions suivantes) | La base est stable. | Pompe électrique, capteurs et alarme, clôture électrifiée, relais pour un grand bâtiment. |

**Arbitrages proposés au joueur :**
- silence (onduleur et batteries) contre puissance (générateur) ;
- dimensionnement, car une nuit d'hiver dure environ 14 h (§ 3.2) ;
- entretien de tout ce qui s'use ;
- surcharge : un onduleur trop petit disjoncte.

---

## 2. Objets, recettes et appareils posés

### 2.1 Principes

- **Module de script** : `LiveWire`. Tous les noms ci-dessous sont propres au mod.
- **Placeholders.** Aucun modèle ni tuile définitif n'existe :
  - chaque objet d'inventaire utilise une **icône ou un modèle vanilla existant**, ou une **forme géométrique simple** ;
  - chaque appareil posé est une **tuile du mod** (`batman_livewire_01`, tiledef 7174) aux formes géométriques simples, rendue avec Blender (`source/tiles/build_livewire_tiles.py`) ;
  - tous sont marqués `placeholder` dans les scripts et dans ce document.
- **Objets vanilla réutilisés tels quels** : batteries de voiture `Base.CarBattery1/2/3`, `Base.ElectricWire`, `Base.ElectronicsScrap`, `Base.Calculator`, `Base.SmallSheetMetal`, `Base.SheetMetal`, `Base.Screws`, `Base.Pipe`, `Base.MetalBar`, `Base.Plank`, `Base.Nails`, `Base.Amplifier`, `Base.Speaker`, `Base.LightBulb`, `Base.Battery`, `Base.Glue`, `Base.Aluminum`, `Base.ScrapMetal`. Tous existent en 42.21 (`media/scripts/generated/items/normal.txt`, `drainable.txt`, `weapon.txt`).
- **Outils, par tag vanilla** : tournevis `base:screwdriver`, pinces `base:pliers`, marteau `base:hammer`. Syntaxe `craftRecipe` 42.21 : `item 1 tags[base:screwdriver] mode:keep` (`media/scripts/generated/recipes/recipes_traps.txt:99-121`).
- **Équipements : des meubles posables.** La recette donne un meuble `Base.Mov_LiveWire_*` (nom, poids et icône tirés de la tuile ; l'éolienne, dont la tuile porte `CustomItem`, prend le poids de son script). On le pose, le tourne et le ramasse avec le **curseur de meubles vanilla** : fantôme de la tuile, quatre orientations (deux pour les objets muraux), poser, tourner et ramasser exigent un tournevis (`PlaceTool`/`PickUpTool = Electrician`, D-59), sans niveau. Toutes les recettes et tous les raccordements demandent aussi un tournevis, sauf relier un baril à la pompe à eau. Le niveau d'Électricité se demande au **branchement** à un onduleur (§ 2.3, D-29). Ramassé, l'équipement garde son état.
- **Batteries : rangées dans une powerbank.** Une batterie ne se pose jamais au sol : on la range dans une powerbank, qu'on ouvre comme une caisse (§ 5.1). Elle reste un vrai objet, avec son icône et sa charge vanilla.

### 2.2 Objets d'inventaire

| Objet (`LiveWire.…`) | Nom FR (EN) | Type | Poids | Placeholder | Rôle |
|---|---|---|---|---|---|
| `VoltageTester` | Testeur de tension (Voltage Tester) | normal | 0,6 | icône et modèle de `Base.Remote`, **placeholder** | Diagnostic (§ 6.4) |
| `SolarCell` | Cellule photovoltaïque (Solar Cell) | normal | 0,1 | icône de `Base.ElectronicsScrap`, **placeholder** | Composant des panneaux |
| `DeepCycleBattery` | Batterie stationnaire (Deep-Cycle Battery) | drainable | 12 | modèle `CarBattery` vanilla (`WorldStaticModel = CarBattery`, `drainable.txt:2335-2351`), **placeholder** | Batterie longue durée |

Meubles posables (module `Base`, comme les `Mov_*` vanilla) : `Mov_LiveWire_SolarPanel`, `Mov_LiveWire_WindTurbine`, `Mov_LiveWire_WaterWheel`, `Mov_LiveWire_Inverter`, `Mov_LiveWire_PowerBank`, `Mov_LiveWire_Breaker`, `Mov_LiveWire_BatteryAlarm`. Noms dans `Moveables.json` (`Live_Wire_<CustomName>`).

**Aucun objet tagué `Generator`** n'est créé par le mod : poser au sol un tel objet créerait un générateur vanilla (NM-6).

### 2.3 Appareils posés

Un appareil posé porte une **marque Live Wire** (son identifiant) et est inscrit dans le registre du serveur.

| Rôle | Appareil | Aspect (**placeholder**) | Contraintes de pose et de branchement (niveau d'Électricité de celui qui branche) |
|---|---|---|---|
| Source | Panneau photovoltaïque | tuiles 0-3 (panneau incliné sur un châssis) | Dehors, à ciel ouvert (`sq:isOutside()`) ; toit plat accepté ; branchement niv. 3 ; pose sans niveau |
| Source | Éolienne | tuiles 4-7 (mât, nacelle, trois pales) | Dehors (`isOutside()`) ; bonus en hauteur (§ 3.3) ; branchement niv. 2, fabrication niv. 3 ; pose et ramassage sans niveau |
| Source | Roue à aubes | tuiles 8-11 (roue en bois, génératrice) | Dehors, niveau 0, case voisine d'une eau de rivière (§ 3.4) ; branchement niv. 2, fabrication niv. 4 ; pose et ramassage sans niveau |
| **Onduleur** | Onduleur (un seul modèle, D-17) | tuiles 12-15 (armoire grise, écran, voyants) | **N'importe quelle case de sol, intérieure comprise.** Aucun conteneur, pas de toxicité : ce n'est pas un générateur du moteur (`architecture.md`, § 1) ; mise en service (premier branchement) niv. 3 |
| **Onduleur** | Armoire onduleur (1.7.0) | tuiles 88-91 (grande armoire électrique de 2 m ; modèle définitif offert par PewPewCricket, licence MIT) ; 4 500 W, 60 W à vide, fabriquée à partir d'un onduleur | Comme l'onduleur ; mise en service niv. 3 |
| **Stockage** | Powerbank (4 batteries de voiture ou stationnaires) | tuiles 16-19 (bac de batteries) ; conteneur de la tuile `livewirepowerbank`, capacité 50 | N'importe quelle case de sol, intérieur compris ; branchement niv. 2 |
| Équipement | Disjoncteur | tuiles 20-21, objet mural (mur nord, mur ouest) | Sur un mur ; branchement niv. 3 |
| Équipement | Alarme de batterie faible | tuiles 22-23, objet mural | Sur un mur ; branchement niv. 2 |

Les règles « dehors » et « berge de rivière » s'ajoutent aux contrôles vanilla du curseur ; une case refusée est signalée en rouge dans le panneau d'information du curseur.

**Câblage (validé : D-3).**
- Chaque source, chaque powerbank et chaque équipement se raccorde à **un** onduleur par l'action « Raccorder ».
- Conditions : au plus `LinkRange` cases horizontalement (12 par défaut) et un écart d'au plus `LinkVerticalRange` étages (3 par défaut, réglable de 0 à 10 ; 0 = même étage). Même portée pour le couplage d'onduleurs. Les raccordements existants sont conservés si la limite est réduite.
- Coût : `Base.ElectricWire`, à raison de 1 fil pour 4 cases, arrondi au-dessus, au moins 1.
- Le fil revient au joueur qui défait le lien : débrancher, découpler, ramasser un équipement raccordé (un onduleur rend le fil de tout son réseau) ou raccorder l'équipement à un autre onduleur. Un équipement détruit perd son fil. Vaut aussi pour la borne et le tableau de LiveWire Extended.
- Pas de câble visible en v0.1.

**Réseau** = un onduleur, plus les sources, les powerbanks et les équipements raccordés à lui.

**Plusieurs sources par onduleur, rayon centré sur l'onduleur** (exigence de l'utilisateur, 2026-10-17) :
- **Sans limite de nombre.** On raccorde autant de sources que l'on veut à un même onduleur (panneaux, éoliennes, roues à aubes), et leurs productions s'additionnent.
- **Les sources se placent librement** dans la portée de câble : toit, jardin, à 12 cases au plus de l'onduleur.
- **Le rayon d'alimentation de la maison part de l'onduleur**, jamais d'une source. Le point d'alimentation est posé sur la case de l'onduleur (`architecture.md`, § 1.4).

### 2.4 Équipements optionnels

Le système de base reste **source → onduleur → maison**, avec une **batterie facultative**. Les sources ont toutes un micro-onduleur intégré (§ 3.1), qui n'est pas un équipement à part. Les équipements ci-dessous sont **tous optionnels** : aucun n'est nécessaire pour qu'une installation fonctionne. Chacun ajoute un seul avantage, facile à comprendre. Leur liste et leur version ont été validées (D-11).

| Équipement | Problème réglé | Effet en jeu | Niv. | Version proposée | Faisabilité |
|---|---|---|---|---|---|
| **Disjoncteur** (sécurité) | Une surcharge use l'onduleur (−3 d'état à chaque disjonction) | **Se fixe sur un mur, comme un vrai disjoncteur** (objet mural vanilla : mur nord ou ouest de sa case). Raccordé à un onduleur, il coupe **avant** l'onduleur : plus de dégât en cas de surcharge. Le réarmement reste manuel | 3 | 0.1 | Simple : règle du pas de simulation ; pose murale par le curseur vanilla (`MoveType = WallObject`) |
| **Ordinateur de gestion** | Le tableau de bord ne montre que l'instant présent | **Un vrai ordinateur de bureau du jeu** (`Mov_DesktopComputer`), trouvé dans une maison, raccordé à l'onduleur. Tant qu'il est alimenté, il ajoute au tableau de bord un **historique de 48 h** (un point par heure : production, consommation, stock) et une **prévision** : « les batteries tiendront jusqu'à l'aube » ou non. Avec le **délestage** (fonction logicielle, sans niveau requis : tout ordinateur raccordé déleste), il éteint une fois les lumières quand le stock passe sous 15 % (réarmé au-dessus de 30 %), pour garder le réfrigérateur. On peut aussi ouvrir le tableau de bord depuis l'ordinateur | 3 | 0.1 | Moyenne : l'historique est un tableau circulaire ; extinction des lumières sur le serveur par `IsoLightSwitch:setActive(false)`, qui se synchronise (`knowledge/power-and-lights.md:194-197`) |
| **Alarme de batterie faible** | On découvre la panne trop tard | Bip (son vanilla `TelevisionTestBeep`, coupé après 3 s) et message aux joueurs à moins de 30 cases quand le stock passe sous 20 %. Rappel toutes les 2 h de jeu tant que le stock reste bas ; réarmée au-dessus de 25 % | 2 | 0.1 | Simple : `notify` du serveur et son local du client |
| **Générateur de secours** | Plusieurs jours sans soleil ni vent vident les batteries | **Un générateur vanilla**, raccordé à l'onduleur (niv. 2). Le mod le **démarre** quand les batteries passent sous 20 % et l'**arrête** à 90 % (options `BackupStartPercent`, `BackupStopPercent`). En marche, il fournit 1 200 W au réseau et brûle 1 L d'essence pour 3 kWh, **en plus** de sa consommation vanilla pour les appareils qu'il alimente lui-même. Il reste un générateur vanilla : il faut le brancher (option vanilla), le remplir, il fait du bruit, s'use, et **il est toxique à l'intérieur**. Vide, débranché ou en panne : il ne démarre pas, et le tableau de bord le dit. Sans batterie, il ne démarre jamais | 2 | 0.1 | Moyenne : `IsoGenerator.setActivated`, `setFuel` (NM-32) |

**Règles communes :**
- un équipement optionnel se pose et se raccorde à un onduleur comme une source (même action, même fil) ;
- il s'use peu (−1 par 15 jours de jeu) ;
- il n'apparaît sur le tableau de bord que s'il est présent ;
- **au plus un exemplaire de chaque type par réseau** : un second n'apporte rien, et l'action « Raccorder » le refuse avec un message.

**Aspect** : l'ordinateur de gestion et le générateur de secours sont de **vrais objets vanilla**, non modifiés ; le raccordement est seulement noté dans leur ModData (`LiveWireComputer`, `LiveWireBackup`). L'alarme est une tuile murale du mod (boîtier blanc, gyrophare rouge), **placeholder**.

**Aspect du disjoncteur (placeholder)** : tuile murale du mod (coffret gris, rangée d'interrupteurs). On ne peut pas détruire à la masse un mur qui le porte.

**Recettes** : disjoncteur au § 2.5. Alarme de batterie faible : « Fabriquer une alarme de batterie faible » (niv. 2 : tournevis gardé, 1 déchet électronique, 1 fil électrique, 1 amplificateur). L'ordinateur et le générateur ne se fabriquent pas : on les trouve dans le monde.

### 2.5 Recettes

Les noms de recette sont les clés de `Recipes.json` (`java/zombie/core/Translator.java:561-569`). Toutes sont en `category = LiveWire` (onglet propre au mod), avec l'action `MakingElectrical`, comme `MakeTimer` (`recipes_traps.txt:99-121`).

| Recette | Niv. | Entrées (outils conservés entre crochets) | Sortie | XP |
|---|---|---|---|---|
| `LWMakeVoltageTester` | 1 | 1 `ElectronicsScrap`, 1 `ElectricWire`, 1 `LightBulb`, 1 `Base.Battery` ; [tournevis] | `VoltageTester` | 5 |
| `LWDismantleVoltageTester` | aucun | 1 `LiveWire.VoltageTester` ; [tournevis] | 1 `ElectronicsScrap` | 2 |
| `Base.DismantleElectronics` du jeu (« Démonter l'objet électronique »), inchangée | — | 1 objet électronique dont `Base.Calculator` ; [tournevis] | 1 `ElectronicsScrap` ; + 1 `SolarCell` par calculatrice (OnCreate vanilla enveloppé par Live Wire) | 2 |
| `LWMakeSolarPanelKit` | 3 | 10 `SolarCell`, 1 `SheetMetal`, 2 `ElectricWire`, 4 `Screws`, 1 `Glue` ; [tournevis, pinces] | `Mov_LiveWire_SolarPanel` | 15 |
| `LWMakeSolarCellFromScrap` | 3 | 5 `ElectronicsScrap`, 1 `Aluminum` ; [pinces] | 1 `SolarCell` | 4 |
| `LWMakeInverterKit` | 3 | 4 `ElectronicsScrap`, 2 `Amplifier`, 3 `ElectricWire`, 1 `SmallSheetMetal`, 4 `Screws` ; [tournevis, pinces] | `Mov_LiveWire_Inverter` | 25 |
| `LWMakeWindTurbineBlades` | aucun | 2 `SheetMetal`, 2 `Screws` ; [cisailles, marteau] | `LiveWire.WindTurbineBlades` | 0 |
| `LWMakeWindTurbineMast` | aucun | 1 `MetalPipe`, 2 `MetalBar`, 2 `Screws` ; [marteau, clé à tuyau] | `LiveWire.WindTurbineMast` | 0 |
| `LWMakeWindTurbineKit` | 3 | 1 jeu de pales, 1 mât, 2 `Base.Amplifier`, 3 `ElectricWire`, 4 `ElectronicsScrap`, 2 `Screws` ; [tournevis, pinces] | `Mov_LiveWire_WindTurbine` | 30 |
| `LWMakeWaterWheel` | 4 | 8 `Plank`, 20 `Nails`, 2 `Base.Amplifier`, 3 `ElectricWire`, 4 `ElectronicsScrap`, 1 `MetalBar` ; [marteau, tournevis] | `Mov_LiveWire_WaterWheel` | 30 |
| `LWMakePowerBankKit` | 2 | 2 `ElectronicsScrap`, 3 `ElectricWire`, 1 `SheetMetal`, 4 `Screws` ; [tournevis, pinces] | `Mov_LiveWire_PowerBank` | 8 |
| `LWMakeBreakerKit` | 3 | 2 `ElectronicsScrap`, 1 `ElectricWire`, 1 `SmallSheetMetal`, 2 `Screws` ; [tournevis] | `Mov_LiveWire_Breaker` | 8 |
| `LWMakeDeepCycleBattery` | 3 | 2 batteries de voiture (`CarBattery1/2/3` indifférentes), 2 `ElectricWire`, 1 `ScrapMetal` ; [pinces] | `DeepCycleBattery` (charge 0, état = moyenne des deux) | 20 |
| `LWDismantleWindTurbineBlades` | aucun | 1 `LiveWire.WindTurbineBlades` ; [tournevis] | 1 `SheetMetal`, 1 `Screws` | 1 |
| `LWDismantleWindTurbineMast` | aucun | 1 `LiveWire.WindTurbineMast` ; [tournevis, clé à tuyau] | 1 `MetalPipe`, 1 `MetalBar`, 1 `Screws` | 1 |
| `LWDismantleDeepCycleBattery` | aucun | 1 `DeepCycleBattery` ; [tournevis] | 1 `ScrapMetal` ; + 0 à 2 `ElectricWire` selon l'état | 2 |

- **Apprentissage (validé : D-6).** Recettes ouvertes dès leur niveau par `SkillRequired = Electricity:n` seul, sans `NeedToBeLearn` ni `AutoLearnAny` (2.1.2). En multijoueur, l'apprentissage automatique au chargement du monde ne se fait que sur le client (`IsoWorld.java:2277`) ; le serveur, qui valide le craft (`CraftRecipeManager.isValidRecipeForCharacter`), ne l'apprend qu'au gain de niveau suivant et refusait le craft sans message.
- **Équilibrage.** Les calculatrices sont la porte d'entrée du solaire (10 par panneau) ; au niveau 3, on n'en dépend plus.
- **Butin.** Cellules photovoltaïques : garages, ateliers, électriciens (`GarageTools`, `CrateTools`, `GarageMetalwork`, `MechanicShelfElectric`, `ElectricianTools`, `MetalShopTools`, `WireFactoryElectric`, `ToolStoreMisc`). Panneaux tout faits, plus rares : garages, ateliers, quincailleries (`GarageTools`, `CrateTools`, `GarageMetalwork`, `ToolStoreMisc`, `ToolStoreTools`). Disque du logiciel (Computer Mod seulement) : magasins et caisses d'informatique, bureaux.

---

## 3. Sources : la production

### 3.1 Unités et pas de simulation

- **Unités.** Puissance en watts (W), énergie en kilowattheures (kWh).
- **Pas de simulation.** Le serveur calcule toutes les **10 minutes de jeu** (`architecture.md`, § 4), **que des joueurs soient présents ou non**.
- **Météo globale.** Toute la carte partage la même météo (NM-12). Ce qui distingue deux appareils, c'est leur pose (ciel ouvert, rive), leur état et le niveau d'Électricité de celui qui les a branchés.
- **Formule commune** : `P = P_nominale × facteur_source × facteur_état × facteur_pose × multiplicateur_sandbox`.
  - `facteur_état = 0,5 + 0,5 × état/100`.
  - Un appareil d'état 0 est en panne et produit 0.
  - `facteur_pose` : voir § 4.3.
- **Micro-onduleur intégré à chaque source** (lissage). Chaque source contient un petit onduleur qui **lisse** sa production. Ce n'est ni un objet à poser, ni un équipement optionnel : il fait partie de la source.
  - La puissance fournie au réseau suit la puissance brute avec un temps de réponse de 30 minutes de jeu : `P_fournie ← P_fournie + (P_brute − P_fournie) × min(1, Δt / 0,5 h)`. Pour un pas de 10 minutes, l'écart se réduit d'un tiers à chaque pas.
  - Effet : un nuage qui passe ou une rafale de vent ne fait plus varier brutalement le courant. Au coucher du soleil, la production décroît en une demi-heure au lieu de tomber d'un coup.
  - Équilibre énergétique : le lissage décale l'énergie dans le temps ; l'écart sur une journée est négligeable (règle de mod, sans équivalent dans le moteur).
  - Le tableau de bord affiche la puissance **fournie** (lissée) ; l'inspection d'une source montre aussi la puissance brute.

### 3.2 Panneau photovoltaïque

`facteur_source = S(t) × (1 − 0,8 × nuages) × (1 − neige_sur_panneau)`

- **Courbe du jour** : `S(t) = max(0, sin(π × (t − aube) / (crépuscule − aube)))`.
  - `t` est l'heure décimale (`getGameTime():getTimeOfDay()`).
  - L'aube et le crépuscule viennent de `getClimateManager():getSeason():getDawn()` et `getDusk()`, en heures décimales (`java/zombie/erosion/season/ErosionSeason.java:165-195`). Ne pas utiliser `getGameTime():getDawn()`, qui est un entier figé (`java/zombie/GameTime.java:1154-1164`).
  - Le moteur ne calcule pas la hauteur du soleil (NM-12) : la sinusoïde en tient lieu.
- **Nuages** : `getCloudIntensity()`, de 0 à 1 (NM-12). Par ciel couvert, il reste 20 % de la production.
- **Neige sur le panneau** (règle de mod) :
  - pendant `isSnowing()`, elle augmente de 0,1 par heure × intensité ;
  - elle fond de 0,05 par heure au-dessus de 0 °C ;
  - l'action « Déneiger » la remet à 0.
- **Puissance nominale : 100 W.**
- **Ordres de grandeur** (panneau neuf, ciel clair) : à la latitude fixe de 38°, le jour dure environ 14,6 h au solstice d'été et 9,4 h au solstice d'hiver (`ErosionSeason.java:79-80`, `java/zombie/erosion/ErosionConfig.java:425`). Cela donne **≈ 0,93 kWh par jour d'été** et **≈ 0,60 kWh par jour d'hiver** avant rendement d'installation, soit ≈ 0,79 et 0,51 kWh avec le rendement de 0,85 (niveaux 0 à 6), et 60 % de ces valeurs par ciel moyennement nuageux.

### 3.3 Éolienne

`facteur_source = f(v)`, avec `v = getWindspeedKph() × (1 + 0,15 × min(z, 3))`.

- `getWindspeedKph()` va de 0 à 120 km/h (`java/zombie/iso/weather/ClimateManager.java:514-516`).
- La hauteur est une règle de mod : +15 % par étage, jusqu'au 3e.

| Vent `v` | `f(v)` |
|---|---|
| < 10 km/h | 0 |
| 10 à 30 km/h | `(v / 30)³` |
| 30 à 85 km/h | 1 |
| > 85 km/h | 0 (frein automatique) ; risque de dégât (§ 4.4) |

- **Puissance nominale : 400 W.** À 10 km/h, l'éolienne produit ≈ **15 W** ; à 15 km/h, ≈ **50 W** ; à 25 km/h, ≈ **231 W**. Le vent courant du jeu se situe surtout entre 5 et 25 km/h (`ClimateValues.java:265-270`), d'où la pleine puissance à 30 km/h.
- **Point incertain** : la répartition réelle du vent n'est pas connue. La base plafonne vers 78 km/h hors période météo (`java/zombie/iso/weather/ClimateValues.java:265-270`). Le prototype P5 la mesurera.

### 3.4 Roue à aubes

`facteur_source = saison × gel`

- **Site validé à la pose** :
  - case de terre au niveau 0 ;
  - une case voisine porte le drapeau `water` (`media/lua/shared/Fishing/FishingUtils.lua:4-9`) ;
  - cette case est une rivière selon `Fishing.isRiver(x, y)` (`media/lua/shared/Fishing/FishingZones.lua:40-47`).
- **Pas de lac ni d'étang** : refusés, car le courant moteur ne permet pas de distinguer rivière et lac (NM-13).
- **Saison** (règle de mod) : printemps × 1,2 ; été × 0,8 ; automne et hiver × 1,0.
- **Gel** : le moteur ne gèle jamais l'eau (NM-13). L'option `RiverFreeze` envisagée n'est pas implémentée.
- **Multiplicateur** : option `LiveWire.HydroMultiplier`.
- **Puissance nominale : 120 W, jour et nuit**, soit ≈ **2,9 kWh par jour**.

### 3.5 Exemple de bilan

Journée de référence : un réfrigérateur-congélateur toute la journée, 10 lumières pendant 6 h, la télévision pendant 3 h, plus la consommation à vide de l'onduleur (20 W). Les valeurs dépendent du profil de consommation (§ 5.3). La demande du soir exclut la consommation à vide de l'onduleur ; l'énergie par jour et la nuit d'hiver l'incluent.

| Profil | Demande le soir (hors à vide) | Énergie par jour | Nuit d'hiver (14 h) | Batteries pour la nuit |
|---|---|---|---|---|
| Ultra-réaliste 1993 | 1 300 W | 11,2 kWh | 9,2 kWh | ≈ 16 batteries de voiture ou 7 stationnaires |
| Réaliste 1993 | 810 W | 7,4 kWh | 5,9 kWh | ≈ 10 batteries de voiture ou 4 stationnaires |
| Valeurs du jeu (défaut) | 180 W | 3,8 kWh | 2,3 kWh | ≈ 4 batteries de voiture ou 2 stationnaires |
| Confort | 90 W | 2,1 kWh | 1,3 kWh | ≈ 3 batteries de voiture ou 1 stationnaire |

Production par jour des sources neuves, ciel dégagé, rendement d'installation de 0,85 et vent stable de 25 km/h au sol (231 W, soit 196 W après rendement) : panneau ≈ 0,79 kWh en été et 0,51 kWh en hiver ; roue à aubes ≈ 2,0 kWh en été et 2,4 kWh en automne ou en hiver ; éolienne ≈ 4,7 kWh dans les deux saisons (le vent réel varie).

| Installation | Été (kWh/j) | Hiver (kWh/j) | Suffisant pour (énergie par jour ci-dessus) |
|---|---|---|---|
| 4 panneaux | 3,2 | 2,0 | Confort en été, juste en dessous en hiver (2,1 nécessaires) |
| 6 panneaux + 1 éolienne | 9,5 | 7,8 | Réaliste 1993 dans les deux saisons |
| 1 roue à aubes + 8 panneaux | 8,3 | 6,5 | Réaliste 1993 en été, Valeurs du jeu en hiver |
| 2 roues à aubes + 9 panneaux | 11,0 | 9,5 | Réaliste 1993 dans les deux saisons ; Ultra-réaliste 1993 juste en dessous en été (11,2 nécessaires) |

Batterie de voiture standard : 0,6 kWh ; batterie stationnaire : 1,5 kWh (§ 5.1), neuves.

---

## 4. Compétence Électricité

### 4.1 Paliers

Les niveaux vanilla vont de 0 à 10 (`Perks.Electricity`, `java/zombie/characters/skills/PerkFactory.java:83`). Les références « I-n » de ce calendrier sont les identifiants historiques du programme initial ; elles sont distinctes des identifiants IXX du [suivi actuel](ameliorations-et-idees.md) et des sections de l'annexe de conception.

| Niv. | Débloque (version) | Effet continu |
|---|---|---|
| 0 | Lire un testeur : « alimenté / non alimenté » | — |
| 1 | Testeur de tension (I-1, v0.1) | Lecture détaillée de la case (§ 6.4) |
| 2 | Cellules de calculatrice ; **powerbank** (I-6, v0.1) ; chargeur de piles (I-2, v0.2) | Usure des batteries −5 % |
| 3 | Panneaux photovoltaïques (I-9, v0.1) ; **onduleur** (I-6, v0.1) ; éolienne (I-9, v0.1) ; batterie stationnaire (v0.1) ; pompe électrique (I-7, v0.2) ; cellules à partir de déchets (v0.1) ; désarmer une alarme (I-3, v0.3) | Rendement d'installation 0,85 |
| 4 | Réparer les appareils, dont les cuisinières (I-5, v0.2) ; reconditionner une batterie (v0.1) ; roue à aubes (I-9, v0.1) | Lecture de l'autonomie |
| 5 | — | — |
| 6 | — | Usure des batteries −10 % |
| 7 | Capteurs et alarme de base (I-4, v0.3) | Rendement d'installation 0,95 |
| 8 | Clôture électrifiée (I-8, v0.4) | Chance d'échec de réparation divisée par 2 |
| 9-10 | Onduleur relais : raccorder un grand bâtiment (I-10, v0.4) | Rendement d'installation 1,0 ; usure des appareils −25 % |

Depuis D-29 (2026-11-07) : poser et ramasser ne demandent aucun niveau. Les niveaux qui concernent un appareil (panneau 3, éolienne 2, roue 2, powerbank 2, disjoncteur 3, alarme 2, pompe 3) sont ceux de son **branchement** à un onduleur (§ 2.3). La fabrication garde ses niveaux.

### 4.2 Expérience

L'expérience est **toujours donnée sur le serveur**, car `addXp` est sans effet sur un client MP (`java/zombie/Lua/LuaManager.java:9300-9316`, `knowledge/combat-and-xp.md:24`). Pour repère, le vanilla donne 5 XP pour réparer un générateur (`ISFixGenerator.lua:71`).

| Geste | XP | Limite |
|---|---|---|
| Recette du mod | colonne XP du § 2.5 | — |
| Premier branchement d'une source (XP de l'appareil, une seule fois) | 10 (panneau), 20 (éolienne, roue) | — |
| Mise en service d'un onduleur (premier branchement) | 25 | — |
| Brancher un générateur ou un ordinateur vanilla | 3 (plus l'XP de l'onduleur si ce branchement le met en service) | — |
| Coupler deux onduleurs | 5 (plus l'XP de l'onduleur si due) | — |
| Inspecter un appareil (5 s) | 2 | 1 fois par appareil et par jour de jeu |
| Mesurer au testeur | 1 | 1 fois par case et par heure de jeu ; plafond global de 5 XP de base par joueur sur une heure glissante, conservé après reconnexion/redémarrage |
| Réparer | 5 + 1 par point réparé, au plus 15 | — |
| Reconditionner une batterie | 8 | — |
| Réarmer un onduleur disjoncté après avoir corrigé la surcharge | 5 | 1 fois par heure |

### 4.3 Effets du niveau à l'installation

- **Rendement d'installation.** Il est enregistré sur l'appareil à son premier branchement, selon le niveau d'Électricité de celui qui le branche (le meilleur niveau vu est conservé) : 0,85 (niv. 3 à 6), 0,95 (niv. 7-8), 1,0 (niv. 9-10). Il s'applique à la production d'une source et au rendement d'un onduleur (§ 5.2). Usure des appareils −25 % (niv. 9-10) et facteur d'usure de la batterie de la powerbank viennent aussi du niveau de celui qui branche.
- **Pas d'échec de pose** depuis 0.1.1 : la pose est celle d'un meuble vanilla, sans niveau requis (D-29).

### 4.4 Usure, pannes, réparation

| Appareil | Usure normale | Accélérateurs |
|---|---|---|
| Panneau | −1 par 10 jours de jeu | Orage, seulement si `StormDamage` est activée (désactivée par défaut) : 1 chance sur 20 par heure de perdre 5 |
| Éolienne | −1 par 4 jours de jeu | Vent > 85 km/h, seulement si `StormDamage` est activée : 1 chance sur 6 par heure de perdre 5 à 15 ; ignoré avec le frein manuel réversible |
| Roue à aubes | −1 par 5 jours de jeu | Dégel (si l'option est active) : −5 |
| **Onduleur** | −1 par 5 jours de jeu **en marche** | Charge > 80 % de sa puissance maximale : usure × 2 ; chaque disjonction : −3 |
| **Batterie** | Voir ci-dessous | — |

**Batteries.**
- **Où vivent la charge et l'usure.** La charge est portée par les utilisations de l'objet (`getCurrentUsesFloat`, de 0 à 1, `java/zombie/inventory/types/DrainableComboItem.java:91-100`). L'usure est portée par son état.
- **Usure par cycle complet équivalent** : `100 / durée de vie` points. Durée de vie : 150 cycles pour une batterie de voiture, 600 pour une batterie stationnaire.
- **Décharge profonde.** Une décharge en dessous de 20 % double l'usure du pas.
- **Capacité effective** = `nominale × (0,4 + 0,6 × état/100)`. Une batterie d'état 0 est morte.
- **Autodécharge** : 0,2 % par jour.

**Réparer** (appareil arrêté ou en panne) :
- coût : 1 `ElectronicsScrap` et 1 `ElectricWire` ;
- gain : `5 + niveau` points d'état ;
- échec : `max(5, 40 − 5 × niveau)` %, la pièce est perdue ;
- au-delà de 90 points, il faut « Remettre à neuf » (niv. 3 : 4 `ElectronicsScrap` et 2 `ElectricWire`), qui ramène l'état à 100.

**Reconditionner une batterie** (niv. 4, batterie en inventaire) :
- extension locale I12 après 1.5.0 : tournevis, 1 `ElectronicsScrap`, 1 `ElectricWire` et 0,5 l d'eau ;
- gain : +15 points d'état, sans dépasser 80 ;
- quatre réparations au plus par batterie ; batterie morte réparable au niveau 6 ;
- même objet, cycles conservés et énergie stockée inchangée. La charge en pourcentage
  diminue lorsque la capacité remonte. Une batterie morte repart vide.

**Panne d'onduleur** (état 0) : la base n'est plus alimentée. La production des sources est **perdue**, car l'onduleur assure aussi la charge des batteries ; les batteries gardent leur charge.

---

## 5. Batteries et onduleur : stocker, convertir, distribuer

### 5.1 Batteries : stocker

Les batteries se rangent dans une **powerbank** : un appareil posé, raccordé à l'onduleur comme une source, qui **s'ouvre comme une caisse**. On y glisse ses batteries à la souris, avec l'inventaire vanilla, et on les reprend de la même façon.
- **4 batteries comptées** par powerbank. Les suivantes, et tout objet qui n'est pas une batterie, sont ignorés ; le tableau de bord le signale.
- La charge d'une batterie apparaît dans son infobulle vanilla.
- **Retirer une batterie** de la powerbank la sort du réseau : son énergie part avec elle.
- **Plusieurs powerbanks** peuvent être raccordées au même onduleur.
- Une powerbank **ne se démonte que vide**.
- **Aucune batterie au sol** : une batterie posée par terre n'est jamais comptée.

| Batterie | Capacité nominale |
|---|---|
| `Base.CarBattery1` | 0,40 kWh |
| `Base.CarBattery2` | 0,60 kWh |
| `Base.CarBattery3` | 0,90 kWh |
| `LiveWire.DeepCycleBattery` | 1,50 kWh |

Les trois batteries vanilla ont le même `UseDelta`, donc ces capacités sont une règle de mod (`drainable.txt:2336-2390`).

- **Stock du réseau** : somme des batteries raccordées.
- **Répartition** : le surplus est réparti au prorata de la place libre de chaque batterie, et le déficit au prorata de sa charge.
- **Rendement de charge** : 0,90 (pertes chimiques).

### 5.2 Onduleur : convertir et distribuer

**Ce qu'il fait.** L'onduleur est le **cœur du réseau** : sources et batteries s'y raccordent. Il remplit deux fonctions :
- **conversion vers les batteries** : il régule la charge à partir de la production des sources ;
- **conversion vers la base** : il fournit le courant aux appareils, à partir de la production du moment, puis des batteries.

**Caractéristiques :**

| | Onduleur |
|---|---|
| Puissance maximale | 1 500 W |
| Rendement (selon le niveau de celui qui le branche) | 0,85 à 1,0 |
| Consommation à vide (en marche) | 20 W |
| Bruit | **très léger bourdonnement** |

- **Bruit.** Les zombies l'entendent dans un rayon de 2 cases (option `InverterNoiseRadius`). Les joueurs à moins de 12 cases entendent le **ronronnement de réfrigérateur vanilla `FridgeHumA`** (choix de l'utilisateur, D-8), joué localement par chaque client (`playSoundImpl`, sans paquet réseau).
- **Portée : toute la maison, sans câblage.** Il alimente **tous les appareils** dans un rayon de `GeneratorTileRange` (20 par défaut) et sur ±`GeneratorVerticalPowerRange` étages (3 par défaut) : réfrigérateurs, lumières, cuisinières, télévisions, radios, machines à laver. On ne raccorde aucun appareil de la maison un par un ; seuls les équipements du mod (sources, powerbanks, disjoncteur) se raccordent à l'onduleur (choix de l'utilisateur, 2026-10-17). Ce sont les réglages vanilla des générateurs (`java/zombie/SandboxOptions.java:248-249`), et ils s'appliquent donc aussi aux générateurs vanilla.
- **Pose : n'importe où, intérieur compris.** Il ne rend jamais le bâtiment toxique ; il se pose comme un meuble, sur une case de sol libre.
- **États** : marche, arrêt (manuel), **disjoncté** (surcharge), **en panne** (état 0), **à vide** (plus d'énergie disponible).
- **Plusieurs onduleurs.** Un réseau n'a qu'un onduleur en v0.1, mais une base peut avoir plusieurs réseaux. Les onduleurs relais arrivent en v0.4.

### 5.3 Consommation : profil choisi dans les options sandbox

- **L'état vient du moteur.** Un appareil est allumé quand `getGeneratorPowerConsumption() > 0` (NM-5) : le moteur décide toujours de ce qui consomme. Le **profil** `LiveWire.ConsumptionProfile` (D-28) fixe la puissance de l'appareil allumé (`shared/LiveWire/LW_Consumption.lua`).
- **Moyennes sur un pas de 10 minutes**, pas pointes de démarrage : un compresseur de frigo fonctionne par cycles.
- **Valeurs du jeu** (profil 3, défaut) : 1 unité moteur par heure = **1 000 W** (D-5), comme avant l'option. Aucune sauvegarde existante ne change.
- `LiveWire.PowerScale` multiplie le résultat du profil.

| Appareil allumé (valeur moteur) | Ultra-réaliste 1993 | Réaliste 1993 | Valeurs du jeu | Confort |
|---|---|---|---|---|
| Lumière, un interrupteur (0,002) | 100 W | 60 W | 2 W | 1 W |
| Radio sur secteur (0,01) | 40 W | 20 W | 10 W | 5 W |
| Télévision (0,03) | 120 W | 80 W | 30 W | 15 W |
| Réfrigérateur seul ou congélateur seul (0,08) | 130 W | 90 W | 80 W | 40 W |
| Réfrigérateur-congélateur (0,13) | 180 W | 130 W | 130 W | 65 W |
| Cuisinière électrique (0,09) | 3 000 W | 2 000 W | 90 W | 45 W |
| Micro-ondes (0,09, `IsoStove:isMicrowave`) | 1 500 W | 1 100 W | 90 W | 45 W |
| Lave-linge (0,09) | 700 W | 500 W | 90 W | 45 W |
| Sèche-linge (0,09) | 3 500 W | 3 000 W | 90 W | 45 W |
| Lave-linge séchant, lavage / séchage (0,09, `isModeDryer`) | 700 / 3 000 W | 500 / 2 000 W | 90 W | 45 W |
| Lave-linge + sèche-linge superposés, par moitié en marche (0,9 chacune) | 700 + 3 500 W | 500 + 3 000 W | 900 + 900 W | 45 + 45 W |
| Chargeur de batterie de voiture (0,05) | 250 W | 150 W | 50 W | 25 W |
| Appareil au gaz (`getPipedFuelAmount() > 0`, 0,03) et appareils d'autres mods | valeur moteur × 1 000 | idem | idem | moitié |

**Justification des valeurs 1993** (ordres de grandeur, non sourcés ligne à ligne) : ampoule à incandescence de 60 W (100 W pour un plafonnier) ; téléviseur cathodique de 63 cm ≈ 80 W ; réfrigérateur-congélateur américain du début des années 90 ≈ 1 100 kWh/an (≈ 130 W de moyenne), plus ancien ≈ 1 600 kWh/an ; cuisinière électrique en 240 V, 2 à 3 kW en marche ; sèche-linge électrique 3 à 5 kW ; micro-ondes 1 000 à 1 500 W absorbés ; chargeur de batterie de 10 A ≈ 150 W.

**Limites.**
- Un appareil de plusieurs cases (grille de sprites) compte une seule fois (D-31) : sur le premier objet consommateur dans l'ordre de la grille, c'est-à-dire la case d'origine dès qu'elle consomme (`LW_Consumption.countedPiece`). Les autres objets du meuble valent 0 W pour la facture, le détail par famille, les circuits et l'affichage. Si la case retenue est hors de la zone de tout onduleur, le meuble n'est facturé par aucun.
- Avec les profils 1993, une cuisinière ou un sèche-linge dépasse les 1 500 W d'un onduleur seul. La disjonction est voulue (onduleurs autonomes de l'époque) ; parade : onduleurs couplés ou cuisson au gaz.
- Le profil est relu à chaque mesure : un changement en cours de partie s'applique à la mesure suivante.

**Bilan d'un pas** de durée `Δt` (en heures) :
```
utile_de_la_production = min(production × eff_onduleur, demande)
manque                 = demande − utile_de_la_production         (pris aux batteries)
surplus                = production − utile_de_la_production / eff_onduleur
stock                 += surplus × 0,90 × Δt              (régulation de charge et pertes chimiques)
                         − manque / eff_onduleur × Δt
```
`production` est la puissance des sources (W), `demande` celle des appareils (W) et `eff_onduleur` le rendement de l'onduleur.
Le stock est borné entre 0 et la capacité. Un surplus quand tout est plein est affiché « production perdue ».

**Surcharge et manque d'énergie :**
- **Surcharge.** Si la demande dépasse la puissance maximale, l'onduleur **disjoncte** : la base n'est plus alimentée, il perd 3 points d'état, et il faut « Réarmer ».
- **Manque d'énergie.** Si la production du moment et le stock ne couvrent plus la demande, l'onduleur passe **à vide** : le courant disparaît. Il se rallume seul quand le stock dépasse 2 % de la capacité, ou quand la production lissée couvre la demande. Grâce au micro-onduleur de chaque source (§ 3.1), la maison ne clignote pas au passage d'un nuage.

**Installation minimale : une source et un onduleur, sans batterie.**
- La maison est alimentée tant que la production du moment, multipliée par le rendement, couvre la demande. Exemple : 3 panneaux par beau temps alimentent un réfrigérateur-congélateur à midi, mais pas la nuit.
- **La batterie est facultative** : elle ne sert qu'à garder le surplus pour plus tard.

### 5.4 Quand aucun joueur n'est dans la zone

L'installation **continue de fonctionner** (option `LiveWire.SimulateUnloaded`, activée par défaut, D-9) :
- **les sources produisent** selon la météo et l'heure réelles du jeu ;
- **les batteries se chargent et se déchargent** ;
- **l'onduleur consomme** selon la dernière demande mesurée quand la zone était chargée. Elle ne peut pas être remesurée quand personne n'est là, car les appareils ne sont pas chargés ;
- **les appareils de la maison restent alimentés** tant que l'énergie dure. Le réfrigérateur garde la nourriture au froid pendant l'absence, comme près d'un générateur vanilla. Si l'énergie s'épuise pendant l'absence, la maison est trouvée sans courant au retour ;
- **l'usure continue.**

Les coupures sont datées à l'épuisement du stock, même au milieu d'un sous-pas de
rattrapage : l'énergie restante sert jusqu'à cet instant. La météo et la demande
restent des moyennes de chaque sous-pas.

**Frigos et congélateurs** : au retour, le mod rejoue les changements de courant
depuis un historique privé de 60 jours de jeu. Avant la période conservée, il
utilise l'état à sa borne comme approximation. Une ancienne sauvegarde ne peut
récupérer les événements déjà perdus avant sa mise à jour. La table publique des
ancres conserve ses 16 changements, sans nouvelle diffusion périodique.

---

## 6. Interface

### 6.1 Menus contextuels (clic droit dans le monde)

Toutes les options sont dans un sous-menu **« Live Wire »**. Une option impossible est grisée, avec une infobulle qui dit pourquoi.

| Sur… | Options |
|---|---|
| Une case quelconque, testeur en inventaire | Mesurer |
| Une source, une powerbank, le disjoncteur, l'alarme | Le nom, puis l'état : « Raccordé à l'onduleur à N cases » (grisé) et « Débrancher de l'onduleur », ou « Non raccordé » et « Raccorder à un onduleur » → un onduleur à portée par ligne, « Onduleur à N cases (k fils) » ; « Aucun onduleur à moins de 12 cases » s'il n'y en a pas · Déneiger (panneau) · Inspecter · Réparer · Remettre à neuf |
| L'onduleur | Ouvrir le tableau de bord · Allumer ou Éteindre · Réarmer · « Raccorder un équipement » → chaque équipement libre à portée, avec distance et fils · « Débrancher un équipement » → chaque équipement raccordé · Inspecter · Réparer · Remettre à neuf |
| Une batterie en inventaire | Reconditionner |
| Un générateur vanilla (raccordé, ou onduleur à portée) | Générateur de secours → Raccorder à l'onduleur · Débrancher |
| Un ordinateur de bureau (raccordé, ou onduleur à portée) | Ordinateur de gestion → Ouvrir le tableau de bord · Raccorder à l'onduleur · Débrancher |
| N'importe où, en mode debug ou admin | Debug (§ 6.5) |

Poser, tourner et **ramasser** un équipement passent par le menu et le curseur de meubles vanilla. Poser et tourner ne demandent aucun niveau ; ramasser demande un tournevis, sans niveau. Le branchement exige le niveau de l'appareil (§ 2.3). Ramasser un onduleur débranche tout son réseau ; une powerbank ne se ramasse que vide (règle vanilla des conteneurs). « Démonter » (ferraille) et « Détruire » à la masse restent refusés (`architecture.md`, § 2.4). Les batteries entrent et sortent de la powerbank par l'inventaire vanilla (§ 5.1).

### 6.1 bis Nouveautés 0.1.2

- **Disjoncteur** : il saute à la place de l'onduleur (demande des appareils > 1 500 W, vérifiée à chaque pas de simulation, toutes les 10 minutes de jeu et juste après une action) ; « Réarmer le disjoncteur » sur le disjoncteur, refusé tant que la demande reste trop forte. Lampe rouge quand il a sauté.
- **Onduleur** : écran LCD (« Ouvrir l'écran de l'onduleur ») avec 5 pages, boutons < et >, bouton I/O et voyant (vert en marche, rouge à l'arrêt, orange clignotant en défaut), RESET quand il a disjoncté. Écran allumé sur la tuile quand il est en marche. « Afficher la zone alimentée » : cercle au sol. Bourdonnement du mod tant qu'il est allumé.
- **Voyants** : vert « raccordé » sur les sources et la powerbank ; pales de l'éolienne qui tournent avec le vent (au-dessus de 10 km/h).
- **Alarme** : bip à chaque pas tant que la batterie reste sous 20 %, jusqu'à « Couper la sonnerie » ; gyrophare allumé jusqu'au retour au-dessus de 25 %.
- **Logiciel de gestion** : vue complète, sur un ordinateur raccordé ; barres de production et de consommation à la même échelle. Avec le Computer Mod : disque, installation, application sur le bureau.
- **Frigos** : l'âge des aliments des frigos et congélateurs chargés est rattrapé juste avant chaque coupure ou retour du courant, comme avec un générateur vanilla.
- **Bourdonnement** : une case autour de l'onduleur seulement ; volume par joueur dans *Options > Mods* (0 = coupé). **Kit d'insonorisation** (niv. 2) posé sur l'onduleur : silence pour les joueurs et les zombies, usure +25 %.

### 6.2 Interface de gestion de l'onduleur

**Ouverture.** Fenêtre déplaçable, ouverte par « Live Wire » → onduleur → « Ouvrir le tableau de bord ».
- Elle est mise à jour toutes les 10 minutes de jeu tant qu'elle est ouverte.
- Elle se ferme quand le joueur s'éloigne de plus de 30 cases.

**Boutons :** Allumer, Éteindre, Réarmer. Chaque demande est revérifiée par le serveur. Depuis le logiciel de gestion, les boutons agissent de l'ordinateur de gestion raccordé (alimenté, joueur à 6 cases au plus), quelle que soit la distance ou l'étage de l'onduleur dans la portée du câble.

**Sections**, de haut en bas :

| Section | Contenu |
|---|---|
| **Onduleur** | Nom du réseau, modèle, état (en marche, arrêté, à vide, disjoncté, en panne), état d'usure |
| **Production et consommation** | Production actuelle en W, avec une jauge rapportée à la puissance nominale des sources. Consommation de la maison en W, rapportée à la puissance maximale de l'onduleur, avec une jauge bleue, orange au-delà de 70 %, puis rouge au-delà de 90 % (avec alerte de surcharge) |
| **Batteries** | Nombre de powerbanks, stock total en kWh et en %, avec jauge. Autonomie estimée, à partir du niveau 4. Une ligne par batterie : charge en % et état d'usure ; orange si l'état est sous 30. Alertes : batteries non comptées (plus de 4 par powerbank), production perdue (batteries pleines) |
| **Sources** | Groupées par famille : **Solaire**, **Éolien**, **Hydraulique**. Pour chaque famille : nombre de sources et puissance totale ; puis une ligne par source avec sa puissance fournie, son état et la neige sur un panneau. L'hydraulique affiche « dans une prochaine version » tant que la roue à aubes n'existe pas (v0.2) |
| **Maison alimentée** | La zone couverte (rayon et étages). Puis les appareils en marche, **regroupés par famille** : réfrigérateurs et congélateurs, lumières, télévisions, radios, cuisinières et micro-ondes, lave-linge et sèche-linge, chargeurs de batterie, autres. Pour chaque famille : nombre d'appareils et consommation |
| **Alimentation de secours** | Si un générateur est raccordé : état (recharge les batteries, en veille, plus de carburant, non branché, en panne), puissance, carburant en % avec jauge, seuils de démarrage et d'arrêt |
| **Ordinateur de gestion** | Sans ordinateur : comment en raccorder un. Ordinateur sans courant : le dire. Sinon : trois graphiques à barres sur 48 h (production, consommation, stock), la prévision jusqu'à l'aube, le délestage s'il est actif. Puis l'état de l'alarme (en veille, déclenchée) |
| **Équipements** | Le disjoncteur et l'alarme, s'ils sont raccordés, avec leur état |

### 6.3 Textes à traduire

Les clés suivent les préfixes imposés par `developpement.md`. La liste complète est dans `architecture.md`, § 7.

| Famille | Fichier | Exemples |
|---|---|---|
| Objets | `ItemName.json` | `LiveWire.VoltageTester`, `LiveWire.InverterKit` |
| Recettes | `Recipes.json` | `LWMakeInverterKit` |
| Menus | `ContextMenu.json` | `ContextMenu_LW_Root`, `ContextMenu_LW_Link`, `ContextMenu_LW_Reset` |
| Infobulles | `Tooltip.json` | `Tooltip_LW_NeedOutdoor`, `Tooltip_LW_NeedRiver`, `Tooltip_LW_NeedLevel` |
| Interface | `IG_UI.json` | `IGUI_LW_Dashboard_Title`, `IGUI_LW_Autonomy`, `IGUI_LW_Tripped` |
| Options | `Sandbox.json` | `Sandbox_LiveWire_PowerScale`, `…_tooltip`, `Sandbox_LiveWire_ConsumptionProfile_option1` à `_option4` (valeurs de la liste) |

**Vocabulaire FR vanilla** à reprendre : « Électricité » (`IGUI_perks_Electricity`, `media/lua/shared/Translate/FR/IG_UI.json:214`), « générateur », « brancher », « coupure d'électricité ».

### 6.4 Le testeur de tension

| Niveau | « Mesurer » sur une case |
|---|---|
| 0 | « Courant : oui / non » |
| 1+ | Source du courant : réseau public, générateur vanilla ou onduleur Live Wire |
| 2+ | Chaque appareil électrique de la case (vanilla ou déclaré par un autre mod), avec son nom et sa consommation en W, ou « à l'arrêt » ; un meuble de plusieurs cases se mesure sur n'importe laquelle (8 appareils au plus) |
| 4+ | Pour l'onduleur visé : production, demande, stock, autonomie |

**Avertissement de recouvrement** : « plusieurs sources alimentent cette zone » (§ 8.2).

---

### 6.5 Outils de debug

Pour tester sans attendre des jours de jeu. Sous-menu **« Live Wire » → « Debug »**, visible :
- en solo, seulement si le jeu est lancé avec `-debug` ;
- en multijoueur, seulement pour les **administrateurs** (capacité `ChangeAndReloadServerOptions`, que seul le rôle `admin` possède).

Le serveur revérifie ce droit à chaque commande et écrit chaque usage dans sa console.

| Outil | Effet |
|---|---|
| Donner un kit de test complet | Tous les équipements posables, tournevis, 20 fils, 10 déchets électroniques, testeur, 4 batteries de voiture, 2 batteries stationnaires |
| Afficher l'état du réseau | Résumé à l'écran, détail par source dans la console |
| Batteries à 100 / 50 / 15 % / vides | Règle toutes les batteries du réseau (15 % : déclenche l'alarme et le secours) |
| Faire tourner la simulation 1 h / 12 h | Rattrapage immédiat, comme après une absence |
| Réparer tout le réseau · Faire disjoncter | Tester l'usure, la réparation, le réarmement |
| Remplir le générateur de secours | Carburant au maximum |
| Reconstruire la liste des appareils et la zone alimentée | Refait l'inventaire de la demande et repose l'ancre |

Le réseau visé est celui de l'appareil cliqué, sinon celui de l'onduleur le plus proche.

Pour agir sur un seul appareil : **Live Wire → équipement → Debug : cet équipement**.
Actions : retirer 10 points d'état, fixer l'état à 50 % ou 10 %, mettre hors service
(0 %) et restaurer à 100 %. Elles fonctionnent aussi sans raccordement et distinguent
les powerbanks superposées. Elles modifient l'état de l'équipement, sans modifier
directement les batteries, créer des objets ou donner de l'XP. Restaurer un onduleur
cassé le laisse éteint. Les droits sont revérifiés par le serveur, avec proximité,
refuge autorisé et présence de l'objet chargé.

## 7. Options sandbox

Page `LiveWire`. Valeurs par défaut validées le 2026-10-17.

| Option | Type | Bornes | Défaut | Effet |
|---|---|---|---|---|
| `LiveWire.ConsumptionProfile` | liste | 1 – 4 | 3 | Profil de consommation : ultra-réaliste 1993, réaliste 1993, valeurs du jeu, confort (§ 5.3) |
| `LiveWire.PowerScale` | réel | 0,1 – 10 | 1,0 | Multiplie la consommation donnée par le profil |
| `LiveWire.SolarMultiplier` | réel | 0 – 10 | 1,0 | Production solaire |
| `LiveWire.WindMultiplier` | réel | 0 – 10 | 1,0 | Production éolienne |
| `LiveWire.HydroMultiplier` | réel | 0 – 10 | 1,0 | Production hydraulique |
| `LiveWire.BatteryCapacityMultiplier` | réel | 0,1 – 10 | 1,0 | Capacité des batteries |
| `LiveWire.BatteryWearMultiplier` | réel | 0 – 10 | 1,0 | 0 = pas d'usure |
| `LiveWire.DeviceWearMultiplier` | réel | 0 – 10 | 1,0 | Usure des sources et des onduleurs ; 0 = aucune |
| `LiveWire.InverterNoiseRadius` | entier | 0 – 10 | 2 | Rayon du bourdonnement entendu par les zombies ; 0 = silence |
| `LiveWire.LinkRange` | entier | 4 – 30 | 12 | Distance maximale de raccordement |
| `LiveWire.LinkVerticalRange` | entier | 0 – 10 | 3 | Écart maximal en étages pour les raccordements et couplages ; 0 = même étage |
| `LiveWire.WirePerTiles` | entier | 0 – 20 | 4 | Cases par fil électrique ; 0 = câblage gratuit |
| `LiveWire.StormDamage` | booléen | — | **faux** | Dégâts d'orage et de tempête (désactivés par défaut, choix de l'utilisateur) |
| `LiveWire.RiverFreeze` | booléen | — | faux | Gel des roues à aubes |
| `LiveWire.XPMultiplier` | réel | 0 – 10 | 1,0 | Expérience du mod |
| `LiveWire.SkillGates` | booléen | — | vrai | Faux = aucun niveau requis pour brancher ou mettre en service (la pose n'en exige pas) |
| `LiveWire.SimulateUnloaded` | booléen | — | vrai | L'installation fonctionne quand personne n'est à proximité |
| `LiveWire.GridCharging` | booléen | — | vrai | Recharge sur le réseau public tant qu'il fonctionne (onduleur dans un bâtiment, D-30) |
| `LiveWire.BackupStartPercent` | entier | 0 – 90 | 20 | Le générateur de secours démarre sous ce pourcentage de batterie |
| `LiveWire.BackupStopPercent` | entier | 10 – 100 | 90 | Il s'arrête à ce pourcentage |

- **Fichier** : `media/sandbox-options.txt` (`java/zombie/sandbox/CustomSandboxOptions.java:33-48`, `knowledge/mod-loading.md:146-152`).
- **Lecture** : `getSandboxOptions():getOptionByName("LiveWire.X"):getValue()`.

---

## 8. Multijoueur et compatibilité

### 8.1 Le multijoueur vu du joueur

- **Le serveur décide de tout** : production, stock, état, pannes, expérience.
- **Installations communes**, sous les règles de safehouse vanilla (`media/lua/client/ISUI/ISWorldObjectContextMenu.lua:211-214`). Pas de propriétaire en v0.1 (validé : D-7).
- **Délais** : une action prend effet à la réponse du serveur ; le tableau de bord peut avoir jusqu'à 10 minutes de jeu de retard.
- **Absence de tous les joueurs** : l'installation continue (§ 5.4). Si le serveur est mis en pause quand il est vide (`PauseEmpty`), le temps s'arrête, et l'installation aussi (`knowledge/api-42-21.md:177`).

### 8.2 Compatibilité avec les générateurs vanilla

- **Rien ne change pour eux.** Les générateurs vanilla gardent leur menu, leur carburant, leur bruit et leur toxicité. Live Wire ne crée aucun générateur du moteur.
- **Zone couverte par les deux.** Un générateur vanilla allumé et un onduleur peuvent couvrir les mêmes appareils :
  - le générateur vanilla les compte dans sa consommation de carburant (NM-5) ;
  - l'onduleur les compte aussi dans sa demande ;
  - **les deux paient donc**, et le testeur avertit.

  En v0.2, une bascule automatique mettra l'onduleur en veille quand un générateur vanilla tourne dans sa zone (D-10).
- **Réglages globaux partagés.** `GeneratorTileRange` et `GeneratorVerticalPowerRange` fixent aussi la portée de l'onduleur. `AllowExteriorGenerator` désactivé coupe le courant des cases extérieures pour les deux, car `haveElectricity` est faux sur une case `exterior` (`java/zombie/iso/IsoGridSquare.java:8223-8228`). `GeneratorFuelConsumption` n'a **aucun effet** sur Live Wire.
- **Autres mods d'énergie.** Aucune dépendance, aucun code repris (`developpement.md`). Un mod qui pose lui aussi des positions de générateur par script pourrait interférer (`architecture.md`, R-6).

---

## 9. Périmètre des versions (validé : D-1)

| Version | Contenu | Idées |
|---|---|---|
| **0.1 — Socle** | Testeur ; batteries posées et raccordées (vanilla et stationnaire), facultatives ; un onduleur ; panneaux ; éolienne ; roue à aubes ; disjoncteur (optionnel) ; tableau de bord ; usure, pannes, réparation, reconditionnement ; paliers et expérience ; sandbox ; EN et FR ; MP dédié ; fonctionnement sans joueur | I-1, I-6, I-9 (solaire, éolien, hydraulique) |
| **0.2 — Base autonome** | Charge des batteries depuis le réseau public (l'ordinateur de gestion, l'alarme et le générateur de secours sont avancés en 0.1, D-11, D-14) ; bascule automatique ; chargeur de piles (`IsoCarBatteryCharger`, NM-14) ; réparation des cuisinières et micro-ondes (NM-16) ; pompe électrique qui remplit un récupérateur au-dessus d'éviers raccordés (`IsoObject:addFluid`, `java/zombie/iso/IsoObject.java:2700-2721`) | I-2, I-5 (partiel), I-7 |
| **0.3 — Sécurité** | Désarmer l'alarme d'une maison (`BuildingDef:setAlarmed`, NM-15) ou d'un véhicule ; capteurs reliés à une lumière ou une sirène | I-3, I-4 |
| **0.4 — Fin de partie** | Clôture électrifiée ; onduleurs relais pour un grand bâtiment | I-8, I-10 |
| **Reportées sans date** | Dynamo à vélo : pas de vélo vanilla ; reste ouverte en manivelle, endurance contre courant (`CharacterStat.ENDURANCE`). Réparation des réfrigérateurs, télévisions et radios : le froid ne peut pas être bloqué depuis Lua (NM-16). Panneaux récupérés sur les toits : aucune tuile solaire vanilla trouvée (hypothèse) | I-9 (vélo), I-5 (réfrigérateurs) |
| **Après les modèles définitifs** | Tuiles définitives (les tuiles géométriques provisoires existent depuis 0.1.1) ; son propre de l'onduleur ; câbles visibles | — |

---

## 10. Fonctionnalités ajoutées après la 0.1

Conception et justification détaillées : [`annexes/conception/choix-et-extensions.md`](annexes/conception/choix-et-extensions.md) (idées 2 et 5). Guide du joueur : [wiki](wiki/fr/Home.md).

### 10.1 Pompe à eau (F20, version 1.2.0)

- Appareil posé `WaterPump`, Électricité 3 (fabrication et pose), raccordé à l'onduleur au fil électrique comme une source.
- Barils : collecteurs d'eau de pluie vanilla ou barils d'un mod (tout objet à fluide d'au moins 20 L), posés sur une des 8 cases voisines de la pompe, même étage ; 8 barils au plus ; 1 tuyau `Base.MetalPipe` consommé par baril, rendu au débranchement.
- Réservoirs relais invisibles de 25 L (option `PumpTankSize` : 25, 80, 150 ou 300 L) posés au-dessus des éviers, baignoires, douches et toilettes raccordés à moins de `PumpRange` cases (15 par défaut) et à 3 étages au plus : la plomberie vanilla y puise ; les robinets se raccordent à la clé à tuyau comme en vanilla.
- Seuls les relais qui alimentent un point d'eau déjà raccordé (clé à tuyau) sont remplis : un relais vide suffit à proposer « Raccorder », et l'eau des barils ne part pas dans les éviers non raccordés ni dans ceux des maisons voisines. Un point d'eau raccordé est alimenté dès la minute de jeu suivante. L'eau déjà présente dans un relais devenu inutile y reste.
- Consommation 250 W seulement pendant le pompage, débit 5 L par minute de jeu au plus ; arrêt quand tous les relais utiles sont pleins. Seule l'eau est déplacée ; l'eau croupie d'un baril sort propre au robinet (comportement vanilla).
- Aucun débit n'est accumulé au repos. En cas de chevauchement, la pompe raccordée
  et non cassée la plus proche du point sous le relais le dessert ; une égalité
  est départagée par identifiant. Les robinets qui partagent un relais gardent un
  propriétaire commun. Un transfert vers une autre pompe conserve le réservoir
  et son eau. Le nettoyage de désinstallation couvre tous les étages du chunk.
- Bourdonnement de moteur entendu à 4,5 cases ; bruit pour les zombies à 2 cases.
- Menu « Afficher les robinets alimentés » (points d'eau raccordés en bleu, points d'eau à portée non raccordés en gris) ; voyant bleu tant qu'au moins un robinet est alimenté.
- Action de debug et d'administration « Retirer tous les relais d'eau », à lancer avant de retirer le mod.
- Avec le mod LiveWater actif (`batman_LiveWater`), la recette `LWMakeWaterPump` est masquée du menu d'artisanat et refusée ; les pompes existantes, leurs barils et leurs relais continuent de marcher, ramassage et démontage compris ([ADR-003](ADR/termines/003-pompe-a-eau-et-livewater.md)).

### 10.2 Onduleurs en parallèle (F21, version 1.3.0)

- Jusqu'à 3 onduleurs esclaves couplés à un onduleur maître (4 par réseau), avec un kit de couplage (`LiveWire.CouplingKit`, Électricité 3) et du fil électrique.
- Capacité du réseau = somme des onduleurs en service (6 000 W au plus) ; une seule batterie de stockage et une seule zone alimentée, celle du maître.
- Chaque onduleur garde son interrupteur et son usure ; un esclave éteint ou en panne baisse la capacité, et le réseau disjoncte si la demande dépasse alors la capacité. Un esclave ne disjoncte pas seul : on réarme le maître.
- « Découpler » rend un esclave indépendant et rend le kit. Ramasser un esclave rend son kit ; ramasser un maître découple ses esclaves et rend un kit par esclave. Un onduleur détruit ne rend rien.
- Deux onduleurs indépendants dont les zones se chevauchent ne comptent plus deux fois un appareil : il est compté par l'onduleur allumé le plus proche.

### 10.3 Logiciel dans le Computer Mod (F22)

- Mods facultatifs : Computer Mod (`ComputerModkum`, Workshop 3725497089) et son extension Laptop (`ComputerModLaptop`, 3798992436). Sans eux, rien ne change.
- Le disque `LiveWire.MonitorDisk` n'apparaît dans le butin que si le Computer Mod est actif. Clic droit sur un ordinateur ou portable du Computer Mod avec le disque : « Installer le logiciel Live Wire ».
- Le logiciel s'ouvre comme une application de ce mod (icône de bureau, fenêtre, barre des tâches), avec le même contenu que le logiciel de gestion de Live Wire.

### 10.4 Modèles pour Project Viewpoint (F23)

- Mod facultatif livré dans le même objet Workshop : `batman_LiveWireViewpoint` (`require=atman_LiveWire`), modèles 3D de tous les équipements, voyants, pales et mousse d'insonorisation pour Project Viewpoint. Sans Project Viewpoint, il ne fait rien. Depuis l'ADR-005, Viewpoint (0.1.7 et plus) reçoit un paquet **LiveWire** qui réunit les modèles de LiveWire et de LiveWire Extended ; le mod l'inscrit lui-même au chargement de la partie (ADR-005 D05) et les modèles s'affichent sans réglage.
- Si LiveWire Extended est actif, il ajoute les modèles de la borne électrique et des trois tableaux électriques (manifeste séparé `extended.properties`, enregistré seulement dans ce cas).

## 11. Fonctionnalités de la version 1.6.0 (campagne IXX)

Fonctionnalités intégrées à la version mineure 1.6.0, publiée sur le Workshop le 2026-10-25.
La validation reste limitée aux preuves consignées dans le bilan de tests.

- **F24 — Lire son réseau (I01–I05).** Sur l'onduleur, afficher/masquer la carte
  des consommateurs ou les raccordements. Vert sous 50 W, orange jusqu'à 300 W,
  rouge au-delà ; gris pour un autre propriétaire. Survol : catégorie, watts,
  coordonnées. Câbles colorés par rôle, pointillés entre étages. Le logiciel donne
  les listes paginées des consommateurs et les trente derniers événements, datés
  en jours d'âge du monde et heure du jeu. Le LCD affiche le nom et le dernier
  événement ; inspection et alarme portent aussi le nom. Renommage livré conservé.
- **Prévisions (I03).** Ordinateur alimenté requis. Aujourd'hui, demain et
  après-demain : kWh par famille, demande moyenne disponible sur 48 h, estimation
  de suffisance du stock. Projection horaire partageant les règles de production
  et de stockage, capacités et pertes. Les chiffres journaliers couvrent 24 h ;
  le contrôle de réserve commence maintenant. Météo moyenne et entretien constant :
  estimation, jamais garantie contre rafales, entretien négligé ou panne.
- **F25 — Production entretenue (I07, I09, I14).** Sud 100 %, nord 55 %, est/ouest
  85 %, pic décalé de deux heures vers matin/soir. Orientation à la pose et à
  l'inspection. Poussière +1,2 point/jour, +2,4 en automne, plafond 50 % ; pluie
  partiellement nettoyante. Nettoyer avec chiffon conservé et 0,5 L d'eau retire
  neige et saleté ; XP plafonnée par panneau et jour. Déneigement ancien conservé
  pour la neige seule. Frein manuel réversible sans niveau requis : voyant clignotant si serré ;
  avertissement à l'arrivée d'un orage si une éolienne est libre. Le dépôt de suie
  autour d'un incendie n'est pas modélisé dans ce lot.
- **F26 — Batteries (I10–I12).** Froid désactivé par défaut : powerbank extérieure,
  capacité accessible −20 % à 0 °C, −40 % à −15 °C ; réserve conservée hors
  autodécharge/usure et récupérable au dégel. Powerbank intérieure inchangée.
  Tester en inventaire avec le testeur : niveau 1 charge, 3 énergie/capacité/état,
  5 cycles et durée restante estimée. Réparation : § 4.4. Charge, état, cycles et
  nombre de réparations sont distincts.
- **F27 — Maintenance (I13, I15).** Équipement hors d'usage : il se ramasse
  (tournevis) et se démonte par sa recette `LWDismantle*`, qui rend des pièces
  électroniques selon son état. Risque électrique activé par défaut :
  raccorder, débrancher ou réparer un équipement raccordé
  présente un risque de décharge de 50/42/33/25/17/8 % aux niveaux 0 à 5, nul dès 6.
  Seul l'arrêt explicite de l'onduleur maître isole les interventions ; principal,
  circuits ouverts, disjonction, panne ou stock vide ne suffisent pas. Brûlure et
  douleur de la main du tournevis, objets tenus lâchés, action interrompue avant
  dépenses. Le tournevis est requis au débranchement. Les réparations réussies
  donnent de l'XP d'Électricité, comme toutes les recettes ; pales et mât : 2 XP
  chacun. Les règles complètes figurent dans le guide joueur d'entretien.

- **F28 — Tableau (I21).** Façade graphique inspirée du LCD, ouverte sur
  le disjoncteur, avec une plaquette « legrand » rouge et noire sur fond blanc ;
  nom, LCD de puissance instantanée, protection, modules et leviers, circuit lumières
  réel, principal coupant l'ancre et réarmement de surcharge. Le principal laisse
  produire et charger ; les autres alimentations restent indépendantes.
  Deux circuits persistants : lumières et équipements, soit quatre combinaisons.
  Frigos/congélateurs cessent de refroidir ; TV/radios secteur, cuisson, machines
  à laver/sécher et chargeurs s'arrêtent ; pompes à carburant et pompes Live Wire
  ne distribuent plus. Les appareils déjà éteints restent éteints au rétablissement.
  Appareils sur piles et organes du réseau exclus. Les cycles natifs redémarrent
  leur durée ; la chaleur résiduelle d'un four n'est pas supprimée artificiellement.
  Le tableau le plus proche possède l'appareil, indépendamment d'une panne
  temporaire de courant ; la demande reste facturée à une seule ancre alimentée.
  Voir [preuves et portée](annexes/recherches/circuits-42-21.md), notamment pièces,
  recouvrements, couplage, historique alimentaire et alimentations vanilla.
  Le LCD remplace les rouleaux : éclairage, équipements (pompes LiveWire incluses)
  et total en watts. Il reprend la dernière mesure de la simulation, sans cumul
  de kWh ; ni charge des batteries, ni pertes ou veille de l'onduleur. Une coupure
  sans charge résiduelle affiche « 0 W / coupé ». À la réouverture, l'ancien
  instantané est écarté ; « Actualisation… » et des tirets indiquent une mesure
  indisponible jusqu'à la reconstruction puis la mesure de l'inventaire chargé.
  Les réseaux couplés utilisent le maître. En recouvrement, le LCD garde la
  consommation réellement attribuée à son ancre : une charge d'un autre tableau
  alimentée par ce réseau reste visible, même avec un de ses circuits ouvert.
  Fenêtre ouverte (D-60) : appareils de la région desservie teintés — rouge non raccordé
  (sans courant), vert ce tableau, bleu disjoncteur ouvert, gris autre tableau du bâtiment ;
  un module sans appareil a son étiquette orange et « Aucun appareil raccordé ».
  Rendu commun « coffret dessiné » (D-54) : le disjoncteur est un coffret crème à capot fumé, avec une plaque du
  fabricant « legrand », un renfoncement, un rail avec ses modules à droite et l'afficheur LCD à gauche ; le texte
  d'aide et les boutons sont dans le coffret. Le tableau d'Extended (§ 16) prend le même coffret et le même dessin.
  Taille de référence 750 × 477 px à taille de police normale (454 px avant), largeur inchangée. Les textes trop
  longs sont abrégés avec « … » (texte complet en infobulle). La fenêtre s'adapte à la taille de police et au
  facteur d'échelle de l'interface, et passe sans capot si elle ne tient pas à l'écran.

**I18** : API publique v1 pour les extensions, dans les
[contrats techniques](specifications-techniques.md#api-publique-v1). Elle n'expose
ni outils admin ni références au registre mutable.


## 12. Accès direct et raccordements (F29, complément local)

- Clic gauche simple à proximité : LCD de l'onduleur, LCD de la powerbank,
  tableau du disjoncteur, LCD individuel des panneaux solaires, éoliennes,
  roues à aubes, pompes et alarmes ; avec LiveWire Extended, fenêtre du tableau
  électrique (non raccordé : message « Raccordez d'abord le tableau à un onduleur »).
  Aucun déclenchement en visée, en construction,
  en pause, à travers un obstacle ou dans un refuge interdit. Le clic souris
  utilise le joueur 0, comme le vanilla ; les menus restent disponibles aux
  autres joueurs locaux.
- Menu contextuel : une seule ouverture par destination. « Ouvrir l'écran de
  l'onduleur », « Ouvrir le tableau électrique » ou « Ouvrir le panneau », plus
  une entrée distincte « Raccordements ». Un onduleur couplé ouvre le maître ;
  deux powerbanks superposées restent distinctes.
- Powerbank : état propre de l'équipement, charge utile en pourcentage et kWh,
  capacité utile, réserve liée au froid, places occupées/excédentaires ; boutons
  précédent/suivant pour charge et état des batteries, distincts de ceux du rack.
  Fonctionne raccordée ou indépendante. Transferts dans l'inventaire vanilla.
- Sources : LCD avec état, production mesurée propre à l'appareil et puissance
  nominale. Solaire : encrassement et neige ; éolienne : frein serré/desserré.
  Le relevé provient de la simulation existante, sans calcul de production par
  l'interface. Sans raccordement, cassé ou frein serré : production nulle.
- Pompe : son état, son débit d'eau mesuré en L/h et sa consommation en watts.
  Elle consomme de l'électricité ; son écran n'affiche pas de production électrique.
  Les valeurs proviennent des mesures existantes, sans déplacement d'eau à la lecture.
  Circuit équipements/principal ouvert, panne ou absence de courant : zéro service.
- Alarme : son état propre et son état d'alarme ; aucun watt de production fictif.
- Chaque panneau possède un bouton « Raccordements ». Depuis un équipement,
  il ouvre le choix d'onduleur pour **cet appareil uniquement**. Depuis l'onduleur,
  il conserve la liste **globale** des équipements à portée du réseau choisi.
  Les équipements d'un autre réseau sont signalés, sans reprise automatique.
  Les actions conservent déplacement, fils, durées, compétences et validations.
- Tableau non raccordé : état consultable, leviers indisponibles. État propre de
  chaque appareil affiché en pourcentage ; zéro reste 0 %, donnée inconnue « -- % ».
- Consommateurs (F24) : teinte « ghost » sur le sprite réel, sans copie de meuble :
  vert <50 W, orange 50–300 W, rouge >300 W ; bleu arrêté/non servi, gris autre réseau.
  Les watts exacts restent dans le logiciel. Silhouette absente ou ambiguë ignorée.

Les lectures LCD sont bornées à l'appareil ouvert, à deux secondes réelles
d'intervalle ; la cadence physique de la simulation reste inchangée. Les écrans
se ferment hors de portée et ignorent les callbacks/réponses après fermeture.

Implémentation locale ; état des tests réels dans le [bilan](annexes/tests/validation.md).


## 13. Powerbanks superposées (F30)

Deux powerbanks peuvent être posées sur la même case, l'une au-dessus de l'autre,
avec le curseur de meubles vanilla. Chaque banque conserve son conteneur de capacité
50 et ses quatre emplacements actifs : huit emplacements par pile, dans la limite
native du poids des batteries. Une troisième est refusée. Le support doit être le
sol ou une autre powerbank ; les autres types de meubles ne sont pas acceptés comme
socle pour une nouvelle banque.

Les banques restent deux équipements indépendants, à raccorder chacun à l'onduleur.
Le LCD propose Banque 1/2 et Banque 2/2 (ordre du bas vers le haut), sélectionne le
conteneur correspondant dans le butin et affiche les batteries de cette banque.
La liste de raccordement distingue les banques par leur position dans la pile.

Le meuble inférieur ne peut être ramassé, tourné ou démonté pour pièces tant qu'un
objet repose dessus. Les règles vanilla imposent aussi de vider le conteneur avant
ramassage ou rotation. Aucune batterie ni charge n'est ajoutée à la pose.

Les anciennes powerbanks conservent objets, contenus, identifiants et raccordements.
Un redémarrage complet charge les nouvelles propriétés de tuiles. Rendu et scénario
réel de pile à confirmer manuellement ; voir le bilan de validation.

## 14. Découverte d'équipements et pièces (F31)

La page sandbox LiveWire propose **Fréquence des équipements et pièces LiveWire**, de
0 à 20, avec **5 par défaut** et **0 = aucun**. Elle multiplie les poids des panneaux, testeurs,
batteries stationnaires, onduleurs, disjoncteurs, powerbanks, alarmes et éoliennes.
Trois options s'y ajoutent, de 0 à 10 avec **1 par défaut** : **Butin solaire** (cellules
et panneaux tout faits), **Butin éolien** (éoliennes, pales, mâts) et **Butin hydraulique**
(roues à aubes) ; chacune multiplie en plus les poids de sa famille, et 0 la supprime.
L'appareillage universel et LiveWire Extended ne suivent que le multiplicateur global.
Les lieux sont élargis aux rayons d'électronique et d'appareils, aux caisses
d'électronique, de mécanique et de métallerie, aux outils de garage et de
quincaillerie ; les batteries stationnaires peuvent apparaître parmi le matériel
de camping. Aucun emplacement ne garantit une découverte.

Redémarrage complet requis après changement ; l'option s'applique aux futurs
tirages et à la réapparition vanilla si activée, sans remplir les conteneurs déjà
fouillés. Les anciennes sauvegardes sans option utilisent 5. Les réglages vanilla
restent actifs. Cellules, pales et mâts LiveWire inclus ; entrées vanilla et CD inchangés ; roues à aubes trouvables, pompes à fabriquer.
Seuls les objets propres au mod sont concernés. Aucun ingrédient ou équipement
vanilla n’est ajouté, retiré ou repondéré, même dans les rangements techniques. Les cellules ont quatre catégories
supplémentaires. Les listes et estimations sont dans le [guide du butin](wiki/fr/09-tables-de-butin.md).

## 15. Fabrication et accessibilité des sources (F32)

Branchement de l'éolienne et de la roue à aubes à Électricité 2 ; pose et ramassage
sans niveau, sur leurs quatre orientations. Fabrication à 6 et 7 conservée. Pales et mât sont des objets
d'inventaire fabriquables sans niveau électrique ou trouvables.
L'assemblage de l'éolienne consomme ces pièces et deux amplificateurs vanilla ;
la roue consomme aussi deux amplificateurs. Le démontage vanilla d'un haut-parleur
donne un amplificateur et un déchet électronique ; ses règles sont conservées.
La fréquence des amplificateurs vanilla reste inchangée.
Éoliennes complètes : poids 0,3–0,5 dans dix listes ; roues : 0,3–0,5 dans sept.
Les nouveaux composants sont plus fréquents ; l'option de butin ×5 s'applique.
Les règles de vent, production, frein et pose près d'une rivière sont conservées.
Les objets finaux et les installations existantes restent compatibles.

### Démontage du testeur de tension

Le testeur LiveWire peut être démonté dans l'artisanat sans niveau requis, avec
un tournevis conservé. Il est consommé et rend un seul déchet électronique.
Les autres ingrédients de fabrication ne sont pas restitués. Ce complément à
l'entretien et aux recettes de F32 utilise le même parcours natif autoritaire.

### Démontage des pièces intermédiaires — D-64

Les pales d'éolienne, le mât d'éolienne et la batterie stationnaire se démontent
dans l'artisanat, sans niveau requis, avec un tournevis conservé (une clé à tuyau
pour le mât). Les pales rendent une plaque en métal et une vis, le mât un tuyau,
une barre en métal et une vis, la batterie un déchet métallique et, selon son
état, jusqu'à deux fils électriques. Chaque recette rend moins que sa fabrication.
La cellule photovoltaïque reste indémontable.

### Icônes des recettes

Chaque équipement posable dispose d'une icône de résultat dans l'artisanat,
correspondant à son apparence actuelle. Les sept icônes manquantes sont extraites
des sprites du mod ; l'icône existante de l'éolienne est conservée. Les objets
d'inventaire gardent leurs icônes déclarées. La récupération d'une cellule affiche
la cellule, plutôt que la calculatrice consommée. Redémarrage complet nécessaire.


### Voyants dans le monde et couleur du LCD pompe — F29

La pompe ouvre déjà son LCD par le clic direct ; ce parcours est conservé.
Son fond LCD est bleu, avec texte sombre. Le voyant bleu sur l'objet posé indique
qu'elle est alimentée : onduleur en marche, distribution et circuit équipements
actifs, pompe intacte et service non désactivé. Il reste allumé au repos, sans
baril ou point d'eau raccordé. Une coupure lumières seule ne l'éteint pas.

Le disjoncteur posé montre un voyant vert quand le réseau distribue du courant
et que le tableau est intact ; les deux circuits peuvent être ouverts sans
éteindre ce voyant. Principal coupé ou absence de courant : voyant éteint.
Le voyant rouge existant reste prioritaire en cas de disjonction. Un voyant
éteint ne valide pas une intervention sûre : éteindre l'onduleur avant entretien.

Le libellé français du débit utilise « d'eau » avec apostrophe simple, compatible
avec la police LCD. Aucun nouveau éclairage du sol, bruit, consommation ou
traitement par image n'est ajouté.

## 16. LiveWire Extended, module facultatif (F33, D-31 à D-65)

Mod `batman_LiveWireExtended`, livré avec Live Wire, qui le requiert. Sans lui, la couverture d'un onduleur reste le
disque de D-12. **Avec lui, aucun onduleur n'a de disque (D-44)** : le courant n'arrive que dans les bâtiments
raccordés et les zones des bornes. Guide joueur : [wiki](wiki/fr/14-livewire-extended.md).

- **Ajout à une partie en cours (D-65)** : une fois par monde, au premier démarrage, l'autorité raccorde à chaque
  onduleur déjà posé le lieu de sa case (bâtiment de la carte avec ses caves, ou enceinte de joueur chargée). Un
  onduleur dehors, ou dans un lieu déjà alimenté par un autre, reste à raccorder par le joueur.

- **Bâtiment entier** : sur l'onduleur, « Raccorder le bâtiment » (Électricité 3, tournevis, sans fil, D-59) alimente tous les
  étages, le sous-sol et une bande extérieure (`LiveWireExtended.BuildingBand`, 0 à 8, défaut 0 depuis le 2026-11-09) du bâtiment où se
  trouve l'onduleur, sinon du plus proche à portée de raccordement. Arrondi aux blocs de 8 × 8 cases du moteur. Un
  bâtiment par onduleur au plus ; facture, disjoncteur, délestage et attribution à l'onduleur allumé le plus proche
  inchangés. Sur serveur dédié, les constructions des joueurs n'ont pas de `BuildingDef` : la borne les couvre.
- **Borne extérieure** : objet posable (pose et ramassage au tournevis), recette niveau 3, butin. Raccordée à un
  onduleur par les règles de câble de Live Wire (portée, étages, fils, niveau 3), elle alimente son bloc, puis la zone
  tracée par le joueur : 2 × 2 blocs au plus, chacun à un bloc au plus de celui de la borne, à l'étage de la borne
  ±`GeneratorVerticalPowerRange`. Aperçu des blocs réellement alimentés.
- **Relais** : une borne raccordée posée dans un bâtiment ou contre lui (2 cases) le raccorde, alimenté par son onduleur.
- **Tableau électrique (D-62)** : un tableau fabriqué, qui n'est pas étanche, ne se pose que sur la face intérieure d'un mur ; sur une face extérieure, le
  curseur de meubles le refuse et affiche la raison en rouge (`Tooltip_LWX_BoardNeedIndoor`). Il dessert le lieu de
  sa case : bâtiment de la carte (tous les étages, et la cave qui est sous lui : une cave vanilla est un bâtiment à part
  que le jeu ne fusionne pas, elle compte avec la maison qui la recouvre), sous-sol ou maison créés par l'éditeur
  de pièces du jeu (Basement Building ; sa cave sous une maison de la carte compte aussi avec elle), ou construction de joueur close et couverte (tous ses étages empilés, et la cave creusée sous elle qu'aucune maison de la carte ne recouvre : une cave de Basement Building sous une maison de joueur compte avec cette maison), en solo,
  sur le client et sur serveur dédié. Les cases « emptyoutside » (cours, porches) sont dehors ; les pièces sans
  réseau public (`derelict`) sont dedans. En MP, le curseur du client accepte toute case sous un toit hors bâtiment de la carte
  (il n'apprend qu'à la reconnexion qu'une maison de joueur toute neuve est close) ; le serveur juge à la fin de l'action et
  dit au joueur pourquoi il refuse. Un coffret vanilla est étanche et non déplaçable : posé par la carte sur une façade, il dessert le
  bâtiment de l'autre côté de son mur ; un coffret de façade reste le tableau de sa maison. Un tableau fabriqué dehors
  (mur ouvert après la pose) ne dessert rien et sa fenêtre le dit. Les bâtiments construits par les joueurs ne
  reçoivent pas de tableau de maison.
- **Agrandissement sur place (D-55)** : un tableau posé par le joueur passe de 8 à 16 modules, puis de 16 à 24, sans être
  démonté. Clic droit sur le tableau > « Agrandir le tableau (8 → 16 modules) » ; le menu affiche la taille suivante.
  Conditions : Électricité niveau 3, un tournevis gardé dans l'inventaire, et **1 petite plaque en métal** et **4 vis**
  consommées. Le tableau garde sa place et son orientation ; disjoncteurs, étiquettes, appareils raccordés et
  raccordement à l'onduleur sont conservés, et les nouveaux modules sont vides. Un tableau de 24 modules ne propose plus
  l'action, et un coffret électrique du jeu (8 modules) ne s'agrandit pas. Si une condition manque, l'action est grisée et
  le menu dit laquelle. Le serveur refait les mêmes contrôles avant de consommer quoi que ce soit. Preuves en jeu : solo
  (`20261109-225105-sp-703b84481559`) et multijoueur (`20261112-000557-mp-af6a0f2ed83c`).
- **Fenêtre du tableau (D-54)** : même coffret et même dessin que le disjoncteur de Live Wire (§ 11, F28). L'en-tête
  indique « Tableau électrique : N modules occupés sur M », la plaque du fabricant est « legrand ». La grille montre 8, 16
  ou 24 modules, en rangées de 8 sur rails DIN (sur un écran trop bas pour la police choisie, par exemple un Steam Deck
  en 1280 × 800 avec une police de 33 px, des rangées plus longues : 24 modules sur 2 rangées de 12, 16 sur une seule) ; chaque module a son levier, sa bande et sa plaque de calibre (15 A bleu,
  20 A jaune, 30 A vert). Sans sélection, l'afficheur donne le total du tableau et les boutons sont visibles mais grisés ;
  avec un disjoncteur sélectionné, il donne sa charge, son intensité et son énergie du jour. Si la fenêtre ne tient pas à
  l'écran, elle passe sans capot.
- **Affichage** : contour des blocs ajoutés dans « Afficher la portée », lignes des zones sur la page 4 de l'écran.
- **Démontage (2026-11-12)** : borne et tableaux de 8, 16 et 24 modules se démontent dans l'artisanat, au tournevis
  conservé, sans niveau ; chaque recette rend moins que sa fabrication. Disjoncteurs et interrupteurs crépusculaires
  se retirent du tableau dans l'inventaire, sans recette de démontage.
- **Retrait** : avant de décocher le sous-mod, un administrateur (tout joueur en solo) remet tous les disjoncteurs en
  service depuis le menu d'un tableau (E23) ; décocher le sous-mod ramène ensuite au disque au chargement suivant de la
  zone, sans courant résiduel ; les données de Live Wire ne changent pas. Incompatible avec LG Extended Electricity et
  Knox Power (D-40).
- **Lampadaires** : reportés (décision du 2026-11-08).
