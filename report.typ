#import "report-style.typ": report
#import "title-page-template.typ": title-page

#show: report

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

// Пример вставки: #figure(image("screenshots/01-01-install.png", width: 95%), caption: [Установка Proxmox VE])

= Цель работы

Освоить базовую установку и настройку Proxmox VE, создать виртуальную машину Debian и системный LXC-контейнер Alpine Linux, настроить сетевое взаимодействие между ними и проверить доступ к внешней сети и подключение по SSH.

= Используемая среда

На хосте CachyOS Linux используется QEMU/KVM под управлением libvirt. ВМ Proxmox VE 9.1.1 получила 4 vCPU, 5 GiB RAM и виртуальный диск 64 GiB. Внутри запущены Debian 13.8 и Alpine Linux 3.24.

= Ход работы

== Установка Proxmox VE и настройка сети

=== Подготовка и установка

Предусмотрена виртуальная машина с двумя сетевыми адаптерами: NAT для доступа в интернет и Host-only для внутренней сети. На основном компьютере задаётся адрес 10.10.10.254/24 без шлюза. Включается вложенная виртуализация VT-x/AMD-V. Proxmox VE устанавливается с ISO-образа с использованием первого адаптера.

#figure(image("screenshots/01-01-proxmox-boot.png", width: 95%), caption: [Меню загрузки Proxmox VE 9.1 с выбранным графическим установщиком])

#figure(image("screenshots/01-02-proxmox-disk.png", width: 75%), caption: [Выбор виртуального диска /dev/vda объёмом 64 GiB])

#figure(image("screenshots/01-03-proxmox-locale.png", width: 75%), caption: [Часовой пояс Europe/Moscow и раскладка U.S. English])

#figure(image("screenshots/01-04-proxmox-network.png", width: 75%), caption: [Настройки первого сетевого адаптера Proxmox в NAT-сети libvirt])

#figure(image("screenshots/01-05-proxmox-installed.png", width: 90%), caption: [Успешное завершение установки Proxmox VE])

#figure(image("screenshots/01-06-proxmox-console.png", width: 85%), caption: [Первый вход в консоль установленного узла Proxmox VE])

```bash
ip -br link
ip route get 77.88.8.8
```

Внешней ВМ переданы аппаратные расширения AMD-V. Интерфейс nic0 подключён к NAT-сети libvirt, nic1 — к изолированной сети. Для Proxmox задано имя pve.lab.huji, адрес 192.168.122.242/24 и шлюз и DNS 192.168.122.1.

=== Создание моста vmbr1

В исходной конфигурации мост vmbr0 подключён к адаптеру nic0 и имеет адрес 192.168.122.242/24. Второй адаптер nic1 подключён к изолированной сети libvirt и будет портом моста vmbr1.

#figure(image("screenshots/01-07-proxmox-network-before.png", width: 100%), caption: [Сетевые интерфейсы узла Proxmox до создания моста vmbr1])

#figure(image("screenshots/01-08-proxmox-bridge-pending.png", width: 100%), caption: [Мост vmbr1 с портом nic1 и адресом 10.10.10.1/24 перед применением настроек])

#figure(image("screenshots/01-09-proxmox-bridge-active.png", width: 100%), caption: [Активный мост vmbr1 и таблица маршрутизации узла Proxmox])

Сетевая конфигурация сохраняется перед редактированием.

```bash
cp /etc/network/interfaces /etc/network/interfaces.bak
nano /etc/network/interfaces
```

В конфигурации моста указан второй адаптер nic1.

```
auto nic1
iface nic1 inet manual

auto vmbr1
iface vmbr1 inet static
    address 10.10.10.1/24
    bridge-ports nic1
    bridge-stp off
    bridge-fd 0
    post-up iptables -t nat -A POSTROUTING -s 10.10.10.0/24 -o vmbr0 -j MASQUERADE
    post-down iptables -t nat -D POSTROUTING -s 10.10.10.0/24 -o vmbr0 -j MASQUERADE
```

Мост vmbr0 использует порт nic0, адрес 192.168.122.242/24 и шлюз 192.168.122.1. Мост vmbr1 использует порт nic1 и адрес 10.10.10.1/24.

#figure(image("screenshots/01-11-proxmox-nat-config.png", width: 100%), caption: [Настройка правила MASQUERADE в блоке моста vmbr1])

=== Маршрутизация и веб-интерфейс

#figure(image("screenshots/01-10-proxmox-forwarding.png", width: 85%), caption: [Применение настройки пересылки пакетов IPv4])

#figure(image("screenshots/01-12-proxmox-nat-address.png", width: 85%), caption: [IPv4-адрес моста vmbr0, используемый для подмены адреса источника])

```bash
nano /etc/sysctl.d/99-pve-lab.conf
sysctl -p /etc/sysctl.d/99-pve-lab.conf
ip -br address
ip route
sysctl net.ipv4.ip_forward
iptables -t nat -S POSTROUTING
```

Веб-интерфейс открывается с основного компьютера по адресу #link("https://10.10.10.1:8006").

#figure(image("screenshots/01-13-proxmox-nat-active.png", width: 100%), caption: [Проверка пересылки IPv4 и активного правила MASQUERADE])

== Создание виртуальной машины Debian

=== Загрузка ISO и параметры VM

Образ Debian 13 загружен в хранилище local через ISO Images.

#figure(image("screenshots/02-01-debian-iso-upload.png", width: 65%), caption: [Выбор образа Debian для загрузки])

#figure(image("screenshots/02-02-debian-iso-imported.png", width: 100%), caption: [Успешный импорт debian.iso в хранилище local])

В форме Create VM задаются следующие параметры.

#table(
 columns: (1fr, 1fr),
 [Имя], [GrigorevDavid],
 [Диск], [32 GiB],
 [Сокеты / ядра], [1 / 1],
 [RAM], [2048 MiB],
 [Мост], [vmbr1],
 [Сетевой адаптер], [VirtIO],
)

#figure(image("screenshots/02-08-vm-network.png", width: 90%), caption: [Подключение адаптера VirtIO виртуальной машины Debian к мосту vmbr1])

#figure(image("screenshots/02-09-vm-confirm.png", width: 90%), caption: [Итоговые параметры создания виртуальной машины Debian с VM ID 100])

=== Установка и проверка сети Debian

#figure(image("screenshots/02-10-debian-boot.png", width: 100%), caption: [Меню установщика Debian в консоли виртуальной машины 100])

Автоматическая настройка сети по DHCP не удалась. В изолированной сети без DHCP выбрана ручная настройка IPv4.

#figure(image("screenshots/02-12-debian-manual-network.png", width: 90%), caption: [Выбор ручной настройки сети в установщике Debian])

#figure(image("screenshots/02-13-debian-gateway.png", width: 90%), caption: [Настройка шлюза Debian через мост vmbr1 с адресом 10.10.10.1])

#figure(image("screenshots/02-14-debian-partitioning.png", width: 90%), caption: [Подтверждение разметки виртуального диска Debian с разделами ext4 и swap])

#figure(image("screenshots/02-16-debian-mirror.png", width: 90%), caption: [Выбор зеркала deb.debian.org для установки пакетов Debian])

#figure(image("screenshots/02-21-debian-software-selection.png", width: 90%), caption: [Выбор стандартных системных утилит Debian без графической оболочки])

#figure(image("screenshots/02-17-debian-installed.png", width: 90%), caption: [Успешное завершение установки Debian 13 в виртуальной машине 100])

#figure(image("screenshots/02-18-debian-grub.png", width: 90%), caption: [Меню GRUB установленной Debian после перезагрузки виртуальной машины])

После загрузки выполнен вход под пользователем huji. Интерфейс ens18 имеет адрес 10.10.10.10/24, маршрут по умолчанию проходит через 10.10.10.1. Шлюз ответил на все три ICMP-запроса. Имя deb.debian.org разрешилось, от внешнего узла получено два ответа из трёх.

#figure(image("screenshots/02-19-debian-network.png", width: 100%), caption: [Проверка IP-адреса Debian, маршрута, доступности шлюза и внешней сети])

При установке задаётся статический адрес 10.10.10.10/24, шлюз 10.10.10.1 и DNS 1.1.1.1. После установки ISO отсоединяется, система загружается с виртуального диска.

```bash
ip -br address
ip route
ping -c 3 10.10.10.1
ping -c 3 deb.debian.org
traceroute -n -m 8 -w 2 1.1.1.1
```

В трассировке из Debian ответили шлюз Proxmox 10.10.10.1 и шлюз libvirt 192.168.122.1. На восьмом переходе пробы остались без ответа. Команда ограничена восемью переходами.

#figure(image("screenshots/02-20-debian-traceroute.png", width: 90%), caption: [Трассировка маршрута из виртуальной машины Debian])

== Создание LXC-контейнера Alpine Linux

=== Загрузка шаблона и создание CT

#figure(image("screenshots/03-01-alpine-template.png", width: 100%), caption: [Успешная загрузка шаблона Alpine 3.24 в хранилище local])

Шаблон Alpine Linux загружается через local → CT Templates → Templates. В форме Create CT задаются параметры.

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
 [DNS], [192.168.122.1],
)

Создан непривилегированный контейнер 200 с Alpine Linux 3.24.

#figure(image("screenshots/03-02-alpine-created.png", width: 100%), caption: [Успешное создание контейнера Alpine с CT ID 200])

=== Запуск и проверка сети

#figure(image("screenshots/03-03-alpine-console.png", width: 85%), caption: [Первый вход в консоль контейнера Alpine под пользователем root])

#figure(image("screenshots/03-04-alpine-config.png", width: 100%), caption: [Состояние и фактическая конфигурация контейнера 200, использование хранилищ Proxmox])

В контейнере используется DNS-сервер 192.168.122.1. Имя deb.debian.org успешно разрешилось. Внешний узел и виртуальная машина Debian ответили на все три ICMP-запроса.

#figure(image("screenshots/03-05-alpine-network.png", width: 100%), caption: [Проверка DNS, связи с Debian и доступа во внешнюю сеть из Alpine])

При трассировке к 1.1.1.1 первым ответил шлюз Proxmox 10.10.10.1, вторым — шлюз libvirt 192.168.122.1. Вывод ограничен восемью переходами. На восьмом переходе ответы на пробы не получены.

#figure(image("screenshots/03-06-alpine-traceroute.png", width: 90%), caption: [Трассировка маршрута из Alpine с ограничением в восемь переходов])

На узле Proxmox VE выполняются команды.

```bash
pct start 200
pct enter 200
```

Внутри контейнера проверяются адрес, маршрут и доступность внешней сети.

```bash
cat /etc/resolv.conf
ping -c 3 10.10.10.10
ping -c 3 deb.debian.org
traceroute -n -m 8 -w 2 1.1.1.1
```

== Проверка связи между контейнером и виртуальной машиной

Оба экземпляра подключены к vmbr1. Из Alpine выполнена команда `ping -c 3 10.10.10.10`, из Debian — `ping -c 3 10.10.10.20`.

В обоих направлениях получено по три ответа из трёх, потери 0 %. Гости обмениваются пакетами через vmbr1 в общей подсети 10.10.10.0/24.

#figure(image("screenshots/04-01-debian-to-alpine.png", width: 90%), caption: [Проверка связи с Alpine из виртуальной машины Debian])

== Подключение к виртуальной машине по SSH

На Debian доступен SSH-сервер. Его состояние и прослушиваемый порт проверяются следующими командами.

```bash
systemctl is-active ssh
ss -ltnp 'sport = :22'
```

С основного компьютера выполняется подключение под обычным пользователем Debian.

```bash
ssh huji@10.10.10.10
```

#figure(image("screenshots/05-01-debian-ssh.png", width: 100%), caption: [Успешный вход по SSH с основного компьютера в Debian под пользователем huji])

В SSH-сеансе подтверждены пользователь huji, имя узла debian-lab5 и состояние службы active. После неудачных попыток аутентификации в sudo команда ss выполнена с правами обычного пользователя. Она показала, что TCP-порт 22 прослушивается на всех IPv4- и IPv6-адресах.

#figure(image("screenshots/05-02-debian-ssh-service.png", width: 100%), caption: [Проверка службы SSH и прослушиваемого TCP-порта 22 в удалённом сеансе])

== Дополнительное задание

В Shell узла Proxmox VE запрошен список гостевых ресурсов кластера. Команда из задания:

```bash
pvesh get /cluster/resources --type vm
```

На скриншоте тот же запрос с параметром `--output-format json-pretty`, чтобы были видны имена полей и точные значения в байтах. Фильтр `--type vm` включает виртуальные машины QEMU и контейнеры LXC.

#table(
 columns: (1fr, auto, auto, auto, auto),
 [Экземпляр], [vmid], [status], [maxmem, байт], [Память, MiB],
 [Debian (QEMU)], [100], [running], [2147483648], [2048],
 [Alpine (LXC)], [200], [running], [268435456], [256],
)

- `vmid` — уникальный числовой идентификатор ВМ или контейнера в кластере. ВМ Debian имеет ID 100, контейнер Alpine — ID 200.
- `status` — состояние экземпляра на момент запроса. `running` означает, что экземпляр запущен. `stopped` означает, что экземпляр остановлен. В выводе оба гостя запущены.
- `maxmem` — заданный объём оперативной памяти экземпляра в байтах. Текущее использование памяти отражает поле `mem`. Для перевода в MiB делим `maxmem` на 1 048 576. У Debian получается 2048 MiB, у Alpine — 256 MiB.

#figure(image("screenshots/06-01-pvesh-resources.png", width: 90%), caption: [Результат запроса ресурсов Proxmox с данными ВМ 100 и контейнера 200])

=== Остальные поля вывода

- `id` — строковый идентификатор ресурса, например `qemu/100` или `lxc/200`. `type` указывает тип гостя, `name` — его имя в интерфейсе, `node` — узел, на котором он размещён.
- `template` — признак шаблона. Значение 0 соответствует обычному экземпляру, 1 — шаблону. `uptime` — время работы с запуска в секундах.
- `cpu` — доля доступного процессорного времени, например 0.0197 соответствует примерно 1.97 %. `maxcpu` — число виртуальных CPU у ВМ или число ядер, доступных контейнеру по конфигурации.
- `disk` — использование дискового пространства в байтах по данным Proxmox. Нулевое значение у ВМ не позволяет судить о заполнении её файловой системы. `maxdisk` — ёмкость, которую Proxmox сообщает для гостя, в байтах. `diskread` и `diskwrite` — накопленные объёмы чтения и записи в байтах.
- `mem` — сообщаемое использование памяти в байтах. `memhost` — потребление памяти ВМ QEMU со стороны узла. Это поле рассчитано для ВМ QEMU, поэтому ноль у LXC не означает отсутствие расхода памяти.
- `netin` и `netout` — накопленные объёмы принятого и отправленного трафика в байтах.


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

= Заключение

Установлен Proxmox VE, настроены два моста, пересылка IPv4 и NAT. Debian и Alpine связались друг с другом в обе стороны без потерь. Оба гостя разрешили имя deb.debian.org и получили ICMP-ответы из интернета. Трассировки показали шлюзы Proxmox и libvirt. Доступ к Debian по SSH с хоста подтверждён, а pvesh показал запущенные экземпляры 100 и 200. При установке Debian автоконфигурация сети по DHCP не сработала, поэтому адрес и шлюз ввели вручную.
