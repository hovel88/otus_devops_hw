#!/usr/bin/env python3

'''Utility plays role of HTTP-API REST server for routetasker module'''

import os
import logging
import psycopg2 as pgsql
from time import gmtime, strftime
from flask import Flask, make_response, jsonify, request

# ---------------------------------------------------------
# переменные, необходимые для работы
#
_server_address = "0.0.0.0"
_server_port    = 5050

_db_table   = os.environ['DB_TABLE']
_connection = pgsql.connect(host     = os.environ['DB_HOST'],
                            database = 'postgres',
                            user     = 'postgres',
                            password = os.environ['POSTGRES_PASSWORD'])
_cursor = _connection.cursor()

logging.basicConfig(filename = "route_tasker_server.log",
                    filemode = "w",
                    format   = "%(asctime)s [%(name)s] %(levelname)s -- %(message)s",
                    level    = logging.DEBUG)
_app = Flask(__name__)
_app.config.update(#DEBUG     = True,
                   FLASK_ENV = "development")

# ---------------------------------------------------------
# функции для чтения и вывода конфига маршрутных заданий
#
'''
формат ростера      = словарь
ключи словаря       = кортежи формата
                        (vgn, board_id)
                        (<string>, <string>)
значения словаря    = список маршрутных заданий формата
                        [{...}, {...}, {...}]
маршрутное задание  = словарь формата
    {
        "route_id": <string: "123">,
        "route_dir": <enum: 0, 1, 3>,
        "order_number": <int: 1>,
        "trip_number": <int: 2>,
        "table_number": <int: 3>,           // optional
        "trip_short_name": <string: "00">,  // optional
        "trip_id": <string: "234">          // optional
    }
'''

# ---------------------------------------------------------
# прочие вспомогательные методы
#

def task_vehicle_in_roster(vgn, board_id, current_time):
    if vgn is None or board_id is None:
        # ошибка в параметрах, такого ключа (ТС) в словаре точно нет
        return False, dict()

    request_to_read = "SELECT task_route_id, task_route_dir, task_order_number, task_trip_number, task_table_number, task_trip_short_name, task_trip_id FROM " + _db_table + " WHERE vgn = %s AND board_id= %s AND begin_task <= %s::time AND end_task > %s::time LIMIT 1;"
    request_params  = (vgn, board_id, current_time, current_time)
    _cursor.execute(request_to_read, request_params)
    data = _cursor.fetchall()

    # 0              1               2                  3                 4                  5                     6
    # task_route_id, task_route_dir, task_order_number, task_trip_number, task_table_number, task_trip_short_name, task_trip_id
    for row in data:
        task = dict()
        task["route_id"]        = row[0]
        task["route_dir"]       = row[1]
        task["order_number"]    = row[2]
        task["trip_number"]     = row[3]
        task["table_number"]    = row[4]
        task["trip_short_name"] = row[5]
        task["trip_id"]         = row[5]
        return True, task
    # ключа (ТС) с такими параметрами в словаре нет
    return False, dict()

def print_request(req):
    method      = req.method
    url         = req.url
    remote_addr = req.remote_addr
    remote_port = req.environ.get('REMOTE_PORT')
    headers     = req.headers
    _app.logger.debug("Request Headers\nRemote-Address: %s:%s\n%s  %s\n%s", remote_addr, remote_port, method, url, headers)

# ---------------------------------------------------------
# методы обрабатываемых REST запросов
#

@_app.route("/api/routetask", methods = ['GET'])
def get_routetask():
    # пример запроса
    #   http://10.20.30.40:5050/api/routetask?VGN=101010&boardID=202020
    print_request(request)

    current_time = strftime("%H:%M:%S", gmtime()) # например '12:46:10'
    _app.logger.debug("Current time: %s", current_time)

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
    _app.logger.debug("RECV /api/routetask   [VGN='%s'   boardID='%s']", vgn, board_id)
    found, task = task_vehicle_in_roster(vgn, board_id, current_time)
    if found:
        _app.logger.debug("     requested vehicle (%s, %s) was found in roster", vgn, board_id)
        if not task:
            # ТС с указанными параметрами найден в ростере
            # но для этого ТС нет маршрутного задания
            resp_data = ""
            resp_code = 204
            _app.logger.debug("     there is NO route task for requested vehicle (%s, %s)", vgn, board_id)
        else:
            # ТС с указанными параметрами найден в ростере
            # и для этого ТС найдено маршрутное задание
            resp_data = jsonify(task)
            resp_code = 200
            _app.logger.debug("     there is one more route task for requested vehicle (%s, %s). task details:\n     %s", vgn, board_id, str(task))
    else:
        # ТС с указанными параметрами нет в ростере
        resp_data = ""
        resp_code = 400
        _app.logger.debug("     requested vehicle (%s, %s) was NOT found in roster", vgn, board_id)

    response    = make_response(resp_data, resp_code, resp_header)
    return response


@_app.route("/api/cancel", methods = ['GET'])
def get_cancel():
    # пример запроса
    #   http://10.20.30.40:5050/api/cancel?VGN=101010&boardID=202020&type=error
    print_request(request)

    current_time = strftime("%H:%M:%S", gmtime()) # например '12:46:10'
    _app.logger.debug("Current time: %s", current_time)

    response    = None
    resp_data   = ""
    resp_code   = 200
    resp_header = {"Content-Type": "application/json"}
    args        = request.args
    vgn         = ""
    board_id    = ""
    type        = ""
    if "VGN" in args:
        vgn = args.get("VGN")
    if "boardID" in args:
        board_id = args.get("boardID")
    if "type" in args:
        type = args.get("type")
    _app.logger.debug("RECV /api/cancel   [VGN='%s'   boardID='%s'   type='%s']", vgn, board_id, type)
    found, _ = task_vehicle_in_roster(vgn, board_id, current_time)
    if found:
        _app.logger.debug("     requested vehicle (%s, %s) was found in roster", vgn, board_id)
    else:
        _app.logger.debug("     requested vehicle (%s, %s) was NOT found in roster", vgn, board_id)

    # для этого запроса не предусмотрено логики, только пишем в лог и всегда возвращаем код успеха
    response    = make_response(resp_data, resp_code, resp_header)
    return response


@_app.route("/api/routeselected", methods = ['GET'])
def get_routeselected():
    # пример запроса
    #   http://10.20.30.40:5050/api/routeselected?VGN=101010&boardID=202020&flag=auto&routeID=123&direction=1
    print_request(request)

    current_time = strftime("%H:%M:%S", gmtime()) # например '12:46:10'
    _app.logger.debug("Current time: %s", current_time)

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
    _app.logger.debug("RECV /api/routeselected   [VGN='%s'   boardID='%s'   flag='%s'   routeID='%s'   direction='%s']", vgn, board_id, flag, route_id, direction)
    found, _ = task_vehicle_in_roster(vgn, board_id, current_time)
    if found:
        _app.logger.debug("     requested vehicle (%s, %s) was found in roster", vgn, board_id)
    else:
        _app.logger.debug("     requested vehicle (%s, %s) was NOT found in roster", vgn, board_id)

    # для этого запроса не предусмотрено логики, только пишем в лог и всегда возвращаем код успеха
    response    = make_response(resp_data, resp_code, resp_header)
    return response

# ---------------------------------------------------------
# запуск сервера
#

def main():
    _app.run(host=_server_address, port=_server_port)


if __name__ == '__main__':
    main()
    _cursor.close()
    _connection.close()

# примеры запросов для теста

# curl -X GET -i "http://192.168.0.28:5050/api/routetask?VGN=1000&boardID=1001"
# curl -X GET -i "http://192.168.0.28:5050/api/cancel?VGN=1000&boardID=1001&type=error"
# curl -X GET -i "http://192.168.0.28:5050/api/routeselected?VGN=1000&boardID=1001&flag=auto&routeID=123&direction=1"

# curl -X GET -i "http://192.168.0.28:5050/api/routetask?VGN=2000&boardID=2001"
# curl -X GET -i "http://192.168.0.28:5050/api/cancel?VGN=2000&boardID=2001&type=error"
# curl -X GET -i "http://192.168.0.28:5050/api/routeselected?VGN=2000&boardID=2001&flag=auto&routeID=123&direction=1"
