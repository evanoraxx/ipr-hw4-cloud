resource "yandex_vpc_network" "net" { name = "hw4" }
resource "yandex_vpc_gateway" "nat" {
  name = "hw4-nat"
  shared_egress_gateway {}
}
resource "yandex_vpc_route_table" "rt" {
  network_id = yandex_vpc_network.net.id
  static_route {
    destination_prefix = "0.0.0.0/0"
    gateway_id         = yandex_vpc_gateway.nat.id
  }
}
resource "yandex_vpc_subnet" "private" {
  name           = "hw4-private"
  network_id     = yandex_vpc_network.net.id
  zone           = var.zone
  v4_cidr_blocks = ["10.44.0.0/24"]
  route_table_id = yandex_vpc_route_table.rt.id
}
resource "yandex_vpc_subnet" "edge" {
  name           = "hw4-edge"
  network_id     = yandex_vpc_network.net.id
  zone           = var.zone
  v4_cidr_blocks = ["10.44.1.0/24"]
}
resource "yandex_vpc_security_group" "sg" {
  for_each   = toset(["jump", "web", "alb", "worker"])
  name       = "hw4-${each.key}"
  network_id = yandex_vpc_network.net.id
}
resource "yandex_vpc_security_group_rule" "out" {
  for_each               = yandex_vpc_security_group.sg
  security_group_binding = each.value.id
  direction              = "egress"
  protocol               = "ANY"
  v4_cidr_blocks         = ["0.0.0.0/0"]
}
resource "yandex_vpc_security_group_rule" "admin" {
  for_each               = { jump = 22, alb = 80 }
  security_group_binding = yandex_vpc_security_group.sg[each.key].id
  direction              = "ingress"
  protocol               = "TCP"
  port                   = each.value
  v4_cidr_blocks         = [var.admin_cidr]
}
resource "yandex_vpc_security_group_rule" "check" {
  security_group_binding = yandex_vpc_security_group.sg["alb"].id
  direction              = "ingress"
  protocol               = "TCP"
  port                   = 30080
  predefined_target      = "loadbalancer_healthchecks"
}
resource "yandex_vpc_security_group_rule" "private" {
  for_each               = { web = ["jump", 22], worker = ["jump", 22], app = ["alb", 8080] }
  security_group_binding = yandex_vpc_security_group.sg[each.key == "app" ? "web" : each.key].id
  direction              = "ingress"
  protocol               = "TCP"
  port                   = tonumber(each.value[1])
  security_group_id      = yandex_vpc_security_group.sg[each.value[0]].id
}
