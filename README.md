# OpenClaw Rollback System

## Overview

This system provides **bulletproof update safety** for OpenClaw. Before any update, create a snapshot. If something breaks, restore in minutes.

## Current OpenClaw Installation

| Component | Location |
|-----------|----------|
| **Binary** | `/home/boss/.npm-global/bin/openclaw` |
| **Package** | `~/.npm-global/lib/node_modules/openclaw/` |
| **Version** | 2026.2.17 (LOCKED) |
| **Config** | `~/.openclaw/` |
| **User Config** | `~/.config/openclaw/` (if exists) |
| **Skills** | `~/.npm-global/lib/node_modules/openclaw/skills/` |
| **Workspace** | `~/openclaw/` |

## Pre-Update Backup Procedure

### STEP 1: Verify Current State

```bash
# Check current version
openclaw --version
# Expected: 2026.2.17

# Check if running
openclaw status
# Should show: running
```

### STEP 2: Create Backup Directory

```bash
# Create timestamped backup directory
BACKUP_DIR="/opt/openclaw-backups/openclaw-$(date +%Y%m%d-%H%M%S)"
sudo mkdir -p "$BACKUP_DIR"
echo "Backup directory: $BACKUP_DIR"
```

### STEP 3: Backup Critical Components

```bash
# 1. OpenClaw binary
cp ~/.npm-global/bin/openclaw "$BACKUP_DIR/"

# 2. OpenClaw package (entire node_modules)
rsync -a ~/.npm-global/lib/node_modules/openclaw/ "$BACKUP_DIR/openclaw-package/"

# 3. Configuration files
if [ -d ~/.openclaw/ ]; then
    rsync -a ~/.openclaw/ "$BACKUP_DIR/config/"
fi

if [ -d ~/.config/openclaw/ ]; then
    rsync -a ~/.config/openclaw/ "$BACKUP_DIR/config-user/"
fi

# 4. Create restore metadata
cat > "$BACKUP_DIR/BACKUP-INFO.txt" << EOF
Backup Date: $(date)
OpenClaw Version: $(openclaw --version 2>/dev/null || echo 'version command failed')
Backed up by: rollback-system
Status: READY
EOF

# 5. Set permissions
sudo chown -R root:root "$BACKUP_DIR"
sudo chmod -R 755 "$BACKUP_DIR"

echo "Backup complete: $BACKUP_DIR"
```

### STEP 4: Verify Backup Integrity

```bash
# Check backup exists and has files
ls -la "$BACKUP_DIR/"

# Verify critical files
test -f "$BACKUP_DIR/openclaw" && echo "✅ Binary backed up"
test -d "$BACKUP_DIR/openclaw-package/" && echo "✅ Package backed up"
```

## Update Procedure

### STEP 5: Attempt Update

```bash
# Update OpenClaw (or however you do it)
sudo npm install -g openclaw@latest

# OR: package manager
# sudo apt update && sudo apt upgrade openclaw

# Verify new version
openclaw --version
```

## Rollback Procedure (If Update Fails)

### STEP 6: Stop OpenClaw

```bash
# Stop if running
openclaw stop 2>/dev/null || echo "OpenClaw not running"

# Kill any remaining processes
pkill -f openclaw 2>/dev/null || true
```

### STEP 7: Select Backup to Restore

```bash
# List available backups
ls -t /opt/openclaw-backups/ | head -10

# Get latest backup
LATEST=$(ls -t /opt/openclaw-backups/ | head -1)
BACKUP_PATH="/opt/openclaw-backups/$LATEST"
echo "Restoring from: $BACKUP_PATH"
```

### STEP 8: Restore from Backup

```bash
# 1. Restore binary
cp "$BACKUP_PATH/openclaw" ~/.npm-global/bin/openclaw
chmod +x ~/.npm-global/bin/openclaw

# 2. Restore package directory
rm -rf ~/.npm-global/lib/node_modules/openclaw/
rsync -a "$BACKUP_PATH/openclaw-package/" ~/.npm-global/lib/node_modules/openclaw/

# 3. Restore config (if exists in backup)
if [ -d "$BACKUP_PATH/config/" ]; then
    rm -rf ~/.openclaw/
    rsync -a "$BACKUP_PATH/config/" ~/.openclaw/
fi

if [ -d "$BACKUP_PATH/config-user/" ]; then
    rm -rf ~/.config/openclaw/
    rsync -a "$BACKUP_PATH/config-user/" ~/.config/openclaw/
fi

# 4. Verify version
openclaw --version
```

### STEP 9: Restart OpenClaw

```bash
# Restart OpenClaw
openclaw start

# Or if using gateway:
gateway restart

# Verify it's running
openclaw status
```

## Post-Rollback Verification

```bash
# 1. Check version matches backup
cat "$BACKUP_PATH/BACKUP-INFO.txt"
openclaw --version

# 2. Check critical skills are intact
ls ~/.npm-global/lib/node_modules/openclaw/skills/ | wc -l
# Should show ~35+ skills

# 3. Check config loaded
ls ~/.openclaw/ 2>/dev/null

# 4. Test basic functionality
echo "Rollback successful - OpenClaw restored to $(openclaw --version)"
```

## Maintenance

### Clean Old Backups (Monthly)

```bash
# Keep only last 10 backups
ls -t /opt/openclaw-backups/ | tail -n +11 | xargs -r rm -rf
```

### Monitor Backup Disk Usage

```bash
# Check backup size
du -sh /opt/openclaw-backups/

# Check available space
df -h /opt/
```

## Directory Structure

```
/opt/openclaw-backups/
├── openclaw-20260222-182000/    ← Example backup
│   ├── BACKUP-INFO.txt          ← Metadata
│   ├── openclaw                 ← Binary
│   ├── openclaw-package/        ← Full package
│   │   ├── package.json
│   │   ├── dist/
│   │   ├── skills/
│   │   └── ...
│   ├── config/                  ← ~/.openclaw/
│   └── config-user/             ← ~/.config/openclaw/
├── openclaw-20260222-190000/    ← Another backup
└── ...
```

## Emergency Recovery

If entire `/opt/` directory is lost:

```bash
# Recreate backup directory
sudo mkdir -p /opt/openclaw-backups
sudo chown boss:boss /opt/openclaw-backups

# Then run normal pre-update backup
```

## Notes

- **Backup before EVERY update** - Even minor ones
- **Test restore monthly** - Verify backups work
- **Keep 10+ backups** - More if disk space allows
- **Workspace in git** - `~/openclaw/` already version controlled, but backup anyway
- **Skills reinstallable** - If skills fail, reinstall via secure-skills (already documented)

## Integration with Resurrection Kit

This rollback system becomes **PART of** the complete Resurrection Kit:

```
Full Disaster Recovery (Resurrection Kit)
├── System install (Kali Linux)
├── OpenClaw installation
├── OpenClaw configuration
├── SKILLS reinstall (35+)
├── This Rollback System ← INCLUDED
│   ├── Backup scripts
│   ├── Restore procedures
│   └── Verification tools
└── Complete testing
```

## Workflow Summary

```
Pre-Update:
1. Run pre-update-backup.sh
2. Verify backup integrity
3. Update OpenClaw
4. Test functionality

If Broken:
5. Run rollback-openclaw.sh
6. Verify rollback
7. Report issue

If Working:
8. Continue using updated version
9. Schedule test of rollback system
```

---

*Last updated: 2026-02-22*
*Version: 2026.2.17*
*Skills count: 35+*
