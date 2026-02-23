#!/bin/bash
# Rollback OpenClaw to Previous Version
# Restores from backup if update breaks
# Usage: sudo ./rollback-openclaw.sh [BACKUP_NAME]

set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

BACKUP_BASE="/opt/openclaw-backups"

# Show usage
usage() {
    echo "Usage: sudo $0 [BACKUP_NAME]"
    echo ""
    echo "If BACKUP_NAME not provided, uses most recent backup"
    echo ""
    echo "Examples:"
    echo "  sudo $0                    # Use latest backup"
    echo "  sudo $0 openclaw-20260222-182000  # Specific backup"
    exit 1
}

# Find backup directory
find_backup() {
    local backup_name="${1:-}"
    
    if [ -n "$backup_name" ]; then
        # Use specified backup
        BACKUP_DIR="$BACKUP_BASE/$backup_name"
        if [ ! -d "$BACKUP_DIR" ]; then
            echo -e "${RED}✗ Backup not found: $BACKUP_DIR${NC}"
            exit 1
        fi
    else
        # Find most recent backup
        BACKUP_DIR=$(ls -td "$BACKUP_BASE"/openclaw-* 2>/dev/null | head -1)
        
        if [ -z "$BACKUP_DIR" ]; then
            echo -e "${RED}✗ No backups found in $BACKUP_BASE${NC}"
            exit 1
        fi
    fi
    
    echo -e "${BLUE}Selected backup: $BACKUP_DIR${NC}"
}

# Show backup info
show_backup_info() {
    echo ""
    echo -e "${YELLOW}Backup Information:${NC}"
    if [ -f "$BACKUP_DIR/BACKUP-INFO.txt" ]; then
        head -15 "$BACKUP_DIR/BACKUP-INFO.txt"
    else
        echo "No metadata file found"
    fi
    echo ""
}

# Confirm rollback
confirm_rollback() {
    echo -e "${YELLOW}========================================${NC}"
    echo -e "${YELLOW}⚠️  ROLLBACK WILL:${NC}"
    echo -e "${YELLOW}   - Stop OpenClaw${NC}"
    echo -e "${YELLOW}   - Replace current installation${NC}"
    echo -e "${YELLOW}   - Restore from backup${NC}"
    echo -e "${YELLOW}========================================${NC}"
    echo ""
    
    # Current version
    local current_ver=$("$HOME/.npm-global/bin/openclaw" --version 2>/dev/null || echo "unknown")
    echo "Current version: $current_ver"
    echo "Backup version: $(head -10 "$BACKUP_DIR/BACKUP-INFO.txt" 2>/dev/null | grep "Version:" || echo "see metadata")"
    echo ""
    
    read -p "Proceed with rollback? [y/N]: " confirm
    if [[ ! $confirm =~ ^[Yy]$ ]]; then
        echo -e "${YELLOW}Rollback cancelled${NC}"
        exit 0
    fi
}

# Stop OpenClaw
stop_openclaw() {
    echo -e "${YELLOW}Stopping OpenClaw...${NC}"
    
    # Try graceful stop
    if command -v openclaw &> /dev/null; then
        openclaw stop 2>/dev/null || true
    fi
    
    # Kill processes
    pkill -f openclaw 2>/dev/null || true
    
    # Wait a moment
    sleep 2
    
    # Check if still running
    if pgrep -f openclaw > /dev/null; then
        echo -e "${RED}✗ Could not stop OpenClaw processes${NC}"
        echo "Force kill remaining processes..."
        pkill -9 -f openclaw 2>/dev/null || true
        sleep 1
    fi
    
    echo -e "${GREEN}✓ OpenClaw stopped${NC}"
}

# Restore binary
restore_binary() {
    echo -e "${YELLOW}Restoring OpenClaw binary...${NC}"
    
    if [ -f "$BACKUP_DIR/openclaw" ]; then
        # Determine correct location
        local target="$HOME/.npm-global/bin/openclaw"
        
        # Backup current binary (just in case)
        if [ -f "$target" ]; then
            mv "$target" "$target.bak.$(date +%s)" 2>/dev/null || true
        fi
        
        # Copy from backup
        cp "$BACKUP_DIR/openclaw" "$target"
        chmod +x "$target"
        
        echo -e "${GREEN}✓ Binary restored${NC}"
    else
        echo -e "${RED}✗ Binary not found in backup${NC}"
        exit 1
    fi
}

# Restore package
restore_package() {
    echo -e "${YELLOW}Restoring OpenClaw package...${NC}"
    
    local pkg_dest="$HOME/.npm-global/lib/node_modules/openclaw"
    
    if [ -d "$BACKUP_DIR/openclaw-package/" ]; then
        # Remove current
        if [ -d "$pkg_dest" ]; then
            rm -rf "$pkg_dest"
        fi
        
        # Restore from backup
        mkdir -p "$pkg_dest"
        rsync -a "$BACKUP_DIR/openclaw-package/" "$pkg_dest/"
        
        # Set permissions
        chown -R "$USER:$USER" "$pkg_dest"
        
        echo -e "${GREEN}✓ Package restored${NC}"
        
        # Count skills
        local skill_count=$(find "$pkg_dest/skills/" -maxdepth 1 -type d 2>/dev/null | wc -l)
        echo "  └─ restored ~$skill_count skills"
    else
        echo -e "${RED}✗ Package not found in backup${NC}"
        exit 1
    fi
}

# Restore configurations
restore_config() {
    echo -e "${YELLOW}Restoring configurations...${NC}"
    
    # Main config
    if [ -d "$BACKUP_DIR/config/" ]; then
        rm -rf "$HOME/.openclaw/" 2>/dev/null || true
        rsync -a "$BACKUP_DIR/config/" "$HOME/.openclaw/"
        echo -e "${GREEN}✓ Main config restored${NC}"
    else
        echo -e "${YELLOW}⚠ Main config not in backup${NC}"
    fi
    
    # User config
    if [ -d "$BACKUP_DIR/config-user/" ]; then
        rm -rf "$HOME/.config/openclaw/" 2>/dev/null || true
        rsync -a "$BACKUP_DIR/config-user/" "$HOME/.config/openclaw/"
        echo -e "${GREEN}✓ User config restored${NC}"
    else
        echo -e "${YELLOW}⚠ User config not in backup${NC}"
    fi
}

# Restart OpenClaw
restart_openclaw() {
    echo -e "${YELLOW}Restarting OpenClaw...${NC}"
    
    if command -v openclaw &> /dev/null; then
        openclaw start 2>/dev/null || gateway restart 2>/dev/null || true
        
        sleep 3
        
        if pgrep -f openclaw > /dev/null; then
            echo -e "${GREEN}✓ OpenClaw restarted${NC}"
        else
            echo -e "${YELLOW}⚠ Could not verify OpenClaw running${NC}"
            echo "Try: openclaw start"
        fi
    else
        echo -e "${YELLOW}⚠ OpenClaw command not available${NC}"
        echo "Try: gateway restart"
    fi
}

# Verify restoration
verify_rollback() {
    echo ""
    echo -e "${YELLOW}Verifying rollback...${NC}"
    
    local current_ver=$("$HOME/.npm-global/bin/openclaw" --version 2>/dev/null || echo "unknown")
    echo "Current version: $current_ver"
    
    # Check skills
    local skill_count=$(ls "$HOME/.npm-global/lib/node_modules/openclaw/skills/" 2>/dev/null | wc -l)
    echo "Skills installed: $skill_count"
    
    # Check config
    if [ -d "$HOME/.openclaw/" ]; then
        echo -e "${GREEN}✓ Config directory present${NC}"
    fi
    
    echo ""
    echo -e "${GREEN}========================================"
    echo "✓ ROLLBACK COMPLETE"
    echo "========================================"
    echo ""
    echo "OpenClaw restored to version: $current_ver"
    echo "Test functionality before continuing"
    echo ""
    echo "If issues persist:"
    echo "  - Check logs: openclaw logs"
    echo "  - Re-install: npm install -g openclaw@2026.2.17"
    echo -e "========================================${NC}"
}

# List available backups
list_backups() {
    echo "Available backups:"
    ls -td "$BACKUP_BASE"/openclaw-* 2>/dev/null | while read backup; do
        local name=$(basename "$backup")
        local size=$(du -sh "$backup" 2>/dev/null | cut -f1)
        local date=$(stat -c %y "$backup" 2>/dev/null | cut -d' ' -f1)
        echo "  - $name ($size) [$date]"
    done
}

# Main execution
main() {
    # Check sudo
    if [ "$EUID" -ne 0 ] && [ -z "$SUDO_USER" ]; then
        echo "This script requires sudo privileges"
        echo "Usage: sudo $0"
        exit 1
    fi
    
    echo "=========================================="
    echo "OpenClaw Rollback System"
    echo "=========================================="
    echo ""
    
    # Check arguments
    if [ "${1:-}" == "--list" ]; then
        list_backups
        exit 0
    fi
    
    if [ "${1:-}" == "--help" ] || [ "${1:-}" == "-h" ]; then
        usage
    fi
    
    # Find backup
    find_backup "${1:-}"
    show_backup_info
    confirm_rollback
    
    stop_openclaw
    restore_binary
    restore_package
    restore_config
    restart_openclaw
    verify_rollback
}

# Run main
main "$@"
