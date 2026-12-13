locals {
  web_init = "#cloud-config\n${yamlencode({
    ssh_authorized_keys = [local.key]
    write_files = [
      { path = "/opt/web.py", content = file("web.py") },
      { path = "/etc/systemd/system/web.service", content = templatefile("unit.tpl", { app = "web", env = "FUNCTION_ID=${yandex_function.api.id}" }) }
    ]
    runcmd = ["systemctl daemon-reload", "systemctl enable --now web"]
  })}"
  worker_init = "#cloud-config\n${yamlencode({
    ssh_authorized_keys = [local.key]
    write_files = [
      { path = "/opt/worker.py", content = file("worker.py") },
      { path = "/etc/hw4.env", permissions = "0600", content = join("\n", [for k, v in merge(local.env["worker"], { BUCKET = yandex_storage_bucket.results.bucket }) : "${k}=${v}"]) },
      { path = "/etc/systemd/system/worker.service", content = templatefile("unit.tpl", { app = "worker", env = "APP=worker" }) }
    ]
    runcmd = ["systemctl daemon-reload", "systemctl enable --now worker", "for i in 1 2 3 4 5; do apt-get update && apt-get install -y python3-boto3 && break; sleep 10; done"]
  })}"
}
