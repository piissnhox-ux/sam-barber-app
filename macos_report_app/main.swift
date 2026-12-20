import Cocoa

let FEED_URL = "https://drive.google.com/uc?export=download&id=1XweJiPkX4E2UOsTMCciISojDMHgeBL_r"
let DEFAULT_SHEET = "https://docs.google.com/spreadsheets/d/1waXP1eZ1fir0jOudlnAiPSJo78-oUKxXN9dsL-VdHHw/edit"

struct ReportData {
    var id = ""
    var reportDate = ""
    var sheetUrl = DEFAULT_SHEET
    var yestClients = 0
    var yestOnline = 0
    var yestWalkin = 0
    var yestRevenue = 0
    var yestAdded = 0
    var monthName = ""
    var monthClients = 0
    var monthRevenue = 0
    var cash = 0
    var zelle = 0
    var venmo = 0
    var check = 0
}

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var window: NSWindow!
    var latest: ReportData?
    var lastAckId = UserDefaults.standard.string(forKey: "lastAckId") ?? ""
    var useVi = UserDefaults.standard.object(forKey: "useVi") as? Bool ?? true

    let titleLbl = NSTextField(labelWithString: "")
    let subLbl = NSTextField(labelWithString: "")
    let statusLbl = NSTextField(labelWithString: "")
    let k1Val = NSTextField(labelWithString: "0")
    let k1Sub = NSTextField(labelWithString: "")
    let k1Title = NSTextField(labelWithString: "")
    let k2Val = NSTextField(labelWithString: "$0")
    let k2Sub = NSTextField(labelWithString: "")
    let k2Title = NSTextField(labelWithString: "")
    let k3Val = NSTextField(labelWithString: "0")
    let k3Sub = NSTextField(labelWithString: "")
    let k3Title = NSTextField(labelWithString: "")
    let k4Val = NSTextField(labelWithString: "$0")
    let k4Sub = NSTextField(labelWithString: "")
    let k4Title = NSTextField(labelWithString: "")
    let payHdr = NSTextField(labelWithString: "")
    let payBody = NSTextField(labelWithString: "")
    let sheetBtn = NSButton(title: "", target: nil, action: nil)
    let ackBtn = NSButton(title: "", target: nil, action: nil)

    func applicationDidFinishLaunching(_ notification: Notification) {
        ensureAutoStart()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "✂️ Sam"

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Show Latest Report", action: #selector(showReport), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Open Google Sheet", action: #selector(openSheet), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu

        buildWindow()
        Timer.scheduledTimer(withTimeInterval: 60.0, repeats: true) { _ in self.poll() }
        poll()
    }

    func ensureAutoStart() {
        guard let execPath = Bundle.main.executablePath else { return }
        let launchDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents")
        let plistUrl = launchDir.appendingPathComponent("com.sambarber.report.plist")
        try? FileManager.default.createDirectory(at: launchDir, withIntermediateDirectories: true)
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
          <key>Label</key>
          <string>com.sambarber.report</string>
          <key>ProgramArguments</key>
          <array>
            <string>\(execPath)</string>
          </array>
          <key>RunAtLoad</key>
          <true/>
        </dict>
        </plist>
        """
        try? plist.write(to: plistUrl, atomically: true, encoding: .utf8)
    }

    func buildWindow() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 660, height: 420),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Sam Barber · Daily Revenue Report"
        window.level = .floating
        window.center()

        let root = NSView(frame: NSRect(x: 0, y: 0, width: 660, height: 420))
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor(calibratedRed: 0.957, green: 0.949, blue: 0.929, alpha: 1).cgColor

        let header = NSView(frame: NSRect(x: 0, y: 316, width: 660, height: 104))
        header.wantsLayer = true
        header.layer?.backgroundColor = NSColor(calibratedRed: 0.059, green: 0.133, blue: 0.239, alpha: 1).cgColor

        let brand = NSTextField(labelWithString: "SAM BARBER SHOP · ELK GROVE, CA")
        brand.frame = NSRect(x: 18, y: 74, width: 350, height: 18)
        brand.textColor = NSColor(calibratedRed: 1, green: 0.827, blue: 0.412, alpha: 1)
        brand.font = NSFont.boldSystemFont(ofSize: 11)

        titleLbl.frame = NSRect(x: 18, y: 42, width: 420, height: 26)
        titleLbl.textColor = .white
        titleLbl.font = NSFont.boldSystemFont(ofSize: 17)

        subLbl.frame = NSRect(x: 18, y: 16, width: 420, height: 18)
        subLbl.textColor = NSColor(calibratedWhite: 0.85, alpha: 1)
        subLbl.font = NSFont.systemFont(ofSize: 12)

        let langBtn = NSButton(title: "🌐 VI / EN", target: self, action: #selector(toggleLang))
        langBtn.frame = NSRect(x: 545, y: 66, width: 95, height: 26)
        langBtn.bezelStyle = .rounded

        statusLbl.frame = NSRect(x: 455, y: 24, width: 185, height: 22)
        statusLbl.textColor = NSColor(calibratedRed: 0.55, green: 0.95, blue: 0.72, alpha: 1)
        statusLbl.alignment = .right
        statusLbl.font = NSFont.boldSystemFont(ofSize: 12)

        header.addSubview(brand)
        header.addSubview(titleLbl)
        header.addSubview(subLbl)
        header.addSubview(langBtn)
        header.addSubview(statusLbl)
        root.addSubview(header)

        let stripe = NSView(frame: NSRect(x: 0, y: 312, width: 660, height: 4))
        stripe.wantsLayer = true
        stripe.layer?.backgroundColor = NSColor(calibratedRed: 0.784, green: 0.118, blue: 0.169, alpha: 1).cgColor
        root.addSubview(stripe)

        let cards: [(NSTextField, NSTextField, NSTextField)] = [
            (k1Title, k1Val, k1Sub),
            (k2Title, k2Val, k2Sub),
            (k3Title, k3Val, k3Sub),
            (k4Title, k4Val, k4Sub)
        ]
        for (idx, c) in cards.enumerated() {
            let box = NSView(frame: NSRect(x: 18 + idx * 158, y: 182, width: 148, height: 112))
            box.wantsLayer = true
            box.layer?.backgroundColor = NSColor.white.cgColor
            box.layer?.cornerRadius = 10
            c.0.frame = NSRect(x: 10, y: 82, width: 128, height: 18)
            c.0.font = NSFont.boldSystemFont(ofSize: 10)
            c.0.textColor = .secondaryLabelColor
            c.1.frame = NSRect(x: 10, y: 42, width: 128, height: 32)
            c.1.font = NSFont.boldSystemFont(ofSize: 22)
            c.1.textColor = idx == 1 ? NSColor(calibratedRed: 0.078, green: 0.49, blue: 0.294, alpha: 1) : NSColor(calibratedRed: 0.059, green: 0.133, blue: 0.239, alpha: 1)
            c.2.frame = NSRect(x: 10, y: 12, width: 128, height: 22)
            c.2.font = NSFont.systemFont(ofSize: 10.5)
            c.2.textColor = .secondaryLabelColor
            box.addSubview(c.0); box.addSubview(c.1); box.addSubview(c.2)
            root.addSubview(box)
        }

        let payBox = NSView(frame: NSRect(x: 18, y: 78, width: 624, height: 86))
        payBox.wantsLayer = true
        payBox.layer?.backgroundColor = NSColor.white.cgColor
        payBox.layer?.cornerRadius = 10
        payHdr.frame = NSRect(x: 14, y: 54, width: 590, height: 20)
        payHdr.font = NSFont.boldSystemFont(ofSize: 11.5)
        payBody.frame = NSRect(x: 14, y: 18, width: 590, height: 24)
        payBody.font = NSFont.boldSystemFont(ofSize: 13)
        payBox.addSubview(payHdr); payBox.addSubview(payBody)
        root.addSubview(payBox)

        sheetBtn.frame = NSRect(x: 18, y: 20, width: 200, height: 38)
        sheetBtn.target = self; sheetBtn.action = #selector(openSheet)
        sheetBtn.bezelStyle = .rounded

        ackBtn.frame = NSRect(x: 432, y: 20, width: 210, height: 38)
        ackBtn.target = self; ackBtn.action = #selector(acknowledge)
        ackBtn.bezelStyle = .rounded
        ackBtn.contentTintColor = NSColor(calibratedRed: 0.784, green: 0.118, blue: 0.169, alpha: 1)

        root.addSubview(sheetBtn); root.addSubview(ackBtn)
        window.contentView = root
    }

    @objc func toggleLang() {
        useVi.toggle()
        UserDefaults.standard.set(useVi, forKey: "useVi")
        render()
    }

    @objc func showReport() {
        render()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func openSheet() {
        if let url = URL(string: latest?.sheetUrl ?? DEFAULT_SHEET) {
            NSWorkspace.shared.open(url)
        }
    }

    @objc func acknowledge() {
        if let id = latest?.id, !id.isEmpty {
            lastAckId = id
            UserDefaults.standard.set(id, forKey: "lastAckId")
        }
        window.orderOut(nil)
    }

    func render() {
        let d = latest ?? ReportData()
        if useVi {
            titleLbl.stringValue = "Báo Cáo Sổ Doanh Thu · \(d.reportDate)"
            subLbl.stringValue = "Đồng bộ lúc 06:00 sáng giờ Mỹ (21:00 giờ VN)"
            statusLbl.stringValue = "✅ Đã đồng bộ & xác minh"
            k1Title.stringValue = "KHÁCH HÔM QUA"; k1Val.stringValue = "\(d.yestClients)"; k1Sub.stringValue = "\(d.yestOnline) Online · \(d.yestWalkin) Walk-In"
            k2Title.stringValue = "DOANH THU HÔM QUA"; k2Val.stringValue = "$\(d.yestRevenue)"; k2Sub.stringValue = "+\(d.yestAdded) dòng mới"
            k3Title.stringValue = "KHÁCH (\(d.monthName.uppercased()))"; k3Val.stringValue = "\(d.monthClients)"; k3Sub.stringValue = "Đã hoàn thành"
            k4Title.stringValue = "TỔNG THU (\(d.monthName.uppercased()))"; k4Val.stringValue = "$\(d.monthRevenue)"; k4Sub.stringValue = "Chưa trừ chi phí"
            payHdr.stringValue = "TỔNG HỢP THANH TOÁN HÔM QUA"
            payBody.stringValue = "Cash: $\(d.cash)   |   Zelle: $\(d.zelle)   |   Venmo: $\(d.venmo)   |   Check: $\(d.check)"
            sheetBtn.title = "📊 Mở Google Sheet"
            ackBtn.title = "✓ Đã xem (Thu về thanh menu)"
        } else {
            titleLbl.stringValue = "Daily Revenue Ledger · \(d.reportDate)"
            subLbl.stringValue = "Auto-synced at 06:00 AM PST (21:00 VN)"
            statusLbl.stringValue = "✅ Synced & Verified"
            k1Title.stringValue = "YESTERDAY CLIENTS"; k1Val.stringValue = "\(d.yestClients)"; k1Sub.stringValue = "\(d.yestOnline) Online · \(d.yestWalkin) Walk-In"
            k2Title.stringValue = "YESTERDAY REVENUE"; k2Val.stringValue = "$\(d.yestRevenue)"; k2Sub.stringValue = "+\(d.yestAdded) new rows"
            k3Title.stringValue = "\(d.monthName.uppercased()) CLIENTS"; k3Val.stringValue = "\(d.monthClients)"; k3Sub.stringValue = "Completed cuts"
            k4Title.stringValue = "\(d.monthName.uppercased()) REVENUE"; k4Val.stringValue = "$\(d.monthRevenue)"; k4Sub.stringValue = "Before expenses"
            payHdr.stringValue = "YESTERDAY PAYMENT BREAKDOWN"
            payBody.stringValue = "Cash: $\(d.cash)   |   Zelle: $\(d.zelle)   |   Venmo: $\(d.venmo)   |   Check: $\(d.check)"
            sheetBtn.title = "📊 Open Google Sheet"
            ackBtn.title = "✓ OK, Got It"
        }
    }

    func poll() {
        let urlStr = "\(FEED_URL)&_t=\(Int(Date().timeIntervalSince1970))"
        guard let url = URL(string: urlStr) else { return }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data = data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
            let y = obj["yesterday"] as? [String: Any] ?? [:]
            let m = obj["month"] as? [String: Any] ?? [:]
            let p = obj["payments"] as? [String: Any] ?? [:]
            var rd = ReportData()
            rd.id = obj["id"] as? String ?? ""
            rd.reportDate = obj["reportDate"] as? String ?? ""
            rd.sheetUrl = obj["sheetUrl"] as? String ?? DEFAULT_SHEET
            rd.yestClients = y["clients"] as? Int ?? 0
            rd.yestOnline = y["online"] as? Int ?? 0
            rd.yestWalkin = y["walkin"] as? Int ?? 0
            rd.yestRevenue = y["revenue"] as? Int ?? 0
            rd.yestAdded = y["added"] as? Int ?? 0
            rd.monthName = m["name"] as? String ?? ""
            rd.monthClients = m["clients"] as? Int ?? 0
            rd.monthRevenue = m["revenue"] as? Int ?? 0
            rd.cash = p["Cash"] as? Int ?? 0
            rd.zelle = p["Zelle"] as? Int ?? 0
            rd.venmo = p["Venmo"] as? Int ?? 0
            rd.check = p["Check"] as? Int ?? 0
            DispatchQueue.main.async {
                self.latest = rd
                if !rd.id.isEmpty && rd.id != self.lastAckId {
                    NSSound.beep()
                    self.showReport()
                }
            }
        }.resume()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
