#!/bin/bash
# Deploys the Move package to Sui mainnet

cd "$(dirname "$0")"

echo "=========================================="
echo "Deploying seal_capability_demo to Sui mainnet"
echo "=========================================="
echo ""
echo "Make sure you have:"
echo "  1. Sui CLI installed and configured"
echo "  2. Active address set: sui client active-address"
echo "  3. SUI tokens for gas"
echo ""
read -p "Press Enter to continue or Ctrl+C to cancel..."
echo ""

# Deploy with JSON output for easier parsing
sui client publish --gas-budget 100000000 --json > deploy_output.json

if [ $? -eq 0 ]; then
    echo ""
    echo "=========================================="
    echo "✓ Deployment successful!"
    echo "=========================================="
    echo ""
    echo "IMPORTANT: Save these values to src/config/constants.js"
    echo ""
    
    # Extract Package ID
    PACKAGE_ID=$(jq -r '.objectChanges[] | select(.type == "published") | .packageId' deploy_output.json)
    echo "PACKAGE_ID: $PACKAGE_ID"
    
    # Extract SealManager shared object ID
    SEAL_MANAGER_ID=$(jq -r '.objectChanges[] | select(.objectType | contains("SealManager")) | .objectId' deploy_output.json)
    echo "SEAL_MANAGER_ID: $SEAL_MANAGER_ID"
    
    echo ""
    echo "Update src/config/constants.js with:"
    echo "  PACKAGE_ID: '$PACKAGE_ID'"
    echo "  SEAL_MANAGER_ID: '$SEAL_MANAGER_ID'"
    echo ""
    echo "Deployment output saved to: deploy_output.json"
    echo ""
    echo "Next steps:"
    echo "  1. Update src/config/constants.js with the IDs above"
    echo "  2. Get Mirai Cloud key server info from https://mirai.cloud/"
    echo "  3. Update SEAL_KEY_SERVERS in constants.js"
    echo "  4. Create test capability: ./create_capability.sh <seal_id> <address> 'metadata'"
else
    echo ""
    echo "=========================================="
    echo "✗ Deployment failed"
    echo "=========================================="
    echo ""
    echo "Common issues:"
    echo "  - Not enough SUI for gas"
    echo "  - Sui CLI not configured"
    echo "  - No active address set"
    echo ""
    echo "Check errors above and try again"
    exit 1
fi
