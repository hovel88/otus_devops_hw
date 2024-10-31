#!/usr/bin/env python3

'''Utility plays role of HTTP-API REST server for routetasker module'''

from time import gmtime, strftime
from urllib.parse import urlparse
import os
import logging
import logging.config
import psycopg2 as pgsql
from flask import Flask, make_response, jsonify, request

from typing import Iterable
from prometheus_client import generate_latest

from opentelemetry import trace, metrics
from opentelemetry.sdk.resources import Resource
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import BatchSpanProcessor
from opentelemetry.exporter.otlp.proto.grpc.trace_exporter import OTLPSpanExporter
from opentelemetry.exporter.prometheus import PrometheusMetricReader
from opentelemetry.metrics import Observation, CallbackOptions
from opentelemetry.sdk.metrics import MeterProvider
from opentelemetry.instrumentation.flask import FlaskInstrumentor
from opentelemetry.instrumentation.logging import LoggingInstrumentor
from opentelemetry.sdk.resources import SERVICE_NAME, Resource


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



app = Flask(__name__)
app.config.update(FLASK_ENV="development")

# ---------------------------------------------------------

FlaskInstrumentor().instrument_app(app)

def cpu_time_callback(options: CallbackOptions) -> Iterable[Observation]:
    """Одна из функций подсчета метрик приложения."""

    observations = []
    with open("/proc/stat") as procstat:
        procstat.readline()  # skip the first line
        for line in procstat:
            if not line.startswith("cpu"):
                break
            cpu, *states = line.split()
            observations.append(Observation(int(states[0]) // 100, {"cpu": cpu, "state": "user"}))
            observations.append(Observation(int(states[1]) // 100, {"cpu": cpu, "state": "nice"}))
            observations.append(Observation(int(states[2]) // 100, {"cpu": cpu, "state": "system"}))
    return observations

def init_metrics(resource):
    """Инициализация счетчиков приложения."""

    metrics.set_meter_provider(MeterProvider(resource=resource, metric_readers=[PrometheusMetricReader()]))
    meter = metrics.get_meter_provider().get_meter(__name__)
    meter.create_observable_counter("system.cpu.time", callbacks=[cpu_time_callback], unit="s", description="CPU time")
    request_counter = meter.create_counter(name="request_counter", description="Number of requests", unit="1")
    return request_counter

def init_traces(resource):
    """Инициализация трейсера вызовов приложения."""

    processor = BatchSpanProcessor(OTLPSpanExporter(endpoint=os.environ.get('TRACE_ENDPOINT', "http://localhost:4317")))
    trace.set_tracer_provider(TracerProvider(resource=resource))
    trace.get_tracer_provider().add_span_processor(processor)
    tracer = trace.get_tracer(__name__)
    return tracer

def init_logs():
    """Инициализация системы логирования приложения."""

    LoggingInstrumentor().instrument(set_logging_format=True)
    LoggingInstrumentor().instrument(log_level=logging.DEBUG)
    logging.config.dictConfig({
        'version': 1,
        'formatters': {
            'default': {
                'format': '%(asctime)s %(levelname)s [%(name)s] [%(filename)s:%(lineno)d] [trace_id=%(otelTraceID)s span_id=%(otelSpanID)s resource.service.name=%(otelServiceName)s trace_sampled=%(otelTraceSampled)s] -- %(message)s',
            }
        },
        'handlers': {
            # 'wsgi': {
            #     'class': 'logging.StreamHandler',
            #     'stream': 'ext://flask.logging.wsgi_errors_stream',
            #     'formatter': 'default'
            # }
            # 'file': {
            #     'class': 'logging.FileHandler',
            #     'filename': 'log/flask.log',
            #     'formatter': 'default',
            # },
            'default': { 
                'class': 'logging.StreamHandler',
                'stream': 'ext://sys.stdout',  # Default is stderr
                'formatter': 'default'
            }
        },
        'root': {
            'level': 'DEBUG',
            'handlers': ['default']
        }
    })

resource = Resource.create({SERVICE_NAME: os.environ.get('APP_SERVICE_NAME', "routetasker_srv")})
request_counter = init_metrics(resource)
tracer = init_traces(resource)
init_logs()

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

    with tracer.start_as_current_span("db_task_vehicle_in_roster"):
        if vgn is None or board_id is None:
            # ошибка в параметрах, такого ключа (ТС) в словаре точно нет
            current_span = trace.get_current_span()
            current_span.set_attribute("task_found.value", False)
            current_span.set_attribute("task_detail.value", {})
            current_span.set_attribute("task_reason.value", "empty VGN abd/or board_id keys")
            current_span.add_event("This is a span event")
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
            current_span = trace.get_current_span()
            current_span.set_attribute("task_found.value", True)
            current_span.set_attribute("task_detail.value", task)
            current_span.set_attribute("task_reason.value", "ok")
            current_span.add_event("This is a span event")
            return True, task

        # ключа (ТС) с такими параметрами в словаре нет
        current_span = trace.get_current_span()
        current_span.set_attribute("task_found.value", False)
        current_span.set_attribute("task_detail.value", {})
        current_span.set_attribute("task_reason.value", "no record in DB with that VGN abd/or board_id keys")
        current_span.add_event("This is a span event")
        return False, {}


def task_vehicle_in_roster(vgn, board_id, current_time):
    """Прокси функция."""

    if _test_mode:
        return test_task_vehicle_in_roster()
    with tracer.start_as_current_span("task_vehicle_in_roster"):
        return db_task_vehicle_in_roster(vgn, board_id, current_time)

def print_request(req):
    """Печатает хедеры HTTP-запроса."""

    with tracer.start_as_current_span("print_request"):
        method      = req.method
        url         = req.url
        remote_addr = req.remote_addr
        remote_port = req.environ.get('REMOTE_PORT')
        headers     = req.headers
        logging.getLogger().debug("Request Headers\nRemote-Address: %s:%s\n%s  %s\n%s",
            remote_addr, remote_port, method, url, headers)

# ---------------------------------------------------------
# методы обрабатываемых REST запросов
#


# пример запроса
#   http://10.20.30.40:5050/
@app.route("/", methods = ['GET'])
def get_routetask_test():
    """Обработчик REST-API для теста."""

    request_counter.add(1)
    with tracer.start_as_current_span("get_root"):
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

    request_counter.add(1)
    with tracer.start_as_current_span("get_api_routetask"):
        print_request(request)

        current_time = strftime("%H:%M:%S", gmtime())   # например '12:46:10'
        logging.getLogger().debug("Current time: %s", current_time)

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
        logging.getLogger().debug("RECV /api/routetask")
        logging.getLogger().debug("[VGN='%s'   boardID='%s']",
            vgn, board_id)
        found, task = task_vehicle_in_roster(vgn, board_id, current_time)
        if found:
            logging.getLogger().debug("  requested vehicle (%s, %s) was found in roster",
                vgn, board_id)
            if not task:
                # ТС с указанными параметрами найден в ростере
                # но для этого ТС нет маршрутного задания
                resp_data = ""
                resp_code = 204
                logging.getLogger().debug("  there is NO route task for requested vehicle (%s, %s)",
                    vgn, board_id)
            else:
                # ТС с указанными параметрами найден в ростере
                # и для этого ТС найдено маршрутное задание
                resp_data = jsonify(task)
                resp_code = 200
                logging.getLogger().debug("  there is one more route task for requested vehicle (%s, %s):\n  %s",
                    vgn, board_id, str(task))
        else:
            # ТС с указанными параметрами нет в ростере
            resp_data = ""
            resp_code = 400
            logging.getLogger().debug("  requested vehicle (%s, %s) was NOT found in roster",
                vgn, board_id)

        response = make_response(resp_data, resp_code, resp_header)
        return response


# пример запроса
#   http://10.20.30.40:5050/api/cancel?VGN=101&boardID=202&type=error
@app.route("/api/cancel", methods = ['GET'])
def get_cancel():
    """Обработчик REST-API для ресурса `/api/cancel`."""

    request_counter.add(1)
    with tracer.start_as_current_span("get_api_cancel"):
        print_request(request)

        current_time = strftime("%H:%M:%S", gmtime())   # например '12:46:10'
        logging.getLogger().debug("Current time: %s", current_time)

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
        logging.getLogger().debug("RECV /api/cancel")
        logging.getLogger().debug("[VGN='%s'   boardID='%s'   type='%s']",
            vgn, board_id, reason_type)
        found, _ = task_vehicle_in_roster(vgn, board_id, current_time)
        if found:
            logging.getLogger().debug("  requested vehicle (%s, %s) was found in roster",
                vgn, board_id)
        else:
            logging.getLogger().debug("  requested vehicle (%s, %s) was NOT found in roster",
                vgn, board_id)

        # для этого запроса не предусмотрено логики, только пишем в лог и всегда возвращаем код успеха
        response = make_response(resp_data, resp_code, resp_header)
        return response


# пример запроса
#   http://10.20.30.40:5050/api/routeselected?VGN=101&boardID=202&flag=auto&routeID=123&direction=1
@app.route("/api/routeselected", methods = ['GET'])
def get_routeselected():
    """Обработчик REST-API для ресурса `/api/routeselected`."""

    request_counter.add(1)
    with tracer.start_as_current_span("get_api_routeselected"):
        print_request(request)

        current_time = strftime("%H:%M:%S", gmtime())   # например '12:46:10'
        logging.getLogger().debug("Current time: %s", current_time)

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
        logging.getLogger().debug("RECV /api/routeselected")
        logging.getLogger().debug("[VGN='%s'   boardID='%s'   flag='%s'   routeID='%s'   direction='%s']",
            vgn, board_id, flag, route_id, direction)
        found, _ = task_vehicle_in_roster(vgn, board_id, current_time)
        if found:
            logging.getLogger().debug("  requested vehicle (%s, %s) was found in roster",
                vgn, board_id)
        else:
            logging.getLogger().debug("  requested vehicle (%s, %s) was NOT found in roster",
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
