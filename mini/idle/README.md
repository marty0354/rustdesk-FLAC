# Mini Idle for Apple Silicon

Separate AppKit client. The original client and Windows host are unchanged.
Use the matching ARM64 bridge from the 625b371 release. Start.command will locate
the original app or ask you to select it. For a manual build from this directory:

    bash build.sh "/Applications/RustDesk Mini.app/Contents/Frameworks/librustdesk.dylib"

On Apple Silicon the build performs a brief launch test, checks that the window
starts without the bridge, then resolves all ten exports and exits. An Intel
cross-build only checks the architecture, dependencies and ad hoc signature.
The GitHub fast build reuses artifact 49164598693 while it remains available.
Local builds use the original installed app, independent of artifact retention.

Launch out/Mini Idle.app. The black rectangle is intentional. Use Command-K
to enter an ID, then respond to the native authentication dialog. Command-D
disconnects, Command-Q exits. The Økt menu controls FPS, audio and video.
Start.command measures a fresh idle window for comparison with previous tests.
Do not connect until the report appears. The optional full measurement uses sudo
only for powermetrics. The report contains selected process and system metrics.

The session engine stays loaded after the first connection until process exit.
Run fresh for idle comparisons. This build uses the existing BGRA callback and
software decoder. It does not add hardware decoding or change protocol, audio
format detection, host settings, input mapping or service configuration.
One display and one connection at a time. Verify actual login, audio, frame
delivery, input and reconnection on a test host before depending on it.
