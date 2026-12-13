import json
import os
import unittest
from unittest.mock import Mock, patch
from api import handler
from worker import process


@patch.dict(os.environ, QUEUE="url", BUCKET="bucket")
@patch("worker.time.sleep")
class Pipeline(unittest.TestCase):
    def setUp(self):
        self.q, self.s = Mock(), Mock()
        self.s.list_objects_v2.return_value = {}
        self.msg = dict(Body=json.dumps(dict(task_id="id", n=7, seconds=15)),
                        MessageId="mid", ReceiptHandle="r", Attributes={"ApproximateReceiveCount": "1"})

    def test_submit(self, sleep):
        sdk = Mock()
        with patch.dict("sys.modules", boto3=sdk):
            result = handler({"body": '{"n":7}'}, None)
        self.assertEqual(result["statusCode"], 202)
        sdk.client.return_value.send_message.assert_called_once_with(QueueUrl="url", MessageBody=result["body"])
        self.assertEqual(handler({"body": '{"n":false}'}, None)["statusCode"], 400)

    def test_failure_then_retry(self, sleep):
        self.s.put_object.side_effect = [None, OSError(), None, None]
        with self.assertRaises(OSError):
            process(self.msg, self.q, self.s)
        self.q.delete_message.assert_not_called()
        self.msg["Attributes"]["ApproximateReceiveCount"] = "2"
        process(self.msg, self.q, self.s)
        last = self.s.put_object.call_args.kwargs
        self.assertEqual(last["Key"], "results/id.json")
        self.assertEqual(json.loads(last["Body"])["result"], 49)
        self.q.delete_message.assert_called_once()

    def test_duplicate(self, sleep):
        self.s.list_objects_v2.return_value = {"Contents": [{"Key": "results/id.json"}]}
        process(self.msg, self.q, self.s)
        sleep.assert_not_called()
        self.assertEqual(self.s.put_object.call_count, 1)
        self.q.delete_message.assert_called_once()


if __name__ == "__main__":
    unittest.main()
