terraform {
  required_version = ">= 1.6"
  required_providers {
    yandex = { source = "yandex-cloud/yandex", version = "~> 0.175.0" }
  }
}
variable "folder_id" { type = string }
variable "admin_cidr" {
  type = string
  validation {
    condition     = can(cidrnetmask(var.admin_cidr)) && endswith(var.admin_cidr, "/32")
    error_message = "Укажи свой внешний IPv4 с /32."
  }
}
variable "zone" { default = "ru-central1-a" }
provider "yandex" {
  folder_id = var.folder_id
  zone      = var.zone
}
data "yandex_compute_image" "ubuntu" {
  family = "ubuntu-2404-lts"
}
locals {
  key = trimspace(file(pathexpand("~/.ssh/hw4.pub")))
}
