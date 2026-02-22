# Platform Engineering Blast Radius POC Makefile
# Demonstrates multi-tenancy security isolation using vCluster, Cilium, and Tetragon
# 
# Author: Platform Engineering Team
# Version: 1.0.0

SHELL := /bin/bash
.DEFAULT_GOAL := help
.PHONY: help setup demo blast-demo watch cleanup validate-tools cluster-setup install-cilium install-tetragon deploy-vclusters deploy-workloads

# Configuration variables
CLUSTER_NAME := blast-radius-poc
TENANT_A_NAMESPACE := tenant-a
TENANT_B_NAMESPACE := tenant-b
SHARED_NAMESPACE := shared-demo
CILIUM_VERSION := 1.16.5
TETRAGON_VERSION := 1.6.0
VCLUSTER_VERSION := 0.27.0


# Help target - displays available commands
help: ## Display available commands
	@echo "Platform Engineering Blast Radius POC"
	@echo "======================================"
	@echo ""
	@echo "Available targets:"
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage:\n  make <target>\n"} /^[a-zA-Z_-]+:.*?##/ { printf "  %-15s %s\n", $$1, $$2 } /^##@/ { printf "\n%s\n", substr($$0, 5) } ' $(MAKEFILE_LIST)

##@ Setup and Installation

validate-tools: ## Validate and install required tools
	@echo "Validating required tools..."
	@./scripts/setup-tools.sh

cluster-setup: validate-tools ## Create KIND cluster with multi-node configuration
	@echo "Creating KIND cluster: $(CLUSTER_NAME)"
	@if kind get clusters | grep -q "$(CLUSTER_NAME)"; then \
		echo "Cluster $(CLUSTER_NAME) already exists"; \
	else \
		kind create cluster --config=kind-config.yaml --name=$(CLUSTER_NAME) --wait=300s; \
		echo "Cluster $(CLUSTER_NAME) created successfully"; \
	fi

install-cilium: ## Install Cilium CNI with eBPF capabilities
	@echo "Installing Cilium CNI..."
	@helm repo add cilium https://helm.cilium.io/ --force-update
	@helm repo update
	@helm upgrade --install cilium cilium/cilium \
		--version $(CILIUM_VERSION) \
		--namespace kube-system \
		--values configs/cilium-values.yaml \
		--wait --timeout=600s
	@echo "Waiting for Cilium to be ready..."
	@cilium status --wait --wait-duration=300s
	@echo "Cilium installation completed"

install-tetragon: ## Install Tetragon runtime security monitoring
	@echo "Installing Tetragon..."
	@helm repo add cilium https://helm.cilium.io/ --force-update
	@helm repo update
	@helm upgrade --install tetragon cilium/tetragon \
		--version $(TETRAGON_VERSION) \
		--namespace kube-system \
		--values configs/tetragon-values.yaml \
		--wait --timeout=300s
	@echo "Waiting for Tetragon to be ready..."
	@kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=tetragon -n kube-system --timeout=300s
	@echo "Tetragon installation completed"

deploy-vclusters: ## Deploy vClusters for tenant isolation
	@echo "Deploying vClusters for tenant isolation..."
	@kubectl create namespace $(TENANT_A_NAMESPACE) --dry-run=client -o yaml | kubectl apply -f -
	@kubectl create namespace $(TENANT_B_NAMESPACE) --dry-run=client -o yaml | kubectl apply -f -
	@echo "Installing vCluster for tenant-a..."
	@if vcluster list | grep -q "tenant-a"; then \
		echo "vCluster tenant-a already exists"; \
	else \
		vcluster create tenant-a --namespace $(TENANT_A_NAMESPACE) --connect=false; \
	fi
	@echo "Installing vCluster for tenant-b..."
	@if vcluster list | grep -q "tenant-b"; then \
		echo "vCluster tenant-b already exists"; \
	else \
		vcluster create tenant-b --namespace $(TENANT_B_NAMESPACE) --connect=false; \
	fi
	@echo "vCluster deployment completed"

deploy-workloads: ## Deploy nginx workloads in each vCluster
	@echo "Deploying workloads in vClusters..."
	@echo "Deploying nginx in tenant-a..."
	@vcluster connect tenant-a --namespace $(TENANT_A_NAMESPACE) -- \
		kubectl apply -f manifests/nginx-workload.yaml
	@echo "Deploying nginx in tenant-b..."
	@vcluster connect tenant-b --namespace $(TENANT_B_NAMESPACE) -- \
		kubectl apply -f manifests/nginx-workload.yaml
	@echo "Workload deployment completed"

setup: cluster-setup install-cilium install-tetragon deploy-vclusters deploy-workloads ## Complete environment setup
	@echo "Applying Tetragon security policies..."
	@kubectl apply -f policies/shell-detection-policy.yaml
	@echo "===================================="
	@echo "POC Environment Setup Complete!"
	@echo "===================================="
	@echo ""
	@echo "Available commands:"
	@echo -e "  make demo        - Run interactive demonstration"
	@echo -e "  make blast-demo  - Run blast radius simulation"
	@echo -e "  make watch       - Stream Tetragon security events"
	@echo -e "  make cleanup     - Remove all resources"

##@ Demonstration

demo: ## Run interactive step-by-step demonstration
	@echo "Starting Interactive Demonstration"
	@./scripts/demo-runner.sh

blast-demo: ## Run focused blast radius demonstration
	@echo "Starting Blast Radius Simulation"
	@echo "This demo simulates security compromise scenarios"
	@./scripts/demo-runner.sh --blast-radius

##@ Monitoring

watch: ## Stream real-time Tetragon security events
	@echo "Streaming Tetragon Security Events"
	@echo "Press Ctrl+C to stop monitoring"
	@echo ""
	@./scripts/log-streamer.sh

visualize: ## Launch comprehensive visualization demo with Hubble UI
	@echo "Starting Platform Engineering Visualization Demo"
	@echo "This will open Hubble UI and show network flows, vCluster topology, and security isolation"
	@./scripts/visualize-demo.sh

topology: ## Show vCluster topology and architecture diagrams
	@echo "Displaying vCluster Topology"
	@./scripts/topology-viewer.sh diagram

##@ Maintenance

status: ## Show cluster and component status
	@echo "Cluster Status:"
	@kubectl cluster-info --context kind-$(CLUSTER_NAME)
	@echo ""
	@echo "Cilium Status:"
	@cilium status --brief 2>/dev/null || echo "Cilium not ready"
	@echo ""
	@echo "Tetragon Status:"
	@kubectl get pods -n kube-system -l app.kubernetes.io/name=tetragon
	@echo ""
	@echo "vCluster Status:"
	@vcluster list 2>/dev/null || echo "No vClusters found"

logs: ## Show component logs
	@echo "Recent Tetragon logs:"
	@kubectl logs -n kube-system -l app.kubernetes.io/name=tetragon --tail=50

cleanup: ## Remove all resources and clusters
	@echo "Cleaning up POC environment..."
	@echo "Removing vClusters..."
	@vcluster delete tenant-a --namespace $(TENANT_A_NAMESPACE) 2>/dev/null || true
	@vcluster delete tenant-b --namespace $(TENANT_B_NAMESPACE) 2>/dev/null || true
	@echo "Removing namespaces..."
	@kubectl delete namespace $(TENANT_A_NAMESPACE) --ignore-not-found=true
	@kubectl delete namespace $(TENANT_B_NAMESPACE) --ignore-not-found=true
	@kubectl delete namespace $(SHARED_NAMESPACE) --ignore-not-found=true
	@echo "Removing KIND cluster..."
	@kind delete cluster --name=$(CLUSTER_NAME) 2>/dev/null || true
	@echo "Cleanup completed"

##@ Development

validate: ## Validate configuration files
	@echo "Validating configuration files..."
	@kind config validate --config kind-config.yaml
	@helm template cilium cilium/cilium --values configs/cilium-values.yaml > /dev/null
	@helm template tetragon cilium/tetragon --values configs/tetragon-values.yaml > /dev/null
	@echo "Configuration validation passed"

debug: ## Show debug information
	@echo "Debug Information:"
	@echo "KIND version: $$(kind version 2>/dev/null || echo 'not installed')"
	@echo "kubectl version: $$(kubectl version --client --short 2>/dev/null || echo 'not installed')"
	@echo "Helm version: $$(helm version --short 2>/dev/null || echo 'not installed')"
	@echo "vCluster version: $$(vcluster --version 2>/dev/null || echo 'not installed')"
	@echo "Cilium version: $$(cilium version --client 2>/dev/null || echo 'not installed')"
	@echo ""
	@echo "Current context:"
	@kubectl config current-context 2>/dev/null || echo "No context set"