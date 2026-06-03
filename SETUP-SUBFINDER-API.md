# Configure Subfinder with Your PDCP API Key

Subfinder needs a PDCP API key to query the Chaos database for `spaceballscorp.com` subdomains. Without this, passive discovery will return zero results for this target.

## Get Your API Key

1. Sign up at [cloud.projectdiscovery.io](https://cloud.projectdiscovery.io)
2. Go to **Settings → API Keys**
3. Copy your API key

## Add the Key to Subfinder

The config file location depends on your OS and install method.

### macOS (Homebrew or `go install`)

```bash
mkdir -p ~/Library/Application\ Support/subfinder

cat > ~/Library/Application\ Support/subfinder/provider-config.yaml << EOF
chaos:
  - YOUR_PDCP_API_KEY
EOF
```

### Linux (`go install`)

```bash
mkdir -p ~/.config/subfinder

cat > ~/.config/subfinder/provider-config.yaml << EOF
chaos:
  - YOUR_PDCP_API_KEY
EOF
```

### Docker

Create the config on your host first (using the Linux path above), then mount it:

```bash
docker run -v ~/.config/subfinder:/root/.config/subfinder \
  projectdiscovery/subfinder -d spaceballscorp.com -all
```

## Verify It Works

```bash
subfinder -d spaceballscorp.com -all
```

You should see 5 subdomains returned:

```
admin.spaceballscorp.com
api.spaceballscorp.com
docs.spaceballscorp.com
portal.spaceballscorp.com
staging.spaceballscorp.com
```

Or just run the setup verifier, which checks the key and live-tests it for you:

```bash
./scripts/verify-setup.sh
```

> **Not seeing results?** Run `subfinder -d spaceballscorp.com -all -v` and look for `Cannot use the chaos source because there was no API key/secret defined for it.` — that means the config file is in the wrong location. Check the path with `subfinder -h 2>&1 | grep provider-config` to see where subfinder is actually looking.
