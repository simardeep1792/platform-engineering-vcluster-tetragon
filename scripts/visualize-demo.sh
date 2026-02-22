#!/bin/bash

set -euo pipefail

# Configuration variables
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly CLUSTER_NAME="blast-radius-poc"
readonly TENANT_A_NAMESPACE="tenant-a"
readonly TENANT_B_NAMESPACE="tenant-b"

# Utility functions
print_header() {
    echo
    echo "============================================"
    echo " $1 "
    echo "============================================"
    echo
}

print_step() {
    echo "[STEP] $1"
}

print_info() {
    echo "[INFO] $1"
}

wait_for_user() {
    local message="${1:-Press Enter to continue...}"
    echo
    echo "${message}"
    read -r
}

# Start Hubble UI for network visualization
start_hubble_ui() {
    print_header "Starting Cilium Hubble UI"

    print_info "Forwarding Hubble UI to http://localhost:12000"
    kubectl port-forward -n kube-system svc/hubble-ui 12000:80 &
    local hubble_pid=$!

    print_info "Hubble UI will be available at: http://localhost:12000"
    echo "PID: ${hubble_pid}"

    sleep 3
    print_info "Opening browser to Hubble UI..."

    # Try to open browser (works on macOS and many Linux systems)
    if command -v open >/dev/null 2>&1; then
        open "http://localhost:12000" 2>/dev/null || true
    elif command -v xdg-open >/dev/null 2>&1; then
        xdg-open "http://localhost:12000" 2>/dev/null || true
    else
        print_info "Please manually open http://localhost:12000 in your browser"
    fi

    wait_for_user "Press Enter once Hubble UI is loaded in your browser..."
}

# Show vCluster topology
show_vcluster_topology() {
    print_header "vCluster Topology Visualization"

    print_step "1. Host Cluster View"
    print_info "These are the actual pods running on the host cluster:"
    echo
    kubectl get pods -A --field-selector=metadata.namespace!=kube-system,metadata.namespace!=kube-public,metadata.namespace!=local-path-storage -o wide
    echo

    print_step "2. Tenant-A vCluster View"
    print_info "This is what tenant-a sees (isolated view):"
    echo
    vcluster connect tenant-a --namespace "${TENANT_A_NAMESPACE}" -- kubectl get pods -A -o wide
    echo

    print_step "3. Tenant-B vCluster View"
    print_info "This is what tenant-b sees (completely separate):"
    echo
    vcluster connect tenant-b --namespace "${TENANT_B_NAMESPACE}" -- kubectl get pods -A -o wide
    echo

    print_info "Notice how each tenant sees only their own resources"
    wait_for_user
}

# Demonstrate network flow visualization
demo_network_flows() {
    print_header "Network Flow Demonstration"

    print_info "We'll generate network traffic and visualize it in Hubble UI"
    print_info "Keep Hubble UI open in your browser to see real-time flows"

    wait_for_user "Ready to generate network traffic..."

    print_step "1. Shared Namespace Traffic (Visible Cross-Tenant)"

    # Get shared tenant pods
    local shared_pod_a shared_pod_b
    shared_pod_a=$(kubectl get pods -n shared-tenant-a -l app=vulnerable-app -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || echo "")
    shared_pod_b=$(kubectl get pods -n shared-tenant-b -l app=vulnerable-app -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || echo "")

    if [[ -n "${shared_pod_a}" && -n "${shared_pod_b}" ]]; then
        print_info "Generating traffic between shared tenant pods..."

        # Generate some network traffic
        kubectl exec -n shared-tenant-a "${shared_pod_a}" -- ping -c 3 google.com &
        kubectl exec -n shared-tenant-b "${shared_pod_b}" -- ping -c 3 google.com &

        # Try to connect between shared tenants (should work - showing the problem)
        kubectl exec -n shared-tenant-a "${shared_pod_a}" -- nslookup kubernetes.default.svc.cluster.local &

        wait

        print_info "Check Hubble UI - you should see traffic from both shared tenants"
        wait_for_user "Press Enter to continue to vCluster traffic..."
    fi

    print_step "2. vCluster Traffic (Isolated)"

    # Generate traffic from vClusters
    print_info "Generating traffic from tenant-a vCluster..."
    vcluster connect tenant-a --namespace "${TENANT_A_NAMESPACE}" -- kubectl run test-pod --image=busybox --rm -it --restart=Never -- ping -c 3 google.com &

    print_info "Generating traffic from tenant-b vCluster..."
    vcluster connect tenant-b --namespace "${TENANT_B_NAMESPACE}" -- kubectl run test-pod --image=busybox --rm -it --restart=Never -- ping -c 3 google.com &

    wait

    print_info "In Hubble UI, notice how vCluster traffic is isolated per namespace"
    print_info "Each tenant's traffic is contained within their respective namespaces"

    wait_for_user
}

# Show security isolation comparison
demo_security_isolation() {
    print_header "Security Isolation Comparison"

    print_step "1. Shared Namespace Security Issues"
    print_info "Demonstrating cross-tenant visibility in shared namespaces..."

    local shared_pod_a
    shared_pod_a=$(kubectl get pods -n shared-tenant-a -l app=vulnerable-app -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || echo "")

    if [[ -n "${shared_pod_a}" ]]; then
        echo
        print_info "From tenant-a pod, trying to access tenant-b resources:"
        kubectl exec -n shared-tenant-a "${shared_pod_a}" -- kubectl get pods -n shared-tenant-b 2>/dev/null || echo "Access blocked"

        print_info "Trying to list all namespaces (should succeed - security issue):"
        kubectl exec -n shared-tenant-a "${shared_pod_a}" -- kubectl get namespaces 2>/dev/null || echo "Access blocked"
        echo
    fi

    wait_for_user "Press Enter to see vCluster isolation..."

    print_step "2. vCluster Security Isolation"
    print_info "Demonstrating complete isolation in vClusters..."

    echo
    print_info "From tenant-a vCluster, trying to access tenant-b:"
    if vcluster connect tenant-a --namespace "${TENANT_A_NAMESPACE}" -- kubectl get pods -n "${TENANT_B_NAMESPACE}" 2>/dev/null; then
        echo "UNEXPECTED: Cross-tenant access succeeded"
    else
        echo "EXPECTED: Cross-tenant access blocked (tenant-b namespace doesn't exist in tenant-a's view)"
    fi

    print_info "From tenant-a vCluster, listing all visible namespaces:"
    vcluster connect tenant-a --namespace "${TENANT_A_NAMESPACE}" -- kubectl get namespaces
    echo

    print_info "Notice: tenant-a only sees its own namespaces, not tenant-b or host cluster namespaces"

    wait_for_user
}

# Create a comparison visualization
create_comparison_view() {
    print_header "Side-by-Side Comparison"

    print_info "Creating a comprehensive comparison view..."

    # Create a temporary file for comparison
    local comparison_file="/tmp/vcluster-comparison-$(date +%Y%m%d-%H%M%S).txt"

    cat > "${comparison_file}" << 'EOF'
PLATFORM ENGINEERING POC - MULTI-TENANCY COMPARISON
===================================================

TRADITIONAL SHARED NAMESPACE APPROACH:
--------------------------------------
EOF

    echo "Host Cluster Namespaces:" >> "${comparison_file}"
    kubectl get namespaces --no-headers | grep -E "(shared-tenant|default|kube)" >> "${comparison_file}" 2>/dev/null || true
    echo >> "${comparison_file}"

    echo "Shared Tenant-A Pods:" >> "${comparison_file}"
    kubectl get pods -n shared-tenant-a --no-headers 2>/dev/null >> "${comparison_file}" || echo "No pods found" >> "${comparison_file}"
    echo >> "${comparison_file}"

    echo "Shared Tenant-B Pods:" >> "${comparison_file}"
    kubectl get pods -n shared-tenant-b --no-headers 2>/dev/null >> "${comparison_file}" || echo "No pods found" >> "${comparison_file}"
    echo >> "${comparison_file}"

    cat >> "${comparison_file}" << 'EOF'

VCLUSTER ISOLATION APPROACH:
----------------------------
EOF

    echo "vCluster List:" >> "${comparison_file}"
    vcluster list --output plain 2>/dev/null >> "${comparison_file}" || echo "No vClusters found" >> "${comparison_file}"
    echo >> "${comparison_file}"

    echo "Tenant-A vCluster View (Isolated):" >> "${comparison_file}"
    vcluster connect tenant-a --namespace "${TENANT_A_NAMESPACE}" -- kubectl get pods -A --no-headers 2>/dev/null >> "${comparison_file}" || echo "No access" >> "${comparison_file}"
    echo >> "${comparison_file}"

    echo "Tenant-B vCluster View (Isolated):" >> "${comparison_file}"
    vcluster connect tenant-b --namespace "${TENANT_B_NAMESPACE}" -- kubectl get pods -A --no-headers 2>/dev/null >> "${comparison_file}" || echo "No access" >> "${comparison_file}"
    echo >> "${comparison_file}"

    cat >> "${comparison_file}" << 'EOF'

SECURITY IMPLICATIONS:
---------------------
Shared Namespace:
- Cross-tenant visibility: HIGH RISK
- API server shared: VULNERABLE
- Blast radius: ENTIRE CLUSTER

vCluster Isolation:
- Cross-tenant visibility: BLOCKED
- API server isolated: SECURE
- Blast radius: SINGLE TENANT

NETWORK ISOLATION:
-----------------
Check Hubble UI at http://localhost:12000 to see:
- Shared namespace traffic mixing
- vCluster traffic isolation per namespace
- Network policy enforcement

EOF

    print_info "Comparison report saved to: ${comparison_file}"

    # Display the comparison
    cat "${comparison_file}"

    print_info "This file contains a comprehensive comparison of both approaches"
    wait_for_user
}

# Cleanup function
cleanup() {
    print_info "Stopping Hubble UI port-forward..."
    pkill -f "kubectl port-forward.*hubble-ui" 2>/dev/null || true
}

trap cleanup EXIT

# Main demo function
main() {
    print_header "Platform Engineering Visualization Demo"

    print_info "This demo will show you:"
    print_info "1. Cilium Hubble UI for network visualization"
    print_info "2. vCluster topology and isolation"
    print_info "3. Network flow patterns"
    print_info "4. Security isolation comparison"

    wait_for_user "Press Enter to start the visualization demo..."

    # Start Hubble UI
    start_hubble_ui

    # Show topology
    show_vcluster_topology

    # Demo network flows
    demo_network_flows

    # Show security isolation
    demo_security_isolation

    # Create comparison
    create_comparison_view

    print_header "Demo Complete"
    print_info "Key Visualizations:"
    print_info "• Hubble UI: http://localhost:12000 (network flows)"
    print_info "• vCluster isolation: Complete API separation"
    print_info "• Network segmentation: Per-tenant isolation"
    print_info "• Security containment: Blast radius limitation"

    print_info "Keep Hubble UI open to continue monitoring network flows"
    print_info "Press Ctrl+C to stop all port-forwards and exit"

    # Keep running until user stops
    while true; do
        sleep 5
    done
}

# Script execution
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
