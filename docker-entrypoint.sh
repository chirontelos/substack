#!/usr/bin/env bash
set -euo pipefail

# No arguments: show the CLI help, matching the default Docker CMD.
if [[ $# -eq 0 ]]; then
  set -- --help
fi

# Flags are shorthand for running the scraper. Explicit commands such as
# `bundle`, `ruby`, `bash` or an absolute path are passed through unchanged.
case "$1" in
  -*)
    set -- bundle exec ruby /app/substack_to_pdf.rb "$@"
    ;;
  bundle|ruby|bash|sh|irb|rake|gem|/*)
    ;;
  *)
    set -- bundle exec ruby /app/substack_to_pdf.rb "$@"
    ;;
esac

# The scraper launches Chromium with headless disabled, so it needs a display.
exec xvfb-run -a -s "-screen 0 1920x1080x24" "$@"
