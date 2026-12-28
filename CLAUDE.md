# CLAUDE.md

**UrPlus** (visningsnavn "Ur"): native iPhone-app (SwiftUI, iOS 26, SideStore), der ligner iPhonens Ur og viser tilskuerens valg. Dansk UI. Se README.md.

Basis og fælles regler: https://github.com/Thyxo/Thyxo (guides/magi.md, guides/iphone-apps.md).

## Byg og udgiv

- `cd ios && xcodegen generate`. Test (også på Linux): `cd ios && swiftc -swift-version 5 UrPlus/Model/*.swift Tests/main.swift -o /tmp/t && /tmp/t`.
- CI (`.github/workflows/ios.yml`): alle branches bygger og tester, **kun `main`** laver Release og opdaterer `sidestore/apps.json`. **Hent `main` før du pusher.** Hæv `MARKETING_VERSION` i `ios/project.yml` ved større ændringer.
- `skaerme.yml` (kun `claude/**` og `skaerme/**`): skærmbilleder fra simulatoren som artifact. Skærmen vælges med `UR_SCREEN` (`App/Screens.swift`).

## Arkitektur

- `Model/` – ren Swift (kun Foundation), testes: `ForceEngine`/`Stopwatch`/`StopRoutine`/`Stacks` (port af Stopwatchplus' JS), `Choice` (alle inputs ender her; relæ-felterne i `UrRelay`), `Secrets` (indstillinger, `Reveal` = hvordan valget bliver til alarm/ringetekst, `HiddenPad`), `ClockModels` (alarmer, tidtagninger, danske tekster, byer), `HomeGeo` (kopi fra RePhoto).
- `App/AppModel.swift` – al tilstand og alle hemmelige greb. `SystemAlarm` (AlarmKit: ringer på låst telefon), `Relay` (SSE + POST), `Sound` (toner, lydløs baggrundslyd, lydstyrkeknap), `TouchSpy` (ser alle tryk uden at stjæle dem).
- `Views/` – skærmene; målte tal i `enum L` (MainTabs.swift), i RingView og i Dial. `Home/` – falsk hjemmeskærm (fra RePhoto).
- `Resources/cities.txt` laves af `scripts/build-cities.py`.

## Relæ

Læser `google`, `kort`, `force`, `lock`, `person`, `urCmd {id, at, cmd: ring|reset|black}`. Skriver `result` (som Stopwatch+) og `ur {kind, time, text, at}`; `google {via:"ur"}` kun hvis "Vis det i Peek og på uret" er til. **Ændr aldrig felter, tilføj kun.**

## Nemme at ødelægge

- **Intet må skifte, mens det ses.** Den hemmelige alarm og by lægges først ind, når fanen ikke er synlig (`publish`/`visible`).
- Et fletteord uden værdi = almindelig tekst. Uden valg er appen et helt almindeligt ur.
- `CLOCK_MONOTONIC_RAW` til stopuret (går også, mens telefonen sover). Uret må aldrig gå baglæns; force sker kun i trykket.
- Når appen er fremme, ringer den selv (`RingView`), og telefonens egen alarm slås fra lige før (`beat`). Ellers ringer AlarmKit.
- Ændres valget, skal AlarmKit-teksten opdateres (`syncSystem`), ellers står den gamle tekst på den låste skærm.
- Skærmen med en **kørende** tidtagning er et gæt (var ikke med i ejerens video).
- Repoet er offentligt: ingen skærmbilleder fra ejerens telefon, ingen private alarmtekster, ingen Apple-toner eller skrifter.
- Ikonet er det samme som i Stopwatch+. Generér det aldrig på ny uden at blive bedt om det.
