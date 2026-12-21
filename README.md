# Дипломный проект: отказоустойчивая инфраструктура в Yandex Cloud - Кузьмина Варвара

## Описание задачи

Разработать отказоустойчивую инфраструктуру для сайта в Yandex Cloud, включающую:

- два веб-сервера в разных зонах доступности за Application Load Balancer;
- мониторинг на базе Zabbix;
- сбор логов через Elasticsearch + Kibana + Filebeat;
- резервное копирование дисков (snapshot'ы с ежедневным расписанием и хранением 1 неделю);
- доступ к внутренним ВМ только через bastion-хост;
- развёртывание инфраструктуры кодом (Terraform + Ansible).

## Архитектура

### Сеть

- VPC `diplom-vpc` (`10.10.0.0/16`).
- Публичные подсети: `public-subnet` (`10.10.10.0/24`, `ru-central1-a`), `public-subnet-d` (`10.10.11.0/24`, `ru-central1-d`).
- Приватные подсети: `private-subnet` (`10.10.20.0/24`, `ru-central1-a`), `private-subnet-b` (`10.10.21.0/24`, `ru-central1-d`).
- NAT-шлюз `nat-gateway` и таблица маршрутов `nat-route-table` для исходящего доступа в интернет из приватных подсетей.

### Виртуальные машины

Все ВМ переведены в **постоянный режим** (`preemptible = false`, не прерываемые). Конфигурация — минимальная: `standard-v3`, 2 vCPU (20%), 2–4 ГБ RAM, 10 ГБ диск.

| Имя | Зона | Подсеть | Публичный IP | Назначение |
|---|---|---|---|---|
| `bastion` | `ru-central1-a` | `public-subnet` | статический `84.201.174.185` | Bastion / Jump host, только SSH (22) |
| `web1` | `ru-central1-a` | `private-subnet` | нет | Nginx, статический сайт, Filebeat |
| `web2` | `ru-central1-d` | `private-subnet-b` | нет | Nginx, статический сайт, Filebeat |
| `zabbix` | `ru-central1-d` | `public-subnet-d` | статический `153.51.175.26` | Zabbix Server (MySQL + frontend + agent) |
| `elastic` | `ru-central1-a` | `private-subnet` | нет | Elasticsearch (Docker) |
| `kibana` | `ru-central1-d` | `public-subnet-d` | динамический `84.201.149.49` | Kibana (Docker) |

### Балансировщик нагрузки

- Target Group `web-target-group` с двумя таргетами (`web1`, `web2`).
- Backend Group `web-backend-group` с HTTP healthcheck на `/` (порт 80).
- HTTP Router `web-http-router` + Virtual Host `web-virtual-host` с маршрутом `/`.
- Application Load Balancer `web-alb` с публичным IP `51.250.3.228`, listener на порту **8080** (порт 80 был заблокирован локальным провайдером).

### Мониторинг

- Zabbix Server 7.0 на ВМ `zabbix` (MySQL, Apache, Zabbix Server, Zabbix Agent).
- Zabbix Agent установлен на всех ВМ (`bastion`, `web1`, `web2`, `zabbix`).
- Веб-сценарии HTTP-проверок для `web1`, `web2` и ALB.
- Триггеры `HTTP response time too high` (avg > 2s за 5m).
- USE-дашборд: CPU, RAM, Disk, Network, HTTP (с пороговыми линиями через `Simple triggers`).

### Логи

- Elasticsearch 8.15.0 (Docker, single-node, `xpack.security.enabled=false`).
- Kibana 8.15.0 (Docker), подключена к Elasticsearch.
- Filebeat 8.15.0 (Docker, `--user=root`) на `web1` и `web2`, читает `/var/log/nginx/access.log` и `error.log`, отправляет в индекс `nginx-logs-*`.
- В Kibana создан Data View `Nginx Logs` (индекс-паттерн `nginx-logs-*`).

### Резервное копирование

- `yandex_compute_snapshot_schedule.daily_backup`:
  - расписание `0 2 * * *` (ежедневно в 02:00 UTC);
  - `retention_period = "168h"` (7 дней);
  - привязаны диски всех 6 ВМ.

## Структура репозитория

    .
    ├── README.md
    ├── screenshots/            # скриншоты для отчёта
    ├── terraform/
    │   ├── providers.tf
    │   ├── variables.tf
    │   ├── network.tf
    │   ├── security.tf
    │   ├── instances.tf
    │   ├── balancer.tf
    │   ├── backup.tf
    │   ├── outputs.tf
    │   ├── terraform.tfvars    # не в Git
    │   └── .gitignore
    └── ansible/
        ├── inventory.ini
        ├── playbook.yml          # Nginx + статический сайт
        ├── zabbix_server.yml
        ├── zabbix_agent.yml
        ├── elasticsearch.yml
        ├── kibana.yml
        ├── filebeat.yml
        └── files/
            ├── index.html
            └── style.css

## Развёртывание

### Предварительные требования

- Установлены `yc` (Yandex Cloud CLI), Terraform, Ansible.
- Создан сервисный аккаунт с ролью `editor`, скачан авторизованный ключ (`authorized_key.json`).
- Сгенерированы SSH-ключи `~/.ssh/id_rsa` (для входа на bastion) и `~/.ssh/id_ansible` (для Ansible с bastion).

### Переменные окружения

    $Env:YC_SERVICE_ACCOUNT_KEY_FILE = "C:\Users\User\Downloads\authorized_key.json"
    $Env:YC_CLOUD_ID = "<cloud-id>"
    $Env:YC_FOLDER_ID = "<folder-id>"

### Terraform

    cd terraform
    terraform init
    terraform plan
    terraform apply

### Ansible (запускается с bastion)

    cd ~/ansible
    ansible all -i inventory.ini -m ping
    ansible-playbook -i inventory.ini playbook.yml          # Nginx + сайт
    ansible-playbook -i inventory.ini zabbix_server.yml     # Zabbix Server
    ansible-playbook -i inventory.ini zabbix_agent.yml      # Zabbix Agent
    ansible-playbook -i inventory.ini elasticsearch.yml     # Elasticsearch
    ansible-playbook -i inventory.ini kibana.yml            # Kibana
    ansible-playbook -i inventory.ini filebeat.yml          # Filebeat

## Доступ к сервисам

- **Сайт через ALB:** `http://51.250.3.228:8080/`
- **Zabbix:** `http://153.51.175.26/zabbix` (логин `Admin`, пароль `zabbix`)
- **Kibana:** публичный IP `84.201.149.49` может быть заблокирован локальным провайдером; доступ через SSH-туннель:

      ssh -N -L 5601:10.10.11.11:5601 ubuntu@84.201.174.185

  затем в браузере: `http://localhost:5601`
- **Bastion SSH:** `ssh ubuntu@84.201.174.185`
- **Внутренние ВМ:** только с bastion по FQDN (`web1.ru-central1.internal`, `web2.ru-central1.internal`, `zabbix.ru-central1.internal`, `elastic.ru-central1.internal`, `kibana.ru-central1.internal`).

## Принятые решения и компромиссы

1. **ВМ переведены в постоянный режим (`preemptible = false`)** — через `yc compute instance stop/update --preemptible=false/start` без пересоздания (диски, IP и установленное ПО сохранились). В `instances.tf` добавлен `lifecycle { ignore_changes = [scheduling_policy] }`, чтобы Terraform не пытался вернуть `preemptible = true`. Для экономии на этапе разработки ВМ изначально были прерываемыми, затем переведены в постоянные перед сдачей.
2. **Порт ALB 8080 вместо 80** — локальный провайдер блокировал исходящие соединения на порт 80 по публичному IP балансировщика. Смена IP и порта решила проблему.
3. **Kibana через SSH-туннель** — публичный IP Kibana также заблокирован локальным провайдером. Доступ через туннель подтверждает работоспособность Kibana (скриншоты 18, 21).
4. **Фиксированный `image_id` Ubuntu** — data source `yandex_compute_image` с `family` возвращает самый свежий образ, из-за чего Terraform планировал пересоздание всех ВМ при обновлении семейства. `image_id` зафиксирован в переменной `ubuntu_image_id`.
5. **Статические IP для bastion и zabbix** — чтобы публичные адреса не менялись при перезапуске ВМ.
6. **Elasticsearch и Kibana в Docker** — согласно рекомендации задания при возможной недоступности ресурсов Elastic для скачивания.
7. **Elasticsearch single-node без безопасности** — для учебной среды; в продакшене требуется кластер и включённая аутентификация.
8. **Zabbix на одной ВМ (MySQL + server + frontend)** — базовое требование; разделение компонент (отдельные ВМ + Managed PostgreSQL) не выполнялось.
9. **Настройки Zabbix UI и Data View в Kibana созданы вручную** — не автоматизированы через IaC.
10. **Секреты не в Git** — `terraform.tfvars`, `authorized_key.json`, `terraform.tfstate`, `.terraform/` исключены через `.gitignore`.

## Скриншоты

### 01. Вывод Terraform Outputs

![01_terraform_outputs](screenshots/01_terraform_outputs.png)

### 02. Список виртуальных машин в Yandex Cloud (все постоянные)

![02_yc_vms](screenshots/02_yc_vms.png)

### 03. VPC diplom-vpc и подсети с NAT route table

![03_yc_vpc_subnets](screenshots/03_yc_vpc_subnets.png)

### 04. Группы безопасности

![04_security_groups](screenshots/04_security_groups.png)

### 05. PLAY RECAP плейбука установки Nginx

![05_ansible_nginx_recap](screenshots/05_ansible_nginx_recap.png)

### 06. Проверка одинакового HTML с web1 и web2 по FQDN

![06_nginx_curl_local](screenshots/06_nginx_curl_local.png)

### 07. Проверка сайта через Application Load Balancer (HTTP 200 OK)

![07_alb_curl_200](screenshots/07_alb_curl_200.png)

### 08. Статусы таргетов ALB (HEALTHY)

![08_alb_targets_healthy](screenshots/08_alb_targets_healthy.png)

### 09. PLAY RECAP плейбука установки Zabbix Server

![09_zabbix_server_recap](screenshots/09_zabbix_server_recap.png)

### 10. PLAY RECAP плейбука установки Zabbix Agent на все ВМ

![10_zabbix_agents_recap](screenshots/10_zabbix_agents_recap.png)

### 11. Zabbix Monitoring → Hosts (4 зелёных ZBX)

![11_zabbix_hosts_available](screenshots/11_zabbix_hosts_available.png)

### 12. Zabbix Latest data с метриками HTTP-сценариев

![12_zabbix_web_scenarios](screenshots/12_zabbix_web_scenarios.png)

### 13. Триггер HTTP response time too high

![13_zabbix_triggers](screenshots/13_zabbix_triggers.png)

### 14. USE-дашборд Zabbix (CPU, RAM, Disk, Network, HTTP)

![14_part1](screenshots/14_part1.png)

![14_part2](screenshots/14_part2.png)

#### Детализация графиков USE-дашборда:

![14a_zabbix_widget_cpu](screenshots/14a_zabbix_widget_cpu.png)

![14b_zabbix_widget_ram](screenshots/14b_zabbix_widget_ram.png)

![14c_zabbix_widget_disk](screenshots/14c_zabbix_widget_disk.png)

![14d_zabbix_widget_network](screenshots/14d_zabbix_widget_network.png)

![14e_zabbix_widget_http](screenshots/14e_zabbix_widget_http.png)

### 15. Terraform apply: создание ВМ Elasticsearch и Kibana

![15_terraform_logs_vms_apply](screenshots/15_terraform_logs_vms_apply.png)

### 16. SSH с bastion к elastic и kibana по FQDN

![16_ssh_elastic_kibana](screenshots/16_ssh_elastic_kibana.png)

### 17. Ansible ping всех 6 хостов (pong)

![17_ansible_ping_all](screenshots/17_ansible_ping_all.png)

### 18. Проверка Kibana с bastion (HTTP 302 Found, IP 84.201.149.49)

![18_kibana_curl_from_bastion](screenshots/18_kibana_curl_from_bastion.png)

### 19. PLAY RECAP плейбуков Elasticsearch, Kibana, Filebeat

![19a_ansible_elastic_recap](screenshots/19a_ansible_elastic_recap.png)

![19b_ansible_kibana_recap](screenshots/19b_ansible_kibana_recap.png)

![19c_ansible_filebeat_recap](screenshots/19c_ansible_filebeat_recap.png)

### 20. Elasticsearch _cluster/health (yellow/green)

![20_es_cluster_health](screenshots/20_es_cluster_health.png)

### 21. Веб-интерфейс Kibana (через SSH-туннель localhost:5601)

![21_kibana_ui](screenshots/21_kibana_ui.png)

### 22. Индекс nginx-logs-* в Elasticsearch (docs.count > 0)

![22_es_indices](screenshots/22_es_indices.png)

### 23. Data View Nginx Logs в Kibana

![23_kibana_data_view](screenshots/23_kibana_data_view.png)

### 24. Kibana Discover с логами Nginx

![24_kibana_discover_nginx_logs](screenshots/24_kibana_discover_nginx_logs.png)

### 25. Snapshot schedule (6 дисков, retention 168h, cron 0 2 * * *)

![25_snapshot_schedule](screenshots/25_snapshot_schedule.png)

#### 26. Демонстрация ручного снимка диска:

![26_snapshot_created](screenshots/26_snapshot_created.png)

## Проверка работоспособности

**Сайт через ALB:**

    curl.exe -v http://51.250.3.228:8080/

**Статусы таргетов ALB:**

    yc alb load-balancer target-states web-alb --target-group-id ds7tv5nbcsk82nasrls0 --backend-group-id ds75d996vggt8dukfatn --format json

**Elasticsearch (с bastion):**

    ssh -o StrictHostKeyChecking=no ubuntu@84.201.174.185 "curl -s http://10.10.20.21:9200/_cluster/health?pretty"

**Индексы nginx-logs (с bastion):**

    ssh -o StrictHostKeyChecking=no ubuntu@84.201.174.185 "curl -s 'http://10.10.20.21:9200/_cat/indices/nginx-logs-*?v'"

**Ansible ping (с bastion):**

    ssh -o StrictHostKeyChecking=no ubuntu@84.201.174.185 "cd ~/ansible && ansible all -i inventory.ini -m ping"

**Zabbix:** открыть `http://153.51.175.26/zabbix` (Admin / zabbix) → Monitoring → Hosts.

**Kibana:** через туннель

    ssh -N -L 5601:10.10.11.11:5601 ubuntu@84.201.174.185

затем `http://localhost:5601` → Discover → `Nginx Logs`.

**Snapshot schedule:**

    yc compute snapshot-schedule get daily-vm-snapshots
    yc compute snapshot list
