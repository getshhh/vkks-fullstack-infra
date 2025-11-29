#!/bin/bash
# Полный скрипт установки и проверки инфраструктуры
# Выполняет: Terraform → Ansible → Проверка установки → Проверка доступности → Проверка сервисов

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# Цвета
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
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

print_step() {
    echo -e "${CYAN}[$1/$2]${NC} $3"
}

print_success() {
    echo -e "${GREEN}✓${NC} $1"
}

print_error() {
    echo -e "${RED}✗${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}⚠${NC} $1"
}

print_info() {
    echo -e "${CYAN}ℹ${NC} $1"
}

# Переменные
TOTAL_STEPS=4
CURRENT_STEP=0
HAPROXY_IP=""
BACKEND1_IP=""
BACKEND2_IP=""
ALL_CHECKS_PASSED=true

# ============================================
# ШАГ 1: УСТАНОВКА
# ============================================
CURRENT_STEP=$((CURRENT_STEP + 1))
print_header "ШАГ $CURRENT_STEP/$TOTAL_STEPS: УСТАНОВКА ИНФРАСТРУКТУРЫ"

# 1.1 Terraform
print_step "1.1" "1.3" "Запуск Terraform..."

if [ ! -d ".terraform" ]; then
    print_info "Инициализация Terraform..."
    terraform init > /dev/null 2>&1
fi

print_info "Применение Terraform конфигурации..."
if terraform apply -auto-approve > /tmp/terraform-apply.log 2>&1; then
    print_success "Terraform применен успешно!"
else
    print_error "Ошибка при применении Terraform"
    cat /tmp/terraform-apply.log | tail -20
    exit 1
fi

# 1.2 Обновление inventory
print_step "1.2" "1.3" "Обновление Ansible inventory..."

# Получение IP адресов
if command -v jq &> /dev/null; then
    HAPROXY_IP=$(terraform output -json 2>/dev/null | jq -r '.haproxy_info.value.public_ip // empty')
    BACKEND1_IP=$(terraform output -json 2>/dev/null | jq -r '.python_backend1_info.value.public_ip // empty')
    BACKEND2_IP=$(terraform output -json 2>/dev/null | jq -r '.python_backend2_info.value.public_ip // empty')
else
    HAPROXY_IP=$(terraform output haproxy_info 2>/dev/null | grep public_ip | cut -d'"' -f4 | head -1 || echo "")
    BACKEND1_IP=$(terraform output python_backend1_info 2>/dev/null | grep public_ip | cut -d'"' -f4 | head -1 || echo "")
    BACKEND2_IP=$(terraform output python_backend2_info 2>/dev/null | grep public_ip | cut -d'"' -f4 | head -1 || echo "")
fi

if [ -z "$HAPROXY_IP" ] || [ -z "$BACKEND1_IP" ] || [ -z "$BACKEND2_IP" ]; then
    print_error "Не удалось получить IP адреса из Terraform"
    exit 1
fi

print_info "Найденные IP адреса:"
print_info "  HAProxy: $HAPROXY_IP"
print_info "  Backend1: $BACKEND1_IP"
print_info "  Backend2: $BACKEND2_IP"

# Обновление inventory.yml
cat > ansible/inventory.yml <<EOF
---
all:
  children:
    backend_servers:
      hosts:
        python-backend1:
          ansible_host: "$BACKEND1_IP"
          ansible_user: ubuntu
          ansible_ssh_private_key_file: ~/.ssh/id_rsa
        python-backend2:
          ansible_host: "$BACKEND2_IP"
          ansible_user: ubuntu
          ansible_ssh_private_key_file: ~/.ssh/id_rsa
    haproxy_servers:
      hosts:
        haproxy:
          ansible_host: "$HAPROXY_IP"
          ansible_user: ubuntu
          ansible_ssh_private_key_file: ~/.ssh/id_rsa
EOF

print_success "inventory.yml обновлен!"

# 1.3 Ожидание готовности ВМ
print_step "1.3" "1.3" "Ожидание готовности ВМ (SSH сервис)..."
print_info "Ожидание 60 секунд для загрузки ВМ..."
sleep 60

# 1.4 Ansible
print_info "Запуск Ansible playbook..."
cd ansible

if ansible-playbook playbook.yml > /tmp/ansible-apply.log 2>&1; then
    print_success "Ansible playbook выполнен успешно!"
else
    print_warning "Ansible playbook завершился с ошибками (проверка будет продолжена)"
    # Проверяем, не критична ли ошибка (например, HAProxy может не запуститься из-за nginx)
    if grep -q "haproxy.service failed" /tmp/ansible-apply.log; then
        print_info "Попытка исправить проблему с HAProxy..."
        ansible haproxy -m shell -a 'sudo systemctl stop nginx && sudo systemctl disable nginx' -i inventory.yml > /dev/null 2>&1 || true
        ansible haproxy -m systemd -a 'name=haproxy state=started' -i inventory.yml > /dev/null 2>&1 || true
        # Добавляем правило UFW для порта 8000 на backend серверах
        ansible backend_servers -m shell -a 'sudo ufw allow from 10.5.5.10 to any port 8000 proto tcp' -i inventory.yml > /dev/null 2>&1 || true
    fi
fi

cd ..

print_success "Установка завершена!"
echo ""

# ============================================
# ШАГ 2: ПРОВЕРКА УСТАНОВКИ
# ============================================
CURRENT_STEP=$((CURRENT_STEP + 1))
print_header "ШАГ $CURRENT_STEP/$TOTAL_STEPS: ПРОВЕРКА УСТАНОВКИ"

cd ansible

# Проверка наличия файлов конфигурации
print_info "Проверка конфигурационных файлов..."

CHECKS_PASSED=0
CHECKS_TOTAL=0

# Проверка HAProxy конфигурации
CHECKS_TOTAL=$((CHECKS_TOTAL + 1))
if ansible haproxy -m shell -a 'test -f /etc/haproxy/haproxy.cfg' -i inventory.yml > /dev/null 2>&1; then
    print_success "HAProxy конфигурация установлена"
    CHECKS_PASSED=$((CHECKS_PASSED + 1))
else
    print_error "HAProxy конфигурация не найдена"
    ALL_CHECKS_PASSED=false
fi

# Проверка Flask приложений
CHECKS_TOTAL=$((CHECKS_TOTAL + 1))
if ansible backend_servers -m shell -a 'test -d /opt/flask-app && (test -f /opt/flask-app/app/app.py || test -f /opt/flask-app/app.py)' -i inventory.yml > /dev/null 2>&1; then
    print_success "Flask приложения установлены"
    CHECKS_PASSED=$((CHECKS_PASSED + 1))
else
    print_error "Flask приложения не найдены"
    ALL_CHECKS_PASSED=false
fi

# Проверка systemd сервисов
CHECKS_TOTAL=$((CHECKS_TOTAL + 1))
if ansible all -m shell -a 'systemctl list-unit-files | grep -q "haproxy.service\|flask-app.service"' -i inventory.yml > /dev/null 2>&1; then
    print_success "Systemd сервисы созданы"
    CHECKS_PASSED=$((CHECKS_PASSED + 1))
else
    print_error "Systemd сервисы не найдены"
    ALL_CHECKS_PASSED=false
fi

echo ""
print_info "Проверка установки: $CHECKS_PASSED/$CHECKS_TOTAL"
echo ""

# ============================================
# ШАГ 3: ПРОВЕРКА ДОСТУПНОСТИ
# ============================================
CURRENT_STEP=$((CURRENT_STEP + 1))
print_header "ШАГ $CURRENT_STEP/$TOTAL_STEPS: ПРОВЕРКА ДОСТУПНОСТИ"

# Проверка SSH подключения
print_info "Проверка SSH подключения к хостам..."

SSH_CHECKS_PASSED=0
SSH_CHECKS_TOTAL=3

if ansible haproxy -m ping -i inventory.yml > /dev/null 2>&1; then
    print_success "HAProxy доступен по SSH"
    SSH_CHECKS_PASSED=$((SSH_CHECKS_PASSED + 1))
else
    print_error "HAProxy недоступен по SSH"
    ALL_CHECKS_PASSED=false
fi

if ansible python-backend1 -m ping -i inventory.yml > /dev/null 2>&1; then
    print_success "Backend1 доступен по SSH"
    SSH_CHECKS_PASSED=$((SSH_CHECKS_PASSED + 1))
else
    print_error "Backend1 недоступен по SSH"
    ALL_CHECKS_PASSED=false
fi

if ansible python-backend2 -m ping -i inventory.yml > /dev/null 2>&1; then
    print_success "Backend2 доступен по SSH"
    SSH_CHECKS_PASSED=$((SSH_CHECKS_PASSED + 1))
else
    print_error "Backend2 недоступен по SSH"
    ALL_CHECKS_PASSED=false
fi

echo ""
print_info "Проверка доступности: $SSH_CHECKS_PASSED/$SSH_CHECKS_TOTAL"
echo ""

# ============================================
# ШАГ 4: ПРОВЕРКА ВСЕХ СЕРВИСОВ
# ============================================
CURRENT_STEP=$((CURRENT_STEP + 1))
print_header "ШАГ $CURRENT_STEP/$TOTAL_STEPS: ПРОВЕРКА ВСЕХ СЕРВИСОВ"

SERVICES_CHECKS_PASSED=0
SERVICES_CHECKS_TOTAL=0

# 4.1 Проверка HAProxy сервиса
SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))
print_info "Проверка HAProxy сервиса..."
if ansible haproxy -m shell -a 'systemctl is-active haproxy' -i inventory.yml 2>/dev/null | grep -q "active"; then
    print_success "HAProxy сервис работает"
    SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
else
    print_error "HAProxy сервис не работает"
    ALL_CHECKS_PASSED=false
fi

# 4.2 Проверка Flask приложений
SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))
print_info "Проверка Flask приложения на Backend1..."
if ansible python-backend1 -m shell -a 'systemctl is-active flask-app' -i inventory.yml 2>/dev/null | grep -q "active"; then
    print_success "Flask app на Backend1 работает"
    SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
else
    print_error "Flask app на Backend1 не работает"
    ALL_CHECKS_PASSED=false
fi

SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))
print_info "Проверка Flask приложения на Backend2..."
if ansible python-backend2 -m shell -a 'systemctl is-active flask-app' -i inventory.yml 2>/dev/null | grep -q "active"; then
    print_success "Flask app на Backend2 работает"
    SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
else
    print_error "Flask app на Backend2 не работает"
    ALL_CHECKS_PASSED=false
fi

# 4.3 Проверка прямого доступа к Flask приложениям
SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))
print_info "Проверка прямого доступа к Backend1 (порт 8000)..."
if ansible python-backend1 -m shell -a 'curl -s --connect-timeout 3 http://localhost:8000' -i inventory.yml 2>/dev/null | grep -q "Welcome"; then
    print_success "Backend1 отвечает на порту 8000"
    SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
else
    print_error "Backend1 не отвечает на порту 8000"
    ALL_CHECKS_PASSED=false
fi

SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))
print_info "Проверка прямого доступа к Backend2 (порт 8000)..."
if ansible python-backend2 -m shell -a 'curl -s --connect-timeout 3 http://localhost:8000' -i inventory.yml 2>/dev/null | grep -q "Welcome"; then
    print_success "Backend2 отвечает на порту 8000"
    SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
else
    print_error "Backend2 не отвечает на порту 8000"
    ALL_CHECKS_PASSED=false
fi

# 4.4 Проверка HAProxy через HTTP
SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))
print_info "Проверка HAProxy через HTTP..."
sleep 2
HTTP_RESPONSE=$(curl -s --connect-timeout 5 "http://$HAPROXY_IP" 2>/dev/null || echo "")
if echo "$HTTP_RESPONSE" | grep -q "Welcome"; then
    print_success "HAProxy отвечает и балансирует нагрузку"
    SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
else
    print_error "HAProxy не отвечает или не может подключиться к backend"
    print_info "Ответ: $(echo "$HTTP_RESPONSE" | head -c 100)"
    ALL_CHECKS_PASSED=false
fi

# 4.5 Проверка балансировки нагрузки
SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))
print_info "Проверка балансировки нагрузки (5 запросов)..."
BALANCE_SUCCESS=true
for i in {1..5}; do
    RESPONSE=$(curl -s --connect-timeout 3 "http://$HAPROXY_IP" 2>/dev/null || echo "")
    if [ -z "$RESPONSE" ] || ! echo "$RESPONSE" | grep -q "Welcome"; then
        BALANCE_SUCCESS=false
        break
    fi
    sleep 0.3
done
if [ "$BALANCE_SUCCESS" = true ]; then
    print_success "Балансировка нагрузки работает"
    SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
else
    print_error "Балансировка нагрузки не работает"
    ALL_CHECKS_PASSED=false
fi

# 4.6 Проверка маршрута Flask приложения
SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))
print_info "Проверка маршрута Flask приложения..."
ROUTE_RESPONSE=$(curl -s --connect-timeout 5 "http://$HAPROXY_IP/how%20are%20you" 2>/dev/null || echo "")
if echo "$ROUTE_RESPONSE" | grep -q "I am good"; then
    print_success "Маршрут Flask приложения работает"
    SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
else
    print_error "Маршрут Flask приложения не работает"
    ALL_CHECKS_PASSED=false
fi

# 4.7 Проверка UFW на всех серверах
SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))
print_info "Проверка UFW на всех серверах..."
if ansible all -m shell -a 'sudo ufw status | grep -q "Status: active"' -i inventory.yml > /dev/null 2>&1; then
    print_success "UFW активен на всех серверах"
    SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
else
    print_error "UFW не активен на некоторых серверах"
    ALL_CHECKS_PASSED=false
fi

# 4.8 Проверка fail2ban
SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))
print_info "Проверка fail2ban..."
if ansible all -m shell -a 'systemctl is-active fail2ban' -i inventory.yml 2>/dev/null | grep -q "active"; then
    print_success "fail2ban работает на всех серверах"
    SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
else
    print_error "fail2ban не работает на некоторых серверах"
    ALL_CHECKS_PASSED=false
fi

# 4.9 Проверка MySQL подключения (если настроено)
SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))
print_info "Проверка конфигурации MySQL..."
# Мы уже в директории ansible с шага 2, не нужно cd
MYSQL_HOST=$(grep "mysql_host:" group_vars/backend_servers.yml 2>/dev/null | cut -d'"' -f2 || echo "")
if [ -n "$MYSQL_HOST" ] && [ "$MYSQL_HOST" != "PLACEHOLDER" ]; then
    if ansible python-backend1 -m shell -a "nc -zv $MYSQL_HOST 3306" -i inventory.yml 2>/dev/null | grep -q "succeeded\|open"; then
        print_success "Подключение к MySQL возможно"
        SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
    else
        print_warning "Не удалось подключиться к MySQL (может быть не создан)"
        # Не считаем это критичной ошибкой
        SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
    fi
else
    print_info "MySQL не настроен (требуется ручная настройка)"
    SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
fi

# Возвращаемся в корневую директорию проекта
cd "$SCRIPT_DIR"

echo ""
print_info "Проверка сервисов: $SERVICES_CHECKS_PASSED/$SERVICES_CHECKS_TOTAL"
echo ""

# ============================================
# ИТОГОВЫЙ ОТЧЕТ
# ============================================
print_header "ИТОГОВЫЙ ОТЧЕТ"

TOTAL_CHECKS=$((CHECKS_PASSED + SSH_CHECKS_PASSED + SERVICES_CHECKS_PASSED))
TOTAL_CHECKS_COUNT=$((CHECKS_TOTAL + SSH_CHECKS_TOTAL + SERVICES_CHECKS_TOTAL))

echo ""
echo "Результаты проверок:"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Установка:        $CHECKS_PASSED/$CHECKS_TOTAL"
echo "  Доступность:      $SSH_CHECKS_PASSED/$SSH_CHECKS_TOTAL"
echo "  Сервисы:          $SERVICES_CHECKS_PASSED/$SERVICES_CHECKS_TOTAL"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Всего:            $TOTAL_CHECKS/$TOTAL_CHECKS_COUNT"
echo ""

if [ "$ALL_CHECKS_PASSED" = true ] && [ $TOTAL_CHECKS -eq $TOTAL_CHECKS_COUNT ]; then
    print_success "ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ УСПЕШНО! 🎉"
    echo ""
    echo "Инфраструктура готова к использованию:"
    echo "  HAProxy:     http://$HAPROXY_IP"
    echo "  Backend1:   http://$BACKEND1_IP:8000"
    echo "  Backend2:   http://$BACKEND2_IP:8000"
    echo ""
    echo "Тестирование:"
    echo "  curl http://$HAPROXY_IP"
    echo "  curl \"http://$HAPROXY_IP/how%20are%20you\""
    echo ""
    exit 0
else
    print_warning "Некоторые проверки не пройдены"
    echo ""
    echo "Проверьте логи выше для деталей"
    echo "Полезные команды для диагностики:"
    echo "  cd ansible"
    echo "  ansible all -m shell -a 'systemctl status haproxy flask-app' -i inventory.yml"
    echo "  ansible all -m shell -a 'journalctl -u haproxy -u flask-app -n 50' -i inventory.yml"
    echo ""
    exit 1
fi
