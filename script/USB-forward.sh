#!/bin/bash

PORT=5740

devices=($(adb devices | awk 'NR>1 {print $1" "$2}' | awk '$2=="device" {print $1}'))
device_count=${#devices[@]}

if [ $device_count -ne 2 ]; then
    echo "Detected devices: $device_count. Please connect exactly two phones!"
    echo "Connected devices:"
    for dev_id in "${devices[@]}"; do
        dev_name=$(adb -s "$dev_id" shell 'settings get global device_name 2>/dev/null' | tr -d '\r')
        echo "${dev_name:-Unknown}:$dev_id"
    done
    read -n1 -p "Press any key to exit..."
    exit 1
fi

get_device_display() {
    local dev_id=$1
    local dev_name
    dev_name=$(adb -s "$dev_id" shell 'settings get global device_name 2>/dev/null' | tr -d '\r')
    echo "${dev_name:-Unknown}:$dev_id"
}

enable_burst() {
    local dev_id=$1
    adb -s "$dev_id" shell settings put global adb_burst_mode 1 >/dev/null 2>&1 || \
    adb -s "$dev_id" shell su -c 'settings put global adb_burst_mode 1' >/dev/null 2>&1 || true
}

echo
echo "Please select the device to be Phone A (server):"
echo "1. $(get_device_display "${devices[0]}")"
echo "2. $(get_device_display "${devices[1]}")"
read -n1 -p "Enter a number (1 or 2): " choice
echo

case $choice in
    1)
        deviceA=${devices[0]}
        deviceB=${devices[1]}
        ;;
    2)
        deviceA=${devices[1]}
        deviceB=${devices[0]}
        ;;
    *)
        echo "Invalid selection, exiting."
        read -n1 -p "Press any key to exit..."
        exit 1
        ;;
esac

echo
echo "Selected Phone A: $deviceA"
echo "Selected Phone B: $deviceB"

echo
echo "Applying ADB optimization (adb_burst_mode=1) on both devices..."
enable_burst "$deviceA"
enable_burst "$deviceB"
echo "ADB optimization command sent."

echo "Setting up port forwarding..."
adb -s "$deviceA" forward tcp:$PORT tcp:$PORT
adb -s "$deviceB" reverse tcp:$PORT tcp:$PORT

echo
echo "Port forwarding setup complete!"
read -n1 -p "Press any key to exit..."
exit 0