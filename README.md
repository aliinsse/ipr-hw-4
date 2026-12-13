# Домашнее задание 4

Рожкова Алина Сергеевна

**Ожидаемый балл:** 9 баллов (8 + 1 за Terraform)

## 4 балла - Аккаунт облачного провайдера и вход в консоль

Активный аккаунт Yandex Cloud
![Активный аккаунт Yandex Cloud](image-30.png)

## 6 баллов - Сеть, подсеть, ВМ и её группы безопасности

- **Диапазон подсети (`subnet_cidr`):** `10.10.0.0/24`
- **Внутренний IP ВМ (`vm_internal_ip`):** `10.10.0.12`
- **Внешний IP ВМ (`vm_external_ip`):** `89.169.146.47`

Сеть `hw4-level6-net` со статусом Active
![Сеть hw4-level6-net со статусом Active](image-15.png)

Подсеть `hw4-level6-subnet`, диапазон `10.10.0.0/24`, зона `ru-central1-a`:
![Подсеть hw4-level6-subnet](image-16.png)

Виртуальная машина `hw4-level6-vm`
![Виртуальная машина hw4-level6-vm](image-17.png)

Сетевые параметры `hw4-level6-vm`
![Сетевые параметры hw4-level6-vm](image-18.png)

Проверка подключения к `hw4-level6-vm` по SSH, имени хоста и сетевого интерфейса `eth0` (`10.10.0.12/24`)
![Проверка подключения к hw4-level6-vm по SSH](image-19.png)

## 8 баллов - Балансировщик со связанными ресурсами, backend-ВМ и правила доступа

Параметры Application Load Balancer (`hw4-level8-alb`) и настройки активного health check (интервал 2 с, таймаут 1 с, путь `/`)
![Параметры ALB и настройки health check](image-20.png)

Балансировка трафика в штатном режиме: обе backend-ВМ в статусе `HEALTHY`, запросы распределяются между `hw4-level8-vm-1` и `hw4-level8-vm-2`
![Балансировка трафика в штатном режиме](image-21.png)

Проверка отказоустойчивости: после остановки Nginx на `hw4-level8-vm-1` health check переводит её в статус `UNHEALTHY`, весь трафик направляется на `hw4-level8-vm-2`
![Проверка отказоустойчивости](image-26.png)

Список виртуальных машин: у backend-серверов `hw4-level8-vm-1` и `hw4-level8-vm-2` отсутствуют публичные IP-адреса
![Список виртуальных машин без публичных IP](image-27.png)

Правила группы безопасности `hw4-level8-vm-sg`: входящий трафик по порту 80 разрешён только от группы безопасности балансировщика
![Правила группы безопасности hw4-level8-vm-sg](image-28.png)

Проверка изоляции: прямое обращение по порту 80 к backend-ВМ с соседней машины в той же подсети блокируется по таймауту
![Проверка изоляции](image-29.png)

## Бонус: конфигурации Terraform

- [`level-6/main.tf`](level-6/main.tf) — сеть, подсеть, группа безопасности и ВМ уровня 6.
- [`level-8/main.tf`](level-8/main.tf) — Application Load Balancer, две backend-ВМ с Nginx, NAT-шлюз, группы безопасности и тестовая ВМ уровня 8.

    export YC_TOKEN=$(yc iam create-token)
    export YC_CLOUD_ID=$(yc config get cloud-id)
    export YC_FOLDER_ID=$(yc config get folder-id)

    cd level-6 # или level-8
    terraform init
    terraform plan
    terraform apply
    terraform destroy
