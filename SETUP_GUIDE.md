# LoxiLB Local Development Setup Guide

This guide will help you set up loxilb on your local machine for development and contribution to load-balancer algorithms.

## Table of Contents
1. [Prerequisites](#prerequisites)
2. [Initial Setup](#initial-setup)
3. [Building LoxiLB](#building-loxilb)
4. [Running LoxiLB Locally](#running-loxilb-locally)
5. [Understanding Load Balancer Algorithms](#understanding-load-balancer-algorithms)
6. [Testing Your Changes](#testing-your-changes)
7. [Next Steps for Contribution](#next-steps-for-contribution)

## Prerequisites

### System Requirements
- **OS**: Linux (Ubuntu 20.04/22.04/24.04, RedHat 9, or Arch Linux)
- **Kernel**: Linux kernel 5.8+ (for eBPF support)
- **Architecture**: x86_64 or ARM64

### Required Software

1. **Go 1.23.0+**
   ```bash
   # Check if Go is installed
   go version
   
   # If not installed, download from https://go.dev/dl/
   # Or use your package manager:
   # Ubuntu/Debian:
   sudo apt-get install golang-go
   # Arch Linux:
   sudo pacman -S go
   ```

2. **Build Tools**
   ```bash
   # Ubuntu/Debian:
   sudo apt-get update
   sudo apt-get install -y build-essential clang-14 llvm libelf-dev libpcap-dev \
       vim net-tools ca-certificates elfutils dwarves git libbsd-dev bridge-utils \
       wget unzip bison flex sudo iproute2 pkg-config tcpdump iputils-ping curl \
       bash-completion
   
   # Arch Linux:
   sudo pacman -S base-devel clang llvm libelf libpcap vim net-tools ca-certificates \
       elfutils git libbsd bridge-utils wget unzip bison flex sudo iproute2 pkg-config \
       tcpdump iputils curl bash-completion
   ```

3. **OpenSSL 3.4.1** (with kTLS support)
   ```bash
   # Download and build OpenSSL
   cd /tmp
   wget https://github.com/openssl/openssl/releases/download/openssl-3.4.1/openssl-3.4.1.tar.gz
   tar -xvzf openssl-3.4.1.tar.gz
   cd openssl-3.4.1
   ./Configure enable-ktls --prefix=/usr/local/build
   make -j$(nproc)
   sudo make install_dev install_modules
   sudo cp -a /usr/local/build/include/openssl /usr/include/
   sudo cp -fr /usr/local/build/lib/* /usr/lib/
   sudo ldconfig
   ```

4. **loxicmd** (CLI tool for loxilb)
   ```bash
   cd /tmp
   git clone https://github.com/loxilb-io/loxicmd.git
   cd loxicmd
   go get .
   make
   sudo cp ./loxicmd /usr/local/sbin/loxicmd
   ```

## Initial Setup

1. **Clone the Repository**
   ```bash
   cd ~/Documents/UCLAB/projects
   git clone https://github.com/loxilb-io/loxilb.git
   cd loxilb
   ```

2. **Initialize Submodules**
   ```bash
   # Initialize the eBPF submodule (required for building)
   git submodule update --init --recursive
   ```

3. **Set Up Environment Variables**
   ```bash
   # Add to your ~/.bashrc or ~/.zshrc
   export PATH="${PATH}:/usr/local/go/bin"
   export LD_LIBRARY_PATH="${LD_LIBRARY_PATH}:/usr/lib64/"
   ```

## Building LoxiLB

1. **Create Required Directories First**
   ```bash
   # The build process copies eBPF object files to /opt/loxilb/
   sudo mkdir -p /opt/loxilb
   sudo mkdir -p /etc/loxilb/certs
   ```

2. **Build the eBPF Subsystem**
   ```bash
   # This compiles the eBPF programs
   # Note: The build process uses sudo to copy files to /opt/loxilb/
   cd loxilb-ebpf
   sudo make
   cd ..
   ```
   
   **Note**: On Arch Linux, you may need to install:
   - `llvm` package (provides `llc` tool)
   - `bpf` package (provides `bpftool`)

2. **Build LoxiLB**
   ```bash
   # Build the main Go binary
   make build
   
   # This will create a binary named 'loxilb' in the current directory
   ```

3. **Verify Build**
   ```bash
   ./loxilb --version
   ```

## Running LoxiLB Locally

### Prerequisites for Running

1. **Create Required Directories (do this BEFORE building)**
   ```bash
   # The build process needs this directory to copy eBPF object files
   sudo mkdir -p /opt/loxilb
   sudo mkdir -p /etc/loxilb/certs
   ```

2. **Set up BPF Filesystem**
   ```bash
   # Run as root or with sudo
   sudo loxilb-ebpf/utils/mkllb_bpffs.sh
   ```

### Running in Standalone Mode

1. **Basic Run**
   ```bash
   # Run with default settings
   sudo ./loxilb
   
   # Run with specific options
   sudo ./loxilb --host 0.0.0.0 --port 11111
   ```

2. **Run with BGP Support**
   ```bash
   sudo ./loxilb --bgp
   ```

3. **Run with Prometheus Metrics**
   ```bash
   sudo ./loxilb --prometheus
   ```

### Common Command-Line Options

- `--host`: IP to listen on (default: 0.0.0.0)
- `--port`: Port for API server (default: 11111)
- `--bgp`: Enable GoBGP integration
- `--prometheus`: Enable Prometheus metrics
- `--loglevel`: Set log level (trace, debug, info, error, warning, etc.)
- `--version`: Show version information

### Testing the Installation

1. **Check if loxilb is running**
   ```bash
   # In another terminal
   curl http://localhost:11111/api/v1/status
   ```

2. **Use loxicmd to interact with loxilb**
   ```bash
   # List load balancer rules
   sudo loxicmd lb create --help
   ```

## Understanding Load Balancer Algorithms

### Algorithm Types

LoxiLB supports several load balancing algorithms defined in `common/common.go`:

```go
type EpSelect uint

const (
    LbSelRr              EpSelect = iota  // Round-robin
    LbSelHash                              // Hash-based
    LbSelPrio                              // Weighted round-robin
    LbSelRrPersist                         // Round-robin with persistence
    LbSelLeastConnections                  // Least connections
    LbSelN2                                // N2 SCTP interface
    LbSelN3                                // N3 interface
)
```

### Key Files for Algorithm Implementation

1. **`common/common.go`** (Lines 521-539)
   - Defines algorithm constants and types
   - `EpSelect` type and constants
   - `LbServiceArg` struct with `Sel` field

2. **`pkg/loxinet/rules.go`** (Lines 3010-3120)
   - Main algorithm selection logic
   - Maps algorithm constants to internal types
   - Weighted round-robin implementation (lines 3035-3091)
   - Endpoint selection logic

3. **`pkg/loxinet/dpbroker.go`**
   - Data plane broker interface
   - `NatSel` type definitions

### How Algorithms Work

1. **Round-Robin (LbSelRr)**
   - Cycles through endpoints sequentially
   - Simple and fair distribution

2. **Hash-Based (LbSelHash)**
   - Uses hash of connection parameters
   - Ensures same client goes to same backend

3. **Weighted Round-Robin (LbSelPrio)**
   - Uses endpoint weights (0-100)
   - Distributes traffic proportionally
   - Implementation expands endpoints based on weight

4. **Least Connections (LbSelLeastConnections)**
   - Selects endpoint with fewest active connections
   - Good for long-lived connections

5. **Round-Robin with Persistence (LbSelRrPersist)**
   - Round-robin but maintains client affinity

### Example: Adding a New Algorithm

To add a new algorithm:

1. **Add constant in `common/common.go`**:
   ```go
   const (
       // ... existing algorithms ...
       LbSelYourNewAlgorithm  // Your new algorithm
   )
   ```

2. **Add selection logic in `pkg/loxinet/rules.go`**:
   ```go
   case at.sel == cmn.LbSelYourNewAlgorithm:
       nWork.EpSel = EpYourNewAlgorithm
   ```

3. **Implement the algorithm logic** in the appropriate data plane handler

4. **Update API definitions** in `api/` directory if needed

## Testing Your Changes

### Unit Tests
```bash
# Run Go tests
make test
# or
go test ./...
```

### Integration Tests

1. **Basic Load Balancer Test**
   ```bash
   # Create a simple load balancer rule
   sudo loxicmd lb create 20.20.20.1 --tcp=2020:8080 --endpoints=192.168.1.1:8080,192.168.1.2:8080
   
   # Check status
   sudo loxicmd lb get
   ```

2. **Test Different Algorithms**
   ```bash
   # Round-robin
   sudo loxicmd lb create 20.20.20.2 --tcp=2021:8080 --sel=rr \
       --endpoints=192.168.1.1:8080,192.168.1.2:8080
   
   # Weighted round-robin
   sudo loxicmd lb create 20.20.20.3 --tcp=2022:8080 --sel=wrr \
       --endpoints=192.168.1.1:8080:50,192.168.1.2:8080:50
   
   # Least connections
   sudo loxicmd lb create 20.20.20.4 --tcp=2023:8080 --sel=lc \
       --endpoints=192.168.1.1:8080,192.168.1.2:8080
   ```

3. **Run CI/CD Tests**
   ```bash
   # Many test scenarios are in cicd/ directory
   cd cicd/tcplb
   ./config.sh    # Setup test environment
   ./validation.sh # Run validation
   ./rmconfig.sh  # Cleanup
   ```

## Next Steps for Contribution

### 1. Explore the Codebase

- **Architecture**: Read `docs/arch.md` (if available) or check the README
- **API**: Explore `api/` directory for REST API definitions
- **eBPF**: Check `loxilb-ebpf/` for data plane implementation

### 2. Understand Current Algorithms

- Study existing implementations in `pkg/loxinet/rules.go`
- Review test cases in `cicd/` directory
- Check documentation: https://github.com/loxilb-io/loxilbdocs/blob/main/docs/lb-algo.md

### 3. Development Workflow

1. **Create a feature branch**
   ```bash
   git checkout -b feature/your-algorithm-name
   ```

2. **Make your changes**
   - Implement the algorithm
   - Add tests
   - Update documentation

3. **Test thoroughly**
   - Unit tests
   - Integration tests
   - Performance tests

4. **Commit with sign-off**
   ```bash
   git commit -s -m "Add new load balancing algorithm: YourAlgorithm"
   ```

5. **Submit PR**
   - Follow CONTRIBUTING.md guidelines
   - Ensure CI passes
   - Get code review

### 4. Useful Resources

- **Documentation**: https://loxilb-io.github.io/loxilbdocs/
- **Load Balancer Algorithms**: https://github.com/loxilb-io/loxilbdocs/blob/main/docs/lb-algo.md
- **API Reference**: https://github.com/loxilb-io/loxilbdocs/blob/main/docs/api.md
- **Slack Community**: https://join.slack.com/t/loxilb/shared_invite/zt-2b3xx14wg-P7WHj5C~OEON_jviF0ghcQ
- **GitHub Discussions**: https://github.com/loxilb-io/loxilb/discussions

### 5. Debugging Tips

1. **Enable Debug Logging**
   ```bash
   sudo ./loxilb --loglevel=debug
   ```

2. **Check eBPF Programs**
   ```bash
   sudo bpftool prog list
   ```

3. **Monitor Connections**
   ```bash
   sudo loxicmd ct get
   ```

4. **View Load Balancer Rules**
   ```bash
   sudo loxicmd lb get
   ```

## Troubleshooting

### Build Issues

1. **eBPF compilation fails**
   - Ensure kernel headers are installed: `sudo apt-get install linux-headers-$(uname -r)`
   - Check kernel version: `uname -r` (needs 5.8+)

2. **OpenSSL not found**
   - Ensure OpenSSL is built and installed correctly
   - Check `LD_LIBRARY_PATH` includes `/usr/lib64/`

3. **Submodule issues**
   ```bash
   git submodule update --init --recursive --force
   ```

### Runtime Issues

1. **Permission denied**
   - LoxiLB needs root/sudo for eBPF operations
   - Ensure BPF filesystem is mounted

2. **Port already in use**
   - Change port: `sudo ./loxilb --port 22222`
   - Or stop existing instance

3. **eBPF programs not loading**
   - Check kernel version and eBPF support
   - Verify BPF filesystem is mounted
   - Check logs for specific errors

## Quick Reference

```bash
# Build
make build

# Run
sudo ./loxilb

# Test
make test

# Clean
make clean

# Create LB rule
sudo loxicmd lb create <VIP> --tcp=<port>:<target-port> --endpoints=<ep1>,<ep2>

# List LB rules
sudo loxicmd lb get

# Delete LB rule
sudo loxicmd lb delete <VIP> --tcp=<port>
```

---

**Happy Coding!** 🚀

For questions or help, join the [Slack community](https://join.slack.com/t/loxilb/shared_invite/zt-2b3xx14wg-P7WHj5C~OEON_jviF0ghcQ) or check [GitHub Discussions](https://github.com/loxilb-io/loxilb/discussions).
