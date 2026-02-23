# Platform Engineering Blast Radius POC

A comprehensive proof-of-concept demonstrating how platform engineering principles using vCluster, Cilium, and Tetragon solve the multi-tenancy blast radius problem in Kubernetes environments.

## Executive Summary

Traditional Kubernetes multi-tenancy using namespaces alone creates significant security risks. When one tenant is compromised, the blast radius can extend across the entire cluster due to shared control plane components. This POC demonstrates a robust platform engineering solution that provides:

- **API Server Isolation**: vCluster provides each tenant with their own Kubernetes control plane
- **Runtime Security**: Tetragon delivers eBPF-based real-time security monitoring
- **Network Segmentation**: Cilium enables advanced networking policies and observability
- **Operational Efficiency**: Automated deployment and management through infrastructure as code

## Architecture Overview

![Architecture Diagram](Archi-image.png)

```
┌─────────────────────────────────────────────────────────────┐
│                     HOST CLUSTER (KIND)                     │
├─────────────────────────────────────────────────────────────┤
│                 Cilium CNI + Tetragon                      │
├─────────────────┬─────────────────┬─────────────────────────┤
│   TENANT-A      │    TENANT-B     │    SHARED (PROBLEM)     │
│   NAMESPACE     │    NAMESPACE    │    NAMESPACES           │
│                 │                 │                         │
│ ┌─────────────┐ │ ┌─────────────┐ │ ┌─────────────────────┐ │
│ │   vCluster  │ │ │   vCluster  │ │ │   Direct Deploy     │ │
│ │    API      │ │ │    API      │ │ │   (Vulnerable)      │ │
│ │   Server    │ │ │   Server    │ │ │                     │ │
│ └─────────────┘ │ └─────────────┘ │ └─────────────────────┘ │
│                 │                 │                         │
│ ┌─────────────┐ │ ┌─────────────┐ │ ┌─────────────────────┐ │
│ │  Nginx Pod  │ │ │  Nginx Pod  │ │ │  Vulnerable Pods    │ │
│ └─────────────┘ │ └─────────────┘ │ └─────────────────────┘ │
└─────────────────┴─────────────────┴─────────────────────────┘
```

## The Blast Radius Problem

### Traditional Multi-Tenancy Issues

1. **Shared API Server**: All tenants access the same Kubernetes API server
2. **Privilege Escalation**: Compromise in one tenant can affect others
3. **Resource Visibility**: Tenants can potentially access other tenant resources
4. **Control Plane Vulnerability**: Single point of failure affects all workloads
5. **Compliance Challenges**: Audit trails are mixed across tenants

### Real-World Impact

- **Security Breaches**: Container escape affects entire cluster
- **Operational Risk**: Resource exhaustion impacts all tenants
- **Compliance Violations**: Data isolation requirements not met
- **Performance Impact**: Noisy neighbors affect cluster stability

## Solution Components

### vCluster - Virtual Kubernetes Clusters

vCluster creates fully functional virtual Kubernetes clusters that run inside namespaces of a host cluster, providing:

- **Complete API Isolation**: Each tenant has their own Kubernetes API server
- **Resource Isolation**: Tenants cannot see or access other tenant resources
- **Networking Isolation**: Virtual clusters have their own network policies
- **Cost Efficiency**: Shared infrastructure with strong isolation boundaries

### Cilium - Advanced Networking and Security

Cilium provides eBPF-based networking, observability, and security:

- **Network Policies**: Advanced Layer 3/4 and Layer 7 traffic filtering
- **Service Mesh**: Optional service-to-service communication security
- **Observability**: Deep network flow visibility with Hubble
- **Performance**: Efficient eBPF data plane for minimal overhead

### Tetragon - Runtime Security Monitoring

Tetragon delivers kernel-level runtime security observability:

- **Process Monitoring**: Real-time process execution detection
- **File Access Control**: Monitoring and blocking of sensitive file access
- **System Call Filtering**: Detection of malicious system call patterns
- **Kubernetes Integration**: Pod and namespace-aware security policies

## Prerequisites

### System Requirements

- **Operating System**: macOS (Intel/Apple Silicon) or Linux
- **Memory**: Minimum 8GB RAM (16GB recommended)
- **CPU**: Minimum 4 cores (8 cores recommended)
- **Storage**: 20GB available disk space
- **Network**: Internet access for downloading container images

### Required Tools

The setup process will automatically install missing tools, but you can install them manually:

```bash
# macOS with Homebrew
brew install kind kubectl helm cilium-cli docker

# Manual vCluster installation
curl -L -o vcluster "https://github.com/loft-sh/vcluster/releases/latest/download/vcluster-darwin-amd64"
chmod +x vcluster && sudo mv vcluster /usr/local/bin/
```

## Quick Start

### 1. Environment Setup

```bash
# Clone and navigate to the POC directory
cd kind-poc

# Run complete environment setup
make setup
```

This command will:
- Validate and install required tools
- Create a KIND cluster with 3 nodes
- Install Cilium CNI with eBPF capabilities  
- Deploy Tetragon runtime security monitoring
- Create two isolated vClusters for tenants
- Deploy nginx workloads in each vCluster
- Apply Tetragon security policies

### 2. Run Interactive Demonstration

```bash
# Full interactive demo showing problem and solution
make demo
```

### 3. Visualize Network Flows and Topology

```bash
# Launch Hubble UI and comprehensive visualization
make visualize

# Display architecture topology diagrams
make topology
```

### 4. Monitor Security Events

```bash
# Stream real-time Tetragon security events
make watch
```

### 5. Blast Radius Simulation

```bash
# Focused demonstration of attack containment
make blast-demo
```

### 6. Cleanup

```bash
# Remove all resources
make cleanup
```

## Detailed Usage

### Available Make Targets

| Target | Description |
|--------|-------------|
| `make help` | Display all available commands |
| `make setup` | Complete environment setup |
| `make demo` | Interactive step-by-step demonstration |
| `make blast-demo` | Focused blast radius attack simulation |
| `make visualize` | Launch Hubble UI and network flow visualization |
| `make topology` | Display vCluster architecture diagrams |
| `make watch` | Stream real-time security events |
| `make status` | Show cluster and component status |
| `make logs` | Display recent component logs |
| `make validate` | Validate configuration files |
| `make debug` | Show debug information |
| `make cleanup` | Remove all resources |

### Manual Operations

#### Connecting to vClusters

```bash
# Connect to tenant-a vCluster
vcluster connect tenant-a --namespace tenant-a

# In a new terminal, operate on tenant-a
kubectl get pods

# Disconnect (in the vcluster terminal)
exit
```

#### Monitoring Specific Events

```bash
# Monitor shell execution events only
./scripts/log-streamer.sh --filter shell

# Monitor file access events only  
./scripts/log-streamer.sh --filter file

# Show recent events without streaming
./scripts/log-streamer.sh --recent
```

#### Topology and Visualization Commands

```bash
# Show architecture diagrams with real data
./scripts/topology-viewer.sh diagram

# Display detailed cluster topology
./scripts/topology-viewer.sh detailed

# Show tenant isolation views
./scripts/topology-viewer.sh tenants

# Compare security postures
./scripts/topology-viewer.sh security

# Generate comprehensive topology report
./scripts/topology-viewer.sh report
```

#### Manual Attack Simulation

```bash
# Get vulnerable pod in shared environment
POD=$(kubectl get pods -n shared-tenant-a -l app=vulnerable-app -o jsonpath='{.items[0].metadata.name}')

# Execute shell commands (triggers Tetragon alerts)
kubectl exec -n shared-tenant-a $POD -- /bin/sh -c 'whoami'
kubectl exec -n shared-tenant-a $POD -- /bin/sh -c 'cat /etc/passwd'
kubectl exec -n shared-tenant-a $POD -- /bin/sh -c 'ls -la /host'
```

## Demonstration Scenarios

### Scenario 1: Network Flow Visualization

**Objective**: Visualize network isolation using Cilium Hubble UI

**Command**: `make visualize`

**What it shows**:
- Real-time network traffic flows between pods
- Namespace-based traffic isolation
- Cross-tenant communication blocking
- Network policy enforcement

### Scenario 2: Architecture Comparison

**Objective**: Compare shared namespace vs vCluster approaches

**Command**: `make topology`

**What it shows**:
- Visual ASCII diagrams of cluster architecture
- Pod distribution across namespaces
- API server isolation boundaries
- Security risk differences

### Scenario 3: Tenant Isolation Verification

**Objective**: Prove complete API isolation between tenants

**Commands**: `./scripts/topology-viewer.sh tenants`

**What it shows**:
- Each tenant's isolated view of the cluster
- Namespace visibility per tenant
- Resource access boundaries
- API server separation

## Security Policies

### Tetragon TracingPolicies

The POC includes three comprehensive security policies:

#### 1. Shell Execution Detection (`shell-execution-detection`)
- Monitors execution of shell binaries (`/bin/sh`, `/bin/bash`, etc.)
- Detects `execve` system calls for shell processes
- Tracks sensitive file access (`/etc/passwd`, `/etc/shadow`)
- Monitors network connections for lateral movement

#### 2. Container Runtime Monitoring (`container-runtime-monitoring`)
- Detects mount operations that could indicate container escape
- Monitors capability changes (`CAP_SYS_ADMIN`, `CAP_SETUID`, etc.)
- Tracks privileged operations

#### 3. Network Security Monitoring (`network-security-monitoring`)
- Monitors DNS queries for data exfiltration detection
- Tracks outbound connections on suspicious ports
- Detects potential lateral movement attempts

### Policy Customization

Policies can be customized by editing `policies/shell-detection-policy.yaml`:

```yaml
# Add custom file monitoring
- call: "security_file_open"
  selectors:
  - matchArgs:
    - index: 0
      operator: "In"
      values:
      - "/custom/sensitive/path"
```

## Troubleshooting

### Common Issues

#### KIND Cluster Creation Fails

```bash
# Check Docker is running
docker info

# Recreate cluster with verbose logging
kind delete cluster --name blast-radius-poc
kind create cluster --config kind-config.yaml --name blast-radius-poc -v 1
```

#### Cilium Installation Issues

```bash
# Check cluster nodes are ready
kubectl get nodes

# Manually install Cilium
cilium install --set kubeProxyReplacement=true

# Verify Cilium status
cilium status --wait
```

#### vCluster Connection Problems

```bash
# List available vClusters
vcluster list

# Delete and recreate problematic vCluster
vcluster delete tenant-a --namespace tenant-a
vcluster create tenant-a --namespace tenant-a
```

#### Tetragon Not Receiving Events

```bash
# Check Tetragon pod status
kubectl get pods -n kube-system -l app.kubernetes.io/name=tetragon

# View Tetragon logs
kubectl logs -n kube-system -l app.kubernetes.io/name=tetragon

# Verify policies are applied
kubectl get tracingpolicies -A
```

### Debug Commands

```bash
# Show all POC resources
kubectl get all -A | grep -E "(tenant|shared|tetragon|cilium)"

# Check resource utilization
kubectl top nodes
kubectl top pods -A

# Validate networking
cilium connectivity test --test-concurrency 1
```

### Log Files

- **Setup logs**: `/tmp/blast-radius-poc-setup.log`
- **Tetragon events**: `/tmp/tetragon-events-*.log`
- **Topology reports**: `/tmp/vcluster-topology-*.txt`
- **Comparison reports**: `/tmp/vcluster-comparison-*.txt`
- **Component logs**: `kubectl logs -n kube-system -l <component-selector>`

## Architecture Decisions

### Why vCluster?

1. **True Isolation**: Complete API server separation
2. **Cost Effective**: Shared infrastructure with strong boundaries
3. **Operational Simplicity**: Standard Kubernetes tooling works
4. **Scalability**: Lightweight virtual clusters

### Why Cilium?

1. **eBPF Performance**: Minimal overhead networking
2. **Advanced Policies**: Layer 7 traffic filtering
3. **Observability**: Comprehensive network visibility
4. **Kubernetes Native**: CRD-based configuration

### Why Tetragon?

1. **Kernel Integration**: Deepest system visibility
2. **Real-time Detection**: Immediate threat response
3. **Kubernetes Aware**: Pod and namespace context
4. **Low Overhead**: Efficient eBPF implementation

## Performance Considerations

### Resource Usage

**Minimum Configuration** (Development):
- KIND Nodes: 1 control-plane, 2 workers
- Memory per Node: 2GB
- CPU per Node: 2 cores

**Production Configuration**:
- Dedicated nodes for virtual clusters
- Separate node pools for different tenant tiers
- Resource quotas and limits per tenant

### Scaling Limits

- **vClusters per Host**: 20-30 typical limit
- **Pods per vCluster**: Standard Kubernetes limits apply
- **Tetragon Overhead**: <1% CPU, <100MB memory per node

### Optimization Tips

1. Use node affinity to isolate tenant workloads
2. Implement resource quotas per tenant
3. Configure appropriate CNI settings for scale
4. Tune Tetragon policies for relevant events only

## Production Considerations

### High Availability

- Deploy vCluster control planes across multiple nodes
- Use persistent volumes for vCluster etcd
- Implement backup and restore procedures
- Configure monitoring and alerting

### Security Hardening

- Enable Pod Security Standards
- Implement network policies for all workloads
- Regular security policy updates
- Audit log analysis and retention

### Operational Excellence

- GitOps-based tenant provisioning
- Automated policy enforcement
- Centralized logging and monitoring
- Disaster recovery procedures

### Compliance

- Audit trail separation per tenant
- Data residency controls
- Access control documentation
- Regular security assessments

## Contributing

### Development Setup

```bash
# Fork and clone the repository
git clone <your-fork>
cd kind-poc

# Make changes and test
make setup
make demo

# Validate configuration
make validate

# Run cleanup
make cleanup
```

### Adding New Policies

1. Create policy YAML in `policies/` directory
2. Update Makefile to apply new policy
3. Add corresponding demo scenario
4. Update documentation

### Code Style

- Use enterprise-grade bash scripting practices
- Include comprehensive error handling
- Add detailed logging and debugging
- Follow existing formatting conventions

## Support

### Getting Help

- **Documentation**: This README and inline comments
- **Logs**: Check `/tmp/blast-radius-poc-setup.log`
- **Debug**: Run `make debug` for system information
- **Validation**: Use `make validate` to check configurations

### Known Limitations

- KIND clusters are for development/testing only
- Some eBPF features require kernel 4.19+
- vCluster isolation is not suitable for hostile multi-tenancy
- Resource overhead increases with number of virtual clusters

## License

This proof-of-concept is provided for educational and demonstration purposes. 
Individual components (vCluster, Cilium, Tetragon) are governed by their respective licenses.

## Changelog

### Version 1.0.0
- Initial POC implementation
- Complete vCluster isolation demonstration  
- Tetragon runtime security integration
- Cilium networking and policies
- Interactive demonstration system
- Comprehensive documentation