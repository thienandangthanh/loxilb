#!/bin/bash

# LoxiLB Quick Setup Script
# This script helps you quickly set up loxilb for local development

set -e

echo "=========================================="
echo "LoxiLB Quick Setup Script"
echo "=========================================="
echo ""

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Check if running as root
if [ "$EUID" -eq 0 ]; then 
   echo -e "${RED}Please do not run this script as root. It will ask for sudo when needed.${NC}"
   exit 1
fi

# Function to check command existence
check_command() {
    if ! command -v $1 &> /dev/null; then
        echo -e "${RED}Error: $1 is not installed${NC}"
        return 1
    else
        echo -e "${GREEN}✓ $1 is installed${NC}"
        return 0
    fi
}

# Check prerequisites
echo "Checking prerequisites..."
echo ""

# Check Go
if ! check_command go; then
    echo "Please install Go 1.23.0+ from https://go.dev/dl/"
    exit 1
fi

GO_VERSION=$(go version | awk '{print $3}' | sed 's/go//')
echo "  Go version: $GO_VERSION"
echo ""

# Check git
check_command git || exit 1

# Check make
check_command make || exit 1

# Check clang
if ! check_command clang; then
    echo "Installing build dependencies..."
    if command -v apt-get &> /dev/null; then
        sudo apt-get update
        sudo apt-get install -y build-essential clang libelf-dev libpcap-dev
    elif command -v pacman &> /dev/null; then
        sudo pacman -S --noconfirm base-devel clang libelf libpcap
    else
        echo "Please install clang and build tools manually"
        exit 1
    fi
fi

# Check llc
if ! check_command llc; then
    echo "Installing llvm"
    if command -v apt-get &> /dev/null; then
        sudo apt-get update
        sudo apt-get install -y llvm
    elif command -v pacman &> /dev/null; then
        sudo pacman -S --noconfirm llvm
    else
        echo "Please install llvm manually"
        exit 1
    fi
fi

# Check bpftool
if ! check_command bpftool; then
    echo "Installing bpf"
    if command -v apt-get &> /dev/null; then
        sudo apt-get update
        sudo apt-get install -y linux-tools-common
    elif command -v pacman &> /dev/null; then
        sudo pacman -S --noconfirm bpf
    else
        echo "Please install bpftool manually"
        exit 1
    fi
fi

echo ""
echo "=========================================="
echo "Setting up repository..."
echo "=========================================="
echo ""

# Get the directory where the script is located
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
cd "$SCRIPT_DIR"

# Initialize submodules
echo "Initializing git submodules..."
if [ ! -d "loxilb-ebpf" ] || [ -z "$(ls -A loxilb-ebpf)" ]; then
    echo "  Cloning loxilb-ebpf submodule..."
    git submodule update --init --recursive
else
    echo -e "${GREEN}✓ Submodule already initialized${NC}"
fi

echo ""
echo "=========================================="
echo "Building eBPF subsystem..."
echo "=========================================="
echo ""

cd loxilb-ebpf
echo "Building eBPF programs..."
if make; then
    echo -e "${GREEN}✓ eBPF subsystem built successfully${NC}"
else
    echo -e "${RED}✗ eBPF build failed${NC}"
    echo "Make sure you have kernel headers installed:"
    echo "  Ubuntu/Debian: sudo apt-get install linux-headers-\$(uname -r)"
    echo "  Arch: sudo pacman -S linux-headers"
    exit 1
fi
cd ..

echo ""
echo "=========================================="
echo "Building LoxiLB..."
echo "=========================================="
echo ""

if make build; then
    echo -e "${GREEN}✓ LoxiLB built successfully!${NC}"
    echo ""
    echo "Binary location: $(pwd)/loxilb"
else
    echo -e "${RED}✗ Build failed${NC}"
    exit 1
fi

echo ""
echo "=========================================="
echo "Setup Complete!"
echo "=========================================="
echo ""
echo "Next steps:"
echo ""
echo "1. Set up BPF filesystem (requires sudo):"
echo "   sudo loxilb-ebpf/utils/mkllb_bpffs.sh"
echo ""
echo "2. Create required directories:"
echo "   sudo mkdir -p /opt/loxilb /etc/loxilb/certs"
echo ""
echo "3. Run loxilb:"
echo "   sudo ./loxilb"
echo ""
echo "4. In another terminal, test it:"
echo "   curl http://localhost:11111/api/v1/status"
echo ""
echo "5. Read SETUP_GUIDE.md for detailed information"
echo ""
echo "For load balancer algorithm development, check:"
echo "  - common/common.go (algorithm definitions)"
echo "  - pkg/loxinet/rules.go (algorithm implementation)"
echo ""
echo -e "${GREEN}Happy coding!${NC}"
