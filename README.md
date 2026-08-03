# Коллекция простых скриптов на разные случаи жизни

## nspawn@.service и nspawnctl
Юнит и скрипт управления контейнерами `systemd-nspawn`.

Контейнер использует оверлей, создаваемый в каталоге `/var/lib/nspawn/<container_name>`. В качестве нижнего слоя используется подкаталог `/var/lib/nspawn/<container_name>/lower`. Если при запуске контейнера каталог нижнего слоя отсутствует или пустой в него автоматически монтируется корень файловой системы хоста.

Запуск контейнера в юните выполняется без указания команды, запускаемой как pid=1. В этом случае systemd-nspawn ищет команду запуска в файле /etc/systemd/nspawn/${container_name}.nspawn. Если файла нет или в секции [Exec] не задан параметр Parameters="имя_команды", в контейнере запускается /bin/sh.

По умолчанию контейнер запускается с общей сетью хоста. Для изоляции использовать .nspawn файл настроек, например
```
[Network]
Bridge=virbr0
Port=tcp:8080:80
[Exec]
Boot=no
Parameters=/bin/sh -c "ip link set host0 up && ip addr add 10.10.0.50/24 dev host0 && ip route add default via 10.10.0.1 && exec /bin/sleep infinity"
```
>Проброс портов работает только, если в качестве менеджера сети используется systemd-networkd. Иначе параметр Port просто передается демону systemd-machined на хосте, который без systemd-networkd его игнорирует. В этом случае проброс портов нужно организовывать вручную с помощью iptables или nftables.

Можно запустить systemd-networkd так, чтобы он управлял только интерфейсами контейнеров (ve-* и vb-*) и игнорировал основную физическую сеть.
```
cat << EOF > /etc/systemd/network/80-container-nat.network
[Match]
# Перехватываем только виртуальные интерфейсы nspawn
Name=ve-* vb-*

[Network]
# Включаем встроенный NAT
IPMasquerade=yes
Address=10.10.0.1/24
EOF
systemctl enable --now systemd-networkd
```
> Служба networking не пострадает, так как systemd-networkd теперь работает исключительно с адаптерами ve-* и vb-*.
Вместо виртуального моста предпочтительнее использовать встроенную связку VirtualEthernet=yes и systemd-networkd:
1. Меньше сущностей и конфигураций: Сетевой мост Linux (bridge) — это виртуальный коммутатор, который нужно отдельно создавать, администрировать и контролировать на хосте (через networking или libvirt). При переходе на чистый VirtualEthernet этот промежуточный слой полностью исчезает.
2. Встроенный DHCP и маршрутизация: Демон systemd-networkd при перехвате интерфейсов ve-* умеет автоматически поднимать встроенный изолированный DHCP-сервер индивидуально для каждого контейнера. Вам больше не нужно следить за диапазоном IP-адресов в virbr0, чтобы случайно не выдать одинаковые адреса разным машинам.
3. Нативный механизм проброса портов в systemd-nspawn исторически проектировался и тестировался в первую очередь для схемы VirtualEthernet=yes. При такой топологии systemd-networkd гарантированно и без ошибок создаёт точечные правила NAT в ядре. В конфигурациях со сторонними мостами автоматика иногда может давать сбои из-за конфликтов зон видимости файрвола.
Если критически важно, чтобы контейнер находился в одном широковещательном (L2) домене с другими  виртуальными машинами (например, из KVM/Libvirt), или если контейнеры должны общаться между собой напрямую без маршрутизации — тогда мост virbr0 необходим.

NB! Автоматический проброс портов в итоге так и не заработал! Якобы из-за того, что в контейнере нет полноценной системы инициализации, хотя флаг --notify-ready=no в запуск контейнера добавлен.

### Скрипт настройки проброса портов при запуске контейнера (поднятии нового интерфейса на хосте)
>Не тестировался!

```
cat << EOF > /etc/network/if-up.d/nspawn-nat
#!/bin/sh

case "$IFACE" in
    vb-*)
        # Получаем красивое альтернативное имя интерфейса (например, vb-alpine-container)
        ALT_NAME=$(ip link show dev "$IFACE" | grep -oP 'altname \K\S+')
        
        # Если altname не нашли, пробуем работать с базовым именем интерфейса
        [ -n "$ALT_NAME" ] || ALT_NAME="$IFACE"

        # Извлекаем чистое имя контейнера: убираем "vb-" спереди и "-container" сзади
        CNAME="${ALT_NAME#vb-}"
        CNAME="${CNAME%-container}"
        
        # Удаляем случайные суффиксы юнитов, если они остались (все после последнего дефиса)
        CNAME=$(echo "$CNAME" | sed 's/-[^-]*$//')

        NSPAWN_FILE="/etc/systemd/nspawn/${CNAME}.nspawn"
        [ -f "$NSPAWN_FILE" ] || exit 0

        # Получаем IP-адрес интерфейса host0 внутри пространства имен контейнера
        # Так как реальное имя интерфейса хоста $IFACE (vb-alpine-c_scH), namespace называется mnt-$IFACE
        CONTAINER_IP=$(ip netns exec "mnt-${IFACE}" ip -4 addr show host0 2>/dev/null | grep -oP 'inet \K[\d.]+')
        
        if [ -z "$CONTAINER_IP" ]; then
            sleep 3
            CONTAINER_IP=$(ip netns exec "mnt-${IFACE}" ip -4 addr show host0 2>/dev/null | grep -oP 'inet \K[\d.]+')
        fi

        [ -n "$CONTAINER_IP" ] || exit 0

        # Парсим порты и добавляем правила
        grep -E '^Port=' "$NSPAWN_FILE" | while read -r line; do
            PORT_DATA="${line#Port=}"
            PROTO=$(echo "$PORT_DATA" | cut -d: -f1)
            HOST_PORT=$(echo "$PORT_DATA" | cut -d: -f2)
            CONTAINER_PORT=$(echo "$PORT_DATA" | cut -d: -f3)

            if [ -n "$PROTO" ] && [ -n "$HOST_PORT" ] && [ -n "$CONTAINER_PORT" ]; then
                # Метка создается по постоянному имени контейнера CNAME
                nft add rule ip nspawn_nat prerouting "$PROTO" dport "$HOST_PORT" dnat to "$CONTAINER_IP":"$CONTAINER_PORT" comment "nspawn-${CNAME}-${PROTO}-${HOST_PORT}"
            fi
        done
        ;;
esac
EOF
```

### Скрипт удаления настроек проброса портов при отсанове контейнера (опускания интерфейса на хосте)
>Не тестировался!
```
cat << EOF > /etc/network/if-down.d/nspawn-nat
#!/bin/sh

case "$IFACE" in
    vb-*)
        ALT_NAME=$(ip link show dev "$IFACE" | grep -oP 'altname \K\S+')
        [ -n "$ALT_NAME" ] || ALT_NAME="$IFACE"

        CNAME="${ALT_NAME#vb-}"
        CNAME="${CNAME%-container}"
        CNAME=$(echo "$CNAME" | sed 's/-[^-]*$//')

        NSPAWN_FILE="/etc/systemd/nspawn/${CNAME}.nspawn"
        [ -f "$NSPAWN_FILE" ] || exit 0

        grep -E '^Port=' "$NSPAWN_FILE" | while read -r line; do
            PORT_DATA="${line#Port=}"
            PROTO=$(echo "$PORT_DATA" | cut -d: -f1)
            HOST_PORT=$(echo "$PORT_DATA" | cut -d: -f2)

            if [ -n "$PROTO" ] && [ -n "$HOST_PORT" ]; then
                COMMENT_TAG="nspawn-${CNAME}-${PROTO}-${HOST_PORT}"
                HANDLE=$(nft -a list chain ip nspawn_nat prerouting | grep -F "comment \"$COMMENT_TAG\"" | grep -oP 'handle \K\d+')

                if [ -n "$HANDLE" ]; then
                    nft delete rule ip nspawn_nat prerouting handle "$HANDLE"
                fi
            fi
        done
        ;;
esac
EOF
```

### Окружение busybox
Для создания собственного минималистичного окружения с busybox выполнить следующие действия:

1. Создание корневой директории контейнера
```
LOWERDIR="/var/lib/<container_name>/lower"
mkdir -p $LOWERDIR
cd $LOWERDIR
mkdir -p bin sbin usr/bin usr/sbin proc sys dev etc etc/init.d
```

2. Копирование статической сборки busybox и создание симлинков команд
```
apt install busybox-static
cp /bin/busybox $LOWERDIR/bin/
cd $LOWERDIR/bin/
for app in $(sudo ./busybox --list); do sudo ln -sf busybox "$app"; done
cd ..
```

3. Создание минимального скрипта инициализации
systemd-nspawn при старте по умолчанию ищет исполняемый файл /sbin/init или /bin/sh.
```
cat << EOF > $LOWERDIR/sbin/init
#!/bin/sh

# Монтирование виртуальных файловых систем
mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev

# Запуск командного интерпретатора
exec /bin/sh
EOF
chmod +x $LOWERDIR/sbin/init
```

4. Создание минимального etc/passwd и каталога root (опционально)
```
echo "root:x:0:0:root:/root:/bin/sh" > $LOWERDIR/etc/passwd
mkdir -p $LOWERDIR/root
```

5. Настройка промпта командной строки (опционально)
```
cat << 'EOF' > $LOWERDIR/etc/profile
PS1='$(whoami)@$(hostname):$(pwd)\$ '
EOF
```

6. Копирование musl-bash (опционально)
> Оболочка ash (Almquist shell), используемая в busybox работает в «слепом» 8-битном режиме — она не анализирует символы, а просто пропускает сквозь себя сырые UTF-8 байты кириллицы (из-за чего ломается управление курсором и Backspace). Как только принудительно выставляется LANG=C.UTF-8, ash пытается валидировать ввод, признает кириллицу недопустимой и заменяет каждую русскую букву на знак вопроса. Самое простое решение это использование musl-bash в которой поддержка UTF-8 зашита по умолчанию на уровне исходного кода.
```
wget https://github.com/robxu9/bash-static/releases/latest/download/bash-linux-x86_64
cp bash-linux-x86_64 $LOWERDIR/bin/bash
chmod +x $LOWERDIR/bin/bash

# Промпт будет работать тот же, что в ash, но лучше заменить на "родной" для bash
cat << 'EOF' > $LOWERDIR/etc/profile
PS1='\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[00m\]\$ '
EOF
```

### Окружение alpine-minirootfs

1. Распаковка архива в каталог нижнего слоя
На сайте dl-cdn.alpinelinux.org/alpine/latest-stable/releases/x86_64/ найти самый свежий файл alpine-minirootfs-x.xx.x-x86_64.tar.gz
```
wget https://dl-cdn.alpinelinux.org/alpine/latest-stable/releases/x86_64/alpine-minirootfs-3.24.1-x86_64.tar.gz
# Крайне важно использовать флаг --numeric-owner, чтобы сопоставление UID/GID пользователей внутри архива не нарушилось правами хоста
tar -xzvf alpine-minirootfs-*.tar.gz -C $LOWERDIR --numeric-owner
```

2. Настройка DNS (обязательно для работы менеджера пакетов apk (Alpine Package Keeper))
```
cp -n /etc/resolv.conf $LOWERDIR/etc/resolv.conf
```

3. Обновление индексов репозиториев
```
apk update
```

4. Настройка сетевого адптера (при изолированном пространстве сети)
```
cat << EOF > $LOWERDIR/etc/network/interfaces
auto lo
iface lo inet loopback

auto host0
iface host0 inet dhcp

# Статический IP-адрес
# iface host0 inet static
#     address 192.168.100.2
#     netmask 255.255.255.0
#     gateway 192.168.100.1
EOF
```

### Окружение debootstrap
>TODO Добавить сюда краткое описание

## nsbox.sh и nsinit.sh
Реализация контейнеров на bash с помощью нативных средств ядра Linux и оберток над ними (`unshare` и `pivot_root`)

## ifinit.sh
Скрипт, позволяющий по заданной таблице MAC-адресов восстановить имена и IP-адреса хостов

## getperms и chkperms
Pyton- и bash-скрипты создания списка разрешений объектов доступа и проверки соответствия установленных разрешений.
