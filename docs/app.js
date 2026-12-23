const topics = [
  [
    "Что делает Proxmox VE?",
    "Это платформа на базе Debian для управления ВМ, контейнерами, сетью, хранилищами, резервными копиями и кластерами. QEMU моделирует оборудование, KVM ускоряет выполнение гостевого кода в ядре Linux, LXC запускает системные контейнеры. Управлять ими можно через веб-интерфейс, API и CLI.",
    "https://10.10.10.1:8006\nqm status 100\npct status 200",
    "Какой компонент даёт QEMU аппаратное ускорение виртуализации?",
    ["KVM", "LXC", "VirtIO"]
  ],
  [
    "Чем ВМ отличается от системного контейнера?",
    "Debian 13.8 в ВМ загружает собственное ядро. Можно выбрать другую ОС ценой дополнительных ресурсов. Alpine 3.24.4 в LXC использует ядро Proxmox, поэтому обычно стартует быстрее и требует меньше памяти. Пространства имён изолируют процессы и сеть, cgroups ограничивают ресурсы. В непривилегированном CT пользователь root отображается в непривилегированный UID хоста.",
    "pct config 200\npct exec 200 -- uname -r",
    "Почему uname -r в Alpine показывает версию ядра Proxmox?",
    ["Контейнер разделяет ядро узла", "У обеих систем один DNS", "Шаблон Alpine копирует ядро при каждом запуске"]
  ],
  [
    "Как установить Proxmox внутри ВМ?",
    "Внешний гипервизор создаёт ВМ с диском, памятью для узла и гостей и двумя адаптерами (NAT и Host-only). Для вложенной виртуализации он передаёт внутрь VT-x или AMD-V. Тогда KVM внутри Proxmox может аппаратно ускорять Debian. Загрузитесь с ISO, выберите диск, задайте пароль root, имя узла, адрес, шлюз и DNS первого адаптера. После перезагрузки проверьте KVM и настройте второй мост.",
    "ls -l /dev/kvm\nip -br link\nip route get 77.88.8.8",
    "LXC запускается, а KVM внутри Proxmox недоступен. Что проверить первым?",
    ["Передачу VT-x или AMD-V во внешней ВМ", "Порт SSH в Debian", "Тип шаблона Alpine"]
  ],
  [
    "Зачем нужны два Linux bridge?",
    "Мост — программный коммутатор L2. Он запоминает MAC-адреса источников и пересылает кадры между портами. vmbr0 через enp1s0 связан с внешней NAT-сетью. vmbr1 через enp2s0 объединяет гостей и основной компьютер в сети 10.10.10.0/24. Адрес .1 на мосту позволяет узлу выступать шлюзом. Хосту .254 для этой сети достаточно подключённого маршрута.",
    "bridge link\nbridge fdb show br vmbr1",
    "Что сохранится при отключении IPv4-пересылки на Proxmox?",
    ["Обмен Debian и Alpine через vmbr1", "Доступ Debian в интернет через Proxmox", "Маршрутизация между мостами"]
  ],
  [
    "Как работают ip_forward и MASQUERADE?",
    "ip_forward=1 разрешает ядру пересылать IPv4 между интерфейсами. После выбора маршрута правило NAT в POSTROUTING подменяет источник из 10.10.10.0/24 текущим адресом выхода vmbr0. Conntrack хранит соответствие для обратной трансляции ответов. Затем внешний гипервизор выполняет ещё одну трансляцию.",
    "sysctl net.ipv4.ip_forward\niptables -t nat -S POSTROUTING\n-A POSTROUTING -s 10.10.10.0/24 -o vmbr0 -j MASQUERADE",
    "Какой источник у пакета Debian сразу после MASQUERADE на vmbr0?",
    ["192.168.122.242", "10.10.10.1", "192.168.122.1"]
  ],
  [
    "Как изменить сеть без перезагрузки?",
    "В /etc/network/interfaces описаны адреса, мосты и их порты. У enp2s0 режим manual, адрес 10.10.10.1/24 назначен vmbr1. post-up добавляет правило NAT, post-down удаляет его. После резервной копии и правки примените конфигурацию через ifupdown2. Постоянное значение net.ipv4.ip_forward=1 хранится отдельно в /etc/sysctl.d/99-pve-lab.conf.",
    "ifreload -a\nsysctl --system\nip -br address\nip route",
    "Чем применить правки /etc/network/interfaces на этом стенде?",
    ["ifreload -a", "sysctl --system", "ip route get 77.88.8.8"]
  ],
  [
    "Где лежат ISO, шаблоны и диски?",
    "Тип хранилища и его настройки определяют допустимое содержимое. На стенде каталог local хранит ISO Debian и архив корневой системы Alpine. В local-lvm (LVM-thin) размещены диск ВМ и корневой том CT. Для резервных копий подходит настроенный каталог или NFS. Среди других вариантов есть ZFS, CIFS и Ceph.",
    "pvesm status\npveam list local",
    "Куда на этом стенде загрузить установочный ISO Debian?",
    ["В каталог local", "В том local-lvm", "В корневую систему CT 200"]
  ],
  [
    "Какие параметры заданы гостям?",
    "ВМ 100 получила имя GrigorevDavid, ISO Debian, 1 сокет с 1 ядром, 2048 MiB RAM и диск 32 GiB. Паравиртуальный драйвер VirtIO работает с виртуальным адаптером на vmbr1. После установки ISO отсоединили и выбрали загрузку с scsi0. CT 200 (ct-test) создан из шаблона Alpine с 1 ядром, 256 MiB RAM и диском 2 GiB на том же хранилище.",
    "qm config 100\npct config 200",
    "После установки Debian снова открылся установщик. Что проверить?",
    ["Подключение ISO и порядок загрузки", "Лимит памяти CT", "Правило POSTROUTING"]
  ],
  [
    "Как связаны IP, маска, шлюз, DNS и traceroute?",
    "IP обозначает интерфейс, а /24 (255.255.255.0) задаёт первые 24 бита сети. Для внешних адресов гости используют шлюз 10.10.10.1. DNS 1.1.1.1 разрешает имена. Проверяйте по очереди шлюз, внешний IP и имя. traceroute повышает TTL проб от 1. При исчерпании TTL маршрутизатор обычно отвечает ICMP Time Exceeded. Звёздочка означает тайм-аут одной пробы. На стенде часть UDP-проб осталась без ответа, а ICMP дошёл за 12 переходов.",
    "ping -c 4 10.10.10.1\nping -c 4 77.88.8.8\nping -c 4 ya.ru\ntraceroute -I 77.88.8.8",
    "Внешний IP отвечает, а для ya.ru получена ошибка разрешения имени. С чего начать?",
    ["С настроек DNS гостя", "С замены VirtIO", "С увеличения TTL"]
  ],
  [
    "Как доказать, что SSH работает?",
    "Клиент на основном компьютере инициирует зашифрованный сеанс с sshd в Debian по TCP/22. При входе по паролю сервер проверяет пароль, при входе по ключу клиент подписывает данные сеанса закрытым ключом, сервер проверяет подпись разрешённым открытым ключом. После входа проверьте пользователя и адреса концов соединения.",
    "# Debian\napt install openssh-server\nsystemctl enable --now ssh\nss -tlnp | grep ':22'\n# Основной компьютер\nssh david@10.10.10.10\nwhoami\nprintenv SSH_CONNECTION",
    "Debian отвечает на ping, но SSH выдаёт Connection refused. Что проверить в Debian?",
    ["Слушает ли sshd TCP/22", "Разрешается ли ya.ru", "Включён ли NAT внешнего гипервизора"]
  ],
  [
    "Допзадание · Что показывает pvesh?",
    "pvesh обращается к API Proxmox. Фильтр vm вернул и qemu (100), и lxc (200). vmid уникален в кластере, status у обоих running. Поле mem показывает текущее использование, maxmem — лимит в байтах. Разделите его на 1024², чтобы получить MiB.",
    "pvesh get /cluster/resources --type vm --output-format json\n# 100  qemu  running  2147483648\n# 200  lxc   running   268435456",
    "У CT 200 maxmem равен 268435456. Что это значит?",
    ["Лимит RAM 256 MiB", "Сейчас занято 256 MiB", "Лимит RAM 2 GiB"]
  ]
]

const get = id => document.getElementById(id)
topics.forEach(([title, explanation, example], index) => {
  const item = document.createElement('details')
  item.innerHTML = `<summary><span>${String(index+1).padStart(2,'0')}</span>${title}</summary><p>${explanation}</p><pre></pre>`
  item.querySelector('pre').textContent = example
  get('topics').append(item)
})

const routes = {
  'В интернет': [
    ['Debian','10.10.10.10','Адрес 77.88.8.8 вне локальной /24. Debian отправляет кадр на MAC шлюза, сохраняя IP назначения.'],
    ['vmbr1','10.10.10.1','Первый переход traceroute. Proxmox пересылает пакет по маршруту по умолчанию через vmbr0.'],
    ['vmbr0','192.168.122.242','MASQUERADE заменяет источник 10.10.10.10 на 192.168.122.242. Оба моста принадлежат одному маршрутизатору.'],
    ['libvirt','192.168.122.1','Второй переход. Внешний гипервизор снова выполняет NAT. Ответ от 77.88.8.8 пройдёт обе трансляции в обратном порядке.']
  ],
  'Между гостями': [
    ['Debian','10.10.10.10','Адрес .20 в той же /24. Если записи в кэше нет, Debian узнаёт MAC Alpine через ARP.'],
    ['vmbr1','L2','Мост передаёт кадр к порту контейнера. Шлюз и NAT в этом обмене не участвуют.'],
    ['Alpine','10.10.10.20','Alpine отправляет Echo Reply. В отчёте ping в каждом направлении получил 4 ответа из 4.']
  ],
  'Вход по SSH': [
    ['Хост','10.10.10.254','Клиент открывает TCP-соединение с 10.10.10.10:22 через Host-only.'],
    ['vmbr1','enp2s0','Кадр приходит через второй адаптер Proxmox. Мост передаёт его в Debian без проброса портов.'],
    ['Debian','10.10.10.10','sshd принимает соединение. После проверки ключа сервера и аутентификации пользователя открывается оболочка.']
  ]
}
function showRoute(name, index = 0) {
  const route = routes[name]
  for (const tab of get('tabs').children) tab.setAttribute('aria-pressed',tab.textContent === name)
  get('track').replaceChildren()
  route.forEach(([label,address], i) => {
    const node = document.createElement('button')
    node.innerHTML = label + '<span>' + address + '</span>'
    node.setAttribute('aria-current',i === index)
    node.onclick = () => showRoute(name,i)
    get('track').append(node)
  })
  get('step').textContent = route[index][2]
  get('next').textContent = index === route.length-1 ? 'Сначала ↺' : 'Следующий шаг →'
  get('next').onclick = () => showRoute(name,(index+1)%route.length)
}
for (const name of Object.keys(routes)) {
  const tab = document.createElement('button')
  tab.textContent = name
  tab.onclick = () => showRoute(name)
  get('tabs').append(tab)
}
showRoute('В интернет')

const quiz = get('quiz')
const dialog = document.querySelector('dialog')
function shuffled(items) {
  const result = items.slice()
  for (let i=result.length-1; i>0; i--) {
    const j = Math.floor(Math.random()*(i+1))
    ;[result[i],result[j]] = [result[j],result[i]]
  }
  return result
}
function action(label, click, style='primary') {
  const button = document.createElement('button')
  button.className = style
  button.textContent = label
  button.onclick = click
  quiz.append(button)
  return button
}
function start(items) {
  const questions = shuffled(items)
  const missed = []
  function ask(index) {
    dialog.scrollTop = 0
    if (index === questions.length) {
      quiz.innerHTML = `<small>РЕЗУЛЬТАТ</small><h2>${index-missed.length} из ${index}</h2>`
      if (missed.length) {
        action('Повторить ошибки',()=>start(missed))
      } else {
        quiz.insertAdjacentHTML('beforeend','<p>Все ответы верны. Попробуйте объяснить путь пакета вслух.</p>')
      }
      action('Весь тест заново',()=>start(topics),'answer')
      return
    }
    const [, explanation,, question, choices] = questions[index]
    quiz.innerHTML = `<small>ВОПРОС ${index+1} / ${questions.length}</small><h3>${question}</h3>`
    for (const choice of shuffled(choices)) {
      const button = action(choice,()=>{
        const correct = choice === choices[0]
        if (!correct) {
          missed.push(questions[index])
          button.classList.add('wrong')
        }
        for (const option of quiz.querySelectorAll('button')) {
          option.disabled = true
          if (option.textContent === choices[0]) option.classList.add('correct')
        }
        quiz.insertAdjacentHTML('beforeend',`<p><b>${correct?'Верно!':'Правильный ответ — '+choices[0]+'.'}</b> ${explanation}</p>`)
        action(index+1 === questions.length?'Результат':'Дальше →',()=>ask(index+1))
      },'answer')
    }
  }
  ask(0)
}
document.querySelectorAll('.start').forEach(button => button.onclick = () => {
  if (!quiz.children.length) start(topics)
  dialog.showModal()
})
