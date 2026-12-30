import AppKit

setvbuf(stdout, nil, _IONBF, 0) // keep logs live when stdout is a file

let app = NSApplication.shared
print("[main] app created")
let delegate = MainActor.assumeIsolated { AppDelegate() }
print("[main] delegate made")
app.delegate = delegate
app.run()