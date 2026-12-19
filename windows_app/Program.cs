using System.Drawing;
using System.Media;
using System.Net.Http;
using System.Speech.Synthesis;
using System.Text.Json;
using System.Windows.Forms;
using Microsoft.Web.WebView2.WinForms;

namespace SamBarberThongBao;

internal static class Program
{
    [STAThread]
    static void Main(string[] args)
    {
        ApplicationConfiguration.Initialize();
        using var mutex = new Mutex(true, "SamBarber_ThongBao_SingleInstance", out bool createdNew);
        if (!createdNew)
        {
            MessageBox.Show("Sam Barber Thông Báo is already running in the system tray (bottom-right).", "Sam Barber Shop");
            return;
        }
        bool testPopup = args.Any(a => string.Equals(a, "--test-popup", StringComparison.OrdinalIgnoreCase));
        Application.Run(new MainForm(testPopup));
    }
}

internal sealed class MainForm : Form
{
    private const string AdminUrl = "https://sam-barber-shop-ca.web.app/admin";
    private const string AppointmentsApi = "https://firestore.googleapis.com/v1/projects/sam-barber-shop-ca/databases/(default)/documents/appointments?pageSize=100";

    private readonly WebView2 _webView = new() { Dock = DockStyle.Fill };
    private readonly NotifyIcon _tray;
    private readonly HttpClient _http = new() { Timeout = TimeSpan.FromSeconds(8) };
    private readonly System.Windows.Forms.Timer _pollTimer = new() { Interval = 5000 };
    private readonly HashSet<string> _seenIds = new();
    private bool _initialLoaded;
    private bool _allowExit;
    private PopupAlertForm? _activePopup;
    private SpeechSynthesizer? _synth;

    public MainForm(bool testPopup)
    {
        Text = "Sam Barber Shop · Admin & Booking Alerts";
        Width = 1180;
        Height = 780;
        StartPosition = FormStartPosition.CenterScreen;
        Controls.Add(_webView);

        try
        {
            _synth = new SpeechSynthesizer();
            _synth.SelectVoiceByHints(VoiceGender.Female, VoiceAge.Adult);
            _synth.Rate = 0;
            _synth.Volume = 100;
        }
        catch { }

        var menu = new ContextMenuStrip();
        menu.Items.Add("Open Sam Barber Admin", null, (_, _) => ShowMainWindow());
        menu.Items.Add("Test Booking Alert", null, (_, _) => TriggerAlert("BK-TEST", "Kevin Tran", "Fade Cut", DateTime.Now.ToString("yyyy-MM-dd"), "2:30 PM"));
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("Exit", null, (_, _) => { _allowExit = true; Close(); });

        _tray = new NotifyIcon
        {
            Icon = SystemIcons.Application,
            Text = "Sam Barber Shop (running in background)",
            ContextMenuStrip = menu,
            Visible = true,
        };
        _tray.DoubleClick += (_, _) => ShowMainWindow();

        FormClosing += (_, e) =>
        {
            if (!_allowExit && e.CloseReason == CloseReason.UserClosing)
            {
                e.Cancel = true;
                Hide();
                _tray.ShowBalloonTip(2500, "Sam Barber Shop stays active", "Minimized to system tray to keep announcing new bookings.", ToolTipIcon.Info);
            }
        };
        FormClosed += (_, _) =>
        {
            _pollTimer.Stop();
            _tray.Visible = false;
            _tray.Dispose();
            _synth?.Dispose();
        };

        _pollTimer.Tick += async (_, _) => await PollAppointmentsAsync();

        Load += async (_, _) =>
        {
            await InitWebViewAsync();
            await PollAppointmentsAsync();
            _pollTimer.Start();
            if (testPopup)
            {
                TriggerAlert("BK-TEST", "Kevin Tran", "Fade Cut", DateTime.Now.ToString("yyyy-MM-dd"), "2:30 PM");
            }
        };
    }

    private async Task InitWebViewAsync()
    {
        try
        {
            await _webView.EnsureCoreWebView2Async();
            _webView.Source = new Uri(AdminUrl);
        }
        catch (Exception ex)
        {
            MessageBox.Show("WebView2 failed to start: " + ex.Message, "Sam Barber Shop");
        }
    }

    private async Task PollAppointmentsAsync()
    {
        try
        {
            var json = await _http.GetStringAsync(AppointmentsApi);
            using var doc = JsonDocument.Parse(json);
            if (!doc.RootElement.TryGetProperty("documents", out var docs) || docs.ValueKind != JsonValueKind.Array)
            {
                _initialLoaded = true;
                return;
            }
            var newlyAdded = new List<(string id, string name, string services, string date, string time)>();
            foreach (var item in docs.EnumerateArray())
            {
                if (!item.TryGetProperty("name", out var nameProp)) continue;
                var id = (nameProp.GetString() ?? "").Split('/').LastOrDefault() ?? "";
                if (string.IsNullOrEmpty(id)) continue;

                string GetStr(string key)
                {
                    if (item.TryGetProperty("fields", out var f) && f.TryGetProperty(key, out var k) && k.TryGetProperty("stringValue", out var sv))
                        return sv.GetString() ?? "";
                    return "";
                }

                if (_initialLoaded && !_seenIds.Contains(id))
                {
                    var cname = GetStr("name");
                    newlyAdded.Add((id, string.IsNullOrEmpty(cname) ? "Customer" : cname, GetStr("services"), GetStr("date"), GetStr("time")));
                }
                _seenIds.Add(id);
            }
            _initialLoaded = true;

            if (newlyAdded.Count > 0)
            {
                var b = newlyAdded[0];
                TriggerAlert(b.id, b.name, b.services, b.date, b.time);
            }
        }
        catch { }
    }

    private static string MonthDayPhrase(string dateStr)
    {
        var today = DateTime.Now.ToString("yyyy-MM-dd");
        if (string.IsNullOrEmpty(dateStr) || dateStr == today) return "today";
        var parts = dateStr.Split('-');
        if (parts.Length != 3 || !int.TryParse(parts[1], out int m) || !int.TryParse(parts[2], out int d)) return "";
        if (m < 1 || m > 12 || d < 1 || d > 31) return "";
        string[] months = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" };
        string ord = (d >= 11 && d <= 13) ? $"{d}th" : (d % 10) switch { 1 => $"{d}st", 2 => $"{d}nd", 3 => $"{d}rd", _ => $"{d}th" };
        return $"on {months[m - 1]} {ord}";
    }

    private void TriggerAlert(string code, string name, string services, string date, string time)
    {
        try { SystemSounds.Exclamation.Play(); } catch { }
        try
        {
            var phrase = MonthDayPhrase(date);
            _synth?.SpeakAsyncCancelAll();
            _synth?.SpeakAsync($"New appointment from {name}, {phrase} at {time}.");
        }
        catch { }

        _activePopup?.Close();
        _activePopup = new PopupAlertForm($"✂️ New Booking · {code}", $"{name} ({services}) — {date} at {time}", ShowMainWindow);
        _activePopup.Show();
    }

    private void ShowMainWindow()
    {
        if (!Visible) Show();
        if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal;
        Activate();
    }
}

internal sealed class PopupAlertForm : Form
{
    public PopupAlertForm(string title, string body, Action onView)
    {
        FormBorderStyle = FormBorderStyle.None;
        ShowInTaskbar = false;
        TopMost = true;
        BackColor = Color.FromArgb(9, 22, 40);
        ForeColor = Color.White;
        Width = 390;
        Height = 112;
        Padding = new Padding(14);

        var wa = Screen.PrimaryScreen?.WorkingArea ?? new Rectangle(0, 0, 1280, 720);
        StartPosition = FormStartPosition.Manual;
        Location = new Point(wa.Right - Width - 18, wa.Top + 18);

        var lblTitle = new Label
        {
            Text = title,
            Font = new Font("Segoe UI", 11, FontStyle.Bold),
            ForeColor = Color.FromArgb(255, 211, 105),
            AutoSize = false,
            Dock = DockStyle.Top,
            Height = 26,
        };
        var lblBody = new Label
        {
            Text = body,
            Font = new Font("Segoe UI", 9.5f, FontStyle.Regular),
            ForeColor = Color.White,
            AutoSize = false,
            Dock = DockStyle.Fill,
        };
        var btnView = new Button
        {
            Text = "View",
            BackColor = Color.FromArgb(255, 211, 105),
            ForeColor = Color.FromArgb(9, 22, 40),
            FlatStyle = FlatStyle.Flat,
            Font = new Font("Segoe UI", 9, FontStyle.Bold),
            Width = 74,
            Height = 30,
            Dock = DockStyle.Right,
        };
        btnView.FlatAppearance.BorderSize = 0;
        btnView.Click += (_, _) => { onView(); Close(); };

        var bottom = new Panel { Dock = DockStyle.Bottom, Height = 32 };
        bottom.Controls.Add(btnView);

        Controls.Add(lblBody);
        Controls.Add(bottom);
        Controls.Add(lblTitle);

        var autoClose = new System.Windows.Forms.Timer { Interval = 12000 };
        autoClose.Tick += (_, _) => { autoClose.Stop(); Close(); };
        autoClose.Start();
    }
}
