# Лабораторная работа № 5

Отчёт собран в `report.pdf`, исходник находится в `report.typ`. Скриншоты выполненных операций сохранены в `screenshots/`, текстовый вывод проверок и конфигурации — в `evidence/`.

## Стенд

- Внешняя ВМ libvirt — `lab5-proxmox` (`qemu:///system`), Proxmox VE 9.1.1.
- Веб-интерфейс — https://10.10.10.1:8006, пользователь `root`, realm `Linux PAM`.
- Debian — VM 100 `GrigorevDavid`, адрес `10.10.10.10`, пользователь `david`.
- Alpine — CT 200 `ct-test`, адрес `10.10.10.20`.
- Изолированная сеть libvirt — `lab5-hostonly`, интерфейс хоста `virbr-lab5` с `10.10.10.254/24`.

Для входа в Proxmox VE и Debian пароль сохранён в локальном файле `/var/tmp/lab5/password` с правами 0600. Пароль root контейнера находится в `/var/tmp/lab5/alpine-password`. Закрытый SSH-ключ хранится в `/var/tmp/lab5/id_ed25519`. Эти файлы расположены за пределами репозитория.

Подключение к Debian с хоста:

```bash
ssh -i /var/tmp/lab5/id_ed25519 david@10.10.10.10
```

Подключение к узлу Proxmox VE:

```bash
ssh -i /var/tmp/lab5/id_ed25519 root@10.10.10.1
```

При выключенном стенде запустите сеть и внешнюю ВМ, затем гостевые системы из веб-интерфейса или через SSH на узле Proxmox VE:

```bash
virsh -c qemu:///system net-start lab5-hostonly
virsh -c qemu:///system start lab5-proxmox
# После загрузки Proxmox VE:
qm start 100
pct start 200
```

Сборка отчёта:

```bash
typst compile report.typ report.pdf
```
