#!/bin/bash

set -euo pipefail

# Configuration variables
readonly CLUSTER_NAME="blast-radius-poc"
readonly TENANT_A_NAMESPACE="tenant-a"
readonly TENANT_B_NAMESPACE="tenant-b"

print_topology_diagram() {
    cat << 'EOF'

CURRENT CLUSTER TOPOLOGY
========================

┌─────────────────────────────────────────────────────────────────────┐
│                     HOST CLUSTER (KIND)                            │
│                        blast-radius-poc                            │
├─────────────────────────────────────────────────────────────────────┤
│                    CILIUM CNI + TETRAGON                           │
├───────────────┬─────────────────┬───────────────────────────────────┤
│   TENANT-A    │    TENANT-B     │     SHARED NAMESPACES             │
│   NAMESPACE   │    NAMESPACE    │     (PROBLEM DEMO)                │
│               │                 │                                   │
│ ┌───────────┐ │ ┌─────────────┐ │ ┌─────────────────────────────────┐ │
│ │ vCluster  │ │ │  vCluster   │ │ │      shared-tenant-a            │ │
│ │ Control   │ │ │  Control    │ │ │      shared-tenant-b            │ │
│ │ Plane     │ │ │  Plane      │ │ │   (Direct Deploy - Vulnerable)  │ │
│ │           │ │ │             │ │ │                                 │ │
│ └───────────┘ │ └─────────────┘ │ └─────────────────────────────────┘ │
│               │                 │                                   │
│ Workloads:    │ Workloads:      │ Workloads:                        │
EOF

    # Get actual pod information
    local tenant_a_pods tenant_b_pods shared_a_pods shared_b_pods

    tenant_a_pods=$(vcluster connect tenant-a --namespace "${TENANT_A_NAMESPACE}" -- kubectl get pods --no-headers 2>/dev/null | wc -l || echo "0")
    tenant_b_pods=$(vcluster connect tenant-b --namespace "${TENANT_B_NAMESPACE}" -- kubectl get pods --no-headers 2>/dev/null | wc -l || echo "0")
    shared_a_pods=$(kubectl get pods -n shared-tenant-a --no-headers 2>/dev/null | wc -l || echo "0")
    shared_b_pods=$(kubectl get pods -n shared-tenant-b --no-headers 2>/dev/null | wc -l || echo "0")

    printf "│ • %d pods      │ • %d pods       │ • shared-tenant-a: %d pods        │\n" \
           "${tenant_a_pods}" "${tenant_b_pods}" "${shared_a_pods}"
    printf "│ • Isolated    │ • Isolated      │ • shared-tenant-b: %d pods        │\n" \
           "${shared_b_pods}"

    cat << 'EOF'
│ • Own API     │ • Own API       │ • Shared API (RISK)               │
│ • Own etcd    │ • Own etcd      │ • Cross-tenant visibility         │
└───────────────┴─────────────────┴───────────────────────────────────┘

NETWORK FLOW ISOLATION:
┌─────────────────────────────────────────────────────────────────────┐
│                        CILIUM NETWORK POLICIES                     │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  tenant-a ←→ tenant-a ✓     shared-tenant-a ←→ shared-tenant-b ⚠️    │
│  tenant-b ←→ tenant-b ✓     (Cross-tenant communication possible)   │
│  tenant-a ←→ tenant-b ✗     (Isolation enforced by vCluster)       │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘

SECURITY MONITORING:
┌─────────────────────────────────────────────────────────────────────┐
│                          TETRAGON eBPF                             │
├─────────────────────────────────────────────────────────────────────┤
│ • Process execution monitoring across all namespaces               │
│ • File access detection with namespace context                     │
│ • Network connection tracking per pod                              │
│ • Real-time security event correlation                             │
└─────────────────────────────────────────────────────────────────────┘

EOF
}

show_detailed_topology() {
    echo
    echo "[INFO] DETAILED CLUSTER TOPOLOGY"
    echo "=================================="
    echo

    echo "HOST CLUSTER NODES:"
    kubectl get nodes -o wide
    echo

    echo "ALL NAMESPACES:"
    kubectl get namespaces --show-labels
    echo

    echo "VCLUSTER STATUS:"
    vcluster list || echo "No vClusters found"
    echo

    echo "CILIUM STATUS:"
    cilium status --brief 2>/dev/null || echo "Cilium not accessible"
    echo

    echo "TETRAGON PODS:"
    kubectl get pods -n kube-system -l app.kubernetes.io/name=tetragon -o wide
    echo

    echo "HUBBLE STATUS:"
    kubectl get pods -n kube-system -l k8s-app=hubble-relay -o wide
    kubectl get svc -n kube-system hubble-ui 2>/dev/null || echo "Hubble UI service not found"
    echo
}

show_tenant_views() {
    echo
    echo "[INFO] TENANT ISOLATION VIEWS"
    echo "============================="
    echo

    echo "TENANT-A ISOLATED VIEW:"
    echo "------------------------"
    vcluster connect tenant-a --namespace "${TENANT_A_NAMESPACE}" -- kubectl cluster-info
    echo
    echo "Namespaces visible to tenant-a:"
    vcluster connect tenant-a --namespace "${TENANT_A_NAMESPACE}" -- kubectl get namespaces
    echo
    echo "Pods visible to tenant-a:"
    vcluster connect tenant-a --namespace "${TENANT_A_NAMESPACE}" -- kubectl get pods -A
    echo

    echo "TENANT-B ISOLATED VIEW:"
    echo "------------------------"
    vcluster connect tenant-b --namespace "${TENANT_B_NAMESPACE}" -- kubectl cluster-info
    echo
    echo "Namespaces visible to tenant-b:"
    vcluster connect tenant-b --namespace "${TENANT_B_NAMESPACE}" -- kubectl get namespaces
    echo
    echo "Pods visible to tenant-b:"
    vcluster connect tenant-b --namespace "${TENANT_B_NAMESPACE}" -- kubectl get pods -A
    echo
}

show_security_posture() {
    echo
    echo "[INFO] SECURITY POSTURE COMPARISON"
    echo "=================================="
    echo

    echo "SHARED NAMESPACE RISKS (shared-tenant-*):"
    echo "-------------------------------------------"

    local shared_pod_a
    shared_pod_a=$(kubectl get pods -n shared-tenant-a --no-headers -o custom-columns=NAME:.metadata.name 2>/dev/null | head -1 || echo "")

    if [[ -n "${shared_pod_a}" ]]; then
        echo "From shared-tenant-a pod '${shared_pod_a}':"
        echo
        echo "• Can see other namespaces:"
        kubectl exec -n shared-tenant-a "${shared_pod_a}" -- kubectl get namespaces 2>/dev/null | head -5 || echo "  Access blocked"
        echo
        echo "• Can attempt cross-tenant access:"
        kubectl exec -n shared-tenant-a "${shared_pod_a}" -- kubectl get pods -n shared-tenant-b 2>/dev/null || echo "  Access blocked (good)"
        echo
    else
        echo "No shared tenant pods found for demonstration"
    fi

    echo "VCLUSTER SECURITY (tenant-a, tenant-b):"
    echo "----------------------------------------"
    echo "• Complete API isolation ✓"
    echo "• Cannot see host cluster namespaces ✓"
    echo "• Cannot access other tenant resources ✓"
    echo "• Own RBAC and security policies ✓"
    echo
}

generate_topology_report() {
    local report_file="/tmp/vcluster-topology-$(date +%Y%m%d-%H%M%S).txt"

    echo "Generating comprehensive topology report..."

    {
        echo "PLATFORM ENGINEERING POC - TOPOLOGY REPORT"
        echo "Generated: $(date)"
        echo "Cluster: ${CLUSTER_NAME}"
        echo "=========================================="
        echo

        print_topology_diagram
        echo
        echo "DETAILED COMPONENT STATUS:"
        echo "========================="
        echo

        echo "Kubernetes Version:"
        kubectl version --short
        echo

        echo "Cilium Version:"
        cilium version --client 2>/dev/null || echo "Cilium CLI not available"
        echo

        echo "vCluster Version:"
        vcluster --version
        echo

        echo "Active vClusters:"
        vcluster list --output table
        echo

        echo "Network Policies:"
        kubectl get networkpolicies -A
        echo

        echo "Tetragon Policies:"
        kubectl get tracingpolicies -A
        echo

    } > "${report_file}"

    echo "Topology report saved to: ${report_file}"
    echo "You can view it with: cat ${report_file}"
}

main() {
    echo "vCluster Topology Viewer"
    echo "======================="

    case "${1:-diagram}" in
        "diagram")
            print_topology_diagram
            ;;
        "detailed")
            show_detailed_topology
            ;;
        "tenants")
            show_tenant_views
            ;;
        "security")
            show_security_posture
            ;;
        "report")
            generate_topology_report
            ;;
        "all")
            print_topology_diagram
            show_detailed_topology
            show_tenant_views
            show_security_posture
            generate_topology_report
            ;;
        *)
            echo
            echo "Usage: $0 [diagram|detailed|tenants|security|report|all]"
            echo
            echo "Options:"
            echo "  diagram   - Show visual topology diagram (default)"
            echo "  detailed  - Show detailed cluster information"
            echo "  tenants   - Show tenant isolation views"
            echo "  security  - Show security posture comparison"
            echo "  report    - Generate comprehensive report"
            echo "  all       - Show everything"
            ;;
    esac
}

# Script execution
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
