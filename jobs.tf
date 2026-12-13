locals {
  roles = {
    setup   = ["ymq.admin", "storage.admin"]
    web     = ["functions.functionInvoker"]
    api     = ["ymq.writer"]
    worker  = ["ymq.reader", "storage.editor"]
    manager = ["compute.editor", "vpc.user", "monitoring.viewer", "iam.serviceAccounts.user"]
  }
  grants = merge([for sa, roles in local.roles : { for r in roles : "${sa}-${r}" => { sa = sa, role = r } }]...)
}
resource "yandex_iam_service_account" "sa" {
  for_each = local.roles
  name     = "hw4-${each.key}"
}
resource "yandex_resourcemanager_folder_iam_member" "access" {
  for_each  = local.grants
  folder_id = var.folder_id
  role      = each.value.role
  member    = "serviceAccount:${yandex_iam_service_account.sa[each.value.sa].id}"
}
resource "yandex_iam_service_account_static_access_key" "key" {
  for_each           = toset(["setup", "api", "worker"])
  service_account_id = yandex_iam_service_account.sa[each.key].id
  depends_on         = [yandex_resourcemanager_folder_iam_member.access]
}
resource "yandex_message_queue" "jobs" {
  name                       = "hw4-jobs"
  access_key                 = yandex_iam_service_account_static_access_key.key["setup"].access_key
  secret_key                 = yandex_iam_service_account_static_access_key.key["setup"].secret_key
  visibility_timeout_seconds = 150
  receive_wait_time_seconds  = 10
}
resource "yandex_storage_bucket" "results" {
  bucket        = "hw4-${var.folder_id}-results"
  access_key    = yandex_iam_service_account_static_access_key.key["setup"].access_key
  secret_key    = yandex_iam_service_account_static_access_key.key["setup"].secret_key
  force_destroy = true
}
locals {
  env = { for name in ["worker", "api"] : name => {
    AWS_ACCESS_KEY_ID     = yandex_iam_service_account_static_access_key.key[name].access_key
    AWS_SECRET_ACCESS_KEY = yandex_iam_service_account_static_access_key.key[name].secret_key
    AWS_DEFAULT_REGION    = "ru-central1"
    QUEUE                 = yandex_message_queue.jobs.id
  } }
}
resource "yandex_function" "api" {
  name               = "hw4-submit"
  runtime            = "python312"
  entrypoint         = "api.handler"
  memory             = 256
  execution_timeout  = 20
  service_account_id = yandex_iam_service_account.sa["api"].id
  environment        = local.env["api"]
  user_hash          = filesha256("api.zip")
  content { zip_filename = "api.zip" }
}
resource "yandex_compute_instance_group" "workers" {
  name                = "hw4-workers"
  folder_id           = var.folder_id
  service_account_id  = yandex_iam_service_account.sa["manager"].id
  deletion_protection = false
  instance_template {
    platform_id = "standard-v3"
    resources {
      cores         = 2
      memory        = 2
      core_fraction = 20
    }
    scheduling_policy { preemptible = true }
    boot_disk {
      initialize_params {
        image_id = data.yandex_compute_image.ubuntu.id
        size     = 15
      }
    }
    network_interface {
      network_id         = yandex_vpc_network.net.id
      subnet_ids         = [yandex_vpc_subnet.private.id]
      security_group_ids = [yandex_vpc_security_group.sg["worker"].id]
      nat                = false
    }
    metadata = { user-data = local.worker_init }
  }
  allocation_policy { zones = [var.zone] }
  deploy_policy {
    max_unavailable = 1
    max_expansion   = 1
    max_creating    = 3
    max_deleting    = 2
  }
  scale_policy {
    auto_scale {
      auto_scale_type        = "REGIONAL"
      initial_size           = 1
      min_zone_size          = 1
      max_size               = 3
      measurement_duration   = 60
      warmup_duration        = 60
      stabilization_duration = 180
      custom_rule {
        service     = "message-queue"
        metric_name = "queue.messages.stored_count"
        labels      = { queue = yandex_message_queue.jobs.name }
        metric_type = "GAUGE"
        rule_type   = "WORKLOAD"
        target      = 5
      }
    }
  }
  depends_on = [yandex_vpc_security_group_rule.out, yandex_resourcemanager_folder_iam_member.access]
}
output "bucket" { value = yandex_storage_bucket.results.bucket }
