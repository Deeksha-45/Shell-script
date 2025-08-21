#!/usr/bin/env bash
#
# backup_script.sh — Automated weekday backup with email notifications
# Requirements met:
#  - Runs via cron @ 6 PM on weekdays (see crontab.example)
#  - Skips weekends (extra guard even though cron already filters days)
#  - Backs up /opt/app/data -> /backup/appdata/
#  - Creates compressed tar with timestamp: appdata_backup_YYYY-MM-DD.tar.gz
#  - Sends email (Success/Failure) using `mail` or `sendmail`
#  - Errors logged to /var/log/backup_errors.log
#  - Secure permissions via umask + chmod
#
# Tips:
#  - Override defaults at runtime:
#      SRC_DIR=/path/from DEST_DIR=/path/to EMAIL_TO=team@example.com ./backup_script.sh
#  - Test mode (forces run even on weekends): RUN_ON_WEEKENDS=1 ./backup_script.sh

set -Eeuo pipefail

# ---------- Config (can be overridden via env) ----------
SRC_DIR="${SRC_DIR:-/opt/app/data}"
DEST_DIR="${DEST_DIR:-/backup/appdata}"
EMAIL_TO="${EMAIL_TO:-muralisocial123@gmail.com}"
ERR_LOG="${ERR_LOG:-/var/log/backup_errors.log}"

# Lock file to prevent concurrent runs
LOCK_FILE="${LOCK_FILE:-/var/lock/backup_appdata.lock}"

# ---------- Runtime constants ----------
DATE="$(date +%F)"            # YYYY-MM-DD
TS_ISO="$(date -Iseconds)"    # ISO timestamp for logs
DOW="$(date +%u)"             # 1=Mon ... 7=Sun
BACKUP_NAME="appdata_backup_${DATE}.tar.gz"
TMP_NAME=".${BACKUP_NAME}.tmp.$$"
TMP_PATH=""

# ---------- Helpers ----------
log_error() {
  local msg="$1"
  # Try to write to /var/log first; fallback to /tmp if permission denied
  if ! { mkdir -p "$(dirname "$ERR_LOG")" 2>/dev/null && printf "[%s] %s\n" "$TS_ISO" "$msg" >> "$ERR_LOG"; }; then
    printf "[%s] %s\n" "$TS_ISO" "WARN: Could not write to $ERR_LOG — writing to /tmp/backup_errors.log" >&2
    printf "[%s] %s\n" "$TS_ISO" "$msg" >> /tmp/backup_errors.log
  fi
}

send_email() {
  local subject="$1"
  local body="$2"
  if command -v mail >/dev/null 2>&1; then
    printf "%s\n" "$body" | mail -s "$subject" "$EMAIL_TO"
  elif command -v sendmail >/dev/null 2>&1; then
    { printf "To: %s\n" "$EMAIL_TO"
      printf "Subject: %s\n" "$subject"
      printf "Content-Type: text/plain; charset=UTF-8\n\n"
      printf "%s\n" "$body"
    } | sendmail -t
  else
    log_error "Email tools not found (mail/sendmail). Notification not sent."
    return 127
  fi
}

cleanup_tmp() {
  [[ -n "$TMP_PATH" && -f "$TMP_PATH" ]] && rm -f "$TMP_PATH" || true
}
trap cleanup_tmp EXIT

handle_error() {
  local line=$1
  local msg=$2
  local note="Backup FAILED. Line: ${line}. ${msg}"
  log_error "$note"
  # Attempt email (non-fatal if mail is missing)
  local body="Backup Status: FAILURE
Date: ${DATE}
Source: ${SRC_DIR}
Destination: ${DEST_DIR}
Error: ${note}
See: ${ERR_LOG}"
  send_email "Backup Status for ${DATE}" "$body" || true
  exit 1
}
trap 'handle_error $LINENO "An unexpected error occurred."' ERR

# ---------- Weekend guard ----------
if [[ "${RUN_ON_WEEKENDS:-0}" -ne 1 ]]; then
  if [[ "$DOW" -eq 6 || "$DOW" -eq 7 ]]; then
    # Weekend — silently exit (no email required)
    exit 0
  fi
fi

# ---------- Pre-flight checks ----------
if [[ ! -d "$SRC_DIR" ]]; then
  handle_error $LINENO "Source directory does not exist: $SRC_DIR"
fi

# Ensure destination exists with secure perms
umask 077
mkdir -p "$DEST_DIR"
chmod 700 "$DEST_DIR"

# Create lock to prevent overlap
exec {lock_fd}>"$LOCK_FILE"
if ! flock -n "$lock_fd"; then
  handle_error $LINENO "Another backup process is running (lock: $LOCK_FILE)"
fi

# ---------- Perform backup ----------
TMP_PATH="${DEST_DIR}/${TMP_NAME}"
# Create compressed tar of SRC_DIR contents
# -C changes to SRC_DIR and archives '.' so paths are relative, not absolute
tar -C "$SRC_DIR" -czf "$TMP_PATH" .

FINAL_PATH="${DEST_DIR}/${BACKUP_NAME}"
mv -f "$TMP_PATH" "$FINAL_PATH"
# Secure the backup file
chmod 600 "$FINAL_PATH"

# Optional: checksum and size
SIZE=$(stat -c %s "$FINAL_PATH" 2>/dev/null || wc -c < "$FINAL_PATH")
if command -v sha256sum >/dev/null 2>&1; then
  CHECKSUM=$(sha256sum "$FINAL_PATH" | awk '{print $1}')
else
  CHECKSUM="sha256sum not available"
fi

# ---------- Email notification (success) ----------
BODY=$(cat <<EOF
Backup Status: SUCCESS
Date: ${DATE}
Source: ${SRC_DIR}
Destination: ${DEST_DIR}
Backup File: ${BACKUP_NAME}
Size (bytes): ${SIZE}
SHA256: ${CHECKSUM}
EOF
)
send_email "Backup Status for ${DATE}" "$BODY" || log_error "Could not send success email."

exit 0
