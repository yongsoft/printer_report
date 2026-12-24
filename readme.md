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

## Report

The generated report (`reports/printer_report.html`) is a single self-contained file that opens in any modern browser. An example is checked in at [`reports/printer_report.html`](reports/printer_report.html).

- **Hero header** – printer model, SNMP address, reporting period and generation time.
- **KPI cards** – total pages printed, average pages per day, busiest day and active days, each with a mini sparkline (or a progress meter for active days).
- **Last 30 days** – daily bars, switchable to a cumulative page-count line.
- **Monthly summary** – pages per month for the last 12 months, with the peak month highlighted.
- **Historical data** – full history chart + table with:
  - year / month filters and a daily / monthly view switch;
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

### Storage

Data lives in `printer_data.db` (SQLite, WAL mode). On first run, rows from the legacy `printer_page_counts.csv` are migrated automatically if the database is empty. The database file, logs and the legacy CSV are git-ignored.

## Directory Structure

```
print_report/
├── config.yaml                 # Configuration
├── printer.py                  # SNMP data collection
├── db.py                       # SQLite storage layer
├── generate_html_report.py     # Report generation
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
