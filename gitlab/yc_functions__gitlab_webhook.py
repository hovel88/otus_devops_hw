import json
import logging
import urllib.parse
import requests

def handler(event, context):
    logger = logging.getLogger('fu')
    logger.setLevel(logging.DEBUG)
    s = json.dumps(
            {
                'event': event,
                'context': context,
            }, 
            default=vars)
    logger.debug('input ==> ' + s)

    telegram_bot_token = '72'
    telegram_chat_id   = '-1'

    if "body" in event:
        req = json.loads(event["body"])
        if "event_name" in req:
            if "push" == req["event_name"]:
                user_name           = req["user_name"]
                repo_name           = req["repository"]["name"]
                last_commit_message = req["commits"][-1]["title"]

                msg      = "Репозиторий: " + repo_name + ". '" + user_name + "' запушил коммит '" + last_commit_message + "'"
                safe_msg = urllib.parse.quote_plus(msg)
                requests.get("https://api.telegram.org/bot" + telegram_bot_token + "/sendMessage?chat_id=" + telegram_chat_id + "&text=" + safe_msg)

    return {
        'statusCode': 200,
        'headers': {
            'Content-Type': 'text/plain'
        },
        'body': 'Yandex Cloud Functions handler - OK',
    }
