# ProjectDiscovery Pipeline Cheatsheet
### HTH 2026 — From Recon to Remediation
---
## The Pipeline
```
Discover        Resolve        Scan          Probe         Crawl          Detect
┌──────────┐   ┌──────────┐   ┌──────────┐   ┌──────────┐   ┌──────────┐   ┌──────────┐
│ Subfinder │──▶│   dnsx   │──▶│  Naabu   │──▶│  httpx   │──▶│  Katana  │──▶│  Nuclei  │
│           │   │          │   │          │   │          │   │          │   │          │
│subdomains │   │   DNS    │   │  ports   │   │  HTTP    │   │  crawl   │   │  vulns   │
└──────────┘   └──────────┘   └──────────┘   └──────────┘   └──────────┘   └──────────┘
```
---
## Before You Start
Subfinder needs your PDCP API key to query the Chaos database. Without it, passive discovery returns zero results for this target.
**macOS (Homebrew / go install):**
```bash
mkdir -p ~/Library/Application\ Support/subfinder
cat > ~/Library/Application\ Support/subfinder/provider-config.yaml << EOF
chaos:
  - YOUR_PDCP_API_KEY
EOF
```
**Linux (go install):**
```bash
mkdir -p ~/.config/subfinder
cat > ~/.config/subfinder/provider-config.yaml << EOF
chaos:
  - YOUR_PDCP_API_KEY
EOF
```
**Docker users:** create the Linux config above, then mount it:
```bash
docker run -v ~/.config/subfinder:/root/.config/subfinder \
  projectdiscovery/subfinder -d spaceballscorp.com -all
```
**Verify it works:**
```bash
subfinder -d spaceballscorp.com -all
```
You should see 5 subdomains. If you see 0, check your config path with:
```bash
subfinder -h 2>&1 | grep provider-config
```
Get your API key at [cloud.projectdiscovery.io](https://cloud.projectdiscovery.io) under Settings → API Keys.
---
## Core Commands
### Subdomain Discovery
**Passive recon (Chaos + 50 other sources):**
```bash
subfinder -d spaceballscorp.com -all
```
**Active brute force with a wordlist (use when passive sources are thin):**
```bash
dnsx -d spaceballscorp.com -w subs-wordlist.txt -resp
```
> **Note:** This target has wildcard DNS (`*.spaceballscorp.com` → `3.23.46.1`). Active brute force will return thousands of false positives. Use passive discovery via subfinder + Chaos for this target.
### DNS Resolution
```bash
subfinder -d spaceballscorp.com -silent | dnsx -a -resp
```
### Port Scanning
```bash
# Fast SYN scan (requires sudo on macOS)
sudo naabu -host portal.spaceballscorp.com
# Top 100 ports
sudo naabu -host portal.spaceballscorp.com -top-ports 100
# Specific ports
naabu -host portal.spaceballscorp.com -p 80,443,8080,8443
```
### HTTP Probing
```bash
# Probe with metadata
subfinder -d spaceballscorp.com -silent |
  httpx -title -status-code -tech-detect
# Just the live URLs
subfinder -d spaceballscorp.com -silent | httpx -silent
```
### Crawling
```bash
# Crawl a target, depth 3
echo https://portal.spaceballscorp.com | katana -d 3
# Crawl with JS parsing
echo https://portal.spaceballscorp.com | katana -jc
```
### Vulnerability Scanning
```bash
# Full pipeline: discover → probe → scan
subfinder -d spaceballscorp.com -silent | httpx -silent | nuclei
# Scan a single URL
nuclei -u https://staging.spaceballscorp.com
# Scan with specific template tags
nuclei -u https://staging.spaceballscorp.com -tags exposure,config
# Scan with severity filter
nuclei -u https://staging.spaceballscorp.com -severity low,medium,high,critical
# Scan with your custom template
nuclei -u https://staging.spaceballscorp.com -t ./my-template.yaml -debug
```
> **Template exercise:** `staging.spaceballscorp.com` is your target. Open `templates/starter.yaml` and build a template to detect the debug endpoint.
---
## Composing Pipelines
Mix and match. End lines with `|` to continue to the next line (more reliable than `\` in zsh):
```bash
# The one-liner
subfinder -d spaceballscorp.com -silent | httpx -silent | nuclei -silent
```
```bash
# The full pipeline
subfinder -d spaceballscorp.com -silent |
  dnsx -silent |
  httpx -silent |
  katana -silent -d 2 |
  nuclei -silent
```
```bash
# Full pipeline with naabu (needs sudo for SYN scan)
subfinder -d spaceballscorp.com -silent |
  dnsx -silent |
  sudo naabu -silent |
  httpx -silent |
  katana -silent -d 2 |
  nuclei -silent
```
```bash
# Crawl then scan (find hidden endpoints)
echo https://portal.spaceballscorp.com | katana -d 3 | nuclei
# Port scan then probe
echo portal.spaceballscorp.com | sudo naabu -silent | httpx -silent | nuclei
# Save results at each step with tee
subfinder -d spaceballscorp.com -silent | tee subs.txt |
  httpx -silent | tee live.txt |
  nuclei -silent | tee findings.txt
```
```bash
# Send results to PDCP dashboard
subfinder -d spaceballscorp.com -silent |
  httpx -silent -dashboard -team-id YOUR_TEAM_ID -asset-name spaceballscorp.com
```
> **Tip:** When debugging, drop `-silent` from every tool so you can see what each stage is producing. Add it back once the pipeline is working.
---
## Nuclei Template Syntax
```yaml
id: template-id-here              # Unique identifier
info:
  name: Human-Readable Name       # What this detects
  author: your-handle              # You
  severity: high                   # info, low, medium, high, critical
  description: What this finds     # Brief explanation
  tags: config,exposure            # For filtering
http:
  - method: GET                    # HTTP method
    path:
      - "{{BaseURL}}/target/path"  # URL to hit (BaseURL = target)
    matchers-condition: and        # and = ALL must match, or = ANY
    matchers:
      - type: status               # Match HTTP status code
        status:
          - 200
      - type: word                 # Match text in response
        words:
          - "secret_key"
          - "password"
        condition: or              # Either word triggers
      - type: regex                # Match pattern
        regex:
          - "AKIA[A-Z0-9]{16}"    # AWS access key pattern
    extractors:                    # Pull data out of response
      - type: regex
        regex:
          - '"secret_key":\s*"([^"]+)"'
```
### Matcher Types
| Type | Use For | Example |
|---|---|---|
| `status` | HTTP status codes | `status: [200, 301]` |
| `word` | Exact text match | `words: ["admin", "root"]` |
| `regex` | Pattern match | `regex: ["token=[a-f0-9]{32}"]` |
| `size` | Response size | `size: [0]` (empty response) |
| `binary` | Binary content | Hex patterns |
| `dsl` | Complex logic | `dsl: ["status_code == 200 && contains(body, 'admin')"]` |
### Variables
| Variable | Value |
|---|---|
| `{{BaseURL}}` | Full target URL (https://target.com) |
| `{{RootURL}}` | Target root URL |
| `{{Hostname}}` | Just the hostname |
| `{{Host}}` | Hostname:port |
| `{{Path}}` | URL path |
| `{{Port}}` | Port number |
| `{{Scheme}}` | http or https |
---
## Useful Flags
### Subfinder
| Flag | Purpose |
|---|---|
| `-d` | Target domain |
| `-silent` | Clean output (just results) |
| `-o` | Output file |
| `-all` | Use all sources (including Chaos) |
| `-v` | Verbose (debug source issues) |
### httpx
| Flag | Purpose |
|---|---|
| `-silent` | Clean output |
| `-status-code` | Show HTTP status |
| `-title` | Show page title |
| `-tech-detect` | Fingerprint tech stack |
| `-content-length` | Show response size |
| `-follow-redirects` | Follow HTTP redirects |
| `-mc 200` | Match only status 200 |
| `-dashboard` | Send results to PDCP |
### Nuclei
| Flag | Purpose |
|---|---|
| `-u` | Single target URL |
| `-l` | List of targets file |
| `-t` | Custom template path |
| `-tags` | Filter by template tags |
| `-severity` | Filter by severity |
| `-silent` | Minimal output |
| `-o` | Output file |
| `-debug` | Show request/response detail |
| `-update-templates` | Pull latest templates |
| `-automatic-scan` | Auto-select templates |
---
## Target: Spaceballs Galactic Defense Corp
| Subdomain | What's There |
|---|---|
| `spaceballscorp.com` | Corporate site |
| `portal.spaceballscorp.com` | Employee portal (your login) |
| `admin.spaceballscorp.com` | Admin panel |
| `api.spaceballscorp.com` | REST API (requires auth) |
| `docs.spaceballscorp.com` | Swagger / API documentation |
| `staging.spaceballscorp.com` | Staging environment (debug mode) |
### Your Account
| User | Pass | Role |
|---|---|---|
| `lone_starr` | `12345` | Employee |
More accounts exist — finding them is part of the exercise.
---
## Neo Token Challenge — What to Find
Find **10 scanner-detectable findings** across the target with the open source pipeline. Show your Nuclei output to Patrick or Avery for free Neo tokens.
| Category | Hint |
|---|---|
| Secrets and credential exposures | Check staging carefully — .env, debug endpoint, git config |
| Exposed endpoints and files | Swagger spec, directory listings |
| CORS misconfiguration | Test with an arbitrary Origin header |
| Missing security headers | Check all subdomains |
| Default credentials | Try the creds you found on the admin panel |
| Outdated components | What jQuery version is on portal? |
| AWS credentials | Dig through the JS source |
---
## Troubleshooting
**subfinder returns 0 results:**
Your Chaos API key isn't configured. Check the "Before You Start" section above.
**Pipeline produces no output:**
Drop `-silent` from every tool and run each stage separately to find where it breaks.
**naabu hangs or errors on macOS:**
It needs `sudo` for SYN scanning. Run `sudo naabu ...` or use `-scan-type connect` to skip SYN.
**zsh breaks multi-line commands:**
End lines with `|` (not `\`). Trailing whitespace after `\` silently breaks in zsh.
---
## Links
| | |
|---|---|
| **This Repo** | github.com/patrick-projectdiscovery/hth2026-workshop |
| **PD Docs** | docs.projectdiscovery.io |
| **Nuclei Templates** | github.com/projectdiscovery/nuclei-templates |
| **PDCP** | cloud.projectdiscovery.io |
| **Neo** | neo.projectdiscovery.io |
| **PD Discord** | discord.gg/projectdiscovery |
