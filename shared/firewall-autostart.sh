#!/bin/ash

echo "Starting OpenWrt Kathara firewall configuration..."

# Kathara mounts the lab's shared/ directory at /shared inside devices.
CONFIG_FILE="/shared/openwrt-configurations.txt"
LOG_FILE="/var/log/openwrt-configurations.log"

mkdir -p /tmp/log /var/log
# ============================================================
# Disable dnsmasq ujail for Kathara/Docker environment
# ============================================================

DNSMASQ_INIT="/etc/init.d/dnsmasq"

if [ -f "$DNSMASQ_INIT" ]; then
    sed -i \
        -e '/^[[:space:]]*procd_add_jail /s/^/#/' \
        -e '/^[[:space:]]*procd_add_jail_mount/s/^/#/' \
        -e '/^[[:space:]]*\[ -e "\$hostsfile" \] && procd_add_jail_mount /s/^/#/' \
        "$DNSMASQ_INIT"
fi

if (
    # Capture Docker's initial eth1 address BEFORE waiting for netifd.
    # Waiting first can l-autet OpenWrt's default DHCP config clear this address.
    WAN_CIDR=$(ip -4 addr show dev eth1 2>/dev/null | awk '$1 == "inet" { print $2; exit }')
    WAN_GATEWAY=$(ip -4 route show 2>/dev/null | awk '
        $1 == "default" {
            gateway = ""; device = ""
            for (i = 2; i < NF; i++) {
                if ($i == "via") gateway = $(i + 1)
                if ($i == "dev") device = $(i + 1)
            }
            if (device == "eth1" && gateway != "") { print gateway; exit }
        }')
    if [ -z "$WAN_CIDR" ] || [ -z "$WAN_GATEWAY" ]; then
        echo "ERROR: Cannot capture the initial Docker IPv4 address/gateway on eth1."
        echo "No guessed WAN address will be applied. Check docker inspect and this log."
        exit 1
    fi
    WAN_IPADDR=${WAN_CIDR%/*}
    WAN_PREFIX=${WAN_CIDR#*/}
    WAN_NETMASK=$(awk -v prefix="$WAN_PREFIX" 'BEGIN {
        if (prefix !~ /^[0-9]+$/ || prefix > 32) exit 1
        for (i = 0; i < 4; i++) {
            bits = prefix > 8 ? 8 : prefix
            if (bits < 0) bits = 0
            printf "%s%d", i ? "." : "", 256 - 2 ^ (8 - bits)
            prefix -= bits
        }
        print ""
    }') || exit 1
    export WAN_IPADDR WAN_PREFIX WAN_NETMASK WAN_GATEWAY
    echo "Captured WAN: $WAN_IPADDR/$WAN_PREFIX; gateway: $WAN_GATEWAY"

    if [ ! -r "$CONFIG_FILE" ]; then
        echo "ERROR: Configuration file is missing: $CONFIG_FILE"
        echo "Place openwrt-configurations.txt in the lab's shared/ directory."
        echo "If it is already there, enable /shared mounting in kathara settings and recreate the lab."
        exit 1
    fi

    # Wait for OpenWrt's network service and Kathara's interfaces.
    attempts=0
    until [ -d /sys/class/net/eth0 ] &&
          [ -d /sys/class/net/eth1 ] &&
          ubus call network.interface dump >/dev/null 2>&1; do
        attempts=$((attempts + 1))
        if [ "$attempts" -ge 30 ]; then
            echo "ERROR: OpenWrt network service or eth0/eth1 is not ready."
            exit 1
        fi
        sleep 1
    done

    # A .txt extension is fine: ash interprets the commands in the file.
    # Stop on unexpected errors; optional UCI deletes are guarded in the file.
    /bin/ash -e "$CONFIG_FILE"
) >"$LOG_FILE" 2>&1; then
    cat "$LOG_FILE"
    echo "Automatic firewall configuration completed. Log: $LOG_FILE"
else
    status=$?
    cat "$LOG_FILE"
    echo "ERROR: Automatic firewall configuration failed (exit $status). Log: $LOG_FILE" >&2
    exit "$status"
fi
