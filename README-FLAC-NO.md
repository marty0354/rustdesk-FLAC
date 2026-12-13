# RustDesk FLAC v0.1 – eksperimentell kildekode

Basert på RustDesk 1.5.5, commit `c3fe5efcd1b28487d2332a9a0ac70382b7236dae`, fra den opplastede ZIP-filen. Dette er ikke ferdig kompilert programvare.

## Endringer
- Windows/macOS sender FLAC, 16 bit / 48 kHz / stereo, 480 frames (10 ms) per pakke. Mono-kilder dupliseres til stereo. Eksisterende resampler brukes ved behov.
- Hver lydpakke er en selvstendig FLAC-strøm. Dette gjør det mulig å dekode neste pakke uten tidligere FLAC-historikk. Det gir litt ekstra metadata og prosessering per pakke.
- `flacenc` 0.5.1 (single-thread, fast fixed prediction max order 2, LPC and stereo-search disabled) og `claxon` 0.4.3. Dette er ikke identisk med referanse-libFLACs kompresjonsnivå 0.
- Mottaker gjenkjenner fLaC-signaturen; vanlig Opus-dekoding beholdes som mottaksfallback. Avsender har ingen codec-forhandling; begge maskiner bør bruke den modifiserte versjonen. En vanlig RustDesk-klient kan ikke dekode FLAC-pakker.
- Ingen endring i protobuf, server, video, autentisering eller kryptering. Eksisterende capture-queue/declick og output-resampling beholdes. Desktop FLAC-sending omgår den opprinnelige stillhetsgaten.
- 16-bit kvantisering uten dither. Tapsfri fra kvantisert PCM, ikke nødvendigvis fra opprinnelig float-lyd. Sett lydutstyr til 48 kHz for å unngå unødvendig resampling.
- Stemmesamtaler som går gjennom samme desktop capture-kjede kan også bruke FLAC.

## Bygging
Bruk en fork/klone av nøyaktig upstream-commit med submoduler, ikke den opplastede ZIP-filen alene (mangler libs/hbb_common).

1. Fork https://github.com/rustdesk/rustdesk til egen GitHub-konto. Klon forken med `git clone --recurse-submodules <fork-url>`.
2. I klonen: `git checkout -b flac-test c3fe5efcd1b28487d2332a9a0ac70382b7236dae` og `git submodule update --init --recursive`.
3. `git apply --check /full/sti/rustdesk-flac-v0.1.patch` og deretter `git apply /full/sti/rustdesk-flac-v0.1.patch`.
4. Commit og push grenen. GitHub Actions sin manuelle workflow må finnes på standardgrenen for å kunne startes fra UI. Bruk eventuelt en separat testfork med FLAC-grenen som standardgren. Aktiver Actions hvis nødvendig.
5. Under Actions velg **RustDesk FLAC desktop build** > Run workflow. Den bygger kun Windows x64 og macOS ARM64, pluss nødvendige hjelpejobber. Den forsøker å kjøre codec-testene først. Ingen release-publisering eller signering er planlagt.
6. Ved vellykket bygg: last ned artefaktene `rustdesk-flac-windows-x86_64` (hele mappen må beholdes) og `rustdesk-flac-macos-aarch64` (DMG). Kjør på et testoppsett før du erstatter fungerende RustDesk-installasjoner; ikke stol på eksperimentet for eneste fjernadgang til hytta.

Rust-toolchain er foreslått oppgradert til 1.85.1 i den nye desktop-workflowen og bridge-workflowen. Cargo.lock er original og må oppdateres av Cargo; workflowen forsøker dette med `cargo update --workspace`. Upstream-versjonskrav, GitHub-runner, native biblioteker, signering/Gatekeeper og andre byggefeil kan fortsatt kreve tilpasning.

## Teststatus
- Kodeendringer og workflow er laget. YAML er syntaktisk lest og patchen kontrollert mot opplastet kildekode.
- Rust-kompilator/Cargo og komplett submodul mangler i arbeidsmiljøet. Ingen Rust-enhetstest, Windows/macOS-bygg eller nettverkstest er kjørt her. Ingen EXE/DMG er levert.
- Codec-testene sjekker mono/stereo, stillhet, sinus, pseudotilfeldig PCM, avkortet pakke og eksakt kvantisert roundtrip. De skal kjøres i workflowen; resultatet er ikke kjent.
- Verken lydkvalitet, CPU-belastning, kompresjonsgrad eller latency er målt i denne varianten. 10 ms er blokkvarighet, ikke ende-til-ende-latency.

## Referanser
- https://docs.rs/flacenc/0.5.1/flacenc/
- https://docs.rs/claxon/0.4.3/claxon/
- Upstream-lisens: AGPL-3.0, se LICENCE.
