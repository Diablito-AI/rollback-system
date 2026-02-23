#!/bin/bash
# Pre-Update Backup Script for OpenClaw
# Creates complete backup before any OpenClaw update
# Usage: sudo ./pre-update-backup.sh

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Configuration
BACKUP_BASE="/opt/openclaw-backups"
TIMESTAMP=$(date +%Y%m%d-%H%M%S)
BACKUP_DIR="$BACKUP_BASE/openclaw-$TIMESTAMP"

# Required binaries check
check_required() {
    local req_missing=0
    for cmd in rsync cp mkdir; do
        if ! command -v "$cmd" &> /dev/null; then
            echo -e "${RED}✗ Required command not found: $cmd${NC}"
            req_missing=1
        fi
    done
    
    if [ $req_missing -eq 1 ]; then
        echo -e "${RED}Please install missing dependencies${NC}"
        exit 1
    fi
}

# Create backup directory
setup_backup_dir() {
    echo -e "${YELLOW}Creating backup directory: $BACKUP_DIR${NC}"
    mkdir -p "$BACKUP_DIR"
    
    # Create subdirectories
    mkdir -p "$BACKUP_DIR/openclaw-package"
    mkdir -p "$BACKUP_DIR/config"
    mkdir -p "$BACKUP_DIR/config-user"
    
    echo -e "${GREEN}✓ Backup directory ready${NC}"
}

# Backup OpenClaw binary
backup_binary() {
    echo -e "${YELLOW}Backing up OpenClaw binary...${NC}"
    
    if [ -f "$HOME/.npm-global/bin/openclaw" ]; then
        cp "$HOME/.npm-global/bin/openclaw" "$BACKUP_DIR/"
        chmod +x "$BACKUP_DIR/openclaw"
        echo -e "${GREEN}✓ Binary backed up${NC}"
    else
        echo -e "${RED}✗ OpenClaw binary not found at ~/.npm-global/bin/openclaw${NC}"
        echo "Searching for alternative location..."
        
        # Try to find binary
        BIN_LOC=$(find /home /opt /usr -name "openclaw" -type f 2>/dev/null | head -1)
        if [ -n "$BIN_LOC" ]; then
            cp "$BIN_LOC" "$BACKUP_DIR/"
            echo -e "${GREEN}✓ Binary found and backed up from: $BIN_LOC${NC}"
        else
            echo -e "${RED}✗ Could not locate OpenClaw binary${NC}"
            exit 1
        fi
    fi
}

# Backup OpenClaw package directory
backup_package() {
    echo -e "${YELLOW}Backing up OpenClaw package...${NC}"
    
    local pkg_source="$HOME/.npm-global/lib/node_modules/openclaw/"
    
    if [ -d "$pkg_source" ]; then
        rsync -a --delete \
            --exclude='node_modules/*/.*' \
            "$pkg_source" "$BACKUP_DIR/openclaw-package/"
        echo -e "${GREEN}✓ Package directory backed up${NC}"
        
        # Count skills backed up
        local skill_count=$(find "$BACKUP_DIR/openclaw-package/skills/" -maxdepth 1 -type d 2>/dev/null | wc -l)
        echo "  └─ backed up ~$skill_count skills"
    else
        echo -e "${RED}✗ Package directory not found at $pkg_source${NC}"
        exit 1
    fi
}

# Backup configuration files
backup_config() {
    echo -e "${YELLOW}Backing up configuration...${NC}"
    
    # Main config
    if [ -d "$HOME/.openclaw/" ]; then
        rsync -a "$HOME/.openclaw/" "$BACKUP_DIR/config/"
        echo -e "${GREEN}✓ Main config backed up${NC}"
    else
        echo -e "${YELLOW}⚠ Main config not found at ~/.openclaw/${NC}"
    fi
    
    # User config
    if [ -d "$HOME/.config/openclaw/" ]; then
        rsync -a "$HOME/.config/openclaw/" "$BACKUP_DIR/config-user/"
        echo -e "${GREEN}✓ User config backed up${NC}"
    else
        echo -e "${YELLOW}⚠ User config not found${NC}"
    fi
}

# Create backup metadata
create_metadata() {
    echo -e "${YELLOW}Creating metadata...${NC}"
    
    local version=$("$HOME/.npm-global/bin/openclaw" --version 2>/dev/null || echo "unknown")
    
    cat > "$BACKUP_DIR/BACKUP-INFO.txt" << EOF
OpenClaw Backup Information
===========================

Backup Date: $(date)
Backup Timestamp: $TIMESTAMP
OpenClaw Version: $version
Backed up by: pre-update-backup.sh
Status: READY
User: $USER
Hostname: $(hostname)

Components Backed Up:
- OpenClaw binary
- OpenClaw package (node_modules)
- Configuration files (~/.openclaw/)
- User settings (~/.config/openclaw/)

To Restore:
Run: sudo ./rollback-openclaw.sh

For manual restore:
See: ~/Private/diablito/rollback-system/README.md
EOF

    echo -e "${GREEN}✓ Metadata created${NC}"
}

# Set permissions
set_permissions() {
    echo -e "${YELLOW}Setting permissions...${NC}"
    chown -R "$USER:$USER" "$BACKUP_DIR"
    chmod -R 755 "$BACKUP_DIR"
    echo -e "${GREEN}✓ Permissions set${NC}"
}

# Verify backup
verify_backup() {
    echo -e "${YELLOW}Verifying backup integrity...${NC}"
    
    local errors=0
    
    # Check binary
    if [ -f "$BACKUP_DIR/openclaw" ]; then
        echo -e "${GREEN}✓ Binary present${NC}"
    else
        echo -e "${RED}✗ Binary missing${NC}"
        errors=$((errors + 1))
    fi
    
    # Check package directory
    if [ -d "$BACKUP_DIR/openclaw-package/" ]; then
        echo -e "${GREEN}✓ Package directory present${NC}"
    else
        echo -e "${RED}✗ Package directory missing${NC}"
        errors=$((errors + 1))
    fi
    
    # Check metadata
    if [ -f "$BACKUP_DIR/BACKUP-INFO.txt" ]; then
        echo -e "${GREEN}✓ Metadata present${NC}"
        echo ""
        echo "Backup Info:"
        head -10 "$BACKUP_DIR/BACKUP-INFO.txt"
    else
        echo -e "${RED}✗ Metadata missing${NC}"
        errors=$((errors + 1))
    fi
    
    if [ $errors -eq 0 ]; then
        echo -e "${GREEN}"
        echo "========================================"
        echo "✓ BACKUP SUCCESSFUL"
        echo "========================================"
        echo "Backup location: $BACKUP_DIR"
        echo "Size: $(du -sh "$BACKUP_DIR" | cut -f1)"
        echo ""
        echo "Next steps:"
        echo "1. Update OpenClaw"
        echo "2. Test functionality"
        echo "3. If broken: sudo ./rollback-openclaw.sh"
        echo "========================================"
        echo -e "${NC}"
        return 0
    else
        echo -e "${RED}✗ BACKUP VERIFICATION FAILED ($errors errors)${NC}"
        return 1
    fi
}

# Main execution
main() {
    echo "=========================================="
    echo "OpenClaw Pre-Update Backup"
    echo "=========================================="
    echo ""
    
    check_required
    setup_backup_dir
    backup_binary
    backup_package
    backup_config
    create_metadata
    set_permissions
    verify_backup
    
    exit $?
}

# Run main function
main "$@"
