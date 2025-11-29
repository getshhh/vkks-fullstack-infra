# 🚀 БЫСТРЫЙ СТАРТ

## Вариант 1: Автоматический запуск (рекомендуется)

```bash
./run-all.sh
```

Этот скрипт выполнит:
1. ✅ Terraform init (если нужно)
2. ✅ Terraform apply
3. ✅ Обновление Ansible inventory
4. ✅ Проверка подключения к хостам
5. ✅ Запуск Ansible playbook

## Вариант 2: Ручной запуск

### Шаг 1: Terraform
```bash
# Инициализация (только первый раз)
terraform init

# Применение конфигурации
terraform apply
```

### Шаг 2: Обновление inventory
```bash
cd ansible
./update-inventory-from-terraform.sh
```

Или обновите вручную из `terraform output`:
```bash
terraform output
```

### Шаг 3: Ansible
```bash
cd ansible

# Проверка подключения
ansible all -m ping -i inventory.yml

# Запуск playbook
ansible-playbook playbook.yml
```

### Шаг 4: Проверка
```bash
cd ansible
./full-verification.sh
```

Или вручную:
```bash
# Получить IP HAProxy
terraform output -json | grep public_ip

# Проверить работу
curl http://<HAProxy_IP>
curl "http://<HAProxy_IP>/how%20are%20you"
```

## 📋 Полезные команды

### Terraform
```bash
# Просмотр плана
terraform plan

# Просмотр outputs
terraform output

# Удаление всех ресурсов
terraform destroy
```

### Ansible
```bash
# Проверка подключения
ansible all -m ping -i inventory.yml

# Проверка статуса сервисов
ansible all -m shell -a 'systemctl status haproxy flask-app' -i inventory.yml

# Просмотр логов Flask
ansible backend_servers -m shell -a 'journalctl -u flask-app -n 50' -i inventory.yml

# Просмотр логов HAProxy
ansible haproxy_servers -m shell -a 'journalctl -u haproxy -n 50' -i inventory.yml
```

## ⚠️ Важно

1. **SSH ключ**: Убедитесь, что `~/.ssh/id_rsa` существует и добавлен в VKCS
2. **MySQL**: MySQL инстанс нужно создать вручную через VKCS web interface
3. **Зоны доступности**: Если MS2/MS3 недоступны, все ВМ будут созданы в MS1

## 🔧 Решение проблем

### Terraform не может создать ВМ в зонах MS2/MS3
**Решение**: Измените `variables.tf` - используйте MS1 для всех ВМ (уже исправлено)

### Ansible не может подключиться
**Решение**: 
1. Проверьте SSH ключ: `ssh -i ~/.ssh/id_rsa ubuntu@<IP>`
2. Подождите 1-2 минуты после создания ВМ (нужно время на загрузку)
3. Проверьте Security Groups в VKCS

### Flask приложение не работает
**Решение**:
1. Проверьте логи: `ansible backend_servers -m shell -a 'journalctl -u flask-app -n 50' -i inventory.yml`
2. Проверьте подключение к MySQL
3. Проверьте конфигурацию в `ansible/group_vars/backend_servers.yml`

