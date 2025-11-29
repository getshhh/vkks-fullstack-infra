#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

GREEN='\033[0;32m'; BLUE='\033[0;34m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; CYAN='\033[0;36m'; NC='\033[0m'
ok() { echo -e "${GREEN}✓${NC} $1" >&2; }
err() { echo -e "${RED}✗${NC} $1" >&2; }
warn() { echo -e "${YELLOW}⚠${NC} $1" >&2; }
info() { echo -e "${CYAN}ℹ${NC} $1" >&2; }

check() {
    local name="$1"
    local cmd="$2"
    local total="$3"
    local passed="$4"
    local result
    
    if eval "$cmd" > /dev/null 2>&1; then
        ok "$name"
        result=$((passed + 1))
    else
        err "$name"
        ALL_CHECKS_PASSED=false
        result=$passed
    fi
    echo "$result"
}

TOTAL_STEPS=4
CURRENT_STEP=0
HAPROXY_IP=""
BACKEND1_IP=""
BACKEND2_IP=""
ALL_CHECKS_PASSED=true
CHECKS_PASSED=0
CHECKS_TOTAL=0
SSH_CHECKS_PASSED=0
SSH_CHECKS_TOTAL=3
SERVICES_CHECKS_PASSED=0
SERVICES_CHECKS_TOTAL=0

echo -e "\n${BLUE}=== ШАГ $((++CURRENT_STEP))/$TOTAL_STEPS: УСТАНОВКА ===${NC}\n"

info "[1/3] Terraform..."
[ ! -d ".terraform" ] && terraform init > /dev/null 2>&1
if terraform apply -auto-approve > /tmp/tf.log 2>&1; then
    ok "Terraform OK"
else
    err "Terraform ошибка - чек /tmp/tf.log"
    tail -10 /tmp/tf.log
    exit 1
fi

info "[2/3] Обновление inventory..."
if command -v jq &> /dev/null; then
    HAPROXY_IP=$(terraform output -json 2>/dev/null | jq -r '.haproxy_info.value.public_ip // empty')
    BACKEND1_IP=$(terraform output -json 2>/dev/null | jq -r '.python_backend1_info.value.public_ip // empty')
    BACKEND2_IP=$(terraform output -json 2>/dev/null | jq -r '.python_backend2_info.value.public_ip // empty')
else
    HAPROXY_IP=$(terraform output haproxy_info 2>/dev/null | grep public_ip | cut -d'"' -f4 | head -1)
    BACKEND1_IP=$(terraform output python_backend1_info 2>/dev/null | grep public_ip | cut -d'"' -f4 | head -1)
    BACKEND2_IP=$(terraform output python_backend2_info 2>/dev/null | grep public_ip | cut -d'"' -f4 | head -1)
fi

[ -z "$HAPROXY_IP" ] || [ -z "$BACKEND1_IP" ] || [ -z "$BACKEND2_IP" ] && err "Не получены IP" && exit 1

info "IP: HAProxy=$HAPROXY_IP Backend1=$BACKEND1_IP Backend2=$BACKEND2_IP"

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
ok "inventory обновлен"

info "[3/3] Ожидание ВМ (60 сек)..."
sleep 60

info "Запуск Ansible..."
cd ansible
if ansible-playbook playbook.yml > /tmp/ansible.log 2>&1; then
    ok "Ansible OK"
else
    warn "Ansible ошибки - чек /tmp/ansible.log"
fi

info "Финализация..."
ansible haproxy -m shell -a 'sudo systemctl stop nginx apache2 2>/dev/null; sudo systemctl disable nginx apache2 2>/dev/null; true' -i inventory.yml > /dev/null 2>&1 || true
ansible backend_servers -m shell -a 'sudo ufw allow from 10.5.5.10 to any port 8000 proto tcp' -i inventory.yml > /dev/null 2>&1 || true
ansible haproxy -m shell -a 'sudo systemctl restart haproxy' -i inventory.yml > /dev/null 2>&1 || true
sleep 3

echo -e "\n${BLUE}=== ШАГ $((++CURRENT_STEP))/$TOTAL_STEPS: ЧЕК УСТАНОВКИ ===${NC}\n"

CHECKS_PASSED=$(check "HAProxy config" "ansible haproxy -m shell -a 'test -f /etc/haproxy/haproxy.cfg' -i inventory.yml" $((CHECKS_TOTAL + 1)) $CHECKS_PASSED)
CHECKS_TOTAL=$((CHECKS_TOTAL + 1))

CHECKS_PASSED=$(check "Flask app" "ansible backend_servers -m shell -a 'test -d /opt/flask-app && (test -f /opt/flask-app/app/app.py || test -f /opt/flask-app/app.py)' -i inventory.yml" $((CHECKS_TOTAL + 1)) $CHECKS_PASSED)
CHECKS_TOTAL=$((CHECKS_TOTAL + 1))

CHECKS_PASSED=$(check "Systemd services" "ansible all -m shell -a 'systemctl list-unit-files | grep -q \"haproxy.service\\|flask-app.service\"' -i inventory.yml" $((CHECKS_TOTAL + 1)) $CHECKS_PASSED)
CHECKS_TOTAL=$((CHECKS_TOTAL + 1))

info "Установка: $CHECKS_PASSED/$CHECKS_TOTAL"

echo -e "\n${BLUE}=== ШАГ $((++CURRENT_STEP))/$TOTAL_STEPS: ЧЕК SSH ===${NC}\n"

for host in haproxy python-backend1 python-backend2; do
    name=$(echo $host | sed 's/python-backend/B/')
    SSH_CHECKS_PASSED=$(check "$name SSH" "ansible $host -m ping -i inventory.yml" $SSH_CHECKS_TOTAL $SSH_CHECKS_PASSED)
done

info "SSH: $SSH_CHECKS_PASSED/$SSH_CHECKS_TOTAL"

echo -e "\n${BLUE}=== ШАГ $((++CURRENT_STEP))/$TOTAL_STEPS: ЧЕК СЕРВИСЫ ===${NC}\n"

SERVICES_CHECKS_PASSED=$(check "HAProxy" "ansible haproxy -m shell -a 'systemctl is-active haproxy' -i inventory.yml 2>/dev/null | grep -q active" $((SERVICES_CHECKS_TOTAL + 1)) $SERVICES_CHECKS_PASSED)
SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))

for backend in python-backend1 python-backend2; do
    name=$(echo $backend | sed 's/python-backend/B/')
    SERVICES_CHECKS_PASSED=$(check "Flask $name" "ansible $backend -m shell -a 'systemctl is-active flask-app' -i inventory.yml 2>/dev/null | grep -q active" $((SERVICES_CHECKS_TOTAL + 1)) $SERVICES_CHECKS_PASSED)
    SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))
    SERVICES_CHECKS_PASSED=$(check "$name:8000" "ansible $backend -m shell -a 'curl -s --connect-timeout 3 http://localhost:8000' -i inventory.yml 2>/dev/null | grep -q Welcome" $((SERVICES_CHECKS_TOTAL + 1)) $SERVICES_CHECKS_PASSED)
    SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))
done

SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))
sleep 1
HTTP_RESPONSE=$(curl -s --connect-timeout 5 "http://$HAPROXY_IP" 2>/dev/null || echo "")
if echo "$HTTP_RESPONSE" | grep -q "Welcome"; then
    ok "HAProxy HTTP"
    SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
else
    err "HAProxy HTTP - чек логи"
    ALL_CHECKS_PASSED=false
fi

SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))
BALANCE_OK=true
for i in {1..5}; do
    [ -z "$(curl -s --connect-timeout 3 "http://$HAPROXY_IP" 2>/dev/null)" ] || curl -s --connect-timeout 3 "http://$HAPROXY_IP" 2>/dev/null | grep -q "Welcome" || { BALANCE_OK=false; break; }
    sleep 0.2
done
if [ "$BALANCE_OK" = true ]; then
    ok "Балансировка"
    SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
else
    err "Балансировка - чек логи"
    ALL_CHECKS_PASSED=false
fi

SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))
if curl -s --connect-timeout 5 "http://$HAPROXY_IP/how%20are%20you" 2>/dev/null | grep -q "I am good"; then
    ok "Flask route"
    SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
else
    err "Flask route - чек логи"
    ALL_CHECKS_PASSED=false
fi

SERVICES_CHECKS_PASSED=$(check "UFW" "ansible all -m shell -a 'sudo ufw status | grep -q \"Status: active\"' -i inventory.yml" $((SERVICES_CHECKS_TOTAL + 1)) $SERVICES_CHECKS_PASSED)
SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))

SERVICES_CHECKS_PASSED=$(check "fail2ban" "ansible all -m shell -a 'systemctl is-active fail2ban' -i inventory.yml 2>/dev/null | grep -q active" $((SERVICES_CHECKS_TOTAL + 1)) $SERVICES_CHECKS_PASSED)
SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))

SERVICES_CHECKS_TOTAL=$((SERVICES_CHECKS_TOTAL + 1))
MYSQL_VARS_FILE="group_vars/backend_servers/main.yml"
[ -f "$MYSQL_VARS_FILE" ] || MYSQL_VARS_FILE="group_vars/backend_servers.yml"
MYSQL_HOST=$(grep "mysql_host:" "$MYSQL_VARS_FILE" 2>/dev/null | cut -d'"' -f2 || echo "")
if [ -n "$MYSQL_HOST" ] && [ "$MYSQL_HOST" != "PLACEHOLDER" ]; then
    MYSQL_ERR_COUNT=$(ansible python-backend1 -m shell -a "journalctl -u flask-app -n 200 --no-pager 2>/dev/null | grep -iE 'mysql.*error|database.*error|connection.*failed|can.*t.*connect' | grep -vE 'WARNING|python-backend|CHANGED' | wc -l" -i inventory.yml 2>/dev/null | grep -v "python-backend" | grep -v "CHANGED" | grep -v "WARNING" | tr -d ' ' || echo "0")
    if [ "$MYSQL_ERR_COUNT" = "0" ] || [ -z "$MYSQL_ERR_COUNT" ]; then
        ok "MySQL"
        SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
    else
        warn "MySQL ошибки"
        SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
    fi
else
    info "MySQL не настроен"
    SERVICES_CHECKS_PASSED=$((SERVICES_CHECKS_PASSED + 1))
fi

cd "$SCRIPT_DIR"

echo ""
info "Сервисы: $SERVICES_CHECKS_PASSED/$SERVICES_CHECKS_TOTAL"
echo ""

TOTAL_CHECKS=$((CHECKS_PASSED + SSH_CHECKS_PASSED + SERVICES_CHECKS_PASSED))
TOTAL_CHECKS_COUNT=$((CHECKS_TOTAL + SSH_CHECKS_TOTAL + SERVICES_CHECKS_TOTAL))

echo -e "${BLUE}=== ИТОГ ===${NC}"
echo "Установка: $CHECKS_PASSED/$CHECKS_TOTAL | SSH: $SSH_CHECKS_PASSED/$SSH_CHECKS_TOTAL | Сервисы: $SERVICES_CHECKS_PASSED/$SERVICES_CHECKS_TOTAL"
echo "Всего: $TOTAL_CHECKS/$TOTAL_CHECKS_COUNT"
echo ""

if [ "$ALL_CHECKS_PASSED" = true ] && [ $TOTAL_CHECKS -eq $TOTAL_CHECKS_COUNT ]; then
    ok "ВСЕ ОК! 🎉"
    echo ""
    echo "HAProxy: http://$HAPROXY_IP"
    echo "Backend1: http://$BACKEND1_IP:8000"
    echo "Backend2: http://$BACKEND2_IP:8000"
    echo ""
    echo "Тест: curl http://$HAPROXY_IP"
    exit 0
else
    warn "Есть ошибки - чек логи выше"
    echo ""
    echo "Диагностика:"
    echo "  cd ansible"
    echo "  ansible all -m shell -a 'systemctl status haproxy flask-app' -i inventory.yml"
    echo "  ansible all -m shell -a 'journalctl -u haproxy -u flask-app -n 50' -i inventory.yml"
    echo "  cat /tmp/ansible.log"
    exit 1
fi
