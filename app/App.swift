// Timer Stopwatch Clock (Mantra): the Mac version of Minimalist Stopwatch (MINIMALIST_STOPWATCH, Android v47).
//
// Marko, 20.10.2026: "please look at my repository for the application name timer stopwatch ... It's an Android app.
// You need to convert it to a Swift app and add it to my star menu. The name of the app will be timer stopwatch clock"
//
// Black window, enormous digits, three transport glyphs, a full-screen button and a gear. The letter at the top is the
// mode, one click moves it on:  S stopwatch (up)  ·  T timer (down from a preset)  ·  R real time (H:MM, 24 hours).
// The rules are the Android app's, carried over as they are:
//   - the elapsed figure is never added up from ticks: two fields (startedAt, accumulated) and a subtraction, on a
//     monotonic clock that keeps counting while the Mac sleeps (CLOCK_MONOTONIC). A reboot mid-run gives zeros, never
//     a number that is silently short (the boot time is kept beside the state).
//   - click on the digits: start or pause, at once (the first click is never held back); a second click within 0.3 s
//     resets on top of it; a long press resets; a trackpad pinch out is full screen, pinch in brings the controls back.
//   - play and pause are one toggle; the highlight says what the next press does. A glyph that cannot act is dark,
//     never hidden.
//   - the timer ends itself (paused at zero, the chaffinch sings); a click at zero puts the full length back.
//   - the count-in (per mode, 0 to 60 s, from zero only) ends with the chickadee, a different bird.
//   - the gear: the timer's length (−10m −1m −30s · +30s +1m +10m), his own presets (+ keeps one, a click uses it,
//     right-click or a long press removes it, twelve at most), the count-in, 48 digit colours, normal or bold.
// Left out of v1, said in the README: the voice commands, the recorded GO word, the lap counter, the orientation lock.
//
// MANTRA_MANIFEST swift-apps.md: the first row is TIMER STOPWATCH CLOCK  ON  OFF (OFF quits), ✕ at the far upper right
// closes the window and the app stays ON (a running timer still sings). Full screen hides that row too, on purpose:
// only the numbers; Esc or a pinch in brings everything back.
//
// v8 (20.10.2026, Marko: "my stopwatch give it option always on top. Also, when it's in the full screen ... double
// clicks on any corner opens the settings dialog"): ALWAYS ON TOP in the settings; in full screen a double click in any
// of the four corners opens the settings over the numbers.
// v9 (20.10.2026, Marko: "Settings are not getting transparency. Every else is getting transparency, but settings stay
// full"): while the settings are open the window stays solid and only what is under the panel fades.
// v10 (20.10.2026, Marko: "two transparency controls: one is for font and the other is for background"): FONT fades the
// numbers, the glyphs and the words; BACKGROUND fades the black and the top band. The window itself stays at full alpha
// (one alpha cannot fade two things apart), so the settings never fade and the title bar of the normal window stays solid.
// v11 (20.10.2026, Marko: "I just need a fully transparent background. It must go until 100%"): BACKGROUND goes to 100 %.
// v12 (20.10.2026, Marko: "minimum size of stopwatch is still too big ... I can go much smaller"): bare, the window goes
// down to 40 × 16 and the digits to 8 pt.
// v13 (20.10.2026, Marko: "in the clock mode, only double-click anywhere in the interface opens the settings ... only in
// full screen mode"): in R a double click anywhere in the bare window opens the settings; S and T keep the corners.
// v14 (20.10.2026, Marko: "in a full screen mode there is no close button ... separate button is for closing the settings
// and separate for closing the whole app"): APP · QUIT at the bottom of the settings; the ✕ still closes only them.
// v15 (21.10.2026, Marko: "It doesn't remember transparency setting between sessions and position on the screen ... If
// something is not remembered between restarting, you fix it"): measured, the two transparencies, on top, bare, colour
// and mode came back; the window's place and size did not (SwiftUI writes its frame but reads it only through window
// restoration, which is off on this Mac). The clock now keeps its own frame, saved on every move and resize, and puts
// the window back there at launch when that place is still on a screen.
// v22 (31.10.2026, Marko: "Please go to all the interface of my applications. Each needs to have the same user interface
// elements. On, off and top. Please build it in every application."; MANTRA_MANIFEST swift-apps.md, "The first row of
// every app: ON OFF … TOP ✕"): the clock's controls live in its one rail (v20), so the first row is the rail's first two
// lines, read as one row: ON · OFF, then TOP · ✕ (OFF quits, TOP keeps the window above every other window, ✕ closes the
// window only). Bare hides the rail, so the settings carry the same as their last row: APP · OFF · TOP. ALWAYS ON TOP is
// that TOP now (one control, the same "onTop"), and APP · QUIT became APP · OFF (no QUIT). Every one an Accessibility
// button: `off`, `top`, `close` on the rail, `settings-off`, `settings-top` in the settings.
import SwiftUI
import AppKit

let VERSION = 22
let REPO = "https://github.com/markoboskoauroville/TIMER_STOPWATCH_CLOCK"

let INK = Color.black
let SURFACE = Color(red: 0x14/255, green: 0x1A/255, blue: 0x21/255)
let SLATE = Color(red: 0x23/255, green: 0x30/255, blue: 0x3D/255)
let SAND = Color(red: 0xF2/255, green: 0xDD/255, blue: 0xB4/255)
let AMBER = Color(red: 0xE8/255, green: 0xA6/255, blue: 0x4B/255)
let GREEN = Color(red: 0x33/255, green: 0xD1/255, blue: 0x7A/255)
let GREY = Color(red: 0x7A/255, green: 0x80/255, blue: 0x87/255)

// MARK: the clock underneath

/// Milliseconds on a monotonic clock that keeps counting through sleep (macOS CLOCK_MONOTONIC is mach_continuous_time).
func nowMs() -> Int64 { Int64(clock_gettime_nsec_np(CLOCK_MONOTONIC) / 1_000_000) }

/// The instant this Mac booted, in seconds: a different number means the saved startedAt no longer refers to anything.
func bootTime() -> Int {
    var tv = timeval(); var size = MemoryLayout<timeval>.size
    var mib: [Int32] = [CTL_KERN, KERN_BOOTTIME]
    return sysctl(&mib, 2, &tv, &size, nil, 0) == 0 ? Int(tv.tv_sec) : 0
}

enum Phase: String { case stopped, running, paused }
enum Mode: String, CaseIterable {
    // v21: in his order, Timer, Stopwatch, Clock; "R" stays the clock's saved name
    case timer = "T", stopwatch = "S", clock = "R"
    var next: Mode { let a = Mode.allCases; return a[(a.firstIndex(of: self)! + 1) % a.count] }
}
enum Tone { case primary, highlight, secondary, dead
    var colour: Color {
        switch self {
        case .primary: return .white
        case .highlight: return Color(white: 0.74)
        case .secondary: return Color(white: 0.42)
        case .dead: return Color(white: 0.12)
        }
    }
}

let TIMER_MIN = 15, TIMER_MAX = 6 * 60 * 60, TIMER_DEFAULT = 5 * 60
let PRESETS_MAX = 12, PREROLL_MAX = 60, DOUBLE_TAP_MS: Int64 = 300, LONG_PRESS_S = 0.5, PINCH_RATIO: CGFloat = 1.25

struct Watch: Equatable {
    var phase = Phase.stopped
    var startedAt: Int64 = 0
    var accumulated: Int64 = 0
    func elapsed(_ now: Int64) -> Int64 {
        let raw: Int64
        switch phase {
        case .running: raw = accumulated + (now - startedAt)
        case .paused: raw = accumulated
        case .stopped: raw = 0
        }
        return max(0, raw)
    }
    func play(_ now: Int64) -> Watch {
        switch phase {
        case .running: return self
        case .stopped: return Watch(phase: .running, startedAt: now, accumulated: 0)
        case .paused: return Watch(phase: .running, startedAt: now, accumulated: accumulated)
        }
    }
    func pause(_ now: Int64) -> Watch { phase == .running ? Watch(phase: .paused, startedAt: 0, accumulated: elapsed(now)) : self }
}

/// The Android Face.format: no leading zeros, ever ("1:5:3" is not what it shows: minutes and seconds after the first
/// field carry two digits, the first field none).
func face(_ ms: Int64) -> String {
    let t = max(0, ms) / 1000
    let s = t % 60, m = (t / 60) % 60, h = t / 3600
    if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
    if m > 0 { return String(format: "%d:%02d", m, s) }
    return "\(s)"
}
func length(_ seconds: Int) -> String {
    let h = seconds / 3600, m = (seconds / 60) % 60, s = seconds % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
}

// 48 swatches, every one clearing 4.5:1 against black (Palette.kt's rule). v2 (20.10.2026, Marko: "I need to have all
// shades of orange and all shades of white. That's all only orange or white colors"): two rows of whites, two of oranges.
let SWATCHES: [UInt32] = [
    0xFFFFFF, 0xFFFDF7, 0xFFFAF0, 0xFFF8E7, 0xFFFFF0, 0xFAF9F6, 0xF8F8FF, 0xF5F5F5, 0xF0F0F0, 0xFDF5E6, 0xFAF0E6, 0xFFF5EE,
    0xF5F5DC, 0xFAEBD7, 0xFFEFD5, 0xF0F8FF, 0xF5FFFA, 0xEEF2F6, 0xE8E4DC, 0xEAEAEA, 0xE0E0E0, 0xD6D6D6, 0xCCCCCC, 0xC2C2C2,
    0xFFE0C2, 0xFED7AA, 0xFFD1A3, 0xFFC285, 0xFDBA74, 0xFFB366, 0xFFA94D, 0xFFA500, 0xFF9F40, 0xFB923C, 0xFF9933, 0xFF8C1A,
    0xFF8C00, 0xFF8000, 0xFF7F50, 0xF28C28, 0xF59E0B, 0xF97316, 0xFF6F00, 0xE8A64B, 0xE07B39, 0xD97706, 0xD77757, 0xEA580C]
// the default: dark orange, Claude Code's own (Marko, 20.10.2026: "default font color should be dark orange, same as you
// have in your interface")
let DEFAULT_COLOUR: UInt32 = 0xD77757
func rgb(_ v: UInt32) -> Color { Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255) }

// MARK: the two birds, generated (Birdsong.kt): the chaffinch ends the timer, the chickadee ends the count-in

enum Bird { case chaffinch, chickadee }
func birdWAV(_ bird: Bird, rate: Int = 44100) -> Data {
    var pcm: [Int16] = []
    let amp = 0.32
    func note(ms: Int, _ hz: (Double) -> Double, octave: Double) {
        let n = rate * ms / 1000; var phase = 0.0
        for i in 0..<n {
            let t = Double(i) / Double(n)
            phase += 2 * .pi * hz(t) / Double(rate)
            let v = sin(phase) * (1 - octave) + sin(phase * 2) * octave
            pcm.append(Int16(v * sin(.pi * t) * amp * 32767))
        }
    }
    func gap(_ ms: Int) { pcm += Array(repeating: 0, count: rate * ms / 1000) }
    switch bird {
    case .chaffinch:
        for k in 0..<3 {
            let lift = 1.0 + Double(k) * 0.06
            note(ms: 110, { t in (2100 + 2200 * (t < 0.5 ? t * 2 : (1 - t) * 2)) * lift }, octave: 0.18)
            if k < 2 { gap(70) }
        }
    case .chickadee:
        for k in 0..<2 {
            let drop = k == 0 ? 1.0 : 1.30
            note(ms: 230, { t in (2300 + 1100 * t) * drop }, octave: 0.14)
            if k < 1 { gap(90) }
        }
    }
    var d = Data()
    func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
    func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
    let bytes = UInt32(pcm.count * 2)
    d.append(contentsOf: Array("RIFF".utf8)); u32(36 + bytes); d.append(contentsOf: Array("WAVEfmt ".utf8))
    u32(16); u16(1); u16(1); u32(UInt32(rate)); u32(UInt32(rate * 2)); u16(2); u16(16)
    d.append(contentsOf: Array("data".utf8)); u32(bytes)
    pcm.forEach { u16(UInt16(bitPattern: $0)) }
    return d
}

// MARK: the model: everything that survives a quit, in UserDefaults, written on every change

final class Clock: ObservableObject {
    static let shared = Clock()
    // v18: a --shot run reads and writes a scratch suite of its own, never his settings (it wrote over them once)
    private let d: UserDefaults = CommandLine.arguments.contains("--shot")
        ? { let u = UserDefaults(suiteName: "community.auroville.timerstopwatchclock.shot")!; u.removePersistentDomain(forName: "community.auroville.timerstopwatchclock.shot"); return u }()
        : .standard
    @Published var watch = Watch() { didSet { save() } }
    @Published var mode = Mode.stopwatch { didSet { d.set(mode.rawValue, forKey: "mode") } }
    @Published var timerSeconds = TIMER_DEFAULT { didSet { d.set(timerSeconds, forKey: "timerSeconds") } }
    @Published var presets: [Int] = [] { didSet { d.set(presets, forKey: "presets") } }
    @Published var prerollS = 0 { didSet { d.set(prerollS, forKey: "prerollS") } }
    @Published var prerollT = 0 { didSet { d.set(prerollT, forKey: "prerollT") } }
    @Published var colour: UInt32 = DEFAULT_COLOUR { didSet { d.set(Int(colour), forKey: "colour") } }
    @Published var bold = false { didSet { d.set(bold, forKey: "bold") } }
    // v4 (20.10.2026, Marko: "the transparency slider"); v6 (Marko: "It should make transparent everything, including the
    // numbers"): the whole window fades, 0 solid to 0.9
    // v10: two of them, font and background, each 0 solid to 0.9 (the old one key seeds both the first time)
    @Published var fontTransparency = 0.0 { didSet { d.set(fontTransparency, forKey: "fontTransparency") } }
    @Published var backgroundTransparency = 0.0 { didSet { d.set(backgroundTransparency, forKey: "backgroundTransparency") } }
    @Published var fullscreen = false { didSet { d.set(fullscreen, forKey: "fullscreen") } }
    // v8: closing the settings gives a bare window back the size it had before they grew it
    @Published var settingsOpen = false { didSet { if !settingsOpen, let f = roomFor { roomFor = nil; mainWindow()?.setFrame(f, display: true, animate: true) } } }
    private var roomFor: NSRect?
    // v15: the window's place and size, kept here because SwiftUI's own frame is never read back on this Mac; while the
    // settings have grown a bare window, the size from before is the one kept
    func saveFrame() {
        guard restored, let w = mainWindow(), !w.isMiniaturized else { return }
        // v20: while it fills the screen, the window's own size is the one kept
        d.set(NSStringFromRect((filling ? keptFrame : nil) ?? roomFor ?? w.frame), forKey: "frame")
    }
    func restoreFrame() {
        defer { restored = true }
        guard let w = mainWindow(), let s = d.string(forKey: "frame") else { return }
        let r = NSRectFromString(s)
        guard r.width >= 40, r.height >= 16, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(r) }) else { return }
        w.setFrame(r, display: true)
    }
    private var restored = false
    // v8 (Marko: "give it option always on top"): above every other window, remembered
    @Published var onTop = false { didSet { d.set(onTop, forKey: "onTop"); mainWindow()?.level = onTop ? .floating : .normal } }
    // v7 (20.10.2026, Marko: "when I drag transparency, it removes other parts of settings so I can see the numbers"):
    // true while a TRANSPARENCY slider is held
    @Published var sliding = false
    // v5 (20.10.2026, Marko: "Edges should be invisible, only when I hover mouse over it they will appear"): the mouse
    // over the window; bare, the border and the shadow show only then
    @Published var hovering = false { didSet { if hovering != oldValue { edges() } } }
    @Published var prerollEndsAt: Int64 = 0
    @Published var now = nowMs()
    @Published var wall = Date()
    private var timer: Timer?
    private let chaffinch = NSSound(data: birdWAV(.chaffinch))
    private let chickadee = NSSound(data: birdWAV(.chickadee))

    init() {
        mode = Mode(rawValue: d.string(forKey: "mode") ?? "S") ?? .stopwatch
        let t = d.integer(forKey: "timerSeconds"); timerSeconds = (TIMER_MIN...TIMER_MAX).contains(t) ? t : TIMER_DEFAULT
        presets = Array(Set((d.array(forKey: "presets") as? [Int] ?? []).filter { (TIMER_MIN...TIMER_MAX).contains($0) })).sorted().prefix(PRESETS_MAX).map { $0 }
        prerollS = min(max(d.integer(forKey: "prerollS"), 0), PREROLL_MAX)
        prerollT = min(max(d.integer(forKey: "prerollT"), 0), PREROLL_MAX)
        let c = UInt32(truncatingIfNeeded: d.object(forKey: "colour") as? Int ?? Int(DEFAULT_COLOUR))
        colour = SWATCHES.contains(c) ? c : DEFAULT_COLOUR
        bold = d.bool(forKey: "bold")
        let old = d.double(forKey: "transparency")
        fontTransparency = min(max(d.object(forKey: "fontTransparency") as? Double ?? old, 0), 0.9)
        backgroundTransparency = min(max(d.object(forKey: "backgroundTransparency") as? Double ?? old, 0), 1)
        fullscreen = d.bool(forKey: "fullscreen")
        onTop = d.bool(forKey: "onTop")
        // the measurement: a different boot, or a clock behind the saved start, fails to zeros, never to a wrong number
        let phase = Phase(rawValue: d.string(forKey: "phase") ?? "") ?? .stopped
        let started = Int64(d.integer(forKey: "startedAt")), acc = Int64(d.integer(forKey: "accumulated"))
        let sameBoot = d.integer(forKey: "boot") == bootTime()
        switch phase {
        case .running where sameBoot && started <= nowMs(): watch = Watch(phase: .running, startedAt: started, accumulated: acc)
        case .paused: watch = Watch(phase: .paused, startedAt: 0, accumulated: acc)
        default: watch = Watch()
        }
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer!, forMode: .common)
    }
    private func save() {
        d.set(watch.phase.rawValue, forKey: "phase")
        d.set(Int(watch.startedAt), forKey: "startedAt")
        d.set(Int(watch.accumulated), forKey: "accumulated")
        d.set(bootTime(), forKey: "boot")
    }

    var elapsed: Int64 { watch.elapsed(now) }
    var lengthMs: Int64 { Int64(timerSeconds) * 1000 }
    var timerDone: Bool { elapsed >= lengthMs }
    var preroll: Int { mode == .timer ? prerollT : prerollS }

    func tick() {
        now = nowMs(); wall = Date()
        if prerollEndsAt > 0 && now >= prerollEndsAt {
            prerollEndsAt = 0
            watch = watch.play(nowMs())
            sing(chickadee)
        }
        // the timer ends itself: paused at zero, and the chaffinch says so
        if mode == .timer && watch.phase == .running && timerDone {
            watch = watch.pause(now)
            sing(chaffinch)
        }
    }
    private func sing(_ s: NSSound?) { s?.stop(); s?.play() }

    // what the big number shows
    var digits: String {
        if prerollEndsAt > 0 { return "\(Int((prerollEndsAt - now + 999) / 1000))" }
        switch mode {
        case .stopwatch: return face(elapsed)
        case .timer: return face(max(0, lengthMs - elapsed))
        case .clock:
            let c = Calendar.current.dateComponents([.hour, .minute], from: wall)
            return String(format: "%d:%02d", c.hour ?? 0, c.minute ?? 0)
        }
    }
    /// The widest the number can get in this mode, so the digits never resize under him while they count.
    var widest: String {
        switch mode {
        case .clock: return "00:00"
        case .timer: return timerSeconds >= 3600 ? "0:00:00" : "00:00"
        case .stopwatch: return elapsed >= 3_600_000 ? "00:00:00" : "00:00"
        }
    }

    // MARK: the transport: one route into starting, whichever hand pressed it

    func onPlay() {
        if mode == .clock { return }
        if prerollEndsAt > 0 { prerollEndsAt = 0; return }
        // a timer at zero is not a dead end: the first press puts the full length back, the next one starts it
        if mode == .timer && timerDone { watch = Watch(); return }
        if watch.phase == .running { watch = watch.pause(nowMs()); return }
        if watch.phase == .stopped && preroll > 0 { prerollEndsAt = nowMs() + Int64(preroll) * 1000; now = nowMs(); return }
        watch = watch.play(nowMs())
    }
    func onPause() {
        if mode == .clock { return }
        switch watch.phase {
        case .running: watch = watch.pause(nowMs())
        case .paused: onPlay()
        case .stopped: break
        }
    }
    func reset() { prerollEndsAt = 0; watch = Watch() }
    func nextMode() { reset(); mode = mode.next }

    /// v18: the rails' keys, as the camera colours them
    func keyState(_ key: String) -> KeyState {
        let counting = prerollEndsAt > 0
        switch key {
        case "S": return mode == .stopwatch ? .on : .off
        case "T": return mode == .timer ? .on : .off
        case "R": return mode == .clock ? .on : .off
        case "play": return mode == .clock ? .dead : (watch.phase == .running || counting ? .on : .off)
        case "pause": return mode == .clock ? .dead : (watch.phase == .paused ? .armed : (watch.phase == .running ? .off : .dead))
        case "stop": return mode == .clock || (watch.phase == .stopped && !counting) ? .dead : .off
        case "full": return filling ? .on : .off
        case "set": return settingsOpen ? .on : .off
        default: return .off
        }
    }

    func tone(_ glyph: String) -> Tone {
        if mode == .clock { return .dead }
        let counting = prerollEndsAt > 0
        switch glyph {
        case "play": return watch.phase == .running || counting ? .secondary : .primary
        case "pause": return watch.phase == .running ? .highlight : (watch.phase == .paused ? .secondary : .dead)
        default: return watch.phase == .stopped && !counting ? .dead : .secondary
        }
    }

    // MARK: full screen: two ways in and two ways out, one piece of code for each direction

    // v3 (20.10.2026, Marko: "Full screen is actually not a full screen. It's a fullscreen inside the app window without
    // any user interface elements, only numbers even without the title at the top ... I just see a thin border around it
    // which I can resize ... Full screen inside the window I created"): the window keeps its size and place; the title
    // bar, its buttons and every control go, a thin border stays, the edges still resize and the black drags it.
    func enterFullscreen() {
        settingsOpen = false
        fullscreen = true
        chrome()
    }
    func leaveFullscreen() {
        fullscreen = false
        chrome()
    }
    // v20 (Marko, 26.10.2026: "Put the symbol for full screen. Full screen always takes out user interface elements ...
    // The full-screen button doesn't do anything"): the clock's own full screen, only the numbers on the whole screen.
    // Not macOS's: macOS will not take a window kept above the others (ALWAYS ON TOP) into its full screen, which is
    // why v18's FULL did nothing. The window goes bare and covers its screen, the menu bar and the Dock stay hidden
    // while it is in front, and it comes back as big as it was, with its keys.
    @Published var filling = false
    private var keptFrame: NSRect?
    func fillScreen() {
        guard let w = mainWindow(), let screen = w.screen, !filling else { return }
        keptFrame = w.frame
        settingsOpen = false
        filling = true
        fullscreen = true
        chrome()
        NSApp.presentationOptions = [.autoHideMenuBar, .autoHideDock]
        w.setFrame(screen.frame, display: true)
    }
    func leaveFill() {
        guard let w = mainWindow(), filling else { return }
        filling = false
        fullscreen = false
        NSApp.presentationOptions = []
        chrome()
        if let f = keptFrame { w.setFrame(f, display: true) }
        keptFrame = nil
        saveFrame()
    }
    /// v19/v20: a double click in a corner: the window with its keys ⇄ the whole screen with only the numbers; from the
    /// bare window it brings the keys back first
    func cornerDoubleClick() {
        if filling { leaveFill() } else if fullscreen { leaveFullscreen() } else { fillScreen() }
    }
    /// v18 (Marko: "make mouse scrolling resize the clock ... Shift scrolling ... Moving clock left and right, and
    /// Command scrolling moving clock up and down"): one wheel step is a tenth bigger or smaller, about its centre;
    /// Shift (or Control) moves it across, Command up and down. Kept on the screen it is on.
    func scrolled(_ e: NSEvent) -> Bool {
        guard let w = mainWindow(), e.window == w, !filling, !w.styleMask.contains(.fullScreen), !settingsOpen else { return false }
        let mods = e.modifierFlags.intersection([.shift, .control, .command])
        // a mouse wheel with Shift is turned into a sideways scroll by macOS: the step is in deltaX then
        let raw = abs(e.scrollingDeltaY) >= abs(e.scrollingDeltaX) ? e.scrollingDeltaY : e.scrollingDeltaX
        if raw == 0 { return true }
        let step = e.hasPreciseScrollingDeltas ? raw : raw * 10      // a wheel's line is about ten points of a trackpad
        var f = w.frame
        if mods.contains(.command) {
            f.origin.y += step * 2
        } else if mods.contains(.shift) || mods.contains(.control) {
            f.origin.x -= step * 2
        } else {
            let k = max(0.2, 1 + step * 0.01)
            let minW: CGFloat = fullscreen ? 40 : 520, minH: CGFloat = fullscreen ? 16 : MIN_H
            let n = NSSize(width: max(minW, f.width * k), height: max(minH, f.height * k))
            f = NSRect(x: f.midX - n.width / 2, y: f.midY - n.height / 2, width: n.width, height: n.height)
        }
        if let v = w.screen?.frame {           // never off the screen it is on
            f.size.width = min(f.width, v.width); f.size.height = min(f.height, v.height)
            f.origin.x = min(max(f.origin.x, v.minX), v.maxX - f.width)
            f.origin.y = min(max(f.origin.y, v.minY), v.maxY - f.height)
        }
        w.setFrame(f, display: true)
        return true
    }
    /// v8: a double click this close to a corner of the bare window opens the settings
    func inCorner(_ p: NSPoint, of w: NSWindow, radius: CGFloat = 60) -> Bool {
        let b = w.contentView?.bounds ?? .zero
        let r = min(radius, 0.3 * min(b.width, b.height))
        return (p.x <= r || p.x >= b.width - r) && (p.y <= r || p.y >= b.height - r)
    }
    /// v8: the settings over the numbers; a bare window too small for the panel grows around its centre while it is open
    func settingsInFullscreen() {
        guard let w = mainWindow() else { return }
        let need = NSSize(width: 560, height: 600), f = w.frame
        if f.width < need.width || f.height < need.height {
            let n = NSSize(width: max(f.width, need.width), height: max(f.height, need.height))
            var g = NSRect(x: f.midX - n.width / 2, y: f.midY - n.height / 2, width: n.width, height: n.height)
            if let v = w.screen?.visibleFrame {
                g.origin.x = min(max(g.origin.x, v.minX), v.maxX - g.width)
                g.origin.y = min(max(g.origin.y, v.minY), v.maxY - g.height)
            }
            w.setFrame(g, display: true, animate: true)
            roomFor = f
        }
        settingsOpen = true
    }
    /// bare: never a shadow; the normal titled window: its usual edge.
    /// v17 (Marko, 26.10.2026: "I have mouse over it ... It's ghosting numbers"): the shadow of a clear window is cut
    /// from what it shows at the moment it is switched on, and macOS does not cut it again as the digits change, so the
    /// hover shadow kept the old numbers as a faint outline behind the new ones. Bare, the hover border the view draws
    /// is the edge to find and take.
    func edges() {
        guard let w = mainWindow() else { return }
        let show = !fullscreen
        if w.hasShadow != show { w.hasShadow = show; w.invalidateShadow() }
    }
    /// the window's own dress for the current state: bare (only the numbers) or the normal titled window
    func chrome() {
        guard let w = mainWindow() else { return }
        let bare = fullscreen
        let frame = w.frame
        w.collectionBehavior.insert(.fullScreenPrimary)
        // v18: in macOS's own full screen the window's dress is macOS's; BARE there only hides the rails
        if w.styleMask.contains(.fullScreen) { w.ignoresMouseEvents = false; return }
        if bare { w.styleMask.insert(.fullSizeContentView) } else { w.styleMask.remove(.fullSizeContentView) }
        // v12: bare, no title frame at all (a titled window cannot go below about 73 × 44); keyable so Space and Esc still work
        keyable(w)
        if bare { w.styleMask.remove(.titled) } else { w.styleMask.insert(.titled) }
        w.titleVisibility = bare ? .hidden : .visible
        w.titlebarAppearsTransparent = bare
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { w.standardWindowButton(b)?.isHidden = bare }
        w.isMovableByWindowBackground = bare
        w.titlebarSeparatorStyle = bare ? .none : .automatic
        w.contentMinSize = bare ? NSSize(width: 40, height: 16) : NSSize(width: 520, height: MIN_H)
        w.minSize = bare ? NSSize(width: 40, height: 16) : .zero
        // the window itself is clear; the black is drawn by the view, as see-through as the slider says
        edges()
        w.alphaValue = 1
        w.isOpaque = false
        w.backgroundColor = .clear
        // v16 (Marko, 26.10.2026: "The mouse should reach the application no matter how transparent it is"): said out
        // loud, false makes the whole frame take the mouse; left at its default, macOS hands a click on a pixel that is
        // all but clear to the window underneath, and at 100 % background the clock could not be grabbed
        w.ignoresMouseEvents = false
        w.level = onTop ? .floating : .normal
        w.setFrame(frame, display: true)      // the same size and place, in and out
    }
    /// v12: a window without a title frame refuses to become key. SwiftUI's own window class (only the clock is made
    /// from it here) is told to say yes, so its keys and clicks still arrive; the class itself is never swapped, the
    /// title bar's observers would trip over that (LESSONS 6)
    func keyable(_ w: NSWindow) {
        guard let cls = NSClassFromString(w.className), !keyablePatched else { return }
        let yes: @convention(block) (AnyObject) -> Bool = { _ in true }
        for sel in [#selector(getter: NSWindow.canBecomeKey), #selector(getter: NSWindow.canBecomeMain)] {
            class_replaceMethod(cls, sel, imp_implementationWithBlock(yes), "c@:")
        }
        keyablePatched = true
    }
    private var keyablePatched = false
    /// v10: what the two sliders leave of the foreground (numbers, glyphs, words) and of the background (black, band)
    var fore: Double { 1 - fontTransparency }
    /// v11: at 100 % a trace of 0.5 % is kept, too faint to see: macOS sends a click on a pixel with no alpha at all to
    /// the window underneath, and then the window could not be clicked, dragged or double-clicked in a corner
    var back: Double { max(1 - backgroundTransparency, 0.005) }
    // NSApp is nil while Clock.shared is first made (the @Published didSets run inside init): no window yet then
    func mainWindow() -> NSWindow? { (NSApp as NSApplication?)?.windows.first { $0.title.hasPrefix("Timer Stopwatch Clock") } }

    // MARK: the timer's length and his presets

    func shift(_ delta: Int) { timerSeconds = min(max(timerSeconds + delta, TIMER_MIN), TIMER_MAX); if watch.phase != .running { reset() } }
    func keepPreset() {
        guard presets.count < PRESETS_MAX else { return }
        presets = Array(Set(presets + [timerSeconds])).sorted()
    }
    func usePreset(_ s: Int) { timerSeconds = s; if watch.phase != .running { reset() } }
    func removePreset(_ s: Int) { presets.removeAll { $0 == s } }
    func nudgePreroll(_ up: Bool) {
        let v = min(max(preroll + (up ? 5 : -5), 0), PREROLL_MAX)
        if mode == .timer { prerollT = v } else { prerollS = v }
    }
}

// MARK: the hands: click, double click, long press and pinch, read straight from AppKit

/// Clicks are acted on at once (never held back for a double click); a second click within 0.3 s resets on top.
/// v16: how far a press may travel and still be a tap; past it, it drags the window
let DRAG_PX: CGFloat = 4
/// v18: a press this close to a corner (both ways) drags the window instead of resizing it
let CORNER_PT: CGFloat = 28

final class HandView: NSView {
    var taps = true
    var onTap: () -> Void = {}
    var onReset: () -> Void = {}
    var onPinch: (CGFloat) -> Void = { _ in }
    var onHover: ((Bool) -> Void)? = nil
    private var tracking: NSTrackingArea?
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        guard onHover != nil else { return }
        let t = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(t); tracking = t
    }
    override func mouseEntered(with e: NSEvent) { onHover?(true) }
    override func mouseExited(with e: NSEvent) { onHover?(false) }
    private var lastTap: Int64 = 0
    private var longTimer: Timer?
    private var longFired = false
    private var zoom: CGFloat = 1

    override var mouseDownCanMoveWindow: Bool { !taps }
    /// v16 (Marko, 26.10.2026: "I cannot click and drag it around the screen"): on the digits a click is start and stop,
    /// so the window never moved from there. Now a press that travels is a drag of the window, in every mode; one that
    /// stays put is the tap, the double tap and the long press as before.
    private var downAt: NSPoint?
    private var dragged = false
    override func mouseDown(with e: NSEvent) {
        guard taps else { super.mouseDown(with: e); return }
        downAt = e.locationInWindow
        dragged = false
        longFired = false
        longTimer = Timer.scheduledTimer(withTimeInterval: LONG_PRESS_S, repeats: false) { [weak self] _ in
            self?.longFired = true; self?.onReset()
        }
    }
    override func mouseDragged(with e: NSEvent) {
        guard taps, !dragged, !longFired, let d = downAt else { super.mouseDragged(with: e); return }
        if hypot(e.locationInWindow.x - d.x, e.locationInWindow.y - d.y) < DRAG_PX { return }
        dragged = true
        longTimer?.invalidate()
        window?.performDrag(with: e)          // the window follows the hand until the button is let go
    }
    override func mouseUp(with e: NSEvent) {
        guard taps else { return }
        longTimer?.invalidate()
        if dragged { dragged = false; lastTap = 0; return }
        if longFired { lastTap = 0; return }
        let t = nowMs()
        if lastTap > 0 && t - lastTap <= DOUBLE_TAP_MS { lastTap = 0; onReset() }
        else { lastTap = t; onTap() }
    }
    override func magnify(with e: NSEvent) {
        switch e.phase {
        case .began: zoom = 1 + e.magnification
        case .changed: zoom *= 1 + e.magnification
        case .ended, .cancelled: onPinch(zoom); zoom = 1
        default: zoom *= 1 + e.magnification
        }
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
struct Hands: NSViewRepresentable {
    var taps: Bool
    var onTap: () -> Void
    var onReset: () -> Void
    var onPinch: (CGFloat) -> Void
    var onHover: ((Bool) -> Void)? = nil
    func makeNSView(context: Context) -> HandView { let v = HandView(); v.onHover = onHover; return v }
    func updateNSView(_ v: HandView, context: Context) {
        v.taps = taps; v.onTap = onTap; v.onReset = onReset; v.onPinch = onPinch
        if (v.onHover == nil) != (onHover == nil) { v.onHover = onHover; v.updateTrackingAreas() } else { v.onHover = onHover }
    }
}

// MARK: the window

// MARK: v18, THE CAMERA'S RAILS (Marko, 26.10.2026: "same as in the camera, same design for action buttons. Make it a copy
// of the camera on the side, and the same color and everything"): Mantra Manual Camera's RailButton in SwiftUI — a word,
// no box, monospace bold; grey is off, green is on, amber is armed, a dark key does nothing.

let DEAD_KEY = Color(red: 0x33/255, green: 0x38/255, blue: 0x3E/255)
let RAIL_W: CGFloat = 76

enum KeyState { case off, on, armed, dead
    var colour: Color {
        switch self { case .off: return GREY; case .on: return GREEN; case .armed: return AMBER; case .dead: return DEAD_KEY }
    }
}

/// v20 (Marko: "when I hover over any button, you can just change its color to orange so I know it's active")
let HOVER_ORANGE = Color(red: 0xFF/255, green: 0x8A/255, blue: 0x1F/255)
/// v20: a key's height; the keys stand together in the middle of the rail instead of sharing its height
let KEY_H: CGFloat = 40
/// v20: the window with its keys is never shorter than its one rail: ten keys, three lines, the two free corners;
/// v22: eleven (ON · OFF and TOP · ✕ are two keys side by side on one line each)
let MIN_H: CGFloat = 540

struct RailKey: View {
    let label: String
    var sub: String? = nil
    var symbol: String? = nil
    let state: KeyState
    var help: String = ""
    let action: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: { if state != .dead { action() } }) {
            VStack(spacing: 1) {
                if let sym = symbol {
                    Image(systemName: sym).font(.system(size: 19, weight: .bold))
                } else {
                    Text(label).font(.system(size: 15, weight: .bold, design: .monospaced)).kerning(0.6)
                        .lineLimit(1).minimumScaleFactor(0.5)
                }
                if let w = sub { Text(w).font(.system(size: 10, design: .monospaced)).opacity(0.6).lineLimit(1) }
            }
            .foregroundColor(over && state != .dead ? HOVER_ORANGE : state.colour)
            .animation(.easeOut(duration: 0.12), value: over)
            .frame(maxWidth: .infinity).frame(height: KEY_H)
            .contentShape(Rectangle())
        }.buttonStyle(.plain).help(help)
        .onHover { over = $0 }
    }
}

/// A rail: its keys together in the middle (v20, Marko: "They can be together, aligned middle, so I don't need to
/// travel with my mouse too much"); the corners above and below stay free, a press there drags the window
struct Rail<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) { Spacer(minLength: 0); content; Spacer(minLength: 0) }
            .frame(width: RAIL_W).padding(.vertical, CORNER_PT)
    }
}

/// v20: a thin line between the rail's groups
struct RailGap: View {
    var body: some View { Rectangle().fill(SLATE).frame(width: RAIL_W * 0.5, height: 1).padding(.vertical, 6) }
}

/// v22: a word or shape pressed by a tap gesture is an Accessibility button too (MANTRA_MANIFEST swift-apps.md);
/// the old OnOff row view is gone, the rail carries ON OFF
extension View {
    func axButton(_ label: String, id: String, value: String? = nil, _ action: @escaping () -> Void) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityIdentifier(id)
            .accessibilityValue(value ?? "")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, action)
    }
}

struct CloseX: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).foregroundColor(GREY)
                .frame(width: 30, height: 30).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
struct Glyph: View {
    let symbol: String; let tone: Tone; let help: String; let action: () -> Void
    var body: some View {
        Button(action: { if tone != .dead { action() } }) {
            Image(systemName: symbol).font(.system(size: 34, weight: .regular)).foregroundColor(tone.colour)
                .frame(width: 84, height: 64).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(tone == .dead).help(help)
    }
}

struct ClockView: View {
    @ObservedObject var c: Clock
    var pinch: (CGFloat) -> Void {
        { z in
            if z >= PINCH_RATIO { c.enterFullscreen() } else if z <= 1 / PINCH_RATIO { c.leaveFullscreen() }
        }
    }
    var body: some View {
        ZStack {
            INK.opacity(c.back).ignoresSafeArea()
            // the black answers only to the pinch
            Hands(taps: false, onTap: {}, onReset: {}, onPinch: pinch, onHover: { c.hovering = $0 })
            HStack(spacing: 0) {
                GeometryReader { g in
                    let size = fit(c.widest, in: g.size)
                    ZStack {
                        Text(c.digits)
                            .font(.system(size: size, weight: c.bold ? .bold : .regular).monospacedDigit())
                            .foregroundColor(c.prerollEndsAt > 0 ? AMBER : rgb(c.colour))
                            .lineLimit(1).minimumScaleFactor(0.3)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .opacity(c.fore)
                            .allowsHitTesting(false)
                        // the digits themselves are the big button: click, double click, long press, pinch
                        Hands(taps: c.mode != .clock, onTap: { c.onPlay() }, onReset: { c.reset() }, onPinch: pinch)
                            .frame(width: min(g.size.width, size * CGFloat(c.widest.count) * 0.62), height: min(g.size.height, size * 1.1))
                    }
                }
                if !c.fullscreen && !c.sliding {
                    // v20 (Marko: "Everything goes to the right side. The whole control bar is on the right side"):
                    // one rail, its keys together in the middle: full screen above ✕, the modes, the take, the dresses
                    Rail {
                        // v22: the first row, ON OFF … TOP ✕, as the rail's first two lines
                        HStack(spacing: 0) {
                            RailKey(label: "ON", state: .on, help: "Timer Stopwatch Clock runs") {}
                                .accessibilityLabel("On").accessibilityIdentifier("on")
                            RailKey(label: "OFF", state: .off, help: "Quit Timer Stopwatch Clock") { DispatchQueue.main.async { NSApp.terminate(nil) } }
                                .accessibilityLabel("Off").accessibilityIdentifier("off")
                        }
                        HStack(spacing: 0) {
                            RailKey(label: "TOP", state: c.onTop ? .on : .off, help: "Always on top: green, the window stays above every other window") { c.onTop.toggle() }
                                .accessibilityLabel("Top").accessibilityIdentifier("top").accessibilityValue(c.onTop ? "on" : "off")
                            RailKey(label: "", symbol: "xmark", state: .off, help: "Close the window (the clock stays ON)") { c.mainWindow()?.performClose(nil) }
                                .accessibilityLabel("Close window").accessibilityIdentifier("close")
                        }
                        RailKey(label: "", symbol: "arrow.up.left.and.arrow.down.right", state: c.keyState("full"),
                                help: "The whole screen, only the numbers (a double click in a corner, or Esc, brings the window back)") { c.fillScreen() }
                        RailGap()
                        // v21 (Marko: "It's called Timer, Stopwatch, Clock. So Timer is T, Stopwatch is S, Clock is C"):
                        // the app's own order and words; the clock is still kept as "R" in the settings, so his saved mode loads
                        RailKey(label: "T", sub: "TIMER", state: c.keyState("T"), help: "Timer") { if c.mode != .timer { c.reset(); c.mode = .timer } }
                        RailKey(label: "S", sub: "STOPWATCH", state: c.keyState("S"), help: "Stopwatch") { if c.mode != .stopwatch { c.reset(); c.mode = .stopwatch } }
                        RailKey(label: "C", sub: "CLOCK", state: c.keyState("R"), help: "Clock, the time of day") { if c.mode != .clock { c.reset(); c.mode = .clock } }
                        RailGap()
                        RailKey(label: "", symbol: "play.fill", state: c.keyState("play"), help: "Start · pause") { c.onPlay() }
                        RailKey(label: "", symbol: "pause.fill", state: c.keyState("pause"), help: "Pause · resume") { c.onPause() }
                        RailKey(label: "", symbol: "stop.fill", state: c.keyState("stop"), help: "Back to zeros") { c.reset() }
                        RailGap()
                        RailKey(label: "BARE", state: .off, help: "Only the numbers, in this window (a double click in a corner brings the keys back)") { c.enterFullscreen() }
                        RailKey(label: "SET", sub: "v\(VERSION)", state: c.keyState("set"), help: "Settings") { c.settingsOpen.toggle() }
                    }.opacity(c.fore).background(INK.opacity(c.back))
                }
            }
            .ignoresSafeArea(edges: c.fullscreen ? .top : [])
            if c.fullscreen && c.hovering {
                // the thin border, so the bare window can be found and its edges taken
                Rectangle().strokeBorder(Color(white: 0.22), lineWidth: 1).ignoresSafeArea().allowsHitTesting(false)
            }
            if c.settingsOpen {
                Settings(c: c).transition(.opacity)
            }
        }
        .frame(minWidth: c.fullscreen ? 40 : 520, minHeight: c.fullscreen ? 16 : MIN_H)
        // SwiftUI paints its own title-bar band; bare, there is none
        .toolbarBackground(c.fullscreen ? .hidden : .automatic, for: .windowToolbar)
        .toolbar(c.fullscreen ? .hidden : .automatic, for: .windowToolbar)
        .preferredColorScheme(.dark)
    }
    /// the biggest font at which the widest number of this mode fits (digits are about 0.6 em wide)
    func fit(_ s: String, in g: CGSize) -> CGFloat {
        let digits = CGFloat(s.filter { $0.isNumber }.count), colons = CGFloat(s.filter { $0 == ":" }.count)
        let em = digits * 0.6 + colons * 0.3
        return max(8, min(g.width * 0.92 / em, g.height * 0.82))
    }
}

// MARK: the gear: one panel, its ✕ at the far upper right

struct Settings: View {
    @ObservedObject var c: Clock
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Group {
            HStack {
                Text("SETTINGS").font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundColor(SAND)
                Spacer()
                CloseX { c.settingsOpen = false }.help("Close the settings")
            }
            if c.mode == .timer {
                label("TIMER")
                HStack(spacing: 6) {
                    step("−10m", -600); step("−1m", -60); step("−30s", -30)
                    Text(length(c.timerSeconds)).font(.system(size: 20, weight: .bold, design: .monospaced)).foregroundColor(.white)
                        .frame(minWidth: 110)
                    step("+30s", 30); step("+1m", 60); step("+10m", 600)
                }
                label("PRESETS  ·  + keeps the length above · a click uses one · right-click or hold removes it")
                FlowRow(items: c.presets.map { Preset(seconds: $0) } + (c.presets.count < PRESETS_MAX ? [Preset(seconds: nil)] : [])) { (p: Preset) in
                    if let s = p.seconds {
                        chip(length(s), lit: s == c.timerSeconds)
                            .onTapGesture { c.usePreset(s) }
                            .onLongPressGesture(minimumDuration: 0.6) { c.removePreset(s) }
                            .contextMenu { Button("Remove \(length(s))") { c.removePreset(s) } }
                    } else {
                        chip("+", lit: false).onTapGesture { c.keepPreset() }.help("Keep \(length(c.timerSeconds)) as a preset")
                    }
                }
            }
            if c.mode != .clock {
                label(c.mode == .timer ? "COUNT-IN BEFORE THE TIMER" : "COUNT-IN BEFORE THE STOPWATCH")
                HStack(spacing: 6) {
                    small("−5s") { c.nudgePreroll(false) }
                    Text(c.preroll == 0 ? "OFF" : "\(c.preroll) s").font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundColor(.white).frame(minWidth: 70)
                    small("+5s") { c.nudgePreroll(true) }
                }
            }
            label("COLOUR")
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 6), count: 12), spacing: 6) {
                ForEach(SWATCHES, id: \.self) { v in
                    RoundedRectangle(cornerRadius: 4).fill(rgb(v)).frame(width: 30, height: 22)
                        .overlay(Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundColor(.black)
                                    .opacity(v == c.colour ? 1 : 0))
                        .onTapGesture { c.colour = v }
                }
            }
            }.opacity(c.sliding ? 0 : 1)
            fader("FONT", $c.fontTransparency, help: "How see-through the numbers, the glyphs and the words are")
            fader("BACKGROUND", $c.backgroundTransparency, upTo: 1, help: "How see-through the black behind the numbers is (100 %: only the numbers)")
            HStack(spacing: 6) {
                label("WEIGHT")
                chip("NORMAL", lit: !c.bold).onTapGesture { c.bold = false }
                chip("BOLD", lit: c.bold).onTapGesture { c.bold = true }
            }.opacity(c.sliding ? 0 : 1)
            // v22: APP · OFF · TOP, the first row's words for a bare window (ALWAYS ON TOP is TOP now; no QUIT)
            HStack(spacing: 6) {
                label("APP")
                chip("OFF", lit: false).onTapGesture { NSApp.terminate(nil) }
                    .help("Quit Timer Stopwatch Clock (the ✕ above closes only the settings)")
                    .axButton("Off", id: "settings-off") { DispatchQueue.main.async { NSApp.terminate(nil) } }
                chip("TOP", lit: c.onTop).onTapGesture { c.onTop.toggle() }
                    .help("Always on top: lit, the clock stays above every other window")
                    .axButton("Top", id: "settings-top", value: c.onTop ? "on" : "off") { c.onTop.toggle() }
            }.opacity(c.sliding ? 0 : 1)
            Text("© 2026 Mantra Productions").font(.system(size: 11)).foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .center).opacity(c.sliding ? 0 : 1)
        }
        .padding(18)
        .frame(width: 470)
        .background(RoundedRectangle(cornerRadius: 12).fill(SURFACE.opacity(c.sliding ? 0 : 0.97)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(SLATE.opacity(c.sliding ? 0 : 1)))
        .animation(.easeOut(duration: 0.15), value: c.sliding)
    }
    /// v10: one TRANSPARENCY row; while it is held the rest of the panel goes away (v7)
    func fader(_ what: String, _ v: Binding<Double>, upTo top: Double = 0.9, help: String) -> some View {
        HStack(spacing: 10) {
            label("TRANSPARENCY  \(what)").frame(width: 170, alignment: .leading)
            Slider(value: v, in: 0...top, onEditingChanged: { c.sliding = $0 }).frame(width: 190).tint(AMBER)
            Text("\(Int((v.wrappedValue * 100).rounded())) %").font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundColor(SAND).frame(width: 50, alignment: .trailing)
        }.help(help)
    }
    func label(_ t: String) -> some View { Text(t).font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundColor(GREY) }
    func step(_ t: String, _ d: Int) -> some View { small(t) { c.shift(d) } }
    func small(_ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Text(t).font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundColor(SAND)
                .frame(minWidth: 44).padding(.vertical, 5).background(RoundedRectangle(cornerRadius: 5).fill(SLATE)).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    func chip(_ t: String, lit: Bool) -> some View {
        Text(t).font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundColor(lit ? .black : SAND)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 5).fill(lit ? SAND : SLATE)).contentShape(Rectangle())
    }
}
struct Preset: Hashable { var seconds: Int? }
/// six to a row, wrapping: the + is the last cell of the same list, where the next preset will appear
struct FlowRow<Content: View>: View {
    let items: [Preset]; @ViewBuilder let content: (Preset) -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(stride(from: 0, to: items.count, by: 6)), id: \.self) { i in
                HStack(spacing: 6) { ForEach(items[i..<min(i + 6, items.count)], id: \.self) { content($0) } }
            }
        }
    }
}

// MARK: the app

final class Delegate: NSObject, NSApplicationDelegate {
    var keys: Any?
    var corners: Any?
    var wheel: Any?
    func applicationDidFinishLaunching(_ n: Notification) {
        let c = Clock.shared
        // the keyboard: Space starts and pauses, Esc leaves full screen, Delete resets
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            switch e.keyCode {
            case 49: c.onPlay(); return nil
            case 53: if c.settingsOpen { c.settingsOpen = false; return nil }; if c.filling { c.leaveFill(); return nil }; if c.fullscreen { c.leaveFullscreen(); return nil }; return e
            case 51, 117: c.reset(); return nil
            default: return e
            }
        }
        // v8: in full screen a double click in a corner opens the settings (seen before the digits can take it);
        // v13: in R, where a click does nothing, anywhere in the window
        // v18 (Marko, 26.10.2026: "putting the mouse on any corner can drag the window around. Of course, edges
        // resizing and double-click brings back all the action buttons"): bare, a double click in a corner (anywhere
        // in R) brings the keys back; a press in a corner, in either dress, drags the window; the edges stay macOS's resize
        corners = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { e in
            guard !c.settingsOpen, let w = e.window, w == c.mainWindow() else { return e }
            let full = c.filling || w.styleMask.contains(.fullScreen)
            let corner = c.inCorner(e.locationInWindow, of: w, radius: CORNER_PT)
            // v19: a double click in a corner (in R, bare, anywhere) goes to the whole screen without keys and back
            if e.clickCount == 2 && (c.inCorner(e.locationInWindow, of: w) || (c.fullscreen && c.mode == .clock)) {
                c.cornerDoubleClick(); return nil
            }
            if corner && e.clickCount == 1 && !full { w.performDrag(with: e); return nil }
            return e
        }
        wheel = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { e in c.scrolled(e) ? nil : e }
        DispatchQueue.main.async {
            if CommandLine.arguments.contains("--login") { c.mainWindow()?.close(); return }
            // a display left bare comes back that way, and the black as see-through as it was left
            c.chrome()
            // v15: and where it was, as big as it was
            c.restoreFrame()
            if let w = c.mainWindow() {
                for n in [NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didEndLiveResizeNotification] {
                    NotificationCenter.default.addObserver(forName: n, object: w, queue: .main) { _ in c.saveFrame() }
                }
            }
        }
    }
    func applicationWillTerminate(_ n: Notification) { Clock.shared.saveFrame() }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool {
        let ws = s.windows.filter { $0.isMiniaturized || $0.isVisible }
        if ws.isEmpty { return true }
        for w in ws { w.deminiaturize(nil); w.makeKeyAndOrderFront(nil) }
        s.activate(ignoringOtherApps: true)
        return false
    }
}

@main struct TimerStopwatchClock: App {
    @NSApplicationDelegateAdaptor(Delegate.self) var delegate
    @StateObject var clock = Clock.shared
    /// v18: `TimerStopwatchClock --shot out.png [-fullscreen NO]` draws the window off screen into a picture and quits,
    /// so a session can look at the clock without touching his screen (screenshots-without-his-screen)
    init() {
        let a = CommandLine.arguments
        if let i = a.firstIndex(of: "--shot"), i + 1 < a.count {
            // v22: `--shot-size W H` draws it at another size (the minimum, 520 × 540, for the never-cut-text check)
            var sw: CGFloat = 900, sh: CGFloat = 600
            if let j = a.firstIndex(of: "--shot-size"), j + 2 < a.count, let w = Double(a[j + 1]), let h = Double(a[j + 2]) { sw = w; sh = h }
            if a.contains("--shot-settings") { Clock.shared.settingsOpen = true }   // v22: the settings drawn open
            let r = ImageRenderer(content: ClockView(c: Clock.shared).frame(width: sw, height: sh).background(Color.black))
            r.scale = 2
            if let img = r.nsImage, let t = img.tiffRepresentation, let b = NSBitmapImageRep(data: t),
               let png = b.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: a[i + 1]))
            }
            exit(0)
        }
    }
    var body: some Scene {
        WindowGroup("Timer Stopwatch Clock (Mantra)") { ClockView(c: clock) }.defaultSize(width: 900, height: 600)
    }
}
