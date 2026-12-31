#!/usr/bin/env bash
set -euo pipefail
python3 scripts/check_website.py
for file in site.js try.js demo-core.js bar-assistant.js feature-analytics.js web-app-worker.js; do
  node --check "website/$file"
done
node scripts/test_demo.cjs
python3 -m unittest discover -s scripts -p 'test_build_website.py' -v
SITE_URL=https://pourstl.com CF_PAGES_BRANCH=main python3 scripts/build_website.py
python3 -m unittest discover -s .circleci -p 'test_*.py' -v
