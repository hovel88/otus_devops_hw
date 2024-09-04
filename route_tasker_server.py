#!/usr/bin/env python3

'''Utility plays role of HTTP-API REST server for MNT routetasker module'''

import os
import json
import logging
from enum import Enum
from flask import Flask, make_response, jsonify, request

# ---------------------------------------------------------
# переменные, необходимые для работы
#
_server_address = "127.0.0.1"
_server_port    = 5000
_roster         = dict()
_vehicle_tasks  = dict()
class ConfReader(Enum):
    BAD_CONFIG      = 1
    EMPTY_CONFIG    = 2
    OK_CONFIG       = 3
_CONFIG_FILE_NAME = "route_tasker_server.json"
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

def read_config():
    global _server_address
    global _server_port
    global _roster
    global _vehicle_tasks

    ret = ConfReader.BAD_CONFIG
    pwd  = os.getcwd()
    file = os.path.join(pwd, _CONFIG_FILE_NAME)
    print("Finding config file... ", file)
    if not os.path.exists(file) and os.path.isfile(file):
        print("Config file '%s' is NOT present", file)
        print("Utility CAN'T be launched")
        return ret
    print("Reading config file... ", file)
    f = open(file, "r")
    jsonData = json.load(f)
    f.close()

    print("Parsing config file...")
    if "address" not in jsonData:
        print("param 'address' is NOT present, will used default value", _server_address)
    else:
        _server_address = jsonData["address"]
    if "port" not in jsonData:
        print("param 'port' is NOT present, will used default value", _server_port)
    else:
        _server_port = jsonData["port"]
    if "bus_park" not in jsonData:
        print("param 'bus_park' is NOT present")
    else:
        if isinstance(jsonData["bus_park"], list):
            bus_park_vehicles = jsonData["bus_park"]
            for vehicle in bus_park_vehicles:
                vgn      = None
                board_id = None
                if "VGN" not in vehicle:
                    print("param 'VGN' is NOT present")
                else:
                    vgn = vehicle["VGN"]
                if "boardID" not in vehicle:
                    print("param 'boardID' is NOT present")
                else:
                    board_id = vehicle["boardID"]
                if vgn is None or board_id is None:
                    continue
                key = (vgn, board_id)
                val = list()
                if "tasks" in vehicle and isinstance(vehicle["tasks"], list):
                    val = vehicle["tasks"]
                _roster[key]        = val
                _vehicle_tasks[key] = -1

    if not _roster:
        ret = ConfReader.EMPTY_CONFIG
        print("There are NO configured route tasks. Aborting utility")
    else:
        ret = ConfReader.OK_CONFIG
        print("Config file is OK. Starting utility... ")
    return ret


def print_config():
    _app.logger.info("Server Address  : %s", _server_address)
    _app.logger.info("Server Port     : %d", _server_port)
    _app.logger.info("")
    if not _roster:
        _app.logger.info("Vehicles park is empty")
    else:
        i = 0
        for key, val in _roster.items():
            _app.logger.info("Vehicle %d", i)
            i = i + 1
            _app.logger.info("  VGN, Board_ID : %s", str(key))
            _app.logger.info("   #   Route task delail")
            _app.logger.info("  ---  -----------------")
            j = 0
            for task in val:
                _app.logger.info("  {: >3}  {: <}".format(j, str(task)))
                j = j + 1
            _app.logger.info("")
        _app.logger.info("")

# ---------------------------------------------------------
# прочие вспомогательные методы
#

def task_vehicle_in_roster(vgn, board_id, select_new_task):
    global _vehicle_tasks

    if vgn is None or board_id is None:
        # ошибка в параметрах, такого ключа (ТС) в словаре точно нет
        return False, dict()
    key = (vgn, board_id)
    if key in _roster:
        tasks = _roster[key]
        if not tasks:
            # такой ключ (ТС) в словаре есть, но для ТС нет маршрутных заданий
            return True, dict()
        else:
            # такой ключ (ТС) в словаре есть, и для ТС есть маршрутное задание
            num = _vehicle_tasks[key]
            if select_new_task:
                num = num + 1
                if num >= len(tasks):
                    # крутим задания по кругу
                    num = 0
                _vehicle_tasks[key] = num
            return True, tasks[num]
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
    #   http://10.20.30.40:5000/api/routetask?VGN=101010&boardID=202020
    print_request(request)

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
    found, task = task_vehicle_in_roster(vgn, board_id, True)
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
    #   http://10.20.30.40:5000/api/cancel?VGN=101010&boardID=202020&type=error
    print_request(request)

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
    found, _ = task_vehicle_in_roster(vgn, board_id, False)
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
    #   http://10.20.30.40:5000/api/routeselected?VGN=101010&boardID=202020&flag=auto&routeID=123&direction=1
    print_request(request)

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
    found, _ = task_vehicle_in_roster(vgn, board_id, False)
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
    if read_config() == ConfReader.OK_CONFIG:
        print_config()
        _app.run(host=_server_address, port=_server_port)


if __name__ == '__main__':
    main()

# примеры запросов для теста

# curl -X GET -i "http://192.168.0.28:5050/api/routetask?VGN=1000&boardID=1001"
# curl -X GET -i "http://192.168.0.28:5050/api/cancel?VGN=1000&boardID=1001&type=error"
# curl -X GET -i "http://192.168.0.28:5050/api/routeselected?VGN=1000&boardID=1001&flag=auto&routeID=123&direction=1"

# curl -X GET -i "http://192.168.0.28:5050/api/routetask?VGN=2000&boardID=2001"
# curl -X GET -i "http://192.168.0.28:5050/api/cancel?VGN=2000&boardID=2001&type=error"
# curl -X GET -i "http://192.168.0.28:5050/api/routeselected?VGN=2000&boardID=2001&flag=auto&routeID=123&direction=1"
