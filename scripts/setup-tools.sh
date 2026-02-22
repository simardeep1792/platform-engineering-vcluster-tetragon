#!/bin/bash

# Platform Engineering Tool Installation and Validation Script
# Ensures all required tools are installed and properly configured
# 
# Author: Platform Engineering Team
# Version: 1.0.0

set -euo pipefail

# Configuration variables
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly LOG_FILE="/tmp/blast-radius-poc-setup.log"
readonly REQUIRED_TOOLS=(
    "kind:Kubernetes in Docker"
    "kubectl:Kubernetes CLI"
    "helm:Helm package manager"
    "vcluster:Virtual Cluster CLI"
    "cilium:Cilium CLI"
    "docker:Docker Engine"
)

# Color codes for output formatting
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly NC='\033[0m'

# Logging functions
log_info() {
    echo -e "${BLUE}[INFO]${NC} $*" | tee -a "${LOG_FILE}"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $*" | tee -a "${LOG_FILE}"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $*" | tee -a "${LOG_FILE}"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $*" | tee -a "${LOG_FILE}"
}

# Tool installation functions
install_kind() {
    log_info "Installing KIND..."
    if command -v brew >/dev/null 2>&1; then
        brew install kind
    else
        # Install using binary download
        local kind_version="v0.20.0"
        local os_arch
        case "$(uname -s)-$(uname -m)" in
            "Linux-x86_64") os_arch="linux-amd64" ;;
            "Darwin-x86_64") os_arch="darwin-amd64" ;;
            "Darwin-arm64") os_arch="darwin-arm64" ;;
            *) log_error "Unsupported platform: $(uname -s)-$(uname -m)"; exit 1 ;;
        esac
        
        curl -Lo ./kind "https://kind.sigs.k8s.io/dl/${kind_version}/kind-${os_arch}"
        chmod +x ./kind
        sudo mv ./kind /usr/local/bin/kind
    fi
    log_success "KIND installed successfully"
}

install_kubectl() {
    log_info "Installing kubectl..."
    if command -v brew >/dev/null 2>&1; then
        brew install kubectl
    else
        # Install using binary download
        local kubectl_version
        kubectl_version="$(curl -L -s https://dl.k8s.io/release/stable.txt)"
        local os_arch
        case "$(uname -s)-$(uname -m)" in
            "Linux-x86_64") os_arch="linux/amd64" ;;
            "Darwin-x86_64") os_arch="darwin/amd64" ;;
            "Darwin-arm64") os_arch="darwin/arm64" ;;
            *) log_error "Unsupported platform: $(uname -s)-$(uname -m)"; exit 1 ;;
        esac
        
        curl -LO "https://dl.k8s.io/release/${kubectl_version}/bin/${os_arch}/kubectl"
        chmod +x kubectl
        sudo mv kubectl /usr/local/bin/
    fi
    log_success "kubectl installed successfully"
}

install_helm() {
    log_info "Installing Helm..."
    if command -v brew >/dev/null 2>&1; then
        brew install helm
    else
        # Install using get_helm script
        curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
    fi
    log_success "Helm installed successfully"
}

install_vcluster() {
    log_info "Installing vCluster CLI..."
    if command -v brew >/dev/null 2>&1; then
        brew install loft-sh/tap/vcluster
    else
        # Install using binary download
        local os_arch
        case "$(uname -s)-$(uname -m)" in
            "Linux-x86_64") os_arch="linux-amd64" ;;
            "Darwin-x86_64") os_arch="darwin-amd64" ;;
            "Darwin-arm64") os_arch="darwin-arm64" ;;
            *) log_error "Unsupported platform: $(uname -s)-$(uname -m)"; exit 1 ;;
        esac
        
        curl -L -o vcluster "https://github.com/loft-sh/vcluster/releases/latest/download/vcluster-${os_arch}"
        chmod +x vcluster
        sudo mv vcluster /usr/local/bin/
    fi
    log_success "vCluster CLI installed successfully"
}

install_cilium() {
    log_info "Installing Cilium CLI..."
    if command -v brew >/dev/null 2>&1; then
        brew install cilium-cli
    else
        # Install using binary download
        local cilium_cli_version="v0.15.22"
        local os_arch
        case "$(uname -s)-$(uname -m)" in
            "Linux-x86_64") os_arch="linux-amd64" ;;
            "Darwin-x86_64") os_arch="darwin-amd64" ;;
            "Darwin-arm64") os_arch="darwin-arm64" ;;
            *) log_error "Unsupported platform: $(uname -s)-$(uname -m)"; exit 1 ;;
        esac
        
        curl -L --fail --remote-name-all "https://github.com/cilium/cilium-cli/releases/download/${cilium_cli_version}/cilium-${os_arch}.tar.gz{,.sha256sum}"
        sha256sum --check cilium-${os_arch}.tar.gz.sha256sum
        tar xzvf cilium-${os_arch}.tar.gz
        sudo mv cilium /usr/local/bin/
        rm cilium-${os_arch}.tar.gz{,.sha256sum}
    fi
    log_success "Cilium CLI installed successfully"
}

check_docker() {
    if ! command -v docker >/dev/null 2>&1; then
        log_error "Docker is not installed. Please install Docker Desktop or Docker Engine."
        log_info "macOS: brew install --cask docker"
        log_info "Linux: Follow instructions at https://docs.docker.com/engine/install/"
        return 1
    fi
    
    if ! docker info >/dev/null 2>&1; then
        log_error "Docker daemon is not running. Please start Docker."
        return 1
    fi
    
    log_success "Docker is installed and running"
    return 0
}

# Tool validation functions
validate_tool() {
    local tool_name="$1"
    local description="$2"
    
    log_info "Validating ${description}..."
    
    if ! command -v "${tool_name}" >/dev/null 2>&1; then
        log_warning "${description} is not installed"
        return 1
    fi
    
    # Additional validation based on tool
    case "${tool_name}" in
        "kind")
            local version
            version=$(kind --version | awk '{print $3}')
            log_success "${description} is installed (version: ${version})"
            ;;
        "kubectl")
            local version
            version=$(kubectl version --client --short | cut -d' ' -f3)
            log_success "${description} is installed (version: ${version})"
            ;;
        "helm")
            local version
            version=$(helm version --short | cut -d' ' -f1)
            log_success "${description} is installed (version: ${version})"
            ;;
        "vcluster")
            local version
            version=$(vcluster --version | head -n1 | awk '{print $3}')
            log_success "${description} is installed (version: ${version})"
            ;;
        "cilium")
            local version
            version=$(cilium version --client | grep 'cilium-cli:' | awk '{print $2}')
            log_success "${description} is installed (version: ${version})"
            ;;
        *)
            log_success "${description} is installed"
            ;;
    esac
    
    return 0
}

install_missing_tool() {
    local tool_name="$1"
    local description="$2"
    
    case "${tool_name}" in
        "kind") install_kind ;;
        "kubectl") install_kubectl ;;
        "helm") install_helm ;;
        "vcluster") install_vcluster ;;
        "cilium") install_cilium ;;
        "docker") 
            log_error "Please install Docker manually"
            return 1
            ;;
        *)
            log_error "Unknown tool: ${tool_name}"
            return 1
            ;;
    esac
}

# Platform-specific setup
setup_platform_specific() {
    case "$(uname -s)" in
        "Darwin")
            log_info "Detected macOS platform"
            if ! command -v brew >/dev/null 2>&1; then
                log_warning "Homebrew is not installed. Installing Homebrew..."
                /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
            fi
            ;;
        "Linux")
            log_info "Detected Linux platform"
            ;;
        *)
            log_warning "Unknown platform: $(uname -s)"
            ;;
    esac
}

# Main validation and installation logic
main() {
    local missing_tools=()
    local failed_installations=()
    
    log_info "Starting Platform Engineering tool validation and installation"
    log_info "Log file: ${LOG_FILE}"
    
    # Clear previous log
    > "${LOG_FILE}"
    
    # Platform-specific setup
    setup_platform_specific
    
    # Check Docker first as it's required for KIND
    if ! check_docker; then
        log_error "Docker validation failed. Please install and start Docker."
        exit 1
    fi
    
    # Validate all tools
    log_info "Validating required tools..."
    for tool_entry in "${REQUIRED_TOOLS[@]}"; do
        IFS=':' read -r tool_name description <<< "${tool_entry}"
        if ! validate_tool "${tool_name}" "${description}"; then
            missing_tools+=("${tool_name}:${description}")
        fi
    done
    
    # Install missing tools
    if [ ${#missing_tools[@]} -gt 0 ]; then
        log_info "Installing missing tools..."
        for tool_entry in "${missing_tools[@]}"; do
            IFS=':' read -r tool_name description <<< "${tool_entry}"
            if ! install_missing_tool "${tool_name}" "${description}"; then
                failed_installations+=("${tool_name}:${description}")
            fi
        done
    fi
    
    # Final validation
    log_info "Performing final validation..."
    for tool_entry in "${REQUIRED_TOOLS[@]}"; do
        IFS=':' read -r tool_name description <<< "${tool_entry}"
        if ! validate_tool "${tool_name}" "${description}"; then
            failed_installations+=("${tool_name}:${description}")
        fi
    done
    
    # Report results
    if [ ${#failed_installations[@]} -eq 0 ]; then
        log_success "All required tools are installed and validated successfully"
        log_info "Ready to proceed with POC setup"
        exit 0
    else
        log_error "The following tools failed installation or validation:"
        for tool_entry in "${failed_installations[@]}"; do
            IFS=':' read -r tool_name description <<< "${tool_entry}"
            log_error "  - ${description} (${tool_name})"
        done
        log_error "Please install missing tools manually and run this script again"
        exit 1
    fi
}

# Script execution
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi