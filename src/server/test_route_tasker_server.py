#!/usr/bin/env python3

'''Тесты сервиса'''

import pytest   # pylint: disable=unused-import
from route_tasker_server import app

def test_get_all_books():
    """Тест наличия ответа."""

    response = app.test_client().get("/")
    assert response.status_code == 200
    assert "X-Test" in response.headers
    assert "ololo" == response.headers["X-Test"]
