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

# Color codes for output formatting
RED := \033[0;31m
GREEN := \033[0;32m
YELLOW := \033[1;33m
BLUE := \033[0;34m
NC := \033[0m # No Color

# Help target - displays available commands
help: ## Display available commands
	@echo "Platform Engineering Blast Radius POC"
	@echo "======================================"
	@echo ""
	@echo "Available targets:"
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage:\n  make \033[36m<target>\033[0m\n"} /^[a-zA-Z_-]+:.*?##/ { printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2 } /^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) } ' $(MAKEFILE_LIST)

##@ Setup and Installation

validate-tools: ## Validate and install required tools
	@echo -e "$(BLUE)Validating required tools...$(NC)"
	@./scripts/setup-tools.sh

cluster-setup: validate-tools ## Create KIND cluster with multi-node configuration
	@echo -e "$(BLUE)Creating KIND cluster: $(CLUSTER_NAME)$(NC)"
	@if kind get clusters | grep -q "$(CLUSTER_NAME)"; then \
		echo -e "$(YELLOW)Cluster $(CLUSTER_NAME) already exists$(NC)"; \
	else \
		kind create cluster --config=kind-config.yaml --name=$(CLUSTER_NAME) --wait=300s; \
		echo -e "$(GREEN)Cluster $(CLUSTER_NAME) created successfully$(NC)"; \
	fi

install-cilium: ## Install Cilium CNI with eBPF capabilities
	@echo -e "$(BLUE)Installing Cilium CNI...$(NC)"
	@helm repo add cilium https://helm.cilium.io/ --force-update
	@helm repo update
	@helm upgrade --install cilium cilium/cilium \
		--version $(CILIUM_VERSION) \
		--namespace kube-system \
		--values configs/cilium-values.yaml \
		--wait --timeout=600s
	@echo -e "$(BLUE)Waiting for Cilium to be ready...$(NC)"
	@cilium status --wait --wait-duration=300s
	@echo -e "$(GREEN)Cilium installation completed$(NC)"

install-tetragon: ## Install Tetragon runtime security monitoring
	@echo -e "$(BLUE)Installing Tetragon...$(NC)"
	@helm repo add cilium https://helm.cilium.io/ --force-update
	@helm repo update
	@helm upgrade --install tetragon cilium/tetragon \
		--version $(TETRAGON_VERSION) \
		--namespace kube-system \
		--values configs/tetragon-values.yaml \
		--wait --timeout=300s
	@echo -e "$(BLUE)Waiting for Tetragon to be ready...$(NC)"
	@kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=tetragon -n kube-system --timeout=300s
	@echo -e "$(GREEN)Tetragon installation completed$(NC)"

deploy-vclusters: ## Deploy vClusters for tenant isolation
	@echo -e "$(BLUE)Deploying vClusters for tenant isolation...$(NC)"
	@kubectl create namespace $(TENANT_A_NAMESPACE) --dry-run=client -o yaml | kubectl apply -f -
	@kubectl create namespace $(TENANT_B_NAMESPACE) --dry-run=client -o yaml | kubectl apply -f -
	@echo -e "$(BLUE)Installing vCluster for tenant-a...$(NC)"
	@if vcluster list | grep -q "tenant-a"; then \
		echo -e "$(YELLOW)vCluster tenant-a already exists$(NC)"; \
	else \
		vcluster create tenant-a --namespace $(TENANT_A_NAMESPACE) --connect=false; \
	fi
	@echo -e "$(BLUE)Installing vCluster for tenant-b...$(NC)"
	@if vcluster list | grep -q "tenant-b"; then \
		echo -e "$(YELLOW)vCluster tenant-b already exists$(NC)"; \
	else \
		vcluster create tenant-b --namespace $(TENANT_B_NAMESPACE) --connect=false; \
	fi
	@echo -e "$(GREEN)vCluster deployment completed$(NC)"

deploy-workloads: ## Deploy nginx workloads in each vCluster
	@echo -e "$(BLUE)Deploying workloads in vClusters...$(NC)"
	@echo -e "$(BLUE)Deploying nginx in tenant-a...$(NC)"
	@vcluster connect tenant-a --namespace $(TENANT_A_NAMESPACE) -- \
		kubectl apply -f manifests/nginx-workload.yaml
	@echo -e "$(BLUE)Deploying nginx in tenant-b...$(NC)"
	@vcluster connect tenant-b --namespace $(TENANT_B_NAMESPACE) -- \
		kubectl apply -f manifests/nginx-workload.yaml
	@echo -e "$(GREEN)Workload deployment completed$(NC)"

setup: cluster-setup install-cilium install-tetragon deploy-vclusters deploy-workloads ## Complete environment setup
	@echo -e "$(BLUE)Applying Tetragon security policies...$(NC)"
	@kubectl apply -f policies/shell-detection-policy.yaml
	@echo -e "$(GREEN)====================================$(NC)"
	@echo -e "$(GREEN)POC Environment Setup Complete!$(NC)"
	@echo -e "$(GREEN)====================================$(NC)"
	@echo ""
	@echo -e "$(BLUE)Available commands:$(NC)"
	@echo -e "  make demo        - Run interactive demonstration"
	@echo -e "  make blast-demo  - Run blast radius simulation"
	@echo -e "  make watch       - Stream Tetragon security events"
	@echo -e "  make cleanup     - Remove all resources"

##@ Demonstration

demo: ## Run interactive step-by-step demonstration
	@echo -e "$(GREEN)Starting Interactive Demonstration$(NC)"
	@./scripts/demo-runner.sh

blast-demo: ## Run focused blast radius demonstration
	@echo -e "$(GREEN)Starting Blast Radius Simulation$(NC)"
	@echo -e "$(BLUE)This demo simulates security compromise scenarios$(NC)"
	@./scripts/demo-runner.sh --blast-radius

##@ Monitoring

watch: ## Stream real-time Tetragon security events
	@echo -e "$(GREEN)Streaming Tetragon Security Events$(NC)"
	@echo -e "$(BLUE)Press Ctrl+C to stop monitoring$(NC)"
	@echo ""
	@./scripts/log-streamer.sh

##@ Maintenance

status: ## Show cluster and component status
	@echo -e "$(BLUE)Cluster Status:$(NC)"
	@kubectl cluster-info --context kind-$(CLUSTER_NAME)
	@echo ""
	@echo -e "$(BLUE)Cilium Status:$(NC)"
	@cilium status --brief 2>/dev/null || echo "Cilium not ready"
	@echo ""
	@echo -e "$(BLUE)Tetragon Status:$(NC)"
	@kubectl get pods -n kube-system -l app.kubernetes.io/name=tetragon
	@echo ""
	@echo -e "$(BLUE)vCluster Status:$(NC)"
	@vcluster list 2>/dev/null || echo "No vClusters found"

logs: ## Show component logs
	@echo -e "$(BLUE)Recent Tetragon logs:$(NC)"
	@kubectl logs -n kube-system -l app.kubernetes.io/name=tetragon --tail=50

cleanup: ## Remove all resources and clusters
	@echo -e "$(YELLOW)Cleaning up POC environment...$(NC)"
	@echo -e "$(BLUE)Removing vClusters...$(NC)"
	@vcluster delete tenant-a --namespace $(TENANT_A_NAMESPACE) 2>/dev/null || true
	@vcluster delete tenant-b --namespace $(TENANT_B_NAMESPACE) 2>/dev/null || true
	@echo -e "$(BLUE)Removing namespaces...$(NC)"
	@kubectl delete namespace $(TENANT_A_NAMESPACE) --ignore-not-found=true
	@kubectl delete namespace $(TENANT_B_NAMESPACE) --ignore-not-found=true
	@kubectl delete namespace $(SHARED_NAMESPACE) --ignore-not-found=true
	@echo -e "$(BLUE)Removing KIND cluster...$(NC)"
	@kind delete cluster --name=$(CLUSTER_NAME) 2>/dev/null || true
	@echo -e "$(GREEN)Cleanup completed$(NC)"

##@ Development

validate: ## Validate configuration files
	@echo -e "$(BLUE)Validating configuration files...$(NC)"
	@kind config validate --config kind-config.yaml
	@helm template cilium cilium/cilium --values configs/cilium-values.yaml > /dev/null
	@helm template tetragon cilium/tetragon --values configs/tetragon-values.yaml > /dev/null
	@echo -e "$(GREEN)Configuration validation passed$(NC)"

debug: ## Show debug information
	@echo -e "$(BLUE)Debug Information:$(NC)"
	@echo "KIND version: $$(kind version 2>/dev/null || echo 'not installed')"
	@echo "kubectl version: $$(kubectl version --client --short 2>/dev/null || echo 'not installed')"
	@echo "Helm version: $$(helm version --short 2>/dev/null || echo 'not installed')"
	@echo "vCluster version: $$(vcluster --version 2>/dev/null || echo 'not installed')"
	@echo "Cilium version: $$(cilium version --client 2>/dev/null || echo 'not installed')"
	@echo ""
	@echo -e "$(BLUE)Current context:$(NC)"
	@kubectl config current-context 2>/dev/null || echo "No context set"