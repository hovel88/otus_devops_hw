# lachugin_project

## ДЗ 24: Grafana + Loki

Должен быть создан и активирован локальный аккаунт для работы с Terraform в ya-cli (создавался в предыдущих ДЗ).  
В конфиге `~/.terraformrc` должна быть настроена работа через зеркало (настраивалось в предыдущих ДЗ).

В каталоге `monitoring/grafana_loki/terraform` генерируется инфраструктура:

- выделяется статический IP адрес (для сетевого балансировщика на кластер Kubernetes)
- выделяется статический IP адрес (для сетевого балансировщика на систему мониторинга и логирования)
- сеть и подсеть
- группа безопасности с правилами

| Тип | Протокол | Диапазон портов | Тип источника | Источник | Описание |
|---|---|---|---|---|---|
| **IN** | TCP | 30000-32767 | CIDR | 0.0.0.0/0 | входящий трафик к сервисам |
| **IN** | TCP | 22 | CIDR | 0.0.0.0/0 | подключение по SSH |
| **IN** | TCP | 0-65535 | Проверка состояния балансировщика |  | сетевой балансировщик нагрузки |
| **IN** | Any | 0-65535 | Группа безопасности | Self | служебный трафик между мастером и узлами |
| **IN** | Any | 0-65535 | CIDR | 192.168.0.0/16 | трафик между pods |
| **IN** | Any | 0-65535 | CIDR | 172.16.0.0/24 | трафик между services |
| **IN** | TCP | 3000 | CIDR | 0.0.0.0/0 | входящий трафик к Grafana |
| **IN** | TCP | 9090 | CIDR | 0.0.0.0/0 | входящий трафик к Prometheus |
| **IN** | TCP | 9093 | CIDR | 0.0.0.0/0 | входящий трафик к Alertmanager |
| **IN** | TCP | 3100 | CIDR | 0.0.0.0/0 | входящий трафик к Loki |
| **OUT** | Any | 0-65535 | CIDR | 0.0.0.0/0 | весь исходящий трафик |

- ВМ бастиона (динамический WAN IP адрес)
- ВМ системы мониторинга и логирования (LAN IP адрес `10.20.30.10`)
- ВМ мастера 1 кластера Kubernetes (LAN IP адрес `10.20.30.40`)
- ВМ воркера 1 кластера Kubernetes (LAN IP адрес `10.20.30.101`)
- ВМ воркера 2 кластера Kubernetes (LAN IP адрес `10.20.30.102`)
- DNS с записью с именем кластера (нужно будет при инициализации кластера Kubernetes)

  - тип DNS `внутренний`
  - сеть `kuber-network`
  - тип записи `А`
  - IP адрес `10.20.30.40`

- DNS с записью с именем хоста мониторинга и логирования (нужно будет для настройки отправки логов)

  - тип DNS `внутренний`
  - сеть `kuber-network`
  - тип записи `А`
  - IP адрес `10.20.30.10`

- сетевой балансировщик, со статическим WAN IP адресом, который проверяет жизнеспособность воркера 1 и воркера 2 кластера по портам 80 и 443

- сетевой балансировщик, со статическим WAN IP адресом, который проверяет жизнеспособность системы мониторинга по Grafana endpoint (`http://10.20.30.10:3000/healthz`)

По итогу развертывания инфраструктуры Terraform создает динамический инвентарь - файл в каталоге `monitoring/grafana_loki/dynamic-inventory/`, который будет называться или **production** или **staging**.

Структура файла находится в темплейте `ansible/dynamic-inventory.tmpl`. Формируется инвентарь следующего вида:

```ini
[loadbalancer]
${nlb_name} ansible_host=${nlb_wan_addr}

[bastion]
${bastion_name} ansible_host=${bastion_wan_addr}



[monitor]
${monitor_name} ansible_host=${monitor_ip}

[monitor:vars]
ansible_user=monitor
ansible_ssh_common_args='-o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=/dev/null -o ProxyCommand="ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -p 22 -W %h:%p -q bastion@${bastion_wan_addr}"'



[masters]
${master_0_name} ansible_host=${master_0_ip}

[masters:vars]
ansible_user=user
ansible_ssh_common_args='-o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=/dev/null -o ProxyCommand="ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -p 22 -W %h:%p -q bastion@${bastion_wan_addr}"'

[workers]
${worker_1_name} ansible_host=${worker_1_ip}
${worker_2_name} ansible_host=${worker_2_ip}

[workers:vars]
ansible_user=user
ansible_ssh_common_args='-o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=/dev/null -o ProxyCommand="ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -p 22 -W %h:%p -q bastion@${bastion_wan_addr}"'



[cluster:children]
masters
workers

[${env}:children]
monitor
masters
workers
```

Достигается это за счет следующего кода в файле `monitoring/grafana_loki/terraform/infra/infrastructure.tf`:

```hcl
resource "local_file" "hosts_ini" {
    filename = "../../../dynamic-inventory/${var.env}"
    content  = templatefile("../../../dynamic-inventory.tmpl",
        {
            env              = "${var.env}"
            nlb_name         = "${module.nlb_kuber.name}"
            nlb_wan_addr     = "${module.nlb_kuber_public_ip.address}"
            bastion_name     = "${module.bastion_host.name}"
            bastion_wan_addr = "${module.bastion_host.nat_ip_address}"
            monitor_name     = "${module.monitor_host.name}"
            monitor_ip       = "${module.monitor_host.ip_address}"
            master_0_name    = "${module.kuber_master_1.name}"
            master_0_ip      = "${module.kuber_master_1.ip_address}"
            worker_1_name    = "${module.kuber_worker_1.name}"
            worker_1_ip      = "${module.kuber_worker_1.ip_address}"
            worker_2_name    = "${module.kuber_worker_2.name}"
            worker_2_ip      = "${module.kuber_worker_2.ip_address}"
        }
    )
}
```

Дальнейшая настройка ВМ производится через Ansible. Для этого сформировано несколько ролей в каталоге `monitoring/grafana_loki/ansible/roles`. Все роли имеют одинаковую структуру каталогов (формировалась структура командой `ansible-galaxy init <rolename>`):

- `defaults` - переменные используемые в роли, их значения по умолчанию (не используется, сделано через var)
- `files` - файлы конфигурации, манифесты и прочее, которые надо скопировать на хост
- `handlers` - тут находятся задачи для перезапуска службы
- `meta` - описание роли, метаданные
- `tasks` - тут список задач, которые запускаются, чтобы достигнуть цели
- `templates` - файлы шаблонов конфигураций и манифестов
- `vars` - переменные используемые в роли

Роли:

- **Kubernetes** - центральная роль, запускает формирование Kubernetes кластера, инициализацию, связывание нод и т.д.
- **Cert-Manager** - роль, производящая установку в кластер Cert-Manager
- **Ingress-Nginx** - роль, производящая установку в кластер Ingress-Nginx
- **Kubernetes-Dashboard** - роль, производящая установку в кластер Dashboard
- **Node-Exporter** - роль, производящая установку в кластер Node-Exporter
- **Promtail** - роль, производящая установку в кластер Promtail
- **Yandex-Cloud-CSI** - роль, производящая установку в кластер CSI драйвера для работы с дисками в YC
- **Docker** - роль, производящая подготовку хоста мониторинга и логирования, настраивается система Docker и Compose (со всеми необходимыми пакетами)
- **Monitor-System** - роль, производящая установку на хост мониторинга и логирования всех необходимых конфигураций для Prometheus, Tempo, Grafana, Loki, именованных томов, а также docker-compose.yml файл для развертывания системы мониторинга
- **App-Deploy** - роль, производящая установку в кластер нашего приложения

#### Для запуска

Добавить в переменные окружения аутентификационные данные, это позволит не использовать `provider "yandex" {}` в коде:

```bash
yc config profile activate terraform-acc
export YC_TOKEN=$(yc iam create-token)
export YC_CLOUD_ID=$(yc config get cloud-id)
export YC_FOLDER_ID=$(yc config get folder-id)
export YC_ZONE="ru-central1-a"
```

Запуск плейбука производится из каталога `monitoring/grafana_loki/ansible` командой:

```bash
ansible-playbook playbook.yaml -l production --vault-password-file ansible-vault.txt
```

Для валидации и развертывания выполнить следующие команды:

```bash
terraform init
terraform validate
terraform plan -var-file="terraform.tfvars"
terraform apply -var-file="terraform.tfvars"
```

После запуска Terraform имеем:

```bash
$ terraform apply -var-file="terraform.tfvars"
...
Apply complete! Resources: 21 added, 0 changed, 0 destroyed.
```

После запуска Ansible имеем:

```bash
ansible-playbook playbook.yaml -l production --vault-password-file ansible-vault.txt
...
PLAY RECAP ******************************************************************************************************************
production-kuber-master-1  : ok=99   changed=63   unreachable=0    failed=0    skipped=3    rescued=0    ignored=0   
production-kuber-worker-1  : ok=42   changed=27   unreachable=0    failed=0    skipped=10   rescued=0    ignored=0   
production-kuber-worker-2  : ok=42   changed=27   unreachable=0    failed=0    skipped=10   rescued=0    ignored=0   
production-monitor-host    : ok=31   changed=18   unreachable=0    failed=0    skipped=0    rescued=0    ignored=0
```

Проверяем работоспособность приложения, отправкой REST-запроса:

```bash
$ curl -i "https://routetasker.84.201.174.242.nip.io/api/routetask?VGN=1000&boardID=777777777"
HTTP/2 200 
date: Tue, 05 Nov 2024 06:35:39 GMT
content-type: application/json
content-length: 122
strict-transport-security: max-age=31536000; includeSubDomains

{"order_number":11,"route_dir":1,"route_id":"1","table_number":102,"trip_id":"1","trip_number":12,"trip_short_name":"00"}
```

Далее, мы можем зайти на узел с системой мониторинга:

- `http://89.169.150.5:3000/` - интерфейс Grafana
- `https://dashboard.84.201.174.242.nip.io/` - интерфейс Kubernetes-Dashboard (для авторизации в WEB-морде нужно будет ввести токен, он заносится в логи Ansible при установке Kubernetes-Dashboard)



## ДЗ 25: Логирование приложений

Было в значительной степени переработано приложение сервера `src/server/route_tasker_server.py`.

Была добавлена поддержка OpenTelemetry (протокол OTLP):

* в части сбора метрик:
  * добавлен endpoint для PrometheusMetricReader по URL `/metrics`
  * добавлена поддержка Prometheus метрик утилизации CPU приложением из файла **/proc/stat**
  * добавлена поддержка Prometheus метрики счетчик вызовов REST-API
* в части трейсинга приложения:
  * добавлен экспортер OTLPSpanExporter, работающий по gRPC (Protobuf)
  * добавлено считывание переменной окружения **TRACE_ENDPOINT**, в которой можно настроить конечную точку сбора трейсов (обычно порт 4317 для OTLP gRPC), это может быть как **Tempo**, так и **Jaeger**
  * вызовы REST-API приложения обернуты в BatchSpanProcessor, в которых отдельно проводится трейсинг подфункций, для наблюдения за тем, сколько по времени они вызываются и в какой последовательности вызываются
  * сервер написан на Flask, поэтому используется FlaskInstrumentor для инструментирования библиотеки
* в части логирования приложения:
  * применяется LoggingInstrumentor, чтобы инструментировать не только пользовательскую логику, но и саму библиотеку Flask.
  кроме того, это позволяет добавлять в трейсы связи с логами, которые однозначно увязывают одно с другим.

Обновлен список зависимостей от библиотек `src/server/requirements.txt`. Контейнер пересобран, новая версия его есть как в DockerHub (**lachugin88/route-tasker:v4**), так и помещается в Container Registry (**cr.yandex/crpdugj0tquhf6pqn9d6/route-tasker:20241031T133004**) внутри Yandex Cloud в процессе CI, на этапе выполнения задачи **build-src-job**.

Обновлен файл `src/compose.yml`. Теперь разворачивается целая система целиком:

* все сервисы работают внутри пользовательской сети **route_tasker_network** (bridge, чтобы работал внутренний DNS)
* создаются именованные тома для работы сервисов (**route_tasker_volume**, **prometheus-data**, **tempo-data**, **grafana-storage**)
* разворачивается набор сервисов:
  * `routetasker_db` - база PostgreSQL
  * `routetasker_srv` - сам сервер, обрабатывающим REST-API запросы и делающий вызовы к БД (открывает порт 5050)
  * `prometheus_srv` - сервер Prometheus (открывает порт 9090 на хосте) (конфигурация описана в `src/prometheus/prometheus.yml`)  
  настроены задачи для скрапинга сервисов **routetasker_srv** и **tempo_srv**
  * `grafana_srv` - сервер Grafana (открывает порт 3000 на хосте) (конфигурация описана в `src/grafana/grafana.yml`)  
  предустановлены источники данных Loki, Prometheus, Tempo, Jaeger
  * `loki_srv` - сервер Loki (открывает порт 3100 на хосте)  
  агрегирует данные логов, которые в него отправляют внешние агенты
  * `promtail_srv` - сервис Promtail (конфигурация описана в `src/promtail/promtail.yaml`)
  в отдельной задаче агент производит сбор и обработку логов по пути `/var/lib/docker/containers/*/*log`, для этого контейнеру разрешен доступ на чтение этого каталога в настройке  
  `- /var/lib/docker/containers:/var/lib/docker/containers:ro`  
  отправляет обработанные логи в агрегатор Loki по эндпойнту **http://loki_srv:3100/loki/api/v1/push**  
  производит обогащение данных логов в виде дополнительных тегов
  * `tempo_srv` - сервер Tempo (открывает порт 3200 на хосте) (конфигурация описана в `src/tempo/tempo.yaml`)  
  агрегатор трейсов от приложений. настраивается работа по куче протоколов, хотя нам нужен будет только OTLP gRPC.  
  для своей работы запускает еще пару сервисов (tempo_init и memcached).  
  метрики, полученные вместе с трейсами, сохраняет во внешнем хранилище метрик Prometheus по эндпойнту **http://prometheus_srv:9090/api/v1/write**
  * `jaeger_srv` сервер Jaeger (открывает порт 16686 на хосте)  
  агрегатор трейсов от приложений. по умолчанию работает по разным протоколам, включая несколько вариаций своего собственного, но также поддерживает более стандартные, например OTLP gRPC.

из тонкостей, можно отметить, что запускаются контейнеры с такими настройками системой логирования, для обогащения логов

```yaml
    logging:
      driver: "json-file"
      options:
        tag: "{{.ImageName}}|{{.Name}}|{{.ImageFullID}}|{{.FullID}}"
```

и в тоже время **promtail_srv** тоже обрабатывает логи, дополняя теги. это делается отдельной задачей и можно видеть в конфигурации:

```yaml
  - job_name: log-scraper
    static_configs:
    - targets:
        - localhost
      labels:
        job: log-scraper
        __path__: /var/lib/docker/containers/*/*log
    pipeline_stages:
      - json:
          expressions:
            output: log
            stream: stream
            attrs:
      - json:
          expressions:
            tag:
          source: attrs
      - regex:
          expression: (?P<image_name>(?:[^|]*[^|])).(?P<container_name>(?:[^|]*[^|])).(?P<image_id>(?:[^|]*[^|])).(?P<container_id>(?:[^|]*[^|]))
          source: tag
      - timestamp:
          format: RFC3339Nano
          source: time
      - labels:
          tag:
          stream:
          image_name:
          container_name:
          image_id:
          container_id:
      - output:
          source: output
```

в инфраструктуре Yandex Cloud позняла виртуальная машина. её внешний IP адрес помещен в CI переменную **VM_ADDRESS** (в данном случае это 89.169.154.112).
в CI выполняется задача **build-src-job**, в результате чего собирается новый образ и помещается в Container Registry.
двлее в CI выполняется задача **deploy-src-job**, в результате чего на ВМ по адресу **VM_ADDRESS** копируется все необходимые файлы и выполняется команда

```bash
docker compose up -d
```

после того как успешно развернута среда Docker контейнеров, можно выполнить несколько запросов, чтобы собрались трейсы

```bash
curl -i "http://89.169.154.112:5050/api/routetask?VGN=1000&boardID=777777777"
```

далее, можно получить доступ:

* к Prometheus по URL `http://89.169.154.112:9090/`
* к Jeager по URL `http://89.169.154.112:16686/`
* к Gragana по URL `http://89.169.154.112:3000/`



## ДЗ 23: Grafana + Prometheus

В каталоге `monitoring/grafana_prometheus/terraform/` располагаются файлы:

- `main.tf` - основной скрипт для разворачивания инфраструктуры
- `output.tf` - выходные переменные, отобразят информацию о развернутом хосте
- `provider.tf` - хранится информация для подключения к инфраструктуре Yandex Cloud
- `terraform.tfvars` - хранятся чувствительные данные для создания инфраструктуры, он добавлен в .gitignore

Должен быть создан и активирован локальный аккаунт для работы с Terraform в ya-cli (создавался в предыдущих ДЗ).  
В конфиге `~/.terraformrc` должна быть настроена работа через зеркало (настраивалось в предыдущих ДЗ).

Добавить в переменные окружения аутентификационные данные, это позволит не использовать `provider "yandex" {}` в коде:

```bash
yc config profile activate terraform-acc
export YC_TOKEN=$(yc iam create-token)
export YC_CLOUD_ID=$(yc config get cloud-id)
export YC_FOLDER_ID=$(yc config get folder-id)
export YC_ZONE="ru-central1-a"
```

Для валидации и развертывания выполнить следующие команды:

```bash
terraform init
terraform validate
terraform plan -var-file="terraform.tfvars"
terraform apply -var-file="terraform.tfvars"
```

Для сворачивания инфраструктуры выполнить команды

```bash
terraform destroy
```

В каталоге `monitoring/grafana_prometheus/ansible/` располагаются файлы:

- `ansible.cfg` - хранит конфигурацию ansible
- `ansible.log` - файл лога выполнения ansible
- `hosts.ini` - файл инвентаря со списком ВМ для настройки
- `main.yml` - основной playbook-файл для запуска настройки
- `mon_grafana.yml` - список задач для установки Grafana
- `mon_prometheus.yml` - список задач для установки Prometheus
- `mon_node_exporter.yml` - список задач для установки Node Exporter
- `mon_alertmanager.yml` - список задач для установки Alert Manager
- `pre_apt_update.yml` - список действий для установки необходимых пакетов, для работы системы мониторинга, перед выполнением основного перечня задач
- `pre_create_users.yml` - список действий для создания пользователей и групп, перед выполнением основного перечня задач
- `post_run.yml` - список действий по копированию конфигураций, файлов служб и запуску этих служб, после выполнения основного перечня задач

Для запуска плейбука с настройкой в каталоге запустить скрипт командой:

```bash
ansible-playbook main.yml
```

По итогу, после запуска Terraform у нас будет готовая инфраструктура, получаем следующее:

```bash
  Enter a value: yes

yandex_vpc_network.monitoring_net: Creating...
yandex_vpc_network.monitoring_net: Creation complete after 3s [id=enpd973g0gqskldklrb2]
yandex_vpc_subnet.monitoring_subnet: Creating...
yandex_vpc_security_group.monitoring_sg: Creating...
yandex_vpc_subnet.monitoring_subnet: Creation complete after 0s [id=e9b5rp4momhv8k5pcck6]
yandex_vpc_security_group.monitoring_sg: Creation complete after 2s [id=enpukj470linckr2665n]
yandex_compute_instance.monitoring: Creating...
yandex_compute_instance.monitoring: Still creating... [10s elapsed]
yandex_compute_instance.monitoring: Still creating... [20s elapsed]
yandex_compute_instance.monitoring: Still creating... [30s elapsed]
yandex_compute_instance.monitoring: Still creating... [40s elapsed]
yandex_compute_instance.monitoring: Still creating... [50s elapsed]
yandex_compute_instance.monitoring: Still creating... [1m0s elapsed]
yandex_compute_instance.monitoring: Creation complete after 1m5s [id=fhmvpeoessc3aslbjb4s]

Apply complete! Resources: 4 added, 0 changed, 0 destroyed.

Outputs:

monitoring_host_name = "monitoring-host"
monitoring_ip_address = "89.169.150.5"
```

После запуска Ansible у нас будет установленная и настроенная на указанной инфраструктуре система мониторинга Grafana+Prometheus, получаем следующее:

```bash
PLAY RECAP ******************************************************************************************************************
mon_grafana_prom_1         : ok=35   changed=34   unreachable=0    failed=0    skipped=0    rescued=0    ignored=0 
```

Зайдем на ВМ и убедится, что службы запущены

```bash
sudo systemctl status prometheus.service 
● prometheus.service - Prometheus Service
     Loaded: loaded (/etc/systemd/system/prometheus.service; enabled; preset: enabled)
     Active: active (running) since Thu 2024-10-17 09:18:22 UTC; 54min ago
   Main PID: 4552 (prometheus)
...

sudo systemctl status alertmanager.service 
● alertmanager.service - Alertmanager Service
     Loaded: loaded (/etc/systemd/system/alertmanager.service; enabled; preset: enabled)
     Active: active (running) since Thu 2024-10-17 09:18:25 UTC; 56min ago
   Main PID: 4716 (alertmanager)
...

sudo systemctl status node_exporter.service 
● node_exporter.service - Node Exporter
     Loaded: loaded (/etc/systemd/system/node_exporter.service; enabled; preset: enabled)
     Active: active (running) since Thu 2024-10-17 09:18:23 UTC; 57min ago
   Main PID: 4632 (node_exporter)
...

sudo systemctl status grafana-server.service 
● grafana-server.service - Grafana instance
     Loaded: loaded (/usr/lib/systemd/system/grafana-server.service; enabled; preset: enabled)
     Active: active (running) since Thu 2024-10-17 09:18:27 UTC; 57min ago
       Docs: http://docs.grafana.org
   Main PID: 5008 (grafana)
...
```

Всё запущено.

Чтобы добавить в GitLab экспорт метрик, нужно залогиниться с правами администратора, слева в панели перейти в **Admin** > **Select Settings** > **Metrics and profiling**. Выбрать раздел **Metrics - Prometheus** и проставить галочку **Enable GitLab Prometheus metrics endpoint**.  
Если галочка не была проставлена, то потребуется перезапустить GitLab.

Также воспользуемся информацией [тут](https://docs.gitlab.com/ee/administration/monitoring/prometheus/#using-an-external-prometheus-server), чтобы изменить настройки GitLab, переконфигурировать его. Нужно разрешить прослушивание с любых IP, т.е. вместо `localhost` добавлять `0.0.0.0`. После изменений, переконфигурируем GitLab и перезапускаем службу:

```bash
sudo nano /etc/gitlab/gitlab.rb
sudo gitlab-ctl reconfigure
sudo gitlab-ctl restart
sudo gitlab-ctl status
```

Мы подготовили self-managed хост GitLab к тому, чтобы метрики с него мог собирать внешний сервер Prometheus. Теперь, надо добавить в конфиг Prometheus записи с задачами для скраппинга метрик с GitLab.

GitLab запущен на статическом IP-адресе и не использует в нашем случае HTTPS. В конфиге `/etc/prometheus/prometheus.yml` должны появиться следующие записи:

```yaml
  - job_name: gitlab-nginx
    static_configs:
      - targets:
        - 51.250.76.41:8060
  - job_name: gitlab-redis
    static_configs:
      - targets:
        - 51.250.76.41:9121
  - job_name: gitlab-postgres
    static_configs:
      - targets:
        - 51.250.76.41:9187
  - job_name: gitlab-node
    static_configs:
      - targets:
        - 51.250.76.41:9100
  - job_name: gitlab-workhorse
    static_configs:
      - targets:
        - 51.250.76.41:9229
  - job_name: gitlab-rails
    metrics_path: "/-/metrics"
    static_configs:
      - targets:
        - 51.250.76.41
  - job_name: gitlab-sidekiq
    static_configs:
      - targets:
        - 51.250.76.41:8082
  - job_name: gitlab_exporter_database
    metrics_path: "/database"
    static_configs:
      - targets:
        - 51.250.76.41:9168
  - job_name: gitlab_exporter_sidekiq
    metrics_path: "/sidekiq"
    static_configs:
      - targets:
        - 51.250.76.41:9168
  - job_name: gitlab-gitaly
    static_configs:
      - targets:
        - 51.250.76.41:9236
  - job_name: gitlab-registry
    static_configs:
      - targets:
        - 51.250.76.41:5001
```

Далее, мы можем зайти на узел с системой мониторинга:

- `http://89.169.150.5:9090/targets` - интерфейс Prometheus
- `http://89.169.150.5:9100/metrics` - интерфейс Prometheus (Node Exporter)
- `http://89.169.150.5:9093/` - интерфейс Alert Manager
- `http://89.169.150.5:3000/` - на интерфейс Grafana



## ДЗ 22: Ansible #3

ДЗ во многом повторяет предыдущее, отличия в том, что в инфраструктуре формируется дополнительный хост мониторинга, и на нем настраивается Prometheus, Loki, Grafana.
Работа Ansible переведена на роли.

В каталоге `ansible/terraform` генерируется инфраструктура:

- выделяется статический IP адрес (для сетевого балансировщика на кластер Kubernetes)
- выделяется статический IP адрес (для сетевого балансировщика на систему мониторинга и логирования)
- сеть и подсеть
- группа безопасности с правилами

| Тип | Протокол | Диапазон портов | Тип источника | Источник | Описание |
|---|---|---|---|---|---|
| **IN** | TCP | 30000-32767 | CIDR | 0.0.0.0/0 | входящий трафик к сервисам |
| **IN** | TCP | 22 | CIDR | 0.0.0.0/0 | подключение по SSH |
| **IN** | TCP | 0-65535 | Проверка состояния балансировщика |  | сетевой балансировщик нагрузки |
| **IN** | Any | 0-65535 | Группа безопасности | Self | служебный трафик между мастером и узлами |
| **IN** | Any | 0-65535 | CIDR | 192.168.0.0/16 | трафик между pods |
| **IN** | Any | 0-65535 | CIDR | 172.16.0.0/24 | трафик между services |
| **IN** | TCP | 3000 | CIDR | 0.0.0.0/0 | входящий трафик к Grafana |
| **IN** | TCP | 9090 | CIDR | 0.0.0.0/0 | входящий трафик к Prometheus |
| **IN** | TCP | 9093 | CIDR | 0.0.0.0/0 | входящий трафик к Alertmanager |
| **IN** | TCP | 3100 | CIDR | 0.0.0.0/0 | входящий трафик к Loki |
| **OUT** | Any | 0-65535 | CIDR | 0.0.0.0/0 | весь исходящий трафик |

- ВМ бастиона (динамический WAN IP адрес)
- ВМ системы мониторинга и логирования (LAN IP адрес 10.20.30.10)
- ВМ мастера 1 кластера Kubernetes (LAN IP адрес 10.20.30.40)
- ВМ воркера 1 кластера Kubernetes (LAN IP адрес 10.20.30.101)
- ВМ воркера 2 кластера Kubernetes (LAN IP адрес 10.20.30.102)
- DNS с записью с именем кластера (нужно будет при инициализации кластера Kubernetes)

  - тип DNS `внутренний`
  - сеть `kuber-network`
  - тип записи `А`
  - IP адрес `10.20.30.40`

- сетевой балансировщик, со статическим WAN IP адресом, который проверяет жизнеспособность воркера 1 и воркера 2 кластера по портам 80 и 443

По итогу развертывания инфраструктуры Terraform создает динамический инвентарь - файл в каталоге `ansible/dynamic-inventory/`, который будет называться или **production** или **staging**.

Механизм формирования динамического инвентаря, как и в предыдущем ДЗ.

Дальнейшая настройка ВМ производится через Ansible. Для этого сформировано несколько ролей в каталоге `ansible/hw22/roles`:

- **Kubernetes** - центральная роль, запускает формирование Kubernetes кластера, инициализацию, связывание нод и т.д.
все роли имеют одинаковую структуру каталогов (формировалась структура командой `ansible-galaxy init <rolename>`):
  - `defaults` - переменные используемые в роли, их значения по умолчанию (не используется)
  - `files` - файлы конфигурации, манифесты и прочее, которые надо скопировать на хост
  - `handlers` - тут находятся задачи для перезапуска службы
  - `meta` - описание роли, метаданные
  - `tasks` - тут список задач, которые запускаются, чтобы достигнуть цели
  - `templates` - файлы шаблонов конфигураций и манифестов
  - `vars` - переменные используемые в роли

- **Cert-Manager** - роль, производящая установку в кластер Cert-Manager
- **Ingress-Nginx** - роль, производящая установку в кластер Ingress-Nginx
- **Kubernetes-Dashboard** - роль, производящая установку в кластер Dashboard
- **Node-Exporter** - роль, производящая установку в кластер Node-Exporter
- **Promtail** - роль, производящая установку в кластер Promtail
- **Yandex-Cloud-CSI** - роль, производящая установку в кластер CSI драйвера для работы с дисками в YC
- **Prometheus** - роль, производящая установку Prometheus и Alert Manager на хост мониторинга и логирования
- **Loki** - роль, производящая установку Loki на хост мониторинга и логирования
- **Tempo** - роль, производящая установку Tempo на хост мониторинга и логирования
- **App-Deploy** - роль, производящая установку в кластер нашего приложения


Отдельное исключение - установка **Grafana**. Т.к. просто так ее не поставишь, из репозитория качается deb-файл и устанавливается напрямую. Этот процесс описан просто скриптом `ansible/hw22/install_grafana.yml`.

Запуск плейбука производится командой:

```bash
ansible-playbook playbook.yml -l production --vault-password-file ansible-vault.txt
```

После запуска Terraform имеем:

```bash
$ terraform apply -var-file="terraform.tfvars"
...
Apply complete! Resources: 20 added, 0 changed, 0 destroyed.
```

После запуска Ansible имеем:

```bash
$ ansible-playbook playbook.yml -l production --vault-password-file ansible-vault.txt
...
2024-10-29 18:35:35,209 p=773366 u=dmitry n=ansible | PLAY RECAP ************************************************************************************************************************************************************************************************
2024-10-29 18:35:35,210 p=773366 u=dmitry n=ansible | production-kuber-master-1  : ok=99   changed=36   unreachable=0    failed=0    skipped=3    rescued=0    ignored=0   
2024-10-29 18:35:35,210 p=773366 u=dmitry n=ansible | production-kuber-worker-1  : ok=42   changed=27   unreachable=0    failed=0    skipped=10   rescued=0    ignored=0   
2024-10-29 18:35:35,210 p=773366 u=dmitry n=ansible | production-kuber-worker-2  : ok=42   changed=27   unreachable=0    failed=0    skipped=10   rescued=0    ignored=0   
2024-10-29 18:35:35,210 p=773366 u=dmitry n=ansible | production-monitor-host    : ok=44   changed=42   unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
```

Проверяем работоспособность приложения, отправкой REST-запроса:

```bash
$ curl -i "https://routetasker.51.250.69.177.nip.io/api/routetask?VGN=1000&boardID=777777777"
HTTP/2 200 
date: Tue, 29 Oct 2024 14:55:35 GMT
content-type: application/json
content-length: 122
strict-transport-security: max-age=31536000; includeSubDomains

{"order_number":11,"route_dir":1,"route_id":"1","table_number":104,"trip_id":"1","trip_number":12,"trip_short_name":"00"}
```


## ДЗ 21: Ansible #2

#### 1) Применение dynamic inventory в Ansible

Добавлен каталог `ansible/terraform`. В нем генерируется инфраструктура:

- выделяется статический IP адрес (для сетевого балансировщика)
- сеть и подсеть
- группа безопасности с правилами

| Тип | Протокол | Диапазон портов | Тип источника | Источник | Описание |
|---|---|---|---|---|---|
| **IN** | TCP | 30000-32767 | CIDR | 0.0.0.0/0 | входящий трафик к сервисам |
| **IN** | TCP | 22 | CIDR | 0.0.0.0/0 | подключение по SSH |
| **IN** | TCP | 0-65535 | Проверка состояния балансировщика |  | сетевой балансировщик нагрузки |
| **IN** | Any | 0-65535 | Группа безопасности | Self | служебный трафик между мастером и узлами |
| **IN** | Any | 0-65535 | CIDR | 192.168.0.0/16 | трафик между pods |
| **IN** | Any | 0-65535 | CIDR | 172.16.0.0/24 | трафик между services |
| **OUT** | Any | 0-65535 | CIDR | 0.0.0.0/0 | весь исходящий трафик |

- ВМ бастиона (динамический WAN IP адрес)
- ВМ мастера 1 кластера Kubernetes (LAN IP адрес 10.20.30.40)
- ВМ воркера 1 кластера Kubernetes (LAN IP адрес 10.20.30.101)
- ВМ воркера 2 кластера Kubernetes (LAN IP адрес 10.20.30.102)
- DNS с записью с именем кластера (нужно будет при инициализации кластера Kubernetes)

  - тип DNS `внутренний`
  - сеть `kuber-network`
  - тип записи `А`
  - IP адрес `10.20.30.40`

- сетевой балансировщик, со статическим WAN IP адресом, который проверяет жизнеспособность воркера 1 и воркера 2 кластера по портам 80 и 443

По итогу развертывания инфраструктуры Terraform создает динамический инвентарь - файл в каталоге `ansible/dynamic-inventory/`, который будет называться или **production** или **staging**.

Структура файла находится в темплейте `ansible/dynamic-inventory.tmpl`. Формируется инвентарь следующего вида:

```ini
[loadbalancer]
158.160.48.158

[bastion]
production-bastion-host ansible_host=84.252.129.182



[masters]
production-kuber-master-1 ansible_host=10.20.30.40

[masters:vars]
ansible_user=user
ansible_ssh_common_args='-o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=/dev/null -o ProxyCommand="ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -p 22 -W %h:%p -q bastion@84.252.129.182"'

[workers]
production-kuber-worker-1 ansible_host=10.20.30.101
production-kuber-worker-2 ansible_host=10.20.30.102

[workers:vars]
ansible_user=user
ansible_ssh_common_args='-o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=/dev/null -o ProxyCommand="ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -p 22 -W %h:%p -q bastion@84.252.129.182"'



[cluster:children]
masters
workers

[production:children]
masters
workers
```

Достигается это за счет следующего кода в файле `ansible/terraform/infra/infrastructure.tf`:

```hcl
resource "local_file" "hosts_ini" {
    filename = "../../../dynamic-inventory/${var.env}"
    content  = templatefile("../../../dynamic-inventory.tmpl",
        {
            env              = "${var.env}"
            nlb_wan_addr     = "${module.nlb_public_ip.address}"
            bastion_name     = "${module.bastion_host.name}"
            bastion_wan_addr = "${module.bastion_host.nat_ip_address}"
            master_0_name    = "${module.kuber_master_1.name}"
            master_0_ip      = "${module.kuber_master_1.ip_address}"
            worker_1_name    = "${module.kuber_worker_1.name}"
            worker_1_ip      = "${module.kuber_worker_1.ip_address}"
            worker_2_name    = "${module.kuber_worker_2.name}"
            worker_2_ip      = "${module.kuber_worker_2.ip_address}"
        }
    )
}
```

#### 2) Добавить возможность деплоя различных компонентов на разные окружение (staging/production)

В части разворачивания инфраструктуры Terraform - это достигается запуском соответствующего окружения (различаются конфигурацией ВМ):

- `ansible/terraform/environments/production`
- `ansible/terraform/environments/staging`

Ansible скрипты расположены в каталоге `ansible/hw21`. При запуске, он будет использовать динамический инвентарь, соответственно под разные окружение (**staging**/**production**). Чтобы выбирать тип окружения, команду надо запускать с указанием лимита:

```bash
ansible-playbook -l production <playbook.yaml>

ansible-playbook -l staging <playbook.yaml>
```

#### 3) Применение handler в Ansible

В процессе конфигурирования, Ansible будет устанавливать службы для развертывания кластера Kubernetes. В процессе, он будет вызывать обработчики для перезапуска, включения служб **containerd** и **kubelet**, обработчик обновления **systemctl daemon-reload**.

#### 4) Применение template в Ansible

В процессе конфигурирования, Ansible будет копировать на ВМ как готовые файлы (зачастую это yaml-файлы манифестов для Kubernetes) из каталога `ansible/hw21/files`.

Но также, потребуется перенести на ВМ файлы, которые нужно модифицировать в зависимости от значения WAN IP адреса сетевого балансировщика, развернутого в Yandex Cloud. Нужно будет подставить этот IP в манифесты для Ingress. Такие файлы Ansible будет брать из каталога `ansible/hw21/templates`. Например, чтобы получить запись URL вида `routetasker.{{ network_load_balancer_ip }}.nip.io`.

#### 5) Применение Vault в Ansible

В процессе разворачивания кластера Kubernetes, чтобы БД приложения могло делать **PersistentVolumeClaim** на выделение постоянного хранилища в Yandex Cloud, потребуется установить CSI драйвер от Yandex. А вместе с ним, нужно создать секрет для сервисного аккаунта, чтобы служба могла программно выделять себе ресурсы.

Это хорошее место, чтобы использовать Ansible-Vault.

Ранее был создан сервисный аккаунт **lachugin-otus-kubernetes-acc** с ролью `editor` для работы из Kubernetes. Для нового сервисного аккаунта получаем авторизованный ключ в формате JSON и помещаем его в файл `sa-key.json`:

```bash
yc iam key create -o sa-key.json --service-account-id <kuber-sa-id> --folder-id <folder-id> --format json
```

Чтобы не хранить этот файл в открытом виде, зашифруем его через Ansible-Vault. Зашифрованный файл располагается в `ansible/hw21/files/kuber-sa-key/sa-key.json`. Команда для шифрования файла:

```bash
ansible-vault encrypt sa-key.json
```

В процессе, Ansible-Vault спросит супер секретный пароль. Далее, этот файл с зашифрованными чувствительными данными можно поместить на ВМ с помощью задачи:

```yaml
    - name: Upload Yandex service account key file
      become_user: user
      become_method: sudo
      become: yes
      ansible.builtin.copy:
        src: './files/kuber-sa-key/sa-key.json'
        dest: '/tmp/'
        decrypt: yes
        mode: '0600'
        remote_src: false
```

Тут важен параметр **decrypt: yes**. Чтобы Ansible после копирования на ВМ расшифровал этот файл, кроме параметра **decrypt: yes**, нужно будет передать команде дополнительный параметр с файлом. где хранится важный пароль или с инструкцией, чтобы Ansible запросил ввод пароля.

```bash
ansible-playbook -l production --vault-password-file ansible-vault.txt <playbook.yaml>

ansible-playbook -l production --ask-vault-pass <playbook.yaml>
```

#### 6) Что делают скрипты Ansible

Написано 4 файла со скриптами:

- `ansible/hw21/1_pacakge_install.yaml`
тут производится установка Helm,
настройка системы (важные действия для работу кластера!),
установка необходимых служебных пакетов,
установка службы containerd,
установка kubeadm + kubelet, + kubectl

- `ansible/hw21/2_cluster_init.yaml`
тут инициализируется кластер (kubeadm init),
формируется конфиг Kubernetes (.kube/config),
устанавливается драйвер calico,
ставится Cert-Manager Controller
также, получается команда с токеном для подключения воркеров (kubeadm token create --print-join-command)

- `ansible/hw21/3_join_worker.yaml`
тут производится непосредственно подключение воркеров к кластеру, применяя команду с токеном, полученную ранее.
теперь кластер связан!

- `ansible/hw21/4_install_common_services.yaml`
тут в кластер ставится Ingress-Nginx Controller
ставится Cert-Issuer
ставится Kubernetes-Dashboard
ставится Kubernetes-Dashboard adminuser
ставится Kubernetes-Dashboard ingress
устанавливается Yandex CSI драйвер
создается серкет для сервисного аккаунта, чтобы Yandex CSI драйвер работал
ставятся манифесты для разворачивания приложения

Разворачивание происходит в несколько этапов:

- в каталоге `ansible/terraform/environments/production`

  - добавить в переменные окружения аутентификационные данные, это позволит не использовать provider "yandex" {} в коде:
  затем запуск Terraform

```bash
yc config profile activate terraform-acc
export YC_TOKEN=$(yc iam create-token)
export YC_CLOUD_ID=$(yc config get cloud-id)
export YC_FOLDER_ID=$(yc config get folder-id)
export YC_ZONE="ru-central1-a"


terraform init
terraform validate
terraform plan -var-file="terraform.tfvars"
terraform apply -var-file="terraform.tfvars"


...
Apply complete! Resources: 16 added, 0 changed, 0 destroyed.
```

- в каталоге `ansible/hw21` запустить плейбуки:

```bash
ansible-playbook -l production 1_pacakge_install.yaml
ansible-playbook -l production 2_cluster_init.yaml
ansible-playbook -l production 3_join_worker.yaml
ansible-playbook -l production --vault-password-file ansible-vault.txt 4_install_common_services.yaml
```

По окончании, если всё пройдет без ошибок, проверить работоспособность сервиса можно выполнив REST-запрос и получив ответ:

```bash
$ curl -i "https://routetasker.158.160.48.158.nip.io/api/routetask?VGN=1000&boardID=777777777"
HTTP/2 200 
date: Fri, 25 Oct 2024 12:58:52 GMT
content-type: application/json
content-length: 122
strict-transport-security: max-age=31536000; includeSubDomains

{"order_number":11,"route_dir":1,"route_id":"1","table_number":104,"trip_id":"1","trip_number":12,"trip_short_name":"00"}
```

Также можно зайти на ВМ мастер-ноды и проверить, что сервисы запущены:

```bash
user@kuber-master-1:~$ kubectl get all -n routetasker
NAME                                      READY   STATUS    RESTARTS      AGE
pod/routetasker-db-74dcbd44fc-c4kq8       1/1     Running   0             80s
pod/routetasker-server-55774c77d8-rgkc8   1/1     Running   3 (38s ago)   79s

NAME                                 TYPE        CLUSTER-IP    EXTERNAL-IP   PORT(S)    AGE
service/routetasker-db-service       ClusterIP   172.16.0.52   <none>        5432/TCP   89s
service/routetasker-server-service   ClusterIP   172.16.0.50   <none>        5050/TCP   86s

NAME                                 READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/routetasker-db       1/1     1            1           89s
deployment.apps/routetasker-server   1/1     1            1           87s

NAME                                            DESIRED   CURRENT   READY   AGE
replicaset.apps/routetasker-db-74dcbd44fc       1         1         1       88s
replicaset.apps/routetasker-server-55774c77d8   1         1         1       87s
```



## ДЗ 20: Ansible #1

В инфраструктуре Yandex Cloud создана ВМ (в нашем случае, IP 89.169.134.243). С ней будем экспериментировать далее, знакомясь с IaaC через Ansible.

Чтобы воспользоваться таской для запуска **docker compose**, нужно обновить плагины

```bash
ansible-galaxy collection install community.docker
ansible-galaxy collection list
```

В каталоге `ansible/hw20` располагаются файлы:

- `ansible.cfg` - хранит конфигурацию ansible
- `ansible.log` - файл лога выполнения ansible
- `hosts.ini` - файл инвентаря со списком ВМ для настройки
- `main.yml` - основной playbook-файл для запуска настройки
- `ansible-playbook.sh` - скрипт для запуска ansible, предварительно загружает переменные окружения из `./files/.env`

Для запуска плейбука с настройкой в каталоге запустить скрипт командой:

```bash
ansible-playbook.sh main.yml
```

После запуска Ansible у нас будет установленная и настроенная на указанной инфраструктуре система Docker, которая стянет с Yandex Container Registry требуемые образы контейнеров и развернет их.

Получаем следующее:

```text
PLAY RECAP ******************************************************************************************************************
test_1                     : ok=17   changed=11   unreachable=0    failed=0    skipped=0    rescued=0    ignored=0
```

Проверить, что всё запущено, можно отправив REST запрос и получив ответ

```bash
$ curl -X GET -i "http://89.169.134.243:5050/api/routetask?VGN=1000&boardID=777777777"
HTTP/1.1 200 OK
Server: Werkzeug/3.0.4 Python/3.10.15
Date: Fri, 18 Oct 2024 13:31:05 GMT
Content-Type: application/json
Content-Length: 122
Connection: close

{"order_number":11,"route_dir":1,"route_id":"1","table_number":104,"trip_id":"1","trip_number":12,"trip_short_name":"00"}
```



## ДЗ 19: Terraform #3

Изменения в **.gitlab-ci.yml**:

- в стадию `verify` добавил новую задачу `verify-terraform-job`.  
задача запускается автоматически, не зависит ни от чего. не создает после себя артефактов.  
в ней выполняются следующие шаги

```bash
gitlab-terraform init -reconfigure -backend-config="access_key=$ACCESS_KEY" -backend-config="secret_key=$SECRET_KEY"
gitlab-terraform validate
```

- в стадию `build` добавил новую задачу `build-terraform-job`.  
задача запускается в ручном режиме, зависит от успешного выполнения **verify-terraform-job**. создает артефакты в виде подготовленного плата развертывания.  
в ней выполняются следующие шаги

```bash
gitlab-terraform plan -var-file="terraform.tfvars"
gitlab-terraform plan-json -var-file="terraform.tfvars"
```

- в стадию `deploy` добавил новую задачу `deploy-terraform-job`.  
задача запускается в ручном режиме, зависит от успешного выполнения **build-terraform-job**. не создает после себя артефактов.  
в ней выполняются следующие шаги

```bash
gitlab-terraform apply
```

- добавлена новая стадия `clear` с задачей `clear-terraform-job`.  
цель задаи - свернуть созданную на предыдущем этапе инфраструктуру. не создает после себя артефактов.  
в ней выполняются следующие шаги

```bash
gitlab-terraform destroy
```

Таким образом, изменения автоматизируют CI/CD шагов, выполненных по ДЗ 18.

Надо отметить, что в GitLab добавлен ряд переменных окружений:

- `ACCESS_KEY` (преобразовывается в `AWS_ACCESS_KEY_ID`) и `SECRET_KEY` (преобразовывается в `AWS_SECRET_ACCESS_KEY`) - для того, чтобы состояние могло сохраняться в S3 бакете
- `YC_CLOUD_ID`, `YC_FOLDER_ID`, `YC_ZONE` - чтобы могли выполняться операции с Yandex Cloud по развертыванию нужной инфраструктуры
- `YC_TOKEN` - чтобы действия по развертыванию инфраструктуры могли выполняться от лица сервисного аккаунта (нужно помнить, что токет выдается на 12 часов и протухает, его надо обновлять)



## ДЗ 18: Terraform #2

Привязка окружений к коду реализована путем размещения отдельных конфигураций для каждого окружения в каталоге `/terraform/hw18/environments`. А общие модули для работы с ресурсами облачного провайдера распределены по подкаталогам в `/terraform/hw18/modules`. Это соответствует рекомендациям из книги ***Евгений Брикман — Terraform: инфраструктура на уровне кода. — СПб.: Питер, 2020***.

В каждой конфигурации определяется отдельный backend для хранения tfstate в Yandex Cloud. Для сохранения состояния в бекэнде, создаем бакет [тык](https://yandex.cloud/ru/docs/storage/operations/buckets/create) с именем **routetasker-terraform**. Там будет сохраняться файл состояния:

- `staging.tfstate` - для окружений **stagging**
- `production.tfstate` - для окружений **production**

Настраивается помещение tfstate в S3 хранилище так

```terraform
terraform {
    backend "s3" {
        endpoints = {
            s3 = "https://storage.yandexcloud.net"
        }
        region  = "ru-central1"
        bucket  = "routetasker-terraform"
        key     = "production.tfstate"

        skip_region_validation      = true
        skip_credentials_validation = true
        skip_requesting_account_id  = true
        skip_s3_checksum            = true
    }
}
```

В идеале обе среды (production и stagging) должны быть почти идентичными, хотя, чтобы сэкономить, для среды финального тестирования важно инициализировать чуть меньше серверов (или серверы меньшего размера). В нашем случае, production и stagging окружения будут отличаться:

- именем всех создаваемых рсурсов (префикс)
- типом и мощностью ресурсов ВМ

По ДЗ 17 был создан специальный аккаунт **lachugin-otus-terraform-acc** с ролью **editor**. Для этого сервисного аккаунта получаем статический ключ доступа [тык](https://yandex.cloud/ru/docs/iam/operations/sa/create-access-key), для него был сохранен сервисный ключ `terraform-acc-key.json`.

Добавлены в переменные окружения идентификатор ключа и секретный ключ:

```bash
export ACCESS_KEY="<идентификатор_ключа>"
export SECRET_KEY="<секретный_ключ>"
```

Добавлены в переменные окружения аутентификационные данные, это позволит не использовтать `provider "yandex" {}` в коде:

```bash
yc config profile activate terraform-acc
export YC_TOKEN=$(yc iam create-token)
export YC_CLOUD_ID=$(yc config get cloud-id)
export YC_FOLDER_ID=$(yc config get folder-id)
export YC_ZONE="ru-central1-a"
```

Для валидации и развертывания можно выполнить следующие команды (с файле **terraform.tfvars** хранятся чувствительный денные, он добавлен в .gitignore)

```bash
terraform init -backend-config="access_key=$ACCESS_KEY" -backend-config="secret_key=$SECRET_KEY"
terraform validate
terraform plan -var-file="terraform.tfvars"
terraform apply -var-file="terraform.tfvars"
```

Для сворачивания инфраструктуры выполнить команды

```bash
terraform destroy
```

В каталоге `terraform/hw18/` располагаются следующие подкаталоги:

- `environments` - тут располагаются описанания для **stagging** и **production** окружений. Окружения используют модуль **infra**, каждый вызывает его со своим набором параметров.  
Из конкретного окружения и начинается запуск скрипта Terraform
- `infra` - тут располагается скрипт, который формирует структуру инфраструктуры
- `modules` - тут располагается набор ресурсов, готорым пользуемся в инфраструктуре

Содержимое `terraform/hw18/modules/`:

- `address` - создает ресурс **yandex_vpc_address**, для получения статического IP-адреса
- `dns_record` - создает ресурс **yandex_dns_recordset**, для получения отдельных DNS записей с доменными именами
- `dns_zone` - создает ресурс **yandex_dns_zone**, для получения DNS зоны
- `network` - создает ресурс **yandex_vpc_network**, для получения виртуальной сети
- `sg` - создает ресурс **yandex_vpc_security_group**, для получения группы безопасности
- `sg_rule` - создает ресурс **yandex_vpc_security_group_rule**, для получения обдельных правил и привязки их к группе безовасности
- `subnetwork` - создает ресурс **yandex_vpc_subnet**, для получения IP-подсетей в рамках одной сети
- `vm` - создает ресурс **yandex_compute_instance**, для получения непосредственно инстенса виртуальной машины

Инфраструктура имеет следующую структуру:

- создается два статических IP-адреса.  
один для бастионного хоста  
один для сетевого балансировщика
- для бастионного хоста создается две сети.  
одна публичная  
одна приватная
- для каждой сети создается своя подсеть.  
в публичной подсети: адреса из пула 10.10.11.0/28  
в приватной подсети: адреса из пула 10.10.10.0/24
- для каждой подсети создается группа безопасности для бастионного хоста. в ней разрешается прохождение только SSH трафика (входящий и исходящий).
- наконец, создается Бастионный хост, через него производится доступ по SSH ко всем хостам.  
интерфейс 0: в сторону внешней сети, слушает только SSH (статический внешний IP)  
интерфейс 1: в подсети внутренней сети, разрешена только SSH (фиксированный локальный IP 10.10.10.10)
- создается специальная сеть для хостов кластера Kubernetes
- для сети кластера Kubernetes создается подсеть. адреса из пула 10.20.30.0/24
- для подсети создается группа безопасности со следующим набором правил  
`egress -- ANY -- 0-65535 -- CIDR 0.0.0.0/0 -- Весь исходящий трафик от сервисов`  
`ingress -- TCP -- 30000-32767 -- CIDR 0.0.0.0/0 -- Весь входящий трафик к сервисам`  
`ingress -- TCP -- 0-65535 -- loadbalancer_healthchecks -- Сетевой балансировщик нагрузки`  
`ingress -- ANY -- 0-65535 -- self_security_group -- Служебный трафик между мастером и узлами`  
`ingress -- ANY -- 0-65535 -- 192.168.0.0/16 -- Трафик между pods`  
`ingress -- ANY -- 0-65535 -- 172.16.0.0/24 -- Трафик между services`
- создается ВМ с мастер-нодой  
интерфейс 0: в сторону бастиона, группа безопасности с доступом по SSH (динамический локальный IP)
интерфейс 1: в подсети кластера кубернетиса (фиксированный локальный IP 10.20.30.40)
- создается ВМ с воркер-нодой 1  
интерфейс 0: в сторону бастиона, группа безопасности с доступом по SSH (динамический локальный IP)
интерфейс 1: в подсети кластера кубернетиса (фиксированный локальный IP 10.20.30.101)
- создается ВМ с воркер-нодой 2  
интерфейс 0: в сторону бастиона, группа безопасности с доступом по SSH (динамический локальный IP)
интерфейс 1: в подсети кластера кубернетиса (фиксированный локальный IP 10.20.30.102)
- создается внутренняя DNS зона, с правилом типа A на доменное имя для кластера Kubernetes в сети кластера Kubernetes.  
формат **profuction-kuber-cluster.ru-central1.internal.**  
указывает на фиксированный IP-адрес 10.20.30.40 мастер ноды

В данном случае, подразомевается что будем разворачивать self-installed Kubernetes, а не пользоваться сервисом от Yandex Cloud. Однако через Terraform производится только подготовка инфраструктуры. Поэтому создаем только виртуальные машины, сети, группы безопасности и т.д.

Чтобы зайти на бастионный хост или через него прыгнуть на внутренние ВМ по SSH, выполняются команды (для примера в данном случае IP такие):

```bash
ssh bastion@89.169.140.57

ssh -J bastion@89.169.140.57 user@10.10.10.33

ssh -J bastion@89.169.140.57 user@10.10.10.30

ssh -J bastion@89.169.140.57 user@10.10.10.28
```



## ДЗ 17: Terraform #1

На локальной машине установлен terraform из зеркала по инструкции [тык](https://yandex.cloud/ru/docs/tutorials/infrastructure-management/terraform-quickstart).

- скачан с зеркала архив **terraform_1.9.6_linux_amd64.zip**, бинарник распакован и помещен в `/usr/bin/`, чтобы был доступен по пути PATH
- создан сервисный аккаунт **lachugin-otus-terraform-acc** с ролью **editor**
- для него был получен сервисный ключ `terraform-acc-key.json`

```bash
yc iam key create \
  --service-account-id <идентификатор_сервисного_аккаунта> \
  --folder-id <идентификатор_каталога_с_сервисным_аккаунтом> \
  --output terraform-acc-key.json
```

В yc-cli на локальной машине настроен сервисный профиль

```bash
yc config profile create terraform-acc
yc config set service-account-key terraform-acc-key.json
yc config set cloud-id <идентификатор_облака>
yc config set folder-id <идентификатор_каталога>
```

Настроен файл `~/.terraformrc` на работу с зеркалом:

```bash
provider_installation {
  network_mirror {
    url = "https://terraform-mirror.yandexcloud.net/"
    include = ["registry.terraform.io/*/*","registry.opentofu.org/*/*"]
  }
  direct {
    exclude = ["registry.terraform.io/*/*","registry.opentofu.org/*/*"]
  }
}
```

Добавлены аутентификационные данные в переменные окружения:

```bash
export YC_TOKEN=$(yc iam create-token)
export YC_CLOUD_ID=$(yc config get cloud-id)
export YC_FOLDER_ID=$(yc config get folder-id)
```

В задании развернута инфраструктура в Yandex Cloud с помощью инструмента Terraform аналогичная инфраструктуре из **ДЗ 3** с бастионным хостом.

Информацию можно посмотреть в каталоге `terraform/hw17/`. Проект разбит на несколько файлов:

- **provider.tf** - объявляет необходимого провайдера, ID облака и каталога, зону доступности, в которой будет произведено развертывание, а также специальный аутентификационный ключ для сервисного аккаунта.
- **locals.tf** - объявляет локальные общие переменные для проекта (ID облака и каталога - изменены).
- **output.tf** - объявляет некоторые переменные, которые хотелось бы видеть после выполнения развертывания (это имя бастионного инстанса и его внешний IP-адрес, а также имя скрытого хоста и его внутренний IP-адрес).
- **main.tf** - объявляет необходимые ресурсы для развертывания проекта.

Для валидации и развертывания можно выполнить следующие команды

```bash
terraform init
terraform validate
terraform plan
terraform apply
```

Если согласиться, начинается развертывание, вывод должен завершиться следующим образом:

```bash
Do you want to perform these actions?
  Terraform will perform the actions described above.
  Only 'yes' will be accepted to approve.

  Enter a value: yes

yandex_vpc_network.bastion_ext_net: Creating...
yandex_vpc_network.bastion_int_net: Creating...
yandex_vpc_address.bastion_public_ip: Creating...
yandex_vpc_address.bastion_public_ip: Creation complete after 2s [id=e9bq2v16dv7td64v46fk]
yandex_vpc_network.bastion_int_net: Creation complete after 3s [id=enp2i0n6dapsge54l4s2]
yandex_vpc_subnet.bastion_int_subnet: Creating...
yandex_vpc_security_group.bastion_int_sg: Creating...
yandex_vpc_subnet.bastion_int_subnet: Creation complete after 1s [id=e9buu5fsbnea5fa9b84g]
yandex_vpc_security_group.bastion_int_sg: Creation complete after 2s [id=enpb282s1r3ghruhifam]
yandex_compute_instance.hidden: Creating...
yandex_vpc_network.bastion_ext_net: Creation complete after 8s [id=enprv7pn6efid2o5us1a]
yandex_vpc_subnet.bastion_ext_subnet: Creating...
yandex_vpc_security_group.bastion_ext_sg: Creating...
yandex_vpc_subnet.bastion_ext_subnet: Creation complete after 0s [id=e9b3osph8bh9v4i1r28d]
yandex_vpc_security_group.bastion_ext_sg: Creation complete after 1s [id=enptomo9s3l3qklqbs2d]
yandex_compute_instance.bastion: Creating...
yandex_compute_instance.hidden: Still creating... [10s elapsed]
yandex_compute_instance.bastion: Still creating... [10s elapsed]
yandex_compute_instance.hidden: Still creating... [20s elapsed]
yandex_compute_instance.bastion: Still creating... [20s elapsed]
yandex_compute_instance.hidden: Still creating... [30s elapsed]
yandex_compute_instance.bastion: Still creating... [30s elapsed]
yandex_compute_instance.hidden: Still creating... [40s elapsed]
yandex_compute_instance.bastion: Still creating... [40s elapsed]
yandex_compute_instance.hidden: Still creating... [50s elapsed]
yandex_compute_instance.hidden: Creation complete after 50s [id=fhm1t81p5e0v7u7acg7q]
yandex_compute_instance.bastion: Still creating... [50s elapsed]
yandex_compute_instance.bastion: Creation complete after 56s [id=fhmb1upi5c65q1thufni]

Apply complete! Resources: 9 added, 0 changed, 0 destroyed.

Outputs:

bastion_instance_name = "bastion-host"
bastion_ip_address = "89.169.135.47"
hidden_instance_name = "hidden-host"
hidden_ip_address = "172.16.16.14"
```

Теперь, когда инфраструктура была развернута с помощью Terraform, и мы знаем IP-адреса тачек, можно зайти по SSH на бастионный хост. А также проскочить через него на скрытую виртуальную машину.  
Для этого используются команды:

```bash
ssh bastion@89.169.135.47

ssh -J bastion@89.169.135.47 user@172.16.16.14
```

По окончании, не забыть удалить инфраструктуру:

```bash
terraform destroy
```



## ДЗ 16: Kubernetes && Monitoring

Использован тот же кластер Kubernetes, который был развернут в предыдущих ДЗ.

Потребуется установить **helm** на мастер-ноде:

```bash
curl https://baltocdn.com/helm/signing.asc | gpg --dearmor | sudo tee /usr/share/keyrings/helm.gpg > /dev/null
sudo apt-get install apt-transport-https --yes
echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/helm.gpg] https://baltocdn.com/helm/stable/debian/ all main" | sudo tee /etc/apt/sources.list.d/helm-stable-debian.list
sudo apt-get update
sudo apt-get install -y helm
```

Создать неймспейс для работы системы мониторинга

```bash
kubectl create namespace monitoring
```

Добавить в Helm официальный репозиторий. Для установки Prometheus в кластер k8s, нам потребуется установить чарт **prometheus-community/kube-prometheus-stack** [тык](https://selectel.ru/blog/tutorials/monitoring-in-k8s-with-prometheus/).

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm search repo prometheus-community
```

Выполнить установку **kube-prometheus-stack** в кластер:

```bash
helm install kube-prom-stack prometheus-community/kube-prometheus-stack -n monitoring -f values.yaml
NAME: kube-prom-stack
LAST DEPLOYED: Sun Sep 29 17:08:01 2024
NAMESPACE: monitoring
STATUS: deployed
REVISION: 1
NOTES:
kube-prometheus-stack has been installed. Check its status by running:
  kubectl --namespace monitoring get pods -l "release=kube-prom-stack"

Visit https://github.com/prometheus-operator/kube-prometheus for instructions on how to create & configure Alertmanager and Prometheus instances using the Operator.
```

Убедиться, что пакет установлен

```bash
kubectl -n monitoring get pods -l "release=kube-prom-stack"
NAME                                                 READY   STATUS    RESTARTS   AGE
kube-prom-stack-kube-prome-operator-668db7c-z8htx    1/1     Running   0          114s
kube-prom-stack-kube-state-metrics-775bc5d9f-9t4pg   1/1     Running   0          114s
kube-prom-stack-prometheus-node-exporter-5cxcb       1/1     Running   0          114s
kube-prom-stack-prometheus-node-exporter-9blhl       1/1     Running   0          114s
kube-prom-stack-prometheus-node-exporter-rd25b       1/1     Running   0          114s
```

Копируем на мастер-ноду файл Ingrss-объекта из файла `kubernetes/monitoring/01_kube-state-ingress.yaml` и применяем его:

```bash
kubectl apply -f 01_kube-state-ingress.yaml
```

По итогу создастся два Ingress правила, который маршрутизируют запросы:

- по [адресу](http://grafana.51.250.41.0.nip.io) доступен графический интерфейс Grafana. Логинимся и смотрим на дашборды кластера

```text
login: admin
password: prom-operator
```

- по [адресу](http://prometeus.51.250.41.0.nip.io) доступен графический интерфейс Prometeus. Входв него без логина и пароля.




## ДЗ 15: Kubernetes && GitLab CI/CD

Сформируем каталог с файлами для Helm Chart нашего сервиса `kubernetes/helm-chart-routetasker-service/`. Для этого потребуется выполнить команду:

```bash
helm create routetasker-service-chart
Creating routetasker-service-chart
```

В результате Helm сформирует заготовку. Перерабатываем заготовку, избавляемся от ненужных файлов.  
Далее, нужно будет переместить в `kubernetes/helm-chart-routetasker-service/templates/` файлы из `kubernetes/deploy_app/` и немного их шаблонизировать.

Необходимые параметры будут вынесены в файл `kubernetes/helm-chart-routetasker-service/values.yaml`.

Далее, добавим в `.gitlab-ci.yml` новый этап **verify-helm-job** стадии **verify**, в котором будет запускаться Helm-линтер.  
Сделаем все стадии запускаемыми только в ручном режиме, чтобы не нагенерировать кучу образов.  
Также сделаем **verify-helm-job** началом новой цепочки, независимой от других, чтобы сборка образов из исходников не зависела от сборки Helm.

Добавлен этап **build-helm-job** в стадию **build**, в виде независимого этапа, продолжающегося после успешного выполнения линтинга Helm чарта. На этом этапе происходит сборка самого Helm чарта сервиса, а также его помещение Container Registry в Yandex Clound.  
**Примечание:** Чтобы запушить Helm chart нужно получать временный IAM токен и регистрироваться в хранилище, нужно помнить, что IAM токен - временный, на 12 часов. Сейчас он занесен в переменную окружения GitLab CI **TEMP_IAM_TOKEN**, не забывать обновлять эту переменную

```bash
yc iam create-token
```

Далее, надо подключить кластер Kubernetes к GitLab. Для этого сначала через **kuber-agent** свяжем их вместе [тык](https://yandex.cloud/ru/docs/managed-kubernetes/operations/applications/gitlab-agent?utm_referrer=about%3Ablank)

- в репозитории создаем пустой файл `.gitlab/agents/kuber-agent/config.yaml`
- в интерфейсе GitLab на панели слева переходим в **Operate --> Kubernetes clusters**
- нажимаем **Connect a cluster** и выбираем в списке **kuber-agent**
- нажимаем на **Register**, далее сохраняем инструкции по установке Helm chart, которые предлагает GitLab
- заходим на мастер-ноду кластера и применяем команды

```bash
helm repo add gitlab https://charts.gitlab.io
helm repo update
helm upgrade --install kuber-agent gitlab/gitlab-agent \
    --namespace gitlab-agent-kuber-agent \
    --create-namespace \
    --set image.tag=v17.3.1 \
    --set config.token=glagent-U66FwEdz2pzaF1ifsG8daB8pLggyZetop6c89zwLXtF-uM4WzQ \
    --set config.kasAddress=ws://51.250.76.41/-/kubernetes-agent/

"gitlab" has been added to your repositories
Hang tight while we grab the latest from your chart repositories...
...Successfully got an update from the "kubernetes-dashboard" chart repository
...Successfully got an update from the "prometheus-community" chart repository
...Successfully got an update from the "gitlab" chart repository
Update Complete. ⎈Happy Helming!⎈
Release "kuber-agent" does not exist. Installing it now.
NAME: kuber-agent
LAST DEPLOYED: Mon Sep 30 15:00:26 2024
NAMESPACE: gitlab-agent-kuber-agent
STATUS: deployed
REVISION: 1
TEST SUITE: None
NOTES:
Thank you for installing gitlab-agent.

Your release is named kuber-agent.

## Changelog

### 1.17.0

- The default replica count has been increased from `1` to `2` to allow a zero-downtime upgrade experience.
  You may use `--set replicas=1` to restore the old default behavior.
```

- в интерфейсе GitLab через некоторое время **kuber-agent** отметится как `Connected`

Далее развернем в кластере GitLab Runner, запускать автоматизированные сборки внутри кластера, и подключим его к GitLab [тык](https://yandex.cloud/ru/docs/managed-kubernetes/operations/applications/gitlab-runner)

- в интерфейсе GitLab на панели слева в проекте переходим в **Settings** и выбераем пункт **CI/CD**
- в блоке **Runners** нажимаем кнопку **New project runner** и создайте новый GitLab Runner (с тегом **kuber**)
- сохраняем предложенные Url и Token
- скопировать на мастер-ноду файл `kubernetes/gitlab_runner/values.yaml` (в файле настроен **gitlabUrl** и **runnerToken**, полученные в интерфесе GitLab)
- заходим на мастер-ноду кластера и применяем команды

```bash
helm pull oci://cr.yandex/yc-marketplace/yandex-cloud/gitlab-org/gitlab-runner/chart/gitlab-runner \
  --version 0.54.0-8 \
  --untar && \
helm install --namespace gitlab-ci-runner --create-namespace gitlab-runner -f values.yaml gitlab/gitlab-runner

NAME: gitlab-runner
LAST DEPLOYED: Mon Sep 30 15:47:02 2024
NAMESPACE: gitlab-ci-runner
STATUS: deployed
REVISION: 1
TEST SUITE: None
NOTES:
Your GitLab Runner should now be registered against the GitLab instance reachable at: "http://51.250.76.41"

Runner namespace "gitlab-ci-runner" was found in runners.config template.
```

- **ПРИМЕЧАНИЕ**: посл этого почему то ругается на  
`Error: query: failed to query with labels: secrets is forbidden: User "system:serviceaccount:gitlab-ci-runner:default" cannot list resource "secrets" in API group "" in the namespace "test-namespace"`  
это проиходит, потому что используется пользователь **default** и чтобы исправить разрешения его роли,  надо скопировать на мастер-ноду файл `kubernetes/gitlab_runner/fix-sa-forbidden.yaml` и применить его:

```bash
kubectl apply -f fix-sa-forbidden.yaml
serviceaccount/gitlab-runner configured
clusterrole.rbac.authorization.k8s.io/gitlab-runner created
clusterrolebinding.rbac.authorization.k8s.io/gitlab-runner created
```

- в интерфейсе GitLab через некоторое время Runner с тегом **kuber** отметится как `Connected`

Далее, добавим в `.gitlab-ci.yml` новый этап **deploy-helm-job** стадии **deploy**, в виде независимого этапа, продолжающегося после успешного выполнения сборки Helm чарта. На этом этапе происходит установка Helm чарта в кластер, в тестовом неймспейсе **test-namespace** с тестовым именем релиза **test-routetasker-service**.

После успешного выполнения, можно зайти на мастер-ноду и проверить наличие развернутого набора объектов сервиса **test-routetasker-service** в отдельном неймспейте **test-namespace**

```bash
user@kuber-master-0:~$ kubectl get secrets -n test-namespace
NAME                                             TYPE                             DATA   AGE
registry-yc-secret                               kubernetes.io/dockerconfigjson   1      7m4s
sh.helm.release.v1.test-routetasker-service.v1   helm.sh/release.v1               1      7m4s
sh.helm.release.v1.test-routetasker-service.v2   helm.sh/release.v1               1      6m7s
test-routetasker-service-secret                  Opaque                           1      7m4s
test-routetasker-service-secret-key-wbsbr        Opaque                           1      5m38s

user@kuber-master-0:~$ kubectl get configmaps -n test-namespace
NAME                                 DATA   AGE
kube-root-ca.crt                     1      34m
test-routetasker-service-configmap   1      7m49s

user@kuber-master-0:~$ kubectl get pv -n test-namespace
NAME                                       CAPACITY   ACCESS MODES   RECLAIM POLICY   STATUS   CLAIM                                              STORAGECLASS     VOLUMEATTRIBUTESCLASS   REASON   AGE
pvc-bbe895d2-5b50-43b1-8fb8-58d6fac4b4e0   1Gi        RWO            Delete           Bound    test-namespace/test-routetasker-service-db-claim   yc-network-hdd   <unset>                          7m41s

user@kuber-master-0:~$ kubectl get pvc -n test-namespace
NAME                                STATUS   VOLUME                                     CAPACITY   ACCESS MODES   STORAGECLASS     VOLUMEATTRIBUTESCLASS   AGE
test-routetasker-service-db-claim   Bound    pvc-bbe895d2-5b50-43b1-8fb8-58d6fac4b4e0   1Gi        RWO            yc-network-hdd   <unset>                 9m6s

user@kuber-master-0:~$ kubectl get ingress -n test-namespace
NAME                               CLASS    HOSTS                                         ADDRESS   PORTS     AGE
cm-acme-http-solver-cgtz8          <none>   test-routetasker-service.51.250.41.0.nip.io             80        7m50s
test-routetasker-service-ingress   nginx    test-routetasker-service.51.250.41.0.nip.io             80, 443   8m32s

user@kuber-master-0:~$ kubectl get deployments -n test-namespace
NAME                              READY   UP-TO-DATE   AVAILABLE   AGE
test-routetasker-service-db       1/1     1            1           10m
test-routetasker-service-server   1/1     1            1           10m

user@kuber-master-0:~$ kubectl get services -n test-namespace
NAME                                      TYPE        CLUSTER-IP     EXTERNAL-IP   PORT(S)          AGE
cm-acme-http-solver-8589d                 NodePort    172.16.0.19    <none>        8089:32585/TCP   8m47s
test-routetasker-service-db-service       ClusterIP   172.16.0.234   <none>        5432/TCP         10m
test-routetasker-service-server-service   ClusterIP   172.16.0.226   <none>        5050/TCP         10m

user@kuber-master-0:~$ kubectl get pods -n test-namespace
NAME                                               READY   STATUS    RESTARTS      AGE
cm-acme-http-solver-g767b                          1/1     Running   0             9m16s
test-routetasker-service-db-85c4dcf9fc-vl69f       1/1     Running   0             10m
test-routetasker-service-server-58945d4fc6-jrdwx   1/1     Running   4 (10m ago)   10m


user@kuber-master-0:~$ kubectl describe pods routetasker-db-565588794c-v922w  -n test-namespace
Name:             test-routetasker-service-db-85c4dcf9fc-vl69f
Namespace:        test-namespace
Priority:         0
Service Account:  default
Node:             kuber-worker-2/10.20.30.102
Start Time:       Mon, 30 Sep 2024 17:50:23 +0000
Labels:           app=test-routetasker-service-db
                  pod-template-hash=85c4dcf9fc
Annotations:      cni.projectcalico.org/containerID: faa316de099e871059d77f242e922fcd1cd92c21be62b7153b82307f958c2a30
                  cni.projectcalico.org/podIP: 192.168.164.252/32
                  cni.projectcalico.org/podIPs: 192.168.164.252/32
Status:           Running
IP:               192.168.164.252
IPs:
  IP:           192.168.164.252
Controlled By:  ReplicaSet/test-routetasker-service-db-85c4dcf9fc
Containers:
  test-routetasker-service-db:
    Container ID:   containerd://4ad54ad0a55dfca2135739401d2f7bee89927e2b125e067e5b02f849a0f321af
    Image:          cr.yandex/crpdugj0tquhf6pqn9d6/route-tasker-db:20240929T191356
    Image ID:       cr.yandex/crpdugj0tquhf6pqn9d6/route-tasker-db@sha256:69dc3ea025b4df160498692a013df0f6271401bf4a0f90211be401c6e61f9916
    Port:           5432/TCP
    Host Port:      0/TCP
    State:          Running
      Started:      Mon, 30 Sep 2024 17:51:03 +0000
    Ready:          True
    Restart Count:  0
    Environment:
      DB_TABLE:           <set to the key 'db_table_name' of config map 'test-routetasker-service-configmap'>  Optional: false
      POSTGRES_PASSWORD:  <set to the key 'db_password' in secret 'test-routetasker-service-secret'>           Optional: false
    Mounts:
      /var/lib/postgresql/data from test-routetasker-service-db-volume (rw,path="db")
      /var/run/secrets/kubernetes.io/serviceaccount from kube-api-access-vhhvx (ro)
Conditions:
  Type                        Status
  PodReadyToStartContainers   True 
  Initialized                 True 
  Ready                       True 
  ContainersReady             True 
  PodScheduled                True 
Volumes:
  test-routetasker-service-db-volume:
    Type:       PersistentVolumeClaim (a reference to a PersistentVolumeClaim in the same namespace)
    ClaimName:  test-routetasker-service-db-claim
    ReadOnly:   false
  kube-api-access-vhhvx:
    Type:                    Projected (a volume that contains injected data from multiple sources)
    TokenExpirationSeconds:  3607
    ConfigMapName:           kube-root-ca.crt
    ConfigMapOptional:       <nil>
    DownwardAPI:             true
QoS Class:                   BestEffort
Node-Selectors:              <none>
Tolerations:                 node.kubernetes.io/not-ready:NoExecute op=Exists for 300s
                             node.kubernetes.io/unreachable:NoExecute op=Exists for 300s
Events:
  Type     Reason                  Age                From                     Message
  ----     ------                  ----               ----                     -------
  Normal   Scheduled               10m                default-scheduler        Successfully assigned test-namespace/test-routetasker-service-db-85c4dcf9fc-vl69f to kuber-worker-2
  Warning  FailedAttachVolume      10m (x6 over 10m)  attachdetach-controller  AttachVolume.Attach failed for volume "pvc-bbe895d2-5b50-43b1-8fb8-58d6fac4b4e0" : persistentvolume "pvc-bbe895d2-5b50-43b1-8fb8-58d6fac4b4e0" not found
  Normal   SuccessfulAttachVolume  10m                attachdetach-controller  AttachVolume.Attach succeeded for volume "pvc-bbe895d2-5b50-43b1-8fb8-58d6fac4b4e0"
  Normal   Pulling                 10m                kubelet                  Pulling image "cr.yandex/crpdugj0tquhf6pqn9d6/route-tasker-db:20240929T191356"
  Normal   Pulled                  10m                kubelet                  Successfully pulled image "cr.yandex/crpdugj0tquhf6pqn9d6/route-tasker-db:20240929T191356" in 1.255s (1.255s including waiting). Image size: 96883883 bytes.
  Normal   Created                 10m                kubelet                  Created container test-routetasker-service-db
  Normal   Started                 10m                kubelet                  Started container test-routetasker-service-db
```



## ДЗ 14: Kubernetes - fourth step

Использован тот же кластер Kubernetes, который был развернут в ДЗ №11.

Устанавливаем **ingress-nginx** в кластере [тык](https://github.com/kubernetes/dashboard/tree/master):

```bash
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.11.2/deploy/static/provider/cloud/deploy.yaml
```

Проверяем порты у Ingress Controller:

```bash
$ kubectl get services -n ingress-nginx
NAME                                 TYPE           CLUSTER-IP     EXTERNAL-IP   PORT(S)                      AGE
ingress-nginx-controller             LoadBalancer   172.16.0.209   <pending>     80:32178/TCP,443:30492/TCP   4h
ingress-nginx-controller-admission   ClusterIP      172.16.0.240   <none>        443/TCP                      4h
```

Создаем Network Load Balancer с именем **kuber-lb**.

- тип `внешний`
- целевая группа с именем **kuber-lb-target**:
  - ВМ `kuber-worker-1`
  - ВМ `kuber-worker-2`
- проверка состояния:
  - порт `10256`
  - протокол `HTTP`
  - путь `/healthz`
- обработчик
  - порт `80`
  - целевой порт `32178` (получено из вывода проверки портов ingress-nginx)
- обработчик
  - порт `443`
  - целевой порт `30492` (получено из вывода проверки портов ingress-nginx)

Фиксируем внешний IP-адрес для Network Load Balancer. В нашем случае получаем статический IP-адрес `51.250.41.0`.

Далее воспользуемся сервисом [nip.io](https://nip.io/), через который можно будет получить валидное доменное имя из IP, т.е. доменное имя `51.250.41.0.nip.io` будет адекватно резольвиться в наш статический IP `51.250.41.0`. Такое доменное имя принимается центром сертификации `letsencrypt.org` (он будет предоставлять бесплатные криптографические сертификаты X.509 для шифрования передаваемых через данных).

Устанавливаем **cert-manager** в качестве ACME-issuer контроллера в кластере [тык](https://cert-manager.io/docs/configuration/acme/):

```bash
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.15.3/cert-manager.yaml
```

Создаем ресурс **ClusterIssuer**, который будет выполнять запросы к серверу `letsencrypt.org` и секреты будут автоматически помещаться в `letsencrypt-key-secret`.  
Для этого скопировать на мастер-ноду файл `kubernetes/ingress_controller/01_cert-issuer.yaml`. А затем применить манифест:  

```bash
kubectl apply -f 01_cert-issuer.yaml
```

Убедиться, что секрет был получен:

```bash
kubectl get secrets letsencrypt-key-secret -n cert-manager
NAME                     TYPE     DATA   AGE
letsencrypt-key-secret   Opaque   1      3h

kubectl get secrets letsencrypt-key-secret -n cert-manager -o jsonpath={".data.tls\.key"} | base64 -d
-----BEGIN RSA PRIVATE KEY-----
MIIEowIBAAKCAQEA2GiebpRQz4PTH8F7NmhSPU6Z30AXhKTsqJAz5UVatnyFJ+19
+6R5lHpC4DOUUXP+fGHj6+lM7t2nUeQqLSmxwKahYj0cxR0KiZbFw3OALHDxgiWr
BIwi0Hd24gYTRDuH5+f6FQtW5ISIxH5iyjpalbcIrNWjEbByglvJiqahsXGFxIey
2G/org8fYtONh+vBnDqriKVg4pgwUXCIQM7dzALpmp484bBIlPJTE5CCskTVAX3A
RzFwaUl5gx+tQ7klRacYYFscKcRhv5ooBVnyd7OVH6qdulPRiEj7r5sXV3Y5UEaY
FEBrm84Xt93hHXcKMxd0fRljvELypHa6Ej4+XwIDAQABAoIBADhkmtSKBbztxziB
PNBiwvuC3goVM4u3Roxud3eJaSggrrpG4wuOQrh0W7T8++t15J0ZDUHOm+OrEwz9
/heiw9VGFsv4zOR4uuQ7y/EwyffKvsSBeF1I/1F/sBUaLC8drD68bqjJOa129ATw
QmIcbrqQ5cvUKBhV+KELtitRXNVWGytd37CvCzaKY++fUnEFetPee2PTK1PFZpV4
MzBVINtySz/e9JerQhifP1htGGn5uJB0muBmY0wPGa6TTKqflvirg+ZOvy8jjAsK
b9crC5QhSKXLOSVU66m+cy00apLAgHeh5JbvCvpne7jnjG6U+b05S/jjIUMkftsm
iFQncCECgYEA534Ox+rpTF9LO2Hw4ZAh2JPUSx7vjoHSBFHNRUQ7LrRrCEMXcic5
OPKPa5VhjJt87pzaUau8LygIXQI0qqeN3iuQ8gBD8UJO2WmMTqsV3jOOIsNkdGl7
R13qQ4nQQKoycI8k0V5t7hHHTOGCum0DnntDONbsb826YFJoduJ6+gkCgYEA71HC
WmKtUQEAto2u3X1pQblDR/HPvL+PbENKgr8NkK8JExs7xleIc/q/XQUOqP5+teH3
t1Lqz7auLsvagKXCQ3htNBvgSBtA9bHYj6reftPq+VCNxQ3W4Dp3tXwNGRCxUCwn
zIOUw0BMbycDcHfjJtnPmR/RezpTqB8RmRlmrycCgYBT2voHuTShkbNy41uamddo
2MQCIkas3KHzJp6xBLJbjMdoysTneQXldxg05Hvdr0VmOjNrekZE3r+I0Y+6cc+W
NzneL/JsppRhdTZ6GMdnIk3OkfEFqmAZzg9aP8XMZtq2o2O24/n2T0JeuyHb3jl9
YzFKmbA0H9XvpmppBkl94QKBgE/6lOc7/wwJN8HKi9v9o4WRcojCqVg89KOLwYT8
cH4f4Pp/qXRZoIKSFA30OLgFhTcns2+SyGJufLuq6PUBcHC3+Fbn0gaHBSiXLPam
dgEQtYBoiViHjX4WTBdcw8vSpk9S0mIovziZbnHfKekWR9WeCSD1Xz69eWPALlNq
B8UVAoGBAOa8neIMCtPJ5hiqnl0wRUK4YVbs/IyTNqvCTrFgHHtkx+JEMya9jXV0
fqQtT4l2W4WUR3mZl8pwwhbAfQ+n1GxvbLZN/taOIO6qq6eGi+pr2vKcZ42D/rBU
r2eAXSS+Dn3Gg0PjuNppG2DzD6k6HTCLsE9Iog0K/icGECiTJkp+
-----END RSA PRIVATE KEY-----
```

Используем внутренний механизм **ingress-shim** компонента `cert-manager` [тык](https://cert-manager.io/docs/usage/ingress/) для подписи запросов между элементами развернутой инфраструктуре кластера, для получения сертификатов.  
Нужно создать Ingress-ресурс **routetasker-ingress** (можно посмотреть в файле `kubernetes/ingress_controller/02_routetasker-ingress.yaml`), добавить к нему аннотацию `cert-manager.io/cluster-issuer: letsencrypt-key`, благодаря чему **ingress-shim**, просматривающий Ingress-ресурсы сможет понять к какому ACME-issuer контроллеру обратиться.

Указываем правила, для коммутации запросов. В нашем случае, при обращении по `routetasker.51.250.41.0.nip.io`, запрос будет коммутироваться на внутренний сервис `routetasker-server-service` и порт `5050`.  
При этом, **routetasker-ingress** через cert-manager **letsencrypt-key** автоматически обратиться в центр сертификации за получением сертификата для запроса.  
Сертификат будет сохранен в `routetasker-secret-key`.

Надо скопировать на мастер-ноду файл `kubernetes/ingress_controller/02_routetasker-ingress.yaml`. А затем применить манифест:  

```bash
kubectl apply -f 02_routetasker-ingress.yaml
```

Убедиться, что секрет был получен:

```bash
kubectl get secrets routetasker-secret-key -n routetasker
NAME                     TYPE                DATA   AGE
routetasker-secret-key   kubernetes.io/tls   2      3h

kubectl get secrets routetasker-secret-key -n routetasker -o jsonpath={".data.tls\.key"} | base64 -d
-----BEGIN RSA PRIVATE KEY-----
MIIEpAIBAAKCAQEAuMksLtOa2v73v3OvOpMi70ylEyJI1y/BhYi22aLGyWQLbcbF
eJH1f8YzPlJYRCiL79a05R/VJvMEtMFRpoNlK/cSwW8RJafm7qCx17I5fe5GVwv/
rwSGUc7iS2NldAHsjwovTVvkiRqiC7hYeYbMM62HK9XFX2u+E7CHPV1ZkHwRzwuM
agSwO+rhc5pAy3TeBuhXFV4QzTSPQTN77e7fkyPmrM6rCQCidTpVDJ6kV5kWT3E3
zrmbA5aCgK9YN/lOtPHOwOFP5q3WXPh2sK4g9Gs5b2nMS7lHeb1d/ebsSZTCj7vj
3x8DdVpkETiBRBC8F9rPOXvLEeAaQItUgFx3+wIDAQABAoIBAQCGfNQNWLDyBnOm
Abpc9U2NwMi7/k3pX7aHS5NZHqFzXb77rJl4QTLeRhBxoVjgcmo2qpuJzvtBl8mr
DLAycpslvnMGGaHvOB5ZOtd01yAEyXCkVfVHGhHwZJRKrhLeta/IA2+d6+2O47Vg
tlCeUj84tWkVvEYkRrRWfDpRrSlMf+Ma4mWM6UXkepR/YG4LlYmOTgW4jrrh23ny
VMopA3XNuXqP16OppwJRXyLGrtP600nM4c0mDK6C69oLf3g63hV0yLhsDFvnpwpN
sd63Gki0/Pj/z7XQ9o3qnZe0DHMJOXxsH7Vms8WiEQP1/hAeswZK+gCLt7qIND9C
O+seSn0hAoGBAM3Xvki1HrSip83MQ+/QlBg5qN4s7j0fNuIl8rp3Rcv+qyHkLOHq
pRw9Ughze4Mww++31FxzSvYKnDisNMbvTp0qj0qauog1XvAbX8Q1XWWdL0xxLuNI
GLiOngCF/7kdLEAZmT2MZYXC3JMegWEtjTES0VVSGkXN+n4kogLKHoCJAoGBAOXP
67LwKxBWp1x2yAmecrKyGnirL175aFJRTnMuFqsWPcse29a+fJt1ls3qAsXm75Mz
MkbcalDGjqQAM6ipQF6XvLsPoz5ONHjZa4wEDZGkbOquV6XNwA714X3P/LdVsG5A
RTokQrnaQhoIKYImyp6ezYn5dLOE7mdsSGU/O+tjAoGBAIT9jJ0hF9OQ+2WFQadh
VS1Jo4bX9Jxc3HLEHczHXrrrsNlWuIDFvyM9oxB+vCAIk67/UB7jBl1sgX5EFF0r
I9l7M9T5nuZ9xPbQWNFFwS/znCmBPs/tNruWuRKRgKSy6nIHl/AiEz2WpjgPD3wf
mAdKpyC+yOasq9hwBpRSzd4xAoGAEfNGpshppLIQCoHgqBevP9P3i1tbrOBwTJW7
OfXsoVpwYzA63bAtTXtG1zijFNAwAGBsWeqXh02rEJZPcqodtAXIIRhcmN5E7PeW
le4vHSQpub76a6IBkWmVPl2DkNJpoIL2pU71w0yQAzaF/3uGMhOXXGKWwfrtIDju
ArKIvJ8CgYBt6n2V6KcCtZ+/6pZHf5ABVOApzc7YoUfAUq79uCkli5RGV32ieSuY
sg2AdVe8S39oIvfc2t14N49jRrUQBZQQhIuTfvWZTUrLYdOLSA49SmmrgggoXDie
X0a4Lh8cLl6MhZhD6XR3bGxNUjsQga2HWvL8M/LsslLt86T1s75aBQ==
-----END RSA PRIVATE KEY-----
```

Теперь всё готово и можно проверить. Сервис доступен по адресу `routetasker.51.250.41.0.nip.io`.

Выполняем REST-запрос извне и получив ответ в виде JSON. Убеждаемся, что маршрутизация работает, сервер запрашивает данные из БД и возвращает ответ:

```bash
$ curl -i "https://routetasker.51.250.41.0.nip.io/api/routetask?VGN=1000&boardID=777777777"
HTTP/2 200 
date: Fri, 27 Sep 2024 12:13:36 GMT
content-type: application/json
content-length: 123
strict-transport-security: max-age=31536000; includeSubDomains

{"order_number":11,"route_dir":1,"route_id":"1","table_number":104,"trip_id":"00","trip_number":12,"trip_short_name":"00"}
```



## ДЗ 13: Kubernetes - third step

Для контроля доступа будем использовать механизм RBAC (Role-based access control) - он опирается на роли отдельных пользователей в компании. RBAC можно использовать со всеми ресурсами Kubernetes, которые поддерживают CRUD (Create, Read, Update, Delete). По умолчанию доступ **запрещает всё**, поэтому в ролях описываются только **разрешающие правила**. Возможные операций: `create`, `get`, `delete`, `list`, `update`.

Для управления RBAC в Kubernetes используются объекты:

- `Role` - используется только для предоставления доступа к ресурсам внутри определенного пространства имен
- `ClusterRole` - может предоставлять те же разрешения, что и Role, а также давать доступ к ресурсам, доступных в пределах всего кластера, и нересурсным endpoint'ам (вроде /healthz)
- `RoleBinding` - объект содержит список пользователей, групп или учетных записей служб и ссылку на предоставляемую роль (т.е. связывает роль и пользователей) в рамках определенного пространства имен
- `ClusterRoleBinding` - действует как и RoleBinding. но работает в масштабах всего кластера.

Сформируем несколько **ClusterRole** (посмотреть можно в каталоге `kubernetes/access_control/roles/`):

- **owner-permissions** - может всё и над всеми ресурсами
- **editor-permissions** - может читать и редактировать многие (но не все) ресурсы
- **viewer-permissions** - может только просматривать и получать список ряда ресурсов, а секреты и конфигурации не может даже просматривать

Сформируем несколько привязок ролей **RoleBinding** к группам (посмотреть можно в каталоге `kubernetes/access_control/roles`):

- **group-devops** - формирует группу пользователей с правами **owner-permissions** в неймспейсе `routetasker`
- **group-developers** - формирует группу пользователей с правами **editor-permissions** в неймспейсе `routetasker`

Привязки ролей можно выполнить как конкретному пользователю, тогда в `subjects` надо будет указать `kind: User`, но так же можно привязать роли к группе, т.е. в `subjects` надо будет указать `kind: Group`.  
`User` и `Group` будут соответствовать полям **CommonName (CN)** и **Organization (O)** из клиентского сертификата, который будет предъявляться при отправке запроса по протоколу HTTPS/TLS.  
Воспользуемся именно механизмом групп, т.е. добавим роги группам, а конкретных пользователей будет добавлять в нужные группы.

Копируем весь каталог `kubernetes/access_control/roles` на мастер-ноду и применяем все манифесты:

```bash
kubectl create -f roles/
clusterrole.rbac.authorization.k8s.io/owner-permissions created
clusterrole.rbac.authorization.k8s.io/editor-permissions created
clusterrole.rbac.authorization.k8s.io/viewer-permissions created
rolebinding.rbac.authorization.k8s.io/group-devops created
rolebinding.rbac.authorization.k8s.io/group-developers created
```

Для дальнейшего примера, предположим что нужно создать 2 пользователя:

- **pupa** - является разработчиком и devops (просто чтобы показать применение сертификата пользователя для двух групп), входит в группы `group-devops` и `group-developers`
- **lupa** - является только разработчиком, входит в группу `group-developers`

Для доступа пользователей будем применять **X.509 сертификаты**. Для этого заходим на мастер-ноду кластера под пользователем, имеющим доступ к ключу центра сертификации кластера Kubernetes (находится в `/etc/kubernetes/pki/ca.key`).

Для всех пользователей:

- создаем сертификаты для `pupa`

  1. генерация ключа

      ```bash
      mkdir -p ~/pupa/.certs/
      cd ~/pupa
      openssl genrsa -out .certs/pupa.key 2048
      ```

  2. создание запроса на сертификат (certificate signing request, CSR).  
  тут  
  `CN` - имя пользователя (CommonName)  
  `O` - группа (Organization), может отсутствовать, или присутствовать несколько раз, если пользователь относится к нескольким группам  
  **Примечание:** тут добавлены две группы

      ```bash
      openssl req -new \
        -out .certs/pupa.csr \
        -key .certs/pupa.key \
        -subj "/CN=pupa/O=group-devops/O=group-developers"
      ```

  3. обработка запроса на сертификат при помощи ключей CA кластера Kubernetes, получение сертификата пользователя

      ```bash
      sudo openssl x509 -req \
        -out .certs/pupa.crt \
        -in .certs/pupa.csr \
        -CA /etc/kubernetes/pki/ca.crt \
        -CAkey /etc/kubernetes/pki/ca.key \
        -CAcreateserial \
        -days 365
      ```

  4. создание конфигурационного файла **kubeconfig** с параметрами кластера

      ```bash
      kubectl config set-cluster kubernetes \
        --certificate-authority=/etc/kubernetes/pki/ca.crt \
        --server=https://kuber-cluster:6443 \
        --embed-certs=true \
        --kubeconfig=pupa.kubeconfig
      ```

  5. добавление учетных данных пользователя в **kubeconfig**

      ```bash
      kubectl config set-credentials pupa \
        --client-certificate=.certs/pupa.crt \
        --client-key=.certs/pupa.key \
        --embed-certs=true \
        --kubeconfig=pupa.kubeconfig
      ```

  6. добавление контекста в **kubeconfig**

      ```bash
      kubectl config set-context pupa-context \
        --cluster=kubernetes \
        --namespace=routetasker \
        --user=pupa \
        --kubeconfig=pupa.kubeconfig
      ```

  7. задание контекста по умолчанию в **kubeconfig**

      ```bash
      kubectl config use-context pupa-context \
        --kubeconfig=pupa.kubeconfig
      ```

- создаем сертификаты для `lupa`

  1. генерация ключа

      ```bash
      mkdir -p ~/lupa/.certs/
      cd ~/lupa
      openssl genrsa -out .certs/lupa.key 2048
      ```

  2. создание запроса на сертификат (certificate signing request, CSR).  
  тут  
  `CN` - имя пользователя (CommonName)  
  `O` - группа (Organization), может отсутствовать, или присутствовать несколько раз, если пользователь относится к нескольким группам  
  **Примечание:** тут добавлена только одна группа

      ```bash
      openssl req -new \
        -out .certs/lupa.csr \
        -key .certs/lupa.key \
        -subj "/CN=lupa/O=group-developers"
      ```

  3. обработка запроса на сертификат при помощи ключей CA кластера Kubernetes, получение сертификата пользователя

      ```bash
      sudo openssl x509 -req \
        -out .certs/lupa.crt \
        -in .certs/lupa.csr \
        -CA /etc/kubernetes/pki/ca.crt \
        -CAkey /etc/kubernetes/pki/ca.key \
        -CAcreateserial \
        -days 365
      ```

  4. создание конфигурационного файла **kubeconfig** с параметрами кластера

      ```bash
      kubectl config set-cluster kubernetes \
        --certificate-authority=/etc/kubernetes/pki/ca.crt \
        --server=https://kuber-cluster:6443 \
        --embed-certs=true \
        --kubeconfig=lupa.kubeconfig
      ```

  5. добавление учетных данных пользователя в **kubeconfig**

      ```bash
      kubectl config set-credentials lupa \
        --client-certificate=.certs/lupa.crt \
        --client-key=.certs/lupa.key \
        --embed-certs=true \
        --kubeconfig=lupa.kubeconfig
      ```

  6. добавление контекста в **kubeconfig**

      ```bash
      kubectl config set-context lupa-context \
        --cluster=kubernetes \
        --namespace=routetasker \
        --user=lupa \
        --kubeconfig=lupa.kubeconfig
      ```

  7. задание контекста по умолчанию в **kubeconfig**

      ```bash
      kubectl config use-context lupa-context \
        --kubeconfig=lupa.kubeconfig
      ```

Для примера, посмотреть содержимое X.509 сертификата можно командой:

```bash
openssl x509 -in ./pupa/.certs/pupa.crt -text -noout
Certificate:
    Data:
        Version: 1 (0x0)
        Serial Number:
            14:1e:96:22:80:be:92:1c:41:8d:b1:5e:1e:e5:77:37:a7:86:db:e0
        Signature Algorithm: sha256WithRSAEncryption
        Issuer: CN = kubernetes
        Validity
            Not Before: Sep 27 09:45:54 2024 GMT
            Not After : Sep 27 09:45:54 2025 GMT
        Subject: CN = pupa, O = group-devops, O = group-developers
        Subject Public Key Info:
            Public Key Algorithm: rsaEncryption
                RSA Public-Key: (2048 bit)
                Modulus:
                    00:b6:4d:0e:80:4b:bc:a7:ac:ff:44:0b:15:cd:d8:
                    ec:70:4e:15:2d:47:db:4d:b2:c6:92:38:7a:94:7a:
                    4b:9d:d4:92:c0:55:f9:c8:d7:d1:82:b9:06:bf:b4:
                    6b:55:b2:7e:bc:84:f6:ff:03:5d:1a:0e:e2:fe:e6:
                    c1:77:4d:b3:9e:9c:2f:86:a4:34:da:c6:a2:1e:e6:
                    13:61:23:cd:29:89:75:70:44:83:1b:e0:ce:72:f3:
                    65:44:e5:c3:f5:45:72:ed:3e:c7:40:ad:ab:0f:49:
                    f9:56:2f:9b:58:68:4d:43:f0:0a:55:53:f9:c2:71:
                    29:2a:d7:88:d1:eb:7d:d4:94:7f:33:62:3a:84:14:
                    8b:6c:1e:28:74:3d:e9:e6:6d:ec:16:03:ab:e5:73:
                    f8:b9:d5:49:16:41:44:72:2a:30:f4:0a:d2:ac:56:
                    4e:e3:bb:5c:55:0a:d1:0c:a3:77:b1:a9:3e:43:dd:
                    0a:37:94:bf:53:55:fc:79:36:4f:fa:47:d2:51:30:
                    9c:8f:e9:70:46:cb:dc:f7:6d:48:5b:fd:f4:25:1f:
                    ed:7a:48:aa:0c:51:de:2e:cd:31:43:55:ba:49:8d:
                    15:7d:16:a0:5b:a8:45:1a:66:75:11:32:32:ac:51:
                    30:53:11:37:b8:8e:bf:76:e2:2f:43:60:ff:cb:f3:
                    69:9f
                Exponent: 65537 (0x10001)
    Signature Algorithm: sha256WithRSAEncryption
         8a:0b:1c:e3:96:a0:6e:72:f0:39:23:8d:82:f9:5c:2d:1c:c7:
         25:ec:0b:4b:ad:03:45:8b:d1:3a:62:72:e0:d9:6e:5a:c8:7e:
         57:d8:17:06:37:42:7d:6e:ae:2e:f4:78:d9:2e:3e:41:58:3b:
         7a:d0:67:07:f6:32:d1:a1:f0:d0:46:7c:f4:51:42:75:68:da:
         a8:04:74:aa:7c:53:d6:35:1d:ec:94:00:ba:ff:db:43:ca:2f:
         0c:49:6f:08:89:4c:f2:d2:bf:b0:b6:75:ca:8b:65:2c:b4:bc:
         b0:db:c0:db:21:24:25:fb:29:78:c2:cf:8c:0c:2c:28:d0:5a:
         cc:b9:cd:86:04:c0:ad:70:75:4c:dd:d1:9b:60:d2:ff:73:43:
         d7:10:5f:d1:28:28:15:a8:8b:18:99:d7:8b:14:31:a2:55:6d:
         64:56:09:ce:3e:8a:da:e5:56:48:b4:89:bd:62:98:30:ef:47:
         33:e0:92:ff:a4:10:d7:d6:4d:82:10:3d:0e:87:a3:bd:25:ec:
         86:04:d0:5d:88:e2:42:2f:11:07:53:c0:98:83:71:13:33:f1:
         43:f5:f9:c0:55:98:69:f3:cb:26:83:f0:28:02:11:e9:e9:57:
         94:55:a3:74:0a:26:ed:ff:e5:61:46:44:b0:0d:4d:57:34:a8:
         15:ad:5c:57
```

Ключи, сертификаты и файлы kubeconfig можно посмотреть в каталоге `kubernetes/access_control/users`.



## ДЗ 12: Kubernetes - second step

Использован тот же кластер Kubernetes, который был развернут на прошлом ДЗ. В дополнение потребуется установить драйвер Container Storage Interface для работы с сетевыми хранилищами в Yandex Cloud [тык](https://github.com/yandex-cloud/yc-csi-driver).

Создан сервисный аккаунт **lachugin-otus-registry-acc** с ролями `container-registry.images.pusher` и `container-registry.images.puller` для работы реестром Docker-образов. Для нового сервисного аккаунта получаем авторизованный ключ в формате JSON и помещаем его в файл `registry-acc-key.json`:

```bash
yc iam key create -o registry-acc-key.json --service-account-id <registry-sa-id> --folder-id <folder-id> --format json
```

Создан сервисный аккаунт **lachugin-otus-kubernetes-acc** с ролью `vpc.publicAdmin` для работы из Kubernetes. Для нового сервисного аккаунта получаем авторизованный ключ в формате JSON и помещаем его в файл `kuber-acc-key.json`:

```bash
yc iam key create -o kuber-acc-key.json --service-account-id <kuber-sa-id> --folder-id <folder-id> --format json
```

Копируем на мастер-ноду файл `kuber-acc-key.json`.  
Создаем в кластере новый Secret для доступа к сетевыми хранилищами:

```bash
kubectl create secret generic yc-csi-sa-key --from-file=sa-key.json -n kube-system
secret/yc-csi-sa-key created
```

Копируем на мастер-ноду весь каталог `kubernetes/yc-csi-driver/`.

На мастер-ноде применяем файл `yc-csi-configmap.yaml`:

```bash
kubectl apply -f yc-csi-configmap.yaml
configmap/yc-csi-config created
```

На мастер-ноде применяем весь деплой драйвера:

```bash
kubectl apply -f deploy/v1.0.0
deployment.apps/yc-csi-controller created
csidriver.storage.k8s.io/disk-csi-driver.mks.ycloud.io created
daemonset.apps/yc-csi-node created
serviceaccount/yc-csi-controller created
clusterrole.rbac.authorization.k8s.io/yc-leases-operator created
clusterrolebinding.rbac.authorization.k8s.io/yc-leases-operator-role created
clusterrole.rbac.authorization.k8s.io/yc-external-provisioner-runner created
clusterrolebinding.rbac.authorization.k8s.io/yc-csi-provisioner-role created
clusterrole.rbac.authorization.k8s.io/yc-external-attacher-runner created
clusterrolebinding.rbac.authorization.k8s.io/yc-csi-attacher-role created
clusterrole.rbac.authorization.k8s.io/yc-external-resizer-runner created
clusterrolebinding.rbac.authorization.k8s.io/yc-csi-resizer-role created
storageclass.storage.k8s.io/yc-network-hdd created
storageclass.storage.k8s.io/yc-network-ssd created
```

Проверить секрет для Container Registry можно командой:

```bash
kubectl get secret registry-secret -n routetasker -o=jsonpath='{.data.\.dockerconfigjson}' | base64 --decode
```

Копируем на мастер-ноду весь каталог `kubernetes/yc-csi-driver/`.

- `kubernetes/deploy_app/00_namespace_routetasker.yaml` - объявляется объект Namespace. в этом неймспейсе будут находиться все ресурсы сервиса
- `kubernetes/deploy_app/01_configmap_routetasker.yaml` - объявляется объект ConfigMap. сейчас тут хранится переменная с названием таблицы в БД
- `kubernetes/deploy_app/02_secret_routetasker.yaml` - объявляется пара объектов Secret. в одном хранится пароль для БД. в другом в base64 формате хранится содержимое файла **.docker/config.json** с гредами для сервиского аккаунта для работы с реестром Docker-образов Container Registry в Yandex Cloud
- `kubernetes/deploy_app/11_volume_routetasker-db.yaml` - объявляется объект StorageClass для определения ресурса сетевого HDD, с доступом через Container Storage Interface в Yandex Cloud. также объявляется объект PersistentVolumeClaim, благодаря которому отправляется запрос на выделение 1GB раздела диска (динамическое резервирование)
- `kubernetes/deploy_app/12_service_routetasker-db.yaml` - объявляются объекты Service и Deployment. представляют собой службу БД. образ скачивается из Container Registry в Yandex Cloud. монтируется **routetasker-db-volume** - это Volume полученный из PersistentVolumeClaim для постоянного хранения БД вне контейнера. открывается порт 5432, создается ряд переменных ENV
- `kubernetes/deploy_app/21_service-routetasker-server.yaml` - объявляются объекты Service и Deployment. представляют собой службу сервера маршрутных заданий. образ скачивается из Container Registry в Yandex Cloud. открывается порт 5050, создается ряд переменных ENV
- `kubernetes/deploy_app/31_ingress_routetasker-server.yaml` - объявляется объект Ingress. определяет правила балансировщика и маршрутизации запросов на внутренний сервис. также работает TLS сертификация через letsencrypt

На мастер-ноде применяем всё содержимое деплоя:

```bash
kubectl create -f deploy_app/
```

Можно проверить, что всё на месте

```bash
user@kuber-master-0:~$ kubectl get secrets -n routetasker
NAME                     TYPE                             DATA   AGE
registry-secret          kubernetes.io/dockerconfigjson   1      4h40m
routetasker-secret       Opaque                           1      9h
routetasker-secret-key   kubernetes.io/tls                2      8h

user@kuber-master-0:~$ kubectl get configmaps -n routetasker
NAME                    DATA   AGE
kube-root-ca.crt        1      9h
routetasker-configmap   1      9h

user@kuber-master-0:~$ kubectl get pv -n routetasker
NAME                                       CAPACITY   ACCESS MODES   RECLAIM POLICY   STATUS   CLAIM                              STORAGECLASS     VOLUMEATTRIBUTESCLASS   REASON   AGE
pvc-abaacd7e-b889-403c-9f43-08037f01c807   1Gi        RWO            Delete           Bound    routetasker/routetasker-db-claim   yc-network-hdd   <unset>                          147m

user@kuber-master-0:~$ kubectl get pvc -n routetasker
NAME                   STATUS   VOLUME                                     CAPACITY   ACCESS MODES   STORAGECLASS     VOLUMEATTRIBUTESCLASS   AGE
routetasker-db-claim   Bound    pvc-abaacd7e-b889-403c-9f43-08037f01c807   1Gi        RWO            yc-network-hdd   <unset>                 147m

user@kuber-master-0:~$ kubectl get ingress -n routetasker
NAME                  CLASS   HOSTS                            ADDRESS   PORTS     AGE
routetasker-ingress   nginx   routetasker.51.250.41.0.nip.io             80, 443   118m

user@kuber-master-0:~$ kubectl get deployments -n routetasker
NAME                 READY   UP-TO-DATE   AVAILABLE   AGE
routetasker-db       1/1     1            1           146m
routetasker-server   1/1     1            1           55m

user@kuber-master-0:~$ kubectl get services -n routetasker
NAME                         TYPE        CLUSTER-IP     EXTERNAL-IP   PORT(S)    AGE
routetasker-db-service       ClusterIP   172.16.0.97    <none>        5432/TCP   146m
routetasker-server-service   ClusterIP   172.16.0.229   <none>        5050/TCP   56m

user@kuber-master-0:~$ kubectl get pods -n routetasker
NAME                                  READY   STATUS    RESTARTS   AGE
routetasker-db-565588794c-v922w       1/1     Running   0          146m
routetasker-server-58d9c8d968-26l4r   1/1     Running   0          56m

user@kuber-master-0:~$ kubectl describe pods routetasker-db-565588794c-v922w  -n routetasker
Name:             routetasker-db-565588794c-v922w
Namespace:        routetasker
Priority:         0
Service Account:  default
Node:             kuber-worker-1/10.20.30.101
Start Time:       Wed, 25 Sep 2024 18:41:01 +0000
Labels:           app=routetasker-db
                  pod-template-hash=565588794c
Annotations:      cni.projectcalico.org/containerID: bc0f603848a5427942f25873234401101bec7a2bf23ede534b89b68d0be4e7e7
                  cni.projectcalico.org/podIP: 192.168.89.217/32
                  cni.projectcalico.org/podIPs: 192.168.89.217/32
Status:           Running
IP:               192.168.89.217
IPs:
  IP:           192.168.89.217
Controlled By:  ReplicaSet/routetasker-db-565588794c
Containers:
  routetasker-db:
    Container ID:   containerd://d51618ed6896f3fc79c07c7335eafd7c1c7eee2bf5b13d0fc33ec52117a01bae
    Image:          cr.yandex/crpdugj0tquhf6pqn9d6/route-tasker-db:20240916T215058
    Image ID:       cr.yandex/crpdugj0tquhf6pqn9d6/route-tasker-db@sha256:7468ed31af40d4b8a02ab39b96f2f0e5ec94358952d8bf61fd3f1510918cec36
    Port:           5432/TCP
    Host Port:      0/TCP
    State:          Running
      Started:      Wed, 25 Sep 2024 18:41:13 +0000
    Ready:          True
    Restart Count:  0
    Environment:
      DB_TABLE:           <set to the key 'db_table_name' of config map 'routetasker-configmap'>  Optional: false
      POSTGRES_PASSWORD:  <set to the key 'db_password' in secret 'routetasker-secret'>           Optional: false
    Mounts:
      /var/lib/postgresql/data from routetasker-db-volume (rw,path="db")
      /var/run/secrets/kubernetes.io/serviceaccount from kube-api-access-c9qd7 (ro)
Conditions:
  Type                        Status
  PodReadyToStartContainers   True 
  Initialized                 True 
  Ready                       True 
  ContainersReady             True 
  PodScheduled                True 
Volumes:
  routetasker-db-volume:
    Type:       PersistentVolumeClaim (a reference to a PersistentVolumeClaim in the same namespace)
    ClaimName:  routetasker-db-claim
    ReadOnly:   false
  kube-api-access-c9qd7:
    Type:                    Projected (a volume that contains injected data from multiple sources)
    TokenExpirationSeconds:  3607
    ConfigMapName:           kube-root-ca.crt
    ConfigMapOptional:       <nil>
    DownwardAPI:             true
QoS Class:                   BestEffort
Node-Selectors:              <none>
Tolerations:                 node.kubernetes.io/not-ready:NoExecute op=Exists for 300s
                             node.kubernetes.io/unreachable:NoExecute op=Exists for 300s
Events:
  Type    Reason                  Age   From                     Message
  ----    ------                  ----  ----                     -------
  Normal  Scheduled               34s   default-scheduler        Successfully assigned routetasker/routetasker-db-565588794c-v922w to kuber-worker-1
  Normal  SuccessfulAttachVolume  25s   attachdetach-controller  AttachVolume.Attach succeeded for volume "pvc-abaacd7e-b889-403c-9f43-08037f01c807"
  Normal  Pulled                  23s   kubelet                  Container image "cr.yandex/crpdugj0tquhf6pqn9d6/route-tasker-db:20240916T215058" already present on machine
  Normal  Created                 23s   kubelet                  Created container routetasker-db
  Normal  Started                 23s   kubelet                  Started container routetasker-db
```

Теперь можно проверить, выполнив REST-запрос извне и получив ответ в виде JSON. Убеждаемся, что маршрутизация работает, сервер запрашивает данные из БД и возвращает ответ:

```bash
$ curl -i "https://routetasker.51.250.41.0.nip.io/api/routetask?VGN=1000&boardID=777777777"
HTTP/2 200 
date: Wed, 25 Sep 2024 21:14:09 GMT
content-type: application/json
content-length: 123
strict-transport-security: max-age=31536000; includeSubDomains

{"order_number":11,"route_dir":1,"route_id":"1","table_number":108,"trip_id":"00","trip_number":12,"trip_short_name":"00"}
```


## ДЗ 11: Kubernetes - first step

Структура сетевой инфраструктуры будет следующая:

- `10.20.30.40` - мастер кластера
- `10.20.30.101` - первый рабочий узел кластера
- `10.20.30.102` - второй рабочий узел кластера
- `192.168.0.0/16` - подсеть, в которой будут коммуницировать pods кластера
- `172.16.0.0/24` - подсеть, в которой будут коммуницировать services кластера

Создана сеть **kuber-network** без подсетей по умолчанию.

Создана внутренняя подсеть **kuber-subnet**:

- диапазон адресов `10.20.30.0/24`.

Создана группа безопасности **kuber-sg** для сети **kuber-network** с правилами:

| Тип | Протокол | Диапазон портов | Тип источника | Источник | Описание |
|---|---|---|---|---|---|
| **IN** | TCP | 30000-32767 | CIDR | 0.0.0.0/0 | входящий трафик к сервисам |
| **IN** | TCP | 22 | CIDR | 0.0.0.0/0 | подключение по SSH |
| **IN** | TCP | 0-65535 | Проверка состояния балансировщика |  | сетевой балансировщик нагрузки |
| **IN** | Any | 0-65535 | Группа безопасности | Self | служебный трафик между мастером и узлами |
| **IN** | Any | 0-65535 | CIDR | 192.168.0.0/16 | трафик между pods |
| **IN** | Any | 0-65535 | CIDR | 172.16.0.0/24 | трафик между services |
| **OUT** | Any | 0-65535 | CIDR | 0.0.0.0/0 | весь исходящий трафик |

Создана DNS зона с именем **kuber-internal-dns**:

- тип DNS `внутренний`
- сеть `kuber-network`
- тип записи `А`
- запись `kuber-cluster.ru-central1.internal.`
- IP адрес `10.20.30.40`

Создана ВМ **kuber-master-0** (control-plane):

- внутренний IP `10.20.30.40`
- подсеть `kuber-subnet`
- группа безопасности `kuber-sg`

Создана ВМ **kuber-worker-1** (worker-node):

- внутренний IP `10.20.30.101`
- подсеть `kuber-subnet`
- группа безопасности `kuber-sg`

Создана ВМ **kuber-worker-2** (worker-node):

- внутренний IP `10.20.30.102`
- подсеть `kuber-int-subnet`
- группа безопасности `kuber-sg`

При настройке кластера Kubernetes потребуется установить **containerd** на все ВМ [тык](https://github.com/containerd/containerd/blob/main/docs/getting-started.md).

```bash
sudo apt update
sudo apt install -y docker.io
sudo groupadd docker
sudo usermod -aG docker $USER
```

При настройке кластера Kubernetes потребуется установить **kubeadm**, **kubelet** и **kubectl** на все ВМ [тык](https://kubernetes.io/docs/setup/production-environment/tools/kubeadm/install-kubeadm/)

```bash
sudo apt-get update
sudo apt-get install -y apt-transport-https ca-certificates curl gpg socat
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.31/deb/Release.key | sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.31/deb/ /' | sudo tee /etc/apt/sources.list.d/kubernetes.list
sudo apt-get update
sudo apt-get install -y kubelet kubeadm kubectl
sudo apt-mark hold kubelet kubeadm kubectl
```

После установки **kubelet** на каждой ВМ нужно его настроить для корректной работы:

- создать файл
- добавить следующую строку
- сохранить изменения и перезапустить

```bash
sudo nano /etc/default/kubelet

KUBELET_EXTRA_ARGS=--cgroup-driver=cgroupfs

sudo systemctl restart kubelet
```

После установки установки **kubelet** на каждой ВМ опционально может потребоваться выполнить следующие настройки:

```bash
swapoff -a
sudo modprobe br_netfilter
sudo sysctl -w net.ipv4.ip_forward=1
```

***Проверить связность хостов!!!***  
Проверить, чтобы узлы свободно обменивались данными и взаимодействовали между собой. Убедиться, что отсутствуют блокировки сетевого трафика брандмауэрами, что необходимые сетевые порты доступны (порт для API-сервера Kubernetes — обычно 6443) и что настройки сети не фильтруют или блокируют сетевые запросы между узлами. Убедиться, что DNS настроен правильно, чтобы имена хостов могли разрешаться в IP-адреса. это важно для обмена данными между узлами по именам.

```bash
user@kuber-worker-2:~$ host kuber-master-0
kuber-master-0.ru-central1.internal has address 10.20.30.40
```

Инициализация мастер-ноды. При этом выполняются следующие ключевые этапы:

- установка компонентов мастер-ноды. Команда `kubeadm init` устанавливает компоненты мастер-ноды, включая API-сервер, контроллеры, планировщик и другие компоненты, которые управляют кластером.
- генерация конфигурации. после установки `kubeadm` генерирует конфигурационные файлы для `kubeconfig` и конфигурации компонентов. Эти файлы используются `kubectl` для взаимодействия с кластером.
- создание токена присоединения. При успешной инициализации мастер-ноды генерируется токен присоединения. Этот токен будет использоваться для присоединения рабочих нод к мастер-ноде.
- создание конфигурации CNI. `kubeadm` также предоставляет информацию о том, какой плагин CNI (Container Network Interface) использовать и какой драйвер сети будет работать в кластере.

```bash
sudo kubeadm init --control-plane-endpoint=kuber-cluster --pod-network-cidr=192.168.0.0/16 --service-cidr 172.16.0.0/24
```

Тут:  
`--control-plane-endpoint` - нужно для DNS  
`--pod-network-cidr` - определяет диапазон IP-адресов для сети контейнеров (pods)  
`--service-cidr` - определяет диапазон IP-адресов для сети балансировщиков контейнеров (services)

Донастроить мастер-ноду

```bash
mkdir -p $HOME/.kube
sudo cp -i /etc/kubernetes/admin.conf $HOME/.kube/config
sudo chown $(id -u):$(id -g) $HOME/.kube/config
```

В качестве сетевого плагина применить **calico**.  
Для этого положить на ВМ с мастер-нодой файлы `kubernetes/calico/tigera-operator.yaml` и `kubernetes/calico/custom-resources.yaml` из текущего репозитория. Выполнить команды:

```bash
kubectl create -f tigera-operator.yaml
kubectl create -f custom-resources.yaml

watch kubectl get pods -n calico-system
NAMESPACE     NAME                READY   STATUS                  RESTARTS         AGE
NAME                                       READY   STATUS    RESTARTS   AGE
calico-kube-controllers-5ccc7b75ff-hqn9m   1/1     Running   0          4m14s
calico-node-9rvb2                          1/1     Running   0          4m14s
calico-typha-7b8df5c766-2g4x9              1/1     Running   0          4m14s
csi-node-driver-jdkm5                      2/2     Running   0          4m14s
```

На каждой из рабочих нод выполнить присоединение к мастеру кластера. Для этого применяется команда, которая была предоставлена после успешного выполнения `kubeadm init` на мастер-ноде:

```bash
kubeadm join kuber-cluster:6443 --token jnefbx.vjcgkpvwf54p0gme --discovery-token-ca-cert-hash sha256:59faf0b04fc4903be5f5245bcaf33a6ff1ca28e35f3395131c61e7ab7c49c505
```

Тут:  
`--token` - аутентификационный токен  
`--discovery-token-ca-cert-hash` - хэш сертификата CA

Убедиться, что рабочие ноды успешно присоединены. Для этого на рабочей ноде выполнить:

```bash
kubectl get nodes
NAME             STATUS   ROLES           AGE   VERSION
kuber-master-0   Ready    control-plane   38m   v1.31.1
kuber-worker-1   Ready    <none>          76s   v1.31.1
kuber-worker-2   Ready    <none>          43s   v1.31.1
```

Проверить версии установленных компонентов:

```bash
user@kuber-master-0:~$ kubectl get cs -A
Warning: v1 ComponentStatus is deprecated in v1.19+
NAME                 STATUS    MESSAGE   ERROR
controller-manager   Healthy   ok        
scheduler            Healthy   ok        
etcd-0               Healthy   ok
```

Для установки **dashboard** и **ingress-nginx** потребуется установить **helm** на мастер-ноде:

```bash
curl https://baltocdn.com/helm/signing.asc | gpg --dearmor | sudo tee /usr/share/keyrings/helm.gpg > /dev/null
sudo apt-get install apt-transport-https --yes
echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/helm.gpg] https://baltocdn.com/helm/stable/debian/ all main" | sudo tee /etc/apt/sources.list.d/helm-stable-debian.list
sudo apt-get update
sudo apt-get install -y helm
```

Затем выполнить установку **dashboard** в кластере [тык](https://github.com/kubernetes/dashboard/tree/master):

```bash
helm repo add kubernetes-dashboard https://kubernetes.github.io/dashboard/
helm upgrade --install kubernetes-dashboard kubernetes-dashboard/kubernetes-dashboard --create-namespace --namespace kubernetes-dashboard
```

Затем выполнить установку **ingress-nginx** в кластере [тык](https://kubernetes.github.io/ingress-nginx/deploy/)

```bash
helm upgrade --install ingress-nginx ingress-nginx --repo https://kubernetes.github.io/ingress-nginx --create-namespace --namespace ingress-nginx
```

Затем выполнить установку **cert-manager** в кластере [тык](https://cert-manager.io/docs/installation/kubectl/)

```bash
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.15.3/cert-manager.yaml
```

Убеждаемся, что всё установленное запущено:

```bash
user@kuber-master-0:~$ kubectl get pods --namespace kubernetes-dashboard
NAME                                                    READY   STATUS    RESTARTS   AGE
kubernetes-dashboard-api-759786b8cc-j8gwx               1/1     Running   0          13m
kubernetes-dashboard-auth-d849d64bf-7t67s               1/1     Running   0          13m
kubernetes-dashboard-kong-57d45c4f69-5hljp              1/1     Running   0          13m
kubernetes-dashboard-metrics-scraper-6b6f6f5d5c-xc2wp   1/1     Running   0          13m
kubernetes-dashboard-web-75cccd6488-8q5wb               1/1     Running   0          13m


user@kuber-master-0:~$ kubectl get pods --namespace ingress-nginx
NAME                                       READY   STATUS    RESTARTS   AGE
ingress-nginx-controller-9756f5bd9-9sbsp   1/1     Running   0          6m6s


user@kuber-master-0:~$ kubectl get pods --namespace cert-manager
NAME                                       READY   STATUS    RESTARTS   AGE
cert-manager-7fbbc65b49-68nqt              1/1     Running   0          16s
cert-manager-cainjector-6664fc84f6-t9r2q   1/1     Running   0          16s
cert-manager-webhook-59598898fd-v9rkr      1/1     Running   0          16s
```

Положить на ВМ с мастер-нодой файл `kubernetes/dashboard/cert-issuer.yaml` из текущего репозитория. Применить манифест, а затем убедиться, что секрет был создан и получен:

```bash
kubectl apply -f cert-issuer.yaml
```

Положить на ВМ с мастер-нодой файл `kubernetes/dashboard/dashboard-ingress.yaml` из текущего репозитория. Применить манифест, а затем убедиться, что секрет был создан и получен:

```bash
kubectl apply -f dashboard-ingress.yaml
```

Положить на ВМ с мастер-нодой файл `kubernetes/dashboard/dashboard-adminuser.yaml` из текущего репозитория. Применить манифест, а затем убедиться, что секрет был создан и получен:

```bash
kubectl apply -f dashboard-adminuser.yaml


user@kuber-master-0:~$ kubectl get secret admin-user -n kubernetes-dashboard -o jsonpath={".data.token"} | base64 -d
eyJhbGciOiJSUzI1NiIsImtpZCI6IldhcEpMaG90bWoyY3U2NTV6TkVfSUZsMW9HNFhYMkdFbE1VSktkUF8zVDQifQ.eyJpc3MiOiJrdWJlcm5ldGVzL3NlcnZpY2VhY2NvdW50Iiwia3ViZXJuZXRlcy5pby9zZXJ2aWNlYWNjb3VudC9uYW1lc3BhY2UiOiJrdWJlcm5ldGVzLWRhc2hib2FyZCIsImt1YmVybmV0ZXMuaW8vc2VydmljZWFjY291bnQvc2VjcmV0Lm5hbWUiOiJhZG1pbi11c2VyIiwia3ViZXJuZXRlcy5pby9zZXJ2aWNlYWNjb3VudC9zZXJ2aWNlLWFjY291bnQubmFtZSI6ImFkbWluLXVzZXIiLCJrdWJlcm5ldGVzLmlvL3NlcnZpY2VhY2NvdW50L3NlcnZpY2UtYWNjb3VudC51aWQiOiJlMWE4MDY0ZS0zZDA5LTRjYTgtOTFjNy1hZmM4Y2MwYmM5ODMiLCJzdWIiOiJzeXN0ZW06c2VydmljZWFjY291bnQ6a3ViZXJuZXRlcy1kYXNoYm9hcmQ6YWRtaW4tdXNlciJ9.Fw_a2bxr4qRG3TthejzU-_azbX8AHV11nIgYbN8cgSZEQ7DND-7lND4fZYja6SOiJHkkM7aCKMOYssm4jnDsHs3Fr-Jl6CZBaqfQtRxnEwJ1mHGUcfn2BiXd-WKdTo3mY-HQ19kz25w42lCFdQyiFd7xj0_h-8VXUNg6p3pes1dD-XHr-5QpFOkOsFOYIsCF0tHWRTuBMhoIJk9PNXMUd3bnE15FnUZir0sEkIDHHqA-lzcl7e-FdGHio25wN-opWiMraUbQwbp1nPhT9eALXkpGjE4tw0LcfcxK7BRmkZa3AnY112zzJuXXPkETA6BeJGw6876jEuhpSKkNwIIEVQ
```

После успешной установки, проверяем порты у Ingress Controller:

```bash
user@kuber-master-0:~$ kubectl get svc -n ingress-nginx
NAME                                 TYPE           CLUSTER-IP     EXTERNAL-IP   PORT(S)                      AGE
ingress-nginx-controller             LoadBalancer   172.16.0.209   <pending>     80:32178/TCP,443:30492/TCP   2m56s
ingress-nginx-controller-admission   ClusterIP      172.16.0.240   <none>        443/TCP                      2m56s
```

Создан Network Load Balancer с именем **kuber-lb**.

- тип `внешний`
- целевая группа с именем **kuber-lb-target**:
  - ВМ `kuber-worker-1`
  - ВМ `kuber-worker-2`
- проверка состояния:
  - порт `10256`
  - протокол `HTTP`
  - путь `/healthz`
- обработчик
  - порт `80`
  - целевой порт `32178` (получено из вывода проверки портов ingress-nginx)
- обработчик
  - порт `443`
  - целевой порт `30492` (получено из вывода проверки портов ingress-nginx)

Наконец, переходим в браузере по адресу и когда откроется форма, вставить токен от **admin-user**

```
https://dashboard.51.250.41.0.nip.io/

eyJhbGciOiJSUzI1NiIsImtpZCI6IldhcEpMaG90bWoyY3U2NTV6TkVfSUZsMW9HNFhYMkdFbE1VSktkUF8zVDQifQ.eyJpc3MiOiJrdWJlcm5ldGVzL3NlcnZpY2VhY2NvdW50Iiwia3ViZXJuZXRlcy5pby9zZXJ2aWNlYWNjb3VudC9uYW1lc3BhY2UiOiJrdWJlcm5ldGVzLWRhc2hib2FyZCIsImt1YmVybmV0ZXMuaW8vc2VydmljZWFjY291bnQvc2VjcmV0Lm5hbWUiOiJhZG1pbi11c2VyIiwia3ViZXJuZXRlcy5pby9zZXJ2aWNlYWNjb3VudC9zZXJ2aWNlLWFjY291bnQubmFtZSI6ImFkbWluLXVzZXIiLCJrdWJlcm5ldGVzLmlvL3NlcnZpY2VhY2NvdW50L3NlcnZpY2UtYWNjb3VudC51aWQiOiJlMWE4MDY0ZS0zZDA5LTRjYTgtOTFjNy1hZmM4Y2MwYmM5ODMiLCJzdWIiOiJzeXN0ZW06c2VydmljZWFjY291bnQ6a3ViZXJuZXRlcy1kYXNoYm9hcmQ6YWRtaW4tdXNlciJ9.Fw_a2bxr4qRG3TthejzU-_azbX8AHV11nIgYbN8cgSZEQ7DND-7lND4fZYja6SOiJHkkM7aCKMOYssm4jnDsHs3Fr-Jl6CZBaqfQtRxnEwJ1mHGUcfn2BiXd-WKdTo3mY-HQ19kz25w42lCFdQyiFd7xj0_h-8VXUNg6p3pes1dD-XHr-5QpFOkOsFOYIsCF0tHWRTuBMhoIJk9PNXMUd3bnE15FnUZir0sEkIDHHqA-lzcl7e-FdGHio25wN-opWiMraUbQwbp1nPhT9eALXkpGjE4tw0LcfcxK7BRmkZa3AnY112zzJuXXPkETA6BeJGw6876jEuhpSKkNwIIEVQ
```



## ДЗ 10: Git && ChatOps

В Telegram был создан бот, посредством @BotFather (токен сохранен).  
Была создана чат-группа в Telegram с именем @LachuginGitLabChannel. И посредством @myidbot получен ID группы (id созранен).

В инфраструткре Yandex Cloud была создана публичная функция (Serverless-решение) под именем **otus-gitlab-webhook**. Представляет собой обработчик события от GitLab Webhooks на языке Python 3.12.  
В репозиторий добавлен файл с Python-кодом **gitlab/yc_functions__gitlab_webhook.py**, который использован в Yandex Cloud функции (токен Telegram бота и группы изменены).

В самом GitLab настреоны Webhooks на Push события.

По итогу, при пуше в репозиторий в Telegram-чате будут появляться сообщения формата:

```text
Репозиторий: lachugin_project. 'Administrator' запушил коммит 'update gitlab-ci'
```



## ДЗ 9: GitLab CD

В Yandex Cloud создан сервис **Container Registry**: `cr.yandex/crpdugj0tquhf6pqn9d6`.  
Создана переменная в CI/CD с именем **CI_REGISTRY**

Также создан сервисный аккаунт: **lachugin-otus-registry-acc** (с роляим ***container-registry.images.pusher*** и ***container-registry.images.puller***). Для сервисного аккаунта сгенерирован авторизованный ключ.  
Создана переменная в CI/CD с именем **CI_REGISTRY_KEY**

```bash
yc iam key create \
  --folder-id b1g3ilj0grh6j4fqspk2 \
  --service-account-name lachugin-otus-registry-acc \
  --output key.json
```

В CI/CI в GitLab также создана переменная **SSH_PRIVATE_KEY**, содержащая приватный ключ для доступа к виртуальной машине.

Для примера, развернула виртуальная машина на базе Ubuntu с Docker по адресу 84.252.128.230. Этот адрес также помещен в переменную **VM_ADDRESS**.

Модифицирован файл **.gitlab-ci.yml**.  
Теперь он состоит из трех стадий:

- verify (задача verify-job)
- build (задача build-job)
- deploy (задача deploy-job)

Задача **verify-job** проводит линтинг (pylint) и тестирование (pytest) кода сервера.  
Результаты отработки каждой команды сохраняются в архиве артефактов поз именами:

- **lint.result**
- **unit_test.result**

Задача **build-job** производит сборку двух контейнеров (БД и REST-API севрер на Flask), используя для этого файлы:

- ***/src/Dockerfile.db***
- ***/src/Dockerfile.server***.

После успешной сборки образов, они пушатся в **Container Registry**. В качестве тегов указывается таймстамп:

- **cr.yandex/crpdugj0tquhf6pqn9d6/route-tasker-db:20240916T210223**
- **cr.yandex/crpdugj0tquhf6pqn9d6/route-tasker:20240916T210223**

Имена образов с теками, запушенные в **Container Registry** передаются на следующую стадию в хранилище артефактов под именами:

- **route_tasker_db.image_name**
- **route_tasker.image_name**

Задача **deploy-job** производит подключение по SSH к удаленной ВМ, генерирует на ней файл **.env**, а также копирует на ВМ файл ***/src/compose.yml*** и запускает его.

После запуска, ВМ подключается к **Container Registry**, скачивает требуемые файлы образов и разворачивает инфраструктуру.



## ДЗ 8: GitLab CI

В инфраструктуре Yandex Cloud развернуты 2 виртуальные машины:

- хост с GitLab (инструкции по инсталляции [тык](https://about.gitlab.com/install/))

```bash
# -- Важно, чтобы машина, на которую ставится GitLab была не из плохих по характеристикам, минимум: 2 CPU cores, 8ГБ RAM, 40ГБ HDD
sudo apt-get update
sudo apt-get install -y curl openssh-server ca-certificates tzdata perl
curl https://packages.gitlab.com/install/repositories/gitlab/gitlab-сe/script.deb.sh | sudo bash

sudo EXTERNAL_URL="https://gitlab.example.com" apt-get install gitlab-ce
# -- или
sudo EXTERNAL_URL="http://54.55.56.57" apt-get install gitlab-ce

cat /etc/gitlab/initial_root_password
# -- Войдя в GitLab надо установить пароль, создать пользователей, группы, проекты и т.д.
```

- раннер GitLab (инструкции по инсталляции [тык](https://docs.gitlab.com/runner/install/linux-manually.html))

```bash
sudo curl -L --output /usr/local/bin/gitlab-runner "https://s3.dualstack.us-east-1.amazonaws.com/gitlab-runner-downloads/latest/binaries/gitlab-runner-linux-amd64"
sudo chmod +x /usr/local/bin/gitlab-runner
sudo useradd --comment 'GitLab Runner' --create-home gitlab-runner --shell /bin/bash
sudo gitlab-runner install --user=gitlab-runner --working-directory=/home/gitlab-runner
sudo gitlab-runner start
# -- Для регистрации раннера в GitLab хосте следуем инструкциям, которые дает сам GitLab
```

Для примера, IP хоста: 51.250.76.41.
В хост GitLab загружены исходники текущего проекта.  
Привязал раннер к GitLab серверу, следуя инструкциям в самом GitLab.

Использовал дефолтный .gitlab-ci.yml - чтобы убедился, что пайплайн запускается и отрабатывает на раннере.



## ДЗ 7: Docker-Compose

Файлы Docker-compose расположены в каталоге `src/`:

- **compose.yml** - скрипт для запуска контейнеров из готовых образов, стянутых с Docker Hub, или сборки, используя Docker-файлы
- **.env** - хранятся переменные окружения для **compose.yml**

Убедиться, что на хосте нет ни пользовательской сети, ни тома для БД, ни образов, ни контейнеров

```bash
docker network ls
NETWORK ID     NAME       DRIVER    SCOPE
a6593ca57c4b   bridge     bridge    local
2093b6996f28   host       host      local
a1ed27b2a6aa   localnet   bridge    local
b301e406763f   none       null      local

docker volume ls
DRIVER    VOLUME NAME

docker image ls
REPOSITORY                                 TAG           IMAGE ID       CREATED         SIZE
python                                     3.10-alpine   6a15a8abd578   5 days ago      50MB
postgres                                   16-alpine     8c93ef988991   4 weeks ago     245MB

docker ps
CONTAINER ID   IMAGE     COMMAND   CREATED   STATUS    PORTS     NAMES
```

Для запуска сборки и развертывания контейнеров из каталога, нужно сначала развернуть хост с docker.  
Для примера, будем считать, что у хоста IP адрес 84.201.147.87.

Затем копируем на хост файлы **.env** и **compose.yml**

```bash
scp .env user@84.201.147.87:~/
.env                            100%   52     2.2KB/s   00:00

scp compose.yml user@84.201.147.87:~/
compose.yml                     100% 1275    44.9KB/s   00:00
```

После этого выполнить команду

```bash
docker compose up -d
[+] Running 23/23
 ✔ routetasker_srv Pulled                                              19.9s 
   ✔ 43c4264eed91 Pull complete                                         0.7s 
   ✔ 22af4b207a4e Pull complete                                         0.9s 
   ✔ 62f1bb042246 Pull complete                                         1.5s 
   ✔ 1d27aeaa808a Pull complete                                         1.5s 
   ✔ 74e9275ed34b Pull complete                                         1.9s 
   ✔ ffa935a347a3 Pull complete                                         1.9s 
   ✔ cc04e6cbd32d Pull complete                                        14.2s 
   ✔ 2e3214ed9002 Pull complete                                        14.4s 
   ✔ bdb050e9013c Pull complete                                        17.9s 
   ✔ 90a6ddbf3346 Pull complete                                        18.0s 
 ✔ routetasker_db Pulled                                               20.1s 
   ✔ 20079513fd70 Pull complete                                         2.9s 
   ✔ 31d68496fc4b Pull complete                                         3.2s 
   ✔ b2a477ebc38e Pull complete                                         3.4s 
   ✔ f7edf311d9fc Pull complete                                         3.8s 
   ✔ ca62116b55c1 Pull complete                                        14.2s 
   ✔ fe10a127d942 Pull complete                                        14.5s 
   ✔ d0e4b8430678 Pull complete                                        17.8s 
   ✔ 44f245f4a44f Pull complete                                        18.0s 
   ✔ bd90f43efd19 Pull complete                                        18.1s 
   ✔ 4740ce06cada Pull complete                                        18.2s 
   ✔ 42100fbf1275 Pull complete                                        18.3s 
[+] Running 4/4
 ✔ Network user_route_tasker_network  Created                          0.1s 
 ✔ Volume "user_route_tasker_volume"  Created                          0.0s 
 ✔ Container routetasker_db           Healthy                          11.5s 
 ✔ Container routetasker_srv          Started                          11.4s
```

Проверяем, что сервис запущен, отвечает на запросы

```bash
curl -X GET -i "http://127.0.0.1:5050/api/routetask?VGN=1000&boardID=777777777"
HTTP/1.1 200 OK
Server: Werkzeug/3.0.4 Python/3.10.15
Date: Thu, 12 Sep 2024 10:35:03 GMT
Content-Type: application/json
Content-Length: 123
Connection: close

{"order_number":11,"route_dir":0,"route_id":"1","table_number":103,"trip_id":"00","trip_number":12,"trip_short_name":"00"}
```

Убеждаемся, что создана сеть, создан том для БД, стянуты образы с Docker Hub, контейнеры запущены

```bash
docker network ls
NETWORK ID     NAME                       DRIVER    SCOPE
a6593ca57c4b   bridge                     bridge    local
2093b6996f28   host                       host      local
a1ed27b2a6aa   localnet                   bridge    local
b301e406763f   none                       null      local
511f5d970100   src_route_tasker_network   bridge    local

docker volume ls
DRIVER    VOLUME NAME
local     src_route_tasker_volume

docker image ls
REPOSITORY                                 TAG           IMAGE ID       CREATED         SIZE
lachugin88/route-tasker                    v2            1fc57c0ed54e   22 hours ago    291MB
lachugin88/route-tasker-db                 v2            18a883404f7d   28 hours ago    245MB
python                                     3.10-alpine   6a15a8abd578   5 days ago      50MB
postgres                                   16-alpine     8c93ef988991   4 weeks ago     245MB

docker ps
CONTAINER ID   IMAGE                           COMMAND                  CREATED          STATUS                    PORTS                                       NAMES
58489a0d98e7   lachugin88/route-tasker:v2      "python3 route_taske…"   19 seconds ago   Up 7 seconds              0.0.0.0:5050->5050/tcp, :::5050->5050/tcp   routetasker_srv
df7ecfaa5687   lachugin88/route-tasker-db:v2   "docker-entrypoint.s…"   20 seconds ago   Up 18 seconds (healthy)   0.0.0.0:5432->5432/tcp, :::5432->5432/tcp   routetasker_db
```



## ДЗ 6: Docker && Volumes

**Примечание**: для сборки образа **route-tasker-db:v2** используется файл `src/db/init-db.sh`, который кладется в `/docker-entrypoint-initdb.d/init-db.sh` в образе. его задача - произвести первоначальную инициализацию, если база была пуста: т.е. создать таблицу и заполнить ее тестовыми значениями.  
скрипт запускается, только если база еще не была инициализирована

- создать сеть (пользовательский бридж) с именем **route_tasker_network**
- создать именованный том **route_tasker_volume** для хранения БД
- запустить контейнер под именем **routetasker_db** из образа **lachugin88/route-tasker-db:v2**.  
подключить его к новой сети **route_tasker_network**.  
подключить к контейнеру том **route_tasker_volume**.  
пробросить порт **5432** из хоста в контейнер
- запустить контейнер под именем **routetasker_srv** из образа **lachugin88/route-tasker:v2**.  
подключить его к сети **route_tasker_network**.  
пробросить порт **5050** из хоста в контейнер

```bash
docker network create --driver bridge route_tasker_network

docker volume create route_tasker_volume

docker run -dt --rm \
  --network route_tasker_network \
  --volume "route_tasker_volume:/var/lib/postgresql/data" \
  -p 5432:5432 \
  -e POSTGRES_PASSWORD=ololo \
  -e DB_TABLE=route_tasks \
  --name routetasker_db \
  lachugin88/route-tasker-db:v2

docker run -dt --rm \
  --network route_tasker_network \
  -p 5050:5050 \
  -e POSTGRES_PASSWORD=ololo \
  -e DB_TABLE=route_tasks \
  -e DB_HOST=routetasker_db \
  --name routetasker_srv \
  lachugin88/route-tasker:v2
```

Убеждаемся, что контейнеры запущены

```bash
docker ps
CONTAINER ID   IMAGE                COMMAND                  CREATED          STATUS          PORTS                                       NAMES
9d111f30ecd2   route-tasker:v2      "python3 route_taske…"   4 seconds ago    Up 2 seconds    0.0.0.0:5050->5050/tcp, :::5050->5050/tcp   routetasker_srv
8f4d93a9e91c   route-tasker-db:v2   "docker-entrypoint.s…"   39 minutes ago   Up 39 minutes   0.0.0.0:5432->5432/tcp, :::5432->5432/tcp   routetasker_db
```

Убеждаемся, что есть сеть

```bash
docker network ls
NETWORK ID     NAME                   DRIVER    SCOPE
a6593ca57c4b   bridge                 bridge    local
2093b6996f28   host                   host      local
a1ed27b2a6aa   localnet               bridge    local
b301e406763f   none                   null      local
a71b3592bd10   route_tasker_network   bridge    local
```

Убеждаемся, что есть том для БД

```bash
docker volume ls
DRIVER    VOLUME NAME
...
local     route_tasker_volume
```

Выполняем REST запрос, чтобы убедиться, что служба, разделенная на 2 контейнера - работает исправно

```bash
curl -X GET -i "http://127.0.0.1:5050/api/routetask?VGN=1000&boardID=777777777"
HTTP/1.1 200 OK
Server: Werkzeug/3.0.4 Python/3.10.15
Date: Wed, 11 Sep 2024 12:14:22 GMT
Content-Type: application/json
Content-Length: 123
Connection: close

{"order_number":11,"route_dir":1,"route_id":"1","table_number":104,"trip_id":"00","trip_number":12,"trip_short_name":"00"}
```



## ДЗ 5: Docker && Docker Registry

Создан репозиторий (**lachugin88/route-tasker**) на Docker Hub. Туда запушен образ службы под версией 1 (**v1**).  
Поднята виртуальная машина, на ней установлен docker.  
Ключ доступа - такой же как и для бастионного хоста.  

Настройка Docker на чистой виртуальной машине [тык](https://docs.docker.com/engine/install/ubuntu/):

```bash
sudo apt-get update
sudo apt-get install ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu \
  $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
  sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
sudo apt-get update
sudo apt-get install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

sudo groupadd docker
sudo usermod -aG docker $USER
```

Проверка доступности образов:

- убедиться, что никаких образов на ВМ нет

```bash
docker image ls
REPOSITORY   TAG       IMAGE ID   CREATED   SIZE
```

- убедиться, что служба не запущена (никто не отвечает на REST-API запросы)

```bash
curl -X GET -i "http://127.0.0.1:5050/api/routetask?VGN=1000&boardID=777777777"
curl: (7) Failed to connect to 127.0.0.1 port 5050 after 0 ms: Couldn't connect to server
```

- спуллить образ с Docker Hub, репозиторий lachugin88/route-tasker (версия v1). убедиться, что репозиторий создан и в него загружен необходимый образ

```bash
docker pull lachugin88/route-tasker:v1
v1: Pulling from lachugin88/route-tasker
c6a83fedfae6: Pull complete 
65a251014d5d: Pull complete 
aef954ea7f60: Pull complete 
84bd4599e62c: Pull complete 
dce1d9590abe: Pull complete 
c76e63202c02: Pull complete 
565c277c17e0: Pull complete 
fc24908b1a8e: Pull complete 
127cc9c63b05: Pull complete 
Digest: sha256:4b7f8672238685cd4f72a66581fe0e07635297c599efec944c9af9abe11ea849
Status: Downloaded newer image for lachugin88/route-tasker:v1
docker.io/lachugin88/route-tasker:v1
```

- убедиться, что теперь на ВМ есть образ службы

```bash
docker image ls
REPOSITORY                TAG       IMAGE ID       CREATED        SIZE
lachugin88/route-tasker   v1        1e0b5557b8dd   26 hours ago   66.6MB
```

- запустить контейнер из скаченного образа

```bash
docker run -dt -p 5050:5050 --rm --name routetasker lachugin88/route-tasker:v1
a2b4856a3909173bf43337156480620cfdd441e88789092f6509298624478804
```

- убедиться, что контейнер запущен

```bash
docker ps
CONTAINER ID   IMAGE                        COMMAND                  CREATED         STATUS         PORTS                                       NAMES
a2b4856a3909   lachugin88/route-tasker:v1   "python3 route_taske…"   8 seconds ago   Up 8 seconds   0.0.0.0:5050->5050/tcp, :::5050->5050/tcp   routetasker
```

- убедиться, что сервис работает (отвечает на REST-API запросы)

```bash
curl -X GET -i "http://127.0.0.1:5050/api/routetask?VGN=1000&boardID=777777777"
HTTP/1.1 200 OK
Server: Werkzeug/3.0.4 Python/3.10.14
Date: Fri, 06 Sep 2024 19:26:41 GMT
Content-Type: application/json
Content-Length: 122
Connection: close

{"order_number":11,"route_dir":0,"route_id":"1","table_number":102,"trip_id":"1","trip_number":12,"trip_short_name":"00"}
```



## ДЗ 4: Docker

Для сборки Docker-образа:

- перейти в каталог `src/`
- выполнить команду `docker build -t route_tasker_server:v1 -f Dockerfile.server .`
- убедиться, что собрался новый образ

```bash
docker images
REPOSITORY                                 TAG       IMAGE ID       CREATED          SIZE
route_tasker_server                        latest    40286880ae18   48 seconds ago   66.6MB
```

- убедиться, что в текущий момент сервис не работает

```bash
curl -X GET -i "http://127.0.0.1:5050/api/routetask?VGN=1000&boardID=777777777"
curl: (7) Failed to connect to 127.0.0.1 port 5050: Connection refused
```

- запустить контейнер из образа в фоновом режиме и открыть порт 5050 для работы сервера

```bash
docker run -dt -p 5050:5050 --rm --name routetasker route_tasker_server:latest 
89cab5653289f259e128b446f4a99ee737fda3e21728651e2213aeed1c5daefe
```

- убедиться, что контейнер запущен, порты открыты

```bash
docker ps
CONTAINER ID   IMAGE                        COMMAND                  CREATED          STATUS          PORTS                                       NAMES
89cab5653289   route_tasker_server:latest   "python3 route_taske…"   36 seconds ago   Up 34 seconds   0.0.0.0:5050->5050/tcp, :::5050->5050/tcp   routetasker
```

- убедиться, что сервис запущен и отвечает на REST-API запросы

```bash
curl -X GET -i "http://127.0.0.1:5050/api/routetask?VGN=1000&boardID=777777777"
HTTP/1.1 200 OK
Server: Werkzeug/3.0.4 Python/3.10.14
Date: Thu, 05 Sep 2024 11:23:13 GMT
Content-Type: application/json
Content-Length: 122
Connection: close

{"order_number":11,"route_dir":0,"route_id":"1","table_number":102,"trip_id":"1","trip_number":12,"trip_short_name":"00"}
```



## ДЗ 3: GitLab && Yandex Cloud

Чтобы развернуть сеть с бастионов через скрипт-файл с помощью команд yc cli, нужно

- перейти в каталог `yc_cli`
- запустить скрипт на исполнение, в итоге получем приблизительно такой вывод

```bash
./hw3_bastion_infra.sh 
Параметры:
YC_FOLDER                  = b1g3ilj0grh6j4fqspk2
YC_ZONE                    = ru-central1-d
YC_INTERNAL_NET_NAME       = bastion-internal-net
YC_INTERNAL_SUBNET_NAME    = bastion-internal-subnet
YC_INTERNAL_SEC_GROUP_NAME = bastion-internal-sg
YC_EXTERNAL_NET_NAME       = bastion-external-net
YC_EXTERNAL_SUBNET_NAME    = bastion-external-subnet
YC_EXTERNAL_SEC_GROUP_NAME = bastion-external-sg
--- формируем сегмент ВНУТРЕННЕЙ сети бастиона...
internal_net_id    = enpo95tvevaj1etsiesi
internal_subnet_id = fl8tlo4llfg05btjbuji
internal_sgroup_id = enpim4iin3132l6r5r83
--- формируем сегмент ВНЕШНЕЙ сети бастиона...
external_net_id    = enpvdekp3cmbkblet0kr
external_subnet_id = fl8sqtion3kk32eb8oh3
external_sgroup_id = enpqp9ibk5svjo4lpcdj
--- запускаем ВМ бастиона и рабочего хоста...
bastion_host_id = fv4ehvcs9459dkatdb4m
hidden_host_id  = fv47n9q8n6ciooik7aia
```


## ДЗ 2: Yandex Cloud

В инфраструктуре Yandex Cloud доступ через Bastion/SSH настроен.  
Создано 2 ВМ:

- сам бастион хост (IP адрес - 84.201.146.204)
- тачка, на которой запущена служба (IP адрес - 172.16.16.23)

У ВМ с сервисом нет внешнего IP адреса. Есть только один внешний IP - статический для бастиона.  
Секьюрити группы разрешают только SSH на 22 порту, поэтому проверить можно только зайдя на ВМ через бастион, и дернув curl

Чтобы попасть на бастион:

```bash
ssh bastion@84.201.146.204
```

Чтобы попасть на тачку через бастион:

```bash
ssh -J bastion@84.201.146.204 user@172.16.16.23
```

Дернуть curl (REST API к запущенному серверу на самой же ВМ) и ожидать JSON в ответ:

```bash
curl -X GET -i "http://127.0.0.1:5050/api/routetask?VGN=1000&boardID=777777777"
```



## Прочее

Для запуска службы на виртуальной машине в виде отдельного сервиса автоматом при старте:

- сервисный файл поместить в `/etc/systemd/system/route_tasker_server.service`
- включить службу:
  - `sudo systemctl enable`
  - `sudo systemctl start`
