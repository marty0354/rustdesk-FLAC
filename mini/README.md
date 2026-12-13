# RustDesk Mini 0.1 – eksperimentell kildekode

Første prototype basert på vedlagt RustDesk 1.5.5-kildekode. Native Objective-C/AppKit-front, RustDesk Session/InvokeUiSession som klientmotor, ingen Flutter-kjøring eller Flutter-bygg. Ingen eksplisitt oppstart av lokal host, tray eller bakgrunnstjeneste. Den fulle Rust-motoren inneholder fortsatt host- og Sciter-kode; dette er ikke fysisk fjernet i første versjon.

- Én økt om gangen med ny tilkobling etter frakobling, ID, passord, 2FA, avvisning av ukryptert forbindelse.
- Skjerm via BGRA/CGImage/CALayer; én ventende frame, overskytende frames forkastes ved presentasjon. Ingen egen periodisk UI-timer.
- Lyd gjennom eksisterende RustDesk-lydmotor. Lydknappen sender eksisterende disable-audio-valg. «Video» av sender en tom skjermliste til verten og forkaster innkommende videorammer før dekoderkøen. Eldre verter kan fortsette å sende data. Allerede kølagte bilder kan bli dekodet. FPS-knapp sender forespørsel til host etter tilkobling; host kan begrense den.
- Enkel mus og tastatur via eksisterende Session-metoder; ikke komplett tastaturlayout, modifier-synk, flere skjermer, cursorformer eller klipp/lim. Bruk én skjerm i første test. Ingen filoverføring i UI.
- Programvaredekoding første versjon; VideoToolbox og nullkopi kommer ikke med denne prototypen. Målebelastning må verifiseres på ekte M1.

## Bygg

Codemagic kjører `bash mini/build.sh` på Apple Silicon med Xcode. Skriptet kontrollerer revisjonen av hbb_common, Rust 1.100.1, AppKit-koden og Cargo.lock før vcpkg. Deretter kontrolleres ARM64, dynamiske biblioteker, ad hoc-signatur og oppstart før pakking i `mini-out/RustDesk-Mini-arm64.zip`.

## Status

Tre isolerte kodektester bestod på Linux. macOS-bygg, lydutgang, tilkobling, strømstyring og ressursbruk på M1 må verifiseres. Klienten kan dele innstillinger med ordinær RustDesk.
