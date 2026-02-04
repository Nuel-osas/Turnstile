#!/bin/bash
# Builds the Move package and checks for errors

cd "$(dirname "$0")"

echo "Building seal_capability_demo..."
sui move build

if [ $? -eq 0 ]; then
    echo ""
    echo "✓ Build successful!"
    echo ""
    echo "Next steps:"
    echo "  1. Run tests: sui move test"
    echo "  2. Deploy: ./deploy.sh"
else
    echo ""
    echo "✗ Build failed. Please fix errors above."
    exit 1
fi
