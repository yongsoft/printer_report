# Printer Usage Report

A Python-based utility for monitoring printer page counts via SNMP, tracking usage over time, and generating a self-contained HTML report.

Tested with the **HP Smart Tank 51x Series**.

![Report – light theme](docs/screenshots/report-light.png)

<details>
<summary>Dark theme</summary>

![Report – dark theme](docs/screenshots/report-dark.png)

</details>

## Features

- Automated page-count collection via SNMP
- Daily usage tracking in SQLite (WAL mode), with automatic CSV migration
- Automatic filling of missing dates in the data
- HTML report with KPI dashboard, charts, filterable history table and a time-window slider
- Light / dark theme (follows the system preference, toggle persisted in `localStorage`)
- Fully offline report: Chart.js is inlined at generation time, no CDN required
- Configurable logging and reporting via YAML
- Native macOS WidgetKit desktop widget (medium) showing lifetime pages, today's pages and this month's pages; built with Command Line Tools only (no full Xcode required)

## Report

The generated report (`reports/printer_report.html`) is a single self-contained file that opens in any modern browser. An example is checked in at [`reports/printer_report.html`](reports/printer_report.html).

- **Hero header** – printer model, SNMP address, reporting period and generation time.
- **KPI cards** – total pages printed, average pages per day, busiest day and active days, each with a mini sparkline (or a progress meter for active days).
- **Historical data** – the main chart + table (daily or monthly view), with:
  - year / month filters and a daily / monthly view switch (monthly view also reports the peak month);
  - sortable columns, pagination, colour-coded daily counts;
  - a **time-window slider**: drag the handles to resize the visible window, drag the selection to pan, click the track to jump, or use the presets (`30D / 90D / 1Y / All` in daily view, `6M / 12M / All` in monthly view). The chart and the table always show only the selected window (default: last 90 days / 12 months).

## Requirements

- Python 3.8+
- PySNMP, PyYAML

## Installation

```bash
git clone https://github.com/yongsoft/printer_report.git
cd print_report
python -m venv venv && source venv/bin/activate
pip install pysnmp pyyaml
```

## Configuration

Edit `config.yaml`:

```yaml
printer:
  ip_address: "192.168.1.100"  # Replace with your printer's IP
  port: 161
  community_string: "public"
  timeout: 2

logging:
  enabled: true
  directory: "logs"
  level: "INFO"
  max_days: 30

csv_file_name: "printer_page_counts.csv"  # legacy CSV, used as migration source only

report:
  output_dir: "reports"
  format: "html"
  template: "templates/report_template.html"
  output_file: "printer_report.html"
```

## Usage

### Collect printer data

```bash
python printer.py
```

Connects to the printer over SNMP, reads the page counter, stores the reading in `printer_data.db` and fills in any missing dates.

### Generate the report

```bash
python generate_html_report.py
```

Writes the report to the configured output path (default `reports/printer_report.html`). `templates/vendor/chart.umd.min.js` is inlined into the HTML; if that file is missing the generator falls back to the Chart.js CDN.

### macOS desktop widget (optional)

<img src="docs/screenshots/widget-dark.png" alt="Printer Report desktop widget" width="516">

The native WidgetKit widget shows three numbers: lifetime pages, today's pages and this month's pages.

It reads live data from a small local API server (`api_server.py`, default `http://127.0.0.1:8203`) and serves the generated HTML report at `/`. While running, the API server also polls the printer over SNMP every 60 seconds and updates today's page count:

```bash
venv/bin/python api_server.py
```

`PRINTER_REPORT_PORT` and `PRINTER_POLL_INTERVAL` environment variables override the port and SNMP poll interval.

Then build and install the widget with the Command Line Tools:

```bash
cd native
./build_clt.sh
cp -R build/PrinterReport.app /Applications/
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/PrinterReport.app
pluginkit -a /Applications/PrinterReport.app/Contents/PlugIns/PrinterReportWidgetExtension.appex
open -a /Applications/PrinterReport.app
```

Right-click the desktop, choose **Edit Widgets**, search for **Printer Report**, and add the medium widget. The API server re-reads the printer over SNMP every minute and, when the values shown by the widget change (page count, today, this month, or the date rolls over), runs the bundled `PrinterReport.app/Contents/MacOS/WidgetReloader` to call `WidgetCenter.reloadTimelines` for an immediate refresh. The widget's own timeline schedule is only a 30-minute fallback, keeping it inside WidgetKit's refresh budget. `PRINTER_WIDGET_RELOADER` overrides the reloader path. `native/build.sh` is an alternative build path when full Xcode is installed.

### Storage

Data lives in `printer_data.db` (SQLite, WAL mode). On first run, rows from the legacy `printer_page_counts.csv` are migrated automatically if the database is empty. The database file, logs and the legacy CSV are git-ignored.

## Directory Structure

```
print_report/
├── config.yaml                 # Configuration
├── printer.py                  # SNMP data collection
├── db.py                       # SQLite storage layer
├── api_server.py               # Local API for the widget (serves report + polls SNMP)
├── generate_html_report.py     # Report generation
├── native/                     # macOS WidgetKit widget & WidgetReloader helper
├── templates/
│   ├── report_template.html    # Report template (HTML/CSS/JS)
│   └── vendor/
│       └── chart.umd.min.js    # Chart.js 4.4.1, inlined into the report
├── reports/                    # Generated reports
├── docs/screenshots/           # README screenshots
├── logs/                       # Log files
└── printer_data.db             # SQLite database (generated at runtime)
```

## Scheduling

For automated collection, add a cron job (macOS / Linux) or a scheduled task (Windows). Example:

```cron
59 23 * * * cd /path/to/print_report && venv/bin/python printer.py
```

Then regenerate the report once a day after collection:

```cron
5 0 * * * cd /path/to/print_report && venv/bin/python generate_html_report.py
```

## License

MIT License.
