#!/bin/bash
# Verify Backup Integrity
# Checks that backup is complete and valid
# Usage: ./verify-backup.sh [BACKUP_NAME]

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

BACKUP_BASE="/opt/openclaw-backups"

main() {
    echo "=========================================="
    echo "Backup Verification"
    echo "=========================================="
    echo ""
    
    local backup_name="${1:-}"
    local BACKUP_DIR
    
    if [ -n "$backup_name" ]; then
        BACKUP_DIR="$BACKUP_BASE/$backup_name"
    else
        BACKUP_DIR=$(ls -td "$BACKUP_BASE"/openclaw-* 2>/dev/null | head -1)
        if [ -z "$BACKUP_DIR" ]; then
            echo -e "${RED}✗ No backups found${NC}"
            exit 1
        fi
    fi
    
    echo "Verifying: $BACKUP_DIR"
    echo ""
    
    local errors=0
    
    # Check 1: Directory exists
    if [ -d "$BACKUP_DIR" ]; then
        echo -e "${GREEN}✓ Backup directory exists${NC}"
    else
        echo -e "${RED}✗ Backup directory missing${NC}"
        exit 1
    fi
    
    # Check 2: Metadata
    if [ -f "$BACKUP_DIR/BACKUP-INFO.txt" ]; then
        echo -e "${GREEN}✓ Metadata file present${NC}"
        echo ""
        head -6 "$BACKUP_DIR/BACKUP-INFO.txt"
    else
        echo -e "${RED}✗ Metadata missing${NC}"
        errors=$((errors+1))
    fi
    echo ""
    
    # Check 3: Binary
    if [ -f "$BACKUP_DIR/openclaw" ] && [ -x "$BACKUP_DIR/openclaw" ]; then
        echo -e "${GREEN}✓ OpenClaw binary present and executable${NC}"
    else
        echo -e "${RED}✗ Binary missing or not executable${NC}"
        errors=$((errors+1))
    fi
    
    # Check 4: Package directory
    if [ -d "$BACKUP_DIR/openclaw-package/" ]; then
        local pkg_size=$(du -sh "$BACKUP_DIR/openclaw-package" | cut -f1)
        echo -e "${GREEN}✓ Package directory present ($pkg_size)${NC}"
    else
        echo -e "${RED}✗ Package directory missing${NC}"
        errors=$((errors+1))
    fi
    
    # Check 5: Skills
    local skill_count=$(find "$BACKUP_DIR/openclaw-package/skills/" -maxdepth 1 -type d 2>/dev/null | wc -l)
    if [ "$skill_count" -gt 0 ]; then
        echo -e "${GREEN}✓ ~$skill_count skills backed up${NC}"
    else
        echo -e "${YELLOW}⚠ No skills found in backup${NC}"
    fi
    
    # Check 6: Config (optional)
    if [ -d "$BACKUP_DIR/config/" ]; then
        local cfg_count=$(ls "$BACKUP_DIR/config/" 2>/dev/null | wc -l)
        echo -e "${GREEN}✓ Main config backed up ($cfg_count files)${NC}"
    else
        echo -e "${YELLOW}⚠ Main config not in backup (optional)${NC}"
    fi
    
    # Check 7: Permissions
    local dir_perms=$(stat -c %a "$BACKUP_DIR" 2>/dev/null || stat -f %Lp "$BACKUP_DIR")
    if [ "$dir_perms" -ge 755 ]; then
        echo -e "${GREEN}✓ Permissions OK${NC}"
    else
        echo -e "${YELLOW}⚠ Permissions may need adjustment${NC}"
    fi
    
    # Final status
    echo ""
    if [ $errors -eq 0 ]; then
        echo -e "${GREEN}========================================${NC}"
        echo -e "${GREEN}✓ BACKUP VERIFIED - READY FOR RESTORE${NC}"
        echo -e "${GREEN}========================================${NC}"
        echo ""
        echo "To restore: sudo ./rollback-openclaw.sh $(basename "$BACKUP_DIR")"
        exit 0
    else
        echo -e "${RED}========================================${NC}"
        echo -e "${RED}✗ VERIFICATION FAILED ($errors issues)${NC}"
        echo -e "${RED}========================================${NC}"
        exit 1
    fi
}

main "$@"
