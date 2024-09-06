# lachugin_project

## ДЗ 4: Docker

Для сборки Docker-образа:

- перейти в каталог `src/`
- выполнить команду `docker build -t route_tasker_server -f Dockerfile.server .`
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

---

## Прочее

Для запуска службы на виртуальной машине в виде отдельного сервиса автоматом при старте:

- сервисный файл поместить в `/etc/systemd/system/route_tasker_server.service`
- включить службу:
  - `sudo systemctl enable`
  - `sudo systemctl start`

