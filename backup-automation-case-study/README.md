# Shell Scripting Case Study – Automated Backup with Scheduling and Notifications

This repository contains a production-ready Bash script and setup guide to back up application data **every weekday at 6:00 PM**, skip weekends, and send an email notification with the backup status.

## ✅ What this includes
- `backup_script.sh`: Main script (secure, idempotent, concurrent-safe with a lock).
- `crontab.example`: Cron entry to run the script at **18:00 Monday–Friday**.
- `screenshots/`: Put your evidence here (script logs, email screenshot).

---

## 1) Prerequisites
Run as `root` or a user with `sudo` privileges.

**Create directories and permissions**
```bash
sudo mkdir -p /opt/app/data
sudo mkdir -p /backup/appdata
sudo chown -R root:root /backup/appdata
sudo chmod 700 /backup/appdata
```

**Install email tools (choose one path)**

**Ubuntu/Debian:**
```bash
sudo apt-get update
sudo apt-get install -y mailutils
# Configure Postfix for Internet Site when prompted (or use msmtp/ssmtp if preferred).
```

**RHEL/CentOS/Rocky:**
```bash
sudo dnf install -y mailx postfix
sudo systemctl enable --now postfix
```

Verify that external email delivery works by sending a test mail to your Gmail:
```bash
echo "test body" | mail -s "test subject" muralisocial123@gmail.com
```

---

## 2) Install the script
Copy the script to a secure location and make it executable:
```bash
sudo cp backup_script.sh /usr/local/bin/backup_script.sh
sudo chmod 750 /usr/local/bin/backup_script.sh
sudo chown root:root /usr/local/bin/backup_script.sh
```

The script uses these defaults (override at run-time if needed):
- `SRC_DIR=/opt/app/data`
- `DEST_DIR=/backup/appdata`
- `EMAIL_TO=muralisocial123@gmail.com`
- `ERR_LOG=/var/log/backup_errors.log`

Examples of overriding:
```bash
SRC_DIR=/my/data DEST_DIR=/my/backup EMAIL_TO=devops@example.com /usr/local/bin/backup_script.sh
```

---

## 3) Schedule with cron (weekdays at 18:00)
Edit the root crontab:
```bash
sudo crontab -e
```
Add this line (also in `crontab.example`):
```
0 18 * * 1-5 /usr/local/bin/backup_script.sh >> /var/log/backup.log 2>&1
```
- `1-5` ensures Monday–Friday.
- The script also **double-checks** weekends and silently exits.

Check cron is running:
```bash
sudo systemctl status cron    # Ubuntu/Debian
sudo systemctl status crond   # RHEL/CentOS/Rocky
```

---

## 4) Test a manual run (now)
Put a test file:
```bash
echo "hello $(date)" | sudo tee /opt/app/data/hello.txt
```
Force-run (even on weekends):
```bash
sudo RUN_ON_WEEKENDS=1 /usr/local/bin/backup_script.sh
```
Check results:
```bash
ls -l /backup/appdata/
sudo tail -n 50 /var/log/backup.log || true
sudo tail -n 50 /var/log/backup_errors.log || true
```

You should see a file named: `appdata_backup_YYYY-MM-DD.tar.gz` with **600** perms inside `/backup/appdata/`.

---

## 5) Email notification
The script sends an email with subject:
```
Backup Status for <YYYY-MM-DD>
```
The body includes **status (SUCCESS/FAILURE)** and the **backup filename**, size, and checksum.

If email fails due to missing tools, the script logs a warning to `/var/log/backup_errors.log` and continues.

---

## 6) Error handling
- Any error triggers a failure email (if email tools are available) and writes to `/var/log/backup_errors.log`.
- A lock file at `/var/lock/backup_appdata.lock` prevents overlapping runs.
- Files are created with secure permissions (`umask 077`, backup file chmod `600`, directory `700`).

---

## 7) What to submit (GitHub)
1. **This repo** (script + README + screenshots/).
2. **Screenshots**:
   - Cron entry in `crontab -l`.
   - `/var/log/backup.log` lines showing a weekday run.
   - Gmail inbox showing received email.
   - The backup file present in `/backup/appdata/`.

**Quick Git instructions**
```bash
git init
git add .
git commit -m "Automated weekday backup with cron + email notifications"
git branch -M main
git remote add origin https://github.com/<your-username>/backup-automation-case-study.git
git push -u origin main
```

---

## 8) Troubleshooting
- **No email?** Ensure a working MTA (Postfix) and that your server can reach the internet on SMTP/relay. Check `/var/log/backup_errors.log`.
- **Permission denied writing logs or backup dir?** Run via `root` (cron under root user) or adjust dirs and `ERR_LOG` to a writable location.
- **SELinux (RHEL)** may block mail sending or writing to custom dirs. Temporarily test with `setenforce 0` (not for production) or create proper policies/contexts.
- **Time zone**: Cron uses system time. Confirm with `timedatectl` and adjust if needed.

---

## 9) Evaluation Checklist Mapping
- **Script correctness (3 pts):** Weekend skip, timestamped tar.gz, correct dirs.
- **Automation (2 pts):** `crontab.example`, instructions to install via `crontab -e`.
- **Email accuracy (2 pts):** Subject `Backup Status for <date>`, body shows Success/Failure + filename.
- **Error/logging (1 pt):** Writes to `/var/log/backup_errors.log`, trap on failures.
- **Readability (1 pt):** Commented, structured, secure defaults.
- **GitHub submission (1 pt):** Repo layout + commands provided.

---

## 10) Reference commands used
- `date +%F`, `tar -czf`, `mail -s`, `sendmail`, `flock`, `umask`, `stat`, `sha256sum`.
