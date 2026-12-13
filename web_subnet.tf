resource "yandex_vpc_subnet" "web_d" {
  name           = "hw4-web-d"
  network_id     = yandex_vpc_network.net.id
  zone           = "ru-central1-d"
  v4_cidr_blocks = ["10.44.2.0/24"]
  route_table_id = yandex_vpc_route_table.rt.id
}
