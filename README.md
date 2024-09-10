# lachugin_project

## ДЗ 6: Docker && Volumes

- перейти в каталог `src/`
- создать сеть (пользовательский бридж)

```bash
docker network create --driver bridge route_tasker_network
```

- запустить контейнер под именем **routetasker** из образа **lachugin88/route-tasker:v2**.  
подключить его к новой сети **route_tasker_network**.  
пробросить порт 5050 из хоста в контейнер

```bash
docker run -dt -p 5050:5050 --rm --name routetasker lachugin88/route-tasker:v2
```

- запустить контейнер под именем **routetasker-db** из образа **lachugin88/route-tasker-db:v1**.  
подключить его к новой сети **route_tasker_network**.  
пробросить в контейнер файл `./db/init-db.sh` из хоста в `/docker-entrypoint-initdb.d/init-db.sh` в контейнере. тут содержится скрипт для первоначальной инициализации базы.
также подключить **volume** для хранения базы на файловой системе хоста. для этого будем использовать локальный каталог `./db/volume_data`.

```bash
$ docker run -it -v "$(pwd)/db/init-db.sh:/docker-entrypoint-initdb.d/init-db.sh" -v "$(pwd)/db/volume_data:/var/lib/postgresql/data" -e POSTGRES_PASSWORD=ololo --rm --network route_tasker_network --name routetasker-db lachugin88/route-tasker-db:v1
```

## ДЗ 5: Docker && Docker Registry

Создан репозиторий (**lachugin88/route-tasker**) на Docker Hub. Туда запушен образ службы под версией 1 (**v1**).
Поднята виртуальная машина, на ней установлен docker.
Ключ доступа - такой же как и для бастионного хоста.

Проверка доступности образов:

- убедиться, что никаких образов на ВМ нет

```bash
$ docker image ls
REPOSITORY   TAG       IMAGE ID   CREATED   SIZE
```

- убедиться, что служба не запущена (никто не отвечает на REST-API запросы)

```bash
$ curl -X GET -i "http://127.0.0.1:5050/api/routetask?VGN=1000&boardID=777777777"
curl: (7) Failed to connect to 127.0.0.1 port 5050 after 0 ms: Couldn't connect to server
```

- спуллить образ с Docker Hub, репозиторий lachugin88/route-tasker (версия v1). убедиться, что репозиторий создан и в него загружен необходимый образ

```bash
$ docker pull lachugin88/route-tasker:v1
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

- убедиться, что тепрь на ВМ есть образ службы

```bash
$ docker image ls
REPOSITORY                TAG       IMAGE ID       CREATED        SIZE
lachugin88/route-tasker   v1        1e0b5557b8dd   26 hours ago   66.6MB
```

- запустить контейнер из скаченного образа

```bash
$ docker run -dt -p 5050:5050 --rm --name routetasker lachugin88/route-tasker:v1
a2b4856a3909173bf43337156480620cfdd441e88789092f6509298624478804
```

- убедиться, что контейнер запущен

```bash
$ docker ps
CONTAINER ID   IMAGE                        COMMAND                  CREATED         STATUS         PORTS                                       NAMES
a2b4856a3909   lachugin88/route-tasker:v1   "python3 route_taske…"   8 seconds ago   Up 8 seconds   0.0.0.0:5050->5050/tcp, :::5050->5050/tcp   routetasker
```

- убедиться, что сервис работает (отвечает на REST-API запросы)

```bash
$ curl -X GET -i "http://127.0.0.1:5050/api/routetask?VGN=1000&boardID=777777777"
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
$ docker images
REPOSITORY                                 TAG       IMAGE ID       CREATED          SIZE
route_tasker_server                        latest    40286880ae18   48 seconds ago   66.6MB
```

- убедиться, что в текущий момент сервис не работает

```bash
$ curl -X GET -i "http://127.0.0.1:5050/api/routetask?VGN=1000&boardID=777777777"
curl: (7) Failed to connect to 127.0.0.1 port 5050: Connection refused
```

- запустить контейнер из образа в фоновом режиме и открыть порт 5050 для работы сервера

```bash
$ docker run -dt -p 5050:5050 --rm --name routetasker route_tasker_server:latest 
89cab5653289f259e128b446f4a99ee737fda3e21728651e2213aeed1c5daefe
```

- убедиться, что контейнер запущен, порты открыты

```bash
$ docker ps
CONTAINER ID   IMAGE                        COMMAND                  CREATED          STATUS          PORTS                                       NAMES
89cab5653289   route_tasker_server:latest   "python3 route_taske…"   36 seconds ago   Up 34 seconds   0.0.0.0:5050->5050/tcp, :::5050->5050/tcp   routetasker
```

- убедиться, что сервис запущен и отвечает на REST-API запросы

```bash
$ curl -X GET -i "http://127.0.0.1:5050/api/routetask?VGN=1000&boardID=777777777"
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

- перейти в катало `script`
- запустить скрипт на исполнение, в итоге получем приблизительно такой вывод

```bash
$ ./hw3_bastion_infra.sh 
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


---

## Прочее

Для запуска службы на виртуальной машине в виде отдельного сервиса автоматом при старте:

- сервисный файл поместить в `/etc/systemd/system/route_tasker_server.service`
- включить службу:
  - `sudo systemctl enable`
  - `sudo systemctl start`

