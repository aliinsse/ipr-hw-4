terraform {
  required_providers {
    yandex = {
      source = "yandex-cloud/yandex"
    }
  }
  required_version = ">= 0.13"
}

provider "yandex" {
  zone = "ru-central1-a"
}

data "yandex_compute_image" "ubuntu" {
  family = "ubuntu-24-04-lts"
}

# 1. Собственная сеть и подсеть
resource "yandex_vpc_network" "main" {
  name = "hw4-level6-net"
}

resource "yandex_vpc_subnet" "main" {
  name           = "hw4-level6-subnet"
  zone           = "ru-central1-a"
  network_id     = yandex_vpc_network.main.id
  v4_cidr_blocks = ["10.10.0.0/24"]
}

# 2. Группа безопасности (SSH для подключения)
resource "yandex_vpc_security_group" "vm" {
  name       = "hw4-level6-sg"
  network_id = yandex_vpc_network.main.id

  ingress {
    protocol       = "TCP"
    description    = "Allow SSH"
    port           = 22
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    protocol       = "ANY"
    from_port      = 0
    to_port        = 65535
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

# 3. Linux-ВМ небольшой конфигурации
resource "yandex_compute_instance" "vm" {
  name        = "hw4-level6-vm"
  hostname    = "hw4-level6-vm"
  platform_id = "standard-v3"
  zone        = "ru-central1-a"

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 10
      type     = "network-hdd"
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.main.id
    nat                = true
    security_group_ids = [yandex_vpc_security_group.vm.id]
  }

  metadata = {
    ssh-keys = "ubuntu:${trimspace(file("~/.ssh/cloud_hw4.pub"))}"
  }
}

output "subnet_cidr" {
  value = yandex_vpc_subnet.main.v4_cidr_blocks[0]
}

output "vm_internal_ip" {
  value = yandex_compute_instance.vm.network_interface[0].ip_address
}

output "vm_external_ip" {
  value = yandex_compute_instance.vm.network_interface[0].nat_ip_address
}
