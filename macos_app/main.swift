import Cocoa
import WebKit
import AVFoundation
import UserNotifications

let kAdminURL = "https://sam-barber-shop-ca.web.app/admin"
let kAppointmentsAPI = "https://firestore.googleapis.com/v1/projects/sam-barber-shop-ca/databases/(default)/documents/appointments?pageSize=100"

class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, WKNavigationDelegate {
    var window: NSWindow!
    var webView: WKWebView!
    var statusItem: NSStatusItem!
    let synthesizer = AVSpeechSynthesizer()
    var seenIds = Set<String>()
    var initialLoaded = false
    var pollTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }

        // Menu Bar Icon (✂️)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "✂️ Sam"
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Open Sam Barber Admin", action: #selector(showWindow), keyEquivalent: "o"))
        menu.addItem(NSMenuItem(title: "Test Booking Alert", action: #selector(testAlert), keyEquivalent: "t"))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q"))
        statusItem.menu = menu

        // Main Window
        let rect = NSRect(x: 0, y: 0, width: 1180, height: 780)
        window = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Sam Barber Shop · Admin & Booking Alerts"
        window.center()
        window.delegate = self

        let config = WKWebViewConfiguration()
        webView = WKWebView(frame: rect, configuration: config)
        webView.navigationDelegate = self
        window.contentView = webView
        if let url = URL(string: kAdminURL) {
            webView.load(URLRequest(url: url))
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        pollAppointments()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.pollAppointments()
        }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        window.orderOut(nil)
        return false
    }

    @objc func showWindow() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func testAlert() {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        triggerAlert(code: "BK-TEST", name: "Kevin Tran", services: "Fade Cut", date: df.string(from: Date()), time: "2:30 PM")
    }

    @objc func quitApp() {
        NSApp.terminate(nil)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url, let host = url.host, host != "sam-barber-shop-ca.web.app" {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func monthDayPhrase(_ dateStr: String) -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        if dateStr.isEmpty || dateStr == df.string(from: Date()) { return "today" }
        let parts = dateStr.split(separator: "-")
        guard parts.count == 3, let m = Int(parts[1]), let d = Int(parts[2]), m >= 1, m <= 12, d >= 1, d <= 31 else { return "" }
        let months = ["January","February","March","April","May","June","July","August","September","October","November","December"]
        var ord = "\(d)th"
        if !(11...13).contains(d) {
            switch d % 10 {
            case 1: ord = "\(d)st"
            case 2: ord = "\(d)nd"
            case 3: ord = "\(d)rd"
            default: break
            }
        }
        return "on \(months[m - 1]) \(ord)"
    }

    func pollAppointments() {
        guard let url = URL(string: kAppointmentsAPI) else { return }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let self = self, let data = data,
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let docs = root["documents"] as? [[String: Any]] else {
                self?.initialLoaded = true
                return
            }

            var newlyAdded: [(String, String, String, String, String)] = []
            for doc in docs {
                guard let namePath = doc["name"] as? String,
                      let id = namePath.split(separator: "/").last.map(String.init),
                      !id.isEmpty else { continue }
                let fields = doc["fields"] as? [String: Any] ?? [:]
                func str(_ k: String) -> String {
                    (fields[k] as? [String: Any])?["stringValue"] as? String ?? ""
                }
                if self.initialLoaded && !self.seenIds.contains(id) {
                    let cname = str("name").isEmpty ? "Customer" : str("name")
                    newlyAdded.append((id, cname, str("services"), str("date"), str("time")))
                }
                self.seenIds.insert(id)
            }
            self.initialLoaded = true

            if let first = newlyAdded.first {
                DispatchQueue.main.async {
                    self.triggerAlert(code: first.0, name: first.1, services: first.2, date: first.3, time: first.4)
                }
            }
        }.resume()
    }

    func triggerAlert(code: String, name: String, services: String, date: String, time: String) {
        NSSound(named: "Glass")?.play()

        let phrase = monthDayPhrase(date)
        let utter = AVSpeechUtterance(string: "New appointment from \(name), \(phrase) at \(time).")
        utter.voice = AVSpeechSynthesisVoice(language: "en-US")
        utter.rate = 0.48
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer.speak(utter)

        let content = UNMutableNotificationContent()
        content.title = "✂️ New Booking · \(code)"
        content.body = "\(name) (\(services)) — \(date) at \(time)"
        content.sound = .default
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
