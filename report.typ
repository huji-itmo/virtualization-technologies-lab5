#import "report-style.typ": report
#import "title-page-template.typ": title-page

#show: report
#show raw.where(block: true): it => block(breakable: false, it)

#title-page(
  subject: "Теория виртуализации",
  work-type: "Лабораторная работа",
  work-number: "5",
  student-name: "Григорьев Давид Владимирович",
  student-group: "Р3415",
  reviewer-name: "к.т.н.,\nдоцент\nБелозубов Александр Владимирович",
  city: "Санкт-Петербург",
  year: "2026",
)

#pagebreak()
#outline(title: [Содержание])
#pagebreak()

= Цель работы

Освоить базовую установку и настройку Proxmox VE, создать виртуальную машину Debian и системный LXC-контейнер Alpine Linux, настроить сетевое взаимодействие между ними и проверить доступ к внешней сети и подключение по SSH.



= Используемая среда

Стенд развёрнут на компьютере под управлением CachyOS Linux (AMD Ryzen 5 5600H) с использованием QEMU/KVM 11.1.4 и libvirt 12.10.0 (системное подключение `qemu:///system`). Виртуальной машине Proxmox VE выделены 4 виртуальных ядра, 5120 MiB оперативной памяти и виртуальный диск qcow2 ёмкостью 64 GiB. Режим процессора host-passthrough предоставляет вложенной системе аппаратные расширения AMD-V.

Установлен Proxmox VE 9.1.1 с ядром 6.17.2-1-pve. В качестве гостевых систем выбраны Debian 13.8 и Alpine Linux 3.24.4. Для Debian выделены 2048 MiB RAM и диск 32 GiB, для Alpine — 256 MiB RAM и диск 2 GiB.

#table(
 columns: (1fr, 1fr, 1.2fr),
 table.header([Узел], [IPv4 / префикс], [Шлюз]),
 [Хост, virbr-lab5], [10.10.10.254/24], [—],
 [Proxmox, vmbr0], [192.168.122.242/24], [192.168.122.1],
 [Proxmox, vmbr1], [10.10.10.1/24], [—],
 [Debian], [10.10.10.10/24], [10.10.10.1],
 [Alpine], [10.10.10.20/24], [10.10.10.1],
)

= Ход работы

== Установка Proxmox VE и настройка сети

=== Подготовка и установка

С помощью virsh создана изолированная сеть lab5-hostonly на мосту virbr-lab5 без внешнего перенаправления. Основному компьютеру назначен адрес 10.10.10.254/24. Виртуальная машина lab5-proxmox создана через virt-install с двумя адаптерами VirtIO. Первый подключён к сети default (NAT), второй — к lab5-hostonly (Host-only). Параметр nested модуля kvm_amd имеет значение 1. Использовались следующие команды (сетевое определение содержит адрес 10.10.10.254/24).

```bash
virsh -c qemu:///system net-define network.xml
virsh -c qemu:///system net-start lab5-hostonly
virsh -c qemu:///system vol-create-as default \
  lab5-proxmox.qcow2 64G --format qcow2
virt-install --connect qemu:///system --name lab5-proxmox \
  --memory 5120 --vcpus 4 --cpu host-passthrough \
  --os-variant debian13 \
  --disk vol=default/lab5-proxmox.qcow2,bus=virtio \
  --network network=default,model=virtio,mac=52:54:00:05:00:01 \
  --network network=lab5-hostonly,model=virtio,mac=52:54:00:05:00:02 \
  --graphics vnc,listen=127.0.0.1 \
  --cdrom /var/tmp/lab5/proxmox-auto.iso --noautoconsole --wait 0
```

Установка Proxmox VE выполнена с официального ISO 9.1-1 с помощью автоматического установщика. В качестве системного диска выбран /dev/vda, файловая система ext4, сетевые параметры получены посредством DHCP через первый адаптер. Установщик завершился успешно. После отсоединения ISO и запуска виртуального диска доступен узел pve.

#figure(image("screenshots/01-03-host-network.png", width: 100%), caption: [Ресурсы Proxmox VE, два сетевых адаптера и интерфейс основной системы])

#figure(image("screenshots/01-04-installed.png", width: 100%), caption: [Успешное завершение автоматической установки Proxmox VE])

После входа в систему определены имена сетевых интерфейсов.

```bash
ip -br link
ip route get 77.88.8.8
```

Первый интерфейс enp1s0 включён в мост vmbr0 с адресом 192.168.122.242/24, шлюзом 192.168.122.1 и DNS 192.168.122.1. Второй интерфейс имеет имя enp2s0. Маршрут к 77.88.8.8 проходит через vmbr0.

=== Создание моста vmbr1

Перед изменением сохранена резервная копия сетевой конфигурации.

```bash
cp /etc/network/interfaces /etc/network/interfaces.bak
cat /etc/network/interfaces
```

В файл добавлена конфигурация моста vmbr1 с фактическим именем второго адаптера enp2s0. Запись iface enp2s0 inet manual уже существовала.

```
iface enp2s0 inet manual

auto vmbr1
iface vmbr1 inet static
    address 10.10.10.1/24
    bridge-ports enp2s0
    bridge-stp off
    bridge-fd 0
    post-up iptables -t nat -A POSTROUTING -s 10.10.10.0/24 -o vmbr0 -j MASQUERADE
    post-down iptables -t nat -D POSTROUTING -s 10.10.10.0/24 -o vmbr0 -j MASQUERADE
```

#figure(image("screenshots/01-08-bridge-config.png", width: 100%), caption: [Фактическая конфигурация vmbr0, vmbr1 и правил MASQUERADE])

=== Маршрутизация и веб-интерфейс

```bash
printf 'net.ipv4.ip_forward=1\n' > /etc/sysctl.d/99-pve-lab.conf
sysctl --system
ifreload -a
ip -br address
ip route
sysctl net.ipv4.ip_forward
iptables -t nat -S POSTROUTING
```

После применения настроек интерфейс vmbr1 получил адрес 10.10.10.1/24, значение net.ipv4.ip_forward равно 1, в цепочке POSTROUTING присутствует правило MASQUERADE для подсети 10.10.10.0/24 через vmbr0. Устройство /dev/kvm доступно внутри Proxmox VE.

#figure(image("screenshots/01-07-pve-network.png", width: 100%), caption: [Адреса и маршруты узла, IPv4-пересылка, NAT и наличие KVM])

С основного компьютера выполнен вход в веб-интерфейс по адресу #link("https://10.10.10.1:8006") под учётной записью `root@pam`.

#figure(image("screenshots/01-06-web-ui.png", width: 100%), caption: [Веб-интерфейс Proxmox VE 9.1.1 с виртуальной машиной и контейнером])

== Создание виртуальной машины Debian

=== Загрузка ISO и параметры VM

ISO-образ Debian 13.8.0 amd64 netinst загружен в хранилище local посредством SCP. Виртуальная машина с VM ID 100 создана командой qm create на узле Proxmox VE. Заданы параметры согласно таблице.

#table(
 columns: (1fr, 1fr),
 [Имя], [GrigorevDavid],
 [Диск], [32 GiB],
 [Сокеты / ядра], [1 / 1],
 [RAM], [2048 MiB],
 [Мост], [vmbr1],
 [Сетевой адаптер], [VirtIO],
)

```bash
qm create 100 --name GrigorevDavid --memory 2048 \
  --sockets 1 --cores 1 --cpu host --scsihw virtio-scsi-pci \
  --scsi0 local-lvm:32 --net0 virtio,bridge=vmbr1 \
  --ide2 local:iso/debian-13.8.0-amd64-netinst.iso,media=cdrom \
  --ostype l26 --boot order=scsi0 --serial0 socket
qm start 100
```

#figure(image("screenshots/02-02-debian-iso.png", width: 100%), caption: [Установочный ISO Debian 13.8.0 в хранилище local])

#figure(image("screenshots/02-01-vm-hardware.png", width: 100%), caption: [Конфигурация виртуальной машины 100 GrigorevDavid])

=== Установка и проверка сети Debian

Установка выполнена с помощью автоматической настройки Debian Installer (preseed), в которую включены параметры диска, учётной записи и сети. Установочные ядро и initrd получены из ISO. Файл preseed добавлен в initrd для автоматического ввода параметров. Задан статический адрес 10.10.10.10/24, шлюз 10.10.10.1 и DNS 1.1.1.1. После первой попытки, остановившейся на этапе установки базовой системы в последовательной консоли, установщик был перезапущен с выводом в видеоконсоль.

```bash
ip -br address
ip route
ping -c 4 10.10.10.1
ping -c 4 77.88.8.8
ping -c 4 ya.ru
apt install -y openssh-server traceroute
traceroute -w 1 -m 15 77.88.8.8
traceroute -I -w 1 -m 20 77.88.8.8
```

Установка завершилась штатным выключением гостевой системы. Временные параметры прямой загрузки ядра удалены, ISO отсоединён, а виртуальная машина запущена с диска scsi0.

```bash
qm set 100 --delete args
qm set 100 --ide2 none,media=cdrom
qm set 100 --boot order=scsi0
qm start 100
```

#figure(image("screenshots/02-04-debian-login.png", width: 100%), caption: [Консоль установленной Debian после загрузки с виртуального диска])

В Debian 13.8 интерфейс ens18 получил адрес 10.10.10.10/24. Маршрут по умолчанию проходит через vmbr1 узла Proxmox (10.10.10.1), DNS — 1.1.1.1.

#figure(image("screenshots/02-05-debian-address.png", width: 100%), caption: [Версия Debian, статический IPv4-адрес, маршруты и DNS])

Во всех трёх проверках получено по четыре ICMP-ответа без потерь. Домен ya.ru разрешился в 5.255.255.242, при повторной проверке — в 77.88.55.242. Трассировка ICMP-пробами дошла до dns.yandex.ru (77.88.8.8) за 12 переходов. Первые два узла — 10.10.10.1 и 192.168.122.1, что согласуется со схемой NAT Proxmox и внешнего гипервизора.

#figure(image("screenshots/02-06-debian-ping.png", width: 100%), caption: [Успешные проверки шлюза, внешнего IP-адреса и разрешения DNS из Debian])

#figure(image("screenshots/02-07-debian-traceroute.png", width: 100%), caption: [Трассировка из Debian до dns.yandex.ru])

== Создание LXC-контейнера Alpine Linux

=== Загрузка шаблона и создание CT

Шаблон alpine-3.24-default_20261105_amd64.tar.xz загружен в local с помощью pveam. Контейнер создан через pct create со следующими параметрами.

#table(
 columns: (1fr, 1fr),
 [CT ID], [200],
 [Hostname], [ct-test],
 [Диск], [2 GiB],
 [Ядра], [1],
 [RAM], [256 MiB],
 [Unprivileged container], [Включён],
 [Мост], [vmbr1],
 [IPv4], [10.10.10.20/24],
 [Шлюз], [10.10.10.1],
 [DNS], [1.1.1.1],
)

```bash
pveam update
pveam download local alpine-3.24-default_20261105_amd64.tar.xz
pct create 200 local:vztmpl/alpine-3.24-default_20261105_amd64.tar.xz \
  --hostname ct-test --rootfs local-lvm:2 --cores 1 \
  --memory 256 --swap 0 --unprivileged 1 \
  --net0 name=eth0,bridge=vmbr1,ip=10.10.10.20/24,gw=10.10.10.1 \
  --nameserver 1.1.1.1
pct config 200
```

Пароль root контейнера задан с помощью chpasswd. Значение хранится вне отчёта.

#figure(image("screenshots/03-03-alpine-template.png", width: 100%), caption: [Загруженный шаблон Alpine Linux])

#figure(image("screenshots/03-01-ct-resources.png", width: 100%), caption: [Параметры ресурсов контейнера 200])

#figure(image("screenshots/03-02-ct-network.png", width: 100%), caption: [Подключение контейнера к vmbr1, статический адрес и шлюз])

=== Запуск и проверка сети

На узле Proxmox VE контейнер запущен командой pct start. Для выполнения команд внутри работающего контейнера использован pct exec.

```bash
pct start 200
pct exec 200 -- ip a
```

Внутри контейнера проверены адрес, маршрут и доступность внешней сети. Версия ОС — Alpine Linux 3.24.4.

```bash
ip a
ip route
ping -c 4 10.10.10.1
ping -c 4 77.88.8.8
ping -c 4 ya.ru
apk add --no-cache traceroute
traceroute -w 1 -m 15 77.88.8.8
traceroute -I -w 1 -m 20 77.88.8.8
```

Адрес eth0 — 10.10.10.20/24, маршрут по умолчанию — через 10.10.10.1. Все три проверки ping завершились с четырьмя полученными ответами из четырёх, потери 0 %. Домен ya.ru разрешён в 5.255.255.242.

#figure(image("screenshots/03-04-alpine-address.png", width: 100%), caption: [Версия Alpine Linux, IP-адрес и таблица маршрутизации])

#figure(image("screenshots/03-05-alpine-ping.png", width: 100%), caption: [Проверка шлюза, внешнего IP и DNS из контейнера])

При трассировке UDP-пробами с ограничением времени ожидания некоторые узлы не ответили. Повторная трассировка ICMP-пробами (`traceroute -I -w 1 -m 20 77.88.8.8`) дошла до конечного адреса за 12 переходов. Первый переход — 10.10.10.1, второй — 192.168.122.1.

#figure(image("screenshots/03-06-alpine-traceroute.png", width: 100%), caption: [Трассировка ICMP-пробами из Alpine до внешнего адреса])

== Проверка связи между контейнером и виртуальной машиной

Оба экземпляра запущены и подключены к мосту vmbr1. На узле Proxmox VE выполнен вход в Alpine командой `pct enter 200`. Из контейнера отправлены четыре ICMP-запроса виртуальной машине Debian.

```bash
pct enter 200
ping -c 4 10.10.10.10
```

#figure(image("screenshots/04-01-alpine-to-debian.png", width: 100%), caption: [Проверка связи с Debian из контейнера Alpine])

В Debian выполнена обратная проверка.

```bash
ping -c 4 10.10.10.20
```

#figure(image("screenshots/04-02-debian-to-alpine.png", width: 100%), caption: [Проверка связи с Alpine из виртуальной машины Debian])

#table(
 columns: (1.3fr, 1fr, 1fr, 1fr, 1.2fr),
 table.header([Направление], [Отправлено], [Получено], [Потери], [Среднее время, мс]),
 [Alpine → Debian], [4], [4], [0 %], [0,383],
 [Debian → Alpine], [4], [4], [0 %], [0,422],
)

Обе проверки успешны. Узлы обмениваются пакетами напрямую через мост vmbr1 в одной подсети 10.10.10.0/24.

== Подключение к виртуальной машине по SSH

OpenSSH Server установлен в Debian на этапе автоматической установки. После загрузки с диска от имени root обновлён индекс пакетов, проверено наличие openssh-server и включён автоматический запуск службы ssh. Команда apt install подтвердила, что пакет openssh-server уже установлен (версия 1:10.0p1-7+deb13u4).

```bash
apt update
apt install -y openssh-server traceroute
systemctl enable --now ssh
systemctl status ssh --no-pager
ss -tlnp | grep ':22'
```

Состояние службы ssh — active (running), автозапуск включён. Процесс sshd прослушивает TCP-порт 22 на IPv4 и IPv6.

#figure(image("screenshots/05-01-ssh-service.png", width: 100%), caption: [Состояние службы SSH и открытый TCP-порт 22])

С основного компьютера успешно выполнено подключение под обычным пользователем david с использованием SSH-ключа, добавленного при установке.

```bash
ssh -i /var/tmp/lab5/id_ed25519 david@10.10.10.10
whoami
hostname
id
printenv SSH_CONNECTION
```

Команды подтвердили имя пользователя david, имя гостевой системы debian-lab5 и UID 1000. Переменная SSH_CONNECTION содержит адрес клиента 10.10.10.254, адрес сервера 10.10.10.10 и порт 22.

#figure(image("screenshots/05-02-host-ssh.png", width: 100%), caption: [Успешное подключение по SSH с основного компьютера])

== Дополнительное задание

На узле Proxmox VE выполнен запрос к API списка ресурсов кластера с фильтром по типу VM. В результат вошли как виртуальная машина QEMU/KVM, так и системный контейнер LXC.

```bash
pvesh get /cluster/resources --type vm
```

Для удобного просмотра полей повторно выполнен запрос в формате JSON. Из ответа выбраны идентификатор, имя, тип, состояние и объём памяти экземпляра.

#figure(image("screenshots/06-01-pvesh-resources.png", width: 100%), caption: [Результат запроса ресурсов Proxmox VE с полями vmid, status и maxmem])

#table(
 columns: (1.3fr, 0.6fr, 0.8fr, 1fr),
 table.header([Имя], [vmid], [status], [maxmem, байт]),
 [GrigorevDavid], [100], [`running`], [2147483648],
 [ct-test], [200], [`running`], [268435456],
)

- `vmid` — уникальный числовой идентификатор виртуальной машины или контейнера в кластере Proxmox VE. В данном стенде Debian имеет VMID 100, Alpine — 200.
- `status` — текущее состояние экземпляра. Значение `running` означает, что экземпляр запущен, `stopped` — остановлен.
- `maxmem` — настроенный максимальный объём оперативной памяти экземпляра в байтах. Для Debian это 2147483648 байт (2048 MiB), для Alpine — 268435456 байт (256 MiB). Текущее использование памяти отражает поле `mem`.

Данные запроса подтверждают, что оба экземпляра запущены, а выделенные лимиты памяти соответствуют заданию.

= Контрольные вопросы

== Назначение и компоненты Proxmox VE

Proxmox VE предназначен для управления виртуальными машинами через QEMU/KVM и системными контейнерами LXC. Включает веб-интерфейс, API, средства управления сетью, хранилищами, резервным копированием и кластерами.

== Виртуальная машина и системный контейнер

Виртуальная машина использует виртуальное оборудование и собственное ядро гостевой ОС. Контейнер разделяет ядро хоста, используя пространства имён и cgroups для изоляции и ограничения ресурсов. Контейнеры обычно требуют меньше памяти и быстрее запускаются, а ВМ позволяют использовать другие ядра и операционные системы.

== Установка и вложенная виртуализация

Для установки нужны совместимый процессор, достаточные RAM и дисковое пространство, сетевые интерфейсы и установочный ISO. Установщик настраивает диск, учётную запись и сеть. При запуске Proxmox VE внутри ВМ внешний гипервизор должен предоставить гостю аппаратные расширения VT-x или AMD-V, чтобы внутри него мог работать KVM.

== Linux bridge

Linux bridge представляет собой программный коммутатор канального уровня. В данной работе vmbr0 соединяет Proxmox VE с внешней сетью, а vmbr1 объединяет гостевые системы и Host-only-интерфейс основного компьютера.

== NAT и masquerading

NAT преобразует сетевые адреса пакетов. MASQUERADE подставляет текущий адрес исходящего интерфейса вместо исходного адреса гостя. Параметр ip_forward разрешает пересылку IPv4-пакетов между интерфейсами. Правило POSTROUTING выполняет трансляцию после выбора маршрута.

== Конфигурация сети

Файл `/etc/network/interfaces` описывает интерфейсы, адреса, мосты и связанные команды. Изменения в Proxmox VE с ifupdown2 применяются командой `ifreload -a`.

== Хранилища Proxmox VE

Поддерживаются локальные каталоги, LVM, LVM-thin, ZFS, NFS, CIFS и Ceph, среди прочих вариантов. Типы содержимого включают образы дисков ВМ, корневые файловые системы контейнеров, ISO, шаблоны контейнеров и резервные копии. Доступные типы зависят от backend хранилища.

== Параметры виртуальной машины

При создании ВМ задаются идентификатор, имя, установочный образ, тип виртуального оборудования, хранилище, размер диска, процессор, RAM, сетевой мост и модель адаптера.

== IP, маска, шлюз, DNS и traceroute

IP-адрес идентифицирует интерфейс, маска определяет границы подсети, шлюз обеспечивает передачу пакетов в другие сети, а DNS преобразует доменные имена в IP-адреса. Traceroute отправляет пакеты с последовательно увеличиваемым TTL и получает ответы от промежуточных маршрутизаторов. Символ `*` означает отсутствие ответа на конкретную пробу за отведённое время.

== SSH

SSH-сервер принимает защищённые удалённые подключения, а клиент инициирует сеанс. При парольной аутентификации пользователь предъявляет пароль, при ключевой подтверждает владение закрытым ключом, соответствующим открытому ключу, разрешённому сервером.

= Вывод

В ходе лабораторной работы установлен Proxmox VE 9.1.1 внутри виртуальной машины QEMU/KVM с вложенной аппаратной виртуализацией. Настроены мосты vmbr0 и vmbr1, пересылка IPv4 и трансляция адресов MASQUERADE. В веб-интерфейсе Proxmox VE проверены параметры созданной виртуальной машины Debian 13.8 и непривилегированного LXC-контейнера Alpine Linux 3.24.4.

Обе гостевые системы используют статические IPv4-адреса из подсети 10.10.10.0/24 и имеют доступ к шлюзу, внешнему IP-адресу и DNS. Проверки ping до всех указанных адресов и в обоих направлениях между гостевыми системами выполнены с потерями 0 %. ICMP-трассировки из Debian и Alpine достигли 77.88.8.8. Установлен и запущен SSH-сервер Debian, подтверждено подключение с основного компьютера под обычным пользователем.

При первой попытке установки Debian индикатор установки базовой системы в последовательной консоли остановился. Повторная установка с выводом в видеоконсоль завершилась успешно. В трассировке UDP-пробами отдельные узлы маршрута не отвечали. Применение ICMP-проб подтвердило достижимость конечного узла. Интерфейс Proxmox VE показал уведомление об отсутствии подписки, при этом управление виртуальной машиной и контейнером было доступно. Все пять частей задания выполнены.
