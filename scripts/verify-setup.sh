#!/bin/bash
# verify-setup.sh — Check that all required tools are installed AND that
# subfinder's Chaos API key is configured for the workshop.
# Run: chmod +x scripts/verify-setup.sh && ./scripts/verify-setup.sh
#
# Note: this script intentionally does NOT use `set -e`. A diagnostic tool
# should run every check and report all problems at once, not abort on the
# first failure.

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BOLD='\033[1m'
NC='\033[0m'

echo ""
echo "  ╔══════════════════════════════════════════════╗"
echo "  ║  HTH 2026 Workshop — Setup Verification       ║"
echo "  ║  From Recon to Remediation with PD            ║"
echo "  ╚══════════════════════════════════════════════╝"
echo ""

PASS=0
FAIL=0
WARN=0

check_tool() {
  local name=$1
  local cmd=$2
  local required=$3

  if command -v "$cmd" &> /dev/null; then
    VERSION=$($cmd -version 2>&1 | head -1)
    echo -e "  ${GREEN}[✓]${NC} ${BOLD}$name${NC} — $VERSION"
    PASS=$((PASS + 1))
  elif [ "$required" = "required" ]; then
    echo -e "  ${RED}[✗]${NC} ${BOLD}$name${NC} — NOT FOUND"
    FAIL=$((FAIL + 1))
  else
    echo -e "  ${YELLOW}[~]${NC} ${BOLD}$name${NC} — not found (optional)"
    WARN=$((WARN + 1))
  fi
}

echo -e "${YELLOW}Checking required tools...${NC}"
echo ""
check_tool "subfinder" "subfinder" "required"
check_tool "dnsx" "dnsx" "required"
check_tool "httpx" "httpx" "required"
check_tool "nuclei" "nuclei" "required"

echo ""
echo -e "${YELLOW}Checking recommended tools...${NC}"
echo ""
check_tool "naabu" "naabu" "optional"
check_tool "katana" "katana" "optional"
check_tool "cloudlist" "cloudlist" "optional"

echo ""
echo -e "${YELLOW}Checking general dependencies...${NC}"
echo ""
check_tool "Go" "go" "optional"
check_tool "curl" "curl" "required"
check_tool "Docker" "docker" "optional"
check_tool "git" "git" "optional"

# ── Subfinder Chaos API key ──────────────────────────────────────────────
# spaceballscorp.com subdomains live in the Chaos dataset. Without a key,
# passive discovery returns nothing for this target.
echo ""
echo -e "${YELLOW}Checking subfinder Chaos configuration...${NC}"
echo ""

if [[ "$OSTYPE" == "darwin"* ]]; then
  CONFIG_PATH="$HOME/Library/Application Support/subfinder/provider-config.yaml"
  FIX_MKDIR="mkdir -p ~/Library/Application\\ Support/subfinder"
  FIX_WRITE="printf 'chaos:\\n  - YOUR_PDCP_API_KEY\\n' > ~/Library/Application\\ Support/subfinder/provider-config.yaml"
else
  CONFIG_PATH="$HOME/.config/subfinder/provider-config.yaml"
  FIX_MKDIR="mkdir -p ~/.config/subfinder"
  FIX_WRITE="printf 'chaos:\\n  - YOUR_PDCP_API_KEY\\n' > ~/.config/subfinder/provider-config.yaml"
fi

CHAOS_OK=false
if [ -f "$CONFIG_PATH" ] && grep -q "chaos" "$CONFIG_PATH" 2>/dev/null; then
  echo -e "  ${GREEN}[✓]${NC} ${BOLD}Chaos key${NC} — found in provider-config.yaml"
  PASS=$((PASS + 1))
  CHAOS_OK=true
else
  echo -e "  ${RED}[✗]${NC} ${BOLD}Chaos key${NC} — not configured at:"
  echo -e "        $CONFIG_PATH"
  echo ""
  echo "    Fix:"
  echo "      $FIX_MKDIR"
  echo "      $FIX_WRITE"
  echo ""
  echo "    Get your key at: cloud.projectdiscovery.io → Settings → API Keys"
  echo "    Full guide:      SETUP-SUBFINDER-API.md"
  FAIL=$((FAIL + 1))
fi

# ── Live subfinder test (only if subfinder + key are both present) ───────
if command -v subfinder &> /dev/null && [ "$CHAOS_OK" = true ]; then
  echo ""
  echo -e "${YELLOW}Testing subfinder against spaceballscorp.com...${NC}"
  echo ""
  RESULT=$(subfinder -d spaceballscorp.com -all -silent 2>/dev/null | wc -l | tr -d ' ')
  RESULT=${RESULT:-0}
  if [ "$RESULT" -gt 0 ]; then
    echo -e "  ${GREEN}[✓]${NC} ${BOLD}Subfinder${NC} — found $RESULT subdomains (Chaos is working)"
    PASS=$((PASS + 1))
  else
    echo -e "  ${YELLOW}[~]${NC} ${BOLD}Subfinder${NC} — returned 0 subdomains"
    echo "        Your Chaos key may be invalid or rate-limited."
    echo "        Re-check it at cloud.projectdiscovery.io and confirm the config file."
    WARN=$((WARN + 1))
  fi
fi

# ── Nuclei templates ─────────────────────────────────────────────────────
echo ""
echo -e "${YELLOW}Checking Nuclei templates...${NC}"
echo ""
if command -v nuclei &> /dev/null; then
  TEMPLATE_COUNT=$(nuclei -tl 2>/dev/null | wc -l | tr -d ' ')
  TEMPLATE_COUNT=${TEMPLATE_COUNT:-0}
  if [ "$TEMPLATE_COUNT" -gt 100 ]; then
    echo -e "  ${GREEN}[✓]${NC} ${BOLD}Nuclei templates${NC} — $TEMPLATE_COUNT loaded"
    PASS=$((PASS + 1))
  elif [ "$TEMPLATE_COUNT" -gt 0 ]; then
    echo -e "  ${YELLOW}[~]${NC} ${BOLD}Nuclei templates${NC} — only $TEMPLATE_COUNT loaded (run: nuclei -update-templates)"
    WARN=$((WARN + 1))
  else
    echo -e "  ${RED}[✗]${NC} ${BOLD}Nuclei templates${NC} — none found (run: nuclei -update-templates)"
    FAIL=$((FAIL + 1))
  fi
else
  echo -e "  ${YELLOW}[~]${NC} ${BOLD}Nuclei templates${NC} — skipped (nuclei not installed)"
fi

# ── Target reachability ──────────────────────────────────────────────────
echo ""
echo -e "${YELLOW}Checking target reachability...${NC}"
echo -e "${YELLOW}Note: targets are only live during the workshop — red X's here are expected if you're running this beforehand.${NC}"
echo ""
for sub in "" "portal." "admin." "docs." "api." "staging."; do
  HOST="${sub}spaceballscorp.com"
  CODE=$(curl -s -o /dev/null -w "%{http_code}" --connect-timeout 5 "https://${HOST}" 2>/dev/null)
  CODE=${CODE:-0}
  if [ "$CODE" -gt 0 ] && [ "$CODE" -lt 500 ]; then
    echo -e "  ${GREEN}[✓]${NC} ${BOLD}${HOST}${NC} — HTTP $CODE"
  else
    echo -e "  ${RED}[✗]${NC} ${BOLD}${HOST}${NC} — unreachable (HTTP $CODE)"
  fi
done

# ── Summary ──────────────────────────────────────────────────────────────
echo ""
echo "  ──────────────────────────────────────────────"
echo -e "  ${GREEN}Passed: $PASS${NC}  ${RED}Failed: $FAIL${NC}  ${YELLOW}Warnings: $WARN${NC}"
echo "  ──────────────────────────────────────────────"
echo ""

if [ "$FAIL" -eq 0 ]; then
  echo -e "  ${GREEN}${BOLD}You're ready for the workshop!${NC} 🚀"
else
  echo -e "  ${RED}${BOLD}Some required checks failed — see the fixes above.${NC}"
  echo ""
  echo "  Install all tools at once with PDTM:"
  echo "    go install -v github.com/projectdiscovery/pdtm/cmd/pdtm@latest"
  echo "    pdtm -install-all"
  echo ""
  echo "  Chaos key setup: see SETUP-SUBFINDER-API.md"
fi
echo ""
