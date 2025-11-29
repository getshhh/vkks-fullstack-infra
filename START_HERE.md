# 🚀 ИНСТРУКЦИЯ ПО ЗАПУСКУ С НУЛЯ

## ⚠️ ВАЖНО: Перед запуском

Если у вас уже есть созданные ресурсы и вы хотите начать с нуля:
```bash
# Удалить существующие ресурсы
terraform destroy

# Или удалить только state (если ресурсы уже удалены)
rm -f terraform.tfstate terraform.tfstate.backup
```

## Шаг 1: Запуск Terraform

```bash
# Инициализация Terraform
terraform init

# Просмотр плана
terraform plan

# Применение конфигурации
terraform apply
```

После выполнения вы получите:
- 3 виртуальные машины (HAProxy, Backend1, Backend2)
- Security Groups
- Floating IP адреса

**Важно:** После создания ВМ обновите `ansible/inventory.yml` с правильными IP адресами:
```bash
cd ansible
./update-inventory-from-terraform.sh
```

## Шаг 2: Запуск Ansible

```bash
cd ansible

# Проверка подключения к хостам
ansible all -m ping -i inventory.yml

# Запуск полного playbook
ansible-playbook playbook.yml
```

## Шаг 3: Проверка работы

```bash
# Полная проверка
cd ansible
./full-verification.sh

# Или вручную
curl http://<HAProxy_IP>
curl "http://<HAProxy_IP>/how%20are%20you"
```

## 📋 Структура проекта

```
vkks-3vm/
├── main.tf              # Определение ВМ
├── secgroup.tf          # Security Groups
├── database.tf          # MySQL конфигурация
├── network.tf           # Сеть
├── variables.tf         # Переменные
├── terraform.tfvars     # Значения переменных
└── ansible/
    ├── playbook.yml     # Основной playbook
    ├── inventory.yml    # Инвентарь серверов
    └── roles/           # Ansible роли
```

## ⚙️ Настройка перед запуском

1. **Проверьте terraform.tfvars:**
   - Укажите правильные credentials для VKCS
   - Укажите путь к SSH ключу

2. **Проверьте ansible/inventory.yml:**
   - IP адреса обновятся автоматически после terraform apply
   - Или обновите вручную из terraform output

3. **Vault файлы:**
   - `ansible/group_vars/backend_servers/vault.yml` - пароль MySQL
   - `ansible/group_vars/haproxy_servers/vault.yml` - пароль статистики HAProxy
   - Сейчас в открытом виде для удобства

## 🎯 Быстрый старт

```bash
# 1. Terraform
terraform init
terraform apply

# 2. Обновить inventory
cd ansible
./update-inventory-from-terraform.sh

# 3. Ansible
ansible-playbook playbook.yml

# 4. Проверка
./full-verification.sh
```

