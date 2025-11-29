#!/bin/bash
# Полная проверка всей инфраструктуры
# Проверяет: Terraform, Ansible, Flask приложения, HAProxy, MySQL, балансировку

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# Цвета
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# Функции
print_header() {
    echo ""
    echo -e "${BLUE}════════════════════════════════════════════════════════════${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}════════════════════════════════════════════════════════════${NC}"
    echo ""
}

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠ $1${NC}"
}

print_info() {
    echo -e "${CYAN}ℹ $1${NC}"
}

print_step() {
    echo -e "${CYAN}[$1/$2]${NC} $3"
}

# Получение IP адресов из inventory
get_host_ip() {
    local host=$1
    grep -A 2 "$host:" inventory.yml | grep "ansible_host" | cut -d'"' -f2 | head -1
}

# Проверка доступности хоста
check_host_connectivity() {
    local host=$1
    local ip=$2
    print_info "Проверка SSH подключения к $host ($ip)..."
    if timeout 5 ssh -o ConnectTimeout=5 -o StrictHostKeyChecking=no -i ~/.ssh/id_rsa ubuntu@$ip "echo 'OK'" 2>/dev/null >/dev/null; then
        print_success "$host доступен по SSH"
        return 0
    else
        print_error "$host недоступен по SSH"
        return 1
    fi
}

# Проверка HTTP ответа
check_http() {
    local url=$1
    local expected_status=${2:-200}
    local timeout=${3:-5}
    
    local status=$(curl -s -o /dev/null -w "%{http_code}" --connect-timeout $timeout "$url" 2>/dev/null || echo "000")
    
    if [ "$status" = "$expected_status" ] || [ "$status" = "301" ] || [ "$status" = "302" ]; then
        return 0
    else
        return 1
    fi
}

# Проверка содержимого HTTP ответа
get_http_content() {
    local url=$1
    curl -s --connect-timeout 5 "$url" 2>/dev/null || echo ""
}

# ============================================
# НАЧАЛО ПРОВЕРКИ
# ============================================

print_header "ПОЛНАЯ ПРОВЕРКА ИНФРАСТРУКТУРЫ"

TOTAL_STEPS=10
CURRENT_STEP=0

# Шаг 1: Проверка Terraform
CURRENT_STEP=$((CURRENT_STEP + 1))
print_step $CURRENT_STEP $TOTAL_STEPS "Проверка Terraform конфигурации"
cd "$SCRIPT_DIR/.."

if [ -f "terraform.tfstate" ]; then
    print_success "Terraform state найден"
    
    # Получение IP адресов из Terraform outputs
    if command -v terraform &> /dev/null; then
        HAPROXY_IP=$(terraform output -json haproxy_info 2>/dev/null | grep -o '"public_ip": "[^"]*"' | cut -d'"' -f4 || echo "")
        BACKEND1_IP=$(terraform output -json python_backend1_info 2>/dev/null | grep -o '"public_ip": "[^"]*"' | cut -d'"' -f4 || echo "")
        BACKEND2_IP=$(terraform output -json python_backend2_info 2>/dev/null | grep -o '"public_ip": "[^"]*"' | cut -d'"' -f4 || echo "")
        
        if [ -n "$HAPROXY_IP" ]; then
            print_success "HAProxy IP: $HAPROXY_IP"
        fi
        if [ -n "$BACKEND1_IP" ]; then
            print_success "Backend1 IP: $BACKEND1_IP"
        fi
        if [ -n "$BACKEND2_IP" ]; then
            print_success "Backend2 IP: $BACKEND2_IP"
        fi
    fi
else
    print_warning "Terraform state не найден"
fi

cd "$SCRIPT_DIR"

# Шаг 2: Проверка Ansible inventory
CURRENT_STEP=$((CURRENT_STEP + 1))
print_step $CURRENT_STEP $TOTAL_STEPS "Проверка Ansible inventory"

if [ -f "inventory.yml" ]; then
    print_success "inventory.yml найден"
    
    # Получение IP из inventory если не получили из Terraform
    if [ -z "$HAPROXY_IP" ]; then
        HAPROXY_IP=$(get_host_ip "haproxy")
    fi
    if [ -z "$BACKEND1_IP" ]; then
        BACKEND1_IP=$(get_host_ip "python-backend1")
    fi
    if [ -z "$BACKEND2_IP" ]; then
        BACKEND2_IP=$(get_host_ip "python-backend2")
    fi
    
    print_info "IP адреса:"
    print_info "  HAProxy: $HAPROXY_IP"
    print_info "  Backend1: $BACKEND1_IP"
    print_info "  Backend2: $BACKEND2_IP"
else
    print_error "inventory.yml не найден"
    exit 1
fi

# Шаг 3: Проверка SSH подключения
CURRENT_STEP=$((CURRENT_STEP + 1))
print_step $CURRENT_STEP $TOTAL_STEPS "Проверка SSH подключения к хостам"

ALL_HOSTS_OK=1

if [ -n "$HAPROXY_IP" ]; then
    check_host_connectivity "HAProxy" "$HAPROXY_IP" || ALL_HOSTS_OK=0
fi

if [ -n "$BACKEND1_IP" ]; then
    check_host_connectivity "Backend1" "$BACKEND1_IP" || ALL_HOSTS_OK=0
fi

if [ -n "$BACKEND2_IP" ]; then
    check_host_connectivity "Backend2" "$BACKEND2_IP" || ALL_HOSTS_OK=0
fi

if [ $ALL_HOSTS_OK -eq 0 ]; then
    print_warning "Некоторые хосты недоступны. Продолжаем проверку..."
fi

# Шаг 4: Проверка сервисов через Ansible
CURRENT_STEP=$((CURRENT_STEP + 1))
print_step $CURRENT_STEP $TOTAL_STEP "Проверка сервисов на хостах"

print_info "Проверка сервисов через Ansible..."

# Проверка HAProxy
if ansible haproxy_servers -m shell -a "systemctl is-active haproxy" -i inventory.yml 2>/dev/null | grep -q "active"; then
    print_success "HAProxy сервис работает"
    HAPROXY_ACTIVE=1
else
    print_error "HAProxy сервис не работает"
    HAPROXY_ACTIVE=0
fi

# Проверка Flask приложений
BACKEND1_ACTIVE=0
BACKEND2_ACTIVE=0

if ansible python-backend1 -m shell -a "systemctl is-active flask-app" -i inventory.yml 2>/dev/null | grep -q "active"; then
    print_success "Flask app на Backend1 работает"
    BACKEND1_ACTIVE=1
else
    print_error "Flask app на Backend1 не работает"
fi

if ansible python-backend2 -m shell -a "systemctl is-active flask-app" -i inventory.yml 2>/dev/null | grep -q "active"; then
    print_success "Flask app на Backend2 работает"
    BACKEND2_ACTIVE=1
else
    print_error "Flask app на Backend2 не работает"
fi

# Шаг 5: Проверка Flask приложений напрямую
CURRENT_STEP=$((CURRENT_STEP + 1))
print_step $CURRENT_STEP $TOTAL_STEPS "Проверка Flask приложений (прямое подключение)"

if [ -n "$BACKEND1_IP" ] && [ $BACKEND1_ACTIVE -eq 1 ]; then
    print_info "Проверка Backend1 на http://$BACKEND1_IP:8000"
    if check_http "http://$BACKEND1_IP:8000" 200; then
        print_success "Backend1 отвечает на порту 8000"
        CONTENT1=$(get_http_content "http://$BACKEND1_IP:8000")
        if echo "$CONTENT1" | grep -qi "flask\|html\|welcome"; then
            print_success "Backend1 возвращает контент"
            echo "  Содержимое (первые 100 символов): $(echo "$CONTENT1" | head -c 100)..."
        fi
    else
        print_warning "Backend1 не отвечает на порту 8000 (может быть заблокирован firewall)"
    fi
fi

if [ -n "$BACKEND2_IP" ] && [ $BACKEND2_ACTIVE -eq 1 ]; then
    print_info "Проверка Backend2 на http://$BACKEND2_IP:8000"
    if check_http "http://$BACKEND2_IP:8000" 200; then
        print_success "Backend2 отвечает на порту 8000"
        CONTENT2=$(get_http_content "http://$BACKEND2_IP:8000")
        if echo "$CONTENT2" | grep -qi "flask\|html\|welcome"; then
            print_success "Backend2 возвращает контент"
            echo "  Содержимое (первые 100 символов): $(echo "$CONTENT2" | head -c 100)..."
        fi
    else
        print_warning "Backend2 не отвечает на порту 8000 (может быть заблокирован firewall)"
    fi
fi

# Шаг 6: Проверка HAProxy
CURRENT_STEP=$((CURRENT_STEP + 1))
print_step $CURRENT_STEP $TOTAL_STEPS "Проверка HAProxy"

if [ -n "$HAPROXY_IP" ] && [ $HAPROXY_ACTIVE -eq 1 ]; then
    print_info "Проверка HAProxy на http://$HAPROXY_IP"
    
    # Проверка HTTP
    if check_http "http://$HAPROXY_IP" 200; then
        print_success "HAProxy отвечает на HTTP запросы"
        
        # Получение контента через HAProxy
        HAPROXY_CONTENT=$(get_http_content "http://$HAPROXY_IP")
        if [ -n "$HAPROXY_CONTENT" ]; then
            print_success "HAProxy возвращает контент от backend серверов"
            echo "  Содержимое (первые 100 символов): $(echo "$HAPROXY_CONTENT" | head -c 100)..."
        fi
    else
        print_error "HAProxy не отвечает на HTTP запросы"
    fi
    
    # Проверка статистики HAProxy
    print_info "Проверка статистики HAProxy на http://$HAPROXY_IP:8404/stats"
    if check_http "http://$HAPROXY_IP:8404/stats" 200; then
        print_success "Страница статистики HAProxy доступна"
        print_info "Откройте в браузере: http://$HAPROXY_IP:8404/stats"
    else
        print_warning "Страница статистики недоступна (может требовать аутентификации)"
    fi
else
    print_warning "HAProxy недоступен для проверки"
fi

# Шаг 7: Проверка балансировки нагрузки
CURRENT_STEP=$((CURRENT_STEP + 1))
print_step $CURRENT_STEP $TOTAL_STEPS "Проверка балансировки нагрузки"

if [ -n "$HAPROXY_IP" ] && [ $HAPROXY_ACTIVE -eq 1 ] && [ $BACKEND1_ACTIVE -eq 1 ] && [ $BACKEND2_ACTIVE -eq 1 ]; then
    print_info "Выполняю 10 запросов через HAProxy для проверки балансировки..."
    
    BACKEND1_COUNT=0
    BACKEND2_COUNT=0
    OTHER_COUNT=0
    
    for i in {1..10}; do
        RESPONSE=$(curl -s --connect-timeout 3 "http://$HAPROXY_IP" 2>/dev/null || echo "")
        # Проверяем, какой backend ответил (можно по заголовкам или содержимому)
        # В данном случае просто считаем успешные ответы
        if [ -n "$RESPONSE" ]; then
            if echo "$RESPONSE" | grep -q "backend1\|python-backend1"; then
                BACKEND1_COUNT=$((BACKEND1_COUNT + 1))
            elif echo "$RESPONSE" | grep -q "backend2\|python-backend2"; then
                BACKEND2_COUNT=$((BACKEND2_COUNT + 1))
            else
                OTHER_COUNT=$((OTHER_COUNT + 1))
            fi
        fi
        sleep 0.5
    done
    
    print_info "Результаты балансировки:"
    echo "  Backend1: $BACKEND1_COUNT запросов"
    echo "  Backend2: $BACKEND2_COUNT запросов"
    echo "  Другие: $OTHER_COUNT запросов"
    
    if [ $BACKEND1_COUNT -gt 0 ] && [ $BACKEND2_COUNT -gt 0 ]; then
        print_success "Балансировка работает! Запросы распределяются между серверами"
    elif [ $((BACKEND1_COUNT + BACKEND2_COUNT)) -gt 0 ]; then
        print_warning "Балансировка работает, но запросы идут только на один сервер"
    else
        print_error "Балансировка не работает"
    fi
else
    print_warning "Не удалось проверить балансировку (не все сервисы активны)"
fi

# Шаг 8: Проверка подключения к MySQL
CURRENT_STEP=$((CURRENT_STEP + 1))
print_step $CURRENT_STEP $TOTAL_STEPS "Проверка подключения к MySQL"

MYSQL_HOST=$(grep "mysql_host:" group_vars/backend_servers.yml 2>/dev/null | cut -d'"' -f2 || echo "")

if [ -n "$MYSQL_HOST" ]; then
    print_info "MySQL host: $MYSQL_HOST"
    
    # Проверка подключения с backend сервера
    if ansible python-backend1 -m shell -a "nc -zv $MYSQL_HOST 3306" -i inventory.yml 2>/dev/null | grep -q "succeeded\|open"; then
        print_success "Подключение к MySQL возможно с Backend1"
    else
        print_warning "Не удалось подключиться к MySQL с Backend1"
    fi
    
    # Проверка подключения через Flask приложение
    if [ -n "$BACKEND1_IP" ] && [ $BACKEND1_ACTIVE -eq 1 ]; then
        print_info "Проверка подключения Flask к MySQL через Backend1..."
        # Можно проверить логи Flask приложения
        DB_CHECK=$(ansible python-backend1 -m shell -a "journalctl -u flask-app -n 20 --no-pager | grep -i 'mysql\|database\|connected\|error'" -i inventory.yml 2>/dev/null || echo "")
        if echo "$DB_CHECK" | grep -qi "error\|failed\|cannot"; then
            print_warning "Возможны проблемы с подключением к MySQL (проверьте логи)"
        else
            print_success "Нет явных ошибок подключения к MySQL в логах"
        fi
    fi
else
    print_warning "MySQL host не указан в конфигурации"
fi

# Шаг 9: Проверка конфигурации HAProxy
CURRENT_STEP=$((CURRENT_STEP + 1))
print_step $CURRENT_STEP $TOTAL_STEPS "Проверка конфигурации HAProxy"

if [ $HAPROXY_ACTIVE -eq 1 ]; then
    if ansible haproxy_servers -m shell -a "/usr/sbin/haproxy -f /etc/haproxy/haproxy.cfg -c" -i inventory.yml 2>/dev/null | grep -q "valid\|Configuration file is valid"; then
        print_success "Конфигурация HAProxy валидна"
    else
        print_error "Конфигурация HAProxy содержит ошибки"
        ansible haproxy_servers -m shell -a "/usr/sbin/haproxy -f /etc/haproxy/haproxy.cfg -c" -i inventory.yml 2>&1 | tail -5
    fi
fi

# Шаг 10: Итоговый отчет
CURRENT_STEP=$((CURRENT_STEP + 1))
print_step $CURRENT_STEP $TOTAL_STEPS "Итоговый отчет"

print_header "ИТОГОВЫЙ ОТЧЕТ"

echo ""
echo "Статус компонентов:"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if [ $HAPROXY_ACTIVE -eq 1 ]; then
    echo -e "${GREEN}✓${NC} HAProxy: Работает"
    if [ -n "$HAPROXY_IP" ]; then
        echo "  URL: http://$HAPROXY_IP"
        echo "  Статистика: http://$HAPROXY_IP:8404/stats"
    fi
else
    echo -e "${RED}✗${NC} HAProxy: Не работает"
fi

if [ $BACKEND1_ACTIVE -eq 1 ]; then
    echo -e "${GREEN}✓${NC} Backend1 (Flask): Работает"
    if [ -n "$BACKEND1_IP" ]; then
        echo "  Прямой доступ: http://$BACKEND1_IP:8000"
    fi
else
    echo -e "${RED}✗${NC} Backend1 (Flask): Не работает"
fi

if [ $BACKEND2_ACTIVE -eq 1 ]; then
    echo -e "${GREEN}✓${NC} Backend2 (Flask): Работает"
    if [ -n "$BACKEND2_IP" ]; then
        echo "  Прямой доступ: http://$BACKEND2_IP:8000"
    fi
else
    echo -e "${RED}✗${NC} Backend2 (Flask): Не работает"
fi

echo ""
echo "Полезные команды:"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "Проверка статуса сервисов:"
echo "  ansible all -m shell -a 'systemctl status haproxy flask-app' -i inventory.yml"
echo ""
echo "Просмотр логов Flask:"
echo "  ansible backend_servers -m shell -a 'journalctl -u flask-app -n 50' -i inventory.yml"
echo ""
echo "Просмотр логов HAProxy:"
echo "  ansible haproxy_servers -m shell -a 'journalctl -u haproxy -n 50' -i inventory.yml"
echo ""
echo "Тестирование балансировки:"
echo "  for i in {1..10}; do curl -s http://$HAPROXY_IP | head -20; echo '---'; done"
echo ""
echo "Проверка статистики HAProxy:"
echo "  curl http://$HAPROXY_IP:8404/stats"
echo ""

# Подсчет успешных проверок
SUCCESS_COUNT=0
TOTAL_COUNT=3

[ $HAPROXY_ACTIVE -eq 1 ] && SUCCESS_COUNT=$((SUCCESS_COUNT + 1))
[ $BACKEND1_ACTIVE -eq 1 ] && SUCCESS_COUNT=$((SUCCESS_COUNT + 1))
[ $BACKEND2_ACTIVE -eq 1 ] && SUCCESS_COUNT=$((SUCCESS_COUNT + 1))

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo -e "Результат: ${SUCCESS_COUNT}/${TOTAL_COUNT} основных сервисов работают"

if [ $SUCCESS_COUNT -eq $TOTAL_COUNT ]; then
    print_success "Все сервисы работают! Инфраструктура готова к использованию."
    exit 0
else
    print_warning "Некоторые сервисы не работают. Проверьте логи выше."
    exit 1
fi

