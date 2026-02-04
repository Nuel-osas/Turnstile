#!/bin/bash
# Helper script to create a DecryptionCapability
# Usage: ./create_capability.sh <seal_id_hex> <recipient_address> <metadata>

if [ "$#" -ne 3 ]; then
    echo "Usage: $0 <seal_id_hex> <recipient_address> <metadata>"
    echo ""
    echo "Example:"
    echo "  $0 abc123def456... 0x1234...abcd 'Q4 Financial Report'"
    echo ""
    echo "Parameters:"
    echo "  seal_id_hex: The seal ID from the encrypted file (64 hex chars)"
    echo "  recipient_address: Sui address to receive the capability"
    echo "  metadata: Human-readable description of the file"
    echo ""
    echo "Note: You need to set PACKAGE_ID and SEAL_MANAGER_ID first"
    exit 1
fi

SEAL_ID_HEX=$1
RECIPIENT=$2
METADATA=$3

# Check if environment variables are set
if [ -z "$PACKAGE_ID" ] || [ -z "$SEAL_MANAGER_ID" ]; then
    echo "Error: PACKAGE_ID and SEAL_MANAGER_ID must be set"
    echo ""
    echo "Set them with:"
    echo "  export PACKAGE_ID=0x..."
    echo "  export SEAL_MANAGER_ID=0x..."
    echo ""
    echo "Or edit this script to hardcode them"
    exit 1
fi

echo "=========================================="
echo "Creating DecryptionCapability"
echo "=========================================="
echo ""
echo "Seal ID: $SEAL_ID_HEX"
echo "Recipient: $RECIPIENT"
echo "Metadata: $METADATA"
echo "Package ID: $PACKAGE_ID"
echo "SealManager ID: $SEAL_MANAGER_ID"
echo ""

# Convert hex seal_id to vector of u8 bytes
# Remove any 0x prefix if present
CLEAN_HEX=$(echo "$SEAL_ID_HEX" | sed 's/^0x//')

# Convert hex to byte array format for Sui CLI
# This creates a string like "1,2,3,4,..." from hex
BYTE_ARRAY=$(echo -n "$CLEAN_HEX" | xxd -r -p | od -An -tu1 | tr '\n' ' ' | sed 's/ /,/g' | sed 's/,,*/,/g' | sed 's/^,//' | sed 's/,$//')

echo "Calling create_capability..."
echo ""

sui client call \
  --package "$PACKAGE_ID" \
  --module seal_capability_demo \
  --function create_capability \
  --args "$SEAL_MANAGER_ID" "[$BYTE_ARRAY]" "$RECIPIENT" "\"$METADATA\"" \
  --gas-budget 10000000

if [ $? -eq 0 ]; then
    echo ""
    echo "=========================================="
    echo "✓ Capability created successfully!"
    echo "=========================================="
    echo ""
    echo "The capability has been transferred to: $RECIPIENT"
    echo "They can now use it to decrypt the file with seal_id: $SEAL_ID_HEX"
else
    echo ""
    echo "=========================================="
    echo "✗ Failed to create capability"
    echo "=========================================="
    echo ""
    echo "Common issues:"
    echo "  - You're not the admin of the SealManager"
    echo "  - Invalid seal_id format (should be 64 hex chars)"
    echo "  - Invalid recipient address"
    echo "  - Not enough SUI for gas"
fi
