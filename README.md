# Dual Headset Sync

A bash script to sync and combine audio from two separate Bluetooth headsets into a single audio output.

## The Story

One day I lost two separate headsets from two different pairs, and Tractor FC had a match, so I decided to write this script.

## Features

- 🔄 Automatic Bluetooth device pairing and connection
- 🎵 Combines two headsets into a single audio output
- 🛠️ Interactive and command-line modes
- 🧹 Cleanup functionality
- ✅ Error handling and validation
- 🎨 Colored output for better user experience

## Requirements

- Linux system with Bluetooth support
- PipeWire or PulseAudio
- `bluetoothctl` and `pactl` commands available
- Two Bluetooth headsets

## Installation

1. Clone the repository:
```bash
git clone https://github.com/yourusername/dual-headset-sync.git
cd dual-headset-sync
```

2. Make the script executable:
```bash
chmod +x sync_headsets.sh
```

## Usage

### Interactive Mode
```bash
./sync_headsets.sh
```
The script will prompt you to enter the MAC addresses of your two headsets.

### Command Line Mode
```bash
./sync_headsets.sh 84:AC:60:92:5C:34 84:AC:60:73:FA:F8
```
Provide the MAC addresses as arguments.

### Cleanup
```bash
./sync_headsets.sh cleanup
```
Disconnects headsets and removes the combined audio sink.

### Help
```bash
./sync_headsets.sh help
```
Shows usage information and examples.

## Getting MAC Addresses

To find your headset MAC addresses:

1. Put your headset in pairing mode
2. Run: `bluetoothctl scan on`
3. Look for your device in the output
4. Note the MAC address (format: XX:XX:XX:XX:XX:XX)

## What It Does

1. Restarts audio services (PipeWire/PulseAudio)
2. Pairs and connects both headsets
3. Creates a combined audio sink
4. Sets the combined sink as your default audio output

Now you can enjoy Tractor FC matches with dual headset audio! 🏈

## License

MIT License - feel free to use and modify as needed.