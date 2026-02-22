#!/bin/bash

# Platform Engineering Tetragon Log Streaming and Formatting Utility
# Real-time security event monitoring with clean formatting
# 
# Author: Platform Engineering Team
# Version: 1.0.0

set -euo pipefail

# Configuration variables
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly CLUSTER_NAME="blast-radius-poc"
readonly LOG_FILE="/tmp/tetragon-events-$(date +%Y%m%d-%H%M%S).log"

# Color codes for output formatting
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly CYAN='\033[0;36m'
readonly MAGENTA='\033[0;35m'
readonly BOLD='\033[1m'
readonly NC='\033[0m'

# Streaming mode flags
BACKGROUND_MODE=false
ATTACK_MODE=false
COMPREHENSIVE_MODE=false

# Utility functions
log_event() {
    local timestamp="$1"
    local severity="$2"
    local event_type="$3"
    local namespace="$4"
    local pod="$5"
    local process="$6"
    local details="$7"
    
    # Format timestamp
    local formatted_time
    formatted_time=$(date -d "@${timestamp}" "+%H:%M:%S" 2>/dev/null || date -r "${timestamp}" "+%H:%M:%S" 2>/dev/null || echo "${timestamp}")
    
    # Choose color based on severity
    local color
    case "${severity}" in
        "CRITICAL") color="${RED}" ;;
        "HIGH") color="${YELLOW}" ;;
        "MEDIUM") color="${CYAN}" ;;
        "LOW") color="${GREEN}" ;;
        *) color="${NC}" ;;
    esac
    
    # Format and output the event
    printf "%s[%s]%s %s%s%s | NS:%s | POD:%s | PROC:%s | %s\n" \
        "${color}" "${formatted_time}" "${NC}" \
        "${BOLD}" "${event_type}" "${NC}" \
        "${namespace}" "${pod}" "${process}" "${details}" | tee -a "${LOG_FILE}"
}

parse_tetragon_json() {
    local json_line="$1"
    
    # Extract relevant fields using jq if available, otherwise use grep/sed
    if command -v jq >/dev/null 2>&1; then
        local timestamp namespace pod_name process_name event_type
        
        timestamp=$(echo "${json_line}" | jq -r '.time // empty' 2>/dev/null || echo "")
        namespace=$(echo "${json_line}" | jq -r '.kubernetes.namespace // "unknown"' 2>/dev/null || echo "unknown")
        pod_name=$(echo "${json_line}" | jq -r '.kubernetes.pod.name // "unknown"' 2>/dev/null || echo "unknown")
        process_name=$(echo "${json_line}" | jq -r '.process.binary // .process.executable.path // "unknown"' 2>/dev/null || echo "unknown")
        event_type=$(echo "${json_line}" | jq -r '.process_exec.process.binary // .process_kprobe.function_name // "process_event"' 2>/dev/null || echo "process_event")
        
        # Determine severity based on process and event type
        local severity="MEDIUM"
        case "${process_name}" in
            *"/bin/sh"*|*"/bin/bash"*|*"bash"*|*"sh"*) 
                severity="HIGH" 
                event_type="shell_execution"
                ;;
            *"passwd"*|*"shadow"*) 
                severity="CRITICAL" 
                event_type="sensitive_file_access"
                ;;
            *"mount"*|*"umount"*) 
                severity="HIGH" 
                event_type="mount_operation"
                ;;
            *"kubectl"*|*"docker"*) 
                severity="HIGH" 
                event_type="container_tool_usage"
                ;;
        esac
        
        # Extract additional details
        local args cmd_line
        args=$(echo "${json_line}" | jq -r '.process.arguments[]? // empty' 2>/dev/null | tr '\n' ' ' || echo "")
        cmd_line=$(echo "${json_line}" | jq -r '.process.exec_id // .process.pid // empty' 2>/dev/null || echo "")
        
        local details="${args:0:100}"
        [[ ${#args} -gt 100 ]] && details="${details}..."
        
        # Convert timestamp if it's in RFC3339 format
        if [[ "${timestamp}" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T ]]; then
            timestamp=$(date -d "${timestamp}" +%s 2>/dev/null || date -j -f "%Y-%m-%dT%H:%M:%S" "${timestamp%.*}" +%s 2>/dev/null || echo "$(date +%s)")
        fi
        
        log_event "${timestamp:-$(date +%s)}" "${severity}" "${event_type}" "${namespace}" "${pod_name}" "${process_name}" "${details}"
    else
        # Fallback parsing without jq
        local timestamp namespace pod_name process_name
        timestamp=$(date +%s)
        namespace=$(echo "${json_line}" | grep -o '"namespace":"[^"]*"' | cut -d'"' -f4 || echo "unknown")
        pod_name=$(echo "${json_line}" | grep -o '"name":"[^"]*"' | cut -d'"' -f4 | head -1 || echo "unknown")
        process_name=$(echo "${json_line}" | grep -o '"binary":"[^"]*"' | cut -d'"' -f4 || echo "unknown")
        
        log_event "${timestamp}" "MEDIUM" "process_event" "${namespace}" "${pod_name}" "${process_name}" "Raw event"
    fi
}

stream_tetragon_logs() {
    local mode="${1:-normal}"
    
    case "${mode}" in
        "background")
            echo -e "${BLUE}Starting background Tetragon monitoring...${NC}"
            ;;
        "attack")
            echo -e "${RED}${BOLD}=== ATTACK SIMULATION MONITORING ===${NC}"
            echo -e "${YELLOW}Monitoring security events during attack simulation${NC}"
            echo
            ;;
        "comprehensive")
            echo -e "${MAGENTA}${BOLD}=== COMPREHENSIVE SECURITY MONITORING ===${NC}"
            echo -e "${CYAN}Real-time monitoring of all security events${NC}"
            echo
            ;;
        *)
            echo -e "${GREEN}${BOLD}=== TETRAGON SECURITY EVENT STREAM ===${NC}"
            echo -e "${CYAN}Real-time Kubernetes runtime security monitoring${NC}"
            echo -e "${YELLOW}Press Ctrl+C to stop monitoring${NC}"
            echo
            ;;
    esac
    
    # Print header
    printf "%s%-10s %-15s %-12s %-20s %-25s %s%s\n" \
        "${BOLD}" "TIME" "EVENT_TYPE" "NAMESPACE" "POD" "PROCESS" "DETAILS" "${NC}"
    echo "$(printf '%.80s' "$(yes '-' | head -80 | tr -d '\n')")"
    
    # Start streaming Tetragon logs
    if kubectl get pods -n kube-system -l app.kubernetes.io/name=tetragon --no-headers | grep -q Running; then
        kubectl logs -n kube-system -l app.kubernetes.io/name=tetragon -f --tail=0 2>/dev/null | \
        while IFS= read -r line; do
            # Filter for JSON events
            if [[ "${line}" == *"{"* ]] && [[ "${line}" == *"}"* ]]; then
                parse_tetragon_json "${line}"
            fi
        done
    else
        echo -e "${RED}Tetragon pods not found or not running${NC}"
        exit 1
    fi
}

stream_filtered_events() {
    local filter_type="$1"
    
    echo -e "${BLUE}Streaming filtered events: ${filter_type}${NC}"
    echo
    
    case "${filter_type}" in
        "shell")
            kubectl logs -n kube-system -l app.kubernetes.io/name=tetragon -f --tail=10 2>/dev/null | \
            grep -E "(sh|bash|shell)" --line-buffered | \
            while read -r line; do
                echo -e "${YELLOW}[SHELL]${NC} ${line}"
            done
            ;;
        "file")
            kubectl logs -n kube-system -l app.kubernetes.io/name=tetragon -f --tail=10 2>/dev/null | \
            grep -E "(passwd|shadow|sudoers)" --line-buffered | \
            while read -r line; do
                echo -e "${RED}[FILE]${NC} ${line}"
            done
            ;;
        "network")
            kubectl logs -n kube-system -l app.kubernetes.io/name=tetragon -f --tail=10 2>/dev/null | \
            grep -E "(connect|socket)" --line-buffered | \
            while read -r line; do
                echo -e "${CYAN}[NETWORK]${NC} ${line}"
            done
            ;;
        *)
            stream_tetragon_logs
            ;;
    esac
}

show_recent_events() {
    echo -e "${BLUE}Recent Tetragon security events:${NC}"
    echo
    
    kubectl logs -n kube-system -l app.kubernetes.io/name=tetragon --tail=20 2>/dev/null | \
    grep -E '(sh|bash|passwd|shadow|connect)' | \
    tail -10 | \
    while IFS= read -r line; do
        if [[ "${line}" == *"{"* ]] && [[ "${line}" == *"}"* ]]; then
            parse_tetragon_json "${line}"
        else
            echo -e "${CYAN}[RAW]${NC} ${line}"
        fi
    done
}

display_statistics() {
    echo -e "${BLUE}Tetragon monitoring statistics:${NC}"
    echo
    
    if [[ -f "${LOG_FILE}" ]]; then
        local total_events shell_events file_events network_events
        total_events=$(wc -l < "${LOG_FILE}")
        shell_events=$(grep -c "shell_execution" "${LOG_FILE}" 2>/dev/null || echo "0")
        file_events=$(grep -c "sensitive_file_access" "${LOG_FILE}" 2>/dev/null || echo "0")
        network_events=$(grep -c "network" "${LOG_FILE}" 2>/dev/null || echo "0")
        
        echo "Total events logged: ${total_events}"
        echo "Shell execution events: ${shell_events}"
        echo "File access events: ${file_events}"
        echo "Network events: ${network_events}"
        echo "Log file: ${LOG_FILE}"
    else
        echo "No events logged yet"
    fi
}

# Signal handlers for clean shutdown
cleanup() {
    echo
    echo -e "${YELLOW}Stopping Tetragon monitoring...${NC}"
    display_statistics
    exit 0
}

trap cleanup SIGINT SIGTERM

# Main execution logic
main() {
    local mode="normal"
    local filter=""
    
    # Parse command line arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            --background)
                BACKGROUND_MODE=true
                mode="background"
                shift
                ;;
            --attack-mode)
                ATTACK_MODE=true
                mode="attack"
                shift
                ;;
            --comprehensive)
                COMPREHENSIVE_MODE=true
                mode="comprehensive"
                shift
                ;;
            --filter)
                filter="$2"
                shift 2
                ;;
            --recent)
                show_recent_events
                exit 0
                ;;
            --stats)
                display_statistics
                exit 0
                ;;
            --help|-h)
                cat << 'EOF'
Tetragon Log Streaming and Formatting Utility

Usage: ./log-streamer.sh [OPTIONS]

OPTIONS:
    --background       Run in background mode with minimal output
    --attack-mode      Enhanced monitoring for attack simulation
    --comprehensive    Comprehensive monitoring of all events
    --filter TYPE      Filter events by type (shell|file|network)
    --recent           Show recent events and exit
    --stats            Show monitoring statistics and exit
    --help, -h         Show this help message

EXAMPLES:
    ./log-streamer.sh                    # Normal real-time monitoring
    ./log-streamer.sh --filter shell     # Monitor only shell events  
    ./log-streamer.sh --attack-mode      # Enhanced attack monitoring
    ./log-streamer.sh --recent           # Show recent events
EOF
                exit 0
                ;;
            *)
                echo "Unknown option: $1" >&2
                exit 1
                ;;
        esac
    done
    
    # Validate Kubernetes connection
    if ! kubectl cluster-info >/dev/null 2>&1; then
        echo -e "${RED}Error: Unable to connect to Kubernetes cluster${NC}" >&2
        exit 1
    fi
    
    # Start appropriate monitoring mode
    if [[ -n "${filter}" ]]; then
        stream_filtered_events "${filter}"
    else
        stream_tetragon_logs "${mode}"
    fi
}

# Script execution
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi