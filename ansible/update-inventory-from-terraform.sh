#!/bin/bash
# Скрипт для автоматического обновления inventory.yml из Terraform outputs

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TERRAFORM_DIR="$(dirname "$SCRIPT_DIR")"
INVENTORY_FILE="$SCRIPT_DIR/inventory.yml"

echo "Обновление inventory.yml из Terraform outputs..."

cd "$TERRAFORM_DIR"

# Проверка наличия terraform
if ! command -v terraform &> /dev/null; then
    echo "Ошибка: terraform не найден. Установите Terraform."
    exit 1
fi

# Получение IP адресов из Terraform outputs
HAPROXY_IP=$(terraform output -json haproxy_info 2>/dev/null | grep -o '"public_ip": "[^"]*"' | cut -d'"' -f4 || echo "")
BACKEND1_IP=$(terraform output -json python_backend1_info 2>/dev/null | grep -o '"public_ip": "[^"]*"' | cut -d'"' -f4 || echo "")
BACKEND2_IP=$(terraform output -json python_backend2_info 2>/dev/null | grep -o '"public_ip": "[^"]*"' | cut -d'"' -f4 || echo "")

if [ -z "$HAPROXY_IP" ] || [ -z "$BACKEND1_IP" ] || [ -z "$BACKEND2_IP" ]; then
    echo "Ошибка: Не удалось получить IP адреса из Terraform outputs."
    echo "Убедитесь, что Terraform применен (terraform apply) и outputs доступны."
    exit 1
fi

echo "Найденные IP адреса:"
echo "  HAProxy: $HAPROXY_IP"
echo "  Backend1: $BACKEND1_IP"
echo "  Backend2: $BACKEND2_IP"

# Создание резервной копии
cp "$INVENTORY_FILE" "$INVENTORY_FILE.backup.$(date +%Y%m%d_%H%M%S)"

# Обновление inventory.yml
cat > "$INVENTORY_FILE" <<EOF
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

echo ""
echo "✓ inventory.yml обновлен успешно!"
echo "  Резервная копия сохранена: $INVENTORY_FILE.backup.*"

