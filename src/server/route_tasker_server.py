#!/usr/bin/env python3

'''Utility plays role of HTTP-API REST server for routetasker module'''

from time import gmtime, strftime
from urllib.parse import urlparse
import os
import logging
import psycopg2 as pgsql
from flask import Flask, make_response, jsonify, request

from typing import Iterable
from prometheus_client import generate_latest
from opentelemetry import trace, metrics
from opentelemetry.sdk.resources import Resource
from opentelemetry.metrics import get_meter, Observation, CallbackOptions
from opentelemetry.sdk.metrics import MeterProvider
from opentelemetry.sdk.metrics.export import PeriodicExportingMetricReader
from opentelemetry.exporter.prometheus import PrometheusMetricReader
from opentelemetry.sdk.resources import SERVICE_NAME, Resource


# ---------------------------------------------------------

resource = Resource.create({SERVICE_NAME: os.environ.get('APP_SERVICE_NAME', "routetasker-service")})

reader = PrometheusMetricReader()
meter_provider = MeterProvider(resource=resource, metric_readers=[reader])
metrics.set_meter_provider(meter_provider)

def cpu_time_callback(options: CallbackOptions) -> Iterable[Observation]:
    observations = []
    with open("/proc/stat") as procstat:
        procstat.readline()  # skip the first line
        for line in procstat:
            if not line.startswith("cpu"):
                break
            cpu, *states = line.split()
            observations.append(Observation(
                int(states[0]) // 100, {"cpu": cpu, "state": "user"}))
            observations.append(Observation(
                int(states[1]) // 100, {"cpu": cpu, "state": "nice"}))
            observations.append(Observation(
                int(states[2]) // 100, {"cpu": cpu, "state": "system"}))
    return observations

meter = get_meter("simple-meter")
counter = meter.create_counter("simple-counter")
meter.create_observable_counter(
    "system.cpu.time",
    callbacks=[cpu_time_callback],
    unit="s",
    description="CPU time"
)

# ---------------------------------------------------------
# переменные, необходимые для работы
#
SERVER_ADDRESS = "0.0.0.0"
SERVER_PORT    = 5050

_test_mode  = False     # pylint: disable=invalid-name
_db_table   = None      # pylint: disable=invalid-name
_connection = None      # pylint: disable=invalid-name
_cursor     = None      # pylint: disable=invalid-name
if 'DB_TABLE' in os.environ and 'DB_URI' in os.environ:
    _test_mode = False
    _db_table  = os.environ['DB_TABLE']

    # result = urlparse("postgresql://postgres:ololo@routetasker-db-service/postgres")
    result = urlparse(os.environ['DB_URI'])
    username = result.username
    password = result.password
    hostname = result.hostname
    database = result.path[1:]
    _connection = pgsql.connect(database = database,
                                user     = username,
                                password = password,
                                host     = hostname)
    _cursor = _connection.cursor()
else:
    _test_mode = True

logging.basicConfig(filename = "route_tasker_server.log",
                    filemode = "w",
                    format   = "%(asctime)s [%(name)s] %(levelname)s -- %(message)s",
                    level    = logging.DEBUG)
app = Flask(__name__)
app.config.update(FLASK_ENV="development")

# формат ростера      = словарь
# ключи словаря       = кортежи формата
#                         (vgn, board_id)
#                         (<string>, <string>)
# значения словаря    = список маршрутных заданий формата
#                         [{...}, {...}, {...}]
# маршрутное задание  = словарь формата
#     {
#         "route_id": <string: "123">,
#         "route_dir": <enum: 0, 1, 3>,
#         "order_number": <int: 1>,
#         "trip_number": <int: 2>,
#         "table_number": <int: 3>,           // optional
#         "trip_short_name": <string: "00">,  // optional
#         "trip_id": <string: "234">          // optional
#     }

# ---------------------------------------------------------
# прочие вспомогательные методы
#


def test_task_vehicle_in_roster():
    """Извлечение задачи для теста."""
    return False, {}


def db_task_vehicle_in_roster(vgn, board_id, current_time):
    """Извлекает из базы задачу по указанным параметрам."""

    if vgn is None or board_id is None:
        # ошибка в параметрах, такого ключа (ТС) в словаре точно нет
        return False, {}

    select_part = """
    SELECT task_route_id, task_route_dir,
           task_order_number, task_trip_number,
           task_table_number, task_trip_short_name,
           task_trip_id
    """
    from_part = " FROM " + _db_table
    where_part = """
    WHERE vgn = %s
      AND board_id= %s
      AND begin_task <= %s::time
      AND end_task > %s::time
    """
    limit_part = " LIMIT 1 "
    request_to_read = select_part + from_part + where_part + limit_part + ";"
    request_params  = (vgn, board_id, current_time, current_time)
    _cursor.execute(request_to_read, request_params)
    data = _cursor.fetchall()

    for row in data:
        task = {}
        task["route_id"]        = row[0]    # from SELECT `task_route_id`
        task["route_dir"]       = row[1]    # from SELECT `task_route_dir`
        task["order_number"]    = row[2]    # from SELECT `task_order_number`
        task["trip_number"]     = row[3]    # from SELECT `task_trip_number`
        task["table_number"]    = row[4]    # from SELECT `task_table_number`
        task["trip_short_name"] = row[5]    # from SELECT `task_trip_short_name`
        task["trip_id"]         = row[6]    # from SELECT `task_trip_id`
        return True, task
    # ключа (ТС) с такими параметрами в словаре нет
    return False, {}


def task_vehicle_in_roster(vgn, board_id, current_time):
    """Прокси функция."""

    if _test_mode:
        return test_task_vehicle_in_roster()
    return db_task_vehicle_in_roster(vgn, board_id, current_time)

def print_request(req):
    """Печатает хедеры HTTP-запроса."""

    method      = req.method
    url         = req.url
    remote_addr = req.remote_addr
    remote_port = req.environ.get('REMOTE_PORT')
    headers     = req.headers
    app.logger.debug("Request Headers\nRemote-Address: %s:%s\n%s  %s\n%s",
                     remote_addr, remote_port, method, url, headers)

# ---------------------------------------------------------
# методы обрабатываемых REST запросов
#


# пример запроса
#   http://10.20.30.40:5050/
@app.route("/", methods = ['GET'])
def get_routetask_test():
    """Обработчик REST-API для теста."""

    resp_data   = ""
    resp_code   = 200
    resp_header = {"X-Test": "ololo"}
    response = make_response(resp_data, resp_code, resp_header)
    return response


# пример запроса
#   http://10.20.30.40:5050/api/routetask?VGN=101&boardID=202
@app.route("/api/routetask", methods = ['GET'])
def get_routetask():
    """Обработчик REST-API для ресурса `/api/routetask`."""

    print_request(request)

    current_time = strftime("%H:%M:%S", gmtime())   # например '12:46:10'
    app.logger.debug("Current time: %s", current_time)

    response    = None
    resp_data   = ""
    resp_code   = 200
    resp_header = {"Content-Type": "application/json"}
    args        = request.args
    vgn         = ""
    board_id    = ""
    if "VGN" in args:
        vgn = args.get("VGN")
    if "boardID" in args:
        board_id = args.get("boardID")
    app.logger.debug("RECV /api/routetask")
    app.logger.debug("[VGN='%s'   boardID='%s']",
                    vgn, board_id)
    found, task = task_vehicle_in_roster(vgn, board_id, current_time)
    if found:
        app.logger.debug("  requested vehicle (%s, %s) was found in roster",
                        vgn, board_id)
        if not task:
            # ТС с указанными параметрами найден в ростере
            # но для этого ТС нет маршрутного задания
            resp_data = ""
            resp_code = 204
            app.logger.debug("  there is NO route task for requested vehicle (%s, %s)",
                            vgn, board_id)
        else:
            # ТС с указанными параметрами найден в ростере
            # и для этого ТС найдено маршрутное задание
            resp_data = jsonify(task)
            resp_code = 200
            app.logger.debug("  there is one more route task for requested vehicle (%s, %s):\n  %s",
                            vgn, board_id, str(task))
    else:
        # ТС с указанными параметрами нет в ростере
        resp_data = ""
        resp_code = 400
        app.logger.debug("  requested vehicle (%s, %s) was NOT found in roster",
                        vgn, board_id)

    response = make_response(resp_data, resp_code, resp_header)
    return response


# пример запроса
#   http://10.20.30.40:5050/api/cancel?VGN=101&boardID=202&type=error
@app.route("/api/cancel", methods = ['GET'])
def get_cancel():
    """Обработчик REST-API для ресурса `/api/cancel`."""

    print_request(request)

    current_time = strftime("%H:%M:%S", gmtime())   # например '12:46:10'
    app.logger.debug("Current time: %s", current_time)

    response    = None
    resp_data   = ""
    resp_code   = 200
    resp_header = {"Content-Type": "application/json"}
    args        = request.args
    vgn         = ""
    board_id    = ""
    reason_type = ""
    if "VGN" in args:
        vgn = args.get("VGN")
    if "boardID" in args:
        board_id = args.get("boardID")
    if "type" in args:
        reason_type = args.get("type")
    app.logger.debug("RECV /api/cancel")
    app.logger.debug("[VGN='%s'   boardID='%s'   type='%s']",
                    vgn, board_id, reason_type)
    found, _ = task_vehicle_in_roster(vgn, board_id, current_time)
    if found:
        app.logger.debug("  requested vehicle (%s, %s) was found in roster",
                        vgn, board_id)
    else:
        app.logger.debug("  requested vehicle (%s, %s) was NOT found in roster",
                        vgn, board_id)

    # для этого запроса не предусмотрено логики, только пишем в лог и всегда возвращаем код успеха
    response = make_response(resp_data, resp_code, resp_header)
    return response


# пример запроса
#   http://10.20.30.40:5050/api/routeselected?VGN=101&boardID=202&flag=auto&routeID=123&direction=1
@app.route("/api/routeselected", methods = ['GET'])
def get_routeselected():
    """Обработчик REST-API для ресурса `/api/routeselected`."""

    print_request(request)

    current_time = strftime("%H:%M:%S", gmtime())   # например '12:46:10'
    app.logger.debug("Current time: %s", current_time)

    response    = None
    resp_data   = ""
    resp_code   = 200
    resp_header = {"Content-Type": "application/json"}
    args        = request.args
    vgn         = ""
    board_id    = ""
    flag        = ""
    route_id    = ""
    direction   = ""
    if "VGN" in args:
        vgn = args.get("VGN")
    if "boardID" in args:
        board_id = args.get("boardID")
    if "flag" in args:
        flag = args.get("flag")
    if "routeID" in args:
        route_id = args.get("routeID")
    if "direction" in args:
        direction = args.get("direction")
    app.logger.debug("RECV /api/routeselected")
    app.logger.debug("[VGN='%s'   boardID='%s'   flag='%s'   routeID='%s'   direction='%s']",
                    vgn, board_id, flag, route_id, direction)
    found, _ = task_vehicle_in_roster(vgn, board_id, current_time)
    if found:
        app.logger.debug("  requested vehicle (%s, %s) was found in roster",
                        vgn, board_id)
    else:
        app.logger.debug("  requested vehicle (%s, %s) was NOT found in roster",
                        vgn, board_id)

    # для этого запроса не предусмотрено логики, только пишем в лог и всегда возвращаем код успеха
    response = make_response(resp_data, resp_code, resp_header)
    return response


@app.route('/metrics')
def metrics():
    """Обработчик REST-API для ресурса `/metrics` для сбора Prometeus-метрик."""

    return generate_latest()

# ---------------------------------------------------------
# запуск сервера
#


def main():
    """Запуск сервиса."""

    app.run(host=SERVER_ADDRESS, port=SERVER_PORT)


if __name__ == '__main__':
    main()
    _cursor.close()
    _connection.close()
