#!/bin/sh
# Точка входа для контейнеров systemd-nspawn

# Включение виртуального интерфейса
ip link set dev host0 up

# Получение IP-адреса контейнера и шлюза хоста по dhcp
udhcpc -n -i host0

# Установка статического IP-адреса контейнера и шлюза хоста
# ip addr add 192.168.100.2/24 dev host0
# ip route add default via 192.168.100.1

# Бесконечное ожидание
sleep infinity
