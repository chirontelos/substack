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

# When started as root, make the bind-mounted output directory usable and drop
# privileges before running the scraper.
if [[ "$(id -u)" -eq 0 ]]; then
  mkdir -p /app/output

  target_uid="${PUID:-}"
  target_gid="${PGID:-}"

  # Without explicit PUID/PGID, follow the owner of the mounted output folder
  # unless it is root-owned. This keeps generated files owned by the host user.
  owner_uid="$(stat -c '%u' /app/output)"
  owner_gid="$(stat -c '%g' /app/output)"
  if [[ -z "$target_uid" && "$owner_uid" != "0" ]]; then
    target_uid="$owner_uid"
  fi
  if [[ -z "$target_gid" && "$owner_gid" != "0" ]]; then
    target_gid="$owner_gid"
  fi

  target_uid="${target_uid:-${APP_UID:-1000}}"
  target_gid="${target_gid:-${APP_GID:-$target_uid}}"

  # A root-owned output folder (for example one auto-created by Docker) or an
  # explicit PUID/PGID mismatch is fixed here while privileges are available.
  if [[ "$(stat -c '%u:%g' /app/output)" != "$target_uid:$target_gid" ]]; then
    chown -R "$target_uid:$target_gid" /app/output
  fi

  export HOME="${SUBSTACK_HOME:-/tmp/substack-home}"
  mkdir -p "$HOME"
  chown "$target_uid:$target_gid" "$HOME"
  chmod 0700 "$HOME"

  exec setpriv \
    --reuid="$target_uid" \
    --regid="$target_gid" \
    --clear-groups \
    -- \
    xvfb-run -a -s "-screen 0 1920x1080x24" "$@"
fi

# The scraper launches Chromium with headless disabled, so it needs a display.
exec xvfb-run -a -s "-screen 0 1920x1080x24" "$@"
