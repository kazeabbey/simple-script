#!/usr/bin/env bash
# PC INFO - Universal Linux Edition (Zero-Dependency Bash)
# Compatible with Debian, Red Hat, Slackware, Arch, and SUSE families.

export LC_ALL=C

read_sys() {
    if [ -r "$1" ]; then
        tr -d '\0' < "$1" 2>/dev/null | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
    fi
}

to_gb() {
    awk -v bytes="$1" -v dec="$2" 'BEGIN {
        if (bytes == "" || bytes == 0) {
            printf (dec > 0 ? "%." dec "f" : "0"), 0
        } else {
            val = bytes / 1073741824.0
            if (dec > 0) printf "%." dec "f", val
            else printf "%.0f", val
        }
    }'
}

cidr_to_mask() {
    awk -v p="$1" 'BEGIN {
        if (p !~ /^[0-9]+$/ || p < 0 || p > 32) { print "N/A"; exit }
        for (i = 0; i < 4; i++) {
            bits = (p >= 8) ? 8 : (p > 0 ? p : 0)
            p -= bits
            oct[i] = (bits == 0) ? 0 : (256 - (2 ^ (8 - bits)))
        }
        printf "%d.%d.%d.%d", oct[0], oct[1], oct[2], oct[3]
    }'
}

get_user_home() {
    if [ -n "$SUDO_USER" ] && [ "$SUDO_USER" != "root" ]; then
        local h
        h=$(getent passwd "$SUDO_USER" 2>/dev/null | cut -d: -f6)
        [ -z "$h" ] && h=$(awk -F: -v u="$SUDO_USER" '$1==u {print $6}' /etc/passwd)
        [ -n "$h" ] && echo "$h" && return
    fi
    echo "$HOME"
}

IS_ROOT=0
[ "$(id -u)" -eq 0 ] && IS_ROOT=1

# 1. SYSTEM, BIOS & COMPUTER INFO
DMI_BASE="/sys/class/dmi/id"
VENDOR=$(read_sys "$DMI_BASE/sys_vendor")
MODEL=$(read_sys "$DMI_BASE/product_name")
VERSION=$(read_sys "$DMI_BASE/product_version")
SERIAL=$(read_sys "$DMI_BASE/product_serial")

[ -z "$VENDOR" ] && VENDOR="N/A"
[ -z "$MODEL" ] && MODEL="N/A"
[ -z "$VERSION" ] && VERSION="N/A"

if [ -z "$SERIAL" ] && [ "$IS_ROOT" -eq 1 ] && command -v dmidecode >/dev/null 2>&1; then
    SERIAL=$(dmidecode -s system-serial-number 2>/dev/null | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
fi
if [ -z "$SERIAL" ]; then
    [ "$IS_ROOT" -eq 0 ] && SERIAL="Restricted (Run with sudo to view)" || SERIAL="N/A"
fi

HOSTNAME_VAL=$(hostname 2>/dev/null || read_sys /proc/sys/kernel/hostname)
[ -z "$HOSTNAME_VAL" ] && HOSTNAME_VAL="N/A"

# 2. LINUX OS VERSION & REGION
DISTRO_NAME=""
CODENAME=""
if [ -r /etc/os-release ]; then
    DISTRO_NAME=$(awk -F= '/^PRETTY_NAME=/{gsub(/"/,"",$2); print $2; exit}' /etc/os-release)
    [ -z "$DISTRO_NAME" ] && DISTRO_NAME=$(awk -F= '/^NAME=/{gsub(/"/,"",$2); print $2; exit}' /etc/os-release)
    CODENAME=$(awk -F= '/^VERSION_CODENAME=/{gsub(/"/,"",$2); print $2; exit}' /etc/os-release)
    [ -z "$CODENAME" ] && CODENAME=$(awk -F= '/^VERSION_ID=/{gsub(/"/,"",$2); print $2; exit}' /etc/os-release)
fi
[ -z "$DISTRO_NAME" ] && DISTRO_NAME=$(uname -s)
[ -z "$CODENAME" ] && CODENAME="N/A"
KERNEL_VER=$(uname -r)
ARCH=$(uname -m)
LANG_REGION="${LANG:-Unknown}"

# 3. PROCESSOR & MEMORY
CPU_MODELS=$(awk -F: '
    tolower($1) ~ /^model name/ {
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2)
        if ($2 != "" && !seen[$2]++) {
            out = (out == "" ? $2 : out ", " $2)
        }
    }
    END { print out }
' /proc/cpuinfo 2>/dev/null)

if [ -z "$CPU_MODELS" ] && command -v lscpu >/dev/null 2>&1; then
    CPU_MODELS=$(lscpu 2>/dev/null | awk -F: '/Model name:/{gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit}')
fi
[ -z "$CPU_MODELS" ] && CPU_MODELS="N/A"

MEM_KB=$(awk '/^MemTotal:/{print $2; exit}' /proc/meminfo 2>/dev/null)
MEM_BYTES=$(( ${MEM_KB:-0} * 1024 ))
MEM_GB=$(to_gb "$MEM_BYTES" 2)

DMI_MEM=""
if [ "$IS_ROOT" -eq 1 ] && command -v dmidecode >/dev/null 2>&1; then
    DMI_MEM=$(dmidecode -t memory 2>/dev/null | awk '
        BEGIN { RS="Memory Device"; FS="\n" }
        NR > 1 {
            size=""; mtype=""; cspeed=""; speed=""
            for (i=1; i<=NF; i++) {
                if ($i ~ /^[[:space:]]*Size:/) { sub(/^[[:space:]]*Size:[[:space:]]*/, "", $i); size=$i }
                if ($i ~ /^[[:space:]]*Type:/) { sub(/^[[:space:]]*Type:[[:space:]]*/, "", $i); mtype=$i }
                if ($i ~ /^[[:space:]]*Configured Memory Speed:/) { sub(/^[[:space:]]*Configured Memory Speed:[[:space:]]*/, "", $i); cspeed=$i }
                if ($i ~ /^[[:space:]]*Speed:/) { sub(/^[[:space:]]*Speed:[[:space:]]*/, "", $i); speed=$i }
            }
            if (size == "" || size ~ /^(No Module Installed|Not Installed|Unknown|0 MB|0 B)$/) next
            slots++
            if (mtype != "" && mtype != "Unknown" && mtype != "Other" && !seen_t[mtype]++) {
                types = (types == "" ? mtype : types "/" mtype)
            }
            s = (cspeed != "" && cspeed != "Unknown" && cspeed != "Configured") ? cspeed : speed
            if (s != "" && s !~ /^(Unknown|Configured|0 MT\/s|0 MHz)$/ && !seen_s[s]++) {
                speeds = (speeds == "" ? s : speeds "/" s)
            }
        }
        END {
            if (slots > 0) {
                res = ""
                if (types != "") res = types
                if (speeds != "") res = (res == "" ? speeds : res ", " speeds)
                stick_lbl = (slots == 1) ? "Stick" : "Sticks"
                res = (res == "" ? slots " " stick_lbl : res ", " slots " " stick_lbl)
                print res
            }
        }
    ')
fi

if [ -n "$DMI_MEM" ]; then
    RAM_SUMMARY="$MEM_GB GB ($DMI_MEM)"
elif [ "$IS_ROOT" -eq 0 ]; then
    RAM_SUMMARY="$MEM_GB GB (Run with sudo for DDR details)"
else
    RAM_SUMMARY="$MEM_GB GB (DDR info unavailable)"
fi

# 4. BATTERY & POWER (LAPTOP AUTO-DETECTION ONLY)
CHASSIS_TYPE=$(read_sys "$DMI_BASE/chassis_type")
IS_LAPTOP=0
case "$CHASSIS_TYPE" in
    8|9|10|11|14|30|31|32) IS_LAPTOP=1 ;;
esac

BAT_PATHS=()
for b in /sys/class/power_supply/BAT*; do
    [ -d "$b" ] && BAT_PATHS+=("$b")
done
[ "${#BAT_PATHS[@]}" -gt 0 ] && IS_LAPTOP=1

BATTERY_SECTION=""
if [ "$IS_LAPTOP" -eq 1 ]; then
    BATTERY_SECTION=$'\n=== BATTERY & POWER ===\n'
    if [ "${#BAT_PATHS[@]}" -eq 0 ]; then
        BATTERY_SECTION+="Status : Laptop chassis detected, but no battery installed."
    else
        idx=0
        for bat in "${BAT_PATHS[@]}"; do
            b_name=$(basename "$bat")
            b_vendor=$(read_sys "$bat/manufacturer")
            b_model=$(read_sys "$bat/model_name")
            b_tech=$(read_sys "$bat/technology")
            b_status=$(read_sys "$bat/status")
            b_cap=$(read_sys "$bat/capacity")
            b_cycles=$(read_sys "$bat/cycle_count")

            # Energy (uWh) or Charge (uAh) health calculation
            e_full=$(read_sys "$bat/energy_full")
            e_des=$(read_sys "$bat/energy_full_design")
            unit_lbl="Wh"
            if [ -z "$e_full" ] || [ -z "$e_des" ]; then
                e_full=$(read_sys "$bat/charge_full")
                e_des=$(read_sys "$bat/charge_full_design")
                unit_lbl="Ah"
            fi

            b_health="N/A"
            b_cap_detail="N/A"
            if [ -n "$e_full" ] && [ -n "$e_des" ] && [ "$e_des" -gt 0 ] 2>/dev/null; then
                b_health=$(awk -v f="$e_full" -v d="$e_des" 'BEGIN { printf "%.1f%%", (f / d) * 100 }')
                b_cap_detail=$(awk -v f="$e_full" -v d="$e_des" -v u="$unit_lbl" 'BEGIN {
                    printf "%.2f / %.2f %s", f / 1000000.0, d / 1000000.0, u
                }')
            fi

            v_now=$(read_sys "$bat/voltage_now")
            b_volt="N/A"
            if [ -n "$v_now" ] && [ "$v_now" -gt 0 ] 2>/dev/null; then
                b_volt=$(awk -v v="$v_now" 'BEGIN { printf "%.2f V", v / 1000000.0 }')
            fi

            # Fallback to upower if sysfs hides health/cycles
            if [ "$b_health" = "N/A" ] && command -v upower >/dev/null 2>&1; then
                up_dev=$(upower -e 2>/dev/null | grep -i "$b_name" | head -n1)
                if [ -n "$up_dev" ]; then
                    up_out=$(upower -i "$up_dev" 2>/dev/null)
                    up_cap=$(echo "$up_out" | awk -F: '/capacity:/{gsub(/^[[:space:]]+/,"",$2); print $2; exit}')
                    [ -n "$up_cap" ] && b_health="$up_cap"
                fi
            fi

            [ "$idx" -gt 0 ] && BATTERY_SECTION+=$'\n\n'
            BATTERY_SECTION+="[$b_name]"
            [ -n "$b_vendor" ] || [ -n "$b_model" ] && BATTERY_SECTION+=$'\n'"  Model/Vendor    : ${b_vendor:-Unknown} ${b_model}"
            [ -n "$b_tech" ] && BATTERY_SECTION+=$'\n'"  Technology      : $b_tech"
            BATTERY_SECTION+=$'\n'"  State / Charge  : ${b_status:-Unknown} (${b_cap:-N/A}%)"
            BATTERY_SECTION+=$'\n'"  Battery Health  : $b_health ($b_cap_detail)"
            BATTERY_SECTION+=$'\n'"  Cycle Count     : ${b_cycles:-N/A}"
            BATTERY_SECTION+=$'\n'"  Current Voltage : $b_volt"
            idx=$((idx + 1))
        done
    fi
fi

# 5. STORAGE (PHYSICAL DISKS + COMPACT FREE SPACE)
DISK_TABLE=""
if command -v lsblk >/dev/null 2>&1; then
    DISK_LINES=$(lsblk -P -b -d -o NAME,MODEL,SIZE,ROTA,TRAN,TYPE 2>/dev/null | awk '
        function get_val(line, key,    re, s) {
            re = key "=\"[^\"]*\""
            if (match(line, re)) {
                s = substr(line, RSTART + length(key) + 2, RLENGTH - length(key) - 3)
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", s)
                return s
            }
            return ""
        }
        {
            dtype = get_val($0, "TYPE")
            if (dtype != "disk") next
            name = get_val($0, "NAME")
            model = get_val($0, "MODEL")
            if (model == "") model = (name != "" ? name : "Unknown Drive")
            size_b = get_val($0, "SIZE") + 0
            size_gb = sprintf("%.0f GB", size_b / 1073741824.0)
            tran = tolower(get_val($0, "TRAN"))
            rota = get_val($0, "ROTA")

            if (tran == "nvme" || tolower(name) ~ /nvme/) kind = "SSD NVMe"
            else if (rota == "0") kind = "SSD"
            else if (rota == "1") kind = "HDD"
            else kind = (tran != "" ? toupper(tran) : "Unknown")

            printf "%s\t%s\t%s\n", model, size_gb, kind
        }
    ')

    if [ -n "$DISK_LINES" ]; then
        DISK_TABLE=$(printf "Model\tCapacity\tType\n-----\t--------\t----\n%s\n" "$DISK_LINES" | awk -F'\t' '
            {
                for (i=1; i<=NF; i++) {
                    rows[NR, i] = $i
                    if (length($i) > w[i]) w[i] = length($i)
                }
                if (NF > maxf) maxf = NF
            }
            END {
                for (r=1; r<=NR; r++) {
                    line = ""
                    for (c=1; c<=maxf; c++) {
                        pad = (c < maxf) ? w[c] + 2 : 0
                        line = line sprintf("%-*s", pad, rows[r, c])
                    }
                    sub(/[[:space:]]+$/, "", line)
                    print line
                }
            }
        ')
    fi
fi

VOL_LIST=$(df -kP 2>/dev/null | awk '
    NR > 1 && $1 ~ /^\/dev\// {
        dev = $1; total_k = $2; avail_k = $4; mnt = $6
        if (mnt ~ /^\/(snap|boot\/efi|run)/) next
        if (seen[dev]++ || total_k <= 0) next
        free_gb = avail_k / 1048576.0
        tot_gb  = total_k / 1048576.0
        pct     = (avail_k / total_k) * 100.0
        item = sprintf("%s %.1f/%.1f GB (%.0f%%)", mnt, free_gb, tot_gb, pct)
        out = (out == "" ? item : out ", " item)
    }
    END { print (out == "" ? "N/A" : out) }
')

# 6. NETWORK ADAPTERS
PRIMARY_DNS_SUFFIX=$(awk '/^(search|domain)[[:space:]]+/ {print $2; exit}' /etc/resolv.conf 2>/dev/null)
[ -z "$PRIMARY_DNS_SUFFIX" ] && PRIMARY_DNS_SUFFIX="None"

GLOBAL_DNS=$(awk '/^nameserver[[:space:]]+/ {
    if (!seen[$2]++) out = (out == "" ? $2 : out ", " $2)
} END { print out }' /etc/resolv.conf 2>/dev/null)

NET_BLOCK=""
if command -v ip >/dev/null 2>&1; then
    # Collect active non-loopback IPv4 interfaces
    IFACES=$(ip -4 -o addr show scope global 2>/dev/null | awk '{print $2}' | sort -u)
    SORTED_LIST=""
    for iface in $IFACES; do
        [ "$iface" = "lo" ] && continue
        if [ -d "/sys/class/net/$iface/wireless" ] || [[ "$iface" =~ ^wl ]]; then
            prio=1
        elif [[ "$iface" =~ ^(en|eth|usb) ]]; then
            prio=0
        else
            prio=2
        fi
        SORTED_LIST+="${prio}|${iface}"$'\n'
    done

    ORDERED_IFACES=$(echo "$SORTED_LIST" | grep -v '^$' | sort -t'|' -k1,1n -k2,2 | cut -d'|' -f2)

    net_idx=0
    for iface in $ORDERED_IFACES; do
        ADDR_LINES=$(ip -4 -o addr show dev "$iface" scope global 2>/dev/null)
        [ -z "$ADDR_LINES" ] && continue

        IPV4_STR=""
        MASK_STR=""
        IS_DHCP=0

        while IFS= read -r aline; do
            cidr=$(echo "$aline" | awk '{print $4}')
            ip_only="${cidr%/*}"
            prefix="${cidr#*/}"
            mask=$(cidr_to_mask "$prefix")
            IPV4_STR="${IPV4_STR:+$IPV4_STR, }$ip_only"
            MASK_STR="${MASK_STR:+$MASK_STR, }$mask"
            echo "$aline" | grep -qw "dynamic" && IS_DHCP=1
        done <<< "$ADDR_LINES"

        GW_STR=$(ip -4 route show default dev "$iface" 2>/dev/null | awk '/default via/{
            if (!seen[$3]++) out = (out == "" ? $3 : out ", " $3)
        } END { print out }')
        [ -z "$GW_STR" ] && GW_STR="N/A"

        DHCP_SERVER=""
        if [ "$IS_DHCP" -eq 1 ]; then
            ifindex=$(read_sys "/sys/class/net/$iface/ifindex")
            # 1. systemd-networkd lease
            if [ -n "$ifindex" ] && [ -r "/run/systemd/netif/leases/$ifindex" ]; then
                DHCP_SERVER=$(awk -F= '/^SERVER_ADDRESS=/{print $2; exit}' "/run/systemd/netif/leases/$ifindex")
            fi
            # 2. NetworkManager internal lease
            if [ -z "$DHCP_SERVER" ] && [ -n "$ifindex" ] && [ -d /run/NetworkManager ]; then
                DHCP_SERVER=$(grep -h "^SERVER_ADDRESS=" /run/NetworkManager/*"$ifindex"* 2>/dev/null | head -n1 | cut -d= -f2)
            fi
            # 3. dhclient / dhcpcd leases (Debian, RHEL, Slackware, SUSE)
            if [ -z "$DHCP_SERVER" ]; then
                DHCP_SERVER=$(grep -h "dhcp-server-identifier" \
                    /var/lib/dhcp/dhclient*"$iface"*.leases \
                    /var/lib/dhclient/dhclient*"$iface"*.leases \
                    /var/lib/NetworkManager/dhclient*"$iface"*.lease \
                    /var/lib/wicked/lease*"$iface"*.xml 2>/dev/null | \
                    grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}' | tail -n1)
            fi
            DHCP_STR="${DHCP_SERVER:-Enabled (Lease IP Hidden)}"
        else
            DHCP_STR="Disabled (Static)"
        fi

        DNS_STR=""
        if command -v resolvectl >/dev/null 2>&1; then
            DNS_STR=$(resolvectl dns "$iface" 2>/dev/null | sed -E 's/^Link [0-9]+ \([^)]+\):[[:space:]]*//' | tr ' ' ', ')
        fi
        [ -z "$DNS_STR" ] && DNS_STR="${GLOBAL_DNS:-N/A}"

        MAC_ADDR=$(read_sys "/sys/class/net/$iface/address")
        MAC_ADDR=$(echo "${MAC_ADDR:-N/A}" | tr '[:lower:]' '[:upper:]')

        [ "$net_idx" -gt 0 ] && NET_BLOCK+=$'\n\n'
        NET_BLOCK+="[$iface]"
        NET_BLOCK+=$'\n'"  IPv4 Address    : $IPV4_STR"
        NET_BLOCK+=$'\n'"  Subnet Mask     : $MASK_STR"
        NET_BLOCK+=$'\n'"  Default Gateway : $GW_STR"
        NET_BLOCK+=$'\n'"  DHCP Server     : $DHCP_STR"
        NET_BLOCK+=$'\n'"  DNS Servers     : $DNS_STR"
        NET_BLOCK+=$'\n'"  MAC Address     : $MAC_ADDR"
        net_idx=$((net_idx + 1))
    done
fi

# 7. ASSEMBLE REPORT & SAVE TO USER HOME
REPORT="=== PC INFO (LINUX) ===
Vendor       : $VENDOR
Model        : $MODEL
Version      : $VERSION
SerialNumber : $SERIAL
Hostname     : $HOSTNAME_VAL

=== LINUX OS VERSION ===
Distribution   : $DISTRO_NAME
Codename/ID    : $CODENAME
KernelVersion  : $KERNEL_VER
Architecture   : $ARCH
LanguageRegion : $LANG_REGION

=== HARDWARE ===
Processor  : $CPU_MODELS
MemoryRAM  : $RAM_SUMMARY"

if [ -n "$BATTERY_SECTION" ]; then
    REPORT+="$BATTERY_SECTION"
fi

REPORT+="

=== PHYSICAL STORAGE ===
${DISK_TABLE:-No physical disks detected.}
Free Space : $VOL_LIST

=== NETWORK ADAPTERS ===
Primary DNS Suffix : $PRIMARY_DNS_SUFFIX

${NET_BLOCK:-No active IPv4 network adapters detected.}"

printf "%s\n" "$REPORT"

TARGET_DIR=$(get_user_home)
FILE_PATH="${TARGET_DIR}/PC-INFO-${HOSTNAME_VAL}.txt"
printf "%s\n" "$REPORT" > "$FILE_PATH"

if [ -n "$SUDO_UID" ] && [ -n "$SUDO_GID" ]; then
    chown "$SUDO_UID:$SUDO_GID" "$FILE_PATH" 2>/dev/null
fi

printf "\n========================================================\n"
printf "File saved to: %s\n" "$FILE_PATH"
printf "========================================================\n"
