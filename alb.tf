resource "yandex_compute_instance" "vm" {
  zone        = each.key == "jump" ? "ru-central1-a" : "ru-central1-d"
  for_each    = toset(["jump", "web1", "web2"])
  name        = "hw4-${each.key}"
  hostname    = "hw4-${each.key}"
  platform_id = "standard-v3"
  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }
  boot_disk {
    initialize_params {
      type     = each.key == "jump" ? "network-ssd" : "network-hdd"
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 10
    }
  }
  network_interface {
    subnet_id          = each.key == "jump" ? yandex_vpc_subnet.edge.id : yandex_vpc_subnet.web_d.id
    nat                = each.key == "jump"
    security_group_ids = [yandex_vpc_security_group.sg[each.key == "jump" ? "jump" : "web"].id]
  }
  service_account_id = each.key == "jump" ? null : yandex_iam_service_account.sa["web"].id
  metadata = {
    user-data = each.key == "jump" ? "#cloud-config\nssh_authorized_keys:\n  - ${local.key}\n" : local.web_init
  }
  depends_on = [yandex_vpc_security_group_rule.out]
}
resource "yandex_alb_target_group" "tg" {
  name = "hw4-targets"
  dynamic "target" {
    for_each = ["web1", "web2"]
    content {
      subnet_id  = yandex_vpc_subnet.web_d.id
      ip_address = yandex_compute_instance.vm[target.value].network_interface[0].ip_address
    }
  }
}
resource "yandex_alb_backend_group" "bg" {
  name = "hw4-backends"
  http_backend {
    name             = "web"
    port             = 8080
    weight           = 1
    target_group_ids = [yandex_alb_target_group.tg.id]
    load_balancing_config { panic_threshold = 0 }
    healthcheck {
      timeout             = "2s"
      interval            = "5s"
      healthy_threshold   = 2
      unhealthy_threshold = 2
      http_healthcheck { path = "/health" }
    }
  }
}
resource "yandex_alb_http_router" "router" { name = "hw4-router" }
resource "yandex_alb_virtual_host" "host" {
  name           = "hw4-host"
  http_router_id = yandex_alb_http_router.router.id
  authority      = ["*"]
  route {
    name = "all"
    http_route {
      http_route_action {
        backend_group_id = yandex_alb_backend_group.bg.id
        timeout          = "30s"
      }
    }
  }
}
resource "yandex_alb_load_balancer" "lb" {
  name               = "hw4-alb"
  network_id         = yandex_vpc_network.net.id
  security_group_ids = [yandex_vpc_security_group.sg["alb"].id]
  allocation_policy {
    location {
      zone_id   = var.zone
      subnet_id = yandex_vpc_subnet.edge.id
    }
  }
  listener {
    name = "http"
    endpoint {
      address {
        external_ipv4_address {}
      }
      ports = [80]
    }
    http {
      handler { http_router_id = yandex_alb_http_router.router.id }
    }
  }
  depends_on = [yandex_alb_virtual_host.host, yandex_vpc_security_group_rule.check, yandex_vpc_security_group_rule.out]
}
output "lb" { value = yandex_alb_load_balancer.lb.listener[0].endpoint[0].address[0].external_ipv4_address[0].address }
output "jump" { value = yandex_compute_instance.vm["jump"].network_interface[0].nat_ip_address }
output "web1" { value = yandex_compute_instance.vm["web1"].network_interface[0].ip_address }
output "web2" { value = yandex_compute_instance.vm["web2"].network_interface[0].ip_address }
