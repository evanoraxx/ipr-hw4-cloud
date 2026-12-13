import base64
import json
import os
import uuid


def handler(event, context):
    try:
        body = event["body"]
        if event.get("isBase64Encoded"):
            body = base64.b64decode(body)
        data = json.loads(body)
        n = data["n"]
        delay = data.get("seconds", 15)
        if type(n) != int or not 1 <= n <= 1000000 or type(delay) != int or not 1 <= delay <= 90:
            raise ValueError
    except (ValueError, KeyError, TypeError):
        return {"statusCode": 400, "body": "invalid task"}
    import boto3
    task = {"task_id": uuid.uuid4().hex, "n": n, "seconds": delay}
    queue = boto3.client("sqs", endpoint_url="https://message-queue.api.cloud.yandex.net")
    queue.send_message(QueueUrl=os.environ["QUEUE"], MessageBody=json.dumps(task))
    return {"statusCode": 202, "body": json.dumps(task),
            "headers": {"Content-Type": "application/json"}}
