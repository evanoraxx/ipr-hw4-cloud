import json
import os
import socket
import time
from datetime import datetime, timezone


def now():
    return datetime.now(timezone.utc).isoformat()


def process(msg, queue, storage):
    job = json.loads(msg["Body"])
    tid = job["task_id"]
    bucket = os.environ["BUCKET"]
    key = f"results/{tid}.json"
    record = dict(job, worker=socket.gethostname(), started=now(),
                  attempt=int(msg["Attributes"]["ApproximateReceiveCount"]),
                  message_id=msg["MessageId"])

    def save(path):
        storage.put_object(Bucket=bucket, Key=path, Body=json.dumps(record).encode(),
                           ContentType="application/json")

    print("START", record)
    save(f"attempts/{tid}/{record['attempt']}-{record['worker']}.json")
    if not storage.list_objects_v2(Bucket=bucket, Prefix=key).get("Contents"):
        time.sleep(job["seconds"])
        record.update(result=job["n"] ** 2, finished=now())
        save(key)
    queue.delete_message(QueueUrl=os.environ["QUEUE"], ReceiptHandle=msg["ReceiptHandle"])
    print("ACK", tid, now())


def main():
    import boto3
    queue = boto3.client("sqs", endpoint_url="https://message-queue.api.cloud.yandex.net")
    storage = boto3.client("s3", endpoint_url="https://storage.yandexcloud.net")
    while True:
        response = queue.receive_message(QueueUrl=os.environ["QUEUE"], WaitTimeSeconds=10,
                                         MaxNumberOfMessages=1, AttributeNames=["ApproximateReceiveCount"])
        for msg in response.get("Messages", []):
            process(msg, queue, storage)


if __name__ == "__main__":
    main()
