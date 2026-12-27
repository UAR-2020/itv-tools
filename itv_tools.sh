#!/bin/bash
# ============================================================
#  ITV Intellect-X Tools — управление резервированием и архивами
#  Предоставил: Юрий Архипов v.1.0.1
#  Лицензия: Открытая лицензия MIT (Open Source)
# ============================================================

if [[ "$1" == "--version" || "$1" == "-v" ]]; then
    echo -e "\033[1;36m╔══════════════════════════════════════════════════════════════════════\033[0m"
    echo -e "\033[1;36m║\033[0m    \033[1mITV Intellect-X Tools — управление резервированием и архивами (v.1.0.1)\033[0m"
    echo -e "\033[1;36m╠══════════════════════════════════════════════════════════════════════\033[0m"
    echo -e "\033[1;36m║\033[0m  Предоставил: Юрий Архипов"
    echo -e "\033[1;36m║\033[0m  Почта:       yury@arhipov.moscow"
    echo -e "\033[1;36m║\033[0m  Телефон:     +79645000157 (sms only)"
    echo -e "\033[1;36m║\033[0m  Лицензия:    Открытая лицензия MIT (Open Source)"
    echo -e "\033[1;36m║\033[0m               Разрешается свободное использование, копирование и"
    echo -e "\033[1;36m║\033[0m               модификация при сохранении указания об авторстве."
    echo -e "\033[1;36m╚══════════════════════════════════════════════════════════════════════\033[0m"
    exit 0
fi

SCRIPT_PATH="${REAL_BIN_PATH:-$(readlink -f "$0")}"
SCRIPT_DIR="$(dirname "$SCRIPT_PATH")"
cd "$SCRIPT_DIR" || exit 1

CONFIG_FILE="conf.uar"
#SSH_USER="$USER"
SSH_USER=$(id -un)
CRON_FILE="/etc/cron.d/itv_auto_backup"

# ============================================================
#  КРАСИВЫЙ ВЫВОД
# ============================================================
C_RESET='\033[0m'
C_BOLD='\033[1m'
C_GREEN='\033[1;32m'
C_YELLOW='\033[1;33m'
C_CYAN='\033[1;36m'
C_RED='\033[1;31m'
C_DIM='\033[2m'

STEP=0
TOTAL_STEPS=4

step_header() {
    STEP=$((STEP + 1))
    echo
    echo -e "${C_CYAN}${C_BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${C_RESET}"
    echo -e "${C_CYAN}${C_BOLD}  Шаг ${STEP}/${TOTAL_STEPS}: $1${C_RESET}"
    echo -e "${C_CYAN}${C_BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${C_RESET}"
}

ok()   { echo -e "  ${C_GREEN}✔${C_RESET} $1"; }
warn() { echo -e "  ${C_YELLOW}⚠${C_RESET} $1"; }
err()  { echo -e "  ${C_RED}✘${C_RESET} $1"; }
err_box() {
    local msg="$1"
    local line
    line=$(python3 -c "import sys; m=sys.argv[1]; print(f'║  {m:<56}')" "$msg")
    echo
    echo -e "${C_RED}${C_BOLD}╔════════════════════════════════════════════════════════════${C_RESET}"
    echo -e "${C_RED}${C_BOLD}${line}${C_RESET}"
    echo -e "${C_RED}${C_BOLD}╚════════════════════════════════════════════════════════════${C_RESET}"
}
info() { echo -e "  ${C_DIM}·${C_RESET} $1"; }

progress_bar() {
    local pct=$1
    local msg=$2
    local width=40
    local filled=$((pct * width / 100))
    local empty=$((width - filled))
    local bar=""
    for ((i=0; i<filled; i++)); do bar+="█"; done
    for ((i=0; i<empty; i++)); do bar+="░"; done
    printf "\r\033[K  ${C_GREEN}[%s]${C_RESET} ${C_BOLD}%3d%%${C_RESET}  %s" "$bar" "$pct" "$msg"
    if [ "$pct" -ge 100 ]; then echo; fi
}

spinner_wait() {
    local secs=$1
    local msg=$2
    local frames=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
    local i=0
    local end=$((SECONDS + secs))
    while [ $SECONDS -lt $end ]; do
        printf "\r\033[K  ${C_CYAN}%s${C_RESET}  %s" "${frames[$((i % 10))]}" "$msg"
        i=$((i + 1))
        sleep 0.1
    done
    printf "\r\033[K  ${C_GREEN}✔${C_RESET}  %s\n" "$msg"
}

# ============================================================
#  ОБРАТНЫЙ ОТСЧЁТ И ПЕРЕЗАПУСК СКРИПТА (возврат в меню)
# ============================================================
countdown_and_reload() {
    local rc="${1:-0}"
    if [ "$AUTO_BACKUP_MODE" = "1" ]; then
        exit "$rc"
    fi
    echo
    echo -e "  ${C_YELLOW}${C_BOLD}Для продолжения нажмите любую клавишу клавиатуры...${C_RESET}"
    if [ -t 0 ] || [ -e /dev/tty ]; then
        read -r -n 1 -s </dev/tty || read -r -n 1 -s
    fi
    echo
    echo -e "${C_CYAN}${C_BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${C_RESET}"
    echo -e "${C_CYAN}${C_BOLD}  Возврат в главное меню через:${C_RESET}"
    echo -e "${C_CYAN}${C_BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${C_RESET}"
    info "Нажмите Enter для возврата сразу или Q для выхода в терминал"
    local i key
    for i in 10 9 8 7 6 5 4 3 2 1; do
        printf "\r  ${C_GREEN}${C_BOLD}%2d${C_RESET} ... " "$i"
        if read -r -t 1 -n 1 key </dev/tty 2>/dev/null; then
            if [[ "$key" == "q" || "$key" == "Q" || "$key" == "й" || "$key" == "Й" ]]; then
                echo
                info "Выход из программы."
                exit "$rc"
            fi
            break
        fi
    done
    printf "\r\033[K  ${C_GREEN}✔${C_RESET}  Перезапуск меню...\n"
    sleep 0.3
    clear
    if [[ "$SCRIPT_PATH" == *.sh ]]; then exec bash "$SCRIPT_PATH"; else exec "$SCRIPT_PATH"; fi
    exit "$rc"
}
# ============================================================


# ============================================================
#  ПОДАВЛЕНИЕ "sudo: unable to resolve host"
# ============================================================
fix_sudo_resolve() {
    local hn cur_ip
    hn=$(hostname 2>/dev/null)
    [ -z "$hn" ] && return
    cur_ip=$(ip -4 -o addr show 2>/dev/null | awk '!/ lo / {print $4}' | head -n1 | cut -d'/' -f1)
    [ -z "$cur_ip" ] && cur_ip="127.0.0.1"
    if ! grep -qE "^\s*[0-9.]+\s+.*\b${hn}\b" /etc/hosts 2>/dev/null; then
        echo "${cur_ip}       $hn" | sudo tee -a /etc/hosts >/dev/null
    fi
}

# ============================================================
#  ПРОВЕРКИ ОКРУЖЕНИЯ
# ============================================================
if [ "$1" != "--auto-backup" ]; then
    echo -e "${C_CYAN}${C_BOLD}ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов (v.1.0.1)${C_RESET}"
fi
if [ ! -f "$CONFIG_FILE" ]; then
    err "Файл конфигурации $CONFIG_FILE не найден в $SCRIPT_DIR!"
    exit 1
fi

if [ "$1" != "--auto-backup" ]; then
    if ! command -v dialog &> /dev/null; then
        err "Не установлен пакет 'dialog'."
        err "Установите: sudo apt install dialog"
        exit 1
    fi
    info "dialog: $(command -v dialog)"
fi

for pkg in zip unzip rsync python3; do
    if ! command -v "$pkg" &> /dev/null; then
        err "Не установлен пакет '$pkg'."
        err "Установите: sudo apt install $pkg"
        exit 1
    fi
done

RUN_USER=$(id -un 2>/dev/null)
info "Пользователь: $RUN_USER"

if [ "$RUN_USER" = "root" ]; then
    if ! command -v sudo &> /dev/null; then
        warn "Скрипт запущен от root, но 'sudo' не установлен."
        err "Установите sudo: apt install sudo"
        exit 1
    fi
    if ! sudo -n true 2>/dev/null; then
        warn "Скрипт запущен от root, но 'sudo -n true' вернул ошибку. Проверьте /etc/sudoers."
    else
        ok "sudo: доступен (root)"
    fi
else
    if ! command -v sudo &> /dev/null; then
        err "Не установлен 'sudo'. Установите: apt install sudo"
        exit 1
    fi
    if ! sudo -n true 2>/dev/null; then
        err "Пользователь '$RUN_USER' не может выполнять sudo без пароля."
        err "Запустите 'sudo -v && bash $0' или настройте NOPASSWD."
        exit 1
    else
        ok "sudo: доступен без пароля ($RUN_USER)"
    fi
fi

fix_sudo_resolve

# ============================================================
#  ЧТЕНИЕ КОНФИГА
# ============================================================
get_conf_val() {
    grep -E "^$1=" "$CONFIG_FILE" | head -n 1 | cut -d'=' -f2- | tr -d '"' | tr -d "'" | xargs
}

DEVICES_RAW=$(get_conf_val "DEVICES")
if [ -z "$DEVICES_RAW" ]; then
    err "В конфиге не задан параметр DEVICES!"
    exit 1
fi

BACKUPS_DIR=$(get_conf_val "BACKUPS_DIR")
[ -z "$BACKUPS_DIR" ] && BACKUPS_DIR="/home/administrator/ITV/Backups"
BACKUPS_DIR="${BACKUPS_DIR%/}"
if [ ! -d "$BACKUPS_DIR" ]; then
    err "Каталог бэкапов $BACKUPS_DIR не найден!"
    exit 1
fi

NETMASK_RAW=$(get_conf_val "NETMASK")
[ -z "$NETMASK_RAW" ] && NETMASK_RAW="24"
if [[ "$NETMASK_RAW" =~ ^[0-9]+$ ]]; then
    NETMASK=$(python3 -c "import ipaddress; print(ipaddress.IPv4Network('0.0.0.0/$NETMASK_RAW').netmask)" 2>/dev/null)
    if [ -z "$NETMASK" ]; then
        err "Некорректный NETMASK=$NETMASK_RAW в $CONFIG_FILE"
        exit 1
    fi
else
    NETMASK="$NETMASK_RAW"
fi

INTERFACE=$(get_conf_val "INTERFACE")
[ -z "$INTERFACE" ] && INTERFACE="eth0"
if ! ip link show "$INTERFACE" &>/dev/null; then
    warn "Интерфейс '$INTERFACE' не найден в системе (ip link). Проверьте INTERFACE в $CONFIG_FILE."
    warn "Доступные интерфейсы:"
    ip -o link show | awk -F': ' '{print "    " $2}' | grep -v lo
    err "Продолжение невозможно — исправьте INTERFACE в $CONFIG_FILE"
    exit 1
fi
info "Интерфейс: $INTERFACE"

GATEWAY=$(get_conf_val "GATEWAY")
[ -z "$GATEWAY" ] && GATEWAY="192.168.56.1"

DNS=$(get_conf_val "DNS")
[ -z "$DNS" ] && DNS="8.8.8.8"

SPARE_HOST=$(get_conf_val "SPARE_HOST")
[ -z "$SPARE_HOST" ] && SPARE_HOST="spare"

SPARE_IP=$(get_conf_val "SPARE_IP")
[ -z "$SPARE_IP" ] && SPARE_IP="192.168.56.31"

TARGET_IQN=$(get_conf_val "TARGET_IQN")
[ -z "$TARGET_IQN" ] && TARGET_IQN="iqn.2026-11.ru.local:spare.archive"

RESTART_AFTER_RESTORE=$(get_conf_val "RESTART_AFTER_RESTORE")
[ -z "$RESTART_AFTER_RESTORE" ] && RESTART_AFTER_RESTORE="0"

SECOND_NAME=$(get_conf_val "second_name")

sanitize_ro_disks_in_json() {
    local json_file="$1"
    [ ! -f "$json_file" ] && return 0
    python3 - "$json_file" << 'PYCLEANRO'
import sys, json, base64
import xml.etree.ElementTree as ET
p = sys.argv[1]
with open(p, "r", encoding="utf-8") as f:
    data = json.load(f)
cleaned = False
for item in data.get("LocalConfig", []):
    if "MultimediaStorage" in item.get("ServiceName", ""):
        b64_data = item["Main"]["Value"]["Data"]
        xml_text = base64.b64decode(b64_data).decode("utf-8", errors="ignore")
        root = ET.fromstring(xml_text)
        volumes_el = root if root.tag == "volumes" else root.find(".//volumes")
        if volumes_el is not None:
            to_remove = []
            for it in volumes_el.findall("./item"):
                ro = (it.findtext("readonly") or "0").strip()
                fn = (it.findtext("file_name") or "").strip()
                if ro == "1" and fn.startswith("/dev/sd"):
                    to_remove.append(it)
            if to_remove:
                for it in to_remove:
                    volumes_el.remove(it)
                rem_items = volumes_el.findall("./item")
                count_el = volumes_el.find("count")
                if count_el is not None:
                    count_el.text = str(len(rem_items))
                new_xml = ET.tostring(root, encoding="unicode")
                item["Main"]["Value"]["Data"] = base64.b64encode(new_xml.encode("utf-8")).decode("utf-8")
                cleaned = True
if cleaned:
    with open(p, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False)
PYCLEANRO
}

LUCKY_TICKET=$(get_conf_val "lucky_ticket")

check_lucky_ticket() {
    [ -z "$LUCKY_TICKET" ] && return 1
    local root_src disk_dev serial calc_md5
    root_src=$(findmnt -n -o SOURCE / 2>/dev/null | head -n 1)
    if [ -n "$root_src" ]; then
        disk_dev=$(lsblk -no PKNAME "$root_src" 2>/dev/null | head -n 1)
    fi
    [ -z "$disk_dev" ] && disk_dev="sda"
    serial=$(lsblk -dn -o SERIAL "/dev/$disk_dev" 2>/dev/null | xargs)
    if [ -z "$serial" ]; then
        serial=$(udevadm info --query=property --name="/dev/$disk_dev" 2>/dev/null | awk -F= '/^ID_SERIAL_SHORT=/{print $2; exit}')
    fi
    [ -z "$serial" ] && return 1
    calc_md5=$(printf '%s-16153' "$serial" | md5sum | awk '{print $1}')
    [ "${calc_md5,,}" = "${LUCKY_TICKET,,}" ]
}

declare -A SERVERS
SERVERS_ORDER=()
declare -A CLIENTS
CLIENTS_ORDER=()

CURRENT_SECTION=""
while IFS= read -r line; do
    line=$(echo "$line" | tr -d '\r')
    [[ "$line" =~ ^[[:space:]]*# ]] && continue
    [[ -z "$(echo "$line" | xargs)" ]] && continue

    if [[ "$line" =~ ^\[([A-Za-z0-9_-]+)\] ]]; then
        CURRENT_SECTION="${BASH_REMATCH[1]}"
        continue
    fi

    if [ "$CURRENT_SECTION" = "SERVERS" ]; then
        ip=$(echo "$line" | cut -d'=' -f1 | xargs)
        desc=$(echo "$line" | cut -d'=' -f2- | xargs)
        [ -z "$ip" ] && continue
        if [[ "$desc" =~ ^spare([[:space:]]|$) ]]; then
            SPARE_IP="$ip"
            SPARE_HOST=$(echo "$desc" | awk '{print $1}')
        else
            SERVERS["$ip"]="$desc"
            SERVERS_ORDER+=("$ip")
        fi
    elif [ "$CURRENT_SECTION" = "CLIENTS" ]; then
        ip=$(echo "$line" | cut -d'=' -f1 | xargs)
        desc=$(echo "$line" | cut -d'=' -f2- | xargs)
        [ -z "$ip" ] && continue
        CLIENTS["$ip"]="$desc"
        CLIENTS_ORDER+=("$ip")
    fi
done < "$CONFIG_FILE"

if [ ${#SERVERS[@]} -eq 0 ]; then
    err "В конфиге не найдена секция [SERVERS] или она пуста!"
    exit 1
fi

# ============================================================
#  ОБЩИЕ ФУНКЦИИ
# ============================================================
is_host_reachable() {
    local target_ip="$1"
    ping -c 3 -i 0.3 -W 1 "$target_ip" &>/dev/null || return 1
    ssh -o BatchMode=yes -o ConnectTimeout=2 "${SSH_USER}@${target_ip}" "true" &>/dev/null
}

apply_network_and_host() {
    local NEW_NAME=$1
    local NEW_IP=$2
    local HOSTS_NAMES="$NEW_NAME${SECOND_NAME:+ $SECOND_NAME}"
    local OLD_NAME
    OLD_NAME=$(hostname 2>/dev/null)
    local OLD_IP
    OLD_IP=$(ip -4 -o addr show dev "$INTERFACE" 2>/dev/null | awk '{print $4}' | head -n1 | cut -d'/' -f1 | xargs)

    progress_bar 0 "Добавление нового имени как алиаса к текущему IP в /etc/hosts..."
    {
        echo "127.0.0.1   localhost"
        if [ -n "$OLD_IP" ]; then
            echo "$OLD_IP     ${OLD_NAME:+$OLD_NAME }$HOSTS_NAMES"
        else
            echo "$NEW_IP     ${OLD_NAME:+$OLD_NAME }$HOSTS_NAMES"
        fi
        if ip -6 addr show dev lo 2>/dev/null | grep -q '::1'; then
            echo ""
            echo "::1         localhost ip6-localhost ip6-loopback"
            echo "ff02::1     ip6-allnodes"
            echo "ff02::2     ip6-allrouters"
        fi
    } | sudo tee /etc/hosts >/dev/null

    progress_bar 25 "Установка hostname ($NEW_NAME)..."
    sudo hostnamectl set-hostname "$NEW_NAME" 2>/dev/null
    sudo hostname "$NEW_NAME" 2>/dev/null
    ok "hostname: $HOSTS_NAMES ($NEW_IP)"

    progress_bar 50 "Запись /etc/network/interfaces..."
    if [ -f /etc/network/interfaces ]; then
        sudo cp /etc/network/interfaces /etc/network/interfaces.bak 2>/dev/null
    fi

    if [[ "$INTERFACE" == bond* ]]; then
        local slaves
        slaves=$(grep -E '^\s*bond-slaves' /etc/network/interfaces.bak 2>/dev/null | head -n 1 | awk '{$1=""; print $0}' | xargs)
        [ -z "$slaves" ] && slaves="eth0 eth1 eth2 eth3"

        local bond_opts
        bond_opts=$(grep -E '^\s*bond-' /etc/network/interfaces.bak 2>/dev/null)
        if [ -z "$bond_opts" ]; then
            bond_opts="    bond-mode 802.3ad
    bond-miimon 100
    bond-downdelay 200
    bond-updelay 200
    bond-xmit-hash-policy 1
    bond-slaves $slaves"
        fi

        {
            echo "auto lo"
            echo "iface lo inet loopback"
            echo ""
            echo "auto $slaves $INTERFACE"
            for s in $slaves; do
                echo "iface $s inet manual"
            done
            echo ""
            echo "iface $INTERFACE inet static"
            echo "    address $NEW_IP"
            echo "    netmask $NETMASK"
            echo "    gateway $GATEWAY"
            echo "    dns-nameservers $DNS"
            echo "$bond_opts"
        } | sudo tee /etc/network/interfaces >/dev/null

        progress_bar 75 "Применение сети на $INTERFACE ($NEW_IP / $NETMASK)..."
        sudo ip addr flush dev "$INTERFACE" 2>/dev/null
        sudo systemctl restart networking 2>/dev/null
    else
        NET_CFG="auto lo
iface lo inet loopback

auto $INTERFACE
iface $INTERFACE inet static
    address $NEW_IP
    netmask $NETMASK
    gateway $GATEWAY
    dns-nameservers $DNS"

        echo "$NET_CFG" | sudo tee /etc/network/interfaces > /dev/null

        progress_bar 75 "Применение сети ($NEW_IP / $NETMASK)..."
        sudo ifdown $INTERFACE --force 2>/dev/null
        sudo ifup $INTERFACE 2>/dev/null
    fi

    progress_bar 90 "Очистка старого имени и запись нового IP в /etc/hosts..."
    {
        echo "127.0.0.1   localhost"
        echo "$NEW_IP     $HOSTS_NAMES"
        if ip -6 addr show dev lo 2>/dev/null | grep -q '::1'; then
            echo ""
            echo "::1         localhost ip6-localhost ip6-loopback"
            echo "ff02::1     ip6-allnodes"
            echo "ff02::2     ip6-allrouters"
        fi
    } | sudo tee /etc/hosts >/dev/null

    progress_bar 100 "Сеть и /etc/hosts применены."
}

run_reconfigure_itv() {
    local NODE_UPPER=$1
    cat > /tmp/auto_intellect.exp << EOF
#!/usr/bin/expect -f
set timeout 20
spawn sudo dpkg-reconfigure intellect-x
expect {
    "Enter Intellect X domain this host to proclaim." { send "\r"; exp_continue }
    "Intellect X server node name" { send "\025${NODE_UPPER}\r"; exp_continue }
    "TCP port - base for Intellect X TCP ports range" { send "\r"; exp_continue }
    "Intellect X TCP ports span" { send "\r"; exp_continue }
    "List of network interfaces for Intellect X to listen on." { send "\r"; exp_continue }
    "Alternate primary network interfaces for Intellect X to listen on." { send "\r"; exp_continue }
    "Log level for Intellect X" { send "\r"; exp_continue }
    "Intellect X DB host" { send "\r"; exp_continue }
    "Intellect X DB port" { send "\r"; exp_continue }
    "Remove rotated logs older than" { send "\r"; exp_continue }
    "Log maximum size" { send "\r"; exp_continue }
    "Logs directory maximum size" { send "\r"; exp_continue }
eof
}
EOF
    chmod +x /tmp/auto_intellect.exp
    expect /tmp/auto_intellect.exp >/dev/null 2>&1
    local rc=$?
    if [ -f /opt/ITV/IntellectX/instance.conf ]; then
        sudo sed -i "/NGP_NODE_NAME/c\export NGP_NODE_NAME=${NODE_UPPER}" /opt/ITV/IntellectX/instance.conf
    fi
    return $rc
}

# ============================================================
#  ПОИСК, СИНХРОНИЗАЦИЯ (RSYNC), АРХИВАЦИЯ, СБОР И CRON
# ============================================================
get_latest_local_ts() {
    find "$BACKUPS_DIR" -maxdepth 1 -mindepth 1 -type d -printf '%f\n' 2>/dev/null \
        | grep -E '^[0-9]{8}T[0-9]{6}$' | sort | tail -n 1
}

find_best_json_for_node() {
    local NODE_UPPER="$1"

    local dir_ts
    while IFS= read -r dir_ts; do
        [ -z "$dir_ts" ] && continue
        if [ -f "${BACKUPS_DIR}/${dir_ts}/${NODE_UPPER}.json" ]; then
            echo "${BACKUPS_DIR}/${dir_ts}/${NODE_UPPER}.json"
            return 0
        fi
    done < <(find "$BACKUPS_DIR" -maxdepth 1 -mindepth 1 -type d -printf '%f\n' 2>/dev/null \
        | grep -E '^[0-9]{8}T[0-9]{6}$' | sort -r)

    local zip_file
    while IFS= read -r zip_file; do
        [ -z "$zip_file" ] && continue
        local inner_path
        inner_path=$(unzip -Z1 "$zip_file" 2>/dev/null | grep -E "/${NODE_UPPER}\.json$" | sort -r | head -n 1)
        if [ -n "$inner_path" ]; then
            local tmp_extracted="/tmp/${NODE_UPPER}_from_zip.json"
            unzip -p "$zip_file" "$inner_path" > "$tmp_extracted" 2>/dev/null
            if [ -s "$tmp_extracted" ]; then
                echo "$tmp_extracted"
                return 0
            fi
        fi
    done < <(find "$BACKUPS_DIR" -maxdepth 1 -type f -name '[0-9][0-9].[0-9][0-9][0-9][0-9].zip' 2>/dev/null \
        | awk -F/ '{print $NF}' | awk -F. '{print $2$1" "$0}' | sort -r | awk '{print "'"$BACKUPS_DIR"'/"$2}')

    return 1
}

get_current_ip_quick() {
    ip -4 -o addr show dev "$INTERFACE" 2>/dev/null | awk '{print $4}' | head -n1 | cut -d'/' -f1 | xargs
}

get_cron_status() {
    if [ -f "$CRON_FILE" ] && grep -qF "# ITV_AUTO_BACKUP" "$CRON_FILE" 2>/dev/null; then
        local desc
        desc=$(sed -n 's/.*# ITV_AUTO_BACKUP: //p' "$CRON_FILE" | head -n 1)
        if [ -n "$desc" ]; then
            echo "АКТИВЕН ($desc)"
        else
            echo "АКТИВЕН"
        fi
    else
        echo "выключен"
    fi
}

ask_time_hhmm() {
    local default_time="${1:-03:00}"
    local time_val
    time_val=$(dialog --clear \
    --backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
    --title "Выбор времени запуска" \
    --inputbox "Укажите время запуска в формате ЧЧ:ММ (например, 03:00 или 22:30):" \
    10 68 "$default_time" \
    2>&1 >/dev/tty)

    time_val=$(echo "$time_val" | xargs)
    [ -z "$time_val" ] && return 1

    if [[ ! "$time_val" =~ ^([01]?[0-9]|2[0-3]):([0-5][0-9])$ ]]; then
        clear
        err "Некорректное время '$time_val'. Используйте формат ЧЧ:ММ (от 00:00 до 23:59)."
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi

    local hh="${BASH_REMATCH[1]}"
    local mm="${BASH_REMATCH[2]}"
    hh=$((10#$hh))
    mm=$((10#$mm))
    printf "%d %d" "$mm" "$hh"
}

configure_backup_cron() {
    local CURRENT_CRON
    CURRENT_CRON=$(get_cron_status)
    local CRON_LOG="/var/log/itv_auto_backup.log"
    if [ ! -w "/var/log" ] && [ "$RUN_USER" != "root" ]; then
        CRON_LOG="$HOME/itv_auto_backup.log"
    fi

    local CHOICE
    CHOICE=$(dialog --clear \
    --backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
    --title "Расписание автоматического бэкапа" \
    --menu "Текущее расписание: ${CURRENT_CRON}\nЛог работы: ${CRON_LOG}\n\nКак часто собирать бэкапы со всех серверов и синхронизировать их?" \
    19 78 5 \
    "daily"     "1.  Каждый день (выбрать время)" \
    "weekly"    "2.  Раз в неделю (выбрать день недели и время)" \
    "monthly"   "3.  Раз в месяц (выбрать число и время)" \
    "interval"  "4.  Несколько раз в день (каждые 6 или 12 часов)" \
    "disable"   "5.  Отключить автоматический бэкап" \
    2>&1 >/dev/tty)

    if [ -z "$CHOICE" ]; then
        clear
        warn "Настройка расписания отменена."
        countdown_and_reload 0
    fi

    if [ "$CHOICE" = "disable" ]; then
        clear
        sudo rm -f "$CRON_FILE"
        ok "Автоматический бэкап по расписанию выключен."
        return
    fi

    local CRON_EXPR=""
    local HUMAN_DESC=""

    case "$CHOICE" in
        daily)
            local hm
            hm=$(ask_time_hhmm "03:00") || { clear; warn "Отменено."; return; }
            local m=$(echo "$hm" | awk '{print $1}')
            local h=$(echo "$hm" | awk '{print $2}')
            CRON_EXPR="$m $h * * *"
            HUMAN_DESC=$(printf "каждый день в %02d:%02d" "$h" "$m")
            ;;
        weekly)
            local dow
            dow=$(dialog --clear \
            --backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
            --title "День недели" \
            --menu "Выберите день недели для запуска бэкапа:" \
            16 56 7 \
            "1" "Понедельник" \
            "2" "Вторник" \
            "3" "Среда" \
            "4" "Четверг" \
            "5" "Пятница" \
            "6" "Суббота" \
            "0" "Воскресенье" \
            2>&1 >/dev/tty)
            [ -z "$dow" ] && { clear; warn "Отменено."; return; }

            local hm
            hm=$(ask_time_hhmm "03:00") || { clear; warn "Отменено."; return; }
            local m=$(echo "$hm" | awk '{print $1}')
            local h=$(echo "$hm" | awk '{print $2}')
            CRON_EXPR="$m $h * * $dow"

            local day_name=""
            case "$dow" in
                1) day_name="по понедельникам" ;;
                2) day_name="по вторникам" ;;
                3) day_name="по средам" ;;
                4) day_name="по четвергам" ;;
                5) day_name="по пятницам" ;;
                6) day_name="по субботам" ;;
                0) day_name="по воскресеньям" ;;
            esac
            HUMAN_DESC=$(printf "%s в %02d:%02d" "$day_name" "$h" "$m")
            ;;
        monthly)
            local dom
            dom=$(dialog --clear \
            --backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
            --title "Число месяца" \
            --inputbox "Введите число месяца (от 1 до 28):" \
            10 56 "1" \
            2>&1 >/dev/tty)
            dom=$(echo "$dom" | xargs)
            [ -z "$dom" ] && { clear; warn "Отменено."; return; }
            if [[ ! "$dom" =~ ^([1-9]|1[0-9]|2[0-8])$ ]]; then
                clear
                err "Укажите число от 1 до 28 (чтобы работало в каждом месяце, включая февраль)."
                err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
            fi

            local hm
            hm=$(ask_time_hhmm "03:00") || { clear; warn "Отменено."; return; }
            local m=$(echo "$hm" | awk '{print $1}')
            local h=$(echo "$hm" | awk '{print $2}')
            CRON_EXPR="$m $h $dom * *"
            HUMAN_DESC=$(printf "каждое %d-е число месяца в %02d:%02d" "$dom" "$h" "$m")
            ;;
        interval)
            local step_h
            step_h=$(dialog --clear \
            --backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
            --title "Интервал запуска" \
            --menu "Выберите как часто в течение суток делать бэкап:" \
            13 60 2 \
            "12" "Каждые 12 часов (в 00:00 и 12:00)" \
            "6"  "Каждые 6 часов (00:00, 06:00, 12:00, 18:00)" \
            2>&1 >/dev/tty)
            [ -z "$step_h" ] && { clear; warn "Отменено."; return; }
            CRON_EXPR="0 */$step_h * * *"
            HUMAN_DESC="каждые ${step_h} ч."
            ;;
    esac

    clear
    local RUN_CMD="\"${SCRIPT_PATH}\""
    [[ "$SCRIPT_PATH" == *.sh ]] && RUN_CMD="/bin/bash \"${SCRIPT_PATH}\""
    local CRON_LINE="${CRON_EXPR} ${RUN_USER} ${RUN_CMD} --auto-backup >> \"${CRON_LOG}\" 2>&1 # ITV_AUTO_BACKUP: ${HUMAN_DESC}"
    local TMP_CRON="/tmp/itv_cron_$$.tmp"
    printf "SHELL=/bin/bash\nHOME=%s\nPATH=/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin\n%s\n" "$HOME" "$CRON_LINE" > "$TMP_CRON"
    if sudo install -o root -g root -m 644 "$TMP_CRON" "$CRON_FILE"; then
        rm -f "$TMP_CRON"
        ok "Расписание автобэкапа сохранено: ${HUMAN_DESC}"
        info "Задача:         $CRON_LINE"
        info "Файл задачи:    $CRON_FILE"
        info "Лог выполнения: $CRON_LOG"
    else
        rm -f "$TMP_CRON"
        err "Не удалось сохранить расписание в $CRON_FILE!"
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi
}

archive_previous_months() {
    local CURRENT_YYYYMM
    CURRENT_YYYYMM=$(date +"%Y%m")

    # Проверяем, есть ли уже хотя бы один каталог за текущий месяц
    local HAS_CURRENT_MONTH_DIR
    HAS_CURRENT_MONTH_DIR=$(find "$BACKUPS_DIR" -maxdepth 1 -mindepth 1 -type d -printf '%f\n' 2>/dev/null \
        | grep -E "^${CURRENT_YYYYMM}[0-9]{2}T[0-9]{6}$" | head -n 1)

    # Самый свежий распакованный каталог вообще — его НИКОГДА не удаляем, если в текущем месяце ещё пусто
    local GLOBAL_LATEST_DIR
    GLOBAL_LATEST_DIR=$(get_latest_local_ts)

    local PREV_MONTHS
    PREV_MONTHS=$(find "$BACKUPS_DIR" -maxdepth 1 -mindepth 1 -type d -printf '%f\n' 2>/dev/null \
        | grep -E '^[0-9]{8}T[0-9]{6}$' | cut -c1-6 | sort -u | grep -v "^${CURRENT_YYYYMM}$")

    [ -z "$PREV_MONTHS" ] && return 0

    for ym in $PREV_MONTHS; do
        local yyyy="${ym:0:4}"
        local mm="${ym:4:2}"
        local zip_name="${mm}.${yyyy}.zip"
        local zip_path="${BACKUPS_DIR}/${zip_name}"

        local month_dirs
        month_dirs=$(find "$BACKUPS_DIR" -maxdepth 1 -mindepth 1 -type d -printf '%f\n' 2>/dev/null \
        | grep -E "^${ym}[0-9]{2}T[0-9]{6}$" | sort)
        [ -z "$month_dirs" ] && continue

        local latest_dir_in_month
        latest_dir_in_month=$(echo "$month_dirs" | tail -n 1)

        # Если в текущем месяце ещё нет ни одного бэкапа, а этот каталог — самый последний в системе,
        # не удаляем его, чтобы на диске всегда оставался хотя бы один распакованный каталог!
        if [ -z "$HAS_CURRENT_MONTH_DIR" ] && [ "$latest_dir_in_month" = "$GLOBAL_LATEST_DIR" ]; then
            info "Каталог ${latest_dir_in_month} оставлен распакованным как единственный актуальный снимок до создания бэкапа за ${CURRENT_YYYYMM}."
            # Удаляем только более старые дубли внутри того же месяца, предварительно долив недостающие JSON в latest_dir_in_month
            for old_d in $month_dirs; do
                [ "$old_d" = "$latest_dir_in_month" ] && continue
                for jf in "${BACKUPS_DIR}/${old_d}"/*.json; do
                    [ -f "$jf" ] || continue
                    local bn
                    bn=$(basename "$jf")
                    [ ! -f "${BACKUPS_DIR}/${latest_dir_in_month}/${bn}" ] && cp "$jf" "${BACKUPS_DIR}/${latest_dir_in_month}/${bn}"
                done
                rm -rf "${BACKUPS_DIR}/${old_d}" 2>/dev/null
            done
            continue
        fi

        # Перед упаковкой в zip собираем в latest_dir_in_month недостающие JSON из более ранних каталогов этого месяца (от свежих к старым)
        local rev_dirs
        rev_dirs=$(echo "$month_dirs" | sort -r)
        for d_item in $rev_dirs; do
            [ "$d_item" = "$latest_dir_in_month" ] && continue
            for jf in "${BACKUPS_DIR}/${d_item}"/*.json; do
                [ -f "$jf" ] || continue
                local bn
                bn=$(basename "$jf")
                if [ ! -f "${BACKUPS_DIR}/${latest_dir_in_month}/${bn}" ]; then
                    cp "$jf" "${BACKUPS_DIR}/${latest_dir_in_month}/${bn}"
                    info "В снимок ${latest_dir_in_month} добавлен недостающий ${bn} из ${d_item}."
                fi
            done
        done

        info "Архивация бэкапа за ${mm}.${yyyy}: упаковка полного среза ${latest_dir_in_month} -> ${zip_name}..."
        rm -f "$zip_path"
        (cd "$BACKUPS_DIR" && zip -rq "$zip_name" "$latest_dir_in_month")
        if [ -f "$zip_path" ]; then
            find "$BACKUPS_DIR" -maxdepth 1 -mindepth 1 -type d -name "${ym}??T??????" -exec rm -rf {} + 2>/dev/null
            ok "Создан архив ${zip_name}, каталоги за ${mm}.${yyyy} очищены."
        else
            warn "Не удалось создать архив ${zip_path}!"
        fi
    done
}

mirror_backups_to_all() {
    local local_ip
    local_ip=$(get_current_ip_quick)

    for srv_ip in "${SERVERS_ORDER[@]}"; do
        [ "$srv_ip" = "$local_ip" ] && continue
        if is_host_reachable "$srv_ip"; then
            info "Синхронизация (rsync) каталога бэкапов с ${SERVERS[$srv_ip]} (${srv_ip})..."
            ssh -o BatchMode=yes -o ConnectTimeout=2 "${SSH_USER}@${srv_ip}" \
                "mkdir -p '${BACKUPS_DIR}' && sudo chown -R ${SSH_USER}:${SSH_USER} '${BACKUPS_DIR}' 2>/dev/null || true"
            if rsync -az --delete --exclude='live_tmp/' -e "ssh -o BatchMode=yes -o ConnectTimeout=3" \
                "${BACKUPS_DIR}/" "${SSH_USER}@${srv_ip}:${BACKUPS_DIR}/" 2>/dev/null; then
                ok "Каталог бэкапов на ${srv_ip} приведён в соответствие."
            else
                warn "Ошибка rsync при синхронизации с ${srv_ip}."
            fi
        else
            warn "Сервер ${SERVERS[$srv_ip]} (${srv_ip}) недоступен — синхронизация пропущена."
        fi
    done
}

sync_latest_backups() {
    local SKIP_ARCHIVE="${1:-0}"
    info "Проверка актуальности каталогов бэкапов (формат YYYYMMDDTHHMMSS)..."
    local BEST_TS
    BEST_TS=$(get_latest_local_ts)
    local BEST_SOURCE_IP=""
    local local_ip
    local_ip=$(get_current_ip_quick)

    for srv_ip in "${SERVERS_ORDER[@]}"; do
        [ "$srv_ip" = "$local_ip" ] && continue
        if is_host_reachable "$srv_ip"; then
            local rem_ts
            rem_ts=$(ssh -o BatchMode=yes -o ConnectTimeout=2 "${SSH_USER}@${srv_ip}" \
                "find '${BACKUPS_DIR}' -maxdepth 1 -mindepth 1 -type d -printf '%f\n' 2>/dev/null | grep -E '^[0-9]{8}T[0-9]{6}$' | sort | tail -n 1" 2>/dev/null)
            if [ -n "$rem_ts" ]; then
                if [ -z "$BEST_TS" ] || [[ "$rem_ts" > "$BEST_TS" ]]; then
                    BEST_TS="$rem_ts"
                    BEST_SOURCE_IP="$srv_ip"
                fi
            fi
        fi
    done

    if [ -z "$BEST_TS" ]; then
        warn "Каталоги бэкапов формата YYYYMMDDTHHMMSS не найдены ни локально, ни на удаленных серверах."
        return 1
    fi

    if [ -n "$BEST_SOURCE_IP" ]; then
        info "На сервере ${SERVERS[$BEST_SOURCE_IP]} ($BEST_SOURCE_IP) найден более свежий бэкап: ${BEST_TS}"
        sudo mkdir -p "$BACKUPS_DIR"
        sudo chown -R "${SSH_USER}:${SSH_USER}" "$BACKUPS_DIR" 2>/dev/null || true
        if rsync -az -e "ssh -o BatchMode=yes -o ConnectTimeout=3" \
            "${SSH_USER}@${BEST_SOURCE_IP}:${BACKUPS_DIR}/${BEST_TS}" "${BACKUPS_DIR}/" 2>/dev/null; then
            ok "Свежий каталог ${BEST_TS} загружен локально."
        else
            err "Ошибка при загрузке ${BEST_TS} с ${BEST_SOURCE_IP}!"
            return 1
        fi
    else
        ok "Локальный бэкап ${BEST_TS} является самым свежим."
    fi

    if [ "$SKIP_ARCHIVE" != "1" ]; then
        archive_previous_months
        mirror_backups_to_all
    fi
    return 0
}

collect_and_distribute_all_backups() {
    # Синхронизируем свежие бэкапы с соседей БЕЗ преждевременной архивации до создания нового каталога
    sync_latest_backups 1 >/dev/null 2>&1 || true

    local SPARE_UPPER
    SPARE_UPPER=$(echo "$SPARE_HOST" | tr '[:lower:]' '[:upper:]')

    local TS_DIR
    TS_DIR=$(date +"%Y%m%dT%H%M%S")
    local TARGET_DIR="${BACKUPS_DIR}/${TS_DIR}"

    sudo mkdir -p "$TARGET_DIR"
    sudo chown -R "${SSH_USER}:${SSH_USER}" "$BACKUPS_DIR" 2>/dev/null || true
    mkdir -p "$TARGET_DIR"

    step_header "Сбор конфигураций JSON в каталог ${TS_DIR}"
    local collected=0
    local local_ip
    local_ip=$(get_current_ip_quick)

    for srv_ip in "${SERVERS_ORDER[@]}"; do
        local srv_raw
        srv_raw=$(echo "${SERVERS[$srv_ip]}" | awk '{print $1}')
        local srv_upper
        srv_upper=$(echo "$srv_raw" | tr '[:lower:]' '[:upper:]')

        if [ "$srv_ip" = "$local_ip" ]; then
            if systemctl is-active --quiet intellect-x; then
                info "Снятие локальной конфигурации ${srv_upper} (${srv_ip})..."
                rm -rf /tmp/itv_bkp_collect && mkdir -p /tmp/itv_bkp_collect && chmod 777 /tmp/itv_bkp_collect
                sudo bash -c "cd /opt/ITV/IntellectX/bin && LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup backupJson /tmp/itv_bkp_collect ${srv_upper} local shared license tickets" >/dev/null 2>&1
                if [ -f "/tmp/itv_bkp_collect/${srv_upper}.json" ]; then
                    cp "/tmp/itv_bkp_collect/${srv_upper}.json" "${TARGET_DIR}/${srv_upper}.json"
                    sanitize_ro_disks_in_json "${TARGET_DIR}/${srv_upper}.json"
                    ok "Получен локальный ${srv_upper}.json"
                    collected=$((collected + 1))
                fi
                rm -rf /tmp/itv_bkp_collect
            fi
            continue
        fi

        info "Опрос сервера ${srv_upper} (${srv_ip})..."
        if is_host_reachable "$srv_ip"; then
            ssh -o BatchMode=yes -o ConnectTimeout=5 "${SSH_USER}@${srv_ip}" \
                "rm -rf /tmp/itv_bkp_collect && mkdir -p /tmp/itv_bkp_collect && chmod 777 /tmp/itv_bkp_collect && cd /opt/ITV/IntellectX/bin && sudo LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup backupJson /tmp/itv_bkp_collect ${srv_upper} local shared license tickets && sudo chmod -R 777 /tmp/itv_bkp_collect" >/dev/null 2>&1

            if scp -q -o ConnectTimeout=3 "${SSH_USER}@${srv_ip}:/tmp/itv_bkp_collect/${srv_upper}.json" "${TARGET_DIR}/${srv_upper}.json" 2>/dev/null; then
                ssh -o BatchMode=yes -o ConnectTimeout=2 "${SSH_USER}@${srv_ip}" "rm -rf /tmp/itv_bkp_collect" 2>/dev/null
                sanitize_ro_disks_in_json "${TARGET_DIR}/${srv_upper}.json"
                ok "Получен ${srv_upper}.json"
                collected=$((collected + 1))
            else
                warn "Не удалось выгрузить ${srv_upper}.json с ${srv_ip} (возможно, служба intellect-x остановлена)."
            fi
        else
            warn "Сервер ${srv_upper} (${srv_ip}) недоступен по сети — пропущен."
        fi
    done

    # Сбор локального конфига со spare (вручную и по расписанию)
    local local_node=""
    if [ -f /opt/ITV/IntellectX/instance.conf ]; then
        local_node=$(awk -F'=' '/NGP_NODE_NAME/ {gsub(/["'\''[:space:]]/, "", $2); print toupper($2); exit}' /opt/ITV/IntellectX/instance.conf 2>/dev/null)
    fi
    local target_spare_node="$SPARE_UPPER"
    [ -n "$local_node" ] && target_spare_node="$local_node"

    if systemctl is-active --quiet intellect-x; then
        info "Снятие локальной конфигурации ${target_spare_node}..."
        rm -rf /tmp/itv_bkp_collect && mkdir -p /tmp/itv_bkp_collect && chmod 777 /tmp/itv_bkp_collect
        sudo bash -c "cd /opt/ITV/IntellectX/bin && LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup backupJson /tmp/itv_bkp_collect ${target_spare_node} local shared license tickets" >/dev/null 2>&1 || true
        if ! sudo test -s "/tmp/itv_bkp_collect/${target_spare_node}.json"; then
            sudo -u ngp bash -c "cd /opt/ITV/IntellectX/bin && LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup backupJson /tmp/itv_bkp_collect ${target_spare_node} local shared license tickets" >/dev/null 2>&1 || true
        fi
        if sudo test -s "/tmp/itv_bkp_collect/${target_spare_node}.json"; then
            sudo cp "/tmp/itv_bkp_collect/${target_spare_node}.json" "${TARGET_DIR}/${target_spare_node}.json"
            sudo chown "${SSH_USER}:${SSH_USER}" "${TARGET_DIR}/${target_spare_node}.json" 2>/dev/null || true
            sanitize_ro_disks_in_json "${TARGET_DIR}/${target_spare_node}.json"
            ok "Получен свежий локальный ${target_spare_node}.json"
            collected=$((collected + 1))
        else
            warn "Не удалось выгрузить локальный ${target_spare_node}.json через ngpsh."
        fi
        sudo rm -rf /tmp/itv_bkp_collect
    fi

    if [ "$collected" -eq 0 ]; then
        rm -rf "$TARGET_DIR"
        err "Не удалось собрать ни одного JSON-файла!"
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi

    # Наследование недостающих JSON (из более ранних каталогов ИЛИ из архивов MM.YYYY.zip) для всех серверов и spare
    local all_expected_nodes=("$SPARE_UPPER")
    for srv_ip in "${SERVERS_ORDER[@]}"; do
        local sn
        sn=$(echo "${SERVERS[$srv_ip]}" | awk '{print $1}' | tr '[:lower:]' '[:upper:]')
        [ -n "$sn" ] && all_expected_nodes+=("$sn")
    done
    for node_up in "${all_expected_nodes[@]}"; do
        if [ ! -f "${TARGET_DIR}/${node_up}.json" ]; then
            local fallback_json
            fallback_json=$(find_best_json_for_node "$node_up" 2>/dev/null || true)
            if [ -n "$fallback_json" ] && [ -f "$fallback_json" ]; then
                cp "$fallback_json" "${TARGET_DIR}/${node_up}.json"
                [[ "$fallback_json" == /tmp/*_from_zip.json ]] && rm -f "$fallback_json"
                ok "Унаследован последний известный ${node_up}.json (чтобы не потерялся при очистке старых каталогов)."
            fi
        fi
    done

    chmod 755 "$TARGET_DIR" 2>/dev/null || true
    chmod 644 "${TARGET_DIR}"/*.json 2>/dev/null || true

    step_header "Архивация прошлых месяцев и зеркалирование (rsync)"
    archive_previous_months
    mirror_backups_to_all

    echo
    echo -e "${C_GREEN}${C_BOLD}╔════════════════════════════════════════════════════════════${C_RESET}"
    echo -e "${C_GREEN}${C_BOLD}║  БЭКАПЫ (${TS_DIR}) СОБРАНЫ (${collected} шт.) И СИНХРОНИЗИРОВАНЫ!"
    echo -e "${C_GREEN}${C_BOLD}╚════════════════════════════════════════════════════════════${C_RESET}"
}
restore_remote_servers() {
    local TARGET_SELECTION="$1"

    step_header "Синхронизация самого свежего каталога бэкапов"
    sync_latest_backups || true

    local TARGET_IPS=()
    if [ "$TARGET_SELECTION" = "ALL" ]; then
        TARGET_IPS=("${SERVERS_ORDER[@]}" "LOCAL_SPARE")
    else
        TARGET_IPS=("$TARGET_SELECTION")
    fi

    step_header "Восстановление JSON на выбранные серверы"
    local restored_cnt=0

    for srv_ip in "${TARGET_IPS[@]}"; do
        if [ "$srv_ip" = "LOCAL_SPARE" ]; then
            local sp_up
            sp_up=$(echo "$SPARE_HOST" | tr '[:lower:]' '[:upper:]')
            echo
            info "Обработка локального узла ${sp_up} (${SPARE_IP})..."
            local sp_json
            sp_json=$(find_best_json_for_node "$sp_up" 2>/dev/null || true)
            if [ -z "$sp_json" ] || [ ! -f "$sp_json" ]; then
                warn "Файл ${sp_up}.json не найден ни в каталогах, ни в архивах — пропускаю ${sp_up}."
                continue
            fi
            info "Найден снимок: ${sp_json}"
            if ! systemctl is-active --quiet intellect-x; then
                warn "Локальная служба intellect-x не запущена — запускаю..."
                sudo systemctl start intellect-x
                sleep 5
            fi
            if sudo bash -c "cd /opt/ITV/IntellectX/bin && LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup restoreJson '${sp_json}' ${sp_up} local shared license tickets deleteLocal deleteShared" >/dev/null 2>&1; then
                ok "Первичный restoreJson выполнен на ${sp_up}."
                spinner_wait 8 "Пауза перед контрольной повторной отправкой JSON на ${sp_up}"
                sudo bash -c "cd /opt/ITV/IntellectX/bin && LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup restoreJson '${sp_json}' ${sp_up} local shared license tickets deleteLocal deleteShared" >/dev/null 2>&1
                ok "Контрольный restoreJson выполнен на ${sp_up}."
                restored_cnt=$((restored_cnt + 1))
                if [ "$RESTART_AFTER_RESTORE" = "1" ]; then
                    sudo systemctl restart intellect-x
                    ok "Локальная служба intellect-x перезапущена."
                fi
            else
                err "Ошибка при restoreJson на ${sp_up} (проверьте, что узел сейчас запущен под именем ${sp_up})!"
            fi
            [[ "$sp_json" == /tmp/*_from_zip.json ]] && rm -f "$sp_json"
            continue
        fi
        local srv_raw
        srv_raw=$(echo "${SERVERS[$srv_ip]}" | awk '{print $1}')
        local srv_upper
        srv_upper=$(echo "$srv_raw" | tr '[:lower:]' '[:upper:]')

        echo
        info "Обработка сервера ${srv_upper} (${srv_ip})..."
        local json_file
        json_file=$(find_best_json_for_node "$srv_upper")
        if [ -z "$json_file" ] || [ ! -f "$json_file" ]; then
            warn "Файл ${srv_upper}.json не найден ни в каталогах, ни в архивах — пропускаю ${srv_upper}."
            continue
        fi
        info "Найден снимок: ${json_file}"

        if ! is_host_reachable "$srv_ip"; then
            warn "Сервер ${srv_upper} (${srv_ip}) недоступен по сети (ping/SSH) — пропускаю."
            rm -f "/tmp/${srv_upper}_from_zip.json" 2>/dev/null || true
            continue
        fi

        local remote_json_path="$json_file"
        local is_temp_remote=0
        if [[ "$json_file" == /tmp/*_from_zip.json ]]; then
            remote_json_path="/tmp/${srv_upper}_restore.json"
            scp -q "$json_file" "${SSH_USER}@${srv_ip}:${remote_json_path}"
            rm -f "$json_file"
            is_temp_remote=1
        fi

        if ! ssh -o BatchMode=yes -o ConnectTimeout=2 "${SSH_USER}@${srv_ip}" "systemctl is-active --quiet intellect-x" 2>/dev/null; then
            warn "Служба intellect-x на ${srv_upper} (${srv_ip}) не запущена — запускаю..."
            ssh -o BatchMode=yes -o ConnectTimeout=3 "${SSH_USER}@${srv_ip}" "sudo systemctl start intellect-x" 2>/dev/null
            sleep 5
        fi

        info "Первичная отправка ${srv_upper}.json на ${srv_ip}..."
        if ssh -o BatchMode=yes -o ConnectTimeout=10 "${SSH_USER}@${srv_ip}" \
            "cd /opt/ITV/IntellectX/bin && sudo LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup restoreJson '${remote_json_path}' ${srv_upper} local shared license tickets deleteLocal deleteShared" >/dev/null 2>&1; then
            ok "Первичный restoreJson выполнен на ${srv_upper}."
        else
            err "Ошибка при первичном restoreJson на ${srv_upper} (${srv_ip})!"
            [ "$is_temp_remote" -eq 1 ] && ssh -o BatchMode=yes "${SSH_USER}@${srv_ip}" "rm -f '${remote_json_path}'" 2>/dev/null
            continue
        fi

        spinner_wait 8 "Пауза перед контрольной повторной отправкой JSON на ${srv_upper}"
        info "Контрольная повторная отправка ${srv_upper}.json на ${srv_ip}..."
        if ssh -o BatchMode=yes -o ConnectTimeout=10 "${SSH_USER}@${srv_ip}" \
            "cd /opt/ITV/IntellectX/bin && sudo LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup restoreJson '${remote_json_path}' ${srv_upper} local shared license tickets deleteLocal deleteShared" >/dev/null 2>&1; then
            ok "Контрольный restoreJson успешно выполнен на ${srv_upper}."
            restored_cnt=$((restored_cnt + 1))
        else
            warn "Контрольный restoreJson на ${srv_upper} вернул предупреждение."
        fi

        [ "$is_temp_remote" -eq 1 ] && ssh -o BatchMode=yes "${SSH_USER}@${srv_ip}" "rm -f '${remote_json_path}'" 2>/dev/null

        if [ "$RESTART_AFTER_RESTORE" = "1" ]; then
            info "Перезапуск службы intellect-x на ${srv_upper} (RESTART_AFTER_RESTORE=1)..."
            ssh -o BatchMode=yes -o ConnectTimeout=5 "${SSH_USER}@${srv_ip}" "sudo systemctl restart intellect-x" 2>/dev/null
            ok "Служба на ${srv_upper} перезапущена."
        fi
    done

    echo
    if [ "$restored_cnt" -gt 0 ]; then
        echo -e "${C_GREEN}${C_BOLD}╔════════════════════════════════════════════════════════════${C_RESET}"
        echo -e "${C_GREEN}${C_BOLD}║  ВОССТАНОВЛЕНИЕ ЗАВЕРШЕНО (успешно узлов: ${restored_cnt})"
        echo -e "${C_GREEN}${C_BOLD}╚════════════════════════════════════════════════════════════${C_RESET}"
    else
        err "Ни один сервер не был восстановлен."
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi
}


restart_selected_servers() {
    local TARGET_IPS=("$@")
    step_header "Перезапуск службы intellect-x на выбранных серверах"
    local restarted_cnt=0
    local local_ip
    local_ip=$(get_current_ip_quick)
    local local_checked=0

    for srv_ip in "${TARGET_IPS[@]}"; do
        if [ "$srv_ip" = "LOCAL_SPARE" ] || [ "$srv_ip" = "$local_ip" ]; then
            [ "$local_checked" -eq 1 ] && continue
            local_checked=1
            if systemctl is-active --quiet intellect-x; then
                info "Перезапуск локальной службы intellect-x на ${CURRENT_HOST} (${CURRENT_IP})..."
                if sudo systemctl restart intellect-x 2>/dev/null; then
                    sleep 2
                    if systemctl is-active --quiet intellect-x; then
                        ok "Локальная служба intellect-x (${CURRENT_NODE}) перезапущена и активна."
                        restarted_cnt=$((restarted_cnt + 1))
                    else
                        err "Локальная служба intellect-x не запустилась!"
                    fi
                fi
            else
                warn "Локальная служба intellect-x на ${CURRENT_HOST} остановлена — пропущена."
            fi
            continue
        fi
        local srv_raw
        srv_raw=$(echo "${SERVERS[$srv_ip]}" | awk '{print $1}')
        local srv_upper
        srv_upper=$(echo "$srv_raw" | tr '[:lower:]' '[:upper:]')
        info "Проверка сервера ${srv_upper} (${srv_ip})..."
        if is_host_reachable "$srv_ip"; then
            info "Выполняю systemctl restart intellect-x на ${srv_upper} (${srv_ip})..."
            if ssh -o BatchMode=yes -o ConnectTimeout=10 "${SSH_USER}@${srv_ip}" "sudo systemctl restart intellect-x" 2>/dev/null; then
                sleep 2
                if ssh -o BatchMode=yes -o ConnectTimeout=2 "${SSH_USER}@${srv_ip}" "systemctl is-active --quiet intellect-x" 2>/dev/null; then
                    ok "Служба intellect-x на ${srv_upper} (${srv_ip}) успешно перезапущена и активна."
                    restarted_cnt=$((restarted_cnt + 1))
                else
                    err "Служба intellect-x на ${srv_upper} (${srv_ip}) не запустилась после перезапуска!"
                fi
            else
                err "Не удалось выполнить команду перезапуска на ${srv_upper} (${srv_ip})!"
            fi
        else
            warn "Сервер ${srv_upper} (${srv_ip}) недоступен по сети — пропущен."
        fi
    done
    echo
    echo -e "${C_GREEN}${C_BOLD}╔════════════════════════════════════════════════════════════${C_RESET}"
    echo -e "${C_GREEN}${C_BOLD}║  ПЕРЕЗАПУСК СЛУЖБ ЗАВЕРШЕН (перезапущено узлов: ${restarted_cnt})"
    echo -e "${C_GREEN}${C_BOLD}╚════════════════════════════════════════════════════════════${C_RESET}"
}



# ============================================================
# >>> REBOOT: ПЕРЕЗАГРУЗКА (reboot) СЕРВЕРОВ И АРМ
# ============================================================
reboot_selected_servers() {
    local TARGET_IPS=("$@")
    step_header "Перезагрузка (reboot) выбранных серверов"
    local rebooted_cnt=0
    local local_ip
    local_ip=$(get_current_ip_quick)

    for srv_ip in "${TARGET_IPS[@]}"; do
        if [ "$srv_ip" = "LOCAL_SPARE" ] || [ "$srv_ip" = "$local_ip" ]; then
            info "Перезагрузка локального сервера ${CURRENT_HOST} (${CURRENT_IP})..."
            sudo systemctl reboot 2>/dev/null || sudo reboot 2>/dev/null
            rebooted_cnt=$((rebooted_cnt + 1))
            continue
        fi
        local srv_raw
        srv_raw=$(echo "${SERVERS[$srv_ip]}" | awk '{print $1}')
        local srv_upper
        srv_upper=$(echo "$srv_raw" | tr '[:lower:]' '[:upper:]')
        info "Перезагрузка сервера ${srv_upper} (${srv_ip})..."
        if is_host_reachable "$srv_ip"; then
            if ssh -o BatchMode=yes -o ConnectTimeout=10 "${SSH_USER}@${srv_ip}" "sudo systemctl reboot 2>/dev/null || sudo reboot 2>/dev/null" 2>/dev/null; then
                ok "Команда перезагрузки отправлена на ${srv_upper} (${srv_ip})."
                rebooted_cnt=$((rebooted_cnt + 1))
            else
                err "Не удалось отправить команду перезагрузки на ${srv_upper} (${srv_ip})!"
            fi
        else
            warn "Сервер ${srv_upper} (${srv_ip}) недоступен по сети — пропущен."
        fi
    done

    echo
    echo -e "${C_GREEN}${C_BOLD}╔════════════════════════════════════════════════════════════${C_RESET}"
    echo -e "${C_GREEN}${C_BOLD}║  ПЕРЕЗАГРУЗКА СЕРВЕРОВ ЗАВЕРШЕНА (отправлено: ${rebooted_cnt})"
    echo -e "${C_GREEN}${C_BOLD}╚════════════════════════════════════════════════════════════${C_RESET}"
}

reboot_selected_arms() {
    local TARGET_ARMS=("$@")
    step_header "Перезагрузка (reboot) выбранных АРМ"
    local rebooted_cnt=0

    for arm_ip in "${TARGET_ARMS[@]}"; do
        local arm_label="${CLIENTS[$arm_ip]}"
        info "Перезагрузка АРМ ${arm_label} (${arm_ip})..."
        if is_host_reachable "$arm_ip"; then
            if ssh -o BatchMode=yes -o ConnectTimeout=10 "${SSH_USER}@${arm_ip}" "sudo systemctl reboot 2>/dev/null || sudo reboot 2>/dev/null" 2>/dev/null; then
                ok "Команда перезагрузки отправлена на ${arm_label} (${arm_ip})."
                rebooted_cnt=$((rebooted_cnt + 1))
            else
                err "Не удалось отправить команду перезагрузки на ${arm_label} (${arm_ip})!"
            fi
        else
            warn "АРМ ${arm_label} (${arm_ip}) недоступен по сети — пропущен."
        fi
    done

    echo
    echo -e "${C_GREEN}${C_BOLD}╔════════════════════════════════════════════════════════════${C_RESET}"
    echo -e "${C_GREEN}${C_BOLD}║  ПЕРЕЗАГРУЗКА АРМ ЗАВЕРШЕНА (отправлено: ${rebooted_cnt})"
    echo -e "${C_GREEN}${C_BOLD}╚════════════════════════════════════════════════════════════${C_RESET}"
}

reboot_all() {
    reboot_selected_servers "${SERVERS_ORDER[@]}"
    reboot_selected_arms "${CLIENTS_ORDER[@]}"
}
# <<< REBOOT


# ============================================================
#  УПРАВЛЕНИЕ КЛИЕНТАМИ ИНТЕЛЛЕКТ-X (АРМ) И СКРИНШОТЫ
# ============================================================
stop_client_on_arm() {
    local arm_ip="$1"
    local arm_label="$2"
    info "Выгружаю клиент IntellectX на ${arm_label} (${arm_ip})..."
    ssh -o BatchMode=yes -o ConnectTimeout=4 "${SSH_USER}@${arm_ip}" \
        "pkill -TERM -f '[I]ntellectX\.exe|[U]ILauncher' 2>/dev/null || true"
    sleep 2
    if ssh -o BatchMode=yes -o ConnectTimeout=3 "${SSH_USER}@${arm_ip}" \
        "pgrep -f '[I]ntellectX\.exe|[U]ILauncher' >/dev/null 2>&1"; then
        warn "Процесс не завершился мягко, завершаю принудительно (SIGKILL) на ${arm_ip}..."
        ssh -o BatchMode=yes -o ConnectTimeout=3 "${SSH_USER}@${arm_ip}" \
            "pkill -KILL -f '[I]ntellectX\.exe|[U]ILauncher' 2>/dev/null || true"
        sleep 1
    fi
    if ! ssh -o BatchMode=yes -o ConnectTimeout=3 "${SSH_USER}@${arm_ip}" \
        "pgrep -f '[I]ntellectX\.exe|[U]ILauncher' >/dev/null 2>&1"; then
        ok "Клиент IntellectX выгружен на ${arm_label} (${arm_ip})."
        return 0
    else
        err "Не удалось закрыть клиент IntellectX на ${arm_label} (${arm_ip})!"
        return 1
    fi
}

start_client_on_arm() {
    local arm_ip="$1"
    local arm_label="$2"
    info "Запускаю клиент IntellectX на ${arm_label} (${arm_ip})..."

    if ssh -o BatchMode=yes -o ConnectTimeout=3 "${SSH_USER}@${arm_ip}" \
        "pgrep -f '[I]ntellectX\.exe|[U]ILauncher' >/dev/null 2>&1"; then
        ok "Клиент IntellectX уже запущен на ${arm_label} (${arm_ip})."
        return 0
    fi

    ssh -o BatchMode=yes -o ConnectTimeout=5 "${SSH_USER}@${arm_ip}" '
        export XDG_RUNTIME_DIR="/run/user/$(id -u)"
        systemd-run --user --no-block \
            --setenv=DISPLAY=:0 \
            --setenv=XAUTHORITY="$HOME/.Xauthority" \
            /usr/bin/IntellectX >/dev/null 2>&1
    '
    sleep 5

    if ssh -o BatchMode=yes -o ConnectTimeout=3 "${SSH_USER}@${arm_ip}" \
        "pgrep -f '[I]ntellectX\.exe|[U]ILauncher' >/dev/null 2>&1"; then
        ok "Клиент IntellectX успешно запущен на ${arm_label} (${arm_ip})."
        return 0
    else
        err "Не удалось запустить /usr/bin/IntellectX на ${arm_label} (${arm_ip})!"
        return 1
    fi
}





manage_arms() {
    local ACTION="$1"
    shift
    local TARGET_ARMS=("$@")

    local action_title=""
    case "$ACTION" in
        restart) action_title="Перезапуск клиентов IntellectX на выбранных АРМ" ;;
        stop)    action_title="Выгрузка клиентов IntellectX на выбранных АРМ" ;;
        start)   action_title="Запуск клиентов IntellectX на выбранных АРМ" ;;
    esac

    step_header "$action_title"
    local done_cnt=0

    for arm_ip in "${TARGET_ARMS[@]}"; do
        local arm_label="${CLIENTS[$arm_ip]}"
        echo
        if ! is_host_reachable "$arm_ip"; then
            warn "АРМ ${arm_label} (${arm_ip}) недоступен по сети (ping/SSH) — пропущен."
            continue
        fi

        case "$ACTION" in
            stop)
                stop_client_on_arm "$arm_ip" "$arm_label" && done_cnt=$((done_cnt + 1))
                ;;
            start)
                start_client_on_arm "$arm_ip" "$arm_label" && done_cnt=$((done_cnt + 1))
                ;;
            restart)
                stop_client_on_arm "$arm_ip" "$arm_label"
                sleep 1
                start_client_on_arm "$arm_ip" "$arm_label" && done_cnt=$((done_cnt + 1))
                ;;
        esac
    done

    echo
    echo -e "${C_GREEN}${C_BOLD}╔════════════════════════════════════════════════════════════${C_RESET}"
    echo -e "${C_GREEN}${C_BOLD}║  ОПЕРАЦИЯ С КЛИЕНТАМИ ЗАВЕРШЕНА (обработано АРМ: ${done_cnt})"
    echo -e "${C_GREEN}${C_BOLD}╚════════════════════════════════════════════════════════════${C_RESET}"
}

capture_arms_screenshots_web() {
    local TARGET_ARMS=("$@")

    step_header "Снятие скриншотов рабочих столов выбранных АРМ"
    TOKEN=$(python3 -c "import secrets, string; alphabet = string.ascii_letters + string.digits; print(''.join(secrets.choice(alphabet) for _ in range(12)))")

    WEB_ROOT="/tmp/itv_screen_srv_${TOKEN}"
    WEB_SUBDIR="${WEB_ROOT}/${TOKEN}"
    mkdir -p "$WEB_SUBDIR"

    local captured_cnt=0
    local cards_html=""
    local now_str
    now_str=$(date '+%d.%m.%Y %H:%M:%S')

    for arm_ip in "${TARGET_ARMS[@]}"; do
        local arm_label="${CLIENTS[$arm_ip]}"
        echo
        info "Снятие скриншота с ${arm_label} (${arm_ip})..."

        if ! is_host_reachable "$arm_ip"; then
            warn "АРМ ${arm_label} (${arm_ip}) недоступен по сети — пропущен."
            continue
        fi

        local remote_png="/tmp/itv_arm_shot.png"
        ssh -o BatchMode=yes -o ConnectTimeout=8 "${SSH_USER}@${arm_ip}" '
            rm -f /tmp/itv_arm_shot.png
            # 1. Ищем запущенный Xorg и его аргументы (:0, -auth /path/to/auth)
            XORG_CMD=$(ps -eo args | grep -E "[/]Xorg|[/]X " | head -n 1)
            DISP=$(echo "$XORG_CMD" | grep -oE " :[0-9]+" | head -n 1 | xargs)
            XAUTH=$(echo "$XORG_CMD" | sed -n "s/.* -auth \([^ ]*\).*/\1/p" | head -n 1)

            # 2. Если не нашли в Xorg, ищем в окружении графических процессов
            if [ -z "$DISP" ] || [ -z "$XAUTH" ]; then
                for pid in $(pgrep -f "fly-wm|fly-dm|startfly|plasma|xfce4-session|gnome-session|IntellectX" 2>/dev/null); do
                    if sudo test -r "/proc/$pid/environ"; then
                        ED=$(sudo tr "\0" "\n" < "/proc/$pid/environ" | awk -F= "/^DISPLAY=/{print \$2; exit}")
                        EA=$(sudo tr "\0" "\n" < "/proc/$pid/environ" | awk -F= "/^XAUTHORITY=/{print \$2; exit}")
                        [ -n "$ED" ] && DISP="$ED"
                        [ -n "$EA" ] && XAUTH="$EA"
                        [ -n "$DISP" ] && break
                    fi
                done
            fi

            [ -z "$DISP" ] && DISP=":0"
            if [ -z "$XAUTH" ]; then
                XAUTH=$(sudo ls -1 /var/run/fly-dm/A* /run/user/*/gdm/Xauthority /home/*/.Xauthority 2>/dev/null | head -n 1)
            fi

            # Копируем XAUTHORITY во временный файл, чтобы не было проблем с правами и SELinux/Parsec
            TMP_XAUTH="/tmp/itv_xauth_$$"
            if [ -n "$XAUTH" ] && sudo test -f "$XAUTH"; then
                sudo cp "$XAUTH" "$TMP_XAUTH" 2>/dev/null
                sudo chmod 644 "$TMP_XAUTH" 2>/dev/null
                export XAUTHORITY="$TMP_XAUTH"
            fi
            export DISPLAY="$DISP"

            # Делаем скриншот с корневого окна X11
            if command -v import >/dev/null 2>&1; then
                sudo -E import -display "$DISP" -window root /tmp/itv_arm_shot.png 2>/dev/null
            fi
            if [ ! -s /tmp/itv_arm_shot.png ] && command -v scrot >/dev/null 2>&1; then
                sudo -E scrot -z /tmp/itv_arm_shot.png 2>/dev/null
            fi
            if [ ! -s /tmp/itv_arm_shot.png ] && command -v xwd >/dev/null 2>&1 && command -v convert >/dev/null 2>&1; then
                sudo -E xwd -display "$DISP" -root -silent | convert xwd:- /tmp/itv_arm_shot.png 2>/dev/null
            fi
            if [ ! -s /tmp/itv_arm_shot.png ] && command -v fly-screenshot >/dev/null 2>&1; then
                sudo -E fly-screenshot -f -o /tmp/itv_arm_shot.png 2>/dev/null
            fi

            sudo chmod 644 /tmp/itv_arm_shot.png 2>/dev/null || true
            sudo rm -f "$TMP_XAUTH" 2>/dev/null || true
        ' 2>/dev/null

        local local_img_name="${arm_ip//./_}.png"
        if scp -q -o ConnectTimeout=4 "${SSH_USER}@${arm_ip}:${remote_png}" "${WEB_SUBDIR}/${local_img_name}" 2>/dev/null && [ -s "${WEB_SUBDIR}/${local_img_name}" ]; then
            ssh -o BatchMode=yes -o ConnectTimeout=2 "${SSH_USER}@${arm_ip}" "rm -f '${remote_png}'" 2>/dev/null
            ok "Скриншот с ${arm_label} (${arm_ip}) получен."
            captured_cnt=$((captured_cnt + 1))

            local shot_time
            shot_time=$(date '+%H:%M:%S')
            cards_html+="<div class='card'><div class='card-hdr'><span><b>${arm_label}</b> (${arm_ip})</span><span>${shot_time}</span></div><a href='${local_img_name}' target='_blank'><img src='${local_img_name}' alt='${arm_label}'></a></div>"
        else
            warn "Не удалось снять скриншот с ${arm_label} (${arm_ip}) (убедитесь, что открыта графическая сессия и установлен scrot или imagemagick)."
        fi
    done

    if [ "$captured_cnt" -eq 0 ]; then
        rm -rf "$WEB_ROOT"
        err "Не удалось получить ни одного скриншота!"
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi

    cat > "${WEB_SUBDIR}/index.html" << EOF
<!DOCTYPE html>
<html lang="ru">
<head>
<meta charset="UTF-8">
<meta http-equiv="Cache-Control" content="no-store, no-cache, must-revalidate">
<title>Скриншоты АРМ Интеллект-X (${now_str})</title>
<style>
  body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; background: #12151c; color: #e6e9ef; margin: 0; padding: 20px; }
  .top { display: flex; justify-content: space-between; align-items: center; border-bottom: 1px solid #2a303c; padding-bottom: 12px; margin-bottom: 20px; }
  .badge { background: #b91c1c; color: #fff; padding: 5px 12px; border-radius: 6px; font-weight: bold; font-size: 14px; }
  .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(540px, 1fr)); gap: 20px; }
  .card { background: #1c212b; border: 1px solid #2e3543; border-radius: 8px; overflow: hidden; box-shadow: 0 4px 12px rgba(0,0,0,0.4); }
  .card-hdr { display: flex; justify-content: space-between; padding: 10px 14px; background: #252b38; font-size: 14px; border-bottom: 1px solid #2e3543; }
  .card img { width: 100%; height: auto; display: block; cursor: zoom-in; }
  * { -webkit-print-color-adjust: exact !important; print-color-adjust: exact !important; color-adjust: exact !important; }
  @media print {
    @page { margin: 10mm; }
    body { padding: 0 !important; }
    .actions, .badge { display: none !important; }
    .grid { display: block !important; }
    .card { display: block !important; margin-bottom: 16px !important; break-inside: avoid; page-break-inside: avoid; }
    .card-hdr, .cam-hdr, .arch-name, .tl-title { break-after: avoid; page-break-after: avoid; }
    .tl-box, .vol-row, .total-box, .cam-row, .row, .tl-row { break-inside: avoid; page-break-inside: avoid; }
    .tl-seg { background-color: #16a34a !important; border-right: 1px solid #15803d; }
    .bar-ok { background-color: #16a34a !important; }
    .bar-warn { background-color: #ca8a04 !important; }
    .bar-crit { background-color: #dc2626 !important; }
  }
</style>
</head>
<body>
  <div class="top">
    <div><h2 style="margin:0;">Снимки экранов АРМ Интеллект-X</h2><small style="color:#9ca3af;">Снято: ${now_str} | Узел: ${SPARE_HOST} (${SPARE_IP})</small></div>
    <div class="badge">Страница самоуничтожится через 5 минут</div>
  </div>
  <div class="grid">
${cards_html}
  </div>
</body>
</html>
EOF

    step_header "Запуск временного веб-сервера на 5 минут"
    WEB_PORT=8088
    (sudo pkill -9 -f "[h]ttp.server ${WEB_PORT}" >/dev/null 2>&1 || true)
    sudo fuser -k ${WEB_PORT}/tcp 2>/dev/null || true
    sleep 0.3
    nohup bash -c "
cd '$WEB_ROOT' && python3 -m http.server $WEB_PORT --bind 0.0.0.0 >/dev/null 2>&1 &
SRV_PID=\$!
sleep 300
kill -9 \$SRV_PID 2>/dev/null || true
rm -rf '$WEB_ROOT'
" >/dev/null 2>&1 &
    sleep 1
    PUB_URL="http://${SPARE_IP}:${WEB_PORT}/${TOKEN}/"
    echo
    echo -e "${C_GREEN}${C_BOLD}╔══════════════════════════════════════════════════════════════════════${C_RESET}"
    echo -e "${C_GREEN}${C_BOLD}║  ВЕБ-СЕРВЕР ЗАПУЩЕН НА 5 МИНУТ (скриншотов: ${captured_cnt})"
    echo -e "${C_GREEN}${C_BOLD}║"
    echo -e "${C_GREEN}${C_BOLD}║  Ссылка: ${C_CYAN}${PUB_URL}${C_GREEN}"
    echo -e "${C_GREEN}${C_BOLD}║"
    echo -e "${C_GREEN}${C_BOLD}║  Через 5 минут сервер остановится, а HTML и снимки удалятся."
    echo -e "${C_GREEN}${C_BOLD}╚══════════════════════════════════════════════════════════════════════${C_RESET}"
    echo
}


# ============================================================
#  ОТЧЁТ ПО АРХИВАМ СЕРВЕРОВ (ОБЪЁМ, ГЛУБИНА, КАМЕРЫ)
# ============================================================
inspect_servers_archives() {
    local TARGET_IPS=("$@")
    step_header "Анализ объёма и глубины архивов на выбранных серверах"

    local local_ip
    local_ip=$(get_current_ip_quick)
    local total_srvs=${#TARGET_IPS[@]}
    local srv_idx=0

    for srv_ip in "${TARGET_IPS[@]}"; do
        srv_idx=$((srv_idx + 1))
        local srv_raw srv_upper srv_desc is_local=0
        if [ "$srv_ip" = "LOCAL_SPARE" ] || [ "$srv_ip" = "$local_ip" ]; then
            srv_upper=$(echo "$CURRENT_NODE" | tr '[:lower:]' '[:upper:]')
            [ "$srv_upper" = "—" ] && srv_upper=$(echo "$SPARE_HOST" | tr '[:lower:]' '[:upper:]')
            srv_desc="${CURRENT_HOST} (локальный узел)"
            is_local=1
        else
            srv_raw=$(echo "${SERVERS[$srv_ip]}" | awk '{print $1}')
            srv_upper=$(echo "$srv_raw" | tr '[:lower:]' '[:upper:]')
            srv_desc="${SERVERS[$srv_ip]}"
        fi

        printf "\r\033[K" >&2
        echo
        echo -e "${C_CYAN}${C_BOLD}▶ Сервер [${srv_idx}/${total_srvs}]: ${srv_upper} — ${srv_desc} (${srv_ip})${C_RESET}"

        if [ "$is_local" -eq 1 ] && systemctl is-active --quiet rtslib-fb-targetctl && ! systemctl is-active --quiet intellect-x; then
            printf "\r\033[K" >&2
            warn "Узел ${srv_upper} сейчас в режиме iSCSI Target (диски отданы клиенту: ${ACTIVE_ISCSI_CLIENT})."
            continue
        fi

        if [ "$is_local" -eq 0 ] && ! is_host_reachable "$srv_ip"; then
            printf "\r\033[K" >&2
            warn "Сервер ${srv_upper} (${srv_ip}) недоступен по сети — пропущен."
            continue
        fi

        local json_file=""
        local is_live_json=0
        if [ "$is_local" -eq 1 ] && systemctl is-active --quiet intellect-x; then
            rm -rf /tmp/itv_live_arch_json && mkdir -p /tmp/itv_live_arch_json && chmod 777 /tmp/itv_live_arch_json
            sudo bash -c "cd /opt/ITV/IntellectX/bin && LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup backupJson /tmp/itv_live_arch_json ${srv_upper} local shared" >/dev/null 2>&1
            if sudo test -f "/tmp/itv_live_arch_json/${srv_upper}.json"; then
                sudo cp "/tmp/itv_live_arch_json/${srv_upper}.json" "/tmp/itv_live_${srv_upper}.json"
                sudo chown "${SSH_USER}:${SSH_USER}" "/tmp/itv_live_${srv_upper}.json" 2>/dev/null || true
                json_file="/tmp/itv_live_${srv_upper}.json"
                is_live_json=1
            fi
            sudo rm -rf /tmp/itv_live_arch_json
        elif [ "$is_local" -eq 0 ]; then
            if ssh -o BatchMode=yes -o ConnectTimeout=3 "${SSH_USER}@${srv_ip}" "systemctl is-active --quiet intellect-x" 2>/dev/null; then
                ssh -o BatchMode=yes -o ConnectTimeout=6 "${SSH_USER}@${srv_ip}"                     "rm -rf /tmp/itv_live_arch_json && mkdir -p /tmp/itv_live_arch_json && chmod 777 /tmp/itv_live_arch_json && cd /opt/ITV/IntellectX/bin && sudo LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup backupJson /tmp/itv_live_arch_json ${srv_upper} local shared && sudo chmod -R 777 /tmp/itv_live_arch_json" >/dev/null 2>&1
                if scp -q -o ConnectTimeout=3 "${SSH_USER}@${srv_ip}:/tmp/itv_live_arch_json/${srv_upper}.json" "/tmp/itv_live_${srv_upper}.json" 2>/dev/null; then
                    ssh -o BatchMode=yes -o ConnectTimeout=2 "${SSH_USER}@${srv_ip}" "rm -rf /tmp/itv_live_arch_json" 2>/dev/null
                    json_file="/tmp/itv_live_${srv_upper}.json"
                    is_live_json=1
                fi
            fi
        fi

        if [ -z "$json_file" ] || [ ! -f "$json_file" ]; then
            json_file=$(find_best_json_for_node "$srv_upper" 2>/dev/null || true)
        fi
        if [ -z "$json_file" ] || [ ! -f "$json_file" ]; then
            printf "\r\033[K" >&2
            warn "Файл ${srv_upper}.json не найден — невозможно определить список томов."
            continue
        fi

        local py_report
        py_report=$(cat << 'PYEOF'
import sys, json, base64, subprocess, re, os, time
import xml.etree.ElementTree as ET
from datetime import datetime

json_path = sys.argv[1]
srv_idx = int(sys.argv[2])
total_srvs = int(sys.argv[3])
data = json.load(open(json_path, encoding='utf-8'))

def collect_names_from_json(jdata, prefix=""):
    df = {}
    for section in ('LocalConfig', 'SharedConfig'):
        for item in jdata.get(section, []):
            sname = item.get('ServiceName', '')
            fn = item.get('Meta', {}).get('FriendlyName', {})
            short_f = (fn.get('ShortForm') or '').strip()
            long_f = (fn.get('LongForm') or '').strip()
            if sname and (short_f or long_f):
                if short_f and long_f and short_f != long_f:
                    df[sname] = f"ID {short_f} ({long_f})"
                else:
                    df[sname] = f"ID {short_f or long_f}"
    res = {}
    for item in jdata.get('LocalConfig', []):
        if 'MultimediaStorage' in item.get('ServiceName', ''):
            try:
                xml_t = base64.b64decode(item['Main']['Value']['Data']).decode('utf-8', errors='ignore')
                root_tmp = ET.fromstring(xml_t)
                for s_item in root_tmp.findall('.//sources/item'):
                    sid = (s_item.findtext('id') or '').strip().upper()
                    sname = (s_item.findtext('name') or '').strip()
                    dev_id = next(iter(sname.partition('/')))
                    if sid and dev_id:
                        human = df.get(dev_id, '')
                        lbl = f"{human} [{dev_id}]" if human else dev_id
                        res[sid] = f"{prefix}{lbl}"
            except Exception:
                pass
    return res

cam_names = collect_names_from_json(data)
extra_arg = sys.argv[-1] if len(sys.argv) > 4 else ""
if extra_arg:
    try:
        extra_map = json.loads(extra_arg)
        for k, v in extra_map.items():
            cam_names.setdefault(k, v)
    except Exception:
        pass

env = os.environ.copy()
env['LD_LIBRARY_PATH'] = '/opt/ITV/IntellectX/bin:/opt/ITV/IntellectX/lib'
vfs_bin = '/opt/ITV/IntellectX/bin/vfs_tools'
try:
    sys.stdout.reconfigure(line_buffering=True)
except Exception:
    pass
_tty_out = sys.stderr
_spin_frames = ['⠋', '⠙', '⠹', '⠸', '⠼', '⠴', '⠦', '⠧', '⠇', '⠏']
_spin_i = 0
_max_srv_pct = 0

def _prog(srv_frac, label):
    global _spin_i, _max_srv_pct
    raw_pct = int(max(0.0, min(1.0, srv_frac)) * 100)
    if raw_pct < _max_srv_pct:
        raw_pct = _max_srv_pct
    else:
        _max_srv_pct = raw_pct
    w = 24
    filled = int(max(0, min(100, raw_pct)) * w / 100)
    bar = '█' * filled + '░' * (w - filled)
    sp = _spin_frames[_spin_i % len(_spin_frames)]
    _spin_i += 1
    if len(label) > 54:
        label = label[:51] + "..."
    _tty_out.write(f"\r\x1b[K  \x1b[1;36m{sp} [{bar}] {raw_pct:3d}%\x1b[0m  {label}")
    _tty_out.flush()

def _prog_clear():
    _tty_out.write("\r\x1b[K")
    _tty_out.flush()

def _prog_done(label="Анализ завершён."):
    bar = '█' * 24
    _tty_out.write(f"\r\x1b[K  \x1b[1;32m✔ [{bar}] 100%\x1b[0m  {label}\n")
    _tty_out.flush()

def run_vfs_with_progress(cmd_args, out_file, base_frac, span_frac, stage_label, est_mb=0):
    if os.path.exists(out_file):
        try:
            os.remove(out_file)
        except Exception:
            pass
    _prog(base_frac + span_frac * 0.02, f"{stage_label} — запуск vfs_tools...")
    proc = subprocess.Popen(cmd_args, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    t_start = time.time()
    est_bytes = max(1024 * 1024, int(est_mb * 12))
    while proc.poll() is None:
        cur_sz = os.path.getsize(out_file) if os.path.exists(out_file) else 0
        elapsed = int(time.time() - t_start)
        if cur_sz > 0:
            ratio = min(0.95, cur_sz / max(est_bytes, cur_sz * 1.15))
            sz_mb = cur_sz / (1024 * 1024)
            _prog(base_frac + span_frac * ratio, f"{stage_label} — выгружено {sz_mb:.1f} МБ ({elapsed} сек)...")
        else:
            _prog(base_frac + span_frac * 0.05, f"{stage_label} — чтение метаданных ({elapsed} сек)...")
        time.sleep(0.1)
    proc.wait()
    _prog(base_frac + span_frac, f"{stage_label} — готово.")
    _prog(base_frac + span_frac, f"{stage_label} — готово.")
    _prog(base_frac + span_frac, f"{stage_label} — готово.")
    _prog(base_frac + span_frac, f"{stage_label} — готово.")

_prog(0.01, "Чтение конфигурации томов...")
found_arch = False
for item in data.get('LocalConfig', []):
    if 'MultimediaStorage' in item.get('ServiceName', ''):
        found_arch = True
        _prog_clear()
        print(f"  Архив: {item['ServiceName']}")
        xml_text = base64.b64decode(item['Main']['Value']['Data']).decode('utf-8', errors='ignore')
        root = ET.fromstring(xml_text)

        def merge_intervals_secs(ivs):
            if not ivs: return 0.0
            s_ivs = sorted(ivs)
            first_s, first_e = next(iter(s_ivs))
            merged = [(first_s, first_e)]
            for cur_s, cur_e in s_ivs[1:]:
                last_s, last_e = merged[-1]
                if cur_s <= last_e:
                    if cur_e > last_e:
                        merged[-1] = (last_s, cur_e)
                else:
                    merged.append((cur_s, cur_e))
            return sum((e - s).total_seconds() for s, e in merged)

        def fmt_dur(secs):
            secs = int(secs)
            d = secs // 86400
            h = (secs % 86400) // 3600
            m = (secs % 3600) // 60
            if d > 0: return f"{secs/86400:.2f} дн. ({d} дн. {h} ч. {m} мин.)"
            if h > 0: return f"{secs/86400:.2f} дн. ({h} ч. {m} мин.)"
            return f"{secs/86400:.2f} дн. ({m} мин.)"

        all_ivs = []
        cam_ivs = {}
        cam_mb = {}
        total_mb = 0
        used_mb = 0
        vols_nodes = [v for v in (root.findall('.//volumes/item') or ([root.find('.//volumes')] if root.find('.//volumes') is not None else [])) if (v.findtext('file_name') or '').strip()]
        if not vols_nodes:
            _prog_done("Тома архива не настроены.")
            print("    Тома архива не настроены.")
            continue
        tot_vols = len(vols_nodes)
        for v_idx, vol in enumerate(vols_nodes, 1):
            fname = (vol.findtext('file_name') or '').strip()
            ro = "RO" if (vol.findtext('readonly') or '0').strip() == '1' else "RW"
            if not os.path.exists(fname):
                if ro == "RO":
                    print(f"    Том: {fname} [{ro}] -> [i] iSCSI-том не подключен (ручной/отключенный режим)")
                else:
                    print(f"    Том: {fname} [{ro}] -> [!] не найден на сервере")
                continue
            v_base = (v_idx - 1) / tot_vols
            v_span = 1.0 / tot_vols
            run_vfs_with_progress(
                [vfs_bin, '--volume', fname, '--dump-fullness', '/tmp/vfs_full.txt'],
                '/tmp/vfs_full.txt',
                v_base, v_span * 0.15,
                f"Том {v_idx}/{tot_vols} ({fname}): объём"
            )
            full_txt = open('/tmp/vfs_full.txt', errors='ignore').read() if os.path.exists('/tmp/vfs_full.txt') else ''
            m_tot = re.search(r'^\s*total\s+\d+\s+(\d+)', full_txt, re.M)
            m_use = re.search(r'^\s*used\s+\d+\s+(\d+)\s+([\d.]+)', full_txt, re.M)
            vol_used_mb = int(m_use.group(1)) if m_use else 0
            if m_tot: total_mb += int(m_tot.group(1))
            if m_use: used_mb += vol_used_mb
            for cm in re.finditer(r'^\s*\d+\s+\d+\s+(\d+)\s+[\d.]+\s+([0-9A-Fa-f-]{36})', full_txt, re.M):
                u = cm.group(2).upper()
                cam_mb[u] = cam_mb.get(u, 0) + int(cm.group(1))
            
            run_vfs_with_progress(
                [vfs_bin, '--volume', fname, '--dump', '/tmp/vfs_dump.txt'],
                '/tmp/vfs_dump.txt',
                v_base + v_span * 0.15, v_span * 0.65,
                f"Том {v_idx}/{tot_vols} ({fname}): карта блоков",
                est_mb=vol_used_mb
            )
            vol_ivs = []
            local_ctx = {}
            if os.path.exists('/tmp/vfs_dump.txt'):
                fsize = max(1, os.path.getsize('/tmp/vfs_dump.txt'))
                read_bytes = 0
                with open('/tmp/vfs_dump.txt', errors='ignore') as df:
                    for l_no, line in enumerate(df, 1):
                        read_bytes += len(line)
                        if l_no % 50000 == 0:
                            sub_frac = min(1.0, read_bytes / fsize)
                            _prog(v_base + v_span * (0.80 + 0.20 * sub_frac), f"Том {v_idx}/{tot_vols} ({fname}): разбор интервалов ({int(sub_frac*100)}%)...")
                        um = re.match(r'^([0-9A-Fa-f-]{36})\s+#(\d+)', line.strip())
                        if um:
                            u = um.group(1).upper()
                            local_ctx[um.group(2)] = u
                        if re.search(r'\s\[[Dd]\]\s', line):
                            parts = line.split()
                            t_pair = re.findall(r'\b(20\d{2}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})\b', line)
                            if len(t_pair) >= 2:
                                ts_str, te_str = t_pair[:2]
                                t_s = datetime.strptime(ts_str, '%Y-%m-%d %H:%M:%S')
                                t_e = datetime.strptime(te_str, '%Y-%m-%d %H:%M:%S')
                                if t_e >= t_s:
                                    vol_ivs.append((t_s, t_e))
                                if len(parts) >= 6:
                                    _, _, _, _, _, ctx_num = parts[:6]
                                    if ctx_num in local_ctx:
                                        u = local_ctx[ctx_num]
                                        cam_ivs.setdefault(u, []).append((t_s, t_e))
            all_ivs.extend(vol_ivs)
            v_info = "нет записей"
            if vol_ivs:
                t1 = min(x for x, _ in vol_ivs)
                t2 = max(x for _, x in vol_ivs)
                real_s = merge_intervals_secs(vol_ivs)
                v_info = f"{t1} .. {t2} UTC | чистая запись: {fmt_dur(real_s)}"
            _prog_clear()
            u_str = f"{m_use.group(1)}/{m_tot.group(1)} МБ ({m_use.group(2)}%)" if (m_use and m_tot) else "?"
            print(f"    Том: {fname} [{ro}] -> Занято: {u_str} | {v_info}")
        
        _prog_done("Анализ архивов завершён.")
        print(f"  ИТОГО: {used_mb} / {total_mb} МБ ({used_mb/1024:.2f} / {total_mb/1024:.2f} ГБ)", end="")
        if all_ivs:
            g1 = min(x for x, _ in all_ivs)
            g2 = max(x for _, x in all_ivs)
            gd = g2 - g1
            real_tot_s = merge_intervals_secs(all_ivs)
            print(f" | Чистая запись: {fmt_dur(real_tot_s)}")
            print(f"  Календарный разброс (UTC): с {g1} по {g2} ({gd.total_seconds()/86400:.2f} дн.)")
        else:
            print(" | Записей не найдено")
        
        if cam_ivs or cam_mb:
            print("  По камерам:")
            all_u = sorted(set(list(cam_ivs.keys()) + list(cam_mb.keys())))
            for u in all_u:
                cname = cam_names.get(u, f"[запись отключена / старый блок]")
                mb = cam_mb.get(u, 0)
                if u in cam_ivs and cam_ivs[u]:
                    ct1 = min(x for x, _ in cam_ivs[u])
                    ct2 = max(x for _, x in cam_ivs[u])
                    c_real_s = merge_intervals_secs(cam_ivs[u])
                    print(f"    • {cname} ({u[:8]}): {mb} МБ ({mb/1024:.2f} ГБ) | запись: {fmt_dur(c_real_s)} ({ct1.strftime('%d.%m %H:%M')} .. {ct2.strftime('%d.%m %H:%M')})")
                else:
                    print(f"    • {cname} ({u[:8]}): {mb} МБ ({mb/1024:.2f} ГБ)")
            
            if cam_ivs:
                tl_ivs = {}
                for u, ivs in cam_ivs.items():
                    s_ivs = sorted(ivs)
                    merged = [[s_ivs[0][0], s_ivs[0][1]]]
                    for cs, ce in s_ivs[1:]:
                        if (cs - merged[-1][1]).total_seconds() <= 60:
                            if ce > merged[-1][1]:
                                merged[-1][1] = ce
                        else:
                            merged.append([cs, ce])
                    tl_ivs[u] = [[int(s.timestamp()), int(e.timestamp())] for s, e in merged]
                
                tl_payload = {
                    "min_ts": int(g1.timestamp()),
                    "max_ts": int(g2.timestamp()),
                    "cams": [
                        {
                            "name": f"{cam_names.get(u, '[запись отключена / старый блок]')} ({u[:8]})",
                            "ivs": tl_ivs[u]
                        }
                        for u in sorted(tl_ivs.keys())
                    ]
                }
                print("__TIMELINE__|" + json.dumps(tl_payload, ensure_ascii=False))

if not found_arch:
    _prog_done("Архивы не настроены.")
    print("  [!] Службы архива (MultimediaStorage) в конфигурации не найдены.")
PYEOF
)
        local global_cam_map
        global_cam_map=$(python3 -c '
import sys, os, json, base64, xml.etree.ElementTree as ET
_, bdir = sys.argv
out = {}
if os.path.isdir(bdir):
    import glob, zipfile
    parent_dir = bdir
    json_pool = sorted(glob.glob(os.path.join(parent_dir, "20*", "*.json")), reverse=True)
    for jpath in json_pool:
        try:
            jd = json.load(open(jpath, encoding="utf-8"))
            srv_lbl = os.path.basename(jpath)[:-5]
            df = {}
            for sec in ("LocalConfig", "SharedConfig"):
                for it in jd.get(sec, []):
                    sn = it.get("ServiceName", "")
                    f = it.get("Meta", {}).get("FriendlyName", {})
                    sf, lf = (f.get("ShortForm") or "").strip(), (f.get("LongForm") or "").strip()
                    if sn and (sf or lf):
                        df[sn] = f"ID {sf} ({lf})" if (sf and lf and sf != lf) else f"ID {sf or lf}"
            for it in jd.get("LocalConfig", []):
                if "MultimediaStorage" in it.get("ServiceName", ""):
                    xt = base64.b64decode(it["Main"]["Value"]["Data"]).decode("utf-8", errors="ignore")
                    rt = ET.fromstring(xt)
                    for si in rt.findall(".//sources/item"):
                        sid = (si.findtext("id") or "").strip().upper()
                        sn = (si.findtext("name") or "").strip()
                        did = next(iter(sn.partition("/")))
                        if sid and did and sid not in out:
                            hm = df.get(did, "")
                            out[sid] = f"{srv_lbl}: {hm} [{did}]" if hm else f"{srv_lbl}: {did}"
        except Exception:
            pass
    for zpath in sorted(glob.glob(os.path.join(parent_dir, "*.zip")), reverse=True):
        try:
            with zipfile.ZipFile(zpath) as zf:
                for member in sorted(zf.namelist(), reverse=True):
                    if not member.endswith(".json"): continue
                    jd = json.loads(zf.read(member).decode("utf-8", errors="ignore"))
                    srv_lbl = os.path.basename(member)[:-5]
                    df = {}
                    for sec in ("LocalConfig", "SharedConfig"):
                        for it in jd.get(sec, []):
                            sn = it.get("ServiceName", "")
                            f = it.get("Meta", {}).get("FriendlyName", {})
                            sf, lf = (f.get("ShortForm") or "").strip(), (f.get("LongForm") or "").strip()
                            if sn and (sf or lf):
                                df[sn] = f"ID {sf} ({lf})" if (sf and lf and sf != lf) else f"ID {sf or lf}"
                    for it in jd.get("LocalConfig", []):
                        if "MultimediaStorage" in it.get("ServiceName", ""):
                            xt = base64.b64decode(it["Main"]["Value"]["Data"]).decode("utf-8", errors="ignore")
                            rt = ET.fromstring(xt)
                            for si in rt.findall(".//sources/item"):
                                sid = (si.findtext("id") or "").strip().upper()
                                sn = (si.findtext("name") or "").strip()
                                did = next(iter(sn.partition("/")))
                                if sid and did and sid not in out:
                                    hm = df.get(did, "")
                                    out[sid] = f"{srv_lbl}: {hm} [{did}]" if hm else f"{srv_lbl}: {did}"
        except Exception:
            pass
print(json.dumps(out, ensure_ascii=False))
' "$BACKUPS_DIR" 2>/dev/null)
        local py_b64
        py_b64=$(printf '%s' "$py_report" | base64 -w0 2>/dev/null || printf '%s' "$py_report" | base64 | tr -d '
')
        if [ "$is_local" -eq 1 ]; then
            printf '%s' "$py_b64" | base64 -d > /tmp/itv_w_loc.py
            sudo python3 -u /tmp/itv_w_loc.py "$json_file" "$srv_idx" "$total_srvs" "$global_cam_map"
            rm -f /tmp/itv_w_loc.py
        else
            local rem_json="/tmp/itv_arch_chk_${srv_upper}.json"
            scp -q "$json_file" "${SSH_USER}@${srv_ip}:${rem_json}" 2>/dev/null
            ssh -o BatchMode=yes -o ConnectTimeout=15 "${SSH_USER}@${srv_ip}"                 "printf '%s' '${py_b64}' | base64 -d > /tmp/itv_w.py && sudo python3 -u /tmp/itv_w.py '${rem_json}' '${srv_idx}' '${total_srvs}' $(printf '%q' "$global_cam_map"); rm -f '${rem_json}' /tmp/itv_w.py"
        fi
        [[ "$json_file" == /tmp/*_from_zip.json || "$is_live_json" -eq 1 ]] && rm -f "$json_file"
    done
    printf "
[K" >&2
}

# ============================================================
#  ОТЧЁТ ПО КОНКРЕТНОЙ КАМЕРЕ ПО ВСЕМ АРХИВАМ СЕРВЕРОВ
# ============================================================
inspect_single_camera_report() {
    local CAM_NUM="$1"
    step_header "Поиск и анализ архивов камеры ID ${CAM_NUM} по всем серверам"
    local local_ip
    local_ip=$(get_current_ip_quick)
    local all_targets=("LOCAL_SPARE" "${SERVERS_ORDER[@]}")
    local total_srvs=${#all_targets[@]}
    local srv_idx=0
    local global_cam_map
    global_cam_map=$(python3 -c '
import sys, os, json, base64, glob, zipfile, xml.etree.ElementTree as ET
_, bdir = sys.argv
out = {}
def parse_jd(jd, srv_lbl):
    df = {}
    for sec in ("LocalConfig", "SharedConfig"):
        for it in jd.get(sec, []):
            sn = it.get("ServiceName", "")
            f = it.get("Meta", {}).get("FriendlyName", {})
            sf, lf = (f.get("ShortForm") or "").strip(), (f.get("LongForm") or "").strip()
            if sn and (sf or lf):
                df[sn] = f"ID {sf} ({lf})" if (sf and lf and sf != lf) else f"ID {sf or lf}"
    for it in jd.get("LocalConfig", []):
        if "MultimediaStorage" in it.get("ServiceName", ""):
            xt = base64.b64decode(it["Main"]["Value"]["Data"]).decode("utf-8", errors="ignore")
            rt = ET.fromstring(xt)
            for si in rt.findall(".//sources/item"):
                sid = (si.findtext("id") or "").strip().upper()
                sn = (si.findtext("name") or "").strip()
                did = next(iter(sn.partition("/")))
                if sid and did and sid not in out:
                    hm = df.get(did, "")
                    out[sid] = f"{srv_lbl}: {hm} [{did}]" if hm else f"{srv_lbl}: {did}"
if os.path.isdir(bdir):
    for jpath in sorted(glob.glob(os.path.join(bdir, "20*", "*.json")), reverse=True):
        try: parse_jd(json.load(open(jpath, encoding="utf-8")), os.path.basename(jpath)[:-5])
        except Exception: pass
    for zpath in sorted(glob.glob(os.path.join(bdir, "*.zip")), reverse=True):
        try:
            with zipfile.ZipFile(zpath) as zf:
                for m in sorted(zf.namelist(), reverse=True):
                    if m.endswith(".json"):
                        parse_jd(json.loads(zf.read(m).decode("utf-8", errors="ignore")), os.path.basename(m)[:-5])
        except Exception: pass
print(json.dumps(out, ensure_ascii=False))
' "$BACKUPS_DIR" 2>/dev/null)
    local py_cam_worker
    py_cam_worker=$(cat << 'PYCAM'
import sys, json, base64, subprocess, re, os, time
import xml.etree.ElementTree as ET
from datetime import datetime

_, json_path, cam_num, srv_raw, srv_idx_s, total_srvs_s = sys.argv[:6]
cam_num = cam_num.strip()
srv_idx = int(srv_idx_s)
total_srvs = int(total_srvs_s)
srv_title = srv_raw.replace('_', ' (', 1) + ')' if '_' in srv_raw else srv_raw
extra_arg = ""
if len(sys.argv) > 6:
    raw_b64 = next(iter(sys.argv[6:]))
    if raw_b64:
        try:
            extra_arg = base64.b64decode(raw_b64).decode('utf-8', errors='ignore')
        except Exception:
            extra_arg = raw_b64

data = json.load(open(json_path, encoding='utf-8'))
cam_names = {}
df = {}
for section in ('LocalConfig', 'SharedConfig'):
    for item in data.get(section, []):
        sname = item.get('ServiceName', '')
        fn = item.get('Meta', {}).get('FriendlyName', {})
        short_f = (fn.get('ShortForm') or '').strip()
        long_f = (fn.get('LongForm') or '').strip()
        if sname and (short_f or long_f):
            df[sname] = f"ID {short_f} ({long_f})" if (short_f and long_f and short_f != long_f) else f"ID {short_f or long_f}"

for item in data.get('LocalConfig', []):
    if 'MultimediaStorage' in item.get('ServiceName', ''):
        try:
            xml_t = base64.b64decode(item['Main']['Value']['Data']).decode('utf-8', errors='ignore')
            root_tmp = ET.fromstring(xml_t)
            for s_item in root_tmp.findall('.//sources/item'):
                sid = (s_item.findtext('id') or '').strip().upper()
                sname = (s_item.findtext('name') or '').strip()
                dev_id = next(iter(sname.partition('/')))
                if sid and dev_id:
                    human = df.get(dev_id, '')
                    cam_names[sid] = f"{human} [{dev_id}]" if human else dev_id
        except Exception:
            pass

if extra_arg:
    try:
        for k, v in json.loads(extra_arg).items():
            cam_names.setdefault(k, v)
    except Exception:
        pass

id_re = re.compile(rf'(?:^|:\s*)ID\s+{re.escape(cam_num)}(?:\D|$)')
target_uuids = {}
for u, lbl in cam_names.items():
    if 'AVDetector' in lbl:
        continue
    if id_re.search(lbl):
        target_uuids[u] = lbl

env = os.environ.copy()
env['LD_LIBRARY_PATH'] = '/opt/ITV/IntellectX/bin:/opt/ITV/IntellectX/lib'
vfs_bin = '/opt/ITV/IntellectX/bin/vfs_tools'
try:
    sys.stdout.reconfigure(line_buffering=True)
except Exception:
    pass
_tty_out = sys.stderr
_spin_frames = ['⠋', '⠙', '⠹', '⠸', '⠼', '⠴', '⠦', '⠧', '⠇', '⠏']
_spin_i = 0
_max_srv_pct = 0

def _prog(srv_frac, label):
    global _spin_i, _max_srv_pct
    raw_pct = int(max(0.0, min(1.0, srv_frac)) * 100)
    if raw_pct < _max_srv_pct:
        raw_pct = _max_srv_pct
    else:
        _max_srv_pct = raw_pct
    w = 24
    filled = int(max(0, min(100, raw_pct)) * w / 100)
    bar = '█' * filled + '░' * (w - filled)
    sp = _spin_frames[_spin_i % len(_spin_frames)]
    _spin_i += 1
    if len(label) > 54:
        label = label[:51] + "..."
    _tty_out.write(f"\r\x1b[K  \x1b[1;36m{sp} [{bar}] {raw_pct:3d}%\x1b[0m  {label}")
    _tty_out.flush()

def _prog_clear():
    _tty_out.write("\r\x1b[K")
    _tty_out.flush()

def _prog_done(label="Анализ завершён."):
    bar = '█' * 24
    _tty_out.write(f"\r\x1b[K  \x1b[1;32m✔ [{bar}] 100%\x1b[0m  {label}\n")
    _tty_out.flush()

def run_vfs_with_progress(cmd_args, out_file, base_frac, span_frac, stage_label, est_mb=0):
    if os.path.exists(out_file):
        try:
            os.remove(out_file)
        except Exception:
            pass
    _prog(base_frac + span_frac * 0.02, f"{stage_label} — запуск vfs_tools...")
    proc = subprocess.Popen(cmd_args, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    t_start = time.time()
    est_bytes = max(1024 * 1024, int(est_mb * 12))
    while proc.poll() is None:
        cur_sz = os.path.getsize(out_file) if os.path.exists(out_file) else 0
        elapsed = int(time.time() - t_start)
        if cur_sz > 0:
            ratio = min(0.95, cur_sz / max(est_bytes, cur_sz * 1.15))
            sz_mb = cur_sz / (1024 * 1024)
            _prog(base_frac + span_frac * ratio, f"{stage_label} — выгружено {sz_mb:.1f} МБ ({elapsed} сек)...")
        else:
            _prog(base_frac + span_frac * 0.05, f"{stage_label} — чтение метаданных ({elapsed} сек)...")
        time.sleep(0.1)
    proc.wait()
    _prog(base_frac + span_frac, f"{stage_label} — готово.")
    _prog(base_frac + span_frac, f"{stage_label} — готово.")
    _prog(base_frac + span_frac, f"{stage_label} — готово.")
    _prog(base_frac + span_frac, f"{stage_label} — готово.")

_prog(0.01, "Поиск камеры в конфигурации...")
vol_stats = []
all_ivs = []
total_mb = 0
for item in data.get('LocalConfig', []):
    if 'MultimediaStorage' in item.get('ServiceName', ''):
        xml_text = base64.b64decode(item['Main']['Value']['Data']).decode('utf-8', errors='ignore')
        root = ET.fromstring(xml_text)
        vols_nodes = [v for v in (root.findall('.//volumes/item') or ([root.find('.//volumes')] if root.find('.//volumes') is not None else [])) if (v.findtext('file_name') or '').strip()]
        tot_vols = max(1, len(vols_nodes))
        for v_idx, vol in enumerate(vols_nodes, 1):
            fname = (vol.findtext('file_name') or '').strip()
            ro = "RO" if (vol.findtext('readonly') or '0').strip() == '1' else "RW"
            if not fname or not os.path.exists(fname):
                continue
            v_base = (v_idx - 1) / tot_vols
            v_span = 1.0 / tot_vols
            run_vfs_with_progress(
                [vfs_bin, '--volume', fname, '--dump-fullness', '/tmp/vfs_full_cam.txt'],
                '/tmp/vfs_full_cam.txt',
                v_base, v_span * 0.15,
                f"Том {v_idx}/{tot_vols} ({fname}): поиск камеры"
            )
            full_txt = open('/tmp/vfs_full_cam.txt', errors='ignore').read() if os.path.exists('/tmp/vfs_full_cam.txt') else ''
            v_mb = 0
            for cm in re.finditer(r'^\s*\d+\s+\d+\s+(\d+)\s+[\d.]+\s+([0-9A-Fa-f-]{36})', full_txt, re.M):
                u = cm.group(2).upper()
                if u in target_uuids:
                    v_mb += int(cm.group(1))
            total_mb += v_mb
            
            run_vfs_with_progress(
                [vfs_bin, '--volume', fname, '--dump', '/tmp/vfs_dump_cam.txt'],
                '/tmp/vfs_dump_cam.txt',
                v_base + v_span * 0.15, v_span * 0.65,
                f"Том {v_idx}/{tot_vols} ({fname}): карта блоков",
                est_mb=v_mb if v_mb > 0 else 1024
            )
            v_ivs = []
            local_ctx = {}
            if os.path.exists('/tmp/vfs_dump_cam.txt'):
                fsize = max(1, os.path.getsize('/tmp/vfs_dump_cam.txt'))
                read_bytes = 0
                with open('/tmp/vfs_dump_cam.txt', errors='ignore') as df_f:
                    for l_no, line in enumerate(df_f, 1):
                        read_bytes += len(line)
                        if l_no % 50000 == 0:
                            sub_frac = min(1.0, read_bytes / fsize)
                            _prog(v_base + v_span * (0.80 + 0.20 * sub_frac), f"Том {v_idx}/{tot_vols} ({fname}): анализ записей ({int(sub_frac*100)}%)...")
                        um = re.match(r'^([0-9A-Fa-f-]{36})\s+#(\d+)', line.strip())
                        if um:
                            local_ctx[um.group(2)] = um.group(1).upper()
                        if re.search(r'\s\[[Dd]\]\s', line):
                            parts = line.split()
                            t_pair = re.findall(r'\b(20\d{2}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})\b', line)
                            if len(t_pair) >= 2 and len(parts) >= 6:
                                ctx_num = parts[5]
                                u = local_ctx.get(ctx_num, '')
                                if u in target_uuids:
                                    t_s = datetime.strptime(t_pair[0], '%Y-%m-%d %H:%M:%S')
                                    t_e = datetime.strptime(t_pair[1], '%Y-%m-%d %H:%M:%S')
                                    if t_e >= t_s:
                                        v_ivs.append((t_s, t_e))
                                        all_ivs.append((t_s, t_e))
            if v_mb > 0 or v_ivs:
                vol_stats.append((fname, ro, v_mb, v_ivs))

def merge_ivs(ivs, gap_sec=60):
    if not ivs:
        return []
    s_ivs = sorted(ivs)
    merged = [[s_ivs[0][0], s_ivs[0][1]]]
    for cs, ce in s_ivs[1:]:
        if (cs - merged[-1][1]).total_seconds() <= gap_sec:
            if ce > merged[-1][1]:
                merged[-1][1] = ce
        else:
            merged.append([cs, ce])
    return merged

def fmt_dur(secs):
    secs = int(secs)
    d = secs // 86400
    h = (secs % 86400) // 3600
    m = (secs % 3600) // 60
    if d > 0:
        return f"{secs/86400:.2f} дн. ({d} дн. {h} ч. {m} мин.)"
    if h > 0:
        return f"{secs/86400:.2f} дн. ({h} ч. {m} мин.)"
    return f"{secs/86400:.2f} дн. ({m} мин.)"

_prog_done("Поиск по серверу завершён.")
if not vol_stats:
    print("  · Записей по данной камере на сервере не найдено.")
else:
    labels_found = sorted(set(target_uuids.values()))
    print(f"  Камера: {', '.join(labels_found)}")
    for fname, ro, v_mb, v_ivs in vol_stats:
        m_v = merge_ivs(v_ivs, 0)
        v_secs = sum((e - s).total_seconds() for s, e in m_v)
        if m_v:
            t1, t2 = m_v[0][0], m_v[-1][1]
            print(f"    Том: {fname} [{ro}] -> {v_mb} МБ ({v_mb/1024:.2f} ГБ) | чистая запись: {fmt_dur(v_secs)} ({t1.strftime('%d.%m %H:%M')} .. {t2.strftime('%d.%m %H:%M')} UTC)")
        else:
            print(f"    Том: {fname} [{ro}] -> {v_mb} МБ ({v_mb/1024:.2f} ГБ)")
    
    m_all_exact = merge_ivs(all_ivs, 0)
    tot_secs = sum((e - s).total_seconds() for s, e in m_all_exact)
    if m_all_exact:
        g1, g2 = m_all_exact[0][0], m_all_exact[-1][1]
        print(f"  ИТОГО ПО СЕРВЕРУ: {total_mb} МБ ({total_mb/1024:.2f} ГБ) | Чистая запись: {fmt_dur(tot_secs)}")
        print(f"  Период (UTC): с {g1} по {g2} (разброс {(g2-g1).total_seconds()/86400:.2f} дн.)")
        m_chunks = merge_ivs(all_ivs, 60)
        print(f"  Фрагменты записи (склейка <1 мин, всего {len(m_chunks)} шт.):")
        for cs, ce in m_chunks[:25]:
            c_dur = int((ce - cs).total_seconds())
            print(f"    • {cs.strftime('%d.%m.%Y %H:%M:%S')} .. {ce.strftime('%d.%m.%Y %H:%M:%S')} UTC ({c_dur//60} мин. {c_dur%60} сек.)")
        if len(m_chunks) > 25:
            print(f"    • ... и ещё {len(m_chunks) - 25} фрагм.")
        tl_obj = {
            "srv": srv_title,
            "mb": total_mb,
            "secs": int(tot_secs),
            "ivs": [[int(s.timestamp()), int(e.timestamp())] for s, e in m_chunks]
        }
        print("__CAM_TL__|" + json.dumps(tl_obj, ensure_ascii=False))
    else:
        print(f"  ИТОГО ПО СЕРВЕРУ: {total_mb} МБ ({total_mb/1024:.2f} ГБ)")
PYCAM
)
    for target in "${all_targets[@]}"; do
        srv_idx=$((srv_idx + 1))
        [ "$target" != "LOCAL_SPARE" ] && [ "$target" = "$local_ip" ] && continue
        local srv_ip srv_upper srv_desc is_local=0
        if [ "$target" = "LOCAL_SPARE" ]; then
            srv_ip="${CURRENT_IP}"
            srv_upper=$(echo "$CURRENT_NODE" | tr '[:lower:]' '[:upper:]')
            [ "$srv_upper" = "—" ] && srv_upper=$(echo "$SPARE_HOST" | tr '[:lower:]' '[:upper:]')
            srv_desc="${CURRENT_HOST} (локальный узел)"
            is_local=1
        else
            srv_ip="$target"
            srv_upper=$(echo "${SERVERS[$srv_ip]}" | awk '{print $1}' | tr '[:lower:]' '[:upper:]')
            srv_desc="${SERVERS[$srv_ip]}"
        fi
        printf "
[K" >&2
        echo
        echo -e "${C_CYAN}${C_BOLD}▶ Сервер [${srv_idx}/${total_srvs}]: ${srv_upper} — ${srv_desc} (${srv_ip})${C_RESET}"
        if [ "$is_local" -eq 1 ] && systemctl is-active --quiet rtslib-fb-targetctl && ! systemctl is-active --quiet intellect-x; then
            printf "
[K" >&2
            warn "Узел ${srv_upper} сейчас в режиме iSCSI Target (диски отданы клиенту: ${ACTIVE_ISCSI_CLIENT})."
            continue
        fi
        if [ "$is_local" -eq 0 ] && ! is_host_reachable "$srv_ip"; then
            printf "
[K" >&2
            warn "Сервер ${srv_upper} (${srv_ip}) недоступен по сети — пропущен."
            continue
        fi
        local json_file=""
        local is_live_json=0
        if [ "$is_local" -eq 1 ] && systemctl is-active --quiet intellect-x; then
            rm -rf /tmp/itv_cam_chk_json && mkdir -p /tmp/itv_cam_chk_json && chmod 777 /tmp/itv_cam_chk_json
            sudo bash -c "cd /opt/ITV/IntellectX/bin && LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup backupJson /tmp/itv_cam_chk_json ${srv_upper} local shared" >/dev/null 2>&1
            if sudo test -f "/tmp/itv_cam_chk_json/${srv_upper}.json"; then
                sudo cp "/tmp/itv_cam_chk_json/${srv_upper}.json" "/tmp/itv_cam_${srv_upper}.json"
                sudo chown "${SSH_USER}:${SSH_USER}" "/tmp/itv_cam_${srv_upper}.json" 2>/dev/null || true
                json_file="/tmp/itv_cam_${srv_upper}.json"
                is_live_json=1
            fi
            sudo rm -rf /tmp/itv_cam_chk_json
        elif [ "$is_local" -eq 0 ]; then
            if ssh -o BatchMode=yes -o ConnectTimeout=3 "${SSH_USER}@${srv_ip}" "systemctl is-active --quiet intellect-x" 2>/dev/null; then
                ssh -o BatchMode=yes -o ConnectTimeout=6 "${SSH_USER}@${srv_ip}" "rm -rf /tmp/itv_cam_chk_json && mkdir -p /tmp/itv_cam_chk_json && chmod 777 /tmp/itv_cam_chk_json && cd /opt/ITV/IntellectX/bin && sudo LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup backupJson /tmp/itv_cam_chk_json ${srv_upper} local shared && sudo chmod -R 777 /tmp/itv_cam_chk_json" >/dev/null 2>&1
                if scp -q -o ConnectTimeout=3 "${SSH_USER}@${srv_ip}:/tmp/itv_cam_chk_json/${srv_upper}.json" "/tmp/itv_cam_${srv_upper}.json" 2>/dev/null; then
                    ssh -o BatchMode=yes -o ConnectTimeout=2 "${SSH_USER}@${srv_ip}" "rm -rf /tmp/itv_cam_chk_json" 2>/dev/null
                    json_file="/tmp/itv_cam_${srv_upper}.json"
                    is_live_json=1
                fi
            fi
        fi
        if [ -z "$json_file" ] || [ ! -f "$json_file" ]; then
            json_file=$(find_best_json_for_node "$srv_upper" 2>/dev/null || true)
        fi
        if [ -z "$json_file" ] || [ ! -f "$json_file" ]; then
            printf "
[K" >&2
            warn "Файл ${srv_upper}.json не найден — невозможно проверить архивы."
            continue
        fi
        local gmap_b64 py_cam_b64
        gmap_b64=$(printf '%s' "$global_cam_map" | base64 -w0 2>/dev/null || printf '%s' "$global_cam_map" | base64 | tr -d '
')
        py_cam_b64=$(printf '%s' "$py_cam_worker" | base64 -w0 2>/dev/null || printf '%s' "$py_cam_worker" | base64 | tr -d '
')
        if [ "$is_local" -eq 1 ]; then
            printf '%s' "$py_cam_b64" | base64 -d > /tmp/itv_cam_loc.py
            sudo python3 -u /tmp/itv_cam_loc.py "$json_file" "$CAM_NUM" "${srv_upper} (${srv_ip})" "$srv_idx" "$total_srvs" "$gmap_b64"
            rm -f /tmp/itv_cam_loc.py
        else
            local rem_json="/tmp/itv_cam_rem_${srv_upper}.json"
            scp -q "$json_file" "${SSH_USER}@${srv_ip}:${rem_json}" 2>/dev/null
            ssh -o BatchMode=yes -o ConnectTimeout=15 "${SSH_USER}@${srv_ip}"                 "printf '%s' '${py_cam_b64}' | base64 -d > /tmp/itv_cam_w.py && sudo python3 -u /tmp/itv_cam_w.py '${rem_json}' '${CAM_NUM}' '${srv_upper}_${srv_ip}' '${srv_idx}' '${total_srvs}' '${gmap_b64}'; rm -f '${rem_json}' /tmp/itv_cam_w.py"
        fi
        [[ "$json_file" == /tmp/*_from_zip.json || "$is_live_json" -eq 1 ]] && rm -f "$json_file"
    done
    printf "
[K" >&2
}
# ============================================================
#  ДИАГНОСТИКА ЗДОРОВЬЯ СЕРВЕРОВ И ДОМЕНА ИНТЕЛЛЕКТ-X
# ============================================================
check_servers_health() {
    step_header "Комплексная диагностика серверов и доменов Интеллект-X"

    local local_ip
    local_ip=$(get_current_ip_quick)

    local prod_nodes=()
    for ip in "${SERVERS_ORDER[@]}"; do
        local rname
        rname=$(echo "${SERVERS[$ip]}" | awk '{print $1}' | tr '[:lower:]' '[:upper:]')
        [ -n "$rname" ] && prod_nodes+=("$rname")
    done
    local prod_nodes_arg="${prod_nodes[*]}"

    local sp_up
    sp_up=$(echo "$SPARE_HOST" | tr '[:lower:]' '[:upper:]')
    local loc_node_up
    loc_node_up=$(echo "$CURRENT_NODE" | tr '[:lower:]' '[:upper:]')
    [ "$loc_node_up" = "—" ] && loc_node_up="$sp_up"

    local is_spare_masquerading=0
    for pn in "${prod_nodes[@]}"; do
        [ "$pn" = "$loc_node_up" ] && is_spare_masquerading=1
    done

    local local_status_out=""
    local prod_status_out=""

    # 1. Опрос локального узла (свой изолированный домен или боевой при подмене)
    if systemctl is-active --quiet intellect-x; then
        if [ "$is_spare_masquerading" -eq 1 ]; then
            prod_status_out=$(cd /opt/ITV/IntellectX/bin && LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh hostagent status $prod_nodes_arg 2>/dev/null || true)
        else
            local_status_out=$(cd /opt/ITV/IntellectX/bin && LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh hostagent status "$loc_node_up" 2>/dev/null || true)
        fi
    fi

    # 2. Если боевой домен ещё не опрошен (spare в своём отдельном домене), опрашиваем первый доступный боевой сервер
    if [ -z "$prod_status_out" ] && [ -n "$prod_nodes_arg" ]; then
        for srv_ip in "${SERVERS_ORDER[@]}"; do
            [ "$srv_ip" = "$local_ip" ] && continue
            if is_host_reachable "$srv_ip"; then
                local rem_st
                rem_st=$(ssh -o BatchMode=yes -o ConnectTimeout=5 "${SSH_USER}@${srv_ip}"                     "if systemctl is-active --quiet intellect-x; then cd /opt/ITV/IntellectX/bin && LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh hostagent status $prod_nodes_arg 2>/dev/null; fi" 2>/dev/null || true)
                if [ -n "$rem_st" ]; then
                    prod_status_out="$rem_st"
                    break
                fi
            fi
        done
    fi

    local check_ips=("LOCAL_SPARE" "${SERVERS_ORDER[@]}")

    for target in "${check_ips[@]}"; do
        [ "$target" != "LOCAL_SPARE" ] && [ "$target" = "$local_ip" ] && continue
        local srv_ip srv_upper srv_desc is_local=0
        if [ "$target" = "LOCAL_SPARE" ] || [ "$target" = "$local_ip" ]; then
            srv_ip="${CURRENT_IP}"
            srv_upper="$loc_node_up"
            srv_desc="${CURRENT_HOST} (локальный узел)"
            is_local=1
        else
            srv_ip="$target"
            local rname
            rname=$(echo "${SERVERS[$srv_ip]}" | awk '{print $1}')
            srv_upper=$(echo "$rname" | tr '[:lower:]' '[:upper:]')
            srv_desc="${SERVERS[$srv_ip]}"
        fi

        echo
        echo -e "${C_CYAN}${C_BOLD}▶ Узел: ${srv_upper} — ${srv_desc} (${srv_ip})${C_RESET}"

        if [ "$is_local" -eq 0 ]; then
            if ! is_host_reachable "$srv_ip"; then
                err "Сеть / SSH  : НЕДОСТУПЕН (нет ответа на ping или SSH)"
                if [ -n "$prod_status_out" ]; then
                    local d_st
                    d_st=$(echo "$prod_status_out" | awk -v n="$srv_upper" '$1==n {print $2}')
                    [ -n "$d_st" ] && info "Домен ITV   : ${d_st}"
                fi
                continue
            fi
            ok "Сеть / SSH  : ДОСТУПЕН"
        else
            ok "Сеть / SSH  : ЛОКАЛЬНЫЙ УЗЕЛ"
        fi

        local diag_cmd='
            UPT=$(uptime -p 2>/dev/null | sed "s/^up //")
            LOAD=$(awk "{print \$1", "\$2", "\$3}" /proc/loadavg 2>/dev/null)
            MEM=$(free -m 2>/dev/null | awk "/^Mem:/ {printf "%d / %d МБ (%.0f%%)", \$3, \$2, \$3*100/\$2}")
            DISK=$(df -h / 2>/dev/null | awk "NR==2 {printf "%s / %s (%s)", \$3, \$2, \$5}")
            echo "SYS|Uptime: ${UPT} | Load: ${LOAD} | RAM: ${MEM} | Диск (/): ${DISK}"

            if systemctl is-active --quiet intellect-x; then
                echo "SVC|ACTIVE"
                cd /opt/ITV/IntellectX/bin 2>/dev/null
                VER=$(LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh hostagent info 2>/dev/null | awk -F: "/NgpVersion|DetectorPack|IPDriverPack/ {gsub(/^[ 	]+|[ 	]+$/,"",\$1); gsub(/^[ 	]+|[ 	]+$/,"",\$2); printf "%s=%s; ", \$1, \$2}")
                [ -n "$VER" ] && echo "VER|${VER}"
                INTG=$(LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh hostagent integrity 2>/dev/null | tr "
" " " | xargs)
                [ -n "$INTG" ] && echo "INT|${INTG}"
            else
                if systemctl is-active --quiet rtslib-fb-targetctl; then
                    echo "SVC|TARGET_MODE"
                else
                    echo "SVC|STOPPED"
                fi
            fi

            ISCSI_CNT=$(sudo iscsiadm -m session 2>/dev/null | wc -l)
            [ "$ISCSI_CNT" -gt 0 ] && echo "ISCSI|Подключено сессий iSCSI: ${ISCSI_CNT}"
        '

        local raw_diag=""
        if [ "$is_local" -eq 1 ]; then
            raw_diag=$(bash -c "$diag_cmd" 2>/dev/null)
        else
            raw_diag=$(ssh -o BatchMode=yes -o ConnectTimeout=8 "${SSH_USER}@${srv_ip}" "$diag_cmd" 2>/dev/null)
        fi

        while IFS= read -r dline; do
            [ -z "$dline" ] && continue
            local tag="${dline%%|*}"
            local val="${dline#*|}"
            case "$tag" in
                SYS) info "Система     : ${val}" ;;
                SVC)
                    if [ "$val" = "ACTIVE" ]; then
                        ok "Intellect-X : СЛУЖБА ЗАПУЩЕНА"
                    elif [ "$val" = "TARGET_MODE" ]; then
                        warn "Intellect-X : ОСТАНОВЛЕН (узел в режиме iSCSI Target)"
                    else
                        err "Intellect-X : СЛУЖБА ОСТАНОВЛЕНА!"
                    fi
                    ;;
                VER) info "Версии ПО   : ${val}" ;;
                INT)
                    if [[ "$val" == *"SI_TRUSTED"* ]]; then
                        ok "Целостность : ${val}"
                    else
                        warn "Целостность : ${val}"
                    fi
                    ;;
                ISCSI) warn "iSCSI Архив : ${val}" ;;
            esac
        done <<< "$raw_diag"
    done

    if [ -n "$prod_status_out" ] || [ -n "$local_status_out" ]; then
        echo
        echo -e "${C_CYAN}${C_BOLD}▶ Видимость узлов в доменах ITV (hostagent status):${C_RESET}"
        if [ -n "$prod_status_out" ]; then
            info "Основной домен серверов:"
            while IFS= read -r sline; do
                [ -z "$sline" ] && continue
                local n_name n_state
                n_name=$(echo "$sline" | awk '{print $1}')
                n_state=$(echo "$sline" | awk '{print $2}')
                if [ "$n_state" = "ACTIVE" ]; then
                    ok "${n_name} -> ACTIVE"
                else
                    warn "${n_name} -> ${n_state}"
                fi
            done <<< "$prod_status_out"
        fi
        if [ -n "$local_status_out" ]; then
            info "Резервный домен (${CURRENT_DOMAIN}):"
            while IFS= read -r sline; do
                [ -z "$sline" ] && continue
                local n_name n_state
                n_name=$(echo "$sline" | awk '{print $1}')
                n_state=$(echo "$sline" | awk '{print $2}')
                if [ "$n_state" = "ACTIVE" ]; then
                    ok "${n_name} -> ACTIVE"
                else
                    warn "${n_name} -> ${n_state}"
                fi
            done <<< "$local_status_out"
        fi
    fi
}


# ============================================================
#  ОТЧЁТ ПО ЛИЦЕНЗИЯМ, КВОТАМ, GUARDANT И ПРИВЯЗКЕ К УЗЛАМ
# ============================================================
inspect_licenses_report() {
    step_header "Анализ лицензий, квот, привязки к оборудованию и ключей Guardant"

    local local_ip
    local_ip=$(get_current_ip_quick)
    local all_nodes=("LOCAL_SPARE" "${SERVERS_ORDER[@]}")

    # 1. Проверяем физические USB-ключи Guardant (VID 0a89) на всех доступных серверах
    local guardant_usb_info=""
    for target in "${all_nodes[@]}"; do
        [ "$target" != "LOCAL_SPARE" ] && [ "$target" = "$local_ip" ] && continue
        local srv_ip srv_upper is_loc=0
        if [ "$target" = "LOCAL_SPARE" ] || [ "$target" = "$local_ip" ]; then
            srv_ip="${CURRENT_IP}"
            srv_upper=$(echo "$CURRENT_NODE" | tr '[:lower:]' '[:upper:]')
            [ "$srv_upper" = "—" ] && srv_upper=$(echo "$SPARE_HOST" | tr '[:lower:]' '[:upper:]')
            is_loc=1
        else
            srv_ip="$target"
            srv_upper=$(echo "${SERVERS[$srv_ip]}" | awk '{print $1}' | tr '[:lower:]' '[:upper:]')
        fi

        local usb_line="не проверялся (узел недоступен)"
        if [ "$is_loc" -eq 1 ]; then
            local g_out
            g_out=$(lsusb 2>/dev/null | grep -iE "0a89|guardant|aktiv" || true)
            if [ -n "$g_out" ]; then
                usb_line="ОБНАРУЖЕН USB-ключ (${g_out})"
            else
                usb_line="USB-ключ Guardant не подключён"
            fi
        elif is_host_reachable "$srv_ip"; then
            local g_out
            g_out=$(ssh -o BatchMode=yes -o ConnectTimeout=4 "${SSH_USER}@${srv_ip}" "lsusb 2>/dev/null | grep -iE '0a89|guardant|aktiv' || true" 2>/dev/null)
            if [ -n "$g_out" ]; then
                usb_line="ОБНАРУЖЕН USB-ключ (${g_out})"
            else
                usb_line="USB-ключ Guardant не подключён"
            fi
        fi
        guardant_usb_info+="${srv_upper}|${srv_ip}|${usb_line}"$'\n'
    done

    # 2. Собираем свежий JSON (приоритет — боевой сервер из SERVERS_ORDER, чтобы видеть основную лицензию с Guardant)
    local lic_json=""
    local is_tmp_lic=0

    for srv_ip in "${SERVERS_ORDER[@]}"; do
        [ "$srv_ip" = "$local_ip" ] && continue
        if is_host_reachable "$srv_ip"; then
            local srv_up
            srv_up=$(echo "${SERVERS[$srv_ip]}" | awk '{print $1}' | tr '[:lower:]' '[:upper:]')
            if ssh -o BatchMode=yes -o ConnectTimeout=4 "${SSH_USER}@${srv_ip}" "systemctl is-active --quiet intellect-x" 2>/dev/null; then
                ssh -o BatchMode=yes -o ConnectTimeout=8 "${SSH_USER}@${srv_ip}"                     "rm -rf /tmp/itv_lic_tmp && mkdir -p /tmp/itv_lic_tmp && chmod 777 /tmp/itv_lic_tmp && cd /opt/ITV/IntellectX/bin && sudo LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup backupJson /tmp/itv_lic_tmp ${srv_up} local shared license tickets && sudo chmod -R 777 /tmp/itv_lic_tmp" >/dev/null 2>&1
                if scp -q -o ConnectTimeout=4 "${SSH_USER}@${srv_ip}:/tmp/itv_lic_tmp/${srv_up}.json" "/tmp/itv_lic_live.json" 2>/dev/null; then
                    ssh -o BatchMode=yes -o ConnectTimeout=2 "${SSH_USER}@${srv_ip}" "rm -rf /tmp/itv_lic_tmp" 2>/dev/null
                    lic_json="/tmp/itv_lic_live.json"
                    is_tmp_lic=1
                    info "Основная лицензия загружена с боевого узла: ${srv_up} (${srv_ip})"
                    break
                fi
            fi
        fi
    done

    if [ -z "$lic_json" ] && systemctl is-active --quiet intellect-x; then
        local sp_up
        sp_up=$(echo "$CURRENT_NODE" | tr '[:lower:]' '[:upper:]')
        [ "$sp_up" = "—" ] && sp_up=$(echo "$SPARE_HOST" | tr '[:lower:]' '[:upper:]')
        rm -rf /tmp/itv_lic_tmp && mkdir -p /tmp/itv_lic_tmp && chmod 777 /tmp/itv_lic_tmp
        sudo bash -c "cd /opt/ITV/IntellectX/bin && LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup backupJson /tmp/itv_lic_tmp ${sp_up} local shared license tickets" >/dev/null 2>&1
        if sudo test -f "/tmp/itv_lic_tmp/${sp_up}.json"; then
            sudo cp "/tmp/itv_lic_tmp/${sp_up}.json" "/tmp/itv_lic_live.json"
            sudo chown "${SSH_USER}:${SSH_USER}" "/tmp/itv_lic_live.json" 2>/dev/null || true
            lic_json="/tmp/itv_lic_live.json"
            is_tmp_lic=1
        fi
        sudo rm -rf /tmp/itv_lic_tmp
    fi

    if [ -z "$lic_json" ] || [ ! -f "$lic_json" ]; then
        local latest_ts
        latest_ts=$(get_latest_local_ts)
        if [ -n "$latest_ts" ]; then
            lic_json=$(find "${BACKUPS_DIR}/${latest_ts}" -maxdepth 1 -name "*.json" ! -iname "${SPARE_HOST}.json" | head -n 1)
            [ -z "$lic_json" ] && lic_json=$(find "${BACKUPS_DIR}/${latest_ts}" -maxdepth 1 -name "*.json" | head -n 1)
        fi
    fi

    if [ -z "$lic_json" ] || [ ! -f "$lic_json" ]; then
        err "Не найден JSON с лицензией (ни на серверах, ни в каталоге бэкапов)!"
        return 1
    fi

    python3 - "$lic_json" "$BACKUPS_DIR" "$guardant_usb_info" << 'PYLIC'
import sys, os, json, base64, glob, xml.etree.ElementTree as ET
from datetime import datetime

_, lic_path, bkp_root, usb_raw = sys.argv
data = json.load(open(lic_path, encoding='utf-8'))

# 1. Физические ключи Guardant по серверам
print("▶ Физические USB-ключи Guardant на серверах:")
for line in usb_raw.strip().splitlines():
    if not line.strip(): continue
    parts = line.split('|', 2)
    if len(parts) == 3:
        u_srv, u_ip, u_msg = parts
        mark = "✔" if "ОБНАРУЖЕН" in u_msg else "·"
        print(f"  {mark} {u_srv} ({u_ip}): {u_msg}")

# 2. Разбор LicenseKey
lk = data.get('LicenseKey') or {}
val_b64 = lk.get('Value', '') if isinstance(lk, dict) else (lk if isinstance(lk, str) else '')
if not val_b64:
    print("\n▶ Лицензионный ключ (LicenseKey): [!] отсутствует в конфигурации")
    sys.exit(0)

raw = base64.b64decode(val_b64)
xml_idx = raw.find(b'<?xml')
if xml_idx == -1:
    print("\n▶ Лицензионный ключ: не удалось найти XML-документ внутри подписи")
    sys.exit(0)

root = ET.fromstring(raw[xml_idx:].decode('utf-8', errors='ignore'))
ld = root.find('LicenseDocument') or root

def fmt_dt(s):
    if not s: return "—"
    try:
        dt = datetime.strptime(s.strip(), '%Y%m%dT%H%M%S')
        if dt.year >= 2099:
            return f"{dt.strftime('%d.%m.%Y %H:%M')} (бессрочная)"
        return dt.strftime('%d.%m.%Y %H:%M:%S')
    except Exception:
        return s

begins = fmt_dt(ld.findtext('BeginsAt'))
ends = fmt_dt(ld.findtext('EndsAt'))
issued = fmt_dt(ld.findtext('IssuedAt'))

attrs = {}
ru_names = {}
for it in ld.findall('./Attributes/item'):
    k = (it.findtext('first') or '').strip()
    v_b64 = (it.findtext('second') or '').strip()
    try:
        v_dec = base64.b64decode(v_b64).decode('utf-8', errors='ignore')
    except Exception:
        v_dec = v_b64
    attrs[k] = v_dec
    if k == 'ConstraintAttributes':
        try:
            ca = json.loads(v_dec)
            for ck, cv in ca.items():
                if isinstance(cv, dict):
                    ru_names[ck] = cv.get('ru') or cv.get('en') or ck
        except Exception:
            pass

def human_q(k):
    label = ru_names.get(k, '')
    return f"{label} ({k})" if (label and label != k) else k

print("\n▶ Общие сведения о лицензии:")
print(f"  · Редакция / Продукт : {attrs.get('OEMName', '—')}")
print(f"  · ID ключа / Активац.: {attrs.get('ID', '—')} | Управляемый ключ: {attrs.get('ManagedKey', '—')}")
print(f"  · Выпущена           : {issued}")
print(f"  · Действует с        : {begins}")
print(f"  · Действует по       : {ends}")

# 3. Общие (доменные) квоты GlobalConstraints
g_items = ld.findall('./GlobalConstraints/item')
print("\n▶ Общие доменные квоты (GlobalConstraints):")
if not g_items:
    print("  · Нет общих плавающих квот (квоты привязаны к конкретным серверам)")
else:
    for gi in g_items:
        qk = (gi.findtext('first') or '').strip()
        qv = (gi.findtext('second') or '').strip()
        print(f"  · {human_q(qk)}: {qv}")

# 4. Привязка хостов и квоты по серверам (Hosts)
print("\n▶ Привязка к серверам и квоты по узлам (Hosts):")
host_items = ld.findall('./Hosts/item')
if not host_items:
    print("  · В лицензии нет привязанных серверов")
else:
    for hi in host_items:
        h_name = (hi.findtext('first') or '').strip()
        h_body = hi.find('second')
        os_str = (h_body.findtext('OS') or '—').strip() if h_body is not None else '—'

        hw_list = h_body.findall('./Hardware/item') if h_body is not None else []
        has_guardant = False
        guardant_details = []
        hw_summary = []
        for hw in hw_list:
            hw_type = (hw.findtext('first') or '').strip()
            hw_val = (hw.findtext('second') or '').strip()
            if hw_type.lower() == 'guardant':
                has_guardant = True
                guardant_details.append(hw_val)
            else:
                try:
                    j_hw = json.loads(hw_val)
                    if hw_type == 'cpu' and 'model' in j_hw:
                        hw_summary.append(f"CPU: {j_hw['model']}")
                    elif hw_type == 'motherboard' and j_hw.get('serial') not in (None, '', '0'):
                        hw_summary.append(f"MB: {j_hw['serial']}")
                    elif hw_type == 'hdd' and j_hw.get('serial'):
                        hw_summary.append(f"HDD: {j_hw['serial']}")
                    elif hw_type == 'nic' and j_hw.get('mac'):
                        hw_summary.append(f"MAC: {j_hw['mac']}")
                except Exception:
                    hw_summary.append(hw_type)

        if has_guardant:
            bind_str = f"АППАРАТНЫЙ КЛЮЧ GUARDANT ({', '.join(guardant_details)})"
        else:
            unique_hw = list(dict.fromkeys(hw_summary))
            bind_str = f"ОБОРУДОВАНИЕ СЕРВЕРА ({', '.join(unique_hw[:4])})" if unique_hw else "Оборудование (HWID)"

        print(f"  ● Узел: {h_name} (OS: {os_str})")
        print(f"    Привязка : {bind_str}")

        c_items = h_body.findall('./Constraints/item') if h_body is not None else []
        if not c_items:
            print("    Квоты    : без индивидуальных ограничений (или базовый бесплатный режим)")
        else:
            print("    Квоты    :")
            for ci in c_items:
                ck = (ci.findtext('first') or '').strip()
                cv = (ci.findtext('second') or '').strip()
                print(f"      - {human_q(ck)}: {cv}")

# 4.5. Индивидуальные лицензионные ключи по каждому серверу (из бэкапов узлов)
print("\n▶ Индивидуальные ключи на серверах (по локальным снимкам узлов):")
latest_dirs_lic = sorted(glob.glob(os.path.join(bkp_root, '20*')))
if latest_dirs_lic:
    for jf in sorted(glob.glob(os.path.join(latest_dirs_lic[-1], '*.json'))):
        try:
            node_name = os.path.basename(jf)[:-5]
            jd = json.load(open(jf, encoding='utf-8'))
            nlk = jd.get('LicenseKey') or {}
            nb64 = nlk.get('Value', '') if isinstance(nlk, dict) else (nlk if isinstance(nlk, str) else '')
            if not nb64:
                print(f"  ● {node_name}: индивидуальный ключ отсутствует")
                continue
            nraw = base64.b64decode(nb64)
            nidx = nraw.find(b'<?xml')
            if nidx == -1:
                continue
            nroot = ET.fromstring(nraw[nidx:].decode('utf-8', errors='ignore'))
            nld = nroot.find('LicenseDocument') or nroot
            n_id = "—"
            n_oem = "—"
            for ait in nld.findall('./Attributes/item'):
                ak = (ait.findtext('first') or '').strip()
                av = (ait.findtext('second') or '').strip()
                try:
                    av_dec = base64.b64decode(av).decode('utf-8', errors='ignore')
                except Exception:
                    av_dec = av
                if ak == 'ID': n_id = av_dec
                elif ak == 'OEMName': n_oem = av_dec
            n_hosts = []
            for nhi in nld.findall('./Hosts/item'):
                hn = (nhi.findtext('first') or '').strip()
                hb = nhi.find('second')
                g_ids = [ (hw.findtext('second') or '').strip() for hw in (hb.findall('./Hardware/item') if hb is not None else []) if (hw.findtext('first') or '').strip().lower() == 'guardant' ]
                q_cnt = 0
                for ci in (hb.findall('./Constraints/item') if hb is not None else []):
                    if (ci.findtext('first') or '').strip() == 'DeviceIpint':
                        q_cnt = (ci.findtext('second') or '0').strip()
                bind_tag = f"Guardant {','.join(g_ids)}" if g_ids else "HWID оборудования"
                n_hosts.append(f"{hn} [{bind_tag}, камер: {q_cnt}]")
            print(f"  ● {node_name}: ID={n_id} ({n_oem}) -> {', '.join(n_hosts) if n_hosts else 'без привязки к хосту'}")
        except Exception as e:
            print(f"  ● {os.path.basename(jf)[:-5]}: ошибка чтения ключа ({e})")

# 5. Фактическое использование каналов и архивов по серверам из свежих бэкапов
print("\n▶ Фактический расход ресурсов по серверам (из конфигов):")
latest_dirs = sorted(glob.glob(os.path.join(bkp_root, '20*')))
if latest_dirs:
    for jf in sorted(glob.glob(os.path.join(latest_dirs[-1], '*.json'))):
        try:
            jd = json.load(open(jf, encoding='utf-8'))
            node = os.path.basename(jf)[:-5]
            cams = [x for x in jd.get('LocalConfig', []) if x.get('ServiceName', '').startswith('DeviceIpint.')]
            archs = [x for x in jd.get('LocalConfig', []) if x.get('ServiceName', '').startswith('MultimediaStorage.')]
            dets = [x for x in jd.get('LocalConfig', []) if 'Detector' in x.get('ServiceName', '')]
            print(f"  · {node}: камер (DeviceIpint) = {len(cams)}, архивов = {len(archs)}, детекторов = {len(dets)}")
        except Exception:
            pass

# 6. Активные тикеты (Tickets)
tickets = data.get('Tickets') or []
print(f"\n▶ Активные тикеты домена (Tickets): {len(tickets)} шт.")
for tk in tickets:
    if isinstance(tk, dict):
        print(f"  · Узел: {tk.get('Node', '—')} | Тип: {tk.get('Type', '—')} | Время: {tk.get('Timestamp', '—')}")
PYLIC

    [ "$is_tmp_lic" -eq 1 ] && rm -f "$lic_json"
}

apply_backup_json() {
    local NODE_UPPER=$1
    local IS_STRICT=$2
    local MODIFY_VOLS=$3

    local ORIGINAL_JSON=""
    ORIGINAL_JSON=$(find_best_json_for_node "$NODE_UPPER" 2>/dev/null || true)

    if [ -z "$ORIGINAL_JSON" ] || [ ! -f "$ORIGINAL_JSON" ]; then
        if [ "$IS_STRICT" -eq 1 ]; then
            err "Файл ${NODE_UPPER}.json не найден ни в каталогах бэкапов, ни в архивах!"
            err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
        else
            warn "Файл ${NODE_UPPER}.json не найден ни в каталогах, ни в архивах — пропускаю restoreJson."
            return
        fi
    fi

    info "Используется файл бэкапа: ${ORIGINAL_JSON}"
    local TARGET_JSON="$ORIGINAL_JSON"
    local IS_TEMP_ZIP_EXTRACT=0
    [[ "$ORIGINAL_JSON" == /tmp/*_from_zip.json ]] && IS_TEMP_ZIP_EXTRACT=1

    if [ "$MODIFY_VOLS" -eq 1 ]; then
        TARGET_JSON="/tmp/${NODE_UPPER}_modify.json"
        progress_bar 10 "Модификация дисков в JSON..."
        python3 -c "
import json, re, base64
vols_list = '$DEVICES_RAW'.split(';')
vols_list = [v.strip() for v in vols_list if v.strip()]
with open('$ORIGINAL_JSON', 'r', encoding='utf-8') as f:
    data = json.load(f)
for item in data.get('LocalConfig', []):
    if 'MultimediaStorage' in item.get('ServiceName', ''):
        b64_data = item['Main']['Value']['Data']
        xml_text = base64.b64decode(b64_data).decode('utf-8', errors='ignore')
        xml_items = ''
        for disk in vols_list:
            xml_items += f'<item><file_name>{disk}</file_name><username></username><password></password><readonly>0</readonly><auto_mount>1</auto_mount></item>'
        new_volumes = f'<count>{len(vols_list)}</count><item_version>0</item_version>{xml_items}'
        xml_text_modified = re.sub(r'<volumes>.*?</volumes>', f'<volumes>{new_volumes}</volumes>', xml_text, flags=re.DOTALL)
        modified_b64 = base64.b64encode(xml_text_modified.encode('utf-8')).decode('utf-8')
        item['Main']['Value']['Data'] = modified_b64
with open('$TARGET_JSON', 'w', encoding='utf-8') as f:
    json.dump(data, f, ensure_ascii=False)
"
        if [ ! -f "$TARGET_JSON" ]; then
            err "Не удалось создать $TARGET_JSON!"
            err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
        fi
        progress_bar 30 "JSON готов."
    else
        progress_bar 30 "Используется оригинальный ${NODE_UPPER}.json без изменения дисков..."
    fi
    progress_bar 40 "Перезапуск локального intellect-x под новую ноду (${NODE_UPPER})..."
    sudo systemctl restart intellect-x 2>/dev/null
    progress_bar 50 "Ожидание регистрации ноды ${NODE_UPPER} в CORBA..."
    echo
    local rc=1
    local attempt=1
    local max_attempts=30
    while [ $attempt -le $max_attempts ]; do
        sudo bash -c "cd /opt/ITV/IntellectX/bin && LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup restoreJson \"$TARGET_JSON\" ${NODE_UPPER} local shared license tickets deleteLocal deleteShared" >/dev/null 2>&1
        rc=$?
        if [ $rc -eq 0 ]; then
            ok "Первичная отправка restoreJson выполнена (попытка ${attempt}/${max_attempts})."
            break
        fi
        info "CORBA для ${NODE_UPPER} ещё запускается (попытка ${attempt}/${max_attempts})..."
        sleep 2
        attempt=$((attempt + 1))
    done
    if [ $rc -ne 0 ]; then
        sudo bash -c "cd /opt/ITV/IntellectX/bin && LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup restoreJson \"$TARGET_JSON\" ${NODE_UPPER} local shared license tickets deleteLocal deleteShared"
        warn "restoreJson завершился с ошибкой."
    else
        spinner_wait 8 "Пауза перед контрольной повторной отправкой JSON"
        progress_bar 80 "Контрольная повторная отправка конфигурации (restoreJson)..."
        sudo bash -c "cd /opt/ITV/IntellectX/bin && LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup restoreJson \"$TARGET_JSON\" ${NODE_UPPER} local shared license tickets deleteLocal deleteShared" >/dev/null 2>&1
        if [ $? -eq 0 ]; then
            echo
            ok "Контрольный restoreJson успешно выполнен."
        else
            echo
            warn "Контрольный restoreJson вернул предупреждение."
        fi
    fi
    if [ "$MODIFY_VOLS" -eq 1 ]; then
        rm -f "$TARGET_JSON"
        progress_bar 100 "Временный JSON удалён."
    else
        progress_bar 100 "Оригинальная конфигурация применена."
    fi
    [ "$IS_TEMP_ZIP_EXTRACT" -eq 1 ] && rm -f "$ORIGINAL_JSON"
}

# ============================================================
#  ТИХИЙ ЗАПУСК ИЗ CRON (--auto-backup)
# ============================================================
AUTO_BACKUP_MODE=0
if [ "$1" = "--auto-backup" ]; then
    AUTO_BACKUP_MODE=1
    echo "============================================================"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Запуск планового автобэкапа"
    TOTAL_STEPS=2
    collect_and_distribute_all_backups
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Плановый автобэкап завершён"
    exit 0
fi

# ============================================================
# ТЕКУЩЕЕ СОСТОЯНИЕ (для вывода в меню)
# ============================================================
collect_current_state() {
    CURRENT_NODE="—"
    if [ -f /opt/ITV/IntellectX/instance.conf ]; then
        local raw
        raw=$(grep -E '^\s*(export\s+)?NGP_NODE_NAME\s*=' /opt/ITV/IntellectX/instance.conf 2>/dev/null | head -n1 | sed 's/.*=\s*//')
        raw=$(echo "$raw" | tr -d '"' | tr -d "'" | xargs)
        [ -n "$raw" ] && CURRENT_NODE="$raw"
    fi
    CURRENT_DOMAIN="—"
    if [ -f /opt/ITV/IntellectX/instance.conf ]; then
        local draw
        draw=$(grep -E '^\s*(export\s+)?NGP_DOMAIN(_NAME)?\s*=' /opt/ITV/IntellectX/instance.conf 2>/dev/null | head -n1 | sed 's/.*=\s*//' | tr -d '"' | tr -d "'" | xargs)
        [ -n "$draw" ] && CURRENT_DOMAIN="$draw"
    fi
    if [ "$CURRENT_DOMAIN" = "—" ] && command -v debconf-show &>/dev/null; then
        local dconf
        dconf=$(sudo debconf-show intellect-x 2>/dev/null | grep -i 'domain' | head -n1 | awk -F': ' '{print $2}' | xargs)
        if [ -n "$dconf" ] && [ "$dconf" != "__KEEP__" ]; then
            CURRENT_DOMAIN="$dconf"
        fi
    fi
    if [ "$CURRENT_DOMAIN" = "—" ] && [ "$CURRENT_NODE" != "—" ]; then
        local j_dom
        j_dom=$(find_best_json_for_node "$CURRENT_NODE" 2>/dev/null || true)
        if [ -n "$j_dom" ] && [ -f "$j_dom" ]; then
            CURRENT_DOMAIN=$(python3 -c '
import sys, json, base64, re
d = json.load(open(sys.argv[-1], encoding="utf-8"))
for sec in ("SharedConfig", "LocalConfig"):
    for it in d.get(sec, []):
        fn = it.get("Meta", {}).get("FriendlyName", {})
        if it.get("ServiceName") == "DOMAIN/COMMON.CFG":
            b64 = it.get("Main", {}).get("Value", {}).get("Data", "")
            if b64:
                xt = base64.b64decode(b64).decode("utf-8", errors="ignore")
                m = re.search(r"<friendly_name>([^<]+)</friendly_name>", xt)
                if m and m.group(1).strip():
                    print(m.group(1).strip()); sys.exit(0)
tks = d.get("Tickets") or []
if tks and isinstance(tks[-1], dict) and tks[-1].get("Domain"):
    print(tks[-1]["Domain"][:8] + "...")
' "$j_dom" 2>/dev/null)
            [[ "$j_dom" == /tmp/*_from_zip.json ]] && rm -f "$j_dom"
            [ -z "$CURRENT_DOMAIN" ] && CURRENT_DOMAIN="—"
        fi
    fi
    CURRENT_HOST=$(hostname 2>/dev/null)
    [ -z "$CURRENT_HOST" ] && CURRENT_HOST="—"
    local ipmask
    ipmask=$(ip -4 -o addr show dev "$INTERFACE" 2>/dev/null | awk '{print $4}' | head -n1 | xargs)
    if [ -n "$ipmask" ]; then
        CURRENT_IP=$(echo "$ipmask" | cut -d'/' -f1)
        local pfx=$(echo "$ipmask" | cut -d'/' -f2)
        CURRENT_MASK=$(python3 -c "import ipaddress; print(ipaddress.IPv4Network('0.0.0.0/' + '$pfx').netmask)" 2>/dev/null)
        [ -z "$CURRENT_MASK" ] && CURRENT_MASK="$pfx"
    else
        CURRENT_IP="нет адреса"
        CURRENT_MASK="—"
    fi
    if systemctl is-active --quiet intellect-x; then
        ITV_STATUS="ЗАПУЩЕН (узел ${CURRENT_NODE})"
    else
        ITV_STATUS="остановлен"
    fi
    if systemctl is-active --quiet rtslib-fb-targetctl; then
        TARGET_STATUS="ЗАПУЩЕН (раздача iSCSI)"
    else
        TARGET_STATUS="остановлен"
    fi
    ACTIVE_ISCSI_CLIENT="нет"
    ACTIVE_ISCSI_IP=""
    if systemctl is-active --quiet rtslib-fb-targetctl; then
        local tmp_iscsi_dir="/tmp/itv_iscsi_chk_$$"
        rm -rf "$tmp_iscsi_dir" && mkdir -p "$tmp_iscsi_dir"
        for srv_ip in "${SERVERS_ORDER[@]}"; do
            [ "$srv_ip" = "$CURRENT_IP" ] && continue
            (
                if ping -c 1 -W 1 "$srv_ip" &>/dev/null; then
                    if ssh -o BatchMode=yes -o ConnectTimeout=1 "${SSH_USER}@${srv_ip}" "sudo iscsiadm -m session 2>/dev/null | grep -q '${TARGET_IQN}'" 2>/dev/null; then
                        echo "$srv_ip" > "${tmp_iscsi_dir}/${srv_ip}"
                    fi
                fi
            ) &
        done
        wait
        for srv_ip in "${SERVERS_ORDER[@]}"; do
            if [ -f "${tmp_iscsi_dir}/${srv_ip}" ]; then
                ACTIVE_ISCSI_CLIENT="${SERVERS[$srv_ip]} ($srv_ip)"
                ACTIVE_ISCSI_IP="$srv_ip"
                break
            fi
        done
        rm -rf "$tmp_iscsi_dir"
    fi
}

# ============================================================
# ГЛАВНОЕ МЕНЮ
# ============================================================
collect_current_state
LATEST_BKP_LABEL=$(get_latest_local_ts)
[ -z "$LATEST_BKP_LABEL" ] && LATEST_BKP_LABEL="нет"
CRON_STATUS_LABEL=$(get_cron_status)

MENU_TEXT="Текущая конфигурация ${SPARE_HOST} (базовый IP: ${SPARE_IP}):
Node / Домен   : ${CURRENT_NODE} / ${CURRENT_DOMAIN}
Hostname / IP  : ${CURRENT_HOST}${SECOND_NAME:+ (alias: $SECOND_NAME)} / ${CURRENT_IP} (${CURRENT_MASK})
Интерфейс      : ${INTERFACE}
Intellect-X    : ${ITV_STATUS}
iSCSI Target   : ${TARGET_STATUS}
iSCSI Клиент   : ${ACTIVE_ISCSI_CLIENT}
Свежий бэкап   : ${LATEST_BKP_LABEL}
Автобэкап      : ${CRON_STATUS_LABEL}
Выберите режим использования сервера:"

MODE=$(dialog --clear \
--backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
--title "Выбор режима работы (v.1.0.1)" \
--menu "$MENU_TEXT" \
41 92 18 \
"standby"             "1.  Резервный сервер (подмена неисправного сервера)" \
"self"                "2.  Штатный режим ${SPARE_HOST} (возврат из подмены / без таргета)" \
"rejoin_node"         "3.  Возврат восстановленного сервера в домен" \
"iscsi_attach_auto"   "4.  Подключить архив iSCSI к удаленному серверу (авто)" \
"iscsi_attach_manual" "5.  Подключить архив iSCSI к удаленному серверу (ручной)" \
"iscsi_detach"        "6.  Отключить архив iSCSI от удаленного сервера" \
"backup_all"          "7.  Собрать бэкапы со всех серверов и разослать" \
"restore_servers"     "8.  Восстановить бэкап на один или все серверы" \
"restart_servers"     "9.  Перезагрузить службы intellect-x (один / все серверы)" \
"clients_ctrl"        "10. Управление клиентами Интеллект-X (АРМ)" \
"clients_screen"      "11. Скриншоты клиентов (АРМ)" \
"cron_setup"          "12. Настроить расписание автоматического бэкапа" \
"reboot_hosts"        "13. Перезагрузка (reboot) серверов / АРМ" \
"archive_report"      "14. Отчёт по архивам (объём, глубина в днях, камеры)" \
"health_check"        "15. Диагностика здоровья серверов и домена Интеллект-X" \
"license_report"      "16. Отчёт по лицензиям, квотам и ключам Guardant" \
"camera_report"       "17. Статистика по конкретной камере (по всем архивам)" \
"about"               "18. О программе (About)" \
2>&1 >/dev/tty)

if [ -z "$MODE" ]; then
    clear
    info "Выход из программы."
    exit 0
fi

# Проверка lucky_ticket отключена




# ============================================================
# СЦЕНАРИЙ 3: ВОЗВРАТ ВОССТАНОВЛЕННОГО СЕРВЕРА В ДОМЕН (REJOIN)
# ============================================================
if [ "$MODE" = "rejoin_node" ]; then
    rejoin_items=()
    for ip in "${SERVERS_ORDER[@]}"; do
        rejoin_items+=("$ip" "${SERVERS[$ip]}")
    done

    TARGET_IP=$(dialog --clear \
    --backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
    --title "Возврат восстановленного сервера в домен" \
    --menu "Выберите сервер, который возвращается в строй после подмены\n(перед включением он будет исключён из домена через живой узел):" \
    17 78 6 \
    "${rejoin_items[@]}" \
    2>&1 >/dev/tty)

    if [ -z "$TARGET_IP" ]; then
        clear
        warn "Выбор сервера отменён."
        countdown_and_reload 0
    fi

    clear
    TOTAL_STEPS=4
    TARGET_RAW=$(echo "${SERVERS[$TARGET_IP]}" | awk '{print $1}')
    TARGET_UPPER=$(echo "$TARGET_RAW" | tr '[:lower:]' '[:upper:]')

    step_header "Поиск бэкапа и исключение ${TARGET_UPPER} из домена"
    LOCAL_JSON=$(find_best_json_for_node "$TARGET_UPPER" 2>/dev/null || true)
    if [ -z "$LOCAL_JSON" ] || [ ! -f "$LOCAL_JSON" ]; then
        err "Актуальный снимок ${TARGET_UPPER}.json не найден в $BACKUPS_DIR!"
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi
    ok "Найден эталонный бэкап: ${LOCAL_JSON}"

    COORD_IP=""
    for srv_ip in "${SERVERS_ORDER[@]}"; do
        [ "$srv_ip" = "$TARGET_IP" ] && continue
        if ping -c 2 -W 1 "$srv_ip" &>/dev/null; then
            if ssh -o BatchMode=yes -o ConnectTimeout=3 "${SSH_USER}@${srv_ip}" "systemctl is-active --quiet intellect-x" 2>/dev/null; then
                COORD_IP="$srv_ip"
                break
            fi
        fi
    done

    if [ -z "$COORD_IP" ]; then
        [[ "$LOCAL_JSON" == /tmp/*_from_zip.json ]] && rm -f "$LOCAL_JSON"
        err "Не найден ни один доступный коллега в основном домене для исключения ${TARGET_UPPER}!"
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi
    COORD_NAME=$(echo "${SERVERS[$COORD_IP]}" | awk '{print $1}' | tr '[:lower:]' '[:upper:]')
    ok "Активный коллега в домене: ${COORD_NAME} (${COORD_IP})"

    if ping -c 1 -W 1 "$TARGET_IP" &>/dev/null; then
        warn "Внимание: ${TARGET_UPPER} (${TARGET_IP}) уже отвечает по сети! Желательно исключать его ДО включения."
    fi

    info "Исключаю ${TARGET_UPPER} из домена через ${COORD_NAME} (${COORD_IP})..."
    if ssh -o BatchMode=yes -o ConnectTimeout=10 "${SSH_USER}@${COORD_IP}" \
        "cd /opt/ITV/IntellectX/bin && sudo -u ngp LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh hostagent domain remove ${TARGET_UPPER}" >/dev/null 2>&1; then
        ok "Узел ${TARGET_UPPER} исключён из домена."
    else
        warn "Команда domain remove ${TARGET_UPPER} вернула предупреждение (возможно, узел уже исключён)."
    fi

    step_header "Ожидание включения и появления ${TARGET_UPPER} (${TARGET_IP}) в сети"
    info "Включите сервер ${TARGET_UPPER} (${TARGET_IP}). Ожидаю появления ping и SSH..."
    while true; do
        if ping -c 1 -W 1 "$TARGET_IP" &>/dev/null; then
            if ssh -o BatchMode=yes -o ConnectTimeout=2 "${SSH_USER}@${TARGET_IP}" "true" &>/dev/null; then
                echo
                ok "Сервер ${TARGET_UPPER} (${TARGET_IP}) в сети и доступен по SSH!"
                break
            fi
        fi
        printf "."
        sleep 2
    done

    step_header "Ожидание запуска intellect-x и готовности CORBA на ${TARGET_UPPER}"
    ssh -o BatchMode=yes -o ConnectTimeout=5 "${SSH_USER}@${TARGET_IP}" "sudo systemctl enable intellect-x >/dev/null 2>&1; sudo systemctl start intellect-x >/dev/null 2>&1" || true

    attempt=1
    max_attempts=45
    while [ $attempt -le $max_attempts ]; do
        if ssh -o BatchMode=yes -o ConnectTimeout=4 "${SSH_USER}@${TARGET_IP}" \
            "systemctl is-active --quiet intellect-x && cd /opt/ITV/IntellectX/bin && sudo -u ngp LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh ping objects HostAgent/HostAgent SharedDatabaseManagement/Manager >/dev/null 2>&1"; then
            echo
            ok "CORBA, HostAgent и SharedDatabaseManagement на ${TARGET_UPPER} готовы (попытка ${attempt}/${max_attempts})!"
            break
        fi
        printf "\r\033[K  · Ожидание CORBA на ${TARGET_UPPER} (попытка ${attempt}/${max_attempts})..."
        sleep 2
        attempt=$((attempt + 1))
    done

    if [ $attempt -gt $max_attempts ]; then
        echo
        [[ "$LOCAL_JSON" == /tmp/*_from_zip.json ]] && rm -f "$LOCAL_JSON"
        err "Таймаут ожидания CORBA на ${TARGET_UPPER} (${TARGET_IP})!"
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi

    step_header "Загрузка конфигурации ${TARGET_UPPER}.json и контрольный повтор"
    REMOTE_JSON="/tmp/${TARGET_UPPER}_rejoin_apply.json"
    if ! scp -q -o ConnectTimeout=5 "$LOCAL_JSON" "${SSH_USER}@${TARGET_IP}:${REMOTE_JSON}"; then
        [[ "$LOCAL_JSON" == /tmp/*_from_zip.json ]] && rm -f "$LOCAL_JSON"
        err "Не удалось скопировать JSON на ${TARGET_IP}!"
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi
    [[ "$LOCAL_JSON" == /tmp/*_from_zip.json ]] && rm -f "$LOCAL_JSON"
    ssh -o BatchMode=yes -o ConnectTimeout=5 "${SSH_USER}@${TARGET_IP}" "chmod 644 '${REMOTE_JSON}'" 2>/dev/null

    rc=1
    r_attempt=1
    r_max=30
    while [ $r_attempt -le $r_max ]; do
        if ssh -o BatchMode=yes -o ConnectTimeout=15 "${SSH_USER}@${TARGET_IP}" \
            "cd /opt/ITV/IntellectX/bin && sudo -u ngp LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup restoreJson '${REMOTE_JSON}' ${TARGET_UPPER} local shared license tickets deleteLocal deleteShared" >/dev/null 2>&1; then
            rc=0
            echo
            ok "Первичная отправка restoreJson на ${TARGET_UPPER} выполнена (попытка ${r_attempt}/${r_max})."
            break
        fi
        printf "\r\033[K  · CORBA-сервис конфигурации для ${TARGET_UPPER} ещё инициализируется (попытка ${r_attempt}/${r_max})..."
        sleep 2
        r_attempt=$((r_attempt + 1))
    done

    if [ $rc -ne 0 ]; then
        echo
        ssh -o BatchMode=yes "${SSH_USER}@${TARGET_IP}" "rm -f '${REMOTE_JSON}'" 2>/dev/null
        err "Не удалось выполнить первичный restoreJson на ${TARGET_UPPER} после ${r_max} попыток!"
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi

    spinner_wait 8 "Пауза перед контрольной повторной отправкой JSON на ${TARGET_UPPER}"
    info "Контрольная повторная отправка restoreJson на ${TARGET_UPPER}..."
    if ssh -o BatchMode=yes -o ConnectTimeout=15 "${SSH_USER}@${TARGET_IP}" \
        "cd /opt/ITV/IntellectX/bin && sudo -u ngp LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup restoreJson '${REMOTE_JSON}' ${TARGET_UPPER} local shared license tickets deleteLocal deleteShared && rm -f '${REMOTE_JSON}'" >/dev/null 2>&1; then
        ok "Контрольный restoreJson успешно выполнен!"
    else
        ssh -o BatchMode=yes "${SSH_USER}@${TARGET_IP}" "rm -f '${REMOTE_JSON}'" 2>/dev/null
        warn "Контрольный restoreJson вернул предупреждение."
    fi
    echo
    echo -e "${C_GREEN}${C_BOLD}╔════════════════════════════════════════════════════════════${C_RESET}"
    echo -e "${C_GREEN}${C_BOLD}║  ГОТОВО! Узел ${TARGET_UPPER} (${TARGET_IP}) безопасно возвращён в домен.${C_RESET}"
    echo -e "${C_GREEN}${C_BOLD}╚════════════════════════════════════════════════════════════${C_RESET}"
    countdown_and_reload 0
    exit 0
fi
# ============================================================
# СЦЕНАРИЙ 17: О ПРОГРАММЕ (ABOUT)
# ============================================================
if [ "$MODE" = "about" ]; then
    ABOUT_MSG="ITV Intellect-X Tools — управление резервированием и архивами (v.1.0.1)\n\n"
    ABOUT_MSG+="Предоставил: Юрий Архипов\n"
    ABOUT_MSG+="Почта:       yury@arhipov.moscow\n"
    ABOUT_MSG+="Телефон:     +79645000157 (sms only)\n\n"
    ABOUT_MSG+="Лицензия:    Открытая лицензия MIT (Open Source)\n"
    ABOUT_MSG+="Разрешается свободное использование, копирование и\n"
    ABOUT_MSG+="модификация при сохранении указания об авторстве."

    dialog --clear \
    --backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
    --title "О программе (About)" \
    --msgbox "$ABOUT_MSG" \
    14 76

    clear
    if [[ "$SCRIPT_PATH" == *.sh ]]; then exec bash "$SCRIPT_PATH"; else exec "$SCRIPT_PATH"; fi
    exit 0
fi

# ============================================================
# СЦЕНАРИЙ 16: СТАТИСТИКА ПО КОНКРЕТНОЙ КАМЕРЕ ПО ВСЕМ АРХИВАМ
# ============================================================
if [ "$MODE" = "camera_report" ]; then
    CAM_NUM_INPUT=$(dialog --clear \
    --backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
    --title "Статистика по камере" \
    --inputbox "Введите номер (ID) камеры для поиска по всем архивам (например: 1, 2, 3):" \
    10 74 "" \
    2>&1 >/dev/tty)

    CAM_NUM_INPUT=$(echo "$CAM_NUM_INPUT" | xargs)
    if [ -z "$CAM_NUM_INPUT" ]; then
        clear
        warn "Поиск по камере отменён."
        countdown_and_reload 0
    fi

    if [[ ! "$CAM_NUM_INPUT" =~ ^[0-9]+$ ]]; then
        clear
        err "Некорректный номер камеры '$CAM_NUM_INPUT'. Укажите целое число (например, 3)."
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi

    clear
    TOTAL_STEPS=2
    CAM_LOG="/tmp/itv_cam_report_out.txt"
    inspect_single_camera_report "$CAM_NUM_INPUT" | tee "$CAM_LOG" | grep --line-buffered -v "^__CAM_TL__|"

    python3 - "$CAM_LOG" "$CAM_NUM_INPUT" << 'PYCAMCLI'
import sys, json
log_p, cnum = sys.argv[1:3]
tls = []
for line in open(log_p, encoding='utf-8', errors='ignore'):
    s = line.strip()
    if s.startswith('__CAM_TL__|'):
        try:
            tls.append(json.loads(s.split('|', 1)[1]))
        except Exception:
            pass
if tls:
    tot_mb = sum(x['mb'] for x in tls)
    tot_s = sum(x['secs'] for x in tls)
    d, h, m = tot_s // 86400, (tot_s % 86400) // 3600, (tot_s % 3600) // 60
    print("\n\033[1;32m╔══════════════════════════════════════════════════════════════════════\033[0m")
    print(f"\033[1;32m║  СВОДКА ПО КАМЕРЕ ID {cnum}: {tot_mb} МБ ({tot_mb/1024:.2f} ГБ) | Запись: {d} дн. {h} ч. {m} мин. (узлов: {len(tls)})\033[0m")
    print("\033[1;32m╚══════════════════════════════════════════════════════════════════════\033[0m")
else:
    print(f"\n\033[1;33m⚠ Записи по камере ID {cnum} не найдены ни на одном из серверов.\033[0m")
PYCAMCLI

    step_header "Публикация статистики по камере ID ${CAM_NUM_INPUT} на веб-странице (5 минут)"
    TOKEN=$(python3 -c "import secrets, string; alphabet = string.ascii_letters + string.digits; print(''.join(secrets.choice(alphabet) for _ in range(12)))")
    WEB_ROOT="/tmp/itv_cam_srv_${TOKEN}"
    WEB_SUBDIR="${WEB_ROOT}/${TOKEN}"
    mkdir -p "$WEB_SUBDIR"

    python3 - "$CAM_LOG" "${WEB_SUBDIR}" "${SPARE_HOST}" "${CURRENT_IP}" "$CAM_NUM_INPUT" << 'PYCAMHTML'
import sys, os, re, html, json
from datetime import datetime, timezone

log_path, web_subdir, host_name, host_ip, cam_num = sys.argv[1:6]
out_html = os.path.join(web_subdir, "index.html")
csv_name = f"camera_{cam_num}_fragments.csv"
txt_name = f"camera_{cam_num}_full.txt"
out_csv = os.path.join(web_subdir, csv_name)
out_txt = os.path.join(web_subdir, txt_name)

raw = open(log_path, encoding='utf-8', errors='ignore').read()
clean = re.sub(r'\x1b\[[0-9;]*m', '', raw)

sections = re.split(r'▶ Сервер(?:\s+\[\d+/\d+\])?:\s*', clean)
cards = []
all_tls = []
txt_lines = [f"ПОЛНЫЙ ОТЧЁТ ПО КАМЕРЕ ID {cam_num}", f"Сформировано: {datetime.now().strftime('%d.%m.%Y %H:%M:%S')} | Узел: {host_name} ({host_ip}) | Предоставил: Юрий Архипов (v.1.0.1)", "=" * 72, ""]

for sec in sections[1:]:
    lines = [l.rstrip() for l in sec.splitlines() if l.strip()]
    srv_header = lines[0]
    title = html.escape(srv_header)
    txt_lines.append(f"▶ Сервер: {srv_header}")
    body_html = []
    sec_tl = None
    for l in lines[1:]:
        s = l.strip()
        if s.startswith('__CAM_TL__|'):
            try:
                sec_tl = json.loads(s.split('|', 1)[1])
                all_tls.append(sec_tl)
            except Exception:
                pass
            continue
        esc = html.escape(s)
        if s.startswith('Камера:'):
            body_html.append(f'<div class="arch-name">{esc}</div>')
            txt_lines.append(f"  {s}")
        elif s.startswith('Том:'):
            body_html.append(f'<div class="vol-row">{esc}</div>')
            txt_lines.append(f"    {s}")
        elif s.startswith('ИТОГО ПО СЕРВЕРУ:'):
            body_html.append(f'<div class="total-box">{esc}</div>')
            txt_lines.append(f"  {s}")
        elif s.startswith('Период'):
            body_html.append(f'<div class="period">{esc}</div>')
            txt_lines.append(f"  {s}")
        elif s.startswith('Фрагменты записи'):
            body_html.append(f'<div class="cam-hdr">{esc}</div>')
        elif s.startswith('•'):
            body_html.append(f'<div class="cam-row">{esc}</div>')
        else:
            body_html.append(f'<div class="warn-row">{esc}</div>')
            txt_lines.append(f"  {s}")

    # В полный TXT записываем ВСЕ фрагменты из sec_tl без обрезки 25 строк
    if sec_tl and sec_tl.get('ivs'):
        ivs_all = sec_tl['ivs']
        txt_lines.append(f"  Все фрагменты записи ({len(ivs_all)} шт.):")
        for s_ts, e_ts in ivs_all:
            dt1 = datetime.fromtimestamp(s_ts, tz=timezone.utc).strftime('%d.%m.%Y %H:%M:%S')
            dt2 = datetime.fromtimestamp(e_ts, tz=timezone.utc).strftime('%d.%m.%Y %H:%M:%S')
            dur = int(e_ts - s_ts)
            txt_lines.append(f"    • {dt1} .. {dt2} UTC ({dur // 60} мин. {dur % 60} сек.)")
    txt_lines.append("")

    body_str = "".join(body_html)
    cards.append(f'<div class="card"><div class="card-hdr">{title}</div><div class="card-body">{body_str}</div></div>')

# Пишем полный TXT
open(out_txt, 'w', encoding='utf-8-sig').write("\n".join(txt_lines))

# Пишем CSV (UTF-8 с BOM для корректного открытия в Excel)
with open(out_csv, 'w', encoding='utf-8-sig') as cf:
    cf.write("Сервер;Начало (UTC);Окончание (UTC);Длительность (сек);Длительность\n")
    for x in all_tls:
        srv_n = x.get('srv', '')
        for s_ts, e_ts in x.get('ivs', []):
            dt1 = datetime.fromtimestamp(s_ts, tz=timezone.utc).strftime('%Y-%m-%d %H:%M:%S')
            dt2 = datetime.fromtimestamp(e_ts, tz=timezone.utc).strftime('%Y-%m-%d %H:%M:%S')
            dur = int(e_ts - s_ts)
            h_dur = f"{dur // 3600} ч. {(dur % 3600) // 60} мин. {dur % 60} сек." if dur >= 3600 else f"{dur // 60} мин. {dur % 60} сек."
            cf.write(f"{srv_n};{dt1};{dt2};{dur};{h_dur}\n")

summary_html = ""
if all_tls:
    tot_mb = sum(x['mb'] for x in all_tls)
    tot_s = sum(x['secs'] for x in all_tls)
    d, h, m = tot_s // 86400, (tot_s % 86400) // 3600, (tot_s % 3600) // 60
    all_pts = [pt for x in all_tls for iv in x.get('ivs', []) for pt in iv]
    tl_block = ""
    if all_pts:
        min_ts, max_ts = min(all_pts), max(all_pts)
        span = max_ts - min_ts
        if span > 0:
            rows = []
            for x in all_tls:
                slbl = html.escape(x['srv'])
                segs = []
                for s, e in x.get('ivs', []):
                    lp = max(0.0, min(100.0, (s - min_ts) / span * 100.0))
                    wp = max(0.35, min(100.0 - lp, (e - s) / span * 100.0))
                    t1 = datetime.fromtimestamp(s, tz=timezone.utc).strftime('%d.%m %H:%M:%S')
                    t2 = datetime.fromtimestamp(e, tz=timezone.utc).strftime('%d.%m %H:%M:%S')
                    tip = html.escape(f"{t1} .. {t2} UTC")
                    segs.append(f'<div class="tl-seg" style="left:{lp:.3f}%;width:{wp:.3f}%;" title="{tip}"></div>')
                segs_s = "".join(segs)
                rows.append(f'<div class="tl-row"><div class="tl-lbl">{slbl}</div><div class="tl-track">{segs_s}</div></div>')
            ticks = []
            for i in range(5):
                frac = i / 4.0
                lbl = datetime.fromtimestamp(min_ts + span * frac, tz=timezone.utc).strftime('%d.%m %H:%M')
                ac = "tl-tick-l" if i == 0 else ("tl-tick-r" if i == 4 else "tl-tick-c")
                ticks.append(f'<div class="tl-tick {ac}" style="left:{frac*100:.1f}%;">{lbl}</div>')
            rows_s = "".join(rows)
            ticks_s = "".join(ticks)
            tl_block = (
                '<div class="tl-box">'
                '<div class="tl-title">Распределение записей камеры по серверам во времени (UTC):</div>'
                f'{rows_s}'
                '<div class="tl-axis-row"><div class="tl-lbl"></div><div class="tl-axis">'
                f'{ticks_s}'
                '</div></div></div>'
            )
    c_esc_s = html.escape(cam_num)
    summary_html = (
        f'<div class="card" style="border-color:#22c55e;">'
        f'<div class="card-hdr" style="color:#4ade80;">СВОДНАЯ СТАТИСТИКА ПО ВСЕМ АРХИВАМ (Камера ID {c_esc_s})</div>'
        f'<div class="card-body">'
        f'<div class="total-box">Общий объём: {tot_mb} МБ ({tot_mb/1024:.2f} ГБ) | Суммарная чистая запись: {d} дн. {h} ч. {m} мин. ({tot_s/86400:.2f} дн.) | Найдено на серверах: {len(all_tls)}</div>'
        f'{tl_block}</div></div>'
    )

now_str = datetime.now().strftime('%d.%m.%Y %H:%M:%S')
cards_str = summary_html + "".join(cards)
h_name = html.escape(host_name)
h_ip = html.escape(host_ip)
c_esc = html.escape(cam_num)

page = f"""<!DOCTYPE html>
<html lang="ru">
<head>
<meta charset="UTF-8">
<meta http-equiv="Cache-Control" content="no-store, no-cache, must-revalidate">
<title>Статистика по камере ID {c_esc} ({now_str})</title>
<style>
  body {{ font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; background: #12151c; color: #e6e9ef; margin: 0; padding: 20px; }}
  .top {{ display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 12px; border-bottom: 1px solid #2a303c; padding-bottom: 12px; margin-bottom: 20px; }}
  .actions {{ display: flex; align-items: center; gap: 10px; flex-wrap: wrap; }}
  .btn {{ background: #2563eb; color: #fff; text-decoration: none; padding: 6px 12px; border-radius: 6px; font-weight: bold; font-size: 13px; border: 1px solid #3b82f6; }}
  .btn:hover {{ background: #1d4ed8; }}
  .btn-sec {{ background: #334155; border-color: #475569; }}
  .btn-sec:hover {{ background: #1e293b; }}
  .badge {{ background: #b91c1c; color: #fff; padding: 6px 12px; border-radius: 6px; font-weight: bold; font-size: 13px; }}
  .grid {{ display: grid; grid-template-columns: 1fr; gap: 22px; }}
  .card {{ background: #1c212b; border: 1px solid #2e3543; border-radius: 8px; overflow: hidden; box-shadow: 0 4px 12px rgba(0,0,0,0.4); }}
  .card-hdr {{ padding: 12px 16px; background: #252b38; font-weight: bold; font-size: 15px; border-bottom: 1px solid #2e3543; color: #38bdf8; }}
  .card-body {{ padding: 14px 16px; font-size: 14px; line-height: 1.5; }}
  .arch-name {{ font-weight: bold; color: #a5b4fc; margin-bottom: 8px; }}
  .vol-row {{ margin-bottom: 8px; background: #161a22; padding: 8px 10px; border-radius: 6px; border: 1px solid #262c3a; }}
  .total-box {{ margin-top: 8px; padding: 8px 12px; background: #1e293b; border-left: 3px solid #22c55e; font-weight: bold; border-radius: 4px; }}
  .period {{ color: #9ca3af; font-size: 13px; margin: 4px 0 10px 0; }}
  .cam-hdr {{ font-weight: bold; margin-top: 8px; color: #cbd5e1; }}
  .cam-row {{ padding: 3px 0 3px 8px; border-bottom: 1px dashed #2a303c; font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 13px; }}
  .warn-row {{ color: #9ca3af; }}
  .tl-box {{ margin-top: 14px; padding: 12px 14px; background: #141821; border: 1px solid #2b3242; border-radius: 6px; }}
  .tl-title {{ font-weight: bold; color: #38bdf8; margin-bottom: 10px; font-size: 13px; }}
  .tl-row {{ display: flex; align-items: center; margin-bottom: 6px; gap: 10px; }}
  .tl-lbl {{ width: 220px; flex-shrink: 0; font-size: 12px; font-family: ui-monospace, SFMono-Regular, Menlo, monospace; color: #cbd5e1; }}
  .tl-track {{ flex-grow: 1; height: 14px; background: #222733; border-radius: 3px; position: relative; border: 1px solid #2e3647; overflow: hidden; }}
  .tl-seg {{ position: absolute; top: 0; bottom: 0; background: #22c55e; opacity: 0.9; }}
  .tl-seg:hover {{ background: #4ade80; opacity: 1; z-index: 2; }}
  .tl-axis-row {{ display: flex; align-items: center; margin-top: 4px; gap: 10px; }}
  .tl-axis {{ flex-grow: 1; position: relative; height: 18px; border-top: 1px solid #374151; font-size: 11px; color: #9ca3af; }}
  .tl-tick {{ position: absolute; top: 3px; white-space: nowrap; }}
  .tl-tick-l {{ transform: translateX(0); }}
  .tl-tick-c {{ transform: translateX(-50%); }}
  .tl-tick-r {{ transform: translateX(-100%); }}
  * {{ -webkit-print-color-adjust: exact !important; print-color-adjust: exact !important; color-adjust: exact !important; }}
  @media print {{
    @page {{ margin: 10mm; }}
    body {{ padding: 0 !important; }}
    .actions, .badge {{ display: none !important; }}
    .grid {{ display: block !important; }}
    .card {{ display: block !important; margin-bottom: 16px !important; break-inside: avoid; page-break-inside: avoid; }}
    .card-hdr, .cam-hdr, .arch-name, .tl-title {{ break-after: avoid; page-break-after: avoid; }}
    .tl-box, .vol-row, .total-box, .cam-row, .row, .tl-row {{ break-inside: avoid; page-break-inside: avoid; }}
    .tl-seg {{ background-color: #16a34a !important; border-right: 1px solid #15803d; }}
    .bar-ok {{ background-color: #16a34a !important; }}
    .bar-warn {{ background-color: #ca8a04 !important; }}
    .bar-crit {{ background-color: #dc2626 !important; }}
  }}
</style>
</head>
<body>
  <div class="top">
    <div>
      <h2 style="margin:0;">Статистика по камере ID {c_esc} по всем архивам кластера</h2>
      <small style="color:#9ca3af;">Сформировано: {now_str} | Узел: {h_name} ({h_ip}) | Предоставил: Юрий Архипов (v.1.0.1)</small>
    </div>
    <div class="actions">
      <a href="{csv_name}" class="btn">⬇ Скачать CSV (Excel)</a>
      <a href="{txt_name}" class="btn btn-sec">⬇ Скачать полный TXT</a>
      <div class="badge">Удалится через 5 мин</div>
    </div>
  </div>
  <div class="grid">{cards_str}</div>
</body>
</html>"""
open(out_html, 'w', encoding='utf-8').write(page)
PYCAMHTML
    rm -f "$CAM_LOG"
    WEB_PORT=8088
    (sudo pkill -9 -f "[h]ttp.server ${WEB_PORT}" >/dev/null 2>&1 || true)
    sudo fuser -k ${WEB_PORT}/tcp 2>/dev/null || true
    sleep 0.3
    nohup bash -c "
cd '$WEB_ROOT' && python3 -m http.server $WEB_PORT --bind 0.0.0.0 >/dev/null 2>&1 &
SRV_PID=\$!
sleep 300
kill -9 \$SRV_PID 2>/dev/null || true
rm -rf '$WEB_ROOT'
" >/dev/null 2>&1 &
    sleep 1
    PUB_URL="http://${CURRENT_IP}:${WEB_PORT}/${TOKEN}/"
    echo
    echo -e "${C_GREEN}${C_BOLD}╔══════════════════════════════════════════════════════════════════════${C_RESET}"
    echo -e "${C_GREEN}${C_BOLD}║  ВЕБ-СТРАНИЦА ПО КАМЕРЕ ID ${CAM_NUM_INPUT} ЗАПУЩЕНА НА 5 МИНУТ"
    echo -e "${C_GREEN}${C_BOLD}║"
    echo -e "${C_GREEN}${C_BOLD}║  Ссылка: ${C_CYAN}${PUB_URL}${C_GREEN}"
    echo -e "${C_GREEN}${C_BOLD}║"
    echo -e "${C_GREEN}${C_BOLD}║  Через 5 минут сервер остановится, а HTML-отчёт удалится."
    echo -e "${C_GREEN}${C_BOLD}╚══════════════════════════════════════════════════════════════════════${C_RESET}"
    countdown_and_reload 0
fi
# ============================================================
# СЦЕНАРИЙ 15: ОТЧЁТ ПО ЛИЦЕНЗИЯМ, КВОТАМ И КЛЮЧАМ GUARDANT
# ============================================================
if [ "$MODE" = "license_report" ]; then
    clear
    TOTAL_STEPS=2
    LIC_LOG="/tmp/itv_lic_report_out.txt"
    inspect_licenses_report | tee "$LIC_LOG"

    step_header "Публикация отчёта по лицензиям на веб-странице (5 минут)"
    TOKEN=$(python3 -c "import secrets, string; alphabet = string.ascii_letters + string.digits; print(''.join(secrets.choice(alphabet) for _ in range(12)))")
    WEB_ROOT="/tmp/itv_lic_srv_${TOKEN}"
    WEB_SUBDIR="${WEB_ROOT}/${TOKEN}"
    mkdir -p "$WEB_SUBDIR"

    python3 - "$LIC_LOG" "${WEB_SUBDIR}/index.html" "${SPARE_HOST}" "${CURRENT_IP}" << 'PYLICHTML'
import sys, re, html
from datetime import datetime

log_path, out_html, host_name, host_ip = sys.argv[1:5]
raw = open(log_path, encoding='utf-8', errors='ignore').read()
clean = re.sub(r'\x1b\[[0-9;]*m', '', raw)

sections = clean.split('▶ ')
cards = []
for sec in sections[1:]:
    lines = [l.rstrip() for l in sec.splitlines() if l.strip()]
    title = html.escape(next(iter(lines)))
    rows = []
    for l in lines[1:]:
        s = l.strip()
        esc = html.escape(s)
        if 'ОБНАРУЖЕН' in s or s.startswith('✔'):
            rows.append(f"<div class='row ok'>{esc}</div>")
        elif s.startswith('●'):
            rows.append(f"<div class='row host-hdr'>{esc}</div>")
        elif 'GUARDANT' in s:
            rows.append(f"<div class='row guardant'>{esc}</div>")
        elif 'ОБОРУДОВАНИЕ' in s:
            rows.append(f"<div class='row hwid'>{esc}</div>")
        else:
            rows.append(f"<div class='row info'>{esc}</div>")
    cards.append(f"<div class='card'><div class='card-hdr'>{title}</div><div class='card-body'>{''.join(rows)}</div></div>")

now_str = datetime.now().strftime('%d.%m.%Y %H:%M:%S')
page = f'''<!DOCTYPE html>
<html lang="ru">
<head>
<meta charset="UTF-8">
<meta http-equiv="Cache-Control" content="no-store, no-cache, must-revalidate">
<title>Лицензии и квоты Интеллект-X ({now_str})</title>
<style>
  body {{ font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; background: #12151c; color: #e6e9ef; margin: 0; padding: 20px; }}
  .top {{ display: flex; justify-content: space-between; align-items: center; border-bottom: 1px solid #2a303c; padding-bottom: 12px; margin-bottom: 20px; }}
  .badge {{ background: #b91c1c; color: #fff; padding: 5px 12px; border-radius: 6px; font-weight: bold; font-size: 14px; }}
  .grid {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(540px, 1fr)); gap: 20px; }}
  .card {{ background: #1c212b; border: 1px solid #2e3543; border-radius: 8px; overflow: hidden; box-shadow: 0 4px 12px rgba(0,0,0,0.4); }}
  .card-hdr {{ padding: 12px 16px; background: #252b38; font-weight: bold; font-size: 15px; border-bottom: 1px solid #2e3543; color: #38bdf8; }}
  .card-body {{ padding: 12px 16px; font-size: 14px; line-height: 1.6; }}
  .row {{ padding: 4px 8px; border-radius: 4px; margin-bottom: 4px; }}
  .ok {{ color: #4ade80; background: rgba(34,197,94,0.10); font-weight: bold; }}
  .host-hdr {{ color: #f8fafc; background: #262f40; font-weight: bold; margin-top: 8px; }}
  .guardant {{ color: #fbbf24; background: rgba(245,158,11,0.12); font-weight: bold; }}
  .hwid {{ color: #a5b4fc; background: rgba(99,102,241,0.12); }}
  .info {{ color: #cbd5e1; }}
  * {{ -webkit-print-color-adjust: exact !important; print-color-adjust: exact !important; color-adjust: exact !important; }}
  @media print {{
    @page {{ margin: 10mm; }}
    body {{ padding: 0 !important; }}
    .actions, .badge {{ display: none !important; }}
    .grid {{ display: block !important; }}
    .card {{ display: block !important; margin-bottom: 16px !important; break-inside: avoid; page-break-inside: avoid; }}
    .card-hdr, .cam-hdr, .arch-name, .tl-title {{ break-after: avoid; page-break-after: avoid; }}
    .tl-box, .vol-row, .total-box, .cam-row, .row, .tl-row {{ break-inside: avoid; page-break-inside: avoid; }}
    .tl-seg {{ background-color: #16a34a !important; border-right: 1px solid #15803d; }}
    .bar-ok {{ background-color: #16a34a !important; }}
    .bar-warn {{ background-color: #ca8a04 !important; }}
    .bar-crit {{ background-color: #dc2626 !important; }}
  }}
</style>
</head>
<body>
  <div class="top">
    <div><h2 style="margin:0;">Отчёт по лицензиям, квотам и ключам Guardant ITV Интеллект-X</h2><small style="color:#9ca3af;">Сформировано: {now_str} | Узел: {html.escape(host_name)} ({html.escape(host_ip)}) | Предоставил: Юрий Архипов (v.1.0.1)</small></div>
    <div class="badge">Страница самоуничтожится через 5 минут</div>
  </div>
  <div class="grid">{''.join(cards)}</div>
</body>
</html>'''
open(out_html, 'w', encoding='utf-8').write(page)
PYLICHTML
    rm -f "$LIC_LOG"

    WEB_PORT=8088
    (sudo pkill -9 -f "[h]ttp.server ${WEB_PORT}" >/dev/null 2>&1 || true)
    sudo fuser -k ${WEB_PORT}/tcp 2>/dev/null || true
    sleep 0.3
    nohup bash -c "
cd '$WEB_ROOT' && python3 -m http.server $WEB_PORT --bind 0.0.0.0 >/dev/null 2>&1 &
SRV_PID=\$!
sleep 300
kill -9 \$SRV_PID 2>/dev/null || true
rm -rf '$WEB_ROOT'
" >/dev/null 2>&1 &
    sleep 1
    PUB_URL="http://${CURRENT_IP}:${WEB_PORT}/${TOKEN}/"
    echo
    echo -e "${C_GREEN}${C_BOLD}╔══════════════════════════════════════════════════════════════════════${C_RESET}"
    echo -e "${C_GREEN}${C_BOLD}║  ВЕБ-СТРАНИЦА ОТЧЁТА ПО ЛИЦЕНЗИЯМ ЗАПУЩЕНА НА 5 МИНУТ"
    echo -e "${C_GREEN}${C_BOLD}║"
    echo -e "${C_GREEN}${C_BOLD}║  Ссылка: ${C_CYAN}${PUB_URL}${C_GREEN}"
    echo -e "${C_GREEN}${C_BOLD}║"
    echo -e "${C_GREEN}${C_BOLD}║  Через 5 минут сервер остановится, а HTML-отчёт удалится."
    echo -e "${C_GREEN}${C_BOLD}╚══════════════════════════════════════════════════════════════════════${C_RESET}"
    countdown_and_reload 0
fi

# ============================================================
# СЦЕНАРИЙ 14: ДИАГНОСТИКА СЕРВЕРОВ И ДОМЕНА ИНТЕЛЛЕКТ-X
# ============================================================
if [ "$MODE" = "health_check" ]; then
    clear
    TOTAL_STEPS=2
    DIAG_LOG="/tmp/itv_health_report_out.txt"
    check_servers_health | tee "$DIAG_LOG"

    step_header "Публикация отчёта диагностики на веб-странице (5 минут)"
    TOKEN=$(python3 -c "import secrets, string; alphabet = string.ascii_letters + string.digits; print(''.join(secrets.choice(alphabet) for _ in range(12)))")
    WEB_ROOT="/tmp/itv_diag_srv_${TOKEN}"
    WEB_SUBDIR="${WEB_ROOT}/${TOKEN}"
    mkdir -p "$WEB_SUBDIR"

    python3 - "$DIAG_LOG" "${WEB_SUBDIR}/index.html" "${SPARE_HOST}" "${CURRENT_IP}" << 'PYDIAG'
import sys, re, html
from datetime import datetime

log_path, out_html, host_name, host_ip = sys.argv[1:5]
raw = open(log_path, encoding='utf-8', errors='ignore').read()
clean = re.sub(r'\x1b\[[0-9;]*m', '', raw)

sections = clean.split('▶ ')
cards = []
for sec in sections[1:]:
    lines = [l.rstrip() for l in sec.splitlines() if l.strip()]
    title = html.escape(next(iter(lines)))
    rows = []
    for l in lines[1:]:
        s = l.strip()
        esc = html.escape(s)
        if s.startswith('✔'):
            rows.append(f"<div class='row ok'>{esc}</div>")
        elif s.startswith('✘'):
            rows.append(f"<div class='row err'>{esc}</div>")
        elif s.startswith('⚠'):
            rows.append(f"<div class='row warn'>{esc}</div>")
        else:
            rows.append(f"<div class='row info'>{esc}</div>")
    cards.append(f"<div class='card'><div class='card-hdr'>{title}</div><div class='card-body'>{''.join(rows)}</div></div>")

now_str = datetime.now().strftime('%d.%m.%Y %H:%M:%S')
page = f'''<!DOCTYPE html>
<html lang="ru">
<head>
<meta charset="UTF-8">
<meta http-equiv="Cache-Control" content="no-store, no-cache, must-revalidate">
<title>Диагностика кластера Интеллект-X ({now_str})</title>
<style>
  body {{ font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; background: #12151c; color: #e6e9ef; margin: 0; padding: 20px; }}
  .top {{ display: flex; justify-content: space-between; align-items: center; border-bottom: 1px solid #2a303c; padding-bottom: 12px; margin-bottom: 20px; }}
  .badge {{ background: #b91c1c; color: #fff; padding: 5px 12px; border-radius: 6px; font-weight: bold; font-size: 14px; }}
  .grid {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(520px, 1fr)); gap: 20px; }}
  .card {{ background: #1c212b; border: 1px solid #2e3543; border-radius: 8px; overflow: hidden; box-shadow: 0 4px 12px rgba(0,0,0,0.4); }}
  .card-hdr {{ padding: 12px 16px; background: #252b38; font-weight: bold; font-size: 15px; border-bottom: 1px solid #2e3543; color: #38bdf8; }}
  .card-body {{ padding: 12px 16px; font-size: 14px; line-height: 1.6; }}
  .row {{ padding: 4px 8px; border-radius: 4px; margin-bottom: 4px; }}
  .ok {{ color: #4ade80; background: rgba(34,197,94,0.08); }}
  .err {{ color: #f87171; background: rgba(239,68,68,0.12); font-weight: bold; }}
  .warn {{ color: #facc15; background: rgba(234,179,8,0.08); }}
  .info {{ color: #cbd5e1; }}
  * {{ -webkit-print-color-adjust: exact !important; print-color-adjust: exact !important; color-adjust: exact !important; }}
  @media print {{
    @page {{ margin: 10mm; }}
    body {{ padding: 0 !important; }}
    .actions, .badge {{ display: none !important; }}
    .grid {{ display: block !important; }}
    .card {{ display: block !important; margin-bottom: 16px !important; break-inside: avoid; page-break-inside: avoid; }}
    .card-hdr, .cam-hdr, .arch-name, .tl-title {{ break-after: avoid; page-break-after: avoid; }}
    .tl-box, .vol-row, .total-box, .cam-row, .row, .tl-row {{ break-inside: avoid; page-break-inside: avoid; }}
    .tl-seg {{ background-color: #16a34a !important; border-right: 1px solid #15803d; }}
    .bar-ok {{ background-color: #16a34a !important; }}
    .bar-warn {{ background-color: #ca8a04 !important; }}
    .bar-crit {{ background-color: #dc2626 !important; }}
  }}
</style>
</head>
<body>
  <div class="top">
    <div><h2 style="margin:0;">Диагностика серверов и домена ITV Интеллект-X</h2><small style="color:#9ca3af;">Сформировано: {now_str} | Узел: {html.escape(host_name)} ({html.escape(host_ip)}) | Предоставил: Юрий Архипов (v.1.0.1)</small></div>
    <div class="badge">Страница самоуничтожится через 5 минут</div>
  </div>
  <div class="grid">{''.join(cards)}</div>
</body>
</html>'''
open(out_html, 'w', encoding='utf-8').write(page)
PYDIAG
    rm -f "$DIAG_LOG"

    WEB_PORT=8088
    (sudo pkill -9 -f "[h]ttp.server ${WEB_PORT}" >/dev/null 2>&1 || true)
    sudo fuser -k ${WEB_PORT}/tcp 2>/dev/null || true
    sleep 0.3
    nohup bash -c "
cd '$WEB_ROOT' && python3 -m http.server $WEB_PORT --bind 0.0.0.0 >/dev/null 2>&1 &
SRV_PID=\$!
sleep 300
kill -9 \$SRV_PID 2>/dev/null || true
rm -rf '$WEB_ROOT'
" >/dev/null 2>&1 &
    sleep 1
    PUB_URL="http://${CURRENT_IP}:${WEB_PORT}/${TOKEN}/"
    echo
    echo -e "${C_GREEN}${C_BOLD}╔══════════════════════════════════════════════════════════════════════${C_RESET}"
    echo -e "${C_GREEN}${C_BOLD}║  ВЕБ-СТРАНИЦА ДИАГНОСТИКИ ЗАПУЩЕНА НА 5 МИНУТ"
    echo -e "${C_GREEN}${C_BOLD}║"
    echo -e "${C_GREEN}${C_BOLD}║  Ссылка: ${C_CYAN}${PUB_URL}${C_GREEN}"
    echo -e "${C_GREEN}${C_BOLD}║"
    echo -e "${C_GREEN}${C_BOLD}║  Через 5 минут сервер остановится, а HTML-отчёт удалится."
    echo -e "${C_GREEN}${C_BOLD}╚══════════════════════════════════════════════════════════════════════${C_RESET}"
    countdown_and_reload 0
fi

# ============================================================
# СЦЕНАРИЙ 13: ОТЧЁТ ПО АРХИВАМ СЕРВЕРОВ
# ============================================================
if [ "$MODE" = "archive_report" ]; then
    local_is_masquerading=0
    for ip in "${SERVERS_ORDER[@]}"; do
        [ "$ip" = "$CURRENT_IP" ] && local_is_masquerading=1
    done

    srv_checklist=("ALL" ">>> ВЫБРАТЬ ВСЕ СЕРВЕРЫ ИЗ СПИСКА <<<" "off")
    for ip in "${SERVERS_ORDER[@]}"; do
        srv_checklist+=("$ip" "${SERVERS[$ip]}" "off")
    done
    if [ "$local_is_masquerading" -eq 0 ]; then
        srv_checklist+=("LOCAL_SPARE" "${SPARE_HOST} (локальный узел ${CURRENT_NODE})" "off")
    fi

    SELECTED_SRVS_RAW=$(dialog --clear \
    --backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
    --title "Выбор серверов для проверки архивов" \
    --checklist "Отметьте галочками серверы (пробел — отметить, Enter — выполнить):" \
    19 78 8 \
    "${srv_checklist[@]}" \
    2>&1 >/dev/tty)

    if [ -z "$SELECTED_SRVS_RAW" ]; then
        clear
        warn "Выбор серверов отменён."
        countdown_and_reload 0
    fi

    SELECTED_SRVS_CLEAN=$(echo "$SELECTED_SRVS_RAW" | tr -d '"')
    FINAL_SRVS=()
    if [[ " $SELECTED_SRVS_CLEAN " =~ " ALL " ]]; then
        FINAL_SRVS=("${SERVERS_ORDER[@]}")
        if [ "$local_is_masquerading" -eq 0 ]; then
            FINAL_SRVS+=("LOCAL_SPARE")
        fi
    else
        for item in $SELECTED_SRVS_CLEAN; do
            FINAL_SRVS+=("$item")
        done
    fi

    clear
    TOTAL_STEPS=2
    ARCH_LOG="/tmp/itv_arch_report_out.txt"
    inspect_servers_archives "${FINAL_SRVS[@]}" | tee "$ARCH_LOG" | grep --line-buffered -v "^__TIMELINE__|"

    step_header "Публикация отчёта на временной веб-странице (5 минут)"
    TOKEN=$(python3 -c "import secrets, string; alphabet = string.ascii_letters + string.digits; print(''.join(secrets.choice(alphabet) for _ in range(12)))")
    WEB_ROOT="/tmp/itv_arch_srv_${TOKEN}"
    WEB_SUBDIR="${WEB_ROOT}/${TOKEN}"
    mkdir -p "$WEB_SUBDIR"

    python3 - "$ARCH_LOG" "${WEB_SUBDIR}" "${SPARE_HOST}" "${CURRENT_IP}" << 'PYHTML'
import sys, os, re, html, json
from datetime import datetime, timezone

log_path, web_subdir, host_name, host_ip = sys.argv[1:5]
out_html = os.path.join(web_subdir, "index.html")
csv_name = "archives_report.csv"
txt_name = "archives_report.txt"
out_csv = os.path.join(web_subdir, csv_name)
out_txt = os.path.join(web_subdir, txt_name)

raw = open(log_path, encoding='utf-8', errors='ignore').read()
clean = re.sub(r'\x1b\[[0-9;]*m', '', raw)

def render_timeline(tl):
    min_ts = tl.get("min_ts", 0)
    max_ts = tl.get("max_ts", 0)
    cams = tl.get("cams", [])
    span = max_ts - min_ts
    if not cams or span <= 0:
        return ""
    rows_html = []
    for c in cams:
        cname = html.escape(c["name"])
        segs = []
        for s, e in c.get("ivs", []):
            left_pct = max(0.0, min(100.0, (s - min_ts) / span * 100.0))
            width_pct = max(0.35, min(100.0 - left_pct, (e - s) / span * 100.0))
            t1_str = datetime.fromtimestamp(s, tz=timezone.utc).strftime('%d.%m %H:%M:%S')
            t2_str = datetime.fromtimestamp(e, tz=timezone.utc).strftime('%d.%m %H:%M:%S')
            tip = html.escape(f"{t1_str} .. {t2_str} UTC")
            segs.append(f'<div class="tl-seg" style="left:{left_pct:.3f}%;width:{width_pct:.3f}%;" title="{tip}"></div>')
        segs_str = "".join(segs)
        rows_html.append(
            f'<div class="tl-row">'
            f'<div class="tl-lbl" title="{cname}">{cname}</div>'
            f'<div class="tl-track">{segs_str}</div>'
            f'</div>'
        )
    ticks_html = []
    for i in range(5):
        frac = i / 4.0
        ts_val = min_ts + span * frac
        lbl = datetime.fromtimestamp(ts_val, tz=timezone.utc).strftime('%d.%m %H:%M')
        align_cls = "tl-tick-l" if i == 0 else ("tl-tick-r" if i == 4 else "tl-tick-c")
        ticks_html.append(f'<div class="tl-tick {align_cls}" style="left:{frac*100:.1f}%;">{lbl}</div>')
    rows_str = "".join(rows_html)
    ticks_str = "".join(ticks_html)
    return (
        '<div class="tl-box">'
        '<div class="tl-title">Временная шкала записей по камерам (UTC, наведите на полосу для времени):</div>'
        f'{rows_str}'
        '<div class="tl-axis-row"><div class="tl-lbl"></div><div class="tl-axis">'
        f'{ticks_str}'
        '</div></div></div>'
    )

sections = re.split(r'▶ Сервер(?:\s+\[\d+/\d+\])?:\s*', clean)
cards = []
now_str = datetime.now().strftime('%d.%m.%Y %H:%M:%S')
txt_lines = [
    "ОТЧЁТ ПО АРХИВАМ ITV ИНТЕЛЛЕКТ-X",
    f"Сформировано: {now_str} | Узел: {host_name} ({host_ip}) | Предоставил: Юрий Архипов (v.1.0.1)",
    "=" * 72,
    ""
]
csv_rows = ["Сервер;Камера;Объём (МБ);Объём (ГБ);Чистая запись;Период (UTC)"]

for sec in sections[1:]:
    lines = [l.rstrip() for l in sec.splitlines() if l.strip()]
    srv_header = lines[0]
    title = html.escape(srv_header)
    txt_lines.append(f"▶ Сервер: {srv_header}")
    body_html = []
    timelines = []
    for l in lines[1:]:
        s = l.strip()
        if s.startswith('__TIMELINE__|'):
            try:
                timelines.append(json.loads(s.split('|', 1)[1]))
            except Exception:
                pass
            continue
        txt_lines.append(f"  {s}")
        esc = html.escape(s)
        if s.startswith('Архив:'):
            body_html.append(f'<div class="arch-name">{esc}</div>')
        elif s.startswith('Том:'):
            m_pct = re.search(r'\(([\d.]+)%\)', l)
            pct = min(100, float(m_pct.group(1))) if m_pct else 0
            cls = 'bar-crit' if pct >= 95 else ('bar-warn' if pct >= 80 else 'bar-ok')
            body_html.append(f'<div class="vol-row"><div>{esc}</div><div class="bar-bg"><div class="bar-fill {cls}" style="width:{pct}%"></div></div></div>')
        elif s.startswith('ИТОГО:'):
            body_html.append(f'<div class="total-box">{esc}</div>')
        elif s.startswith('Календарный разброс') or s.startswith('Период'):
            body_html.append(f'<div class="period">{esc}</div>')
        elif s.startswith('По камерам:'):
            body_html.append('<div class="cam-hdr">Детализация по камерам:</div>')
        elif s.startswith('•'):
            body_html.append(f'<div class="cam-row">{esc}</div>')
            m_cam = re.match(r'^•\s+(.+?):\s+(\d+)\s+МБ\s+\(([\d.]+)\s+ГБ\)(?:\s+\|\s+запись:\s+([^(]+\([^)]+\))\s+\(([^)]+)\))?', s)
            if m_cam:
                c_name, c_mb, c_gb, c_dur, c_per = m_cam.groups()
                csv_rows.append(f"{srv_header};{c_name};{c_mb};{c_gb.replace('.', ',')};{c_dur or ''};{c_per or ''}")
            else:
                csv_rows.append(f"{srv_header};{s[2:]};;;;")
        else:
            body_html.append(f'<div class="warn-row">{esc}</div>')
    txt_lines.append("")
    for tl in timelines:
        body_html.append(render_timeline(tl))
    body_str = "".join(body_html)
    cards.append(f'<div class="card"><div class="card-hdr">{title}</div><div class="card-body">{body_str}</div></div>')

with open(out_txt, 'w', encoding='utf-8-sig') as tf:
    tf.write("\n".join(txt_lines))

with open(out_csv, 'w', encoding='utf-8-sig', newline='') as cf:
    cf.write("\n".join(csv_rows) + "\n")

cards_str = "".join(cards)
h_name = html.escape(host_name)
h_ip = html.escape(host_ip)

page = f"""<!DOCTYPE html>
<html lang="ru">
<head>
<meta charset="UTF-8">
<meta http-equiv="Cache-Control" content="no-store, no-cache, must-revalidate">
<title>Отчёт по архивам Интеллект-X ({now_str})</title>
<style>
  body {{ font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; background: #12151c; color: #e6e9ef; margin: 0; padding: 20px; }}
  .top {{ display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 12px; border-bottom: 1px solid #2a303c; padding-bottom: 12px; margin-bottom: 20px; }}
  .actions {{ display: flex; align-items: center; gap: 10px; flex-wrap: wrap; }}
  .btn {{ background: #2563eb; color: #fff; text-decoration: none; padding: 6px 12px; border-radius: 6px; font-weight: bold; font-size: 13px; border: 1px solid #3b82f6; }}
  .btn:hover {{ background: #1d4ed8; }}
  .btn-sec {{ background: #334155; border-color: #475569; }}
  .btn-sec:hover {{ background: #1e293b; }}
  .badge {{ background: #b91c1c; color: #fff; padding: 6px 12px; border-radius: 6px; font-weight: bold; font-size: 13px; }}
  .grid {{ display: grid; grid-template-columns: 1fr; gap: 22px; }}
  .card {{ background: #1c212b; border: 1px solid #2e3543; border-radius: 8px; overflow: hidden; box-shadow: 0 4px 12px rgba(0,0,0,0.4); }}
  .card-hdr {{ padding: 12px 16px; background: #252b38; font-weight: bold; font-size: 15px; border-bottom: 1px solid #2e3543; color: #38bdf8; }}
  .card-body {{ padding: 14px 16px; font-size: 14px; line-height: 1.5; }}
  .arch-name {{ font-weight: bold; color: #a5b4fc; margin-bottom: 8px; }}
  .vol-row {{ margin-bottom: 10px; background: #161a22; padding: 8px 10px; border-radius: 6px; border: 1px solid #262c3a; }}
  .bar-bg {{ background: #2a303c; height: 6px; border-radius: 4px; margin-top: 6px; overflow: hidden; }}
  .bar-fill {{ height: 100%; }}
  .bar-ok {{ background: #22c55e; }}
  .bar-warn {{ background: #eab308; }}
  .bar-crit {{ background: #ef4444; }}
  .total-box {{ margin-top: 10px; padding: 8px 12px; background: #1e293b; border-left: 3px solid #22c55e; font-weight: bold; border-radius: 4px; }}
  .period {{ color: #9ca3af; font-size: 13px; margin: 4px 0 10px 0; }}
  .cam-hdr {{ font-weight: bold; margin-top: 8px; color: #cbd5e1; }}
  .cam-row {{ padding: 4px 0 4px 8px; border-bottom: 1px dashed #2a303c; font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 13px; }}
  .warn-row {{ color: #fbbf24; }}
  .tl-box {{ margin-top: 16px; padding: 12px 14px; background: #141821; border: 1px solid #2b3242; border-radius: 6px; }}
  .tl-title {{ font-weight: bold; color: #38bdf8; margin-bottom: 10px; font-size: 13px; }}
  .tl-row {{ display: flex; align-items: center; margin-bottom: 6px; gap: 10px; }}
  .tl-lbl {{ width: 320px; flex-shrink: 0; font-size: 12px; font-family: ui-monospace, SFMono-Regular, Menlo, monospace; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; color: #cbd5e1; }}
  .tl-track {{ flex-grow: 1; height: 14px; background: #222733; border-radius: 3px; position: relative; border: 1px solid #2e3647; overflow: hidden; }}
  .tl-seg {{ position: absolute; top: 0; bottom: 0; background: #22c55e; opacity: 0.9; }}
  .tl-seg:hover {{ background: #4ade80; opacity: 1; z-index: 2; }}
  .tl-axis-row {{ display: flex; align-items: center; margin-top: 4px; gap: 10px; }}
  .tl-axis {{ flex-grow: 1; position: relative; height: 18px; border-top: 1px solid #374151; font-size: 11px; color: #9ca3af; }}
  .tl-tick {{ position: absolute; top: 3px; white-space: nowrap; }}
  .tl-tick-l {{ transform: translateX(0); }}
  .tl-tick-c {{ transform: translateX(-50%); }}
  .tl-tick-r {{ transform: translateX(-100%); }}
  * {{ -webkit-print-color-adjust: exact !important; print-color-adjust: exact !important; color-adjust: exact !important; }}
  @media print {{
    @page {{ margin: 10mm; }}
    body {{ padding: 0 !important; }}
    .actions, .badge {{ display: none !important; }}
    .grid {{ display: block !important; }}
    .card {{ display: block !important; margin-bottom: 16px !important; break-inside: avoid; page-break-inside: avoid; }}
    .card-hdr, .cam-hdr, .arch-name, .tl-title {{ break-after: avoid; page-break-after: avoid; }}
    .tl-box, .vol-row, .total-box, .cam-row, .row, .tl-row {{ break-inside: avoid; page-break-inside: avoid; }}
    .tl-seg {{ background-color: #16a34a !important; border-right: 1px solid #15803d; }}
    .bar-ok {{ background-color: #16a34a !important; }}
    .bar-warn {{ background-color: #ca8a04 !important; }}
    .bar-crit {{ background-color: #dc2626 !important; }}
  }}
</style>
</head>
<body>
  <div class="top">
    <div>
      <h2 style="margin:0;">Отчёт по архивам ITV Интеллект-X</h2>
      <small style="color:#9ca3af;">Сформировано: {now_str} | Узел: {h_name} ({h_ip}) | Предоставил: Юрий Архипов (v.1.0.1)</small>
    </div>
    <div class="actions">
      <a href="{csv_name}" class="btn">⬇ Скачать CSV (Excel)</a>
      <a href="{txt_name}" class="btn btn-sec">⬇ Скачать полный TXT</a>
      <div class="badge">Удалится через 5 мин</div>
    </div>
  </div>
  <div class="grid">{cards_str}</div>
</body>
</html>"""
open(out_html, 'w', encoding='utf-8').write(page)
PYHTML
    rm -f "$ARCH_LOG"

    WEB_PORT=8088
    (sudo pkill -9 -f "[h]ttp.server ${WEB_PORT}" >/dev/null 2>&1 || true)
    sudo fuser -k ${WEB_PORT}/tcp 2>/dev/null || true
    sleep 0.3
    nohup bash -c "
cd '$WEB_ROOT' && python3 -m http.server $WEB_PORT --bind 0.0.0.0 >/dev/null 2>&1 &
SRV_PID=\$!
sleep 300
kill -9 \$SRV_PID 2>/dev/null || true
rm -rf '$WEB_ROOT'
" >/dev/null 2>&1 &
    sleep 1
    PUB_URL="http://${CURRENT_IP}:${WEB_PORT}/${TOKEN}/"
    echo
    echo -e "${C_GREEN}${C_BOLD}╔══════════════════════════════════════════════════════════════════════${C_RESET}"
    echo -e "${C_GREEN}${C_BOLD}║  ВЕБ-СТРАНИЦА ОТЧЁТА ЗАПУЩЕНА НА 5 МИНУТ"
    echo -e "${C_GREEN}${C_BOLD}║"
    echo -e "${C_GREEN}${C_BOLD}║  Ссылка: ${C_CYAN}${PUB_URL}${C_GREEN}"
    echo -e "${C_GREEN}${C_BOLD}║"
    echo -e "${C_GREEN}${C_BOLD}║  Через 5 минут сервер остановится, а HTML-отчёт удалится."
    echo -e "${C_GREEN}${C_BOLD}╚══════════════════════════════════════════════════════════════════════${C_RESET}"
    countdown_and_reload 0
fi

# ============================================================
# СЦЕНАРИЙ 11: НАСТРОЙКА РАСПИСАНИЯ АВТОБЭКАПА
# ============================================================
if [ "$MODE" = "cron_setup" ]; then
    configure_backup_cron
    countdown_and_reload 0
fi


# ============================================================
# >>> REBOOT: СЦЕНАРИЙ 12 — ПЕРЕЗАГРУЗКА СЕРВЕРОВ / АРМ
# ============================================================
if [ "$MODE" = "reboot_hosts" ]; then
    REBOOT_TARGET=$(dialog --clear \
    --backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
    --title "Перезагрузка (reboot)" \
    --menu "Выберите, что перезагрузить:" \
    17 70 6 \
    "srv_one"   "1.  Один сервер" \
    "srv_all"   "2.  Все серверы" \
    "arm_one"   "3.  Один АРМ (клиент)" \
    "arm_all"   "4.  Все АРМ (клиенты)" \
    "all"       "5.  Все серверы + все АРМ" \
    2>&1 >/dev/tty)

    if [ -z "$REBOOT_TARGET" ]; then
        clear
        warn "Перезагрузка отменена."
        countdown_and_reload 0
    fi

    clear
    TOTAL_STEPS=1

    case "$REBOOT_TARGET" in
        srv_one)
            srv_checklist=()
            for ip in "${SERVERS_ORDER[@]}"; do
                srv_checklist+=("$ip" "${SERVERS[$ip]}" "off")
            done
            if systemctl is-active --quiet intellect-x; then
                srv_checklist+=("LOCAL_SPARE" "${SPARE_HOST} (локальный узел ${CURRENT_NODE})" "off")
            fi
            SELECTED_SRVS_RAW=$(dialog --clear \
            --backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
            --title "Выбор сервера для перезагрузки" \
            --checklist "Отметьте галочками серверы (пробел — отметить, Enter — выполнить):" \
            19 78 8 \
            "${srv_checklist[@]}" \
            2>&1 >/dev/tty)
            if [ -z "$SELECTED_SRVS_RAW" ]; then
                clear
                warn "Ни один сервер не выбран — отмена."
                countdown_and_reload 0
            fi
            SELECTED_SRVS_CLEAN=$(echo "$SELECTED_SRVS_RAW" | tr -d '"')
            FINAL_SRVS=()
            for item in $SELECTED_SRVS_CLEAN; do
                FINAL_SRVS+=("$item")
            done
            reboot_selected_servers "${FINAL_SRVS[@]}"
            ;;
        srv_all)
            reboot_selected_servers "${SERVERS_ORDER[@]}"
            ;;
        arm_one)
            if [ ${#CLIENTS[@]} -eq 0 ]; then
                clear
                err "В файле $CONFIG_FILE не найдена секция [CLIENTS] или в ней нет ни одного АРМ!"
                err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
            fi
            arm_checklist=()
            for arm_ip in "${CLIENTS_ORDER[@]}"; do
                arm_checklist+=("$arm_ip" "${CLIENTS[$arm_ip]}" "off")
            done
            SELECTED_ARMS_RAW=$(dialog --clear \
            --backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
            --title "Выбор АРМ для перезагрузки" \
            --checklist "Отметьте галочками нужные АРМ (пробел — отметить, Enter — выполнить):" \
            18 76 8 \
            "${arm_checklist[@]}" \
            2>&1 >/dev/tty)
            if [ -z "$SELECTED_ARMS_RAW" ]; then
                clear
                warn "Ни один АРМ не выбран — отмена."
                countdown_and_reload 0
            fi
            SELECTED_ARMS_CLEAN=$(echo "$SELECTED_ARMS_RAW" | tr -d '"')
            FINAL_ARMS=()
            for item in $SELECTED_ARMS_CLEAN; do
                FINAL_ARMS+=("$item")
            done
            reboot_selected_arms "${FINAL_ARMS[@]}"
            ;;
        arm_all)
            if [ ${#CLIENTS[@]} -eq 0 ]; then
                clear
                err "В файле $CONFIG_FILE не найдена секция [CLIENTS] или в ней нет ни одного АРМ!"
                err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
            fi
            reboot_selected_arms "${CLIENTS_ORDER[@]}"
            ;;
        all)
            reboot_all
            ;;
    esac
    countdown_and_reload 0
fi
# <<< REBOOT


# ============================================================
# СЦЕНАРИЙ 10: СКРИНШОТЫ КЛИЕНТОВ (АРМ) -> ВЕБ-СЕРВЕР НА 5 МИН
# ============================================================
if [ "$MODE" = "clients_screen" ]; then
    if [ "$CURRENT_IP" != "$SPARE_IP" ] || [ "$CURRENT_HOST" != "$SPARE_HOST" ]; then
        clear
        err "Функция доступна только когда ${SPARE_HOST} находится в собственном обличье!"
        err "Сейчас сервер настроен как '${CURRENT_HOST}' (${CURRENT_IP}), ожидается '${SPARE_HOST}' (${SPARE_IP})."
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi

    if [ ${#CLIENTS[@]} -eq 0 ]; then
        clear
        err "В файле $CONFIG_FILE не найдена секция [CLIENTS] или в ней нет ни одного АРМ!"
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi

    arm_checklist=("ALL" ">>> ВЫБРАТЬ ВСЕ АРМ ИЗ СПИСКА <<<" "off")
    for arm_ip in "${CLIENTS_ORDER[@]}"; do
        arm_checklist+=("$arm_ip" "${CLIENTS[$arm_ip]}" "off")
    done

    SELECTED_ARMS_RAW=$(dialog --clear \
    --backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
    --title "Скриншоты экранов АРМ (пробел — отметить, Enter — снять)" \
    --checklist "Отметьте галочками нужные АРМ или выберите 'ALL' для всех:" \
    18 76 8 \
    "${arm_checklist[@]}" \
    2>&1 >/dev/tty)
    if [ -z "$SELECTED_ARMS_RAW" ]; then
        clear
        warn "Ни один АРМ не выбран — отмена."
        countdown_and_reload 0
    fi
    SELECTED_ARMS_CLEAN=$(echo "$SELECTED_ARMS_RAW" | tr -d '"')
    FINAL_ARMS=()
    if [[ " $SELECTED_ARMS_CLEAN " =~ " ALL " ]]; then
        FINAL_ARMS=("${CLIENTS_ORDER[@]}")
    else
        for item in $SELECTED_ARMS_CLEAN; do
            FINAL_ARMS+=("$item")
        done
    fi
    clear
    TOTAL_STEPS=2
    capture_arms_screenshots_web "${FINAL_ARMS[@]}"
    countdown_and_reload 0
fi

# ============================================================
# СЦЕНАРИЙ 9: УПРАВЛЕНИЕ КЛИЕНТАМИ ИНТЕЛЛЕКТ-X (АРМ)
# ============================================================
if [ "$MODE" = "clients_ctrl" ]; then
    if [ ${#CLIENTS[@]} -eq 0 ]; then
        clear
        err "В файле $CONFIG_FILE не найдена секция [CLIENTS] или в ней нет ни одного АРМ!"
        info "Добавьте в $CONFIG_FILE блок вида:"
        info "[CLIENTS]"
        info "192.168.56.21=arm-1 (операторская)"
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi

    ARM_ACTION=$(dialog --clear \
    --backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
    --title "Управление клиентами Интеллект-X (АРМ)" \
    --menu "Выберите действие для клиентских рабочих станций:" \
    15 68 3 \
    "restart" "1.  Перезагрузить (перезапустить) клиент IntellectX" \
    "stop"    "2.  Выгрузить (закрыть) клиент IntellectX" \
    "start"   "3.  Загрузить (запустить) клиент IntellectX" \
    2>&1 >/dev/tty)

    if [ -z "$ARM_ACTION" ]; then
        clear
        warn "Действие отменено."
        countdown_and_reload 0
    fi

    arm_checklist=("ALL" ">>> ВЫБРАТЬ ВСЕ АРМ ИЗ СПИСКА <<<" "off")
    for arm_ip in "${CLIENTS_ORDER[@]}"; do
        arm_checklist+=("$arm_ip" "${CLIENTS[$arm_ip]}" "off")
    done

    SELECTED_ARMS_RAW=$(dialog --clear \
    --backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
    --title "Выбор АРМ (пробел — отметить, Enter — выполнить)" \
    --checklist "Отметьте галочками нужные АРМ или выберите 'ALL' для всех:" \
    18 76 8 \
    "${arm_checklist[@]}" \
    2>&1 >/dev/tty)

    if [ -z "$SELECTED_ARMS_RAW" ]; then
        clear
        warn "Ни один АРМ не выбран — отмена."
        countdown_and_reload 0
    fi

    SELECTED_ARMS_CLEAN=$(echo "$SELECTED_ARMS_RAW" | tr -d '"')
    FINAL_ARMS=()
    if [[ " $SELECTED_ARMS_CLEAN " =~ " ALL " ]]; then
        FINAL_ARMS=("${CLIENTS_ORDER[@]}")
    else
        for item in $SELECTED_ARMS_CLEAN; do
            FINAL_ARMS+=("$item")
        done
    fi

    clear
    TOTAL_STEPS=1
    manage_arms "$ARM_ACTION" "${FINAL_ARMS[@]}"
    countdown_and_reload 0
fi

# ============================================================
# СЦЕНАРИЙ 8: ПЕРЕЗАГРУЗКА СЛУЖБ НА ОДНОМ / НЕСКОЛЬКИХ / ВСЕХ СЕРВЕРАХ
# ============================================================
if [ "$MODE" = "restart_servers" ]; then
    srv_checklist=("ALL" ">>> ВЫБРАТЬ ВСЕ СЕРВЕРЫ ИЗ СПИСКА <<<" "off")
    for ip in "${SERVERS_ORDER[@]}"; do
        srv_checklist+=("$ip" "${SERVERS[$ip]}" "off")
    done
    if systemctl is-active --quiet intellect-x; then
        srv_checklist+=("LOCAL_SPARE" "${SPARE_HOST} (локальный узел ${CURRENT_NODE})" "off")
    fi

    SELECTED_SRVS_RAW=$(dialog --clear \
    --backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
    --title "Выбор серверов для перезапуска intellect-x" \
    --checklist "Отметьте галочками серверы (пробел — отметить, Enter — выполнить):" \
    19 78 8 \
    "${srv_checklist[@]}" \
    2>&1 >/dev/tty)

    if [ -z "$SELECTED_SRVS_RAW" ]; then
        clear
        warn "Ни один сервер не выбран — отмена."
        countdown_and_reload 0
    fi

    SELECTED_SRVS_CLEAN=$(echo "$SELECTED_SRVS_RAW" | tr -d '"')
    FINAL_SRVS=()
    if [[ " $SELECTED_SRVS_CLEAN " =~ " ALL " ]]; then
        FINAL_SRVS=("${SERVERS_ORDER[@]}")
    else
        for item in $SELECTED_SRVS_CLEAN; do
            FINAL_SRVS+=("$item")
        done
    fi

    clear
    TOTAL_STEPS=1
    restart_selected_servers "${FINAL_SRVS[@]}"
    countdown_and_reload 0
fi

# ============================================================
# СЦЕНАРИЙ 7: ВОССТАНОВЛЕНИЕ JSON НА ОДИН ИЛИ ВСЕ СЕРВЕРЫ
# ============================================================
if [ "$MODE" = "restore_servers" ]; then
    restore_menu_items=("ALL" ">>> ВСЕ ДОСТУПНЫЕ СЕРВЕРЫ ИЗ СПИСКА <<<")
    for ip in "${SERVERS_ORDER[@]}"; do
        restore_menu_items+=("$ip" "${SERVERS[$ip]}")
    done
    restore_menu_items+=("LOCAL_SPARE" "${SPARE_HOST} (локальный узел)")

    RESTORE_TARGET=$(dialog --clear \
    --backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
    --title "Восстановление JSON из бэкапа" \
    --menu "Актуальный каталог бэкапов: ${LATEST_BKP_LABEL}\n\nВыберите целевой сервер (или все сразу):" \
    18 76 6 \
    "${restore_menu_items[@]}" \
    2>&1 >/dev/tty)

    if [ -z "$RESTORE_TARGET" ]; then
        clear
        warn "Восстановление отменено."
        countdown_and_reload 0
    fi

    clear
    TOTAL_STEPS=2
    restore_remote_servers "$RESTORE_TARGET"
    countdown_and_reload 0
fi

# ============================================================
# СЦЕНАРИЙ 6: СБОР И РАССЫЛКА БЭКАПОВ СО ВСЕХ СЕРВЕРОВ
# ============================================================
if [ "$MODE" = "backup_all" ]; then
    clear
    TOTAL_STEPS=2
    collect_and_distribute_all_backups
    countdown_and_reload 0
    exit 0
fi

# ============================================================
# СЦЕНАРИЙ 5: ШТАТНЫЙ РЕЖИМ SPARE (ТЕСТ СТН БЕЗ ТАРГЕТА)
# ============================================================
if [ "$MODE" = "self" ]; then
    clear
    TOTAL_STEPS=4
    if [ -n "$ACTIVE_ISCSI_IP" ]; then
        err "Невозможно перевести ${SPARE_HOST} в штатный режим!"
        err "Диски подключены по iSCSI к ${SERVERS[$ACTIVE_ISCSI_IP]} ($ACTIVE_ISCSI_IP). Сначала выполните пункт 6 (Отключить архив iSCSI)."
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi

    sync_latest_backups || true

    SPARE_LOWER=$(echo "$SPARE_HOST" | tr '[:upper:]' '[:lower:]')
    SPARE_UPPER=$(echo "$SPARE_HOST" | tr '[:lower:]' '[:upper:]')

    # Если узел был в режиме подмены, корректно останавливаем intellect-x ДО смены IP,
    # чтобы он снял свои CORBA-объекты с регистрации в основном домене и не оставил "призрака"
    if [ "$CURRENT_IP" != "$SPARE_IP" ] || [ "$CURRENT_HOST" != "$SPARE_LOWER" ]; then
        if systemctl is-active --quiet intellect-x; then
            info "Корректная остановка intellect-x перед выходом из режима подмены (сброс CORBA-сессий)..."
            sudo systemctl stop intellect-x 2>/dev/null
            sleep 2
            ok "Служба подменного узла остановлена."
        fi
    fi

    if systemctl is-active --quiet rtslib-fb-targetctl; then
        info "Останавливаю службу iSCSI Target..."
        sudo systemctl stop rtslib-fb-targetctl
        ok "Таргет остановлен."
    fi
    sudo systemctl enable intellect-x >/dev/null 2>&1

    step_header "Реконфигурация ITV Intellect-X ($SPARE_UPPER)"
    if run_reconfigure_itv "$SPARE_UPPER"; then
        ok "Реконфигурация выполнена."
    else
        warn "Реконфигурация завершилась с ошибкой (проверьте вручную)."
    fi

    step_header "Смена имени и IP ($SPARE_LOWER / $SPARE_IP)"
    apply_network_and_host "$SPARE_LOWER" "$SPARE_IP"
    spinner_wait 10 "Ожидание подхвата изменений"

    step_header "Подготовка конфигурации и restoreJson"
    apply_backup_json "$SPARE_UPPER" 0 0

    step_header "Завершение настройки службы ITV Intellect-X"
    if [ "$RESTART_AFTER_RESTORE" = "1" ]; then
        spinner_wait 3 "Перезапуск intellect-x (RESTART_AFTER_RESTORE=1)"
        sudo systemctl restart intellect-x
        if [ $? -eq 0 ]; then
            ok "Служба перезапущена."
        else
            warn "Не удалось перезапустить службу."
        fi
        spinner_wait 5 "Ожидание инициализации демона"
    else
        ok "Перезапуск службы отключен в конфиге (RESTART_AFTER_RESTORE=0)."
        spinner_wait 25 "Ожидание применения объектов в памяти Интеллект-X"
    fi

    echo
    echo -e "${C_GREEN}${C_BOLD}╔════════════════════════════════════════════════════════════${C_RESET}"
    echo -e "${C_GREEN}${C_BOLD}║                  ВСЁ ГОТОВО!"
    echo -e "${C_GREEN}${C_BOLD}╚════════════════════════════════════════════════════════════${C_RESET}"
    countdown_and_reload 0
fi

# ============================================================
# СЦЕНАРИЙ 4: УМНОЕ ОТКЛЮЧЕНИЕ АРХИВА ISCSI (АВТО / РУЧНОЙ)
# ============================================================
if [ "$MODE" = "iscsi_detach" ]; then
    clear
    if [ -z "$ACTIVE_ISCSI_IP" ]; then
        warn "Активных iSCSI-сессий на удаленных серверах не обнаружено."
        if systemctl is-active --quiet rtslib-fb-targetctl; then
            info "Останавливаю службу таргета rtslib-fb-targetctl на ${SPARE_HOST}..."
            sudo systemctl stop rtslib-fb-targetctl
            ok "Таргет остановлен."
        fi
        sudo systemctl enable intellect-x >/dev/null 2>&1
        if ! systemctl is-active --quiet intellect-x; then
            info "Запускаю штатную службу intellect-x на ${SPARE_HOST}..."
            sudo systemctl start intellect-x
            ok "Служба intellect-x запущена."
        fi
        countdown_and_reload 0
    fi

    RAW_NAME=$(echo "${SERVERS[$ACTIVE_ISCSI_IP]}" | awk '{print $1}')
    NAME_UPPER=$(echo "$RAW_NAME" | tr '[:lower:]' '[:upper:]')
    REMOTE_TMP_DIR="${BACKUPS_DIR}/live_tmp"
    REMOTE_ORIG_JSON="${REMOTE_TMP_DIR}/${NAME_UPPER}.json"

    if ssh "${SSH_USER}@${ACTIVE_ISCSI_IP}" "[ -f '$REMOTE_ORIG_JSON' ]"; then
        HAS_SNAPSHOT=1
        TOTAL_STEPS=4
        step_header "Возврат исходной локальной конфигурации на ${SERVERS[$ACTIVE_ISCSI_IP]} ($ACTIVE_ISCSI_IP)"
        info "Обнаружен снимок $REMOTE_ORIG_JSON — выполняю автоматический откат (local deleteLocal)..."
        ssh "${SSH_USER}@${ACTIVE_ISCSI_IP}" "cd /opt/ITV/IntellectX/bin && sudo LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup restoreJson '$REMOTE_ORIG_JSON' ${NAME_UPPER} local deleteLocal"
        spinner_wait 8 "Пауза перед контрольной повторной отправкой исходного JSON"
        info "Контрольная повторная отправка исходного снимка..."
        ssh "${SSH_USER}@${ACTIVE_ISCSI_IP}" "cd /opt/ITV/IntellectX/bin && sudo LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup restoreJson '$REMOTE_ORIG_JSON' ${NAME_UPPER} local deleteLocal && rm -rf '$REMOTE_TMP_DIR'"
        if [ "$RESTART_AFTER_RESTORE" = "1" ]; then
            info "Перезапуск службы intellect-x на $ACTIVE_ISCSI_IP (RESTART_AFTER_RESTORE=1)..."
            ssh "${SSH_USER}@${ACTIVE_ISCSI_IP}" "sudo systemctl restart intellect-x"
            spinner_wait 10 "Ожидание перезапуска и освобождения дисков"
            ok "Исходная конфигурация восстановлена, служба перезапущена."
        else
            ok "Перезапуск службы отключен в конфиге (RESTART_AFTER_RESTORE=0) — запись камер не прерывается."
            spinner_wait 25 "Ожидание отмонтирования томов в памяти Интеллект-X"
            ok "Исходная конфигурация восстановлена без перезапуска службы."
        fi
    else
        HAS_SNAPSHOT=0
        TOTAL_STEPS=3
        info "Снимок авто-подключения не найден (ручной режим) — перехожу к проверке дисков..."
    fi

    step_header "Проверка занятости iSCSI-дисков на ${SERVERS[$ACTIVE_ISCSI_IP]} ($ACTIVE_ISCSI_IP)"
    ISCSI_DEVS=$(ssh "${SSH_USER}@${ACTIVE_ISCSI_IP}" "lsblk -dpno NAME,TRAN | grep 'iscsi$' | cut -d' ' -f1 | tr '\n' ' '")
    if [ -n "$ISCSI_DEVS" ]; then
        info "Обнаружены таргетовые диски: $ISCSI_DEVS"
        if ssh "${SSH_USER}@${ACTIVE_ISCSI_IP}" "sudo fuser $ISCSI_DEVS >/dev/null 2>&1"; then
            err "ОТКЛЮЧЕНИЕ ЗАБЛОКИРОВАНО!"
            err "Служба Интеллект-X (AppHost) на $ACTIVE_ISCSI_IP всё ещё использует диски: $ISCSI_DEVS"
            echo
            if [ "$HAS_SNAPSHOT" -eq 1 ]; then
                warn "Тома ещё не отпустились (подождите 15 сек и повторите пункт 4 или удалите тома в клиенте)."
            else
                warn "Сначала удалите эти тома из архива в клиенте Интеллект-X, затем повторите попытку."
            fi
            err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
        else
            ok "Все таргетовые диски свободны и не удерживаются службами."
        fi
    else
        info "Блочные устройства iSCSI не обнаружены."
    fi

    step_header "Отключение iSCSI-сессии на ${SERVERS[$ACTIVE_ISCSI_IP]} ($ACTIVE_ISCSI_IP)"
    ssh "${SSH_USER}@${ACTIVE_ISCSI_IP}" "sudo iscsiadm -m node -T ${TARGET_IQN} -p ${SPARE_IP} --logout && sudo systemctl stop open-iscsi iscsid"
    if [ $? -eq 0 ]; then
        ok "Клиент $ACTIVE_ISCSI_IP отключен, службы инициатора остановлены."
    else
        err "Ошибка при отключении клиента $ACTIVE_ISCSI_IP! Проверьте вручную."
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi

    step_header "Остановка iSCSI Target и запуск intellect-x на ${SPARE_HOST}"
    sudo systemctl stop rtslib-fb-targetctl
    ok "Служба rtslib-fb-targetctl остановлена."
    sudo systemctl enable intellect-x >/dev/null 2>&1
    sudo systemctl start intellect-x
    if systemctl is-active --quiet intellect-x; then
        ok "Штатная служба intellect-x на ${SPARE_HOST} запущена и готова к сбору бэкапов."
    else
        warn "Не удалось автоматически запустить intellect-x на ${SPARE_HOST}."
    fi
    echo
    echo -e "${C_GREEN}${C_BOLD}✔ Архив безопасно отключен. Диски свободны.${C_RESET}"
    countdown_and_reload 0
fi

# ============================================================
# МЕНЮ СЕРВЕРА (ДЛЯ STANDBY И ISCSI_ATTACH_*)
# ============================================================
if [[ "$MODE" != "standby" && "$MODE" != "iscsi_attach_auto" && "$MODE" != "iscsi_attach_manual" ]]; then
    exit 0
fi
menu_items=()
for ip in "${SERVERS_ORDER[@]}"; do
    status_mark=""
    [ "$ip" = "$ACTIVE_ISCSI_IP" ] && status_mark=" [АРХИВ ПОДКЛЮЧЕН]"
    menu_items+=("$ip" "${SERVERS[$ip]}${status_mark}")
done

SELECTED_IP=$(dialog --clear \
--backtitle "ITV Intellect-X Tools v.1.0.1 | Предоставил: Юрий Архипов" \
--title "Выбор сервера ($MODE)" \
--menu "Текущий клиент iSCSI: ${ACTIVE_ISCSI_CLIENT}\n\nВыберите сервер для настройки:" \
16 74 5 \
"${menu_items[@]}" \
2>&1 >/dev/tty)

if [ -z "$SELECTED_IP" ]; then
    clear
    warn "Выбор сервера отменен."
    countdown_and_reload 0
fi

RAW_NAME=$(echo "${SERVERS[$SELECTED_IP]}" | awk '{print $1}')
NAME_LOWER=$(echo "$RAW_NAME" | tr '[:upper:]' '[:lower:]')
NAME_UPPER=$(echo "$RAW_NAME" | tr '[:lower:]' '[:upper:]')

# ============================================================
# СЦЕНАРИИ 2 И 3: ПОДКЛЮЧЕНИЕ АРХИВА ISCSI (АВТО И РУЧНОЙ)
# ============================================================
if [ "$MODE" = "iscsi_attach_auto" ] || [ "$MODE" = "iscsi_attach_manual" ]; then
    if [ "$CURRENT_IP" != "$SPARE_IP" ] || [ "$CURRENT_HOST" != "$SPARE_HOST" ]; then
        clear
        err "Невозможно подключить iSCSI-архив: узел сейчас работает в режиме подмены (${CURRENT_HOST} / ${CURRENT_IP})!"
        err "Сначала верните сервер в штатный режим ${SPARE_HOST} (пункт 2), а затем подключайте iSCSI."
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi
    if [ "$SELECTED_IP" = "$CURRENT_IP" ]; then
        clear
        err "Нельзя подключать iSCSI-диски самого на себя ($SELECTED_IP)!"
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi
    clear
    if [ "$MODE" = "iscsi_attach_auto" ]; then
        TOTAL_STEPS=4
    else
        TOTAL_STEPS=3
    fi

    if [ -n "$ACTIVE_ISCSI_IP" ] && [ "$ACTIVE_ISCSI_IP" != "$SELECTED_IP" ]; then
        err "Архив уже подключен к другому серверу: ${SERVERS[$ACTIVE_ISCSI_IP]} ($ACTIVE_ISCSI_IP)!"
        err "Сначала выполните пункт 6 (Отключить архив iSCSI), чтобы не разрушить файловую систему."
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi

    step_header "Подготовка ${SPARE_HOST} в режим сетевого хранилища"
    if systemctl is-active --quiet intellect-x; then
        info "Останавливаю локальный intellect-x на ${SPARE_HOST}..."
        sudo systemctl stop intellect-x
        ok "intellect-x остановлен."
    fi
    sudo systemctl disable intellect-x >/dev/null 2>&1
    ok "Автозапуск intellect-x отключен на время работы таргета."

    if [ "$CURRENT_IP" != "$SPARE_IP" ] || [ "$CURRENT_HOST" != "$SPARE_HOST" ]; then
        info "Возвращаю базовое имя ($SPARE_HOST) и IP ($SPARE_IP) для ${SPARE_HOST}..."
        apply_network_and_host "$SPARE_HOST" "$SPARE_IP"
        spinner_wait 5 "Ожидание стабилизации сети"
    else
        ok "Сеть ${SPARE_HOST} уже настроена на базовый IP ($SPARE_IP)."
    fi

    step_header "Запуск службы iSCSI Target на ${SPARE_HOST}"
    sudo systemctl start rtslib-fb-targetctl
    if systemctl is-active --quiet rtslib-fb-targetctl; then
        ok "Служба rtslib-fb-targetctl запущена."
    else
        err "Не удалось запустить rtslib-fb-targetctl!"
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi

    step_header "Подключение дисков на сервере ${SERVERS[$SELECTED_IP]} ($SELECTED_IP)"
    info "Запуск инициатора и выполнение --login по SSH..."
    ssh "${SSH_USER}@${SELECTED_IP}" "sudo systemctl start iscsid open-iscsi && sudo iscsiadm -m node -T ${TARGET_IQN} -p ${SPARE_IP} --login 2>/dev/null || true"
    sleep 3

    if ! ssh "${SSH_USER}@${SELECTED_IP}" "sudo iscsiadm -m session 2>/dev/null | grep -q '${TARGET_IQN}'"; then
        err "Не удалось выполнить --login на сервере $SELECTED_IP!"
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi

    ISCSI_DEVS=$(ssh "${SSH_USER}@${SELECTED_IP}" "lsblk -dpno NAME,TRAN | grep 'iscsi$' | cut -d' ' -f1 | sort | tr '\n' ';' | sed 's/;$//'")
    if [ -z "$ISCSI_DEVS" ]; then
        err "Не удалось обнаружить подключенные iSCSI-диски на сервере $SELECTED_IP!"
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi
    ok "iSCSI-сессия установлена. Обнаружены диски на $SELECTED_IP: ${ISCSI_DEVS//;/, }"

    if [ "$MODE" = "iscsi_attach_manual" ]; then
        echo
        info "Диски на удаленном сервере (добавьте их в архив Интеллект-X в режиме 'Только чтение'):"
        ssh "${SSH_USER}@${SELECTED_IP}" "lsblk -d -o NAME,SIZE,TRAN,MODEL | grep -E 'NAME|iscsi'"
        echo
        echo -e "${C_GREEN}${C_BOLD}╔════════════════════════════════════════════════════════════${C_RESET}"
        echo -e "${C_GREEN}${C_BOLD}║  АРХИВ ПОДКЛЮЧЕН К ${NAME_UPPER} (${SELECTED_IP}) [РУЧНОЙ]"
        echo -e "${C_GREEN}${C_BOLD}╚════════════════════════════════════════════════════════════${C_RESET}"
        countdown_and_reload 0
    fi

    step_header "Снятие живого JSON с $SELECTED_IP, добавление дисков (RO) и применение"
    REMOTE_TMP_DIR="${BACKUPS_DIR}/live_tmp"
    REMOTE_ORIG_JSON="${REMOTE_TMP_DIR}/${NAME_UPPER}.json"
    REMOTE_RO_JSON="${REMOTE_TMP_DIR}/${NAME_UPPER}_live_ro.json"
    LOCAL_TMP_ORIG="/tmp/${NAME_UPPER}_live_orig.json"
    LOCAL_TMP_RO="/tmp/${NAME_UPPER}_live_ro.json"

    progress_bar 15 "Выгрузка актуальной локальной конфигурации (backupJson) на $SELECTED_IP..."
    echo
    ssh "${SSH_USER}@${SELECTED_IP}" "rm -rf '$REMOTE_TMP_DIR' && mkdir -p '$REMOTE_TMP_DIR' && chmod 777 '$REMOTE_TMP_DIR' && cd /opt/ITV/IntellectX/bin && sudo LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup backupJson '$REMOTE_TMP_DIR' ${NAME_UPPER} local && sudo chmod -R 777 '$REMOTE_TMP_DIR'"
    scp -q "${SSH_USER}@${SELECTED_IP}:$REMOTE_ORIG_JSON" "$LOCAL_TMP_ORIG" 2>/dev/null
    if [ ! -f "$LOCAL_TMP_ORIG" ] || [ ! -s "$LOCAL_TMP_ORIG" ]; then
        err "Не удалось выгрузить актуальный JSON с сервера $SELECTED_IP (ожидался $REMOTE_ORIG_JSON)!"
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi
    sanitize_ro_disks_in_json "$LOCAL_TMP_ORIG"

    progress_bar 40 "Добавление iSCSI-дисков (${ISCSI_DEVS//;/, }) в readonly=1..."
    python3 -c "
import json, base64
import xml.etree.ElementTree as ET
new_disks = [d.strip() for d in '$ISCSI_DEVS'.split(';') if d.strip()]
with open('$LOCAL_TMP_ORIG', 'r', encoding='utf-8') as f:
    data = json.load(f)
for item in data.get('LocalConfig', []):
    if 'MultimediaStorage' in item.get('ServiceName', ''):
        b64_data = item['Main']['Value']['Data']
        xml_text = base64.b64decode(b64_data).decode('utf-8', errors='ignore')
        root = ET.fromstring(xml_text)
        volumes_el = root if root.tag == 'volumes' else root.find('.//volumes')
        if volumes_el is not None:
            existing_files = [fn.text.strip() for fn in volumes_el.findall('./item/file_name') if fn.text]
            added_cnt = 0
            for disk in new_disks:
                if disk not in existing_files:
                    item_el = ET.SubElement(volumes_el, 'item')
                    ET.SubElement(item_el, 'file_name').text = disk
                    ET.SubElement(item_el, 'username')
                    ET.SubElement(item_el, 'password')
                    ET.SubElement(item_el, 'readonly').text = '1'
                    ET.SubElement(item_el, 'auto_mount').text = '1'
                    added_cnt += 1
            if added_cnt > 0:
                count_el = volumes_el.find('count')
                if count_el is not None:
                    curr = int(count_el.text.strip()) if (count_el.text and count_el.text.strip().isdigit()) else len(existing_files)
                    count_el.text = str(curr + added_cnt)
                new_xml = ET.tostring(root, encoding='unicode')
                item['Main']['Value']['Data'] = base64.b64encode(new_xml.encode('utf-8')).decode('utf-8')
with open('$LOCAL_TMP_RO', 'w', encoding='utf-8') as f:
    json.dump(data, f, ensure_ascii=False)
"
    rm -f "$LOCAL_TMP_ORIG"
    if [ ! -f "$LOCAL_TMP_RO" ] || [ ! -s "$LOCAL_TMP_RO" ]; then
        err "Ошибка при модификации XML внутри JSON!"
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi

    progress_bar 65 "Загрузка обновленной локальной конфигурации (local deleteLocal) на $SELECTED_IP..."
    scp -q "$LOCAL_TMP_RO" "${SSH_USER}@${SELECTED_IP}:$REMOTE_RO_JSON"
    rm -f "$LOCAL_TMP_RO"
    ssh "${SSH_USER}@${SELECTED_IP}" "chmod 644 '$REMOTE_RO_JSON' && cd /opt/ITV/IntellectX/bin && sudo LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup restoreJson '$REMOTE_RO_JSON' ${NAME_UPPER} local deleteLocal"
    if [ $? -ne 0 ]; then
        err "Ошибка при выполнении restoreJson на $SELECTED_IP!"
        err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
    fi

    spinner_wait 8 "Пауза перед контрольной повторной отправкой JSON на $SELECTED_IP"
    ssh "${SSH_USER}@${SELECTED_IP}" "cd /opt/ITV/IntellectX/bin && sudo LD_LIBRARY_PATH=.:/opt/ITV/IntellectX/lib ./ngpsh backup restoreJson '$REMOTE_RO_JSON' ${NAME_UPPER} local deleteLocal && rm -f '$REMOTE_RO_JSON'"

    if [ "$RESTART_AFTER_RESTORE" = "1" ]; then
        progress_bar 85 "Перезапуск службы intellect-x на $SELECTED_IP (RESTART_AFTER_RESTORE=1)..."
        ssh "${SSH_USER}@${SELECTED_IP}" "sudo systemctl restart intellect-x"
        spinner_wait 8 "Ожидание инициализации демона на $SELECTED_IP"
    else
        progress_bar 85 "Перезапуск службы отключен в конфиге (RESTART_AFTER_RESTORE=0) — запись камер не прерывается..."
        spinner_wait 25 "Ожидание применения томов iSCSI в памяти Интеллект-X на $SELECTED_IP"
    fi

    progress_bar 100 "Тома iSCSI (${ISCSI_DEVS//;/, }) автоматически привязаны в режиме Только чтение!"
    echo
    echo -e "${C_GREEN}${C_BOLD}╔════════════════════════════════════════════════════════════${C_RESET}"
    echo -e "${C_GREEN}${C_BOLD}║  АРХИВ АВТОМАТИЧЕСКИ ПОДКЛЮЧЕН К ${NAME_UPPER} (${SELECTED_IP})"
    echo -e "${C_GREEN}${C_BOLD}╚════════════════════════════════════════════════════════════${C_RESET}"
    countdown_and_reload 0
fi

# ============================================================
# СЦЕНАРИЙ 1: РЕЗЕРВНЫЙ СЕРВЕР (STANDBY)
# ============================================================
clear
TOTAL_STEPS=4
if [ -n "$ACTIVE_ISCSI_IP" ]; then
    err "Невозможно перевести ${SPARE_HOST} в подменный режим!"
    err "Диски сейчас подключены по iSCSI к серверу ${SERVERS[$ACTIVE_ISCSI_IP]} ($ACTIVE_ISCSI_IP)."
    err "Сначала выполните пункт 6 (Отключить архив iSCSI)."
    err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
fi

echo -e "${C_CYAN}${C_BOLD}╔════════════════════════════════════════════════════════════${C_RESET}"
echo -e "${C_CYAN}${C_BOLD}║${C_RESET}  ${C_BOLD}Режим:${C_RESET}         $MODE"
echo -e "${C_CYAN}${C_BOLD}║${C_RESET}  ${C_BOLD}Было (Node):${C_RESET}   ${CURRENT_NODE}"
echo -e "${C_CYAN}${C_BOLD}║${C_RESET}  ${C_BOLD}Было (Host):${C_RESET}   ${CURRENT_HOST}"
echo -e "${C_CYAN}${C_BOLD}║${C_RESET}  ${C_BOLD}Было (IP):${C_RESET}     ${CURRENT_IP} / ${CURRENT_MASK}"
echo -e "${C_CYAN}${C_BOLD}║${C_RESET}  ${C_BOLD}Выбран сервер:${C_RESET} ${SERVERS[$SELECTED_IP]}"
echo -e "${C_CYAN}${C_BOLD}║${C_RESET}  ${C_BOLD}Станет IP:${C_RESET}    $SELECTED_IP / $NETMASK"
echo -e "${C_CYAN}${C_BOLD}║${C_RESET}  ${C_BOLD}Интерфейс:${C_RESET}    $INTERFACE"
echo -e "${C_CYAN}${C_BOLD}║${C_RESET}  ${C_BOLD}Бэкапы:${C_RESET}       $BACKUPS_DIR"
echo -e "${C_CYAN}${C_BOLD}╚════════════════════════════════════════════════════════════${C_RESET}"
echo
info "Проверка доступности сервера (5 сек)..."
if ping -c 5 -W 1 "$SELECTED_IP" &>/dev/null; then
    err "Сервер $SELECTED_IP уже в сети. Скрипт предназначен для настройки сервера, который ещё не в сети."
    err_box "ОПЕРАЦИЯ ПРЕРВАНА ИЗ-ЗА ОШИБКИ"
        countdown_and_reload 1
else
    ok "Сервер не отвечает (это нормально для настройки)."
fi

sync_latest_backups || true

if systemctl is-active --quiet rtslib-fb-targetctl; then
    info "Останавливаю службу iSCSI Target..."
    sudo systemctl stop rtslib-fb-targetctl
    ok "Таргет остановлен."
fi
sudo systemctl enable intellect-x >/dev/null 2>&1
echo
info "Настройка: $NAME_LOWER (система) / $NAME_UPPER (ITV) на IP $SELECTED_IP / $NETMASK, интерфейс $INTERFACE"

step_header "Реконфигурация ITV Intellect-X ($NAME_UPPER)"
if run_reconfigure_itv "$NAME_UPPER"; then
    ok "Реконфигурация выполнена."
else
    warn "Реконфигурация завершилась с ошибкой (проверьте вручную)."
fi

step_header "Смена имени и IP"
apply_network_and_host "$NAME_LOWER" "$SELECTED_IP"
spinner_wait 10 "Ожидание подхвата изменений"

step_header "Подготовка конфигурации и restoreJson"
apply_backup_json "$NAME_UPPER" 1 1

step_header "Завершение настройки службы ITV Intellect-X"
if [ "$RESTART_AFTER_RESTORE" = "1" ]; then
    spinner_wait 3 "Перезапуск intellect-x (RESTART_AFTER_RESTORE=1)"
    sudo systemctl restart intellect-x
    if [ $? -eq 0 ]; then
        ok "Служба перезапущена."
    else
        warn "Не удалось перезапустить службу."
    fi
    spinner_wait 5 "Ожидание инициализации демона"
else
    ok "Перезапуск службы отключен в конфиге (RESTART_AFTER_RESTORE=0)."
    spinner_wait 25 "Ожидание применения объектов в памяти Интеллект-X"
fi

echo
echo -e "${C_GREEN}${C_BOLD}╔════════════════════════════════════════════════════════════${C_RESET}"
echo -e "${C_GREEN}${C_BOLD}║                  ВСЁ ГОТОВО!"
echo -e "${C_GREEN}${C_BOLD}╚════════════════════════════════════════════════════════════${C_RESET}"
countdown_and_reload 0
