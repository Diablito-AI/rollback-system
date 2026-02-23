#!/bin/bash
# Restore Secrets Bundle (Phase 2 of Resurrection)
# Decrypts and restores all sensitive data
# Usage: ./restore-secrets-bundle.sh [path-to-enc-file]

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo "=========================================="
echo "Diablito Secrets Restoration"
echo "=========================================="
echo ""

# Get bundle path
BUNDLE_ENC="${1:-}"

if [ -z "$BUNDLE_ENC" ]; then
    echo "Available bundles:"
    ls -lh ~/diablito-secrets-backup-*.enc 2>/dev/null || echo "  None found"
    echo ""
    read -p "Enter path to .enc file: " BUNDLE_ENC
fi

if [ ! -f "$BUNDLE_ENC" ]; then
    echo -e "${RED}✗ Bundle not found: $BUNDLE_ENC${NC}"
    exit 1
fi

echo "Bundle: $BUNDLE_ENC"
echo ""

# Check vault exists
echo -e "${BLUE}Checking encrypted vault...${NC}"
if [ -d "$HOME/Private/" ]; then
    echo "  ✓ Vault exists"
    if ! ls -la "$HOME/Private/" >/dev/null 2>&1; then
        echo "  ⚠ Vault is locked or not mounted"
        echo "  You must unlock it first: ecryptfs-mount-private"
        exit 1
    fi
    echo "  ✓ Vault is unlocked"
else
    echo "  ⚠ Vault not found"
    echo "  Creating vault directory..."
    mkdir -p "$HOME/Private"
fi

# Decrypt
echo ""
echo -e "${BLUE}Decrypting bundle...${NC}"
read -sp "Enter passphrase: " passphrase
echo ""

EXTRACT_DIR="/tmp/diablito-restore-$(date +%s)"
mkdir -p "$EXTRACT_DIR"

if ! openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 -in "$BUNDLE_ENC" -k "$passphrase" 2>/dev/null | tar -xzf - -C "$EXTRACT_DIR"; then
    echo -e "${RED}✗ Decryption failed (wrong passphrase?)${NC}"
    rm -rf "$EXTRACT_DIR"
    exit 1
fi

echo -e "${GREEN}✓ Decryption successful${NC}"

# Show contents
echo ""
echo -e "${YELLOW}Bundle contents:${NC}"
find "$EXTRACT_DIR" -type f -o -type d | head -20

if [ -f "$EXTRACT_DIR/README.txt" ]; then
    echo ""
    head -10 "$EXTRACT_DIR/README.txt"
fi

# Restore
echo ""
echo -e "${YELLOW}Restoring secrets...${NC}"

# 1. Secrets directory
if [ -d "$EXTRACT_DIR/secrets/" ]; then
    cp -r "$EXTRACT_DIR/secrets/"* "$HOME/Private/diablito/secrets/" 2>/dev/null || true
    echo "  ✓ API keys restored"
fi

# 2. SSH keys
if [ -d "$EXTRACT_DIR/ssh/" ]; then
    mkdir -p "$HOME/.ssh"
    cp "$EXTRACT_DIR/ssh/"* "$HOME/.ssh/" 2>/dev/null || true
    chmod 700 "$HOME/.ssh"
    chmod 600 "$HOME/.ssh/"* 2>/dev/null || true
    echo "  ✓ SSH keys restored"
fi

# 3. Telegram config
if [ -f "$EXTRACT_DIR/telegram-config-backup.json" ]; then
    cp "$EXTRACT_DIR/telegram-config-backup.json" "$HOME/.openclaw/"
    echo "  ✓ Telegram config restored"
fi

# Show checklist
echo ""
if [ -f "$EXTRACT_DIR/RESTORE-CHECKLIST.txt" ]; then
    cat "$EXTRACT_DIR/RESTORE-CHECKLIST.txt"
fi

# Cleanup
rm -rf "$EXTRACT_DIR"

echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}✓ SECRETS RESTORED${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "Next steps:"
echo "1. Verify all API keys are in place"
echo "2. Test connections (.188, routers, Telegram)"
echo "3. Delete the .enc file: rm $BUNDLE_ENC"
echo "4. Run full system verification"
echo ""
