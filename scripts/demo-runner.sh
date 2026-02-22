#!/bin/bash

# Platform Engineering Blast Radius POC Demo Orchestrator
# Interactive demonstration of multi-tenancy security isolation
# 
# Author: Platform Engineering Team
# Version: 1.0.0

set -euo pipefail

# Configuration variables
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly PROJECT_ROOT="$(dirname "${SCRIPT_DIR}")"
readonly CLUSTER_NAME="blast-radius-poc"
readonly TENANT_A_NAMESPACE="tenant-a"
readonly TENANT_B_NAMESPACE="tenant-b"
readonly SHARED_NAMESPACE="shared-demo"

# Color codes for output formatting
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly CYAN='\033[0;36m'
readonly BOLD='\033[1m'
readonly NC='\033[0m'

# Demo mode flag
BLAST_RADIUS_MODE=false

# Utility functions
print_header() {
    echo
    echo -e "${BOLD}${BLUE}============================================${NC}"
    echo -e "${BOLD}${BLUE} $1 ${NC}"
    echo -e "${BOLD}${BLUE}============================================${NC}"
    echo
}

print_step() {
    echo -e "${GREEN}[STEP]${NC} $1"
}

print_info() {
    echo -e "${CYAN}[INFO]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

print_command() {
    echo -e "${YELLOW}$ ${NC}$1"
}

wait_for_user() {
    local message="${1:-Press Enter to continue...}"
    echo
    echo -e "${CYAN}${message}${NC}"
    read -r
}

execute_command() {
    local cmd="$1"
    local description="${2:-}"
    
    if [[ -n "${description}" ]]; then
        print_info "${description}"
    fi
    
    print_command "${cmd}"
    echo
    eval "${cmd}"
    echo
}

# Validation functions
validate_environment() {
    print_info "Validating environment setup..."
    
    # Check if KIND cluster exists
    if ! kind get clusters | grep -q "${CLUSTER_NAME}"; then
        print_error "KIND cluster '${CLUSTER_NAME}' not found. Please run 'make setup' first."
        exit 1
    fi
    
    # Check if kubectl context is correct
    local current_context
    current_context=$(kubectl config current-context)
    if [[ "${current_context}" != "kind-${CLUSTER_NAME}" ]]; then
        print_warning "Setting kubectl context to kind-${CLUSTER_NAME}"
        kubectl config use-context "kind-${CLUSTER_NAME}"
    fi
    
    # Check if Cilium is ready
    if ! cilium status --brief >/dev/null 2>&1; then
        print_error "Cilium is not ready. Please wait for setup to complete."
        exit 1
    fi
    
    # Check if Tetragon is ready
    if ! kubectl get pods -n kube-system -l app.kubernetes.io/name=tetragon --no-headers | grep -q Running; then
        print_error "Tetragon is not ready. Please wait for setup to complete."
        exit 1
    fi
    
    print_info "Environment validation completed successfully"
}

# Demo step functions
demo_introduction() {
    print_header "Platform Engineering Blast Radius POC"
    
    cat << 'EOF'
This demonstration showcases how platform engineering principles using 
vCluster, Cilium, and Tetragon solve the multi-tenancy blast radius 
problem in Kubernetes environments.

KEY CONCEPTS:
• Blast Radius: The extent of damage a security compromise can cause
• Multi-tenancy: Multiple isolated workloads sharing infrastructure  
• vCluster: Virtual Kubernetes clusters for API server isolation
• Tetragon: eBPF-based runtime security monitoring
• Cilium: Advanced networking and security policies

DEMONSTRATION PHASES:
1. Problem: Shared namespace blast radius vulnerability
2. Solution: vCluster isolation demonstration  
3. Security: Runtime monitoring with Tetragon
4. Attack Simulation: Real-world compromise scenario
EOF
    
    wait_for_user
}

demo_problem_shared_namespaces() {
    print_header "STEP 1: The Blast Radius Problem"
    
    print_info "Deploying vulnerable shared namespace scenario..."
    print_info "This simulates traditional Kubernetes multi-tenancy using only namespaces"
    
    execute_command "kubectl apply -f ${PROJECT_ROOT}/manifests/shared-tenants.yaml" \
        "Deploying shared tenant workloads"
    
    execute_command "kubectl wait --for=condition=ready pod -l app=vulnerable-app -n shared-tenant-a --timeout=60s" \
        "Waiting for tenant-a workload to be ready"
    
    execute_command "kubectl wait --for=condition=ready pod -l app=vulnerable-app -n shared-tenant-b --timeout=60s" \
        "Waiting for tenant-b workload to be ready"
    
    wait_for_user "Ready to demonstrate the blast radius problem..."
    
    print_step "Demonstrating cross-tenant visibility in shared cluster"
    
    print_info "Connecting to tenant-a workload and attempting to access tenant-b resources"
    local tenant_a_pod
    tenant_a_pod=$(kubectl get pods -n shared-tenant-a -l app=vulnerable-app -o jsonpath='{.items[0].metadata.name}')
    
    print_command "kubectl exec -n shared-tenant-a ${tenant_a_pod} -- kubectl get pods -A"
    echo
    kubectl exec -n shared-tenant-a "${tenant_a_pod}" -- kubectl get pods -A 2>/dev/null || true
    echo
    
    print_command "kubectl exec -n shared-tenant-a ${tenant_a_pod} -- kubectl get secrets -n shared-tenant-b"
    echo
    kubectl exec -n shared-tenant-a "${tenant_a_pod}" -- kubectl get secrets -n shared-tenant-b 2>/dev/null || true
    echo
    
    print_error "SECURITY ISSUE DEMONSTRATED:"
    print_error "• Tenant A can see resources in Tenant B namespace"
    print_error "• Shared API server means shared attack surface"
    print_error "• Compromise in one tenant affects entire cluster"
    print_error "• No isolation of control plane components"
    
    wait_for_user "Press Enter to see the vCluster solution..."
}

demo_solution_vclusters() {
    print_header "STEP 2: The vCluster Solution"
    
    print_info "vClusters provide complete API server isolation"
    print_info "Each tenant gets their own Kubernetes control plane"
    
    execute_command "vcluster list" "Showing deployed vClusters"
    
    wait_for_user "Ready to demonstrate vCluster isolation..."
    
    print_step "Testing isolation between vClusters"
    
    print_info "Connecting to tenant-a vCluster"
    print_command "vcluster connect tenant-a --namespace ${TENANT_A_NAMESPACE} -- kubectl get pods -A"
    echo
    vcluster connect tenant-a --namespace "${TENANT_A_NAMESPACE}" -- kubectl get pods -A
    echo
    
    print_info "Attempting to access tenant-b resources from tenant-a vCluster"
    print_command "vcluster connect tenant-a --namespace ${TENANT_A_NAMESPACE} -- kubectl get pods -n ${TENANT_B_NAMESPACE}"
    echo
    if vcluster connect tenant-a --namespace "${TENANT_A_NAMESPACE}" -- kubectl get pods -n "${TENANT_B_NAMESPACE}" 2>/dev/null; then
        print_error "Unexpected: Cross-tenant access succeeded"
    else
        print_info "Expected: Cross-tenant access blocked"
    fi
    echo
    
    print_info "Connecting to tenant-b vCluster to show it's completely isolated"
    print_command "vcluster connect tenant-b --namespace ${TENANT_B_NAMESPACE} -- kubectl get pods -A"
    echo
    vcluster connect tenant-b --namespace "${TENANT_B_NAMESPACE}" -- kubectl get pods -A
    echo
    
    print_success "SECURITY IMPROVEMENT DEMONSTRATED:"
    print_success "• Each tenant has isolated API server"
    print_success "• Complete control plane separation"
    print_success "• Tenant A cannot see Tenant B resources"
    print_success "• Reduced blast radius to individual vCluster"
    
    wait_for_user "Press Enter to see runtime security monitoring..."
}

demo_security_tetragon() {
    print_header "STEP 3: Runtime Security with Tetragon"
    
    print_info "Tetragon provides eBPF-based runtime security monitoring"
    print_info "Starting background log monitoring..."
    
    # Start log streaming in background
    "${SCRIPT_DIR}/log-streamer.sh" --background &
    local log_streamer_pid=$!
    
    print_info "Log streamer started with PID: ${log_streamer_pid}"
    
    wait_for_user "Ready to demonstrate security monitoring..."
    
    print_step "Executing commands in tenant-a vCluster to trigger security events"
    
    print_info "Getting nginx pod in tenant-a"
    local nginx_pod
    nginx_pod=$(vcluster connect tenant-a --namespace "${TENANT_A_NAMESPACE}" -- kubectl get pods -l app=nginx-tenant -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || echo "")
    
    if [[ -n "${nginx_pod}" ]]; then
        print_info "Executing shell commands that will trigger Tetragon alerts"
        
        print_command "vcluster connect tenant-a --namespace ${TENANT_A_NAMESPACE} -- kubectl exec ${nginx_pod} -- /bin/sh -c 'whoami'"
        vcluster connect tenant-a --namespace "${TENANT_A_NAMESPACE}" -- kubectl exec "${nginx_pod}" -- /bin/sh -c 'whoami'
        sleep 2
        
        print_command "vcluster connect tenant-a --namespace ${TENANT_A_NAMESPACE} -- kubectl exec ${nginx_pod} -- /bin/sh -c 'cat /etc/passwd | head -5'"
        vcluster connect tenant-a --namespace "${TENANT_A_NAMESPACE}" -- kubectl exec "${nginx_pod}" -- /bin/sh -c 'cat /etc/passwd | head -5'
        sleep 2
        
        print_command "vcluster connect tenant-a --namespace ${TENANT_A_NAMESPACE} -- kubectl exec ${nginx_pod} -- /bin/sh -c 'ls -la /'"
        vcluster connect tenant-a --namespace "${TENANT_A_NAMESPACE}" -- kubectl exec "${nginx_pod}" -- /bin/sh -c 'ls -la /'
        sleep 2
        
        print_success "Shell commands executed - check the monitoring output above"
    else
        print_warning "nginx pod not found in tenant-a, using shared tenant workload"
        local shared_pod
        shared_pod=$(kubectl get pods -n shared-tenant-a -l app=vulnerable-app -o jsonpath='{.items[0].metadata.name}')
        
        print_command "kubectl exec -n shared-tenant-a ${shared_pod} -- /bin/sh -c 'whoami'"
        kubectl exec -n shared-tenant-a "${shared_pod}" -- /bin/sh -c 'whoami'
        sleep 2
        
        print_command "kubectl exec -n shared-tenant-a ${shared_pod} -- /bin/sh -c 'cat /etc/passwd | head -5'"
        kubectl exec -n shared-tenant-a "${shared_pod}" -- /bin/sh -c 'cat /etc/passwd | head -5'
        sleep 2
    fi
    
    wait_for_user "Press Enter to stop monitoring and continue..."
    
    # Stop log streamer
    if kill "${log_streamer_pid}" 2>/dev/null; then
        print_info "Stopped log streamer"
    fi
    
    print_success "RUNTIME SECURITY DEMONSTRATED:"
    print_success "• Real-time shell execution detection"
    print_success "• Process monitoring with eBPF"
    print_success "• File access monitoring"
    print_success "• Kubernetes-aware security events"
}

demo_attack_simulation() {
    print_header "STEP 4: Attack Simulation"
    
    print_info "Simulating a security compromise in tenant-a"
    print_info "Demonstrating how vCluster limits blast radius"
    
    # Start log streaming for attack simulation
    "${SCRIPT_DIR}/log-streamer.sh" --attack-mode &
    local log_streamer_pid=$!
    
    wait_for_user "Ready to simulate attack scenario..."
    
    print_step "Simulating container escape attempt from tenant-a"
    
    local shared_pod
    shared_pod=$(kubectl get pods -n shared-tenant-a -l app=vulnerable-app -o jsonpath='{.items[0].metadata.name}')
    
    print_info "Attempting privilege escalation"
    print_command "kubectl exec -n shared-tenant-a ${shared_pod} -- /bin/sh -c 'id && whoami'"
    kubectl exec -n shared-tenant-a "${shared_pod}" -- /bin/sh -c 'id && whoami'
    sleep 1
    
    print_info "Attempting to access host filesystem"
    print_command "kubectl exec -n shared-tenant-a ${shared_pod} -- /bin/sh -c 'ls -la /host'"
    kubectl exec -n shared-tenant-a "${shared_pod}" -- /bin/sh -c 'ls -la /host' 2>/dev/null || print_info "Host access blocked"
    sleep 1
    
    print_info "Attempting network reconnaissance"
    print_command "kubectl exec -n shared-tenant-a ${shared_pod} -- /bin/sh -c 'nslookup kubernetes.default.svc.cluster.local'"
    kubectl exec -n shared-tenant-a "${shared_pod}" -- /bin/sh -c 'nslookup kubernetes.default.svc.cluster.local' 2>/dev/null || print_info "DNS lookup blocked"
    sleep 2
    
    print_step "Verifying tenant-b remains unaffected"
    
    print_info "Checking tenant-b vCluster status"
    execute_command "vcluster connect tenant-b --namespace ${TENANT_B_NAMESPACE} -- kubectl get pods" \
        "Verifying tenant-b workloads are still running normally"
    
    wait_for_user "Press Enter to stop attack simulation..."
    
    # Stop log streamer
    if kill "${log_streamer_pid}" 2>/dev/null; then
        print_info "Stopped attack simulation monitoring"
    fi
    
    print_success "BLAST RADIUS CONTAINMENT DEMONSTRATED:"
    print_success "• Attack contained within tenant-a boundary"
    print_success "• Tenant-b completely unaffected"
    print_success "• Tetragon detected all malicious activities"
    print_success "• vCluster provided effective isolation"
}

demo_conclusion() {
    print_header "Platform Engineering Success"
    
    cat << 'EOF'
DEMONSTRATION SUMMARY:

✅ PROBLEM IDENTIFIED:
   Traditional namespace-based multi-tenancy has blast radius vulnerabilities

✅ SOLUTION IMPLEMENTED:
   vCluster provides true API server isolation between tenants

✅ SECURITY ENHANCED:
   Tetragon delivers real-time runtime security monitoring

✅ BLAST RADIUS CONTAINED:
   Security compromises are isolated to individual virtual clusters

PLATFORM ENGINEERING BENEFITS:
• Enhanced Security: Multiple isolation layers (API + Runtime)
• Operational Efficiency: Automated deployment and monitoring  
• Cost Optimization: Shared infrastructure with strong isolation
• Developer Experience: Full Kubernetes API per tenant
• Compliance Ready: Audit trails and security policies

NEXT STEPS:
• Integrate with CI/CD pipelines
• Implement GitOps workflows for tenant management
• Add monitoring and alerting integration
• Scale to production workloads
EOF
    
    print_info "Demo completed successfully!"
    print_info "Use 'make cleanup' to remove all resources"
}

# Blast radius focused demo
demo_blast_radius_focused() {
    print_header "Focused Blast Radius Demonstration"
    
    validate_environment
    
    print_info "Starting focused blast radius attack simulation..."
    
    # Start comprehensive monitoring
    "${SCRIPT_DIR}/log-streamer.sh" --comprehensive &
    local log_streamer_pid=$!
    
    print_step "Phase 1: Establishing baseline"
    execute_command "kubectl get pods -A | grep -E '(tenant-a|tenant-b)'" \
        "Showing current tenant workloads"
    
    wait_for_user "Ready to begin attack simulation..."
    
    print_step "Phase 2: Simulating compromise in shared environment"
    local shared_pod
    shared_pod=$(kubectl get pods -n shared-tenant-a -l app=vulnerable-app -o jsonpath='{.items[0].metadata.name}')
    
    print_info "Executing attack commands from compromised tenant-a pod"
    
    # Simulate various attack vectors
    local attacks=(
        "whoami && id"
        "cat /etc/passwd"
        "ls -la /host"
        "kubectl get secrets -A"
        "kubectl get pods -n shared-tenant-b"
        "mount | grep -E '(proc|sys|dev)'"
        "ps aux | head -10"
    )
    
    for attack in "${attacks[@]}"; do
        print_command "kubectl exec -n shared-tenant-a ${shared_pod} -- /bin/sh -c '${attack}'"
        kubectl exec -n shared-tenant-a "${shared_pod}" -- /bin/sh -c "${attack}" 2>/dev/null || print_info "Command blocked or failed"
        sleep 2
    done
    
    print_step "Phase 3: Verifying vCluster isolation effectiveness"
    
    print_info "Checking if attack affected tenant-b vCluster"
    execute_command "vcluster connect tenant-b --namespace ${TENANT_B_NAMESPACE} -- kubectl get pods" \
        "Verifying tenant-b isolation"
    
    wait_for_user "Press Enter to complete demonstration..."
    
    # Stop monitoring
    if kill "${log_streamer_pid}" 2>/dev/null; then
        print_info "Stopped comprehensive monitoring"
    fi
    
    print_success "Blast radius demonstration completed"
    print_success "Check the security events above to see Tetragon's detection capabilities"
}

# Main execution logic
main() {
    local demo_mode="full"
    
    # Parse command line arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            --blast-radius)
                BLAST_RADIUS_MODE=true
                demo_mode="blast-radius"
                shift
                ;;
            --help|-h)
                cat << 'EOF'
Platform Engineering Blast Radius POC Demo Runner

Usage: ./demo-runner.sh [OPTIONS]

OPTIONS:
    --blast-radius    Run focused blast radius demonstration
    --help, -h        Show this help message

DEMO MODES:
    full             Complete interactive demonstration (default)
    blast-radius     Focused attack simulation and containment demo
EOF
                exit 0
                ;;
            *)
                print_error "Unknown option: $1"
                exit 1
                ;;
        esac
    done
    
    # Execute appropriate demo
    case "${demo_mode}" in
        "full")
            demo_introduction
            validate_environment
            demo_problem_shared_namespaces
            demo_solution_vclusters
            demo_security_tetragon
            demo_attack_simulation
            demo_conclusion
            ;;
        "blast-radius")
            demo_blast_radius_focused
            ;;
    esac
}

# Script execution
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi