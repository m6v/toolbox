# Коллекция простых скриптов на разные случаи жизни

## nspawn@.service и nspawnctl
Юнит и скрипт управления контейнерами `systemd-nspawn`.

Контейнер использует оверлей, создаваемый в каталоге `/var/lib/<container_name>`. В качестве нижнего слоя используется подкаталог `/var/lib/<container_name>/lower`. Если при запуске контейнера каталог нижнего слоя отсутствует или пустой в него автоматически монтируется корень файловой системы, хоста.
В текущей реализации используется пространство имен сети хоста.

Для создания собственного минимального окружения выполнить следующие действия:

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

## nsbox.sh и nsinit.sh
Реализация контейнеров на bash с помощью нативных средств ядра Linux (`unshare` и `pivot_root`)

## ifinit.sh
Скрипт, позволяющий по заданной таблице MAC-адресов восстановить имена и IP-адреса хостов

## getperms и chkperms
Pyton- и bash-скрипты создания списка разрешений объектов доступа и проверки соответствия установленных разрешений.
