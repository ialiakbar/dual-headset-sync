#!/bin/bash

# Enhanced headset sync script for dual headset setup
# Usage: ./sync_headsets.sh [MAC1 MAC2] [cleanup|help]

set -euo pipefail

# Configuration
HEADSET1=""
HEADSET2=""
COMBINED_SINK="combined"
SCRIPT_NAME="$(basename "$0")"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Logging functions
log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# Error handling
handle_error() {
    log_error "Command failed: $1"
    exit 1
}

# Check if bluetooth is enabled
check_bluetooth() {
    if ! systemctl is-active --quiet bluetooth; then
        log_error "Bluetooth service is not running. Starting it..."
        if ! sudo systemctl start bluetooth; then
            log_error "Failed to start Bluetooth service"
            exit 1
        fi
    fi
    log_success "Bluetooth service is running"
}

# Check if device is discoverable
check_device_available() {
    local device="$1"
    log_info "Checking if device $device is discoverable..."
    
    if ! bluetoothctl devices | grep -q "$device"; then
        log_warning "Device $device not found in paired devices. Attempting to discover..."
        bluetoothctl scan on &
        local scan_pid=$!
        sleep 5
        kill $scan_pid 2>/dev/null || true
        bluetoothctl scan off
        
        if ! bluetoothctl devices | grep -q "$device"; then
            log_error "Device $device is not discoverable. Please ensure it's in pairing mode."
            return 1
        fi
    fi
    log_success "Device $device is available"
    return 0
}

# Restart audio services
restart_audio_services() {
    log_info "Restarting audio services..."
    if systemctl --user restart pipewire pipewire-pulse; then
        log_success "Audio services restarted successfully"
        sleep 2
    else
        handle_error "Failed to restart audio services"
    fi
}

# Pair and connect device
setup_device() {
    local device="$1"
    local device_name="$2"
    
    log_info "Setting up $device_name ($device)..."
    
    # Check if device is available
    if ! check_device_available "$device"; then
        return 1
    fi
    
    # Disconnect if already connected
    if bluetoothctl info "$device" | grep -q "Connected: yes"; then
        log_info "Disconnecting $device_name..."
        bluetoothctl disconnect "$device" || log_warning "Failed to disconnect $device_name"
    fi
    
    # Pair device
    log_info "Pairing $device_name..."
    if bluetoothctl pair "$device"; then
        log_success "Successfully paired $device_name"
    else
        log_warning "Pairing failed for $device_name (may already be paired)"
    fi
    
    # Connect device
    log_info "Connecting $device_name..."
    if bluetoothctl connect "$device"; then
        log_success "Successfully connected $device_name"
        sleep 1
    else
        log_error "Failed to connect $device_name"
        return 1
    fi
}

# Create combined audio sink
create_combined_sink() {
    log_info "Creating combined audio sink..."
    
    # Remove existing combined sink if it exists
    if pactl list sinks short | grep -q "$COMBINED_SINK"; then
        log_info "Removing existing combined sink..."
        pactl unload-module "$(pactl list modules | grep -A1 "name=$COMBINED_SINK" | grep "module #" | cut -d' ' -f2)" 2>/dev/null || true
    fi
    
    # Wait for devices to be available in PulseAudio
    sleep 3
    
    # Get the actual sink names from PulseAudio
    local sink1=$(pactl list sinks short | grep "$HEADSET1" | head -1 | awk '{print $2}' || echo "")
    local sink2=$(pactl list sinks short | grep "$HEADSET2" | head -1 | awk '{print $2}' || echo "")
    
    if [[ -z "$sink1" || -z "$sink2" ]]; then
        log_error "Could not find audio sinks for the headsets. Available sinks:"
        pactl list sinks short
        return 1
    fi
    
    log_info "Using sinks: $sink1, $sink2"
    
    # Create combined sink
    if pactl load-module module-combine-sink sink_name="$COMBINED_SINK" slaves="$sink1,$sink2"; then
        log_success "Combined audio sink created successfully"
        
        # Set as default sink
        if pactl set-default-sink "$COMBINED_SINK"; then
            log_success "Combined sink set as default"
        else
            log_warning "Failed to set combined sink as default"
        fi
    else
        log_error "Failed to create combined audio sink"
        return 1
    fi
}

# Cleanup function
cleanup() {
    log_info "Cleaning up..."
    
    # Remove combined sink
    if pactl list sinks short | grep -q "$COMBINED_SINK"; then
        log_info "Removing combined sink..."
        local module_id=$(pactl list modules | grep -A1 "name=$COMBINED_SINK" | grep "module #" | cut -d' ' -f2)
        if [[ -n "$module_id" ]]; then
            pactl unload-module "$module_id" && log_success "Combined sink removed"
        fi
    fi
    
    # Disconnect devices
    for device in "$HEADSET1" "$HEADSET2"; do
        if bluetoothctl info "$device" | grep -q "Connected: yes"; then
            log_info "Disconnecting $device..."
            bluetoothctl disconnect "$device" && log_success "Disconnected $device"
        fi
    done
}

# Validate MAC address format
validate_mac() {
    local mac="$1"
    if [[ ! "$mac" =~ ^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$ ]]; then
        return 1
    fi
    return 0
}

# Get MAC addresses from user
get_mac_addresses() {
    if [[ -n "${1:-}" && -n "${2:-}" ]]; then
        # MAC addresses provided as arguments
        HEADSET1="$1"
        HEADSET2="$2"
        
        if ! validate_mac "$HEADSET1"; then
            log_error "Invalid MAC address format for Headset 1: $HEADSET1"
            log_error "Expected format: XX:XX:XX:XX:XX:XX"
            exit 1
        fi
        
        if ! validate_mac "$HEADSET2"; then
            log_error "Invalid MAC address format for Headset 2: $HEADSET2"
            log_error "Expected format: XX:XX:XX:XX:XX:XX"
            exit 1
        fi
        
        log_success "Using provided MAC addresses:"
        log_info "Headset 1: $HEADSET1"
        log_info "Headset 2: $HEADSET2"
    else
        # Prompt user for MAC addresses
        log_info "Please enter the MAC addresses for your two headsets:"
        echo ""
        
        while [[ -z "$HEADSET1" ]]; do
            read -p "Enter MAC address for Headset 1 (format: XX:XX:XX:XX:XX:XX): " HEADSET1
            if ! validate_mac "$HEADSET1"; then
                log_error "Invalid MAC address format. Please use format: XX:XX:XX:XX:XX:XX"
                HEADSET1=""
            fi
        done
        
        while [[ -z "$HEADSET2" ]]; do
            read -p "Enter MAC address for Headset 2 (format: XX:XX:XX:XX:XX:XX): " HEADSET2
            if ! validate_mac "$HEADSET2"; then
                log_error "Invalid MAC address format. Please use format: XX:XX:XX:XX:XX:XX"
                HEADSET2=""
            elif [[ "$HEADSET2" == "$HEADSET1" ]]; then
                log_error "Headset 2 MAC address cannot be the same as Headset 1"
                HEADSET2=""
            fi
        done
        
        log_success "MAC addresses accepted:"
        log_info "Headset 1: $HEADSET1"
        log_info "Headset 2: $HEADSET2"
    fi
}

# Show help
show_help() {
    echo "Usage: $SCRIPT_NAME [MAC1 MAC2] [OPTION]"
    echo ""
    echo "Arguments:"
    echo "  MAC1 MAC2      MAC addresses of the two headsets (optional)"
    echo ""
    echo "Options:"
    echo "  (no option)    Sync and setup dual headset configuration"
    echo "  cleanup        Remove combined sink and disconnect headsets"
    echo "  help           Show this help message"
    echo ""
    echo "Examples:"
    echo "  $SCRIPT_NAME                                    # Interactive mode - prompts for MAC addresses"
    echo "  $SCRIPT_NAME 84:AC:60:92:5C:34 84:AC:60:73:FA:F8  # Use specific MAC addresses"
    echo "  $SCRIPT_NAME cleanup                            # Clean up existing setup"
    echo ""
    echo "MAC Address Format:"
    echo "  Use format: XX:XX:XX:XX:XX:XX (e.g., 84:AC:60:92:5C:34)"
    echo ""
    echo "The script will:"
    echo "  1. Restart audio services"
    echo "  2. Pair and connect both headsets"
    echo "  3. Create a combined audio sink"
    echo "  4. Set the combined sink as default"
}

# Main function
main() {
    case "${1:-}" in
        "cleanup")
            cleanup
            exit 0
            ;;
        "help"|"-h"|"--help")
            show_help
            exit 0
            ;;
        "")
            # Interactive mode - get MAC addresses from user
            get_mac_addresses
            ;;
        *)
            # Check if first argument looks like a MAC address
            if [[ "$1" =~ ^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$ ]]; then
                # MAC addresses provided as arguments
                get_mac_addresses "$@"
            else
                log_error "Unknown option: $1"
                show_help
                exit 1
            fi
            ;;
    esac
    
    # If we reach here, we have MAC addresses and should proceed with sync
    if [[ -n "$HEADSET1" && -n "$HEADSET2" ]]; then
        log_info "Starting dual headset sync process..."
        
        check_bluetooth
        restart_audio_services
        
        if setup_device "$HEADSET1" "Headset 1"; then
            if setup_device "$HEADSET2" "Headset 2"; then
                create_combined_sink
                log_success "Dual headset setup completed successfully!"
                log_info "Both headsets are now connected and combined into a single audio output."
                log_info "Use '$SCRIPT_NAME cleanup' to disconnect and remove the combined sink."
            else
                log_error "Failed to setup Headset 2"
                exit 1
            fi
        else
            log_error "Failed to setup Headset 1"
            exit 1
        fi
    fi
}

# Run main function with all arguments
main "$@"
