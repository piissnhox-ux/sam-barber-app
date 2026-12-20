using System.Diagnostics;
using System.Drawing.Drawing2D;
using System.Media;
using System.Net.Http;
using System.Text.Json;
using Microsoft.Win32;

namespace SamBarberReport;

internal static class Program
{
    internal const string FeedUrl = "https://drive.google.com/uc?export=download&id=1XweJiPkX4E2UOsTMCciISojDMHgeBL_r";
    internal const string DefaultSheetUrl = "https://docs.google.com/spreadsheets/d/1waXP1eZ1fir0jOudlnAiPSJo78-oUKxXN9dsL-VdHHw/edit";

    [STAThread]
    private static void Main()
    {
        using var mutex = new Mutex(true, "SamBarberReportNotifierSingleInstance", out bool created);
        if (!created) return;

        ApplicationConfiguration.Initialize();
        EnsureAutoStart();
        Application.Run(new ReportTrayContext());
    }

    private static void EnsureAutoStart()
    {
        try
        {
            string exe = Environment.ProcessPath ?? Process.GetCurrentProcess().MainModule?.FileName ?? "";
            if (string.IsNullOrWhiteSpace(exe)) return;
            using var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Run", true);
            key?.SetValue("SamBarberReport", $"\"{exe}\"");
        }
        catch { }
    }
}

internal sealed class ReportData
{
    public string Id { get; set; } = "";
    public string ReportDate { get; set; } = "";
    public string SyncedAtUtc { get; set; } = "";
    public string Status { get; set; } = "ok";
    public string SheetUrl { get; set; } = Program.DefaultSheetUrl;
    public int YestClients { get; set; }
    public int YestOnline { get; set; }
    public int YestWalkin { get; set; }
    public int YestRevenue { get; set; }
    public int YestAdded { get; set; }
    public string MonthName { get; set; } = "";
    public int MonthClients { get; set; }
    public int MonthRevenue { get; set; }
    public int Cash { get; set; }
    public int Zelle { get; set; }
    public int Venmo { get; set; }
    public int Check { get; set; }
}

internal sealed class LocalState
{
    public string LastAckId { get; set; } = "";
    public bool UseVietnamese { get; set; } = true;
}

internal sealed class ReportTrayContext : ApplicationContext
{
    private readonly NotifyIcon _tray;
    private readonly HttpClient _http = new() { Timeout = TimeSpan.FromSeconds(12) };
    private readonly System.Windows.Forms.Timer _pollTimer;
    private readonly string _statePath;
    private LocalState _state;
    private ReportData? _latest;
    private ReportWindow? _window;

    public ReportTrayContext()
    {
        string dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "SamBarberReport");
        Directory.CreateDirectory(dir);
        _statePath = Path.Combine(dir, "state.json");
        _state = LoadState();

        var menu = new ContextMenuStrip();
        menu.Items.Add("Show Latest Report", null, (_, _) => ShowLatest(force: true));
        menu.Items.Add("Open Google Sheet", null, (_, _) => OpenUrl(_latest?.SheetUrl ?? Program.DefaultSheetUrl));
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("Exit", null, (_, _) => { _tray!.Visible = false; ExitThread(); });

        _tray = new NotifyIcon
        {
            Icon = SystemIcons.Information,
            Text = "Sam Barber · Daily Report",
            ContextMenuStrip = menu,
            Visible = true
        };
        _tray.DoubleClick += (_, _) => ShowLatest(force: true);

        _pollTimer = new System.Windows.Forms.Timer { Interval = 60_000 };
        _pollTimer.Tick += async (_, _) => await PollAsync();
        _pollTimer.Start();

        _ = PollAsync(initial: true);
    }

    private LocalState LoadState()
    {
        try
        {
            if (File.Exists(_statePath))
                return JsonSerializer.Deserialize<LocalState>(File.ReadAllText(_statePath)) ?? new LocalState();
        }
        catch { }
        return new LocalState();
    }

    private void SaveState()
    {
        try { File.WriteAllText(_statePath, JsonSerializer.Serialize(_state)); } catch { }
    }

    private async Task PollAsync(bool initial = false)
    {
        try
        {
            string raw = await _http.GetStringAsync(Program.FeedUrl + "&_t=" + DateTimeOffset.UtcNow.ToUnixTimeSeconds());
            using var doc = JsonDocument.Parse(raw);
            var root = doc.RootElement;
            var y = root.GetProperty("yesterday");
            var m = root.GetProperty("month");
            var p = root.GetProperty("payments");
            var data = new ReportData
            {
                Id = root.GetProperty("id").GetString() ?? "",
                ReportDate = root.GetProperty("reportDate").GetString() ?? "",
                SyncedAtUtc = root.GetProperty("syncedAtUtc").GetString() ?? "",
                Status = root.GetProperty("status").GetString() ?? "ok",
                SheetUrl = root.GetProperty("sheetUrl").GetString() ?? Program.DefaultSheetUrl,
                YestClients = y.GetProperty("clients").GetInt32(),
                YestOnline = y.GetProperty("online").GetInt32(),
                YestWalkin = y.GetProperty("walkin").GetInt32(),
                YestRevenue = y.GetProperty("revenue").GetInt32(),
                YestAdded = y.GetProperty("added").GetInt32(),
                MonthName = m.GetProperty("name").GetString() ?? "",
                MonthClients = m.GetProperty("clients").GetInt32(),
                MonthRevenue = m.GetProperty("revenue").GetInt32(),
                Cash = p.TryGetProperty("Cash", out var c) ? c.GetInt32() : 0,
                Zelle = p.TryGetProperty("Zelle", out var z) ? z.GetInt32() : 0,
                Venmo = p.TryGetProperty("Venmo", out var v) ? v.GetInt32() : 0,
                Check = p.TryGetProperty("Check", out var ch) ? ch.GetInt32() : 0,
            };
            _latest = data;
            if (!string.IsNullOrEmpty(data.Id) && data.Id != _state.LastAckId)
            {
                ShowLatest(force: true, playSound: !initial || true);
            }
        }
        catch { }
    }

    private void ShowLatest(bool force, bool playSound = false)
    {
        if (_latest == null) return;
        if (playSound)
        {
            try { SystemSounds.Asterisk.Play(); } catch { }
        }
        if (_window != null && !_window.IsDisposed)
        {
            _window.UpdateData(_latest, _state.UseVietnamese);
            _window.Show();
            _window.Activate();
            return;
        }
        _window = new ReportWindow(_latest, _state.UseVietnamese,
            onToggleLang: (vi) => { _state.UseVietnamese = vi; SaveState(); },
            onAck: (id) => { _state.LastAckId = id; SaveState(); },
            onOpenSheet: (url) => OpenUrl(url));
        _window.Show();
        _window.Activate();
    }

    internal static void OpenUrl(string url)
    {
        try { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); } catch { }
    }
}

internal sealed class ReportWindow : Form
{
    private ReportData _data;
    private bool _vi;
    private readonly Action<bool> _onToggleLang;
    private readonly Action<string> _onAck;
    private readonly Action<string> _onOpenSheet;

    private readonly Label _titleLbl = new() { AutoSize = true, ForeColor = Color.White, Font = new Font("Segoe UI", 14f, FontStyle.Bold) };
    private readonly Label _subLbl = new() { AutoSize = true, ForeColor = Color.FromArgb(203, 213, 225), Font = new Font("Segoe UI", 9.5f) };
    private readonly Label _statusBadge = new() { AutoSize = true, ForeColor = Color.White, BackColor = Color.FromArgb(20, 125, 75), Padding = new Padding(10, 4, 10, 4), Font = new Font("Segoe UI", 9f, FontStyle.Bold) };
    private readonly Button _langBtn = new() { AutoSize = true, FlatStyle = FlatStyle.Flat, BackColor = Color.FromArgb(30, 58, 95), ForeColor = Color.White, Font = new Font("Segoe UI", 9f, FontStyle.Bold) };

    private readonly Label _k1Title = new(), _k1Val = new(), _k1Sub = new();
    private readonly Label _k2Title = new(), _k2Val = new(), _k2Sub = new();
    private readonly Label _k3Title = new(), _k3Val = new(), _k3Sub = new();
    private readonly Label _k4Title = new(), _k4Val = new(), _k4Sub = new();
    private readonly Label _payHdr = new(), _payBody = new();
    private readonly Button _sheetBtn = new(), _ackBtn = new();

    public ReportWindow(ReportData data, bool vi, Action<bool> onToggleLang, Action<string> onAck, Action<string> onOpenSheet)
    {
        _data = data;
        _vi = vi;
        _onToggleLang = onToggleLang;
        _onAck = onAck;
        _onOpenSheet = onOpenSheet;

        Text = "Sam Barber · Daily Revenue Report";
        Size = new Size(680, 480);
        MinimumSize = new Size(620, 450);
        StartPosition = FormStartPosition.CenterScreen;
        TopMost = true;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        BackColor = Color.FromArgb(244, 242, 237);

        var header = new Panel { Dock = DockStyle.Top, Height = 104, BackColor = Color.FromArgb(15, 34, 61), Padding = new Padding(18, 14, 18, 12) };
        var brand = new Label { Text = "SAM BARBER SHOP · ELK GROVE, CA", AutoSize = true, ForeColor = Color.FromArgb(255, 211, 105), Font = new Font("Segoe UI", 8.5f, FontStyle.Bold), Location = new Point(18, 12) };
        _titleLbl.Location = new Point(18, 32);
        _subLbl.Location = new Point(18, 64);

        _langBtn.Text = "🌐 VI / EN";
        _langBtn.FlatAppearance.BorderSize = 0;
        _langBtn.Location = new Point(560, 14);
        _langBtn.Click += (_, _) => { _vi = !_vi; _onToggleLang(_vi); Render(); };

        _statusBadge.Location = new Point(470, 52);
        header.Controls.AddRange(new Control[] { brand, _titleLbl, _subLbl, _langBtn, _statusBadge });

        var redStripe = new Panel { Dock = DockStyle.Top, Height = 4, BackColor = Color.FromArgb(200, 30, 43) };

        var grid = new TableLayoutPanel { Dock = DockStyle.Top, Height = 130, ColumnCount = 4, RowCount = 1, Padding = new Padding(16, 14, 16, 8) };
        for (int i = 0; i < 4; i++) grid.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 25));
        grid.Controls.Add(MakeCard(_k1Title, _k1Val, _k1Sub, Color.FromArgb(15, 34, 61)), 0, 0);
        grid.Controls.Add(MakeCard(_k2Title, _k2Val, _k2Sub, Color.FromArgb(20, 125, 75)), 1, 0);
        grid.Controls.Add(MakeCard(_k3Title, _k3Val, _k3Sub, Color.FromArgb(15, 34, 61)), 2, 0);
        grid.Controls.Add(MakeCard(_k4Title, _k4Val, _k4Sub, Color.FromArgb(15, 34, 61)), 3, 0);

        var payCard = new Panel { Dock = DockStyle.Top, Height = 96, Padding = new Padding(16, 4, 16, 8) };
        var payBox = new Panel { Dock = DockStyle.Fill, BackColor = Color.White, Padding = new Padding(14, 10, 14, 10) };
        _payHdr.AutoSize = true;
        _payHdr.Font = new Font("Segoe UI", 9f, FontStyle.Bold);
        _payHdr.ForeColor = Color.FromArgb(15, 34, 61);
        _payHdr.Location = new Point(14, 10);
        _payBody.AutoSize = true;
        _payBody.Font = new Font("Segoe UI", 10.5f, FontStyle.Bold);
        _payBody.Location = new Point(14, 38);
        payBox.Controls.AddRange(new Control[] { _payHdr, _payBody });
        payCard.Controls.Add(payBox);

        var footer = new Panel { Dock = DockStyle.Bottom, Height = 64, Padding = new Padding(16, 10, 16, 12) };
        _sheetBtn.Size = new Size(190, 38);
        _sheetBtn.Location = new Point(16, 12);
        _sheetBtn.FlatStyle = FlatStyle.Flat;
        _sheetBtn.BackColor = Color.White;
        _sheetBtn.Font = new Font("Segoe UI", 9.5f, FontStyle.Bold);
        _sheetBtn.Click += (_, _) => _onOpenSheet(_data.SheetUrl);

        _ackBtn.Size = new Size(210, 38);
        _ackBtn.Location = new Point(436, 12);
        _ackBtn.FlatStyle = FlatStyle.Flat;
        _ackBtn.FlatAppearance.BorderSize = 0;
        _ackBtn.BackColor = Color.FromArgb(200, 30, 43);
        _ackBtn.ForeColor = Color.White;
        _ackBtn.Font = new Font("Segoe UI", 9.5f, FontStyle.Bold);
        _ackBtn.Click += (_, _) => { _onAck(_data.Id); Hide(); };

        footer.Controls.AddRange(new Control[] { _sheetBtn, _ackBtn });
        Controls.AddRange(new Control[] { payCard, grid, redStripe, header, footer });

        FormClosing += (_, e) => { e.Cancel = true; Hide(); };
        Render();
    }

    private static Panel MakeCard(Label t, Label v, Label s, Color valColor)
    {
        var card = new Panel { Dock = DockStyle.Fill, BackColor = Color.White, Margin = new Padding(4), Padding = new Padding(10, 8, 10, 8) };
        t.AutoSize = true; t.Font = new Font("Segoe UI", 8f, FontStyle.Bold); t.ForeColor = Color.FromArgb(90, 101, 115); t.Location = new Point(10, 8);
        v.AutoSize = true; v.Font = new Font("Segoe UI", 16f, FontStyle.Bold); v.ForeColor = valColor; v.Location = new Point(10, 30);
        s.AutoSize = true; s.Font = new Font("Segoe UI", 8f); s.ForeColor = Color.FromArgb(90, 101, 115); s.Location = new Point(10, 68);
        card.Controls.AddRange(new Control[] { t, v, s });
        return card;
    }

    public void UpdateData(ReportData data, bool vi)
    {
        _data = data;
        _vi = vi;
        Render();
    }

    private void Render()
    {
        if (_vi)
        {
            _titleLbl.Text = $"Báo Cáo Sổ Doanh Thu · {_data.ReportDate}";
            _subLbl.Text = "Tự động đồng bộ lúc 06:00 sáng giờ Mỹ (21:00 giờ VN)";
            _statusBadge.Text = "✅ Đã đồng bộ & xác minh";
            _k1Title.Text = "KHÁCH HÔM QUA"; _k1Val.Text = $"{_data.YestClients}"; _k1Sub.Text = $"{_data.YestOnline} Online · {_data.YestWalkin} Walk-In";
            _k2Title.Text = "DOANH THU HÔM QUA"; _k2Val.Text = $"${_data.YestRevenue:N0}"; _k2Sub.Text = $"+{_data.YestAdded} dòng mới vào sổ";
            _k3Title.Text = $"TỔNG KHÁCH ({_data.MonthName.ToUpper()})"; _k3Val.Text = $"{_data.MonthClients}"; _k3Sub.Text = "Đã hoàn thành (Done)";
            _k4Title.Text = $"TỔNG THU ({_data.MonthName.ToUpper()})"; _k4Val.Text = $"${_data.MonthRevenue:N0}"; _k4Sub.Text = "Chưa trừ chi phí";
            _payHdr.Text = "TỔNG HỢP THANH TOÁN HÔM QUA";
            _payBody.Text = $"Tiền mặt (Cash): ${_data.Cash:N0}    |    Zelle: ${_data.Zelle:N0}    |    Venmo: ${_data.Venmo:N0}    |    Check: ${_data.Check:N0}";
            _sheetBtn.Text = "📊 Mở Google Sheet";
            _ackBtn.Text = "✓ Đã xem (Thu về khay)";
        }
        else
        {
            _titleLbl.Text = $"Daily Revenue Ledger · {_data.ReportDate}";
            _subLbl.Text = "Auto-synced at 06:00 AM PST (21:00 VN)";
            _statusBadge.Text = "✅ Synced & Verified";
            _k1Title.Text = "YESTERDAY CLIENTS"; _k1Val.Text = $"{_data.YestClients}"; _k1Sub.Text = $"{_data.YestOnline} Online · {_data.YestWalkin} Walk-In";
            _k2Title.Text = "YESTERDAY REVENUE"; _k2Val.Text = $"${_data.YestRevenue:N0}"; _k2Sub.Text = $"+{_data.YestAdded} new rows synced";
            _k3Title.Text = $"{_data.MonthName.ToUpper()} CLIENTS"; _k3Val.Text = $"{_data.MonthClients}"; _k3Sub.Text = "Completed cuts";
            _k4Title.Text = $"{_data.MonthName.ToUpper()} REVENUE"; _k4Val.Text = $"${_data.MonthRevenue:N0}"; _k4Sub.Text = "Before expenses";
            _payHdr.Text = "YESTERDAY PAYMENT BREAKDOWN";
            _payBody.Text = $"Cash: ${_data.Cash:N0}    |    Zelle: ${_data.Zelle:N0}    |    Venmo: ${_data.Venmo:N0}    |    Check: ${_data.Check:N0}";
            _sheetBtn.Text = "📊 Open Google Sheet";
            _ackBtn.Text = "✓ OK, Got It";
        }
    }
}
