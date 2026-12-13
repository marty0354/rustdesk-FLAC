# RustDesk Mini 0.1 – eksperimentell kildekode

Første prototype basert på vedlagt RustDesk 1.5.5-kildekode. Native Objective-C/AppKit-front, RustDesk Session/InvokeUiSession som klientmotor, ingen Flutter-kjøring eller Flutter-bygg. Ingen eksplisitt oppstart av lokal host, tray eller bakgrunnstjeneste. Den fulle Rust-motoren inneholder fortsatt host- og Sciter-kode; dette er ikke fysisk fjernet i første versjon.

- Én økt per appstart; ID, passord, 2FA, avvisning av ukryptert forbindelse.
- Skjerm via BGRA/CGImage/CALayer; én ventende frame, overskytende frames forkastes ved presentasjon. Ingen egen periodisk UI-timer.
- Lyd gjennom eksisterende RustDesk-lydmotor. Lydknappen sender eksisterende disable-audio-valg. «Vis video» stopper lokal presentasjon/kopiering, **ikke** mottak og dekoding. FPS-knapp sender forespørsel til host etter tilkobling; host kan begrense den.
- Enkel mus og tastatur via eksisterende Session-metoder; ikke komplett tastaturlayout, modifier-synk, flere skjermer, cursorformer eller klipp/lim. Bruk én skjerm i første test. Ingen filoverføring i UI.
- Programvaredekoding første versjon; VideoToolbox og nullkopi kommer ikke med denne prototypen. Målebelastning må verifiseres på ekte M1.

## Bygg

Bruk eksisterende Git-repository med korrekt hbb_common-submodule og legg disse endringene inn der. Alternativt sett HBB_COMMON_REV i Codemagic til original submodule-commit. ZIP-en inneholdt tom libs/hbb_common og ingen gitlink/commit-ID, derfor kan korrekt revisjon ikke utledes. Skriptet stopper hvis den mangler. Codemagic bruker `codemagic.yaml`; `bash mini/build.sh` kan også kjøres på arm64 macOS med Xcode, Rust/rustup og nødvendige build-verktøy. Ingen Flutter SDK kreves i denne jobben. Byggcache beholdes. Utdata: mini-out/RustDesk-Mini-arm64.zip. Signeringen er ad hoc, ikke notarized.

## Status

Ikke kompilert eller funksjonstestet: utviklingsmiljøet her er Linux og mangler hbb_common. Rust/Objective-C linker, kompatibilitet med denne forkens hbb_common, øvrige native avhengigheter, autentisering, bildeformat og lyd må verifiseres i første macOS-bygg. Dette er kildekode, ikke en ferdig app. Ingen lovnad om lavere CPU/GPU-belastning enn originalen. Eksisterende RustDesk-konfigurasjon kan deles med denne prototypen; bruk separat testkonto eller sikkerhetskopier innstillinger.
