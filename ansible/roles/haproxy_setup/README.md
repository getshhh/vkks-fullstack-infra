# Ansible Role: HAProxy Setup

Эта роль Ansible настраивает HAProxy для балансировки нагрузки между бэкенд-серверами.

## Возможности

- ✅ Балансировка нагрузки (round-robin, leastconn, source, uri)
- ✅ Health checks для отслеживания состояния бэкенд-серверов
- ✅ SSL/TLS поддержка (самоподписанные сертификаты)
- ✅ Let's Encrypt интеграция (опционально)
- ✅ Статистика HAProxy через веб-интерфейс
- ✅ Автоматический редирект HTTP -> HTTPS

## Параметры

### Основные параметры

- `haproxy_balance_method` - Метод балансировки (по умолчанию: `roundrobin`)
  - `roundrobin` - Равномерное распределение запросов
  - `leastconn` - Наименьшее количество соединений
  - `source` - Балансировка по источнику
  - `uri` - Балансировка по URI

- `haproxy_use_ssl` - Включить SSL/TLS (по умолчанию: `true`)
- `haproxy_use_letsencrypt` - Использовать Let's Encrypt (по умолчанию: `false`)
- `haproxy_domain_name` - Доменное имя для Let's Encrypt
- `letsencrypt_email` - Email для Let's Encrypt уведомлений

### Health Check параметры

- `haproxy_check_interval` - Интервал между проверками (мс, по умолчанию: 2000)
- `haproxy_fall` - Количество неудачных проверок перед пометкой сервера как недоступного (по умолчанию: 3)
- `haproxy_rise` - Количество успешных проверок перед пометкой сервера как доступного (по умолчанию: 2)

### Backend серверы

- `backend1_ip` - IP адрес первого бэкенд-сервера (по умолчанию: `10.5.5.11`)
- `backend2_ip` - IP адрес второго бэкенд-сервера (по умолчанию: `10.5.5.12`)
- `backend_port` - Порт бэкенд-серверов (по умолчанию: `8000`)

## Использование

### Базовое использование

```yaml
- hosts: haproxy_servers
  roles:
    - haproxy_setup
```

### С настройками

```yaml
- hosts: haproxy_servers
  vars:
    haproxy_balance_method: "leastconn"
    haproxy_use_ssl: true
    haproxy_use_letsencrypt: true
    haproxy_domain_name: "example.com"
    letsencrypt_email: "admin@example.com"
  roles:
    - haproxy_setup
```

## Настройка Let's Encrypt

### Требования

1. Доменное имя, указывающее на публичный IP HAProxy сервера
2. Доступ к порту 80 для валидации

### Автоматическая настройка

Установите переменные:
```yaml
haproxy_use_letsencrypt: true
haproxy_domain_name: "your-domain.com"
letsencrypt_email: "your-email@example.com"
```

**Важно:** Для получения сертификата HAProxy должен быть остановлен на порту 80. Роль попытается получить сертификат автоматически, но если HAProxy запущен, это может не сработать.

### Ручная настройка Let's Encrypt

Если автоматическая настройка не работает, выполните вручную:

1. Остановите HAProxy:
```bash
sudo systemctl stop haproxy
```

2. Получите сертификат:
```bash
sudo certbot certonly --standalone -d your-domain.com --email your-email@example.com
```

3. Объедините сертификат и ключ:
```bash
sudo cat /etc/letsencrypt/live/your-domain.com/fullchain.pem /etc/letsencrypt/live/your-domain.com/privkey.pem > /etc/haproxy/ssl/haproxy.pem
sudo chmod 600 /etc/haproxy/ssl/haproxy.pem
```

4. Запустите HAProxy:
```bash
sudo systemctl start haproxy
```

## Статистика HAProxy

Статистика доступна по адресу: `http://haproxy-ip:8404/stats`

Учетные данные:
- Пользователь: `admin` (настраивается через `haproxy_stats_user`)
- Пароль: хранится в `group_vars/haproxy_servers/vault.yml`

## Проверка конфигурации

```bash
sudo haproxy -f /etc/haproxy/haproxy.cfg -c
```

## Логи

```bash
# Логи HAProxy
sudo journalctl -u haproxy -f

# Или через syslog
sudo tail -f /var/log/syslog | grep haproxy
```

## Примеры конфигурации

### Round-robin балансировка

```yaml
haproxy_balance_method: "roundrobin"
```

### Least connections балансировка

```yaml
haproxy_balance_method: "leastconn"
```

### Без SSL (только HTTP)

```yaml
haproxy_use_ssl: false
```

