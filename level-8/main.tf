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

# 1. Сеть, NAT-шлюз (только для исходящего трафика) и подсеть
resource "yandex_vpc_network" "main" {
  name = "hw4-level8-net"
}

resource "yandex_vpc_gateway" "nat" {
  name = "hw4-level8-nat-gw"
  shared_egress_gateway {}
}

resource "yandex_vpc_route_table" "nat" {
  name       = "hw4-level8-rt"
  network_id = yandex_vpc_network.main.id

  static_route {
    destination_prefix = "0.0.0.0/0"
    gateway_id         = yandex_vpc_gateway.nat.id
  }
}

resource "yandex_vpc_subnet" "private" {
  name           = "hw4-level8-subnet"
  zone           = "ru-central1-a"
  network_id     = yandex_vpc_network.main.id
  v4_cidr_blocks = ["10.20.0.0/24"]
  route_table_id = yandex_vpc_route_table.nat.id
}

# 2. Группы безопасности
resource "yandex_vpc_security_group" "alb" {
  name       = "hw4-level8-alb-sg"
  network_id = yandex_vpc_network.main.id

  ingress {
    protocol       = "TCP"
    description    = "HTTP from Internet"
    port           = 80
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    protocol          = "TCP"
    description       = "ALB healthchecks"
    port              = 30080
    predefined_target = "loadbalancer_healthchecks"
  }

  egress {
    protocol       = "ANY"
    from_port      = 0
    to_port        = 65535
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "yandex_vpc_security_group" "test" {
  name       = "hw4-level8-test-sg"
  network_id = yandex_vpc_network.main.id

  ingress {
    protocol       = "TCP"
    description    = "SSH from Internet"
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

resource "yandex_vpc_security_group" "backend" {
  name       = "hw4-level8-vm-sg"
  network_id = yandex_vpc_network.main.id

  ingress {
    protocol          = "TCP"
    description       = "Allow HTTP 80 ONLY from ALB"
    port              = 80
    security_group_id = yandex_vpc_security_group.alb.id
  }

  ingress {
    protocol          = "TCP"
    description       = "Allow SSH ONLY from test-vm"
    port              = 22
    security_group_id = yandex_vpc_security_group.test.id
  }

  egress {
    protocol       = "ANY"
    from_port      = 0
    to_port        = 65535
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

# 3. Две backend-ВМ с Nginx и БЕЗ публичных IP (2 x 10 ГБ HDD)
resource "yandex_compute_instance" "vm" {
  count       = 2
  name        = "hw4-level8-vm-${count.index + 1}"
  hostname    = "hw4-level8-vm-${count.index + 1}"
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
    subnet_id          = yandex_vpc_subnet.private.id
    nat                = false
    security_group_ids = [yandex_vpc_security_group.backend.id]
  }

  metadata = {
    ssh-keys  = "ubuntu:${trimspace(file("~/.ssh/cloud_hw4.pub"))}"
    user-data = <<-CLOUDINIT
      #cloud-config
      package_update: true
      packages:
        - nginx
      runcmd:
        - rm -f /var/www/html/*
        - echo "Hello from hw4-level8-vm-${count.index + 1}" > /var/www/html/index.html
        - systemctl enable --now nginx
    CLOUDINIT
  }
}

# 4. Тестовая ВМ в той же подсети (network-ssd, чтобы не упереться в квоту HDD)
resource "yandex_compute_instance" "test" {
  name        = "hw4-level8-test-vm"
  hostname    = "hw4-level8-test-vm"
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
      type     = "network-ssd"
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.private.id
    nat                = true
    security_group_ids = [yandex_vpc_security_group.test.id]
  }

  metadata = {
    ssh-keys = "ubuntu:${trimspace(file("~/.ssh/cloud_hw4.pub"))}"
  }
}

# 5. Application Load Balancer (ALB) + Health Check
resource "yandex_alb_target_group" "web" {
  name = "hw4-level8-tg"

  dynamic "target" {
    for_each = yandex_compute_instance.vm
    content {
      subnet_id  = target.value.network_interface[0].subnet_id
      ip_address = target.value.network_interface[0].ip_address
    }
  }
}

resource "yandex_alb_backend_group" "web" {
  name = "hw4-level8-bg"

  http_backend {
    name             = "hw4-level8-backend"
    port             = 80
    target_group_ids = [yandex_alb_target_group.web.id]

    healthcheck {
      timeout             = "1s"
      interval            = "2s"
      healthy_threshold   = 2
      unhealthy_threshold = 2
      http_healthcheck {
        path = "/"
      }
    }
  }
}

resource "yandex_alb_http_router" "web" {
  name = "hw4-level8-router"
}

resource "yandex_alb_virtual_host" "web" {
  name           = "hw4-level8-vhost"
  http_router_id = yandex_alb_http_router.web.id
  authority      = ["*"]

  route {
    name = "root"
    http_route {
      http_route_action {
        backend_group_id = yandex_alb_backend_group.web.id
      }
    }
  }
}

resource "yandex_alb_load_balancer" "web" {
  name               = "hw4-level8-alb"
  network_id         = yandex_vpc_network.main.id
  security_group_ids = [yandex_vpc_security_group.alb.id]

  allocation_policy {
    location {
      zone_id   = "ru-central1-a"
      subnet_id = yandex_vpc_subnet.private.id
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
      handler {
        http_router_id = yandex_alb_http_router.web.id
      }
    }
  }
}

output "alb_public_ip" {
  value = yandex_alb_load_balancer.web.listener[0].endpoint[0].address[0].external_ipv4_address[0].address
}

output "vm_private_ips" {
  value = { for vm in yandex_compute_instance.vm : vm.name => vm.network_interface[0].ip_address }
}

output "test_vm_public_ip" {
  value = yandex_compute_instance.test.network_interface[0].nat_ip_address
}
